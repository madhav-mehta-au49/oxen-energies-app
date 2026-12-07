import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:intl/intl.dart';

import '../core/constants.dart';
import '../core/industrial_pricing.dart';
import '../models/estimate.dart';

/// Builds the standalone **10-page industrial quotation** HTML for a business
/// (`clientType == 'business'`) estimate.
///
/// Self-contained: inline CSS, embedded fonts, base64 logo + system diagram.
/// The same string feeds the WebView preview and the HTMLâ†’PDF export.
class IndustrialQuotationHtml {
  IndustrialQuotationHtml._();

  static const _asset = 'assets/templates/industrial_quotation.html';
  static String? _cache;

  static final DateFormat _dmy = DateFormat('dd/MM/yyyy');
  static final DateFormat _dMonY = DateFormat('dd MMM yyyy');
  static final NumberFormat _inrFmt = NumberFormat.decimalPattern('en_IN');

  static Future<String> build({
    required EstimateRecord record,
    required MasterData master,
  }) async {
    _cache ??= await rootBundle.loadString(_asset);
    final e = record.data;
    final ind = e.industrial;
    final res = IndustrialPricing.compute(ind);

    final tokens = <String, String>{};

    // ── Images ──
    // Trimmed wordmark (819x290, ~2.82:1) so it fills the header band.
    // Do NOT use oxen_app_icon.png here: it is a 1024px square with white
    // padding, which shrinks the wordmark to a fraction of the box.
    tokens['LOGO'] = await _img('assets/images/logo.png', 'image/png');
    tokens['LOGO_WHITE'] = await _img('assets/images/logo_white.png', 'image/png');
    tokens['QR_IMAGE'] = await _img('assets/images/oxen_energies_QR.jpeg', 'image/jpeg');
    tokens['DIAGRAM_IMAGE'] =
        await _img('assets/images/diagram_print.png', 'image/png');
    tokens['HERO_MAIN'] = await _img('assets/images/hero_main.jpg', 'image/jpeg');
    tokens['HERO_DETAIL'] =
        await _img('assets/images/hero_detail.jpg', 'image/jpeg');
    tokens['HERO_STRUCTURE'] =
        await _img('assets/images/hero_structure.jpg', 'image/jpeg');
    tokens['HERO_CO2'] = await _img('assets/images/co2_hero.jpg', 'image/jpeg');
    tokens['CO2_HERO'] = tokens['HERO_CO2']!;
    // Cover collage + environmental icons (client-supplied artwork).
    tokens['COVER_COLLAGE'] =
        await _img('assets/images/cover_collage.jpg', 'image/jpeg');
    tokens['ENV_HERO'] = await _img('assets/images/env_hero.jpg', 'image/jpeg');
    tokens['ENV_CO2'] = await _img('assets/images/env_co2_offset.png', 'image/png');
    tokens['ENV_TREE'] =
        await _img('assets/images/env_tree_illustration_new.png', 'image/png');
    tokens['ENV_CAR'] =
        await _img('assets/images/env_car_illustration_new.png', 'image/png');
    tokens['ENV_CAPACITY'] =
        await _img('assets/images/env_solar_plan_capacity.png', 'image/png');
    tokens['ENV_GENERATION'] =
        await _img('assets/images/env_annual_generation.png', 'image/png');
    tokens['ENV_GRID'] =
        await _img('assets/images/env_grid_emission_factor.png', 'image/png');
    tokens['ENV_LIFE'] =
        await _img('assets/images/env_systum_lifespan.png', 'image/png');
    tokens['ENV_LIFETIME'] =
        await _img('assets/images/env_lifetime_co2_avoided.png', 'image/png');

    // ── Client / project ──
    final clientName = (e.companyName ?? '').trim().isNotEmpty
        ? e.companyName!.trim()
        : e.leadName.trim();
    final site = (e.siteAddress ?? '').trim().isNotEmpty
        ? e.siteAddress!.trim()
        : ((e.address ?? '').trim().isNotEmpty
            ? e.address!.trim()
            : 'Jamnagar, Gujarat');
    final title = (e.projectTitle ?? '').trim().isNotEmpty
        ? e.projectTitle!.trim()
        : '${_num(res.dcKw)} kW Industrial Solar Project';

    tokens['PROJECT_TITLE'] = _esc(title);
    tokens['CLIENT_NAME'] = _esc(clientName);
    tokens['CLIENT_MOBILE'] = '+91 ${_esc(e.mobileNumber)}';
    tokens['CLIENT_GSTIN'] = _esc(
        (e.clientGstin ?? '').trim().isNotEmpty ? e.clientGstin!.trim() : '—');
    tokens['SITE_ADDRESS'] = _esc(site);
    tokens['REFERENCE_NO'] = _esc(
        (e.referenceNo ?? '').trim().isNotEmpty ? e.referenceNo!.trim() : '—');
    tokens['QUOTE_NO'] = _esc(e.estimateNumber.trim().isNotEmpty
        ? e.estimateNumber.trim()
        : record.id);
    tokens['QUOTE_DATE'] = _dMonY.format(record.createdAt);
    tokens['REVISION_BADGE'] =
        e.isRevised ? 'Revised &middot; ${e.revisionLabel}' : '';

    final validity = record.createdAt.add(Duration(days: ind.validityDays));
    tokens['VALIDITY_DATE'] = _dMonY.format(validity);
    tokens['VALIDITY_DAYS'] = '${ind.validityDays}';
    tokens['DELIVERY_WEEKS'] = '${ind.deliveryWeeks}';

    // ── System ──
    tokens['DC_KW'] = _num(res.dcKw);
    tokens['AC_KW'] = _num(res.acKw);
    tokens['ROOF_TYPE'] = _esc(ind.roofType);
    tokens['PHASE'] =
        ind.phase == 'three' ? 'Three Phase' : 'Single Phase';
    tokens['MODULE_WP'] = '${ind.moduleWp}';
    tokens['MODULE_QTY'] = '${ind.moduleQty}';
    tokens['MODULE_CONFIG'] = ind.moduleQty > 0
        ? '${ind.moduleQty} × ${ind.moduleWp} Wp'
        : 'As per design';
    tokens['INVERTER_KW'] = _num(ind.inverterKw);
    tokens['INVERTER_QTY'] = '${ind.inverterQty}';
    tokens['INVERTER_CONFIG'] = '${ind.inverterQty} × '
        '${_num(ind.inverterKw)} kW';
    tokens['DISCOM'] = 'PGVCL';

    // ── Warranty (editable constants for now) ──
    tokens['WARRANTY_PANEL'] = '12 + 18 years';
    tokens['WARRANTY_INVERTER'] = '7 years';
    tokens['WARRANTY_BOS'] = '5 years';
    tokens['WARRANTY_OM'] = '5 years';

    // ── Pricing ──
    tokens['PRICE_PER_WATT'] = ind.pricePerWatt.toStringAsFixed(2);
    tokens['PROJECT_COST'] = _inr(res.projectCost);
    tokens['GST_A'] = _inr(res.gstA);
    tokens['GST_B'] = _inr(res.gstB);
    tokens['TOTAL_INCL_GST'] = _inr(res.totalInclGst);
    tokens['GEDA'] = _inr(ind.gedaCharge);
    tokens['PGVCL'] = _inr(ind.pgvclCharge);
    tokens['METER'] = _inr(ind.meterCharge);
    tokens['STRUCTURE'] = _inr(ind.structureCost);
    tokens['STAMP'] = _inr(ind.stampCharge);
    tokens['GOVT_TOTAL'] = _inr(res.govtDuties);
    tokens['GRAND_TOTAL'] = _inr(res.grandTotal);
    tokens['AMOUNT_WORDS'] = 'Indian Rupee ${_words(res.grandTotal.round())} Only';

    // ── Payback ──
    tokens['YEAR1_GEN'] = _inr(res.year1Generation);
    tokens['PAYBACK_WITH'] = res.paybackWithDep.toStringAsFixed(1);
    tokens['PAYBACK_WITHOUT'] = res.paybackWithoutDep.toStringAsFixed(1);
    tokens['TOTAL_TAX_SAVING'] = _inr(res.totalTaxSaving);
    tokens['DEP_YEARS'] = '${ind.depreciationYears}';
    tokens['GEN_PER_KW'] = _num(ind.generationPerKwYear);
    tokens['DEGRADATION'] = _num(ind.degradationPct);
    tokens['TARIFF'] = ind.tariff.toStringAsFixed(2);
    tokens['ESCALATION'] = _num(ind.escalationPct);
    tokens['NON_WORKING_DAYS'] = '${ind.nonWorkingDays}';
    tokens['LOSS_PER_UNIT'] = _num(ind.lossPerUnit);
    tokens['OM_PER_KW'] = _num(ind.omPerKwYear);
    tokens['INV_REPLACE_YEAR'] = '${ind.inverterReplaceYear}';
    tokens['INV_REPLACE_COST'] = _inr(ind.inverterReplaceCost);
    tokens['DEPRECIATION_ROWS'] = _depRows(res);
    tokens['CASHFLOW_ROWS'] = _cashFlowRows(res);
    tokens['TOTAL_EARNING'] = _inr(res.totalEarning);
    tokens['CF_YEARS'] = '${res.cashFlow.length}';
    tokens['INTEREST_NOTE'] =
        ind.chargeInterest ? ' and interest on outstanding' : '';

    // ── COâ‚‚ ──
    tokens['CO2_LIFESPAN'] = '${ind.co2LifespanYears}';
    tokens['CO2_GEN_PER_KW'] = _num(ind.co2GenPerKwYear);
    tokens['CO2_KG_PER_KWH'] = _num(ind.co2KgPerKwh);
    tokens['CO2_KG_PER_TREE'] = _num(ind.co2KgPerTree);
    tokens['CO2_TONNES_PER_CAR'] = _num(ind.co2TonnesPerCar);
    tokens['CO2_ANNUAL_KWH'] = _inr(ind.dcKw * ind.co2GenPerKwYear);
    tokens['CO2_ANNUAL_KG'] = _inr(res.co2AnnualKg);
    tokens['CO2_ANNUAL_TONNES'] = (res.co2AnnualKg / 1000).toStringAsFixed(1);
    tokens['CO2_LIFETIME_KG'] = _inr(res.co2LifetimeKg);
    tokens['CO2_LIFETIME_TONNES'] = _inr(res.co2LifetimeTonnes);
    tokens['CO2_TREES'] = _inr(res.co2Trees);
    tokens['CO2_CARS'] = _inr(res.co2Cars);
    tokens['CO2_CHART'] = _co2Chart(res, ind);

    // ── Terms / company ──
    final terms = [ind.paymentTerm1, ind.paymentTerm2, ind.paymentTerm3]
        .where((t) => t.trim().isNotEmpty)
        .join(' • ');
    tokens['PAYMENT_TERMS'] = _esc(terms.isEmpty ? '—' : terms);

    // Editable additional notes (commercial offer page).
    // Validity is driven by `validityDays` so the note and the table can never
    // disagree (client edited 15 days but the note still said 30).
    tokens['NOTE_VALIDITY'] = _esc(
        'This offer is valid for ${ind.validityDays} days from the date of this quotation.');
    tokens['NOTE_STRUCTURE_HEIGHT'] = _esc(ind.noteStructureHeight);
    tokens['NOTE_WALKWAYS'] = _esc(ind.noteWalkways);
    tokens['NOTE_FINAL_CAPACITY'] = _esc(ind.noteFinalCapacity);
    tokens['NOTE_CLEANING'] = _esc(ind.noteCleaning);

    tokens['GSTIN'] = _esc(GSCompany.gstin);
    tokens['COMPANY_NAME'] = _esc(GSCompany.name);
    tokens['WEBSITE'] = _esc(GSCompany.website);
    tokens['DISPATCH_ADDRESS'] = _esc(GSCompany.dispatchAddress);
    tokens['SITE_SHORT'] = _esc(_shortPlace(site));
    tokens['COMPANY_ADDRESS'] = _esc(GSCompany.registeredOffice);
    tokens['PHONE'] = _esc('+91 ${GSUsers.founderPhone}');
    tokens['OFFICE_PHONE'] = _esc('+91 ${GSUsers.founderPhone}');
    tokens['EMAIL'] = _esc(GSUsers.founderEmail);
    tokens['BANK_ACCOUNT'] = _esc(GSCompany.bankAccount);
    tokens['BANK_IFSC'] = _esc(GSCompany.bankIfsc);
    tokens['BANK_NAME'] = _esc(GSCompany.bankBranch);
    tokens['UPI_ID'] = _esc(GSCompany.upiId);
    tokens['CONTACT_PERSON'] =
        _esc('Bipin Savaliya  +91 ${GSUsers.coFounderPhone}');

    var creator = (e.createdByName ?? '').trim();
    for (final p in const ['Mr. ', 'Mrs. ', 'Ms. ', 'Dr. ']) {
      if (creator.startsWith(p)) {
        creator = creator.substring(p.length).trim();
        break;
      }
    }
    tokens['PREPARED_BY'] =
        _esc(creator.isEmpty ? 'Bipin Savaliya' : creator);

    // ── Page numbers ──
    final pages = RegExp(r'<section class="page').allMatches(_cache!).length;
    tokens['TOTAL_PAGES'] = '$pages';

    var html = _cache!;
    // Footers exist on pages 2..N only (the cover has no footer), so the
    // first {{PAGE_NO}} encountered must render as page 2.
    var n = 1;
    html = html.replaceAllMapped('{{PAGE_NO}}', (_) {
      n++;
      return '$n';
    });
    // Longest token first so `{{LOGO}}` never matches inside `{{LOGO_WHITE}}`
    // and leaves a stray brace behind.
    final keys = tokens.keys.toList()
      ..sort((a, b) => b.length.compareTo(a.length));
    for (final k in keys) {
      html = html.replaceAll('{{$k}}', tokens[k]!);
    }
    // Any leftover placeholders â†’ blank (never show raw braces to the client).
    html = html.replaceAll(RegExp(r'\{\{[A-Z0-9_]+\}\}'), '—');
    return html;
  }

