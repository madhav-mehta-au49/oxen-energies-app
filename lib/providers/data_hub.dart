import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../core/constants.dart';
import '../core/default_packages.dart';
import '../core/oxen_pricing.dart';
import '../core/industrial_pricing.dart';
import '../core/alarm_launcher.dart';
import '../models/app_settings.dart';
import '../models/client.dart';
import '../models/follow_up.dart';
import '../models/installation.dart';
import '../models/payment.dart';
import '../models/quote.dart';
import '../models/quote_package.dart';
import '../models/site_visit.dart';
import '../models/estimate.dart';
import '../services/database_service.dart';
import '../services/firestore_service.dart';
import '../services/notification_service.dart';
import '../services/quotation_html.dart';
import '../services/storage_service.dart';

/// Central data hub — loads, caches, and manages all application data.
///
/// Each method persists to Hive and notifies UI listeners.
class DataHub extends ChangeNotifier {
  final DatabaseService _db;
  final FirestoreService _fire;
  StreamSubscription<List<ClientModel>>? _clientsSub;
  StreamSubscription<List<EstimateRecord>>? _estimatesSub;
  StreamSubscription<List<FollowUpModel>>? _followUpsSub;
  StreamSubscription<List<QuoteModel>>? _quotesSub;
  StreamSubscription<List<PaymentModel>>? _paymentsSub;
  StreamSubscription<List<InstallationModel>>? _installationsSub;
  StreamSubscription<List<SiteVisitModel>>? _siteVisitsSub;
  StreamSubscription<AppSettingsModel>? _settingsSub;
  StreamSubscription<List<QuotePackage>>? _packagesSub;
  final Set<String> _seenClients = {};
  final Set<String> _seenEstimates = {};
  final Set<String> _seenFollowUps = {};
  bool _initialClients = true;
  bool _initialEstimates = true;
  bool _initialFollowUps = true;
  DateTime? _lastLocalWrite;
  bool get _recentLocalWrite =>
      _lastLocalWrite != null &&
      DateTime.now().difference(_lastLocalWrite!).inSeconds < 8;
  Timer? _dueTimer;
  final Set<String> _alertedFollowUps = {};
  bool _loading = true;
  String? _error;

  List<ClientModel> _clients = [];
  List<FollowUpModel> _followUps = [];
  List<QuoteModel> _quotes = [];
  List<PaymentModel> _payments = [];
  bool _clientsLoaded = false;
  bool _paymentsLoaded = false;
  bool _orphanPaymentsSwept = false;
  List<InstallationModel> _installations = [];
  List<SiteVisitModel> _siteVisits = [];
  List<EstimateRecord> _estimates = [];
  List<QuotePackage> _packages = [];
  AppSettingsModel? _settings;

  DataHub(this._db, this._fire);

  bool get loading => _loading;
  String? get error => _error;
  List<ClientModel> get clients => List.unmodifiable(_clients);
  List<FollowUpModel> get followUps => List.unmodifiable(_followUps);
  List<QuoteModel> get quotes => List.unmodifiable(_quotes);
  List<PaymentModel> get payments => List.unmodifiable(_payments);
  List<InstallationModel> get installations =>
      List.unmodifiable(_installations);
  List<SiteVisitModel> get siteVisits => List.unmodifiable(_siteVisits);
  List<EstimateRecord> get estimates => List.unmodifiable(_estimates);
  List<QuotePackage> get packages => List.unmodifiable(_packages);
  List<QuotePackage> get activePackages =>
      _packages.where((p) => p.active).toList();
  AppSettingsModel? get settings => _settings;

  String generateId() => _db.generateId();

  Future<void> init() async {
    await _db.init();
    await _db.seedIfNeeded();
    await _loadAll();
  }

  /// Starts real-time Firestore sync for clients + quotations.
  /// Must be called AFTER the user is authenticated (security rules require
  /// an authenticated session, otherwise the listener errors and dies).
  Future<void> startSync() async {
    if (_clientsSub != null) return;
    final master = await MasterData.load();
    _clientsSub = _fire.watchClients().listen(_onClients, onError: _onError);
    _estimatesSub =
        _fire.watchEstimates(master).listen(_onEstimates, onError: _onError);
    _followUpsSub =
        _fire.watchFollowUps().listen(_onFollowUps, onError: _onError);
    _quotesSub = _fire.watchQuotes().listen(_onQuotes, onError: _onError);
    _paymentsSub =
        _fire.watchPayments().listen(_onPayments, onError: _onError);
    _installationsSub = _fire
        .watchInstallations()
        .listen(_onInstallations, onError: _onError);
    _siteVisitsSub =
        _fire.watchSiteVisits().listen(_onSiteVisits, onError: _onError);
    _settingsSub = _fire.watchSettings().listen(_onSettings, onError: _onError);

    // Residential package list (data-driven; seeded on first run).
    _fire.seedPackagesIfEmpty().catchError((_) {});
    _packagesSub =
        _fire.watchPackages().listen(_onPackages, onError: _onError);

    // In-app due-checker: guarantees a reminder while the app is running,
    // independent of exact/alarm restrictions.
    _dueTimer?.cancel();
    _dueTimer =
        Timer.periodic(const Duration(seconds: 30), (_) => _checkDueFollowUps());
  }

