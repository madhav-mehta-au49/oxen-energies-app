import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show debugPrint;

import '../models/app_settings.dart';
import '../models/client.dart';
import '../models/estimate.dart';
import '../models/follow_up.dart';
import '../models/installation.dart';
import '../models/payment.dart';
import '../models/quote.dart';
import '../models/quote_package.dart';
import '../models/site_visit.dart';
import '../core/default_packages.dart';

/// Firestore-backed persistence for **clients** and **quotations**.
///
/// Follow-ups / payments / installations / settings still use local Hive
/// storage for now (phase 2 will move them here too).
class FirestoreService {
  FirestoreService._internal();
  static final FirestoreService instance = FirestoreService._internal();

  FirebaseFirestore get _db => FirebaseFirestore.instance;

  // ── Packages (residential quotation packages) ─────────────────

  Stream<List<QuotePackage>> watchPackages() => _db
      .collection('packages')
      .snapshots()
      .map((s) => s.docs
          .map((d) {
            try {
              return QuotePackage.fromJson(_map(d.data())).copyWithId(d.id);
            } catch (e) {
              debugPrint('Skipping bad package doc ${d.id}: $e');
              return null;
            }
          })
          .whereType<QuotePackage>()
          .toList()
        ..sort((a, b) => a.order.compareTo(b.order)));

  Future<void> savePackage(QuotePackage p) =>
      _db.collection('packages').doc(p.id).set(p.toJson());

  Future<void> deletePackage(String id) =>
      _db.collection('packages').doc(id).delete();

  /// Seeds / refreshes the default Oxen packages.
  ///
  /// - Empty collection → seed all defaults.
  /// - Defaults were upgraded (`kPackageSchema` bumped) and the stored default
  ///   docs are from an older schema → replace them (custom packages and any
  ///   edited defaults are kept untouched).
  Future<void> seedPackagesIfEmpty() async {
    final snap = await _db.collection('packages').get();
    if (snap.docs.isEmpty) {
      for (final p in defaultQuotePackages()) {
        await _db.collection('packages').doc(p.id).set(p.toJson());
      }
      return;
    }

    final stored = <String, Map<String, dynamic>>{
      for (final d in snap.docs) d.id: _map(d.data()),
    };
    final storedSchema = stored.values
        .where((m) => m['is_custom'] != true)
        .map((m) => (m['schema'] as num?)?.toInt() ?? 0)
        .fold<int>(0, (a, b) => a > b ? a : b);
    if (storedSchema >= kPackageSchema) return;

    // Remove stale default docs that are gone from the new list, then upsert.
    final wanted = {for (final p in defaultQuotePackages()) p.id};
    for (final id in stored.keys) {
      final isCustom = stored[id]?['is_custom'] == true;
      if (!isCustom && !wanted.contains(id)) {
        await _db.collection('packages').doc(id).delete();
      }
    }
    for (final p in defaultQuotePackages()) {
      final existing = stored[p.id];
      if (existing == null || existing['is_custom'] != true) {
        await _db.collection('packages').doc(p.id).set(p.toJson());
      }
    }
  }

  // ── Clients ───────────────────────────────────────────────────

  Stream<List<ClientModel>> watchClients() => _db
      .collection('clients')
      .snapshots()
      .map((s) => s.docs
          .map((d) {
            try {
              // Always trust the Firestore document id as the model id, so
              // edits/deletes target the real document even for docs created
              // elsewhere (e.g. the website form uses an auto id). Do NOT use
              // copyWith here: it would reset updatedAt to now for every row
              // on every snapshot and break the newest-first ordering.
              final m = _map(d.data());
              m['id'] = d.id;
              return ClientModel.fromJson(m);
            } catch (e) {
              debugPrint('Skipping bad client doc ${d.id}: $e');
              return null;
            }
          })
          .whereType<ClientModel>()
          .toList());

  Future<void> saveClient(ClientModel c) =>
      _db.collection('clients').doc(c.id).set(c.toJson());

  Future<void> deleteClient(String id) =>
      _db.collection('clients').doc(id).delete();

  // ── Estimates / quotations ────────────────────────────────────

  Stream<List<EstimateRecord>> watchEstimates(MasterData master) => _db
      .collection('estimates')
      .snapshots()
      .map((s) => s.docs
          .map((d) {
            try {
              return EstimateRecord.fromJson(_map(d.data()), master);
            } catch (e) {
              debugPrint('Skipping bad estimate doc ${d.id}: $e');
              return null;
            }
          })
          .whereType<EstimateRecord>()
          .toList());

  /// Creates (no [id]) or updates (with [id]) an estimate document.
  Future<EstimateRecord> saveEstimate(
    EstimateModel e, {
    String? id,
    DateTime? createdAt,
  }) async {
    final docId = id ?? _db.collection('estimates').doc().id;
    final now = DateTime.now();
    final record = EstimateRecord(
      id: docId,
      data: e,
      createdAt: createdAt ?? now,
      updatedAt: now,
    );
    await _db.collection('estimates').doc(docId).set(record.toJson());
    return record;
  }

