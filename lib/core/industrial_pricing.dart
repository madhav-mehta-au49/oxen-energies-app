import 'dart:math' as math;

/// ---------------------------------------------------------------------------
/// Oxen Energies — Industrial quotation engine.
///
/// Everything here is **per-quote configurable**; the defaults reproduce the
/// client's `CR3 REPORT.xlsx` / ATUL AUTO 180 kW sample:
///
///   180 kW × ₹23.10/W   = ₹41,58,000
///   GST 5% (70%) + 18% (30%) = ₹3,70,062  → ₹45,28,062 incl. GST
///   5-yr depreciation 40% declining, tax 30% → ₹11,50,402 tax saved
///   generation 1600 kWh/kW/yr, degradation 1%, tariff ₹7.05, escalation 1%
///   non-working days 65, loss ₹5/kWh, 4 units/kW/day, O&M ₹300/kW, 8% interest
/// ---------------------------------------------------------------------------
class IndustrialInputs {
  // ── System ──
  final String roofType; // RCC | TIN | DOME
  final String phase; // single | three
  final double inverterKw; // per-unit inverter capacity
  final int inverterQty; // → AC kW = inverterKw × inverterQty
  final int moduleWp; // module watt-peak
  final int moduleQty; // → DC kW = moduleWp × moduleQty / 1000
  final double pricePerWatt; // ex-GST ₹/W (drives the project cost)
  final int gedaCharge;
  final int pgvclCharge;
  final int meterCharge;
  final int structureCost;
  final int stampCharge;

  // ── Commercial terms ──
  final int validityDays;
  final int deliveryWeeks;
  final String paymentTerm1;
  final String paymentTerm2;
  final String paymentTerm3;

  // ── Additional notes (printed on the commercial offer page, editable) ──
  final String noteValidity;        // offer validity wording
  final String noteStructureHeight; // structure height consideration
  final String noteWalkways;        // walkways / safety railings
  final String noteFinalCapacity;   // final capacity may vary
  final String noteCleaning;        // panel cleaning system / piping

  // ── Depreciation / tax ──
  final double depreciationPct; // 40 %
  final double taxPct; // 30 %
  final int depreciationYears; // 5

  // ── Generation & tariff ──
  final double generationPerKwYear; // 1600 kWh/kW/yr
  final double degradationPct; // 1 %
  final double tariff; // ₹7.05 / unit
  final double escalationPct; // 1 %
  final int nonWorkingDays; // 65
  final double lossPerUnit; // ₹5
  final double unitsPerKwDay; // 4

  // ── O&M / financing ──
  final double omPerKwYear; // ₹300 / kW
  final double omEscalationPct; // 5 %
  final int omFlatYears; // 5 (no escalation for first 5 years)
  final double interestPct; // 8 %
  final bool chargeInterest; // off by default (matches the sample)
  final int inverterReplaceYear; // 10
  final int inverterReplaceCost; // ₹3,00,000
  final int cashFlowYears; // 25 (analytic horizon, up to 30)

  // ── CO₂ page ──
  final double co2GenPerKwYear; // 1500 kWh/kW/yr
  final double co2KgPerKwh; // 0.8
  final int co2LifespanYears; // 25
  final double co2KgPerTree; // 23
  final double co2TonnesPerCar; // 4.6