  /// Fires one alarm-style notification when a follow-up becomes due.
  void _checkDueFollowUps() {
    final now = DateTime.now();
    for (final f in _followUps) {
      if (f.status != 'pending') continue;
      final parts = f.time.split(':');
      final h = parts.isNotEmpty ? (int.tryParse(parts[0]) ?? 9) : 9;
      final m = parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0;
      final due = DateTime(f.date.year, f.date.month, f.date.day, h, m);
      // Only today's follow-ups, and only within 60 min of the due time —
      // never old (e.g. yesterday's) ones.
      if (due.year != now.year ||
          due.month != now.month ||
          due.day != now.day) {
        continue;
      }
      if (now.isBefore(due)) continue;
      if (now.difference(due).inMinutes > 60) continue;
      if (_alertedFollowUps.contains(f.id)) continue;
      _alertedFollowUps.add(f.id);
      final body = (f.note != null && f.note!.isNotEmpty)
          ? f.note!
          : 'You have a follow-up due now.';
      NotificationService.instance.showAlert('Follow-up due', body);
      showFollowUpAlarm(
          title: 'Follow-up due', body: body, followUpId: f.id);
    }
  }

  void stopSync() {
    _dueTimer?.cancel();
    _dueTimer = null;
    _alertedFollowUps.clear();
    _clientsSub?.cancel();
    _estimatesSub?.cancel();
    _followUpsSub?.cancel();
    _quotesSub?.cancel();
    _paymentsSub?.cancel();
    _installationsSub?.cancel();
    _siteVisitsSub?.cancel();
    _settingsSub?.cancel();
    _packagesSub?.cancel();
    _clientsSub = null;
    _estimatesSub = null;
    _followUpsSub = null;
    _quotesSub = null;
    _paymentsSub = null;
    _installationsSub = null;
    _siteVisitsSub = null;
    _settingsSub = null;
    _packagesSub = null;
    _clients = [];
    _estimates = [];
    _followUps = [];
    _quotes = [];
    _payments = [];
    _installations = [];
    _siteVisits = [];
    _packages = [];
    _clientsLoaded = false;
    _paymentsLoaded = false;
    _orphanPaymentsSwept = false;
    notifyListeners();
  }

  void _onPackages(List<QuotePackage> list) {
    _packages = list;
    QuotationHtml.setPackages(list);
    notifyListeners();
  }

  void _onFollowUps(List<FollowUpModel> list) {
    final ids = list.map((f) => f.id).toSet();
    if (!_initialFollowUps && !_recentLocalWrite) {
      for (final f in list) {
        if (!_seenFollowUps.contains(f.id)) {
          NotificationService.instance.showInfo(
              'New follow-up', '${f.dateFormatted} • ${f.timeFormatted}');
        }
      }
    }
    _seenFollowUps
      ..clear()
      ..addAll(ids);
    _initialFollowUps = false;
    _followUps = list;
    _sortFollowUps();
    _rescheduleAll();
    notifyListeners();
  }

  /// Keeps scheduled alarms in sync (cancels past/non-pending, schedules future).
  void _rescheduleAll() {
    // Must run for EVERY follow-up: _scheduleReminder cancels when the item is
    // no longer pending or is in the past, so a done/snoozed follow-up does not
    // keep buzzing from its previously scheduled alarm.
    for (final f in _followUps) {
      _scheduleReminder(f);
    }
  }

  void _onQuotes(List<QuoteModel> list) {
    _quotes = list..sort((a, b) => b.sentAt.compareTo(a.sentAt));
    notifyListeners();
  }

  void _onPayments(List<PaymentModel> list) {
    _payments = list;
    _paymentsLoaded = true;
    notifyListeners();
    _resetPaymentsOnce(list);
    _sweepOrphanPayments();
  }

  /// Removes payment docs whose client no longer exists (left over from client
  /// deletions done before linked docs were deleted). Without this they keep
  /// counting toward revenue while reports (which iterate existing clients)
  /// show a different number.
  Future<void> _sweepOrphanPayments() async {
    if (_orphanPaymentsSwept || !_clientsLoaded || !_paymentsLoaded) return;
    final ids = _clients.map((c) => c.id).toSet();
    final orphans = _payments.where((p) => !ids.contains(p.clientId)).toList();
    if (orphans.isEmpty) {
      _orphanPaymentsSwept = true;
      return;
    }
    var ok = true;
    for (final p in orphans) {
      try {
        await _fire.deletePayment(p.id);
      } catch (e) {
        ok = false;
        debugPrint('orphan payment delete failed: $e');
      }
    }
    if (ok) _orphanPaymentsSwept = true;
    _payments.removeWhere((p) => !ids.contains(p.clientId));
    notifyListeners();
    debugPrint('Removed ${orphans.length} orphan payment(s)');
  }

