import 'package:flutter_test/flutter_test.dart';
import 'package:oxen_energies_client_app/models/site_visit.dart';
import 'package:oxen_energies_client_app/services/storage_service.dart';

void main() {
  test('SiteVisitModel round-trips photos and verification', () {
    final now = DateTime(2026, 12, 25, 10, 30);
    final v = SiteVisitModel(
      id: 'client1',
      clientId: 'client1',
      createdAt: now,
      updatedAt: now,
      photos: [
        SiteVisitPhoto(id: 'p1', key: 'site-visits/client1/a.jpg', uploadedAt: now),
      ],
      verified: true,
      verifiedAt: now,
    );

    final json = v.toJson();
    final back = SiteVisitModel.fromJson(json);
    expect(back.clientId, 'client1');
    expect(back.photos.length, 1);
    expect(back.photos.first.key, 'site-visits/client1/a.jpg');
    expect(back.verified, isTrue);

    final cleared = back.copyWith(
        verified: false, clearVerifiedAt: true, updatedAt: now);
    expect(cleared.verified, isFalse);
    expect(cleared.verifiedAt, isNull);
    expect(SiteVisitModel.maxPhotos, 5);
  });

  test('StorageService builds authenticated media URL for R2 keys', () {
    final svc = StorageService.instance;
    expect(StorageService.isManagedKey('site-visits/c1/x.jpg'), isTrue);
    expect(StorageService.isManagedKey('https://example.com/x.jpg'), isFalse);
    expect(svc.urlFor('site-visits/c1/x.jpg'),
        '${StorageService.baseUrl}/file/site-visits/c1/x.jpg');
    expect(svc.urlFor('https://example.com/x.jpg'),
        'https://example.com/x.jpg');
    expect(StorageService.maxBytes, 5 * 1024 * 1024);
  });
}
