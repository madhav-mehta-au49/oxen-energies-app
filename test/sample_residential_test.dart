import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:oxen_energies_client_app/core/default_packages.dart';
import 'package:oxen_energies_client_app/models/estimate.dart';
import 'package:oxen_energies_client_app/services/quotation_html.dart';

/// Builds realistic residential quotations (English + Gujarati) and writes them
/// to disk for review.  Run:
///   flutter test test/sample_residential_test.dart
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('generate sample residential quotations (EN + GU)', () async {
    final master = await MasterData.load();

    // Use a real package from the client's price list: 540/545 Wp, 10 panels
    // (5.40 kW, Rs.47,122/kW, Rs.78,000 subsidy).
    final pkg = defaultQuotePackages().firstWhere(
        (p) => p.wattLabel == '540/545' && p.panels == 10);
    QuotationHtml.setPackages([pkg]);

    EstimateRecord makeRecord({required String id, required String lang}) {
      final model = EstimateModel(
        clientType: 'individual',
        leadName: lang == 'gu' ? 'મહેશ પટેલ' : 'Mahesh Patel',
        mobileNumber: '9876543210',
        address: 'Plot 21, Shri Krishna Park, Jamnagar, Gujarat',
        referenceNo: '0142',
        estimateNumber: lang == 'gu' ? 'EST-SAMPLE-RES-GU' : 'EST-SAMPLE-RES',
        systemId: pkg.id,
        capacityKw: pkg.kw,
        panelCount: pkg.panels,
        panelBrand: pkg.brand,
        panelWatt: pkg.wattLabel,
        pricePerKw: pkg.pricePerKw,
        subsidyOverride: pkg.subsidy,
        is3phase: pkg.is3phase,
        language: lang,
        createdByName: 'Bipin Savaliya',
        createdByRole: 'owner',
        description: lang == 'gu'
            ? '3-ફેઝ કનેક્શન, ઊંચું સ્ટ્રક્ચર જરૂરી.'
            : '3-phase connection, elevated structure required.',
        bomLines: const [],
      );
      return EstimateRecord(
        id: id,
        data: model,
        createdAt: DateTime(2026, 11, 28),
        updatedAt: DateTime(2026, 11, 28),
      );
    }

    for (final lang in ['en', 'gu']) {
      final record = makeRecord(id: 'sample-res-$lang', lang: lang);
      final html = await QuotationHtml.build(
          record: record, master: master, language: lang);

      final file = File(lang == 'gu'
          ? 'SAMPLE_Residential_Gujarati.html'
          : 'SAMPLE_Residential_English.html');
      file.writeAsStringSync(html);

      // ignore: avoid_print
      print('WROTE ${file.path} '
          '(${(html.length / 1024 / 1024).toStringAsFixed(1)} MB, '
          '${RegExp(r'<section class="page').allMatches(html).length} pages)');

      expect(RegExp(r'\{\{[A-Z0-9_]+\}\}').allMatches(html), isEmpty,
          reason: 'unresolved tokens in $lang');
    }
  });
}
