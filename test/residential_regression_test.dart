import 'package:flutter_test/flutter_test.dart';
import 'package:oxen_energies_client_app/core/default_packages.dart';
import 'package:oxen_energies_client_app/models/estimate.dart';
import 'package:oxen_energies_client_app/services/quotation_html.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('residential quotation still renders with a Firestore package', () async {
    final master = await MasterData.load();
    final pkg = defaultQuotePackages().firstWhere((p) => p.kw == 5.40);
    QuotationHtml.setPackages([pkg]);

    final model = EstimateModel(
      clientType: 'individual',
      leadName: 'Residential Test',
      mobileNumber: '9876543210',
      address: 'Jamnagar',
      systemId: pkg.id,
      capacityKw: pkg.kw,
      panelCount: pkg.panels,
      panelBrand: pkg.brand,
      panelWatt: pkg.wattLabel,
      pricePerKw: pkg.pricePerKw,
      subsidyOverride: pkg.subsidy,
      estimateNumber: 'EST-001',
    );
    final record = EstimateRecord(
      id: 'r1',
      data: model,
      createdAt: DateTime(2026, 1, 5),
      updatedAt: DateTime(2026, 1, 5),
    );

    final html = await QuotationHtml.build(record: record, master: master);

    expect(RegExp(r'\{\{[A-Z0-9_]+\}\}').allMatches(html), isEmpty);
    // 5.40 kW × 47,122 = 2,54,459 → rounded by the pricing engine
    expect(html.contains('5.40 kW Solar Rooftop System'), isTrue);
    expect(html.contains('Surya Ghar'), isTrue);
    expect(html.replaceAll(RegExp(r'data:[A-Za-z0-9.+-]+/[A-Za-z0-9.+-]+;base64,[A-Za-z0-9+/=]+'), 'DATA').contains('NaN'), isFalse);
  });

  test('Gujarati residential template renders', () async {
    final master = await MasterData.load();
    final pkg = defaultQuotePackages().first;
    QuotationHtml.setPackages([pkg]);
    final record = EstimateRecord(
      id: 'r2',
      data: EstimateModel(
        clientType: 'individual',
        leadName: 'ગ્રાહક',
        mobileNumber: '9876543210',
        systemId: pkg.id,
        capacityKw: pkg.kw,
        pricePerKw: pkg.pricePerKw,
        subsidyOverride: pkg.subsidy,
        language: 'gu',
      ),
      createdAt: DateTime(2026, 1, 5),
      updatedAt: DateTime(2026, 1, 5),
    );
    final html = await QuotationHtml.build(
        record: record, master: master, language: 'gu');
    expect(RegExp(r'\{\{[A-Z0-9_]+\}\}').allMatches(html), isEmpty);
    // Strip base64 payloads first: they can contain the literal 'NaN'.
    final visible = html
        .replaceAll(RegExp(r'data:[A-Za-z0-9.+-]+/[A-Za-z0-9.+-]+;base64,[A-Za-z0-9+/=]+'), 'DATA');
    expect(visible.contains('NaN'), isFalse);
  });
}