  // ── Rows ────────────────────────────────────────────────────────────────

  static String _depRows(IndustrialResult res) {
    final sb = StringBuffer();
    for (final d in res.depreciation) {
      sb.writeln('<tr><td class="bold center">${d.year}</td>'
          '<td class="mono">&#8377;${_inr(d.taxableAmount)}</td>'
          '<td class="td-r mono bold" style="color:#067647">'
          '&#8377;${_inr(d.taxSaving)}</td></tr>');
    }
    return sb.toString();
  }

  static String _cashFlowRows(IndustrialResult res) {
    final sb = StringBuffer();
    var balance = -res.projectCost;
    for (final r in res.cashFlow) {
      final cls = r.balance < 0 ? 'neg' : 'pos';
      final isInv = r.inverterReplacement > 0;
      sb.writeln('<tr>'
          '<td class="yr">${r.year}</td>'
          '<td class="right mono">${_inr(r.generation)}</td>'
          '<td class="right mono">${r.tariff.toStringAsFixed(2)}</td>'
          '<td class="right mono">${_inr(r.lossNonWorking)}</td>'
          '<td class="right mono">${_inr(r.totalSaving)}</td>'
          '<td class="right mono">${_inr(r.omCost)}</td>'
          '<td class="right mono">${_inr(r.taxBenefit)}</td>'
          '<td class="right mono ${r.netProfit < 0 ? 'neg' : 'pos'}">'
          '${_inr(r.netProfit)}</td>'
          '<td class="right mono $cls">${_inr(r.balance)}</td>'
          '</tr>');
      if (isInv) {
        sb.writeln('<tr><td colspan="9" class="xs muted" '
            'style="background:#FFFBF0 !important;text-align:right;padding-right:2mm">'
            '&mdash; Inverter replacement &#8377;${_inr(r.inverterReplacement)} '
            'deducted in year ${r.year}</td></tr>');
      }
    }
    return sb.toString();
  }