  bool _paymentsResetRunning = false;

  /// One-time migration: clears every stored payment status so the revenue
  /// total starts from 0 again (no hardcoding — new payments still count).
  Future<void> _resetPaymentsOnce(List<PaymentModel> list) async {
    if (_paymentsResetRunning) return;
    if (await _db.isPaymentsResetDone()) return;
    final dirty =
        list.where((p) => p.registrationPaid || p.balancePaid).toList();
    if (dirty.isEmpty) {
      await _db.markPaymentsResetDone();
      return;
    }
    _paymentsResetRunning = true;
    try {
      for (final p in dirty) {
        final reset = PaymentModel(
          id: p.id,
          clientId: p.clientId,
          registrationAmount: p.registrationAmount,
          electricityBill: p.electricityBill,
          aadhaar: p.aadhaar,
          cancelledCheque: p.cancelledCheque,
        );
        await _fire.savePayment(reset);
        await _db.savePayment(reset);
      }
      await _db.markPaymentsResetDone();
      debugPrint('GS_RESEED payments reset: ${dirty.length} record(s) cleared');
    } catch (e) {
      debugPrint('GS_RESEED payments reset failed, will retry: $e');
    } finally {
      _paymentsResetRunning = false;
    }
  }

  void _onInstallations(List<InstallationModel> list) {
    _installations = list;
    notifyListeners();
  }

  void _onSiteVisits(List<SiteVisitModel> list) {
    _siteVisits = list;
    notifyListeners();
  }

  void _onSettings(AppSettingsModel s) {
    _settings = s;
    notifyListeners();
  }

  // ── Packages CRUD ──────────────────────────────────────────────
  Future<void> savePackage(QuotePackage p) async {
    _lastLocalWrite = DateTime.now();
    await _fire.savePackage(p);
  }

  Future<void> deletePackage(String id) async {
    _lastLocalWrite = DateTime.now();
    await _fire.deletePackage(id);
  }

  void _onClients(List<ClientModel> list) {
    final ids = list.map((c) => c.id).toSet();
    if (!_initialClients && !_recentLocalWrite) {
      for (final c in list) {
        if (!_seenClients.contains(c.id)) {
          NotificationService.instance.showInfo('New client added', c.name);
        }
      }
    }
    _seenClients
      ..clear()
      ..addAll(ids);
    _initialClients = false;
    _clients = list..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    _clientsLoaded = true;
    _loading = false;
    _error = null;
    notifyListeners();
    _sweepOrphanPayments();
    // One-time cleanup of any duplicate client rows (same phone) that older
    // builds may have created. Never blocks the UI.
    if (!_dedupedClients) {
      _dedupedClients = true;
      _dedupeClientsByPhone();
    }
  }

  bool _dedupedClients = false;

  /// Merges client rows that share the same normalised phone, keeping the most
  /// advanced pipeline stage (and the earliest createdAt), then deletes the
  /// remaining duplicates from Firestore. Idempotent and best-effort.
  Future<void> _dedupeClientsByPhone() async {
    final groups = <String, List<ClientModel>>{};
    for (final c in _clients) {
      final p = _normalisePhone(c.phone);
      if (p.isEmpty) continue; // never merge rows without a usable phone
      groups.putIfAbsent(p, () => []).add(c);
    }
    for (final entry in groups.entries) {
      final rows = entry.value;
      if (rows.length < 2) continue;
      rows.sort((a, b) {
        final sa = _stageRank(a.status);
        final sb = _stageRank(b.status);
        if (sa != sb) return sb.compareTo(sa); // more advanced first
        return a.createdAt.compareTo(b.createdAt); // oldest first
      });
      final keep = rows.first;
      // Merge useful fields from the duplicates into the keeper.
      var merged = keep.copyWith(updatedAt: DateTime.now());
      for (final dup in rows.skip(1)) {
        if ((merged.monthlyBill == 0) && dup.monthlyBill > 0) {
          merged = merged.copyWith(monthlyBill: dup.monthlyBill);
        }
        if ((merged.preferredPackage == 'not-sure' ||
                merged.preferredPackage.isEmpty) &&
            dup.preferredPackage != 'not-sure' &&
            dup.preferredPackage.isNotEmpty) {
          merged = merged.copyWith(preferredPackage: dup.preferredPackage);
        }
        if ((merged.notes == null || merged.notes!.isEmpty) &&
            (dup.notes != null && dup.notes!.isNotEmpty)) {
          merged = merged.copyWith(notes: dup.notes);
        }
      }
      try {
        await updateClient(merged);
        for (final dup in rows.skip(1)) {
          if (dup.id == keep.id) continue;
          await _fire.deleteClient(dup.id);
          _clients.removeWhere((c) => c.id == dup.id);
        }
        notifyListeners();
      } catch (e) {
        debugPrint('client dedupe failed for ${entry.key}: $e');
      }
    }
  }

