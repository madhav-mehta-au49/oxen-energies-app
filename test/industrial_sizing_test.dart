import 'package:flutter_test/flutter_test.dart';
import 'package:oxen_energies_client_app/core/industrial_pricing.dart';

void main() {
  group('system size helpers', () {
    test('modulesForTargetKw converts kW to a whole module count', () {
      expect(IndustrialInputs.modulesForTargetKw(180, 550), 327); // 179.85 kWp
      expect(IndustrialInputs.modulesForTargetKw(180, 600), 300); // 180.0 kWp
      expect(IndustrialInputs.modulesForTargetKw(99, 550), 180); // 99.0 kWp
      expect(IndustrialInputs.modulesForTargetKw(10, 550), 18);
      expect(IndustrialInputs.modulesForTargetKw(5, 0), 0);
      expect(IndustrialInputs.modulesForTargetKw(0, 550), 0);
    });

    test('a 180 kW request actually yields ~180 kWp DC', () {
      const wp = 600;
      final qty = IndustrialInputs.modulesForTargetKw(180, wp);
      final i = IndustrialInputs(
        moduleWp: wp,
        moduleQty: qty,
        inverterKw: 75,
        inverterQty: 2,
      );
      expect(i.dcKw, closeTo(180, 0.5));
      expect(i.acKw, 150);
      expect(i.dcAcRatio, closeTo(1.2, 0.01));
    });

    test('the EST-005 sizing mistake is detected as an oversized inverter', () {
      // 180 modules x 550 Wp = 99 kWp, against a 150 kW inverter.
      const i = IndustrialInputs(
        moduleWp: 550,
        moduleQty: 180,
        inverterKw: 150,
        inverterQty: 1,
      );
      expect(i.dcKw, closeTo(99, 0.01));
      expect(i.acKw, 150);
      expect(i.dcAcRatio, lessThan(1.0)); // flagged by the form
    });

    test('no inverter selected means ratio 0 (guarded, no divide by zero)', () {
      const i = IndustrialInputs(inverterKw: 0, inverterQty: 0);
      expect(i.dcAcRatio, 0);
    });
  });

  group('freeze the verified EST-005 arithmetic', () {
    // These values were re-derived by hand from the client's EST-005 and the
    // ATUL 180 kW sample; the engine must keep producing them.
    const i = IndustrialInputs(
      moduleWp: 550,
      moduleQty: 180,
      inverterKw: 150,
      inverterQty: 1,
      pricePerWatt: 23.10,
      gedaCharge: 15340,
      pgvclCharge: 350000,
      meterCharge: 81600,
      stampCharge: 300,
    );
    final r = IndustrialPricing.compute(i);

    test('pricing', () {
      expect(r.dcKw, closeTo(99, 0.01));
      expect(r.projectCost, closeTo(2286900, 1));
      expect(r.gstA, closeTo(80042, 2));
      expect(r.gstB, closeTo(123493, 2));
      expect(r.totalInclGst, closeTo(2490434, 2));
      expect(r.govtDuties, closeTo(447240, 1));
      expect(r.grandTotal, closeTo(2937674, 2));
    });

    test('depreciation and payback', () {
      expect(r.depreciation.first.taxableAmount, closeTo(914760, 1));
      expect(r.depreciation.first.taxSaving, closeTo(274428, 1));
      expect(r.totalTaxSaving, closeTo(632721, 2));
      expect(r.paybackWithDep, closeTo(1.67, 0.01));
      expect(r.paybackWithoutDep, closeTo(2.31, 0.01));
    });

    test('generation and CO2', () {
      expect(r.year1Generation, closeTo(158400, 1));
      expect(r.cashFlow.first.totalSaving, closeTo(988020, 1));
      expect(r.cashFlow.first.omCost, closeTo(29700, 1));
      expect(r.co2AnnualKg, closeTo(118800, 1));
      expect(r.co2Trees, closeTo(129130, 2));
      expect(r.co2Cars, closeTo(646, 1));
    });
  });
}