  const IndustrialInputs({
    this.roofType = 'RCC',
    this.phase = 'three',
    this.inverterKw = 50,
    this.inverterQty = 1,
    this.moduleWp = 550,
    this.moduleQty = 0,
    this.pricePerWatt = 23.10,
    this.gedaCharge = 15340,
    this.pgvclCharge = 350000,
    this.meterCharge = 81600,
    this.structureCost = 0,
    this.stampCharge = 300,
    this.validityDays = 30,
    this.deliveryWeeks = 10,
    this.paymentTerm1 = '80% Advance',
    this.paymentTerm2 = '20% After Installation',
    this.paymentTerm3 = '',
    this.noteValidity =
        'This offer is valid for 30 days from the date of this quotation.',
    this.noteStructureHeight =
        'Fabrication is considered with 900 mm ground clearance. Any additional '
            'height requirement will be charged extra as per actual.',
    this.noteWalkways =
        'Walkways and safety railings are included as per the scope defined in '
            'this proposal.',
    this.noteFinalCapacity =
        'The final capacity might vary during detailed engineering and '
            'installation based on site conditions.',
    this.noteCleaning =
        'Panel cleaning system and piping are not included and will be charged '
            'extra as per actual.',
    this.depreciationPct = 40,
    this.taxPct = 30,
    this.depreciationYears = 5,
    this.generationPerKwYear = 1600,
    this.degradationPct = 1,
    this.tariff = 7.05,
    this.escalationPct = 1,
    this.nonWorkingDays = 65,
    this.lossPerUnit = 5,
    this.unitsPerKwDay = 4,
    this.omPerKwYear = 300,
    this.omEscalationPct = 5,
    this.omFlatYears = 5,
    this.interestPct = 8,
    this.chargeInterest = false,
    this.inverterReplaceYear = 10,
    this.inverterReplaceCost = 300000,
    this.cashFlowYears = 25,
    this.co2GenPerKwYear = 1500,
    this.co2KgPerKwh = 0.8,
    this.co2LifespanYears = 25,
    this.co2KgPerTree = 23,
    this.co2TonnesPerCar = 4.6,
  });

  /// DC capacity in kW from modules (falls back to the AC capacity).
  double get dcKw => moduleQty > 0 && moduleWp > 0
      ? (moduleWp * moduleQty) / 1000
      : acKw;

  /// AC capacity in kW from inverters.
  double get acKw => inverterKw * inverterQty;

  /// DC / AC ratio. A healthy plant is ~1.0–1.3; below 1.0 means the inverter
  /// is oversized for the array and the price/generation figures will be wrong.
  double get dcAcRatio => acKw > 0 ? dcKw / acKw : 0;

  /// Number of modules needed to reach [targetKw] of DC capacity.
  static int modulesForTargetKw(double targetKw, int moduleWp) =>
      moduleWp > 0 ? (targetKw * 1000 / moduleWp).round() : 0;