  static int _stageRank(String s) {
    const order = ['new', 'contacted', 'site-visit', 'quoted', 'booked',
        'installed', 'subsidized'];
    final i = order.indexOf(s);
    return i == -1 ? 0 : i;
  }

  void _onEstimates(List<EstimateRecord> list) {
    final ids = list.map((e) => e.id).toSet();
    if (!_initialEstimates && !_recentLocalWrite) {
      for (final e in list) {
        if (!_seenEstimates.contains(e.id)) {
          NotificationService.instance.showInfo('New quotation',
              '${e.data.estimateNumber} • ${e.data.leadName}');
        }
      }
    }
    _seenEstimates
      ..clear()
      ..addAll(ids);
    _initialEstimates = false;
    _estimates = list..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    notifyListeners();
    // One-time backfill: quotations created before client-sync existed never
    // produced a client row, so "Quoted Clients" showed 0. Register them now.
    if (!_backfilledClients && _clients != null) {
      _backfilledClients = true;
      _backfillClientsFromEstimates();
    }
  }

  bool _backfilledClients = false;
  bool _backfilling = false;

  /// Creates missing client rows for existing quotations (idempotent; deduped
  /// by phone, so running it repeatedly never duplicates anyone).
  Future<void> _backfillClientsFromEstimates() async {
    if (_backfilling) return;
    _backfilling = true;
    try {
      // Snapshots so writes during the loop don't disturb iteration.
      final estimates = List<EstimateModel>.from(_estimates.map((r) => r.data));
      final existingPhones = <String>{
        for (final c in _clients) _normalisePhone(c.phone),
      };
      for (final e in estimates) {
        final phone = _normalisePhone(e.mobileNumber);
        if (phone.isEmpty || existingPhones.contains(phone)) continue;
        existingPhones.add(phone); // avoid duplicates within this run
        await syncClientFromEstimate(e);
      }
    } catch (e) {
      // Best-effort: retry on the next launch instead of giving up forever.
      _backfilledClients = false;
      debugPrint('client backfill failed: $e');
    } finally {
      _backfilling = false;
    }
  }

  void _onError(Object e) {
    _error = e.toString();
    _loading = false;
    notifyListeners();
  }

  Future<void> _loadAll() async {
    // Firestore is now the source of truth for all data; the lists are
    // populated by startSync() once the user is authenticated.
    _loading = false;
    _error = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _clientsSub?.cancel();
    _estimatesSub?.cancel();
    super.dispose();
  }

  // ── Clients ───────────────────────────────────────────────────

  Future<void> addClient(ClientModel client) async {
    _lastLocalWrite = DateTime.now();
    // Optimistically reflect the new row in memory so an immediate follow-up
    // quotation for the same phone dedupes against it (the Firestore listener
    // will reconcile shortly after).
    if (!_clients.any((c) => c.id == client.id)) {
      _clients = [client, ..._clients];
      notifyListeners();
    }
    await _fire.saveClient(client); // the listener refreshes _clients
  }

  Future<void> updateClient(ClientModel client) async {
    _lastLocalWrite = DateTime.now();
    final i = _clients.indexWhere((c) => c.id == client.id);
    if (i != -1) {
      _clients = List<ClientModel>.from(_clients)..[i] = client;
      notifyListeners();
    }
    await _fire.saveClient(client);
  }

  Future<void> deleteClient(String id) async {
    // Delete linked documents from Firestore too, otherwise they reload on the
    // next app launch (payments in particular made the revenue reappear).
    final pays = _payments.where((p) => p.clientId == id).toList();
    final fus = _followUps.where((f) => f.clientId == id).toList();
    final qs = _quotes.where((q) => q.clientId == id).toList();
    final ins = _installations.where((i) => i.clientId == id).toList();
    final sv = getSiteVisitForClient(id);
    await _fire.deleteClient(id);
    for (final p in pays) {
      try { await _fire.deletePayment(p.id); } catch (e) { debugPrint('deletePayment failed: $e'); }
    }
    for (final f in fus) {
      try { await _fire.deleteFollowUp(f.id); } catch (e) { debugPrint('deleteFollowUp failed: $e'); }
    }
    for (final q in qs) {
      try { await _fire.deleteQuote(q.id); } catch (e) { debugPrint('deleteQuote failed: $e'); }
    }
    for (final i in ins) {
      try { await _fire.deleteInstallation(i.id); } catch (e) { debugPrint('deleteInstallation failed: $e'); }
      for (final ph in i.photos) {
        try { await StorageService.instance.deleteByKey(ph.url); } catch (_) {}
      }
    }
    if (sv != null) {
      try { await _fire.deleteSiteVisit(sv.id); } catch (e) { debugPrint('deleteSiteVisit failed: $e'); }
      for (final ph in sv.photos) {
        try { await StorageService.instance.deleteByKey(ph.key); } catch (_) {}
      }
    }
    _siteVisits.removeWhere((v) => v.clientId == id);
    _followUps.removeWhere((f) => f.clientId == id);
    _quotes.removeWhere((q) => q.clientId == id);
    _payments.removeWhere((p) => p.clientId == id);
    _installations.removeWhere((i) => i.clientId == id);
    notifyListeners();
  }

