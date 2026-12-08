/// ---------------------------------------------------------------------------
/// Create Quotation — single-page form matching the Stitch
/// "Oxen Energies - Create Quotation Mobile Screen" design.
///
///   • Lead Details            (customer identification & pipeline stage)
///   • Solar System Config     (package, panel image, pricing, GST mode)
///   • Additional Line Items   (custom charges)
///   • Fixed bottom action     (Create Quotation → PDF preview)
///
/// State is held in the [EstimateModel]. Master data is loaded from
/// `assets/data/estimate_master.json`.
/// ---------------------------------------------------------------------------
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/constants.dart';
import '../../core/default_packages.dart';
import '../../core/industrial_pricing.dart';
import '../../core/oxen_pricing.dart';
import '../../core/panel_image.dart';
import '../../core/input_formatters.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/searchable_selector_sheet.dart';
import '../../models/estimate.dart';
import '../../models/quote_package.dart';
import '../../providers/auth_provider.dart';
import '../../providers/data_hub.dart';
import '../../services/firestore_service.dart';
import 'quotation_preview_screen.dart';

// ── Design tokens (Stitch) ──
const _navyDark = Color(0xFF071440);
const _navy = Color(0xFF0B1F5C);
const _gold = Color(0xFFF9B417);
const _goldLight = Color(0xFFFFCA40);
const _goldHover = Color(0xFFD9980B);
const _bgSky = Color(0xFFEAF4FF);
const _skyField = Color(0xFFE2EFFF);
const _labelMuted = Color(0xFF627193);
const _borderSky = Color(0xFFD0E3F8);

TextStyle _t(double size, FontWeight w, Color c,
        {double? ls, double? h}) =>
    TextStyle(
        fontFamily: 'Plus Jakarta Sans',
        fontSize: size,
        fontWeight: w,
        color: c,
        letterSpacing: ls,
        height: h);

TextStyle _th(double size, FontWeight w, Color c, {double? ls}) => TextStyle(
    fontFamily: 'Outfit',
    fontSize: size,
    fontWeight: w,
    color: c,
    letterSpacing: ls);

class CreateEstimateScreen extends StatefulWidget {
  /// When set, the form opens pre-filled from this record and saves as a
  /// **new revision** (rather than editing the original in place).
  final EstimateRecord? revisionOf;

  const CreateEstimateScreen({super.key, this.revisionOf});

  @override
  State<CreateEstimateScreen> createState() => _CreateEstimateScreenState();
}

class _CreateEstimateScreenState extends State<CreateEstimateScreen> {
  // ── Master data (loaded async from JSON) ──
  MasterData? _master;
  bool _ready = false;
  String? _loadError;

  EstimateModel _estimate = EstimateModel();
  EstimateRecord? _savedRecord; // set after first save (update, not duplicate)