  IndustrialInputs copyWith({
    String? roofType,
    String? phase,
    double? inverterKw,
    int? inverterQty,
    int? moduleWp,
    int? moduleQty,
    double? pricePerWatt,
    int? gedaCharge,
    int? pgvclCharge,
    int? meterCharge,
    int? structureCost,
    int? stampCharge,
    int? validityDays,
    int? deliveryWeeks,
    String? paymentTerm1,
    String? paymentTerm2,
    String? paymentTerm3,
    String? noteValidity,
    String? noteStructureHeight,
    String? noteWalkways,
    String? noteFinalCapacity,
    String? noteCleaning,
    double? depreciationPct,
    double? taxPct,
    int? depreciationYears,
    double? generationPerKwYear,
    double? degradationPct,
    double? tariff,
    double? escalationPct,
    int? nonWorkingDays,
    double? lossPerUnit,
    double? unitsPerKwDay,
    double? omPerKwYear,
    double? omEscalationPct,
    int? omFlatYears,
    double? interestPct,
    bool? chargeInterest,
    int? inverterReplaceYear,
    int? inverterReplaceCost,
    int? cashFlowYears,
    double? co2GenPerKwYear,
    double? co2KgPerKwh,
    int? co2LifespanYears,
    double? co2KgPerTree,
    double? co2TonnesPerCar,
  }) =>
      IndustrialInputs(
        roofType: roofType ?? this.roofType,
        phase: phase ?? this.phase,
        inverterKw: inverterKw ?? this.inverterKw,
        inverterQty: inverterQty ?? this.inverterQty,
        moduleWp: moduleWp ?? this.moduleWp,
        moduleQty: moduleQty ?? this.moduleQty,
        pricePerWatt: pricePerWatt ?? this.pricePerWatt,
        gedaCharge: gedaCharge ?? this.gedaCharge,
        pgvclCharge: pgvclCharge ?? this.pgvclCharge,
        meterCharge: meterCharge ?? this.meterCharge,
        structureCost: structureCost ?? this.structureCost,
        stampCharge: stampCharge ?? this.stampCharge,
        validityDays: validityDays ?? this.validityDays,
        deliveryWeeks: deliveryWeeks ?? this.deliveryWeeks,
        paymentTerm1: paymentTerm1 ?? this.paymentTerm1,
        paymentTerm2: paymentTerm2 ?? this.paymentTerm2,
        paymentTerm3: paymentTerm3 ?? this.paymentTerm3,
        noteValidity: noteValidity ?? this.noteValidity,
        noteStructureHeight: noteStructureHeight ?? this.noteStructureHeight,
        noteWalkways: noteWalkways ?? this.noteWalkways,
        noteFinalCapacity: noteFinalCapacity ?? this.noteFinalCapacity,
        noteCleaning: noteCleaning ?? this.noteCleaning,
        depreciationPct: depreciationPct ?? this.depreciationPct,
        taxPct: taxPct ?? this.taxPct,
        depreciationYears: depreciationYears ?? this.depreciationYears,
        generationPerKwYear: generationPerKwYear ?? this.generationPerKwYear,
        degradationPct: degradationPct ?? this.degradationPct,
        tariff: tariff ?? this.tariff,
        escalationPct: escalationPct ?? this.escalationPct,
        nonWorkingDays: nonWorkingDays ?? this.nonWorkingDays,
        lossPerUnit: lossPerUnit ?? this.lossPerUnit,
        unitsPerKwDay: unitsPerKwDay ?? this.unitsPerKwDay,
        omPerKwYear: omPerKwYear ?? this.omPerKwYear,
        omEscalationPct: omEscalationPct ?? this.omEscalationPct,
        omFlatYears: omFlatYears ?? this.omFlatYears,
        interestPct: interestPct ?? this.interestPct,
        chargeInterest: chargeInterest ?? this.chargeInterest,
        inverterReplaceYear:
            inverterReplaceYear ?? this.inverterReplaceYear,
        inverterReplaceCost: inverterReplaceCost ?? this.inverterReplaceCost,
        cashFlowYears: cashFlowYears ?? this.cashFlowYears,
        co2GenPerKwYear: co2GenPerKwYear ?? this.co2GenPerKwYear,
        co2KgPerKwh: co2KgPerKwh ?? this.co2KgPerKwh,
        co2LifespanYears: co2LifespanYears ?? this.co2LifespanYears,
        co2KgPerTree: co2KgPerTree ?? this.co2KgPerTree,
        co2TonnesPerCar: co2TonnesPerCar ?? this.co2TonnesPerCar,
      );

  Map<String, dynamic> toJson() => {
        'roof_type': roofType,
        'phase': phase,
        'inverter_kw': inverterKw,
        'inverter_qty': inverterQty,
        'module_wp': moduleWp,
        'module_qty': moduleQty,
        'price_per_watt': pricePerWatt,
        'geda_charge': gedaCharge,
        'pgvcl_charge': pgvclCharge,
        'meter_charge': meterCharge,
        'structure_cost': structureCost,
        'stamp_charge': stampCharge,
        'validity_days': validityDays,
        'delivery_weeks': deliveryWeeks,
        'payment_term_1': paymentTerm1,
        'payment_term_2': paymentTerm2,
        'payment_term_3': paymentTerm3,
        'note_validity': noteValidity,
        'note_structure_height': noteStructureHeight,
        'note_walkways': noteWalkways,
        'note_final_capacity': noteFinalCapacity,
        'note_cleaning': noteCleaning,
        'depreciation_pct': depreciationPct,
        'tax_pct': taxPct,
        'depreciation_years': depreciationYears,
        'generation_per_kw_year': generationPerKwYear,
        'degradation_pct': degradationPct,
        'tariff': tariff,
        'escalation_pct': escalationPct,
        'non_working_days': nonWorkingDays,
        'loss_per_unit': lossPerUnit,
        'units_per_kw_day': unitsPerKwDay,
        'om_per_kw_year': omPerKwYear,
        'om_escalation_pct': omEscalationPct,
        'om_flat_years': omFlatYears,
        'interest_pct': interestPct,
        'charge_interest': chargeInterest,
        'inverter_replace_year': inverterReplaceYear,
        'inverter_replace_cost': inverterReplaceCost,
        'cash_flow_years': cashFlowYears,
        'co2_gen_per_kw_year': co2GenPerKwYear,
        'co2_kg_per_kwh': co2KgPerKwh,
        'co2_lifespan_years': co2LifespanYears,
        'co2_kg_per_tree': co2KgPerTree,
        'co2_tonnes_per_car': co2TonnesPerCar,
      };

