import 'package:flutter_test/flutter_test.dart';
import 'package:oxen_energies_client_app/core/industrial_pricing.dart';
import 'package:oxen_energies_client_app/models/estimate.dart';
import 'package:oxen_energies_client_app/services/industrial_quotation_html.dart';

String _visible(String h) => h.replaceAll(
    RegExp(r'data:[A-Za-z0-9.+-]+/[A-Za-z0-9.+-]+;base64,[A-Za-z0-9+/=]+'),
    'DATA');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('industrial quotation renders all 10 pages with no leftover tokens', () async {
    final master = await MasterData.load();
    final model = EstimateModel(
      clientType: 'business',
      companyName: 'ATUL AUTO INDUSTRIES LTD',
      leadName: 'Atul Auto',
      mobileNumber: '9876543210',
      address: 'Rajkot - Jamnagar Highway, Jamnagar',
      siteAddress: 'Plot 12, GIDC Phase 2, Jamnagar',
      clientGstin: '24AABCA1234B1Z9',
      referenceNo: '1505',
      estimateNumber: 'EST-001',
      projectTitle: '180 kW Industrial Solar Project',
      capacityKw: 180,
      industrial: const IndustrialInputs(
        inverterKw: 90,
        inverterQty: 2,
        moduleWp: 600,
        moduleQty: 300,
        pricePerWatt: 23.10,
      ),
    );
    final record = EstimateRecord(
      id: 'test-id',
      data: model,
      createdAt: DateTime(2026, 11, 16),
      updatedAt: DateTime(2026, 11, 16),
    );

    final html = await IndustrialQuotationHtml.build(
        record: record, master: master);

    expect(html.contains('<section class="page'), isTrue);
    expect(RegExp(r'<section class="page').allMatches(html).length, 12);

    // No unresolved tokens.
    final leftovers = RegExp(r'\{\{[A-Z0-9_]+\}\}').allMatches(html);
    expect(leftovers.map((m) => m.group(0)).toSet(), isEmpty);

    // Page numbers 2..10 present (the cover intentionally has no footer).
    for (var i = 2; i <= 12; i++) {
      expect(html.contains('Page $i / 12'), isTrue);
    }

    // Spot-check headline figures from the client's sample.
    expect(html.contains('45,28,062'), isTrue);
    expect(html.contains('41,58,000'), isTrue);
    expect(html.contains('1.7'), isTrue);
  });
}