  ClientModel? getClient(String id) {
    final idx = _clients.indexWhere((c) => c.id == id);
    return idx >= 0 ? _clients[idx] : null;
  }

  List<ClientModel> searchClients(String query) {
    final q = query.toLowerCase();
    return _clients.where((c) {
      return c.name.toLowerCase().contains(q) ||
          c.phone.contains(q) ||
          c.area.toLowerCase().contains(q) ||
          (c.village?.toLowerCase().contains(q) ?? false);
    }).toList();
  }

  List<ClientModel> getClientsByStatus(String status) =>
      _clients.where((c) => c.status == status).toList();

  List<ClientModel> getClientsByArea(String area) {
    if (area == 'all') return _clients;
    return _clients
        .where((c) => c.area == area || c.displayArea == area)
        .toList();
  }

  // ── Follow-ups ──────────────────────────────────────────────────

  Future<void> addFollowUp(FollowUpModel followUp) async {
    _lastLocalWrite = DateTime.now();
    await _fire.saveFollowUp(followUp);
    await _scheduleReminder(followUp);
  }

  Future<void> updateFollowUp(FollowUpModel followUp) async {
    _lastLocalWrite = DateTime.now();
    _alertedFollowUps.remove(followUp.id); // allow re-alert after snooze/edit
    await _fire.saveFollowUp(followUp);
    await _scheduleReminder(followUp);
  }

  Future<void> deleteFollowUp(String id) async {
    await _fire.deleteFollowUp(id);
    NotificationService.instance.cancelFollowUp(id.hashCode & 0x7fffffff);
  }

  /// Schedules (or cancels) the local reminder for a follow-up.
  Future<void> _scheduleReminder(FollowUpModel f) async {
    final id = f.id.hashCode & 0x7fffffff;
    final parts = f.time.split(':');
    final h = parts.isNotEmpty ? (int.tryParse(parts[0]) ?? 9) : 9;
    final m = parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0;
    final due = DateTime(f.date.year, f.date.month, f.date.day, h, m);
    final shouldSchedule =
        f.status == 'pending' && due.isAfter(DateTime.now());
    debugPrint('GS_REMINDER id=$id time=${f.time} due=$due '
        'now=${DateTime.now()} status=${f.status} schedule=$shouldSchedule');
    try {
      if (shouldSchedule) {
        await NotificationService.instance.scheduleFollowUpReminder(
          id: id,
          title: 'Follow-up reminder',
          body: (f.note != null && f.note!.isNotEmpty)
              ? f.note!
              : 'You have a follow-up due now.',
          scheduledDate: due,
        );
        debugPrint('GS_REMINDER scheduled id=$id');
      } else {
        await NotificationService.instance.cancelFollowUp(id);
        debugPrint('GS_REMINDER cancelled id=$id');
      }
    } catch (e) {
      debugPrint('GS_REMINDER failed id=$id : $e');
    }
  }

  List<FollowUpModel> getFollowUpsForClient(String clientId) =>
      _followUps.where((f) => f.clientId == clientId).toList();

  List<FollowUpModel> get todayFollowUps {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return _followUps.where((f) {
      final fDate = DateTime(f.date.year, f.date.month, f.date.day);
      return fDate == today;
    }).toList()
      ..sort((a, b) => a.time.compareTo(b.time));
  }

  List<FollowUpModel> get pendingFollowUps =>
      _followUps.where((f) => f.status == 'pending').toList();

  void _sortFollowUps() {
    _followUps.sort((a, b) {
      final cmp = a.date.compareTo(b.date);
      if (cmp != 0) return cmp;
      return a.time.compareTo(b.time);
    });
  }

  // ── Quotes ────────────────────────────────────────────────────

  Future<void> saveQuote(QuoteModel quote) async {
    await _fire.saveQuote(quote);
  }

  QuoteModel? getQuoteForClient(String clientId) {
    final qs = _quotes.where((q) => q.clientId == clientId).toList();
    if (qs.isEmpty) return null;
    qs.sort((a, b) => b.sentAt.compareTo(a.sentAt));
    return qs.first;
  }

  Future<void> deleteQuote(String id) async {
    await _fire.deleteQuote(id);
  }

  // ── Payments ──────────────────────────────────────────────────

  Future<void> savePayment(PaymentModel payment) async {
    await _fire.savePayment(payment);
  }