  factory IndustrialInputs.fromJson(Map<String, dynamic> j) => IndustrialInputs(
        roofType: j['roof_type'] as String? ?? 'RCC',
        phase: j['phase'] as String? ?? 'three',
        inverterKw: (j['inverter_kw'] as num?)?.toDouble() ?? 50,
        inverterQty: (j['inverter_qty'] as num?)?.toInt() ?? 1,
        moduleWp: (j['module_wp'] as num?)?.toInt() ?? 550,
        moduleQty: (j['module_qty'] as num?)?.toInt() ?? 0,
        pricePerWatt: (j['price_per_watt'] as num?)?.toDouble() ?? 23.10,
        gedaCharge: (j['geda_charge'] as num?)?.toInt() ?? 15340,
        pgvclCharge: (j['pgvcl_charge'] as num?)?.toInt() ?? 350000,
        meterCharge: (j['meter_charge'] as num?)?.toInt() ?? 81600,
        structureCost: (j['structure_cost'] as num?)?.toInt() ?? 0,
        stampCharge: (j['stamp_charge'] as num?)?.toInt() ?? 300,
        validityDays: (j['validity_days'] as num?)?.toInt() ?? 30,
        deliveryWeeks: (j['delivery_weeks'] as num?)?.toInt() ?? 10,
        paymentTerm1: j['payment_term_1'] as String? ?? '80% Advance',
        paymentTerm2:
            j['payment_term_2'] as String? ?? '20% After Installation',
        paymentTerm3: j['payment_term_3'] as String? ?? '',
        noteValidity: j['note_validity'] as String? ??
            'This offer is valid for 30 days from the date of this quotation.',
        noteStructureHeight: j['note_structure_height'] as String? ??
            'Fabrication is considered with 900 mm ground clearance. Any '
                'additional height requirement will be charged extra as per actual.',
        noteWalkways: j['note_walkways'] as String? ??
            'Walkways and safety railings are included as per the scope defined '
                'in this proposal.',
        noteFinalCapacity: j['note_final_capacity'] as String? ??
            'The final capacity might vary during detailed engineering and '
                'installation based on site conditions.',
        noteCleaning: j['note_cleaning'] as String? ??
            'Panel cleaning system and piping are not included and will be '
                'charged extra as per actual.',
        depreciationPct: (j['depreciation_pct'] as num?)?.toDouble() ?? 40,
        taxPct: (j['tax_pct'] as num?)?.toDouble() ?? 30,
        depreciationYears: (j['depreciation_years'] as num?)?.toInt() ?? 5,
        generationPerKwYear:
            (j['generation_per_kw_year'] as num?)?.toDouble() ?? 1600,
        degradationPct: (j['degradation_pct'] as num?)?.toDouble() ?? 1,
        tariff: (j['tariff'] as num?)?.toDouble() ?? 7.05,
        escalationPct: (j['escalation_pct'] as num?)?.toDouble() ?? 1,
        nonWorkingDays: (j['non_working_days'] as num?)?.toInt() ?? 65,
        lossPerUnit: (j['loss_per_unit'] as num?)?.toDouble() ?? 5,
        unitsPerKwDay: (j['units_per_kw_day'] as num?)?.toDouble() ?? 4,
        omPerKwYear: (j['om_per_kw_year'] as num?)?.toDouble() ?? 300,
        omEscalationPct: (j['om_escalation_pct'] as num?)?.toDouble() ?? 5,
        omFlatYears: (j['om_flat_years'] as num?)?.toInt() ?? 5,
        interestPct: (j['interest_pct'] as num?)?.toDouble() ?? 8,
        chargeInterest: j['charge_interest'] as bool? ?? false,
        inverterReplaceYear:
            (j['inverter_replace_year'] as num?)?.toInt() ?? 10,
        inverterReplaceCost:
            (j['inverter_replace_cost'] as num?)?.toInt() ?? 300000,
        cashFlowYears: (j['cash_flow_years'] as num?)?.toInt() ?? 25,
        co2GenPerKwYear:
            (j['co2_gen_per_kw_year'] as num?)?.toDouble() ?? 1500,
        co2KgPerKwh: (j['co2_kg_per_kwh'] as num?)?.toDouble() ?? 0.8,
        co2LifespanYears: (j['co2_lifespan_years'] as num?)?.toInt() ?? 25,
        co2KgPerTree: (j['co2_kg_per_tree'] as num?)?.toDouble() ?? 23,
        co2TonnesPerCar:
            (j['co2_tonnes_per_car'] as num?)?.toDouble() ?? 4.6,
      );
}

