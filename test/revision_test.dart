import 'package:flutter_test/flutter_test.dart';
import 'package:oxen_energies_client_app/core/industrial_pricing.dart';
import 'package:oxen_energies_client_app/models/estimate.dart';
import 'package:oxen_energies_client_app/services/industrial_quotation_html.dart';

/// Revision behaviour: a revised quotation keeps the customer data, gets a
/// bumped revision counter, a new number and a "Revised" badge in the HTML,
/// while the original stays untouched.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('copyForRevision bumps revision and carries data', () async {
    final master = await MasterData.load();
    final original = EstimateModel(
      clientType: 'business',
      companyName: 'ACME INDUSTRIES',
      leadName: 'Acme',
      mobileNumber: '9876500000',
      estimateNumber: 'EST-001',
      capacityKw: 100,
      industrial: const IndustrialInputs(
        moduleWp: 600,
        moduleQty: 167,
        inverterKw: 50,
        inverterQty: 2,
        pricePerWatt: 23.10,
      ),
    );

    expect(original.isRevised, isFalse);
    expect(original.revisionLabel, 'Original');

    final rev1 = original.copyForRevision(
      newEstimateNumber: 'EST-002',
      revisedFromId: 'rec-1',
      master: master,
    );

    expect(rev1.revisionNo, 1);
    expect(rev1.isRevised, isTrue);
    expect(rev1.revisionLabel, 'Rev.1');
    expect(rev1.revisedFromId, 'rec-1');
    expect(rev1.estimateNumber, 'EST-002');
    expect(rev1.leadName, original.leadName);
    expect(rev1.mobileNumber, original.mobileNumber);
    // Original is unchanged.
    expect(original.revisionNo, 0);

    // Revising again bumps to 2.
    final rev2 = rev1.copyForRevision(
      newEstimateNumber: 'EST-003',
      revisedFromId: 'rec-2',
      master: master,
    );
    expect(rev2.revisionNo, 2);
    expect(rev2.revisionLabel, 'Rev.2');
  });

  test('revised industrial quotation shows the badge', () async {
    final master = await MasterData.load();
    final model = EstimateModel(
      clientType: 'business',
      companyName: 'BADGE TEST PVT LTD',
      leadName: 'Badge',
      mobileNumber: '9876511111',
      estimateNumber: 'EST-R1',
      capacityKw: 60,
      revisionNo: 1,
      revisedFromId: 'orig-1',
      industrial: const IndustrialInputs(
        moduleWp: 600,
        moduleQty: 100,
        inverterKw: 50,
        inverterQty: 1,
        pricePerWatt: 23.10,
      ),
    );
    final html = await IndustrialQuotationHtml.build(
      record: EstimateRecord(
        id: 'r1',
        data: model,
        createdAt: DateTime(2026, 12, 1),
        updatedAt: DateTime(2026, 12, 1),
      ),
      master: master,
    );
    expect(html, contains('rev-badge'));
    expect(html, contains('Revised'));
    expect(html, contains('Rev.1'));
  });

  test('original quotation has no badge text', () async {
    final master = await MasterData.load();
    final model = EstimateModel(
      clientType: 'business',
      companyName: 'NO BADGE LTD',
      leadName: 'NoBadge',
      mobileNumber: '9876522222',
      estimateNumber: 'EST-O1',
      capacityKw: 50,
      industrial: const IndustrialInputs(
        moduleWp: 600,
        moduleQty: 84,
        inverterKw: 25,
        inverterQty: 2,
        pricePerWatt: 23.10,
      ),
    );
    final html = await IndustrialQuotationHtml.build(
      record: EstimateRecord(
        id: 'o1',
        data: model,
        createdAt: DateTime(2026, 12, 1),
        updatedAt: DateTime(2026, 12, 1),
      ),
      master: master,
    );
    // The CSS class exists, but the badge text is empty for an original.
    expect(html.contains('Revised &middot;'), isFalse);
  });

  test('a stray revision counter without revisedFromId is NOT revised', () {
    // Guards the reported bug: an original quotation that somehow carried a
    // non-zero counter must never be shown as a revision.
    final stray = EstimateModel(revisionNo: 2, estimateNumber: 'EST-X');
    expect(stray.isRevised, isFalse);
    expect(stray.revisionLabel, 'Original');

    final real = EstimateModel(
        revisionNo: 2, revisedFromId: 'orig', estimateNumber: 'EST-Y');
    expect(real.isRevised, isTrue);
    expect(real.revisionLabel, 'Rev.2');
  });
}