  PaymentModel? getPaymentForClient(String clientId) {
    final idx = _payments.indexWhere((p) => p.clientId == clientId);
    return idx >= 0 ? _payments[idx] : null;
  }

  // ── Installations ──────────────────────────────────────────────

  Future<void> saveInstallation(InstallationModel installation) async {
    await _fire.saveInstallation(installation);
  }

  InstallationModel? getInstallationForClient(String clientId) {
    final idx =
        _installations.indexWhere((i) => i.clientId == clientId);
    return idx >= 0 ? _installations[idx] : null;
  }

  // Site visits (verification photos)

  SiteVisitModel? getSiteVisitForClient(String clientId) {
    final idx = _siteVisits.indexWhere((v) => v.clientId == clientId);
    return idx >= 0 ? _siteVisits[idx] : null;
  }

  void _replaceSiteVisitLocal(SiteVisitModel updated) {
    final i = _siteVisits.indexWhere((v) => v.clientId == updated.clientId);
    if (i == -1) {
      _siteVisits = [..._siteVisits, updated];
    } else {
      _siteVisits = List<SiteVisitModel>.from(_siteVisits)..[i] = updated;
    }
    notifyListeners();
  }

  Future<SiteVisitModel> addSiteVisitPhoto(String clientId, String key) async {
    _lastLocalWrite = DateTime.now();
    final now = DateTime.now();
    final existing = getSiteVisitForClient(clientId) ??
        SiteVisitModel(
          id: clientId,
          clientId: clientId,
          createdAt: now,
          updatedAt: now,
        );
    if (existing.photos.length >= SiteVisitModel.maxPhotos) {
      throw Exception(
          'Maximum ${SiteVisitModel.maxPhotos} photos allowed for a site visit.');
    }
    final updated = existing.copyWith(
      photos: [
        ...existing.photos,
        SiteVisitPhoto(id: generateId(), key: key, uploadedAt: now),
      ],
      verified: false,
      clearVerifiedAt: true,
      updatedAt: now,
    );
    await _fire.saveSiteVisit(updated);
    _replaceSiteVisitLocal(updated);
    return updated;
  }

  Future<void> deleteSiteVisitPhoto(String clientId, String photoId) async {
    final existing = getSiteVisitForClient(clientId);
    if (existing == null) return;
    SiteVisitPhoto? target;
    for (final p in existing.photos) {
      if (p.id == photoId) {
        target = p;
        break;
      }
    }
    if (target == null) return;
    _lastLocalWrite = DateTime.now();
    final remaining =
        existing.photos.where((p) => p.id != photoId).toList();
    final updated = existing.copyWith(
      photos: remaining,
      verified: remaining.isEmpty ? false : existing.verified,
      clearVerifiedAt: remaining.isEmpty,
      updatedAt: DateTime.now(),
    );
    await _fire.saveSiteVisit(updated);
    _replaceSiteVisitLocal(updated);
    try {
      await StorageService.instance.deleteByKey(target.key);
    } catch (_) {}
  }

  Future<void> setSiteVisitVerified(String clientId, bool verified) async {
    final existing = getSiteVisitForClient(clientId);
    if (existing == null) return;
    _lastLocalWrite = DateTime.now();
    final updated = existing.copyWith(
      verified: verified,
      verifiedAt: verified ? DateTime.now() : null,
      clearVerifiedAt: !verified,
      updatedAt: DateTime.now(),
    );
    await _fire.saveSiteVisit(updated);
    _replaceSiteVisitLocal(updated);
  }

  // ── Dashboard stats ──────────────────────────────────────────

  /// Resolves the package a residential estimate was built from, so totals can
  /// be recomputed even for older records where `pricePerKw` was not stored.
  static QuotePackage? packageForEstimate(EstimateModel e) {
    final id = e.systemId;
    if (id == null || id.isEmpty) return null;
    final cached = QuotationHtml.quotePackageCache[id];
    if (cached != null) return cached;
    for (final p in defaultQuotePackages()) {
      if (p.id == id) return p;
    }
    return null;
  }

  /// Grand total of an estimate (same engines the quotation documents use).
  static int estimateGrandTotal(EstimateModel e) {
    if (e.clientType == 'business') {
      return IndustrialPricing.compute(e.industrial).grandTotal.round();
    }
    return OxenPricing.compute(e: e, pkg: packageForEstimate(e)).net;
  }

  /// Total project value for a client: latest quotation grand total, else the
  /// stored payment total amount, else the legacy quote upfront, else 0.
  int quotationTotalForClient(String clientId) {
    final client = getClient(clientId);
    if (client != null) {
      final ests = getEstimatesForClient(client);
      if (ests.isNotEmpty) return estimateGrandTotal(ests.first.data);
    }
    final p = getPaymentForClient(clientId);
    if (p != null && p.totalAmount > 0) return p.totalAmount;
    final q = getQuoteForClient(clientId);
    return q?.upfront ?? 0;
  }

