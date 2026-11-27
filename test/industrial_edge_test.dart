import 'package:flutter_test/flutter_test.dart';
import 'package:oxen_energies_client_app/core/industrial_pricing.dart';
import 'package:oxen_energies_client_app/models/estimate.dart';
import 'package:oxen_energies_client_app/services/industrial_quotation_html.dart';

String _visible(String h) => h.replaceAll(
    RegExp(r'data:[A-Za-z0-9.+-]+/[A-Za-z0-9.+-]+;base64,[A-Za-z0-9+/=]+'),
    'DATA');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('edge cases: no modules, manual inverter-only sizing, zero price', () async {
    final master = await MasterData.load();

    // Inverter-only sizing (moduleQty = 0) falls back to AC kW.
    final a = EstimateRecord(
      id: 'a',
      data: EstimateModel(
        clientType: 'business',
        companyName: 'TINY CO',
        leadName: 'Tiny',
        mobileNumber: '9000000000',
        capacityKw: 50,
        industrial: const IndustrialInputs(
          inverterKw: 50,
          inverterQty: 1,
          moduleQty: 0,
          pricePerWatt: 25,
        ),
      ),
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
    );
    final htmlA = await IndustrialQuotationHtml.build(record: a, master: master);
    expect(_visible(htmlA).contains('NaN'), isFalse);
    expect(htmlA.contains('Infinity'), isFalse);
    expect(RegExp(r'\{\{[A-Z0-9_]+\}\}').allMatches(htmlA), isEmpty);

    // Zero price must not produce division-by-zero artefacts.
    final b = EstimateRecord(
      id: 'b',
      data: EstimateModel(
        clientType: 'business',
        leadName: 'X',
        mobileNumber: '9000000001',
        industrial: const IndustrialInputs(pricePerWatt: 0, moduleQty: 0),
      ),
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
    );
    final htmlB = await IndustrialQuotationHtml.build(record: b, master: master);
    expect(_visible(htmlB).contains('NaN'), isFalse);
    expect(htmlB.contains('Infinity'), isFalse);
  });

  test('long company name and 30-year horizon still render', () async {
    final master = await MasterData.load();
    final r = EstimateRecord(
      id: 'c',
      data: EstimateModel(
        clientType: 'business',
        companyName:
            'SHREE RAMKRISHNA EXPORTS PRIVATE LIMITED - DIVISION OF TEXTILE MANUFACTURING',
        leadName: 'Long Name',
        mobileNumber: '9000000002',
        industrial: const IndustrialInputs(cashFlowYears: 30),
      ),
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
    );
    final html = await IndustrialQuotationHtml.build(record: r, master: master);
    expect(html.contains('Page 13 / 13'), isTrue);
    expect(_visible(html).contains('NaN'), isFalse);
  });
}
