import '../models/estimate.dart';
import '../models/quote_package.dart';

/// Oxen Energies pricing rules.
///
/// Package prices are **GST-INCLUSIVE**, so the base is back-calculated from
/// the inclusive amount and the GST is shown as the client's split:
///   GST 5 %  on 70 % of the base
///   GST 18 % on 30 % of the base
/// Every rate / charge is overridable so nothing is hard-coded for the client.
class OxenPricing {
  // Defaults (editable per quote and in Settings later).
  static const int meterCharge = 2950; // PGVCL meter (included in package price)
  static const int threePhaseCharge = 1960; // extra for 3φ up to 6 kW
  static const int structureRatePerKg = 140;
  static const double gstA_Percent = 5; // GST on material share
  static const double gstA_Share = 0.70; // 70 % of base
  static const double gstB_Percent = 18; // GST on service share
  static const double gstB_Share = 0.30; // 30 % of base

  static int _round(num v) => v.round();

  /// Result of a residential cost calculation.
  static ResidentialCost compute({
    required EstimateModel e,
    QuotePackage? pkg,
  }) {
    final kw = e.capacityKw ?? pkg?.kw ?? 0;
    final pricePerKw = e.pricePerKw ?? pkg?.pricePerKw ?? 0;
    // Inclusive amount (what the client pays for the hardware package).
    final amount = _round(pricePerKw * kw);

    // Back-calculate the ex-GST base from the inclusive amount.
    final effectiveGstPct =
        (gstA_Percent * gstA_Share) + (gstB_Percent * gstB_Share); // 8.9 %
    final base = _round(amount / (1 + effectiveGstPct / 100));

    final gstA = _round(base * gstA_Share * gstA_Percent / 100);
    final gstB = _round(base * gstB_Share * gstB_Percent / 100);

    // PGVCL meter: ₹2,950 included; ₹1,960 extra for 3φ up to 6 kW; manual
    // charge applies above 6 kW.
    var meter = meterCharge;
    var threePhaseExtra = 0;
    if (kw > 6) {
      meter = e.pgvclManualCharge ?? meterCharge;
    } else if (e.is3phase) {
      threePhaseExtra = threePhaseCharge;
    }

    // Extra structure material.
    final extraStructure =
        _round((e.extraStructureKg) * structureRatePerKg);

    // Subsidy (per package, overridable) - can be excluded per quotation.
    final subsidy = e.excludeSubsidy ? 0 : (e.subsidyOverride ?? pkg?.subsidy ?? 0);

    final net = amount + threePhaseExtra + extraStructure - subsidy;

    return ResidentialCost(
      kw: kw,
      pricePerKw: pricePerKw,
      amount: amount,
      base: base,
      gstA: gstA,
      gstB: gstB,
      meterCharge: meter,
      threePhaseExtra: threePhaseExtra,
      extraStructure: extraStructure,
      subsidy: subsidy,
      net: net,
    );
  }
}

class ResidentialCost {
  final double kw;
  final int pricePerKw;
  final int amount; // GST-inclusive package amount
  final int base; // ex-GST base
  final int gstA; // GST 5% on 70%
  final int gstB; // GST 18% on 30%
  final int meterCharge;
  final int threePhaseExtra;
  final int extraStructure;
  final int subsidy;
  final int net;

  const ResidentialCost({
    required this.kw,
    required this.pricePerKw,
    required this.amount,
    required this.base,
    required this.gstA,
    required this.gstB,
    required this.meterCharge,
    required this.threePhaseExtra,
    required this.extraStructure,
    required this.subsidy,
    required this.net,
  });
}