  /// Amount actually received for a payment. If the payment carries no total,
  /// it borrows the client's quotation total so the balance is accurate.
  int _paidFor(PaymentModel p) {
    if (p.totalAmount > 0) return p.paidAmount;
    final total = quotationTotalForClient(p.clientId);
    final reg = p.registrationPaid ? p.registrationAmount : 0;
    final bal = p.balancePaid ? (total - p.registrationAmount).clamp(0, 1 << 62) : 0;
    return reg + bal;
  }

  Set<String> get _existingClientIds => _clients.map((c) => c.id).toSet();

  /// Total money received across all existing clients. Payments whose client
  /// no longer exists are ignored so dashboard and reports always agree.
  int get totalRevenue {
    final ids = _existingClientIds;
    return _payments
        .where((p) => ids.contains(p.clientId))
        .fold<int>(0, (sum, p) => sum + _paidFor(p));
  }

  /// Money received during the given month (by payment date), optionally
  /// scoped to a single area. Only existing clients are counted.
  int revenueForMonth(DateTime month, {String? area}) {
    final ids = area == null
        ? _existingClientIds
        : _clients
            .where((c) => c.area == area || c.displayArea == area)
            .map((c) => c.id)
            .toSet();
    var sum = 0;
    for (final p in _payments) {
      if (!ids.contains(p.clientId)) continue;
      final total =
          p.totalAmount > 0 ? p.totalAmount : quotationTotalForClient(p.clientId);
      final bal = (total - p.registrationAmount).clamp(0, 1 << 62);
      if (p.registrationPaid &&
          p.registrationDate != null &&
          p.registrationDate!.year == month.year &&
          p.registrationDate!.month == month.month) {
        sum += p.registrationAmount;
      }
      if (p.balancePaid &&
          p.balanceDate != null &&
          p.balanceDate!.year == month.year &&
          p.balanceDate!.month == month.month) {
        sum += bal;
      }
    }
    return sum;
  }

  DashboardStats getDashboardStats() {
    final newLeads = _clients.where((c) => c.status == 'new').length;
    final todayFU = todayFollowUps.length;
    final pendingQuotes = _quotes.where((q) => q.status == 'sent').length;
    final installed = _clients.where((c) => c.status == 'installed').length;
    final revenue = revenueForMonth(DateTime.now());

    return DashboardStats(
      totalClients: _clients.length,
      newLeads: newLeads,
      todayFollowUps: todayFU,
      pendingQuotes: pendingQuotes,
      installed: installed,
      totalRevenue: revenue,
    );
  }

  // ── Settings ──────────────────────────────────────────────────

  Future<void> updateSettings(AppSettingsModel settings) async {
    await _fire.saveSettings(settings);
    _settings = settings;
    notifyListeners();
  }

  // ── Estimates ───────────────────────────────────────────────────

  Future<EstimateRecord> addEstimate(EstimateModel estimate) async {
    _lastLocalWrite = DateTime.now();
    final record = await _fire.saveEstimate(estimate);
    // Every quotation also registers the customer in the client list, but a
    // failure there must never fail the quotation itself.
    try {
      await syncClientFromEstimate(estimate);
    } catch (e) {
      debugPrint('client sync failed (quotation saved): $e');
    }
    return record;
  }

  /// Creates or updates a client record from a quotation.
  ///
  /// Dedupe key = normalised 10-digit phone. If the customer already exists
  /// (matched by phone) the existing record is updated instead of adding a
  /// duplicate row; the client's stage is promoted to `quoted`.
  Future<ClientModel?> syncClientFromEstimate(EstimateModel e) async {
    final phone = _normalisePhone(e.mobileNumber);
    if (phone.isEmpty) return null;

    final name = (e.clientType == 'business'
            ? (e.companyName?.trim().isNotEmpty == true
                ? e.companyName!.trim()
                : e.leadName.trim())
            : e.leadName.trim());
    if (name.isEmpty) return null;

    ClientModel? existing;
    for (final c in _clients) {
      if (_normalisePhone(c.phone) == phone) {
        existing = c;
        break;
      }
    }
    final now = DateTime.now();

    // Only move the stage forward: never downgrade an installed/lost client.

    final client = ClientModel(
      id: existing?.id ?? _newId(),
      name: name,
      phone: phone,
      altPhone: existing?.altPhone,
      area: existing?.area ?? 'Jamnagar',
      village: existing?.village,
      city: (e.address ?? '').trim().isNotEmpty ? e.address!.trim() : existing?.city,
      propertyType: e.clientType == 'business' ? 'Commercial' : 'Residential',
      monthlyBill: existing?.monthlyBill ?? 0,
      preferredPackage: existing?.preferredPackage ??
          ((e.capacityKw ?? 0) > 0 ? e.capacityKw!.toStringAsFixed(2) : 'not-sure'),
      source: existing?.source ?? 'Quotation',
      status: existing == null ? 'quoted' : _promoteStage(existing.status),
      ownerUid: existing?.ownerUid ?? '',
      notes: existing?.notes ?? (e.description?.trim().isNotEmpty == true
          ? e.description!.trim()
          : null),
      createdAt: existing?.createdAt ?? now,
      updatedAt: now,
    );

    if (existing == null) {
      await addClient(client);
    } else {
      await updateClient(client);
    }
    return client;
  }

