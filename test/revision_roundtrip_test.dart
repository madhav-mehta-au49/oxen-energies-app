import 'package:flutter_test/flutter_test.dart';
import 'package:oxen_energies_client_app/models/estimate.dart';

/// Reproduces the reported bug: after revising quotation A into B, A must NOT
/// gain a revision badge. Serialises both through the same JSON path Firestore
/// uses and asserts revision numbering stays correct.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('original stays revision 0 through save/load; revision is 1', () async {
    final master = await MasterData.load();

    final a = EstimateModel(
      clientType: 'individual',
      leadName: 'A',
      mobileNumber: '9000000001',
      estimateNumber: 'EST-100',
      capacityKw: 2.18,
      panelCount: 4,
      pricePerKw: 45000,
    );
    expect(a.isRevised, isFalse);
    expect(a.revisionNo, 0);

    // Simulate save+reload of the ORIGINAL (Firestore toJson→fromJson).
    final aReload = EstimateModel.fromJson(a.toJson(), master);
    expect(aReload.isRevised, isFalse, reason: 'original must not be revised');
    expect(aReload.revisionNo, 0);

    // Build the revision from the reloaded original.
    final b = aReload.copyForRevision(
      newEstimateNumber: 'EST-101',
      revisedFromId: 'doc-A',
      master: master,
    );
    expect(b.isRevised, isTrue);
    expect(b.revisionNo, 1);

    // Save+reload the revision.
    final bReload = EstimateModel.fromJson(b.toJson(), master);
    expect(bReload.isRevised, isTrue);
    expect(bReload.revisionNo, 1);
    expect(bReload.revisedFromId, 'doc-A');

    // And the ORIGINAL object must still be revision 0 (no alias mutation).
    expect(a.revisionNo, 0);
    expect(aReload.revisionNo, 0);
  });

  test('revising twice from the original each yields Rev.1, not Rev.2', () async {
    final master = await MasterData.load();
    final a = EstimateModel(
      leadName: 'B', mobileNumber: '9000000002', estimateNumber: 'EST-200');
    final b1 = a.copyForRevision(
        newEstimateNumber: 'EST-201', revisedFromId: 'a', master: master);
    final b2 = a.copyForRevision(
        newEstimateNumber: 'EST-202', revisedFromId: 'a', master: master);
    expect(b1.revisionNo, 1);
    expect(b2.revisionNo, 1);
    expect(a.revisionNo, 0);
  });
}
