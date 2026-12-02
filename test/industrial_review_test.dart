import 'package:flutter_test/flutter_test.dart';
import 'package:oxen_energies_client_app/core/industrial_pricing.dart';
import 'package:oxen_energies_client_app/models/estimate.dart';
import 'package:oxen_energies_client_app/services/industrial_quotation_html.dart';

/// Locks in the client's review feedback:
///  1. no client mobile on the quote
///  2. office number present
///  3. validity note matches `validityDays` (15 -> 15, never 30)
///  4. no repeated terms
///  5. agreed page order
///  7. tech description + warranty on one page
///  8. ATUL-style ITEM / MAKE / DESCRIPTION / WARRANTY table
///  9. QR on the bank page
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<String> build({int validityDays = 15}) async {
    final master = await MasterData.load();
    final record = EstimateRecord(
      id: 'review',
      data: EstimateModel(
        clientType: 'business',
        companyName: 'REVIEW CO',
        leadName: 'Review',
        mobileNumber: '9876543210',
        estimateNumber: 'EST-REVIEW',
        capacityKw: 40,
        industrial: IndustrialInputs(
          inverterKw: 40,
          inverterQty: 1,
          moduleWp: 600,
          moduleQty: 67,
          pricePerWatt: 30,
          validityDays: validityDays,
        ),
      ),
      createdAt: DateTime(2026, 12, 1),
      updatedAt: DateTime(2026, 12, 1),
    );
    return IndustrialQuotationHtml.build(record: record, master: master);
  }

  test('1+2: client number removed, office number shown', () async {
    final html = await build();
    expect(html.contains('+91 9876543210'), isFalse,
        reason: 'client mobile must not appear');
    expect(html.contains('Office No.'), isTrue);
    expect(html.contains('9978679955'), isTrue);
  });

  test('3: validity note follows validityDays', () async {
    final html = await build(validityDays: 15);
    expect(html.contains('valid for 15 days'), isTrue);
    expect(html.contains('valid for 30 days'), isFalse);
  });

  test('4: no duplicated terms blocks', () async {
    final html = await build();
    expect(html.contains('Payment Terms'), isTrue);
    // "Payment Terms" appears once in the terms table; the bank page now only
    // repeats the *schedule row*, not the heading.
    expect(RegExp('Terms &amp; Conditions').allMatches(html).length, 1);
    expect(RegExp('System Warranty Details').allMatches(html).length, 1);
    expect(html.contains('>Warranty Terms<'), isFalse);
  });

  test('5: page order matches the client list', () async {
    final html = await build();
    final wanted = [
      'Acknowledgement &amp; Project Details',
      'Technical Description',
      'Graphical Representation',
      'Commercial Offer',
      'Terms &amp; Conditions',
      'Documents Required',
      'Company Address &amp; Bank Details',
    ];
    var last = -1;
    for (final title in wanted) {
      final i = html.indexOf(title);
      expect(i, greaterThan(last), reason: '$title out of order');
      last = i;
    }
  });

  test('7+8: technical description and warranty table share one page', () async {
    final html = await build();
    final start = html.indexOf('Technical Description');
    final end = html.indexOf('</section>', start);
    final page = html.substring(start, end);
    expect(page.contains('System Warranty Details'), isTrue);
    expect(page.contains('<th style="width:24%">Item</th>'), isTrue);
    expect(page.contains('>Make<'), isTrue);
    expect(page.contains('>Description<'), isTrue);
    expect(page.contains('>Warranty<'), isTrue);
  });

  test('9: QR image present on the bank page', () async {
    final html = await build();
    final start = html.indexOf('Company Address &amp; Bank Details');
    final page = html.substring(start);
    expect(page.contains('data:image/jpeg'), isTrue);
    expect(page.contains('Scan to pay via UPI'), isTrue);
  });

  test('page count is 11 with one footer per inner page', () async {
    final html = await build();
    expect(RegExp(r'<section class="page').allMatches(html).length, 11);
    expect(RegExp(r'class="pfoot"').allMatches(html).length, 10);
    expect(RegExp(r'\{\{[A-Z0-9_]+\}\}').allMatches(html), isEmpty);
  });
}