  // ── Assets ──────────────────────────────────────────────────────────────


  /// Cumulative CO₂ avoided bar+line chart (inline SVG, no JS needed so it
  /// renders in the HTML→PDF converter).
  static String _co2Chart(IndustrialResult res, IndustrialInputs ind) {
    final total = res.co2LifetimeTonnes;
    final years = ind.co2LifespanYears > 0 ? ind.co2LifespanYears : 25;
    final marks = <int>[1, years ~/ 5, years * 2 ~/ 5, years * 3 ~/ 5,
        years * 4 ~/ 5, years];
    const w = 480.0, h = 300.0, l = 62.0, r = 14.0, t = 30.0, b = 34.0;
    final pw = w - l - r, ph = h - t - b;
    final max = total <= 0 ? 1.0 : total;
    final sb = StringBuffer();
    sb.write('<svg viewBox="0 0 $w $h" style="font-family:Inter,Arial,sans-serif">'
        '<defs><linearGradient id="bg" x1="0" y1="0" x2="0" y2="1">'
        '<stop offset="0" stop-color="#a6d878"/><stop offset="1" stop-color="#55a22f"/>'
        '</linearGradient></defs>');
    for (var i = 0; i <= 4; i++) {
      final v = max / 4 * i;
      final y = t + ph - (v / max) * ph;
      sb.write('<line x1="$l" y1="${y.toStringAsFixed(1)}" x2="${w - r}" '
          'y2="${y.toStringAsFixed(1)}" stroke="#eef1f5"/>');
      sb.write('<text x="${l - 6}" y="${(y + 3).toStringAsFixed(1)}" font-size="10" '
          'text-anchor="end" fill="#475569">${_inr(v)}</text>');
    }
    final step = pw / (marks.length - 1);
    final pts = <List<double>>[];
    for (var i = 0; i < marks.length; i++) {
      final val = total * marks[i] / years;
      final x = l + step * i;
      final y = t + ph - (val / max) * ph;
      final bw = 22.0;
      sb.write('<rect x="${(x - bw / 2).toStringAsFixed(1)}" y="${y.toStringAsFixed(1)}" '
          'width="$bw" height="${(t + ph - y).toStringAsFixed(1)}" fill="url(#bg)"/>');
      sb.write('<text x="${x.toStringAsFixed(1)}" y="${(t + ph + 16).toStringAsFixed(1)}" '
          'font-size="10" text-anchor="middle" fill="#475569">Yr ${marks[i]}</text>');
      pts.add([x, y]);
    }
    final poly = ['${l},${t + ph}']
      ..addAll(pts.map((p) => '${p[0].toStringAsFixed(1)},${p[1].toStringAsFixed(1)}'));
    sb.write('<polyline points="${poly.join(' ')}" fill="none" stroke="#1f6b17" '
        'stroke-width="2.2"/>');
    for (final p in pts) {
      sb.write('<circle cx="${p[0].toStringAsFixed(1)}" cy="${p[1].toStringAsFixed(1)}" '
          'r="3.4" fill="#2f8a2a" stroke="#fff" stroke-width="1.4"/>');
    }
    sb.write('</svg>');
    return sb.toString();
  }