  /// Test hook: same normalisation used as the dedupe key.
  static String normalisePhoneForTest(String? raw) => _normalisePhone(raw);

  /// Test hook: same forward-only stage promotion used on re-quote.
  static String promoteStageForTest(String current) => _promoteStage(current);

  /// 10-digit phone, digits only (strips +91 / spaces / dashes).
  static String _normalisePhone(String? raw) {
    final digits = (raw ?? '').replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length >= 10) return digits.substring(digits.length - 10);
    return digits;
  }

  /// Moves a stage forward to `quoted`, never backwards.
  static String _promoteStage(String current) {
    const order = ['new', 'contacted', 'site-visit', 'quoted', 'booked',
        'installed', 'subsidized'];
    final ci = order.indexOf(current);
    if (ci == -1) return current; // lost / unknown stay as-is
    final ti = order.indexOf('quoted');
    return ti > ci ? 'quoted' : current;
  }

  static String _newId() {
    final ts = DateTime.now().microsecondsSinceEpoch;
    final rnd = (DateTime.now().microsecond % 1000).toString().padLeft(3, '0');
    return 'c$ts$rnd';
  }

  /// Updates a previously-saved estimate (no duplicate row).
  Future<EstimateRecord> updateEstimate(
      EstimateRecord existing, EstimateModel estimate) async {
    _lastLocalWrite = DateTime.now();
    final record = await _fire.saveEstimate(estimate,
        id: existing.id, createdAt: existing.createdAt);
    try {
      await syncClientFromEstimate(estimate);
    } catch (e) {
      debugPrint('client sync failed (quotation updated): $e');
    }
    return record;
  }

  int get estimateCount => _estimates.length;

  /// All saved quotations whose customer phone matches [client]'s phone,
  /// newest first. This is what the client detail screen lists so the owner
  /// can see every quotation (including revisions) shared with a client.
  List<EstimateRecord> getEstimatesForClient(ClientModel client) {
    final phone = _normalisePhone(client.phone);
    if (phone.isEmpty) return const [];
    return _estimates
        .where((r) => _normalisePhone(r.data.mobileNumber) == phone)
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  /// Creates a new revision of [existing] using the supplied (edited) model.
  /// Returns the newly saved record; the original record is left untouched.
  Future<EstimateRecord> reviseEstimate({
    required EstimateRecord existing,
    required EstimateModel revised,
  }) async {
    _lastLocalWrite = DateTime.now();
    final master = await MasterData.load();
    String number;
    try {
      number = await _fire
          .nextEstimateNumber(master.estimateNumberPrefix);
    } catch (_) {
      number = EstimateModel.generateNumber(
          master.estimateNumberPrefix, _estimates.length);
    }
    final copy = revised.copyForRevision(
      newEstimateNumber: number,
      revisedFromId: existing.id,
      master: master,
    );
    return addEstimate(copy);
  }

  /// Stamps the quotation as sent (used after Share succeeds) so the client
  /// detail list can show a "Sent" state. Best-effort; never throws.
  Future<void> markEstimateSent(EstimateRecord record) async {
    try {
      final updatedModel = EstimateModel.fromJson(
        record.data.toJson(),
        await MasterData.load(),
      )..sentAt = DateTime.now();
      await updateEstimate(record, updatedModel);
    } catch (e) {
      debugPrint('markEstimateSent failed: $e');
    }
  }

  Future<EstimateRecord?> updateEstimatePdfPath(
      String recordId, String? pdfPath) async {
    // PDF path is device-local; not synced.
    final i = _estimates.indexWhere((r) => r.id == recordId);
    if (i != -1 && pdfPath != null) {
      _estimates[i] = _estimates[i].copyWith(pdfPath: pdfPath);
      notifyListeners();
      return _estimates[i];
    }
    return null;
  }

  Future<void> deleteEstimate(String recordId) async {
    await _fire.deleteEstimate(recordId);
    _estimates.removeWhere((r) => r.id == recordId);
    notifyListeners();
  }

  // ── Pipeline ──────────────────────────────────────────────────

  Map<String, int> getPipelineCounts() {
    final counts = <String, int>{};
    for (final s in GSClientStatus.all) {
      counts[s] = _clients.where((c) => c.status == s).length;
    }
    return counts;
  }

  List<MapEntry<String, int>> get pipelineEntries {
    final data = getPipelineCounts();
    return GSClientStatus.all
        .map((s) => MapEntry(GSClientStatus.labelOf(s), data[s] ?? 0))
        .toList();
  }
}