/// One row of the 25/30-year cash-flow table.
class CashFlowRow {
  final int year;
  final double generation; // units
  final double tariff; // ₹/unit incl. escalation
  final double lossNonWorking; // ₹ deducted for non-working days
  final double totalSaving; // gross ₹ saved
  final double interest; // ₹ finance cost
  final double omCost; // ₹
  final double inverterReplacement; // ₹ (0 except the replacement year)
  final double taxBenefit; // ₹ (first N years only)
  final double balance; // cumulative ₹
  final double netProfit; // this year's net ₹

  const CashFlowRow({
    required this.year,
    required this.generation,
    required this.tariff,
    required this.lossNonWorking,
    required this.totalSaving,
    required this.interest,
    required this.omCost,
    required this.inverterReplacement,
    required this.taxBenefit,
    required this.balance,
    required this.netProfit,
  });
}

class DepreciationRow {
  final int year;
  final double taxableAmount; // depreciation for the year
  final double taxSaving; // taxableAmount × tax%
  const DepreciationRow(
      {required this.year,
      required this.taxableAmount,
      required this.taxSaving});
}

class IndustrialResult {
  // Cost
  final double dcKw;
  final double acKw;
  final double projectCost; // ex-GST
  final double gstA; // 5% on 70%
  final double gstB; // 18% on 30%
  final double gstTotal;
  final double totalInclGst;
  final double govtDuties; // GEDA + PGVCL + meter
  final double grandTotal; // incl GST + govt duties
  final double pricePerWatt;

  // Depreciation
  final List<DepreciationRow> depreciation;
  final double totalTaxSaving;

  // Generation
  final double year1Generation;

  // Payback
  final double paybackWithDep;
  final double paybackWithoutDep;

  // Cash flow
  final List<CashFlowRow> cashFlow;
  final double totalEarning;

  // CO₂
  final double co2AnnualKg;
  final double co2LifetimeKg;
  final double co2LifetimeTonnes;
  final double co2Trees;
  final double co2Cars;

  const IndustrialResult({
    required this.dcKw,
    required this.acKw,
    required this.projectCost,
    required this.gstA,
    required this.gstB,
    required this.gstTotal,
    required this.totalInclGst,
    required this.govtDuties,
    required this.grandTotal,
    required this.pricePerWatt,
    required this.depreciation,
    required this.totalTaxSaving,
    required this.year1Generation,
    required this.paybackWithDep,
    required this.paybackWithoutDep,
    required this.cashFlow,
    required this.totalEarning,
    required this.co2AnnualKg,
    required this.co2LifetimeKg,
    required this.co2LifetimeTonnes,
    required this.co2Trees,
    required this.co2Cars,
  });
}

class IndustrialPricing {
  IndustrialPricing._();

  static const double gstAPct = 5;
  static const double gstAShare = 0.70;
  static const double gstBPct = 18;
  static const double gstBShare = 0.30;

  static double _r(num v) => v.toDouble();

