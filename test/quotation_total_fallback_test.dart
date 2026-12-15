import 'package:flutter_test/flutter_test.dart';
import 'package:oxen_energies_client_app/core/default_packages.dart';
import 'package:oxen_energies_client_app/core/oxen_pricing.dart';
import 'package:oxen_energies_client_app/models/estimate.dart';
import 'package:oxen_energies_client_app/providers/data_hub.dart';
import 'package:oxen_energies_client_app/services/quotation_html.dart';

/// Older package quotations saved with a null pricePerKw must still show a
/// total (history card / payments) by resolving the package from systemId.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('estimateGrandTotal falls back to the package when pricePerKw is null',
      () {
    final pkg = defaultQuotePackages().firstWhere(
        (p) => p.wattLabel == '540/545' && p.panels == 10);
    QuotationHtml.setPackages([pkg]);

    final e = EstimateModel(
      clientType: 'individual',
      leadName: 'Mahesh Patel',
      mobileNumber: '9876543210',
      estimateNumber: 'EST-FALLBACK',
      systemId: pkg.id,
      capacityKw: pkg.kw,
      panelCount: pkg.panels,
      panelBrand: pkg.brand,
      panelWatt: pkg.wattLabel,
      // pricePerKw deliberately null (old records / select-package bug)
      language: 'en',
      bomLines: const [],
    );

    final expected = OxenPricing.compute(e: e, pkg: pkg).net;
    expect(expected, greaterThan(0));
    expect(DataHub.packageForEstimate(e), isNotNull);
    expect(DataHub.estimateGrandTotal(e), expected);
  });
}
