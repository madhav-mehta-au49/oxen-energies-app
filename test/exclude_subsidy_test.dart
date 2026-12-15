import 'package:flutter_test/flutter_test.dart';
import 'package:oxen_energies_client_app/core/default_packages.dart';
import 'package:oxen_energies_client_app/core/oxen_pricing.dart';
import 'package:oxen_energies_client_app/models/estimate.dart';
import 'package:oxen_energies_client_app/services/quotation_html.dart';

/// Verifies the "Exclude PM Surya Ghar subsidy" option: pricing removes the
/// subsidy deduction and the quotation marks it as Not Applicable.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('excludeSubsidy zeroes subsidy in pricing and quotation', () async {
    final master = await MasterData.load();
    final pkg = defaultQuotePackages().firstWhere(
        (p) => p.wattLabel == '540/545' && p.panels == 10);
    QuotationHtml.setPackages([pkg]);

    EstimateModel make({required bool exclude}) => EstimateModel(
          clientType: 'individual',
          leadName: 'Mahesh Patel',
          mobileNumber: '9876543210',
          address: 'Plot 21, Shri Krishna Park, Jamnagar, Gujarat',
          referenceNo: '0142',
          estimateNumber: exclude ? 'EST-EXCL-SUB' : 'EST-INCL-SUB',
          systemId: pkg.id,
          capacityKw: pkg.kw,
          panelCount: pkg.panels,
          panelBrand: pkg.brand,
          panelWatt: pkg.wattLabel,
          pricePerKw: pkg.pricePerKw,
          subsidyOverride: pkg.subsidy,
          is3phase: pkg.is3phase,
          language: 'en',
          createdByName: 'Bipin Savaliya',
          createdByRole: 'owner',
          bomLines: const [],
          excludeSubsidy: exclude,
        );

    final included = OxenPricing.compute(e: make(exclude: false), pkg: null);
    final excluded = OxenPricing.compute(e: make(exclude: true), pkg: null);

    expect(included.subsidy, greaterThan(0));
    expect(excluded.subsidy, 0);
    expect(excluded.net, included.net + included.subsidy);

    final rec = EstimateRecord(
      id: 'excl-sub-test',
      data: make(exclude: true),
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
    );
    final html = await QuotationHtml.build(
        record: rec, master: master, language: 'en');
    expect(RegExp(r'\{\{[A-Z0-9_]+\}\}').allMatches(html), isEmpty,
        reason: 'unresolved tokens');
    expect(html.contains('Not Applicable'), isTrue,
        reason: 'subsidy amount should show Not Applicable');
    expect(html.contains('PM Surya Ghar Subsidy'), isFalse,
        reason: 'subsidy cost row should be hidden when excluded');
  });
}