  /// Short place label for the cover (last comma-separated part).
  static String _shortPlace(String site) {
    final parts =
        site.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    if (parts.isEmpty) return 'Jamnagar';
    final last = parts.last;
    return last.length > 34 ? parts.first : last;
  }

  static Future<String> _img(String asset, String mime) async {
    try {
      final bytes = (await rootBundle.load(asset)).buffer.asUint8List();
      return 'data:$mime;base64,${base64Encode(bytes)}';
    } catch (_) {
      return '';
    }
  }

  // ── Formatting ──────────────────────────────────────────────────────────

  static String _num(num v) {
    if (v == v.roundToDouble()) return v.round().toString();
    return v.toStringAsFixed(2);
  }

  static String _inr(num v) {
    final s = _inrFmt.format(v.round());
    return s;
  }

  static String _esc(String s) => s
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;');

  static const _ones = [
    '', 'One', 'Two', 'Three', 'Four', 'Five', 'Six', 'Seven', 'Eight',
    'Nine', 'Ten', 'Eleven', 'Twelve', 'Thirteen', 'Fourteen', 'Fifteen',
    'Sixteen', 'Seventeen', 'Eighteen', 'Nineteen'
  ];
  static const _tens = [
    '', '', 'Twenty', 'Thirty', 'Forty', 'Fifty', 'Sixty', 'Seventy',
    'Eighty', 'Ninety'
  ];

  static String _two(int n) =>
      n < 20 ? _ones[n] : '${_tens[n ~/ 10]}${n % 10 == 0 ? '' : ' ${_ones[n % 10]}'}';

  static String _words(int n) {
    if (n == 0) return 'Zero';
    var num = n;
    final parts = <String>[];
    final crore = num ~/ 10000000;
    num %= 10000000;
    final lakh = num ~/ 100000;
    num %= 100000;
    final thousand = num ~/ 1000;
    num %= 1000;
    final hundred = num ~/ 100;
    num %= 100;
    if (crore > 0) parts.add('${_two(crore)} Crore');
    if (lakh > 0) parts.add('${_two(lakh)} Lakh');
    if (thousand > 0) parts.add('${_two(thousand)} Thousand');
    if (hundred > 0) parts.add('${_ones[hundred]} Hundred');
    if (num > 0) parts.add(_two(num));
    return parts.join(' ');
  }
}