  // ── Controllers ──
  final _companyCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  final _mobileCtrl = TextEditingController();
  final _descriptionCtrl = TextEditingController();
  final _estimateNumberCtrl = TextEditingController();
  final _capacityCtrl = TextEditingController();
  final _acWiringCtrl = TextEditingController();
  final _dcWiringCtrl = TextEditingController();
  final _inverterKwCtrl = TextEditingController();
  final _priceCtrl = TextEditingController();
  final _structureCostCtrl = TextEditingController();
  final _stampCtrl = TextEditingController();
  final _panelCompanyCtrl = TextEditingController();
  final _panelCountCtrl = TextEditingController();
  final _panelWattCtrl = TextEditingController();
  final _gedaCtrl = TextEditingController();
  final _meterCtrl = TextEditingController();
  final _pricePerKwCtrl = TextEditingController();
  final _subsidyCtrl = TextEditingController();
  final _extraKgCtrl = TextEditingController();
  final _pgvclCtrl = TextEditingController();
  double? _targetKw; // industrial "quick set" capacity
  final _projectTitleCtrl = TextEditingController();
  /// True once the user edits the project title by hand; stops the title from
  /// being regenerated from the DC capacity on later capacity changes.
  bool _titleManuallyEdited = false;
  final _siteAddressCtrl = TextEditingController();
  final _clientGstinCtrl = TextEditingController();
  final _pay1Ctrl = TextEditingController(text: '80% Advance');
  final _pay2Ctrl = TextEditingController(text: '20% After Installation');
  final _pay3Ctrl = TextEditingController();
  final _noteHeightCtrl = TextEditingController();
  final _noteWalkwaysCtrl = TextEditingController();
  final _noteCapacityCtrl = TextEditingController();
  final _noteCleaningCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadMaster();
  }

  @override
  void dispose() {
    _companyCtrl.dispose();
    _nameCtrl.dispose();
    _mobileCtrl.dispose();
    _descriptionCtrl.dispose();
    _estimateNumberCtrl.dispose();
    _capacityCtrl.dispose();
    _acWiringCtrl.dispose();
    _dcWiringCtrl.dispose();
    _inverterKwCtrl.dispose();
    _priceCtrl.dispose();
    _structureCostCtrl.dispose();
    _stampCtrl.dispose();
    _panelCompanyCtrl.dispose();
    _panelCountCtrl.dispose();
    _panelWattCtrl.dispose();
    _gedaCtrl.dispose();
    _meterCtrl.dispose();
    _pricePerKwCtrl.dispose();
    _subsidyCtrl.dispose();
    _extraKgCtrl.dispose();
    _pgvclCtrl.dispose();
    _projectTitleCtrl.dispose();
    _siteAddressCtrl.dispose();
    _clientGstinCtrl.dispose();
    _pay1Ctrl.dispose();
    _pay2Ctrl.dispose();
    _pay3Ctrl.dispose();
    _noteHeightCtrl.dispose();
    _noteWalkwaysCtrl.dispose();
    _noteCapacityCtrl.dispose();
    _noteCleaningCtrl.dispose();
    super.dispose();
  }

  // ── Master data loading ────────────────────────────────────────────────

  Future<void> _loadMaster() async {
    _loadError = null;
    final hub = context.read<DataHub>();
    try {
      final master = await MasterData.load();

      // Safe, device-independent numbering via a Firestore counter.
      String number;
      try {
        number = await FirestoreService.instance
            .nextEstimateNumber(master.estimateNumberPrefix);
      } catch (_) {
        number = EstimateModel.generateNumber(
            master.estimateNumberPrefix, hub.estimateCount);
      }
      _estimate.estimateNumber = number;
      _estimateNumberCtrl.text = number;
      _estimate.currency = master.defaultCurrency;
      _estimate.leadStage = master.defaultLeadStage;
      _estimate.expiryDate =
          DateTime.now().add(Duration(days: master.expiryDays));
      _estimate.gstProfileLabel =
          master.gstProfiles.isNotEmpty ? master.gstProfiles.last.label : '';
      _estimate.bomLines = gsBomItems
          .map((b) => BomLine(
                name: b.name,
                qty: b.qty,
                unit: b.unit,
                brand: b.brand,
              ))
          .toList();

      // Revision mode: copy every field from the source quotation but keep the
      // freshly-allocated number, and do NOT bind to the original record so a
      // save creates a new row.
      final src = widget.revisionOf;
      if (src != null) {
        _estimate = src.data.copyForRevision(
          newEstimateNumber: number,
          revisedFromId: src.id,
          master: master,
        );
      }

      if (!mounted) return;
      setState(() {
        _master = master;
        _ready = true;
        _syncControllersFromEstimate();
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _ready = false;
        _loadError = e.toString();
      });
    }
  }

  // ── Helpers ────────────────────────────────────────────────────────────

  /// Pushes the current [_estimate] into every text controller so the form
  /// reflects loaded / revised data (used on first load and in revision mode).
  void _syncControllersFromEstimate() {
    final e = _estimate;
    _companyCtrl.text = e.companyName ?? '';
    _nameCtrl.text = e.leadName;
    _mobileCtrl.text = e.mobileNumber;
    _descriptionCtrl.text = e.description ?? '';
    _estimateNumberCtrl.text = e.estimateNumber;
    _capacityCtrl.text =
        (e.capacityKw ?? 0) > 0 ? (e.capacityKw!).toStringAsFixed(2) : '';
    _acWiringCtrl.text = e.acWiringSqMm ?? '';
    _dcWiringCtrl.text = e.dcWiringSqMm ?? '';
    _inverterKwCtrl.text = e.inverterKwManual != null
        ? e.inverterKwManual!.toStringAsFixed(2)
        : '';
    _panelCompanyCtrl.text = e.panelBrand ?? '';
    _panelCountCtrl.text = e.panelCount != null ? '${e.panelCount}' : '';
    _panelWattCtrl.text = e.panelWatt ?? '';
    _pricePerKwCtrl.text = e.pricePerKw != null ? '${e.pricePerKw}' : '';
    _subsidyCtrl.text = e.subsidyOverride != null ? '${e.subsidyOverride}' : '';
    _extraKgCtrl.text = e.extraStructureKg > 0 ? '${e.extraStructureKg}' : '';
    _pgvclCtrl.text =
        e.pgvclManualCharge != null ? '${e.pgvclManualCharge}' : '';
    _projectTitleCtrl.text = e.projectTitle ?? '';
    // If the loaded title is the auto-generated one, let capacity edits keep
    // it in sync; a custom title stays put.
    final autoTitle = (e.capacityKw ?? 0) > 0
        ? '${e.capacityKw!.toStringAsFixed(2)} kW Industrial Solar Project'
        : '';
    _titleManuallyEdited =
        _projectTitleCtrl.text.isNotEmpty && _projectTitleCtrl.text != autoTitle;
    _siteAddressCtrl.text = e.siteAddress ?? '';
    _clientGstinCtrl.text = e.clientGstin ?? '';
    final ind = e.industrial;
    _pay1Ctrl.text = ind.paymentTerm1;
    _pay2Ctrl.text = ind.paymentTerm2;
    _pay3Ctrl.text = ind.paymentTerm3;
    _noteHeightCtrl.text = ind.noteStructureHeight;
    _noteWalkwaysCtrl.text = ind.noteWalkways;
    _noteCapacityCtrl.text = ind.noteFinalCapacity;
    _noteCleaningCtrl.text = ind.noteCleaning;
  }

  bool get _leadDone =>
      _nameCtrl.text.trim().isNotEmpty && _mobileCtrl.text.trim().length >= 10;

  bool get _isCommercial => _estimate.clientType == 'business';

  bool get _systemDone => _isCommercial
      ? (_capacityCtrl.text.trim().isNotEmpty &&
          _panelCountCtrl.text.trim().isNotEmpty &&
          _priceCtrl.text.trim().isNotEmpty)
      : _estimate.systemId != null;

  double get _progress => _systemDone ? 1.0 : (_leadDone ? 0.65 : 0.0);

  String _inr(num v) =>
      NumberFormat.decimalPattern('en_IN').format(v.round());

  GSQuoteSystem? get _selectedSystem => null;

  QuotePackage? get _selectedPackage {
    final id = _estimate.systemId;
    if (id == null) return null;
    for (final p in context.read<DataHub>().packages) {
      if (p.id == id) return p;
    }
    for (final p in defaultQuotePackages()) {
      if (p.id == id) return p;
    }
    return null;
  }

  void _selectSystem(QuotePackage pkg) {
    setState(() {
      _estimate.systemId = pkg.id;
      _estimate.capacityKw = pkg.kw;
      _capacityCtrl.text = pkg.kw.toStringAsFixed(2);
      _estimate.panelCount = pkg.panels;
      _panelCountCtrl.text = '${pkg.panels}';
      _estimate.panelBrand = pkg.brand;
      _panelCompanyCtrl.text = pkg.brand;
      _estimate.panelWatt = pkg.wattLabel;
      _panelWattCtrl.text = pkg.wattLabel;
      _estimate.pricePerKw = pkg.pricePerKw;
      _estimate.subsidyOverride = pkg.subsidy;
      _estimate.is3phase = pkg.is3phase;
      _estimate.meterChargeOverride = null; // auto: 2950 / 1960
      _meterCtrl.text = '';
      _priceCtrl.text = pkg.amount.toString();
      if (_inverterKwCtrl.text.trim().isEmpty) {
        _inverterKwCtrl.text = pkg.kw.toStringAsFixed(2);
        _estimate.inverterKwManual = pkg.kw;
      }
      final pi = _estimate.bomLines
          .indexWhere((b) => b.name.toLowerCase().contains('solar panel'));
      if (pi != -1) {
        _estimate.bomLines[pi]
          ..qty = pkg.panels
          ..brand = '${pkg.brand} (${pkg.wattLabel})';
      }
    });
  }

  /// Applies an edited residential capacity (kW) and/or module count and
  /// propagates it everywhere the quotation reads its size from.
  void _applyResidentialSize({double? kw, int? panels}) {
    setState(() {
      if (kw != null && kw > 0) _estimate.capacityKw = kw;
      if (panels != null && panels > 0) _estimate.panelCount = panels;

      // Keep the priced amount in step: amount = pricePerKw * kW.
      final perKw = _estimate.pricePerKw ?? 0;
      final k = _estimate.capacityKw ?? 0;
      if (perKw > 0 && k > 0) {
        _priceCtrl.text = '${(perKw * k).round()}';
      }

      // Mirror the module count on the Bill-of-Materials solar-panel line so
      // the two never disagree.
      final pnl = _estimate.panelCount ?? 0;
      if (pnl > 0) {
        final pi = _estimate.bomLines
            .indexWhere((b) => b.name.toLowerCase().contains('solar panel'));
        if (pi != -1) _estimate.bomLines[pi].qty = pnl;
      }
    });
  }

  void _openLeadStageSelector() {    SearchableSelectorSheet.show<LeadStageOpt>(
      context: context,
      title: 'Lead Stage',
      hint: 'Search stages...',
      items: _master!.leadStages,
      labelBuilder: (s) => s.label,
      initialValue: _master!.stageById(_estimate.leadStage),
      onSelected: (s) => setState(() => _estimate.leadStage = s.id),
    );
  }

  void _openSystemSelector() {
    // Prefer the live Firestore list; fall back to the built-in defaults so
    // the picker is never empty (offline / before the first seed).
    var packages = context.read<DataHub>().activePackages;
    if (packages.isEmpty) packages = defaultQuotePackages();
    // Group by brand + watt label.
    final groups = <String, List<QuotePackage>>{};
    for (final p in packages) {
      groups.putIfAbsent(p.brandLine, () => []).add(p);
    }

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
              maxHeight: MediaQuery.of(context).size.height * 0.82),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Text('Select Package',
                    textAlign: TextAlign.center,
                    style: _th(18, FontWeight.w700, _navy)),
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final entry in groups.entries) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                        child: Text(entry.key.toUpperCase(),
                            style:
                                _t(11, FontWeight.w800, _labelMuted, ls: 0.6)),
                      ),
                      ...entry.value.map((s) => ListTile(
                            dense: true,
                            leading: CircleAvatar(
                              backgroundColor: _bgSky,
                              child: Text('${s.panels}',
                                  style: _th(13, FontWeight.w700, _navy)),
                            ),
                            title: Text(
                                '${s.kw.toStringAsFixed(2)} kW  •  ${s.panels} panels'
                                '${s.is3phase ? '  •  3\u03c6' : ''}',
                                style: _t(14, FontWeight.w700, _navy)),
                            subtitle: Text(
                                'Rs.${_inr(s.amount)}  •  Net after subsidy Rs.${_inr(s.costToCustomer)}',
                                style: _t(12, FontWeight.w500, _labelMuted)),
                            trailing: _estimate.systemId == s.id
                                ? const Icon(Icons.check_circle,
                                    color: GSColors.green600)
                                : null,
                            onTap: () {
                              _selectSystem(s);
                              Navigator.pop(sheetContext);
                            },
                          )),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }

  // ── Save ───────────────────────────────────────────────────────────────

  bool _validate() {
    if (_nameCtrl.text.trim().isEmpty) {
      _snack('Client name is required');
      return false;
    }
    if (_mobileCtrl.text.trim().length < 10) {
      _snack('Valid 10-digit mobile number is required');
      return false;
    }
    if (_estimate.clientType == 'business' &&
        _companyCtrl.text.trim().isEmpty) {
      _snack('Company name is required');
      return false;
    }
    if (_isCommercial) {
      final ind = _estimate.industrial;
      if (ind.acKw <= 0) {
        _snack('Enter the inverter capacity and quantity (AC kW)');
        return false;
      }
      if (ind.dcKw <= 0) {
        _snack('Enter the module Wp and quantity (DC kW)');
        return false;
      }
      if (ind.pricePerWatt <= 0) {
        _snack('Enter the price per watt');
        return false;
      }
    } else if (_estimate.systemId == null) {
      _snack('Please select a solar system');
      return false;
    }
    return true;
  }

  void _snack(String msg) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _saveEstimate() async {
    if (!_validate()) return;
    final hub = context.read<DataHub>();

    _estimate
      ..companyName = _companyCtrl.text.trim().isEmpty
          ? null
          : _companyCtrl.text.trim()
      ..leadName = _nameCtrl.text.trim()
      ..mobileNumber = _mobileCtrl.text.trim()
      ..description = _descriptionCtrl.text.trim().isNotEmpty
          ? _descriptionCtrl.text.trim()
          : null
      ..estimateNumber = _estimateNumberCtrl.text.trim()
      ..capacityKw = double.tryParse(_capacityCtrl.text)
      ..panelBrand = _panelCompanyCtrl.text.trim().isEmpty
          ? null
          : _panelCompanyCtrl.text.trim()
      ..panelCount = int.tryParse(_panelCountCtrl.text.trim())
      ..panelWatt = _panelWattCtrl.text.trim().isEmpty
          ? null
          : _panelWattCtrl.text.trim()
      ..gedaChargeOverride = int.tryParse(_gedaCtrl.text.trim())
      ..meterChargeOverride = int.tryParse(_meterCtrl.text.trim())
      ..pricePerKw = int.tryParse(_pricePerKwCtrl.text.trim())
      ..subsidyOverride = int.tryParse(_subsidyCtrl.text.trim())
      ..extraStructureKg = double.tryParse(_extraKgCtrl.text.trim()) ?? 0
      ..pgvclManualCharge = int.tryParse(_pgvclCtrl.text.trim())
      ..projectTitle = _projectTitleCtrl.text.trim().isEmpty
          ? null
          : _projectTitleCtrl.text.trim()
      ..siteAddress = _siteAddressCtrl.text.trim().isEmpty
          ? null
          : _siteAddressCtrl.text.trim()
      ..clientGstin = _clientGstinCtrl.text.trim().isEmpty
          ? null
          : _clientGstinCtrl.text.trim()
      ..industrial = _estimate.industrial.copyWith(
        noteStructureHeight: _noteHeightCtrl.text.trim().isEmpty
            ? _estimate.industrial.noteStructureHeight
            : _noteHeightCtrl.text.trim(),
        noteWalkways: _noteWalkwaysCtrl.text.trim().isEmpty
            ? _estimate.industrial.noteWalkways
            : _noteWalkwaysCtrl.text.trim(),
        noteFinalCapacity: _noteCapacityCtrl.text.trim().isEmpty
            ? _estimate.industrial.noteFinalCapacity
            : _noteCapacityCtrl.text.trim(),
        noteCleaning: _noteCleaningCtrl.text.trim().isEmpty
            ? _estimate.industrial.noteCleaning
            : _noteCleaningCtrl.text.trim(),
      )
      ..createdByName = context.read<AuthProvider>().currentUser?.name
      ..createdByRole = context.read<AuthProvider>().currentUser?.role;

    late EstimateRecord record;
    try {
      record = _savedRecord == null
          ? await hub.addEstimate(_estimate)
          : await hub.updateEstimate(_savedRecord!, _estimate);
      _savedRecord = record;
    } catch (e) {
      if (!mounted) return;
      _snack('Failed to save estimate: $e');
      return;
    }
    if (!mounted) return;

    // Revision mode: hand the new record back to the caller, who replaces
    // this form with the revision's preview.
    if (widget.revisionOf != null) {
      Navigator.of(context).pop(record);
      return;
    }

    // Push the review on top of the form so the back button returns here
    // (with all details still entered) for further edits.
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) =>
            QuotationPreviewScreen(record: record, master: _master!),
      ),
    );
    if (mounted) setState(() {});
  }

  // ── Build ──────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    if (!_ready) return _loadingScaffold();

    return Scaffold(
      backgroundColor: _bgSky,
      body: Column(
        children: [
          _header(),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _leadCard(),
                  _systemCard(),
                  _bomCard(),
                  _trustNote(),
                ],
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: _bottomBar(),
    );
  }

  Widget _loadingScaffold() {
    return Scaffold(
      backgroundColor: _bgSky,
      appBar: AppBar(
        backgroundColor: _navy,
        foregroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text('CREATE QUOTATION', style: _th(18, FontWeight.w700, Colors.white)),
        centerTitle: true,
      ),
      body: Center(
        child: _loadError != null
            ? Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.error_outline,
                      size: 48, color: GSColors.statusNew),
                  const SizedBox(height: 16),
                  Text('Failed to load quotation data.',
                      style: _t(15, FontWeight.w600, _navy)),
                  const SizedBox(height: 16),
                  ElevatedButton.icon(
                    onPressed: _loadMaster,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Retry'),
                    style: ElevatedButton.styleFrom(
                        backgroundColor: _navy, foregroundColor: Colors.white),
                  ),
                ],
              )
            : const CircularProgressIndicator(color: _gold),
      ),
    );
  }

  // ── Header ──

  Widget _header() {
    final top = MediaQuery.of(context).padding.top;
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF071440), Color(0xFF0B1E58), Color(0xFF0B1F5C)],
        ),
        boxShadow: [BoxShadow(color: Color(0x33000000), blurRadius: 8)],
      ),
      child: Stack(
        children: [
          Positioned(
            right: 24,
            top: -40,
            child: Container(
              width: 128,
              height: 128,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: _gold.withValues(alpha: 0.15),
                boxShadow: [
                  BoxShadow(
                      color: _gold.withValues(alpha: 0.15), blurRadius: 60),
                ],
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(20, top + 10, 20, 10),
            child: Column(
              children: [
                Row(
                  children: [
                    _circleButton(
                      icon: Icons.arrow_back_rounded,
                      onTap: () => Navigator.of(context).pop(),
                    ),
                    Expanded(
                      child: Column(
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text('Create Quotation',
                                  style: _th(20, FontWeight.w700, Colors.white,
                                      ls: -0.3)),
                              const SizedBox(width: 6),
                              _pulseDot(),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text('PM Surya Ghar 2.0',
                              style: _t(12, FontWeight.w500,
                                  const Color(0xFFBFD8F5))),
                        ],
                      ),
                    ),
                    _circleButton(
                      icon: Icons.bookmark_border_rounded,
                      gold: true,
                      onTap: _saveEstimate,
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _progressBar(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _pulseDot() => Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: _gold,
          boxShadow: [
            BoxShadow(color: _gold.withValues(alpha: 0.8), blurRadius: 8),
          ],
        ),
      );

  Widget _circleButton(
      {required IconData icon, required VoidCallback onTap, bool gold = false}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 40,
        height: 40,
        decoration: gold
            ? const BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                    colors: [_gold, _goldLight],
                    begin: Alignment.bottomLeft,
                    end: Alignment.topRight),
              )
            : BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.10),
                border: Border.all(color: Colors.white.withValues(alpha: 0.15)),
              ),
        child: Icon(icon,
            size: gold ? 20 : 22, color: gold ? _navyDark : Colors.white),
      ),
    );
  }

  Widget _progressBar() {
    final step1Done = _leadDone;
    final step2Done = _systemDone;
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(children: [
              _stepBadge('1', active: step1Done),
              const SizedBox(width: 6),
              Text('Step 1: Lead Details',
                  style: step1Done
                      ? _t(11, FontWeight.w700, _goldLight, ls: 0.4)
                      : _t(11, FontWeight.w600,
                          Colors.white.withValues(alpha: 0.7), ls: 0.4)),
            ]),
            Row(children: [
              _stepBadge('2', active: step2Done),
              const SizedBox(width: 6),
              Text('Step 2: Solar System',
                  style: step2Done
                      ? _t(11, FontWeight.w700, _goldLight, ls: 0.4)
                      : _t(11, FontWeight.w600,
                          Colors.white.withValues(alpha: 0.7), ls: 0.4)),
            ]),
          ],
        ),
        const SizedBox(height: 6),
        Container(
          height: 6,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(99),
          ),
          child: Align(
            alignment: Alignment.centerLeft,
            child: FractionallySizedBox(
              widthFactor: _progress.clamp(0.0, 1.0),
              child: Container(
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                      colors: [_gold, _goldLight, _gold]),
                  borderRadius: BorderRadius.circular(99),
                  boxShadow: [
                    BoxShadow(
                        color: _gold.withValues(alpha: 0.7), blurRadius: 8),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _stepBadge(String n, {required bool active}) => Container(
        width: 16,
        height: 16,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: active ? _gold : Colors.white.withValues(alpha: 0.2),
        ),
        child: Text(n,
            style: _th(10, FontWeight.w800,
                active ? _navyDark : Colors.white.withValues(alpha: 0.9))),
      );

  // ── Card 1: Lead Details ──

  Widget _leadCard() {
    final stage = _master!.stageById(_estimate.leadStage);
    final isIndividual = _estimate.clientType == 'individual';
    return _card(
      children: [
        _sectionHeader(
          icon: Icons.person_outline,
          title: 'Lead Details',
          subtitle: 'Customer identification & pipeline stage',
          trailing: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: const Color(0xFFECFDF3),
              borderRadius: BorderRadius.circular(99),
              border: Border.all(color: const Color(0xFFA6F4C5)),
            ),
            child: Row(children: [
              Container(
                  width: 6,
                  height: 6,
                  decoration: const BoxDecoration(
                      shape: BoxShape.circle, color: Color(0xFF12B76A))),
              const SizedBox(width: 5),
              Text('VERIFIED LEAD',
                  style: _t(9, FontWeight.w700, const Color(0xFF067647),
                      ls: 0.6)),
            ]),
          ),
        ),
        const SizedBox(height: 14),
        _lbl('Customer Category'),
        _segmented(
          children: [
            _segmentButton(
              label: 'Individual (Home)',
              icon: Icons.person,
              selected: isIndividual,
              onTap: () => setState(() => _estimate.clientType = 'individual'),
            ),
            _segmentButton(
              label: 'Business / C&I',
              icon: Icons.business,
              selected: !isIndividual,
              onTap: _selectBusiness,
            ),
          ],
        ),
        const SizedBox(height: 14),
        if (!isIndividual) ...[
          _lbl('Company Name', required: true),
          _field(
            controller: _companyCtrl,
            icon: Icons.business_center_outlined,
            hint: 'e.g. Priya & Co.',
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
        ],
        _lbl('Client Full Name', required: true),
        _field(
          controller: _nameCtrl,
          icon: Icons.person_outline,
          hint: "Enter client's legal name",
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 12),
        _lbl('Mobile Contact', required: true),
        _field(
          controller: _mobileCtrl,
          icon: Icons.phone_outlined,
          prefixText: '+91',
          hint: '10-digit number',
          keyboardType: TextInputType.phone,
          inputFormatters: [
            PhoneNumberFormatter(),
            LengthLimitingTextInputFormatter(10),
          ],
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 12),
        _lbl('Lead Pipeline Stage'),
        GestureDetector(
          onTap: _openLeadStageSelector,
          child: Container(
            padding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: _bgSky,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: _borderSky),
            ),
            child: Row(children: [
              Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: _hexToColor(stage.dotColorHex),
                      boxShadow: [
                        BoxShadow(
                            color: _hexToColor(stage.dotColorHex)
                                .withValues(alpha: 0.6),
                            blurRadius: 6),
                      ])),
              const SizedBox(width: 8),
              Expanded(
                  child: Text(stage.label,
                      style: _t(14, FontWeight.w600, _navy))),
              const Icon(Icons.expand_more, size: 18, color: _labelMuted),
            ]),
          ),
        ),
        const SizedBox(height: 12),
        _lbl('Requirement & Site Notes'),
        _notesField(
          controller: _descriptionCtrl,
          hint: 'e.g. 3-phase connection, elevated walkway framing desired.',
        ),
      ],
    );
  }

  // ── Card 2: Solar System Configuration ──

  Widget _systemCard() {
    if (_isCommercial) return _industrialCard();
    final s = _selectedPackage;
    final panels = _estimate.panelCount ?? s?.panels ?? 0;
    final cols = panels == 0 ? 0 : ((panels + 1) ~/ 2);
    final effKw = _estimate.capacityKw ?? s?.kw ?? 0;
    return _card(
      children: [
        _sectionHeader(
          icon: Icons.wb_sunny_outlined,
          title: 'Solar System Configuration',
          subtitle: 'Tier-1 Hardware & Turnkey Pricing',
          trailing: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: _gold.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(99),
              border: Border.all(color: _gold.withValues(alpha: 0.3)),
            ),
            child: Text(s?.brand ?? 'Waaree',
                style: _t(10, FontWeight.w700, const Color(0xFF8A5A00))),
          ),
        ),
        const SizedBox(height: 14),
        _lbl('Selected Package'),
        GestureDetector(
          onTap: _openSystemSelector,
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                  colors: [_bgSky, Colors.white],
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: _navy.withValues(alpha: 0.2), width: 2),
            ),
            child: Row(children: [
              Container(
                width: 42,
                height: 42,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                    color: _navy, borderRadius: BorderRadius.circular(12)),
                child: Text(
                    s == null ? '—' : '${effKw.toStringAsFixed(2)}k',
                    style: _th(13, FontWeight.w800, _gold)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(s?.label ?? 'Select a package',
                        style: _th(15, FontWeight.w800, _navy)),
                    const SizedBox(height: 2),
                    Text(
                      s == null
                          ? 'Tap to choose capacity'
                          : '${s.brandLine}  •  Rs.${_inr(s.pricePerKw)}/kW',
                      style: _t(11, FontWeight.w500, _labelMuted),
                    ),
                  ],
                ),
              ),
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                    color: _bgSky, borderRadius: BorderRadius.circular(99)),
                child: const Icon(Icons.expand_more, size: 18, color: _navy),
              ),
            ]),
          ),
        ),
        const SizedBox(height: 14),
        if (s != null)
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Stack(
              children: [
                SizedBox(
                  height: 128,
                  width: double.infinity,
                  child: FutureBuilder<String?>(
                    future: PanelImage.resolve(panels),
                    builder: (context, snap) {
                      final path = snap.data;
                      if (path == null) {
                        return Container(
                          color: _navyDark,
                          alignment: Alignment.center,
                          child: Text('$panels-panel array',
                              style: _t(12, FontWeight.w600, Colors.white70)),
                        );
                      }
                      return Image.asset(path,
                          fit: BoxFit.cover,
                          width: double.infinity,
                          errorBuilder: (_, _, _) => Container(
                                color: _navyDark,
                                alignment: Alignment.center,
                                child: Text('$panels-panel array',
                                    style: _t(12, FontWeight.w600,
                                        Colors.white70)),
                              ));
                    },
                  ),
                ),
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.bottomCenter,
                        end: Alignment.topCenter,
                        colors: [
                          _navyDark.withValues(alpha: 0.9),
                          _navyDark.withValues(alpha: 0.25),
                          Colors.transparent,
                        ],
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: 10,
                  left: 10,
                  child: _imgBadge(
                      '3D Roof Simulation • $panels Panels (2×$cols Array)'),
                ),
                if (_estimate.structureCostOverride != null)
                  Positioned(
                    bottom: 10,
                    right: 10,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: _navyDark.withValues(alpha: 0.9),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                            color: _gold.withValues(alpha: 0.4)),
                      ),
                      child: Text('Elevated GI Frame (8.5ft)',
                          style: _t(11, FontWeight.w700, _goldLight)),
                    ),
                  ),
                Positioned(
                  bottom: 10,
                  left: 10,
                  child: Text('Orientation: South (Azimuth 180° • Tilt 22°)',
                      style: _t(10, FontWeight.w500,
                          Colors.white.withValues(alpha: 0.9))),
                ),
              ],
            ),
          ),
        if (s == null)
          Container(
            height: 110,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: _bgSky,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: _borderSky),
            ),
            child: Text('Select a package to preview the array design',
                style: _t(12, FontWeight.w500, _labelMuted)),
          ),

        // Editable capacity + module count so the operator can tune a package
        // (e.g. 2.18 kW / 4 modules -> 1.80 kW / 6 modules) and have the change
        // flow through the whole quotation, not just the BOM.
        if (s != null) ...[
          const SizedBox(height: 14),
          _lbl('Capacity & Modules'),
          Row(children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _lbl('Capacity (kW)'),
                  _field(
                    controller: _capacityCtrl,
                    suffixText: 'kW',
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (v) => _applyResidentialSize(
                      kw: double.tryParse(v.trim()),
                      panels: _estimate.panelCount,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _lbl('No. of Modules'),
                  _field(
                    controller: _panelCountCtrl,
                    suffixText: 'nos',
                    keyboardType: TextInputType.number,
                    onChanged: (v) => _applyResidentialSize(
                      kw: _estimate.capacityKw,
                      panels: int.tryParse(v.trim()),
                    ),
                  ),
                ],
              ),
            ),
          ]),
          const SizedBox(height: 6),
          Text(
            'Changes apply everywhere in the quotation (cover, cost breakup, '
            'system details and array design).',
            style: _t(10.5, FontWeight.w500, _labelMuted, h: 1.35),
          ),
        ],
        const SizedBox(height: 14),
        Row(children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _lbl('Inverter Rating'),
                _field(
                  controller: _inverterKwCtrl,
                  suffixText: 'kW',
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  onChanged: (v) =>
                      _estimate.inverterKwManual = double.tryParse(v.trim()),
                ),
              ],
            ),
          ),
        ]),
        const SizedBox(height: 12),
        _lbl('AC Wiring Size'),
        _field(
          controller: _acWiringCtrl,
          suffixText: 'sq.mm',
          hint: '4.0 UV Tinned Copper',
          onChanged: (v) => _estimate.acWiringSqMm =
              v.trim().isNotEmpty ? '${v.trim()} sq.mm' : null,
        ),
        const SizedBox(height: 12),
        _lbl('DC Wiring Size'),
        _field(
          controller: _dcWiringCtrl,
          suffixText: 'sq.mm',
          hint: '4.0 UV Tinned Copper',
          onChanged: (v) => _estimate.dcWiringSqMm =
              v.trim().isNotEmpty ? '${v.trim()} sq.mm' : null,
        ),
        const SizedBox(height: 14),
        _totalPayableBanner(),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _lbl('Price per kW (incl. GST)', required: true),
                _field(
                  controller: _pricePerKwCtrl,
                  prefixText: 'Rs.',
                  keyboardType: TextInputType.number,
                  onChanged: (v) => setState(() {
                    _estimate.pricePerKw = int.tryParse(v.trim());
                    _priceCtrl.text =
                        '${((_estimate.pricePerKw ?? 0) * (_estimate.capacityKw ?? 0)).round()}';
                  }),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _lbl('Subsidy (PM Surya Ghar)'),
                _field(
                  controller: _subsidyCtrl,
                  prefixText: 'Rs.',
                  keyboardType: TextInputType.number,
                  onChanged: (v) => setState(() =>
                      _estimate.subsidyOverride = int.tryParse(v.trim())),
                ),
              ],
            ),
          ),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _lbl('Extra structure (kg) × Rs.140'),
                _field(
                  controller: _extraKgCtrl,
                  suffixText: 'kg',
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  onChanged: (v) => setState(() => _estimate.extraStructureKg =
                      double.tryParse(v.trim()) ?? 0),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _lbl('PGVCL charge (>6 kW)'),
                _field(
                  controller: _pgvclCtrl,
                  prefixText: 'Rs.',
                  hint: 'Auto below 6 kW',
                  keyboardType: TextInputType.number,
                  onChanged: (v) => setState(() =>
                      _estimate.pgvclManualCharge = int.tryParse(v.trim())),
                ),
              ],
            ),
          ),
        ]),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          value: _estimate.is3phase,
          activeThumbColor: _gold,
          title: const Text('3 Phase connection (adds Rs.1,960 up to 6 kW)',
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
          onChanged: (v) => setState(() => _estimate.is3phase = v),
        ),
        const SizedBox(height: 6),
        _lbl('Quotation Language'),
        _segmented(children: [
          _segmentButton(
            label: 'English',
            selected: _estimate.language == 'en',
            onTap: () => setState(() => _estimate.language = 'en'),
          ),
          _segmentButton(
            label: 'ગુજરાતી',
            selected: _estimate.language == 'gu',
            onTap: () => setState(() => _estimate.language = 'gu'),
          ),
        ]),
      ],
    );
  }

  /// Commercial / C&I system details — entered manually (no package, no array
  /// image, no subsidy).
  Widget _industrialCard() {
    final ind = _estimate.industrial;
    final res = IndustrialPricing.compute(ind);
    return _card(
      children: [
        _sectionHeader(
          icon: Icons.factory_outlined,
          title: 'Industrial System',
          subtitle: 'Inverter + module sizing drives AC / DC capacity',
          trailing: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: _gold.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(99),
              border: Border.all(color: _gold.withValues(alpha: 0.3)),
            ),
            child: Text('INDUSTRIAL',
                style: _t(10, FontWeight.w700, const Color(0xFF8A5A00))),
          ),
        ),
        const SizedBox(height: 14),
        _lbl('Roof Type'),
        _segmented(children: [
          for (final r in const ['RCC', 'TIN', 'DOME'])
            _segmentButton(
              label: r,
              selected: ind.roofType == r,
              onTap: () => _setIndustrial(industrial: ind.copyWith(roofType: r)),
            ),
        ]),
        const SizedBox(height: 12),
        _lbl('Connection Phase'),
        _segmented(children: [
          _segmentButton(
            label: 'Single Phase',
            selected: ind.phase == 'single',
            onTap: () =>
                _setIndustrial(industrial: ind.copyWith(phase: 'single')),
          ),
          _segmentButton(
            label: 'Three Phase',
            selected: ind.phase == 'three',
            onTap: () =>
                _setIndustrial(industrial: ind.copyWith(phase: 'three')),
          ),
        ]),
        const SizedBox(height: 14),
        _lbl('Inverter Capacity'),
        Row(children: [
          Expanded(
            flex: 3,
            child: _IndField(
              value: ind.inverterKw,
              suffix: 'kW',
              decimal: true,
              hint: 'Capacity',
              onChanged: (v) => _setIndustrial(
                  industrial: ind.copyWith(inverterKw: v ?? 0)),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 2,
            child: _IndField(
              value: ind.inverterQty,
              suffix: 'Qty',
              hint: 'Qty',
              onChanged: (v) => _setIndustrial(
                  industrial: ind.copyWith(inverterQty: v?.round() ?? 0)),
            ),
          ),
          const SizedBox(width: 8),
          _capBadge('AC', '${res.acKw.toStringAsFixed(2)} kW'),
        ]),
        const SizedBox(height: 14),
        _lbl('System Size (quick set)', required: true),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final kw in const [3, 5, 10, 25, 50, 100, 150, 180, 200, 300])
              _kwChip(kw),
          ],
        ),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
            flex: 3,
            child: _IndField(
              value: _targetKw,
              suffix: 'kW DC',
              decimal: true,
              hint: 'Type any capacity',
              onChanged: (v) => setState(() => _targetKw = v),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 2,
            child: GestureDetector(
              onTap: () => _applyTargetKw(_targetKw),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 12),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [_gold, _goldLight]),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Center(
                  child: Text('Set Size',
                      style: _th(12, FontWeight.w800, _navyDark)),
                ),
              ),
            ),
          ),
        ]),
        const SizedBox(height: 6),
        Text(
          'Sets the module quantity from your chosen DC capacity '
          '(rounded to whole modules).',
          style: _t(10, FontWeight.w500, _labelMuted, h: 1.35),
        ),
        const SizedBox(height: 14),
        _lbl('Solar Module'),
        Row(children: [
          Expanded(
            flex: 3,
            child: _IndField(
              value: ind.moduleWp,
              suffix: 'Wp',
              hint: 'Module Wp',
              onChanged: (v) {
                _setIndustrial(
                    industrial: ind.copyWith(moduleWp: v?.round() ?? 0));
              },
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 2,
            child: _IndField(
              value: ind.moduleQty,
              suffix: 'Nos',
              hint: 'Qty',
              onChanged: (v) {
                _setIndustrial(
                    industrial: ind.copyWith(moduleQty: v?.round() ?? 0));
              },
            ),
          ),
          const SizedBox(width: 8),
          _capBadge('DC', '${res.dcKw.toStringAsFixed(2)} kW'),
        ]),
        if (ind.dcKw > 0 && ind.acKw > 0) ...[
          const SizedBox(height: 6),
          _dcAcHint(res),
        ],

        const SizedBox(height: 14),
        _lbl('Price Per Watt (ex-GST)', required: true),
        _IndField(
          value: ind.pricePerWatt,
          suffix: 'Rs./W',
          decimal: true,
          hint: 'e.g. 23.10',
          onChanged: (v) =>
              _setIndustrial(industrial: ind.copyWith(pricePerWatt: v ?? 0)),
        ),
        const SizedBox(height: 14),
        _indSummaryBanner(res),
        const SizedBox(height: 14),
        _lbl('Project Title (optional)'),
        _field(
          controller: _projectTitleCtrl,
          hint: 'e.g. 180 kW Industrial Solar Project',
          onChanged: (v) {
            _titleManuallyEdited = true;
            _estimate.projectTitle = v.trim().isEmpty ? null : v.trim();
          },
        ),
        const SizedBox(height: 12),
        _lbl('Site Address'),
        _field(
          controller: _siteAddressCtrl,
          hint: 'Plant / factory site address',
          onChanged: (v) =>
              _estimate.siteAddress = v.trim().isEmpty ? null : v.trim(),
        ),
        const SizedBox(height: 12),
        _lbl('Client GSTIN (optional)'),
        _field(
          controller: _clientGstinCtrl,
          hint: 'e.g. 24ABCDE1234F1Z5',
          onChanged: (v) =>
              _estimate.clientGstin = v.trim().isEmpty ? null : v.trim(),
        ),
        const SizedBox(height: 14),
        _lbl('Quotation Language'),
        _segmented(children: [
          _segmentButton(
            label: 'English',
            selected: _estimate.language == 'en',
            onTap: () => setState(() => _estimate.language = 'en'),
          ),
          _segmentButton(
            label: 'ગુજરાતી',
            selected: _estimate.language == 'gu',
            onTap: () => setState(() => _estimate.language = 'gu'),
          ),
        ]),
        const SizedBox(height: 16),
        // ── Government duties & fees ──
        _indSection(
          title: 'Government Duties & Fees',
          subtitle: 'Shown separately below the system price',
          initiallyExpanded: true,
          children: [
            _indPair(
              'GEDA Registration',
              _IndField(
                value: ind.gedaCharge.toDouble(),
                prefix: 'Rs.',
                onChanged: (v) => _setIndustrial(
                    industrial: ind.copyWith(gedaCharge: v?.round() ?? 0)),
              ),
              'PGVCL Connectivity',
              _IndField(
                value: ind.pgvclCharge.toDouble(),
                prefix: 'Rs.',
                onChanged: (v) => _setIndustrial(
                    industrial: ind.copyWith(pgvclCharge: v?.round() ?? 0)),
              ),
            ),
            _indPair(
              'Meter Charges',
              _IndField(
                value: ind.meterCharge.toDouble(),
                prefix: 'Rs.',
                onChanged: (v) => _setIndustrial(
                    industrial: ind.copyWith(meterCharge: v?.round() ?? 0)),
              ),
              'Structure Cost',
              _IndField(
                value: ind.structureCost.toDouble(),
                prefix: 'Rs.',
                onChanged: (v) => _setIndustrial(
                    industrial: ind.copyWith(structureCost: v?.round() ?? 0)),
              ),
            ),
            _lbl('Stamp & Franking'),
            _IndField(
              value: ind.stampCharge.toDouble(),
              prefix: 'Rs.',
              onChanged: (v) => _setIndustrial(
                  industrial: ind.copyWith(stampCharge: v?.round() ?? 0)),
            ),
          ],
        ),
        const SizedBox(height: 10),
        // ── Commercial terms ──
        _indSection(
          title: 'Commercial Terms',
          subtitle: 'Validity, delivery & payment schedule',
          initiallyExpanded: true,
          children: [
            _indPair(
              'Validity (days)',
              _IndField(
                value: ind.validityDays.toDouble(),
                suffix: 'days',
                onChanged: (v) => _setIndustrial(
                    industrial: ind.copyWith(validityDays: v?.round() ?? 0)),
              ),
              'Delivery (weeks)',
              _IndField(
                value: ind.deliveryWeeks.toDouble(),
                suffix: 'weeks',
                onChanged: (v) => _setIndustrial(
                    industrial: ind.copyWith(deliveryWeeks: v?.round() ?? 0)),
              ),
            ),
            _lbl('Payment Term 1'),
            _field(
              controller: _pay1Ctrl,
              hint: 'e.g. 80% Advance',
              onChanged: (v) => _setIndustrial(
                  industrial: ind.copyWith(paymentTerm1: v)),
            ),
            const SizedBox(height: 10),
            _lbl('Payment Term 2'),
            _field(
              controller: _pay2Ctrl,
              hint: 'e.g. 20% After Installation',
              onChanged: (v) => _setIndustrial(
                  industrial: ind.copyWith(paymentTerm2: v)),
            ),
            const SizedBox(height: 10),
            _lbl('Payment Term 3 (optional)'),
            _field(
              controller: _pay3Ctrl,
              hint: 'e.g. Retention against commissioning',
              onChanged: (v) => _setIndustrial(
                  industrial: ind.copyWith(paymentTerm3: v)),
            ),
          ],
        ),
        const SizedBox(height: 10),
        // ── Financial analysis ──
        _indSection(
          title: 'Financial Analysis',
          subtitle: 'Payback, depreciation & generation assumptions',
          children: [
            _indPair(
              'Depreciation %',
              _IndField(
                value: ind.depreciationPct,
                suffix: '%',
                decimal: true,
                onChanged: (v) => _setIndustrial(
                    industrial: ind.copyWith(depreciationPct: v ?? 0)),
              ),
              'Tax Rate %',
              _IndField(
                value: ind.taxPct,
                suffix: '%',
                decimal: true,
                onChanged: (v) => _setIndustrial(
                    industrial: ind.copyWith(taxPct: v ?? 0)),
              ),
            ),
            _indPair(
              'Generation (kWh/kW/yr)',
              _IndField(
                value: ind.generationPerKwYear,
                decimal: true,
                onChanged: (v) => _setIndustrial(
                    industrial: ind.copyWith(generationPerKwYear: v ?? 0)),
              ),
              'Degradation %',
              _IndField(
                value: ind.degradationPct,
                suffix: '%',
                decimal: true,
                onChanged: (v) => _setIndustrial(
                    industrial: ind.copyWith(degradationPct: v ?? 0)),
              ),
            ),
            _indPair(
              'Electricity Tariff',
              _IndField(
                value: ind.tariff,
                prefix: 'Rs.',
                decimal: true,
                onChanged: (v) =>
                    _setIndustrial(industrial: ind.copyWith(tariff: v ?? 0)),
              ),
              'Escalation %',
              _IndField(
                value: ind.escalationPct,
                suffix: '%',
                decimal: true,
                onChanged: (v) => _setIndustrial(
                    industrial: ind.copyWith(escalationPct: v ?? 0)),
              ),
            ),
            _indPair(
              'Non-working Days',
              _IndField(
                value: ind.nonWorkingDays.toDouble(),
                onChanged: (v) => _setIndustrial(
                    industrial: ind.copyWith(nonWorkingDays: v?.round() ?? 0)),
              ),
              'Loss / Unit',
              _IndField(
                value: ind.lossPerUnit,
                prefix: 'Rs.',
                decimal: true,
                onChanged: (v) => _setIndustrial(
                    industrial: ind.copyWith(lossPerUnit: v ?? 0)),
              ),
            ),
            _indPair(
              'Units / kW / Day',
              _IndField(
                value: ind.unitsPerKwDay,
                decimal: true,
                onChanged: (v) => _setIndustrial(
                    industrial: ind.copyWith(unitsPerKwDay: v ?? 0)),
              ),
              'O&M Rs./kW/yr',
              _IndField(
                value: ind.omPerKwYear,
                decimal: true,
                onChanged: (v) => _setIndustrial(
                    industrial: ind.copyWith(omPerKwYear: v ?? 0)),
              ),
            ),
            _indPair(
              'O&M Escalation %',
              _IndField(
                value: ind.omEscalationPct,
                suffix: '%',
                decimal: true,
                onChanged: (v) => _setIndustrial(
                    industrial: ind.copyWith(omEscalationPct: v ?? 0)),
              ),
              'Interest %',
              _IndField(
                value: ind.interestPct,
                suffix: '%',
                decimal: true,
                onChanged: (v) => _setIndustrial(
                    industrial: ind.copyWith(interestPct: v ?? 0)),
              ),
            ),
            _indPair(
              'Inverter Replace Yr',
              _IndField(
                value: ind.inverterReplaceYear.toDouble(),
                onChanged: (v) => _setIndustrial(industrial: ind.copyWith(
                    inverterReplaceYear: v?.round() ?? 0)),
              ),
              'Replace Cost',
              _IndField(
                value: ind.inverterReplaceCost.toDouble(),
                prefix: 'Rs.',
                onChanged: (v) => _setIndustrial(industrial: ind.copyWith(
                    inverterReplaceCost: v?.round() ?? 0)),
              ),
            ),
            _lbl('Cash Flow Horizon (years)'),
            _IndField(
              value: ind.cashFlowYears.toDouble(),
              suffix: 'years',
              onChanged: (v) => _setIndustrial(
                  industrial: ind.copyWith(cashFlowYears: v?.round() ?? 25)),
            ),
            const SizedBox(height: 12),
            _lbl('Charge Interest On Outstanding'),
            _segmented(children: [
              _segmentButton(
                label: 'No',
                selected: !ind.chargeInterest,
                onTap: () => _setIndustrial(
                    industrial: ind.copyWith(chargeInterest: false)),
              ),
              _segmentButton(
                label: 'Yes',
                selected: ind.chargeInterest,
                onTap: () => _setIndustrial(
                    industrial: ind.copyWith(chargeInterest: true)),
              ),
            ]),
          ],
        ),
        const SizedBox(height: 10),
        // ── Additional notes ──
        _indSection(
          title: 'Additional Notes',
          subtitle: 'Printed on the commercial offer page',
          children: [
            _lbl('1. Offer Validity (days)'),
            _IndField(
              value: ind.validityDays.toDouble(),
              suffix: 'days',
              hint: 'e.g. 15',
              onChanged: (v) => _setIndustrial(
                  industrial: ind.copyWith(validityDays: v?.round() ?? 0)),
            ),
            const SizedBox(height: 10),
            _lbl('2. Structure Height Consideration'),
            _field(
              controller: _noteHeightCtrl,
              hint: 'Structure height / ground clearance',
              onChanged: (v) => _setIndustrial(
                  industrial: ind.copyWith(noteStructureHeight: v)),
            ),
            const SizedBox(height: 10),
            _lbl('3. Walkways / Safety Railings'),
            _field(
              controller: _noteWalkwaysCtrl,
              hint: 'Included or not included',
              onChanged: (v) => _setIndustrial(
                  industrial: ind.copyWith(noteWalkways: v)),
            ),
            const SizedBox(height: 10),
            _lbl('4. Final Capacity Note'),
            _field(
              controller: _noteCapacityCtrl,
              hint: 'Capacity may vary during engineering',
              onChanged: (v) => _setIndustrial(
                  industrial: ind.copyWith(noteFinalCapacity: v)),
            ),
            const SizedBox(height: 10),
            _lbl('5. Panel Cleaning System / Piping'),
            _field(
              controller: _noteCleaningCtrl,
              hint: 'Included or extra as actual',
              onChanged: (v) => _setIndustrial(
                  industrial: ind.copyWith(noteCleaning: v)),
            ),
          ],
        ),
        const SizedBox(height: 10),
        // ── CO₂ ──
        _indSection(
          title: 'CO₂ Impact',
          subtitle: 'Environment page figures',
          children: [
            _indPair(
              'Generation (kWh/kW/yr)',
              _IndField(
                value: ind.co2GenPerKwYear,
                decimal: true,
                onChanged: (v) => _setIndustrial(
                    industrial: ind.copyWith(co2GenPerKwYear: v ?? 0)),
              ),
              'CO₂ kg / kWh',
              _IndField(
                value: ind.co2KgPerKwh,
                decimal: true,
                onChanged: (v) => _setIndustrial(
                    industrial: ind.copyWith(co2KgPerKwh: v ?? 0)),
              ),
            ),
            _indPair(
              'System Lifespan (yrs)',
              _IndField(
                value: ind.co2LifespanYears.toDouble(),
                onChanged: (v) => _setIndustrial(industrial: ind.copyWith(
                    co2LifespanYears: v?.round() ?? 25)),
              ),
              'kg CO₂ / Tree / yr',
              _IndField(
                value: ind.co2KgPerTree,
                decimal: true,
                onChanged: (v) => _setIndustrial(
                    industrial: ind.copyWith(co2KgPerTree: v ?? 0)),
              ),
            ),
            _lbl('Tonnes CO₂ / Car / yr'),
            _IndField(
              value: ind.co2TonnesPerCar,
              decimal: true,
              onChanged: (v) => _setIndustrial(
                  industrial: ind.copyWith(co2TonnesPerCar: v ?? 0)),
            ),
          ],
        ),
      ],
    );
  }

  /// Switches the quote to a business / industrial quote. Everything starts
  /// blank: no capacity, no price, no charges are ever pre-filled.
  void _selectBusiness() {
    setState(() {
      _estimate.clientType = 'business';
      _estimate.systemId = null;
    });
  }

  Widget _kwChip(int kw) {
    final selected = _estimate.industrial.dcKw.round() == kw;
    return GestureDetector(
      onTap: () {
        _targetKw = kw.toDouble();
        _applyTargetKw(kw.toDouble());
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? _navy : _bgSky,
          borderRadius: BorderRadius.circular(99),
          border: Border.all(color: selected ? _navy : _borderSky),
        ),
        child: Text('$kw kW',
            style: _t(12, FontWeight.w700, selected ? Colors.white : _navy)),
      ),
    );
  }

  /// Sets the module count so that `moduleWp x qty` is closest to
  /// `targetKw x 1000`.
  void _applyTargetKw(double? targetKw) {
    final ind = _estimate.industrial;
    if (targetKw == null || targetKw <= 0 || ind.moduleWp <= 0) {
      _snack('Choose a capacity and a module Wp first');
      return;
    }
    final qty = IndustrialInputs.modulesForTargetKw(targetKw, ind.moduleWp);
    if (qty <= 0) {
      _snack('Could not compute modules for ${targetKw.toStringAsFixed(1)} kW');
      return;
    }
    _setIndustrial(industrial: ind.copyWith(moduleQty: qty));
    _targetKw = targetKw;
  }

  /// Warns when the DC/AC ratio is outside the healthy 1.0-1.3 band, which is
  /// the usual cause of "my 180 kW quote came out as 99 kW".
  Widget _dcAcHint(IndustrialResult res) {
    final ratio = (res.acKw > 0) ? res.dcKw / res.acKw : 0.0;
    final ok = ratio >= 1.0 && ratio <= 1.3;
    final color = ok ? const Color(0xFF067647) : const Color(0xFFB54708);
    final bg = ok ? const Color(0xFFECFDF3) : const Color(0xFFFFFAEB);
    final border = ok ? const Color(0xFFA6F4C5) : const Color(0xFFF5D98F);
    final msg = ok
        ? 'DC/AC ratio ${ratio.toStringAsFixed(2)} — healthy.'
        : ratio < 1.0
            ? 'DC/AC ratio ${ratio.toStringAsFixed(2)} — inverter is larger than '
                'the array. Increase module quantity or reduce inverter size.'
            : 'DC/AC ratio ${ratio.toStringAsFixed(2)} — over 1.3. Check module '
                'and inverter sizing.';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: border),
      ),
      child: Row(children: [
        Icon(ok ? Icons.check_circle_outline : Icons.warning_amber_rounded,
            size: 15, color: color),
        const SizedBox(width: 7),
        Expanded(
          child: Text(msg, style: _t(10.5, FontWeight.w600, color, h: 1.35)),
        ),
      ]),
    );
  }

  void _setIndustrial({required IndustrialInputs industrial}) {
    setState(() {
      _estimate.industrial = industrial;
      _estimate.capacityKw = industrial.dcKw;
      _capacityCtrl.text = industrial.dcKw.toStringAsFixed(2);
      _estimate.panelWatt = '${industrial.moduleWp}';
      _estimate.panelCount = industrial.moduleQty;
      _estimate.inverterKwManual = industrial.inverterKw;
      _panelCountCtrl.text = '${industrial.moduleQty}';
      _panelWattCtrl.text = '${industrial.moduleWp}';
      _inverterKwCtrl.text = industrial.inverterKw.toStringAsFixed(2);
      _syncAutoTitle(industrial.dcKw);
    });
  }

  /// Keeps the project title in step with the DC capacity while the user has
  /// not typed a custom title. Once edited by hand the flag flips and the
  /// title is left alone.
  void _syncAutoTitle(double dcKw) {
    if (_titleManuallyEdited) return;
    final auto = dcKw > 0
        ? '${dcKw.toStringAsFixed(2)} kW Industrial Solar Project'
        : '';
    _projectTitleCtrl.text = auto;
    _estimate.projectTitle = auto.isEmpty ? null : auto;
  }

  Widget _capBadge(String label, String value) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        decoration: BoxDecoration(
          color: _navy.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: _borderSky),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label, style: _t(8, FontWeight.w800, _labelMuted, ls: 0.6)),
            Text(value, style: _t(10.5, FontWeight.w800, _navy)),
          ],
        ),
      );

  Widget _indSummaryBanner(IndustrialResult res) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
            colors: [_bgSky, Color(0xFFE2EFFF), _bgSky],
            begin: Alignment.centerLeft,
            end: Alignment.centerRight),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _navy.withValues(alpha: 0.15)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('TOTAL PRICE (incl. GST)', style: _t(11, FontWeight.w700, _navy, ls: 0.5)),
          const SizedBox(height: 2),
          Text('Rs.${_inr(res.grandTotal.round())}',
              style: _th(22, FontWeight.w800, _navy)),
          const SizedBox(height: 6),
          _miniRow('Project cost (ex-GST)', res.projectCost.round()),
          _miniRow('GST 5% (70%)', res.gstA.round()),
          _miniRow('GST 18% (30%)', res.gstB.round()),
          _miniRow('Govt duties & fees', res.govtDuties.round()),
          const Divider(height: 14),
          _indStatRow('Payback (with depreciation)',
              '${res.paybackWithDep.toStringAsFixed(1)} yrs'),
          _indStatRow('Payback (without depreciation)',
              '${res.paybackWithoutDep.toStringAsFixed(1)} yrs'),
          _miniRow('Tax saved (5 yr)', res.totalTaxSaving.round()),
        ],
      ),
    );
  }

  Widget _indStatRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1.5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
              child: Text(label, style: _t(11, FontWeight.w500, _labelMuted))),
          Text(value, style: _t(11, FontWeight.w800, _navy)),
        ],
      ),
    );
  }

  Widget _indSection({
    required String title,
    required String subtitle,
    required List<Widget> children,
    bool initiallyExpanded = false,
  }) {
    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: Container(
        decoration: BoxDecoration(
          color: _bgSky.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _borderSky),
        ),
        child: ExpansionTile(
          initiallyExpanded: initiallyExpanded,
          tilePadding: const EdgeInsets.symmetric(horizontal: 12),
          childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          iconColor: _navy,
          collapsedIconColor: _labelMuted,
          title: Text(title, style: _th(13, FontWeight.w700, _navy)),
          subtitle: Text(subtitle, style: _t(10, FontWeight.w500, _labelMuted)),
          children: children,
        ),
      ),
    );
  }

  Widget _indPair(String l1, Widget f1, String l2, Widget f2) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [_lbl(l1), f1],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [_lbl(l2), f2],
            ),
          ),
        ],
      ),
    );
  }

  Widget _imgBadge(String text) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: _navyDark.withValues(alpha: 0.85),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
        ),
        child: Row(children: [
          Container(
              width: 8,
              height: 8,
              decoration:
                  const BoxDecoration(shape: BoxShape.circle, color: _gold)),
          const SizedBox(width: 6),
          Text(text, style: _th(11, FontWeight.w700, Colors.white)),
        ]),
      );

  Widget _totalPayableBanner() {
    final pkg = _selectedPackage;
    final cost = OxenPricing.compute(e: _estimate, pkg: pkg);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
            colors: [_bgSky, Color(0xFFE2EFFF), _bgSky],
            begin: Alignment.centerLeft,
            end: Alignment.centerRight),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _navy.withValues(alpha: 0.15)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('NET COST',
                    style: _t(11, FontWeight.w700, _navy, ls: 0.5)),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                    color: const Color(0xFFD1FADF),
                    borderRadius: BorderRadius.circular(99)),
                child: Text('After Subsidy Rs.${_inr(cost.net)}',
                    style: _t(10, FontWeight.w700, const Color(0xFF067647))),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text('Rs.${_inr(cost.net)}',
              style: _th(22, FontWeight.w800, _navy)),
          const SizedBox(height: 6),
          _miniRow('System (incl. GST)', cost.amount),
          _miniRow('GST 5% (70%)', cost.gstA),
          _miniRow('GST 18% (30%)', cost.gstB),
          _miniRow(
              'PGVCL meter',
              cost.meterCharge,
              suffix: cost.kw > 6 ? '(manual/actual)' : '(included)'),
          if (cost.threePhaseExtra > 0)
            _miniRow('3-phase meter charge', cost.threePhaseExtra),
          if (cost.extraStructure > 0)
            _miniRow('Extra structure (${_estimate.extraStructureKg.toStringAsFixed(0)} kg)',
                cost.extraStructure),
          _miniRow('Subsidy', -cost.subsidy),
        ],
      ),
    );
  }

  Widget _miniRow(String label, int value, {String? suffix}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1.5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: Text(
                suffix == null ? label : '$label $suffix',
                style: _t(11, FontWeight.w500, _labelMuted)),
          ),
          Text('${value < 0 ? '-' : ''}Rs.${_inr(value.abs())}',
              style: _t(11, FontWeight.w700, _navy)),
        ],
      ),
    );
  }

  // ── Card 3: Additional Line Items ──

  // ── Card 3: Bill of Materials ──

  Widget _bomCard() {
    final lines = _estimate.bomLines;
    return _card(children: [
      _sectionHeader(
        icon: Icons.inventory_2_outlined,
        title: 'Bill of Materials',
        subtitle: 'Choose materials & quantities used in the quotation',
        trailing: GestureDetector(
          onTap: _addBomMaterial,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              gradient: const LinearGradient(colors: [_gold, _goldLight]),
              borderRadius: BorderRadius.circular(99),
              boxShadow: [
                BoxShadow(color: _gold.withValues(alpha: 0.4), blurRadius: 8),
              ],
            ),
            child: Row(children: [
              const Icon(Icons.add, size: 16, color: _navyDark),
              const SizedBox(width: 4),
              Text('Add Material', style: _th(12, FontWeight.w800, _navyDark)),
            ]),
          ),
        ),
      ),
      const SizedBox(height: 12),
      Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: _bgSky.withValues(alpha: 0.9),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _borderSky),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Icon(Icons.info, size: 16, color: _gold),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Set the quantity for each material. Unit is detected automatically; brand is pre-filled and can be set when adding a new material.',
              style: _t(11, FontWeight.w500, _labelMuted, h: 1.4),
            ),
          ),
        ]),
      ),
      const SizedBox(height: 12),
      if (lines.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Text('No materials yet — tap "Add Material".',
              style: _t(12, FontWeight.w500, _labelMuted)),
        )
      else
        ...lines.asMap().entries.map((e) => _bomRow(e.value, e.key)),
    ]);
  }

  Widget _bomRow(BomLine l, int index) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _bgSky.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _borderSky.withValues(alpha: 0.9)),
      ),
      child: Row(children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l.name, style: _th(13, FontWeight.w700, _navy)),
              const SizedBox(height: 2),
              Text(
                '${l.unit}  •  ${l.brand.trim().isEmpty ? 'As per standard' : l.brand}',
                style: _t(11, FontWeight.w500, _labelMuted),
              ),
            ],
          ),
        ),
        _qtyBtn(Icons.remove_rounded, () {
          if (l.qty > 1) setState(() => _setBomQty(l, l.qty - 1));
        }),
        SizedBox(
          width: 34,
          child: Text('${l.qty}',
              textAlign: TextAlign.center,
              style: _t(14, FontWeight.w700, _navy)),
        ),
        _qtyBtn(Icons.add_rounded, () => setState(() => _setBomQty(l, l.qty + 1))),
        const SizedBox(width: 6),
        _qtyBtn(Icons.edit_outlined, () => _addBomMaterial(index)),
        const SizedBox(width: 6),
        GestureDetector(
          onTap: () => setState(() => _estimate.bomLines.removeAt(index)),
          child: Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: const Color(0xFFFEF3F2),
              shape: BoxShape.circle,
              border: Border.all(color: const Color(0xFFFECDCA)),
            ),
            child: const Icon(Icons.delete_outline,
                size: 16, color: Color(0xFFF04438)),
          ),
        ),
      ]),
    );
  }

  /// Sets a BOM line quantity. For the residential solar-panel line this is
  /// also the module count, so keep [_estimate.panelCount] (and the field) in
  /// sync — otherwise editing here would only change the BOM page.
  void _setBomQty(BomLine l, int qty) {
    final q = qty < 1 ? 1 : qty;
    l.qty = q;
    if (!_isCommercial &&
        l.name.toLowerCase().contains('solar panel')) {
      _estimate.panelCount = q;
      final pText = '$q';
      if (_panelCountCtrl.text != pText) _panelCountCtrl.text = pText;
    }
  }

  Widget _qtyBtn(IconData icon, VoidCallback onTap) => GestureDetector(
        onTap: onTap,
        child: Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(9),
            border: Border.all(color: _borderSky),
          ),
          child: Icon(icon, size: 16, color: _navy),
        ),
      );

  void _addBomMaterial([int? index]) {
    final editing = index != null;
    final existing = editing ? _estimate.bomLines[index] : null;
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final qtyCtrl = TextEditingController(text: '${existing?.qty ?? 1}');
    final brandCtrl = TextEditingController(text: existing?.brand ?? '');

    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(editing ? 'Edit Material' : 'Add Material',
            style: _th(18, FontWeight.w700, _navy)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(
                  labelText: 'Material name',
                  hintText: 'e.g. DC Cable 6 sq.mm'),
            ),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(
                child: TextField(
                  controller: qtyCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Quantity'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: brandCtrl,
                  decoration: const InputDecoration(
                      labelText: 'Brand', hintText: 'e.g. POLYCAB'),
                ),
              ),
            ]),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: Text('Unit is added automatically.',
                  style: _t(11, FontWeight.w500, _labelMuted)),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
                backgroundColor: _gold, foregroundColor: _navyDark),
            onPressed: () {
              final name = nameCtrl.text.trim();
              if (name.isEmpty) return;
              final qty = int.tryParse(qtyCtrl.text.trim()) ?? 1;
              final brand = brandCtrl.text.trim();
              setState(() {
                if (editing) {
                  existing!
                    ..name = name
                    ..qty = qty < 1 ? 1 : qty
                    ..brand = brand.isEmpty ? _autoBrand(name) : brand;
                } else {
                  _estimate.bomLines.add(BomLine(
                    name: name,
                    qty: qty < 1 ? 1 : qty,
                    unit: _unitFor(name),
                    brand: brand.isEmpty ? _autoBrand(name) : brand,
                  ));
                }
              });
              Navigator.pop(context);
            },
            child: Text(editing ? 'Save' : 'Add'),
          ),
        ],
      ),
    );
  }

  static String _unitFor(String name) {
    final n = name.toLowerCase();
    if (n.contains('cable') ||
        n.contains('wire') ||
        n.contains('conductor') ||
        n.contains('mtr')) {
      return 'mtr';
    }
    if (n.contains('registration') ||
        n.contains('application') ||
        n.contains('net meter')) {
      return 'set';
    }
    if (n.contains('structure') ||
        n.contains('pipe') ||
        n.contains('frame') ||
        n.contains('channel')) {
      return 'Set';
    }
    return 'Nos';
  }

  static String _autoBrand(String name) {
    final n = name.toLowerCase();
    if (n.contains('cable') || n.contains('wire') || n.contains('mc4')) {
      return 'POLYCAB';
    }
    if (n.contains('earthing')) return 'Copper Bonded';
    if (n.contains('net meter')) return 'PGVCL';
    if (n.contains('geda')) return 'GEDA';
    return '';
  }

  Widget _trustNote() => Padding(
        padding: const EdgeInsets.only(top: 4, bottom: 4),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.verified_outlined,
                size: 14, color: GSColors.green600),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                'PGVCL Net-metering & 30-Year Performance Warranty Guaranteed',
                textAlign: TextAlign.center,
                style: _t(11, FontWeight.w600, _labelMuted),
              ),
            ),
          ],
        ),
      );

  // ── Bottom action bar ──

  Widget _bottomBar() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.94),
        border:
            Border(top: BorderSide(color: _borderSky.withValues(alpha: 0.9))),
        boxShadow: [
          BoxShadow(
              color: _navy.withValues(alpha: 0.10),
              blurRadius: 20,
              offset: const Offset(0, -8)),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              GestureDetector(
                onTap: _saveEstimate,
                child: Container(
                  height: 50,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                        colors: [_gold, _goldLight, _goldHover]),
                    borderRadius: BorderRadius.circular(16),
                    border:
                        Border.all(color: _goldLight.withValues(alpha: 0.6)),
                    boxShadow: [
                      BoxShadow(
                          color: _gold.withValues(alpha: 0.45),
                          blurRadius: 24,
                          offset: const Offset(0, 8)),
                    ],
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.check_circle_rounded,
                          size: 22, color: _navyDark),
                      const SizedBox(width: 8),
                      Text('Create Quotation',
                          style: _th(15, FontWeight.w800, _navyDark,
                              ls: -0.2)),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Prices last updated ${GSTax.pricesLastUpdated}  •  Gujarat Discom Tariff Verified',
                style: _t(11, FontWeight.w500, _labelMuted),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Shared building blocks ──

  Widget _card({required List<Widget> children}) => Container(
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: Colors.white.withValues(alpha: 0.6)),
          boxShadow: [
            BoxShadow(
                color: _navy.withValues(alpha: 0.06),
                blurRadius: 24,
                offset: const Offset(0, 8),
                spreadRadius: -4),
            BoxShadow(
                color: _navy.withValues(alpha: 0.04),
                blurRadius: 6,
                offset: const Offset(0, 2)),
          ],
        ),
        child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
      );

  Widget _sectionHeader({
    required IconData icon,
    required String title,
    required String subtitle,
    Widget? trailing,
  }) =>
      Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: _bgSky,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _skyField),
            ),
            child: Icon(icon, size: 19, color: _navy),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: _th(16, FontWeight.w700, _navy)),
                const SizedBox(height: 2),
                Text(subtitle, style: _t(11, FontWeight.w500, _labelMuted)),
              ],
            ),
          ),
          if (trailing != null) trailing,
        ],
      );

  Widget _lbl(String s, {bool required = false}) => Padding(
        padding: const EdgeInsets.only(bottom: 7),
        child: Text.rich(
          TextSpan(
            text: s.toUpperCase(),
            style: _t(11, FontWeight.w700, _labelMuted, ls: 0.6),
            children: [
              if (required)
                TextSpan(
                    text: ' *',
                    style: _t(11, FontWeight.w700, const Color(0xFFF43F5E))),
            ],
          ),
        ),
      );

  Widget _field({
    required TextEditingController controller,
    IconData? icon,
    String? hint,
    String? prefixText,
    String? suffixText,
    bool readOnly = false,
    bool bold = false,
    bool big = false,
    int maxLines = 1,
    TextInputType? keyboardType,
    List<TextInputFormatter>? inputFormatters,
    ValueChanged<String>? onChanged,
  }) {
    return TextFormField(
      controller: controller,
      readOnly: readOnly,
      maxLines: maxLines,
      keyboardType: keyboardType,
      inputFormatters: inputFormatters,
      onChanged: onChanged,
      textAlignVertical:
          maxLines > 1 ? TextAlignVertical.top : TextAlignVertical.center,
      style: big
          ? _th(18, FontWeight.w800, _navy)
          : _t(14, bold ? FontWeight.w700 : FontWeight.w500, _navy),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: _t(14, FontWeight.w500, _labelMuted.withValues(alpha: 0.7)),
        prefixIcon: icon == null
            ? null
            : (maxLines > 1
                ? Padding(
                    padding: const EdgeInsets.only(top: 13, left: 14),
                    child: Align(
                      alignment: Alignment.topLeft,
                      child: Icon(icon,
                          size: 20, color: _navy.withValues(alpha: 0.6)),
                    ),
                  )
                : Icon(icon, size: 20, color: _navy.withValues(alpha: 0.6))),
        prefixIconConstraints: const BoxConstraints(minWidth: 46),
        prefixText: prefixText,
        prefixStyle: _t(13, FontWeight.w700, _navy, ls: 0.5),
        suffixText: suffixText,
        suffixStyle: _t(12, FontWeight.w700, _labelMuted),
        filled: true,
        fillColor: readOnly ? _bgSky.withValues(alpha: 0.7) : _bgSky,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: _borderSky)),
        enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: _borderSky)),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: _navy, width: 1.2)),
      ),
    );
  }

  Widget _notesField({
    required TextEditingController controller,
    String? hint,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: _bgSky,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _borderSky),
      ),
      child: Stack(
        children: [
          const Positioned(
            left: 14,
            top: 14,
            child: Icon(Icons.edit_note_rounded, size: 20, color: _labelMuted),
          ),
          TextFormField(
            controller: controller,
            maxLines: 4,
            minLines: 4,
            textAlignVertical: TextAlignVertical.top,
            style: _t(14, FontWeight.w500, _navy, h: 1.4),
            decoration: InputDecoration(
              hintText: hint,
              hintStyle: _t(14, FontWeight.w500,
                  _labelMuted.withValues(alpha: 0.7), h: 1.4),
              contentPadding: const EdgeInsets.fromLTRB(44, 14, 16, 14),
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
            ),
          ),
        ],
      ),
    );
  }

  Widget _segmented({required List<Widget> children}) => Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: _bgSky,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _borderSky.withValues(alpha: 0.8)),
        ),
        child: Row(children: children),
      );

  Widget _segmentButton({
    required String label,
    required bool selected,
    required VoidCallback onTap,
    IconData? icon,
  }) =>
      Expanded(
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 9),
            decoration: BoxDecoration(
              gradient: selected
                  ? const LinearGradient(colors: [_gold, _goldLight])
                  : null,
              color: selected ? null : Colors.transparent,
              borderRadius: BorderRadius.circular(11),
              boxShadow: selected
                  ? [
                      BoxShadow(
                          color: _gold.withValues(alpha: 0.3), blurRadius: 6)
                    ]
                  : null,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (icon != null) ...[
                  Icon(icon,
                      size: 14,
                      color: selected ? _navyDark : _labelMuted),
                  const SizedBox(width: 5),
                ],
                Flexible(
                  child: Text(label,
                      textAlign: TextAlign.center,
                      style: _t(12,
                          selected ? FontWeight.w800 : FontWeight.w600,
                          selected ? _navyDark : _labelMuted)),
                ),
              ],
            ),
          ),
        ),
      );

  Color _hexToColor(String hex) {
    final h = hex.replaceAll('#', '');
    final v = int.tryParse(h, radix: 16) ?? 0x999999;
    return Color(0xFF000000 | v);
  }
}

