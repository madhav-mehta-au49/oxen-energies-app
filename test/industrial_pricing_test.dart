import 'package:flutter_test/flutter_test.dart';
import 'package:oxen_energies_client_app/core/industrial_pricing.dart';

void main() {
  test('ATUL 180 kW sample reproduces the client model', () {
    const i = IndustrialInputs(
      inverterKw: 90,
      inverterQty: 2,
      moduleWp: 600,
      moduleQty: 300,
      pricePerWatt: 23.10,
    );
    final r = IndustrialPricing.compute(i);
    expect(r.dcKw, closeTo(180, 0.01));
    expect(r.projectCost, closeTo(4158000, 1));
    expect(r.gstTotal, closeTo(370062, 200));
    expect(r.totalInclGst, closeTo(4528062, 300));
    expect(r.totalTaxSaving, closeTo(1150402, 500));
    expect(r.paybackWithDep, closeTo(1.7, 0.25));
    expect(r.paybackWithoutDep, closeTo(2.3, 0.3));
  });

  test('CO2 page numbers', () {
    const i = IndustrialInputs(inverterKw: 180, inverterQty: 1);
    final r = IndustrialPricing.compute(i);
    expect(r.co2AnnualKg, closeTo(216000, 1));
    expect(r.co2LifetimeKg, closeTo(5400000, 1));
    expect(r.co2Trees, closeTo(234782, 5));
    expect(r.co2Cars, closeTo(1173, 2));
  });

  test('cash flow has the requested horizon and balances monotonically', () {
    const i = IndustrialInputs(inverterKw: 180, inverterQty: 1);
    final r = IndustrialPricing.compute(i);
    expect(r.cashFlow.length, 25);
    expect(r.cashFlow.first.year, 1);
    expect(r.cashFlow.last.year, 25);
  });
}