  static IndustrialResult compute(IndustrialInputs i) {
    final kw = i.dcKw > 0 ? i.dcKw : i.acKw;

    // ── Project cost (ex-GST) ──
    final projectCost = kw * 1000 * i.pricePerWatt;
    final base = projectCost; // already ex-GST
    final gstA = base * gstAShare * gstAPct / 100;
    final gstB = base * gstBShare * gstBPct / 100;
    final gstTotal = gstA + gstB;
    final totalInclGst = base + gstTotal;

    final govtDuties = (i.gedaCharge +
            i.pgvclCharge +
            i.meterCharge +
            i.structureCost +
            i.stampCharge)
        .toDouble();
    final grandTotal = totalInclGst + govtDuties;

    // ── 5-year accelerated depreciation (declining balance) ──
    final dep = <DepreciationRow>[];
    var wdv = base;
    var totalTax = 0.0;
    for (var y = 1; y <= i.depreciationYears; y++) {
      final amount = wdv * i.depreciationPct / 100;
      final saving = amount * i.taxPct / 100;
      dep.add(DepreciationRow(
          year: y, taxableAmount: amount, taxSaving: saving));
      totalTax += saving;
      wdv -= amount;
    }
    // Tax benefit is realised in the first N cash-flow years.
    final taxByYear = <int, double>{
      for (final d in dep) d.year: d.taxSaving,
    };

    // ── Generation & cash flow ──
    final years = i.cashFlowYears.clamp(1, 40);
    final y1Gen = kw * i.generationPerKwYear;
    final rows = <CashFlowRow>[];
    var balance = -projectCost; // initial outflow (ex-GST as in the model)
    var totalEarning = 0.0;

    for (var y = 1; y <= years; y++) {
      final gen = y1Gen * math.pow(1 - i.degradationPct / 100, y - 1);
      final tariff = i.tariff * math.pow(1 + i.escalationPct / 100, y - 1);
      final loss =
          i.nonWorkingDays * i.lossPerUnit * i.unitsPerKwDay * kw;
      final grossSaving = gen * tariff - loss;

      // O&M: flat for the first `omFlatYears`, then escalates annually.
      final escYears = math.max(0, y - i.omFlatYears);
      final om = kw *
          i.omPerKwYear *
          math.pow(1 + i.omEscalationPct / 100, escYears);

      final interest =
          i.chargeInterest && balance < 0 ? -balance * i.interestPct / 100 : 0.0;
      final invReplace =
          y == i.inverterReplaceYear ? i.inverterReplaceCost.toDouble() : 0.0;
      final taxBenefit = taxByYear[y] ?? 0.0;

      final net = grossSaving - interest - om - invReplace + taxBenefit;
      balance += net;
      totalEarning += grossSaving;

      rows.add(CashFlowRow(
        year: y,
        generation: gen,
        tariff: tariff,
        lossNonWorking: loss,
        totalSaving: grossSaving,
        interest: interest,
        omCost: om,
        inverterReplacement: invReplace,
        taxBenefit: taxBenefit,
        balance: balance,
        netProfit: net,
      ));
    }

    // ── Payback (client's simple formula, matches CR3 REPORT.xlsx) ──
    //   without depreciation = project cost / year-1 annual saving
    //   with    depreciation = (project cost − 5-yr tax saved) / annual saving
    final y1Saving = rows.isNotEmpty ? rows.first.totalSaving : 0.0;
    final paybackWithout =
        y1Saving > 0 ? projectCost / y1Saving : 0.0;
    final paybackWith = y1Saving > 0
        ? math.max(0.0, projectCost - totalTax) / y1Saving
        : 0.0;

    // ── CO₂ ──
    final co2Annual = kw * i.co2GenPerKwYear * i.co2KgPerKwh;
    final co2Lifetime = co2Annual * i.co2LifespanYears;

    return IndustrialResult(
      dcKw: kw,
      acKw: i.acKw,
      projectCost: projectCost,
      gstA: gstA,
      gstB: gstB,
      gstTotal: gstTotal,
      totalInclGst: totalInclGst,
      govtDuties: govtDuties,
      grandTotal: grandTotal,
      pricePerWatt: i.pricePerWatt,
      depreciation: dep,
      totalTaxSaving: totalTax,
      year1Generation: y1Gen,
      paybackWithDep: paybackWith,
      paybackWithoutDep: paybackWithout,
      cashFlow: rows,
      totalEarning: totalEarning,
      co2AnnualKg: co2Annual,
      co2LifetimeKg: co2Lifetime,
      co2LifetimeTonnes: co2Lifetime / 1000,
      co2Trees: co2Lifetime / i.co2KgPerTree,
      co2Cars: (co2Lifetime / 1000) / i.co2TonnesPerCar,
    );
  }
}