/// Compact numeric field used by the industrial card. Keeps its own controller
/// in sync so values survive rebuilds without losing the cursor.
class _IndField extends StatefulWidget {
  const _IndField({
    this.value,
    this.prefix,
    this.suffix,
    this.hint,
    this.decimal = false,
    this.onChanged,
  });

  final num? value;
  final String? prefix;
  final String? suffix;
  final String? hint;
  final bool decimal;
  final ValueChanged<double?>? onChanged;

  @override
  State<_IndField> createState() => _IndFieldState();
}

class _IndFieldState extends State<_IndField> {
  late final TextEditingController _c = TextEditingController(
    text: _fmt(widget.value),
  );
  late final FocusNode _focus = FocusNode();

  static String _fmt(num? v) {
    if (v == null) return '';
    if (v is int || v == v.roundToDouble()) return v.round().toString();
    return v.toString();
  }

  @override
  void didUpdateWidget(covariant _IndField old) {
    super.didUpdateWidget(old);
    if (!_focus.hasFocus) {
      final next = _fmt(widget.value);
      if (_c.text != next) _c.text = next;
    }
  }

  @override
  void dispose() {
    _c.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: _c,
      focusNode: _focus,
      keyboardType: TextInputType.numberWithOptions(decimal: widget.decimal),
      style: _t(13, FontWeight.w700, _navy),
      onChanged: (v) => widget.onChanged?.call(double.tryParse(v.trim())),
      decoration: InputDecoration(
        isDense: true,
        filled: true,
        fillColor: _bgSky,
        hintText: widget.hint,
        hintStyle: _t(12, FontWeight.w500, _labelMuted),
        prefixText: widget.prefix,
        suffixText: widget.suffix,
        prefixStyle: _t(12, FontWeight.w600, _labelMuted),
        suffixStyle: _t(11, FontWeight.w600, _labelMuted),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: _borderSky),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: _navy, width: 1.4),
        ),
      ),
    );
  }
}