  Future<void> deleteEstimate(String id) =>
      _db.collection('estimates').doc(id).delete();

  /// Atomically reserves the next quotation number (safe across devices).
  /// e.g. prefix "EST" → "EST-007". Throws if offline / rules deny.
  Future<String> nextEstimateNumber(String prefix) async {
    final ref = _db.collection('counters').doc('estimates');
    final seq = await _db.runTransaction<int>((tx) async {
      final snap = await tx.get(ref);
      final current = (snap.data()?['seq'] as int?) ?? 0;
      final next = current + 1;
      tx.set(ref, {'seq': next}, SetOptions(merge: true));
      return next;
    });
    return '${prefix}-${seq.toString().padLeft(3, '0')}';
  }

  // ── Follow-ups ────────────────────────────────────────────────

  Stream<List<FollowUpModel>> watchFollowUps() => _db
      .collection('followUps')
      .snapshots()
      .map((s) => s.docs
          .map((d) =>
              _try(() => FollowUpModel.fromJson(_map(d.data())), d.id, 'followUp'))
          .whereType<FollowUpModel>()
          .toList());

  Future<void> saveFollowUp(FollowUpModel f) =>
      _db.collection('followUps').doc(f.id).set(f.toJson());

  Future<void> deleteFollowUp(String id) =>
      _db.collection('followUps').doc(id).delete();

  // ── Quotes (legacy quote builder) ─────────────────────────────

  Stream<List<QuoteModel>> watchQuotes() => _db
      .collection('quotes')
      .snapshots()
      .map((s) => s.docs
          .map((d) =>
              _try(() => QuoteModel.fromJson(_map(d.data())), d.id, 'quote'))
          .whereType<QuoteModel>()
          .toList());

  Future<void> saveQuote(QuoteModel q) =>
      _db.collection('quotes').doc(q.id).set(q.toJson());

  Future<void> deleteQuote(String id) =>
      _db.collection('quotes').doc(id).delete();

  // ── Payments ──────────────────────────────────────────────────

  Stream<List<PaymentModel>> watchPayments() => _db
      .collection('payments')
      .snapshots()
      .map((s) => s.docs
          .map((d) =>
              _try(() => PaymentModel.fromJson(_map(d.data())), d.id, 'payment'))
          .whereType<PaymentModel>()
          .toList());

  Future<void> savePayment(PaymentModel p) =>
      _db.collection('payments').doc(p.id).set(p.toJson());

  Future<void> deletePayment(String id) =>
      _db.collection('payments').doc(id).delete();

  // ── Installations ─────────────────────────────────────────────

  Stream<List<InstallationModel>> watchInstallations() => _db
      .collection('installations')
      .snapshots()
      .map((s) => s.docs
          .map((d) => _try(
              () => InstallationModel.fromJson(_map(d.data())),
              d.id,
              'installation'))
          .whereType<InstallationModel>()
          .toList());

  Future<void> saveInstallation(InstallationModel i) =>
      _db.collection('installations').doc(i.id).set(i.toJson());

  Future<void> deleteInstallation(String id) =>
      _db.collection('installations').doc(id).delete();

  // Site visits (staff visit verification photos) 

  Stream<List<SiteVisitModel>> watchSiteVisits() => _db
      .collection('siteVisits')
      .snapshots()
      .map((s) => s.docs
          .map((d) {
            final m = _map(d.data());
            return _try(
                () => SiteVisitModel.fromJson({
                      ...m,
                      'id': d.id,
                      'clientId': (m['clientId'] as String?) ?? d.id,
                    }),
                d.id,
                'siteVisit');
          })
          .whereType<SiteVisitModel>()
          .toList());

  Future<void> saveSiteVisit(SiteVisitModel v) =>
      _db.collection('siteVisits').doc(v.id).set(v.toJson());

  Future<void> deleteSiteVisit(String id) =>
      _db.collection('siteVisits').doc(id).delete();

  // ── Settings (single document) ────────────────────────────────

  Stream<AppSettingsModel> watchSettings() => _db
      .collection('settings')
      .doc('app')
      .snapshots()
      .map((d) =>
          d.exists ? AppSettingsModel.fromJson(_map(d.data())) : AppSettingsModel());

  Future<void> saveSettings(AppSettingsModel s) =>
      _db.collection('settings').doc('app').set(s.toJson());

  static T? _try<T>(T Function() build, String id, String kind) {
    try {
      return build();
    } catch (e) {
      debugPrint('Skipping bad $kind doc $id: $e');
      return null;
    }
  }

  static Map<String, dynamic> _map(Map<String, dynamic>? d) =>
      Map<String, dynamic>.from(d ?? {});
}