import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:oxen_energies_client_app/core/industrial_pricing.dart';
import 'package:oxen_energies_client_app/models/estimate.dart';
import 'package:oxen_energies_client_app/services/industrial_quotation_html.dart';

/// Builds a realistic 180 kW industrial quotation and writes it to disk so it
/// can be opened in a browser and reviewed. Run:
///   flutter test test/sample_industrial_test.dart
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('generate sample 180 kW industrial quotation', () async {
    final master = await MasterData.load();

    final model = EstimateModel(
      clientType: 'business',
      companyName: 'ATUL AUTO INDUSTRIES LTD',
      leadName: 'Atul Auto',
      mobileNumber: '9876543210',
      address: 'Plot 12, GIDC Phase 2, Jamnagar',
      siteAddress: 'Plot 12, GIDC Phase 2, Jamnagar, Gujarat',
      clientGstin: '24AABCA1234B1Z9',
      referenceNo: '1505',
      estimateNumber: 'EST-SAMPLE-180',
      projectTitle: '180 kW Industrial Solar Project',
      capacityKw: 180,
      industrial: const IndustrialInputs(
        roofType: 'RCC',
        phase: 'three',
        // 300 x 600 Wp = 180 kWp ; 2 x 90 kW = 180 kW AC
        inverterKw: 90,
        inverterQty: 2,
        moduleWp: 600,
        moduleQty: 300,
        pricePerWatt: 23.10,
        gedaCharge: 15340,
        pgvclCharge: 350000,
        meterCharge: 81600,
        structureCost: 0,
        stampCharge: 300,
        validityDays: 30,
        deliveryWeeks: 10,
      ),
    );

    final record = EstimateRecord(
      id: 'sample-180',
      data: model,
      createdAt: DateTime(2026, 11, 27),
      updatedAt: DateTime(2026, 11, 27),
    );

    final html = await IndustrialQuotationHtml.build(
        record: record, master: master);

    final out = File('SAMPLE_Industrial_180kW.html');
    out.writeAsStringSync(html);
    // ignore: avoid_print
    print('WROTE ${out.absolute.path} (${(html.length / 1024 / 1024).toStringAsFixed(1)} MB, '
        '${RegExp(r'<section class="page').allMatches(html).length} pages)');

    expect(RegExp(r'\{\{[A-Z0-9_]+\}\}').allMatches(html), isEmpty);
  });
}
