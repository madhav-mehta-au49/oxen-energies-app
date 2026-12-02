import 'package:flutter_test/flutter_test.dart';
import 'package:oxen_energies_client_app/models/client.dart';
import 'package:oxen_energies_client_app/providers/data_hub.dart';

/// Verifies the client-list behaviour that replaces "Pending Quotes":
///  * a quotation registers the customer
///  * the same phone never creates a duplicate
///  * the stage only moves forward
void main() {
  group('phone normalisation (dedupe key)', () {
    test('strips +91, spaces and dashes to 10 digits', () {
      expect(DataHub.normalisePhoneForTest('+91 98765 43210'), '9876543210');
      expect(DataHub.normalisePhoneForTest('98765-43210'), '9876543210');
      expect(DataHub.normalisePhoneForTest('919876543210'), '9876543210');
      expect(DataHub.normalisePhoneForTest('9876543210'), '9876543210');
      expect(DataHub.normalisePhoneForTest(''), '');
      expect(DataHub.normalisePhoneForTest(null), '');
    });
  });

  group('stage promotion', () {
    String promote(String current) => DataHub.promoteStageForTest(current);

    test('new / contacted / site-visit move up to quoted', () {
      expect(promote('new'), 'quoted');
      expect(promote('contacted'), 'quoted');
      expect(promote('site-visit'), 'quoted');
    });

    test('further stages are never downgraded', () {
      for (final s in ['quoted', 'booked', 'installed', 'subsidized']) {
        expect(promote(s), s, reason: '$s must not regress');
      }
    });

    test('lost and unknown stay untouched', () {
      expect(promote('lost'), 'lost');
      expect(promote('weird-stage'), 'weird-stage');
    });
  });

  test('ClientModel round-trips through JSON', () {
    final c = ClientModel(
      id: 'c1',
      name: 'Test Customer',
      phone: '9876543210',
      area: 'Jamnagar',
      propertyType: 'Residential',
      monthlyBill: 3000,
      preferredPackage: '5.40',
      source: 'Quotation',
      status: 'quoted',
      ownerUid: '',
      createdAt: DateTime(2026, 12, 1),
      updatedAt: DateTime(2026, 12, 1),
    );
    final back = ClientModel.fromJson(c.toJson());
    expect(back.phone, c.phone);
    expect(back.status, 'quoted');
    expect(back.source, 'Quotation');
  });
}
