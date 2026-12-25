/// Photo uploaded by staff during a site visit (stored in R2; [key] is the
/// R2 object key, e.g. `site-visits/<clientId>/172..._abcd.jpg`).
class SiteVisitPhoto {
  final String id;
  final String key;
  final DateTime uploadedAt;

  SiteVisitPhoto({
    required this.id,
    required this.key,
    required this.uploadedAt,
  });

  factory SiteVisitPhoto.fromJson(Map<String, dynamic> json) => SiteVisitPhoto(
        id: json['id'] as String,
        key: json['key'] as String,
        uploadedAt: json['uploadedAt'] != null
            ? DateTime.parse(json['uploadedAt'] as String)
            : DateTime.now(),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'key': key,
        'uploadedAt': uploadedAt.toIso8601String(),
      };
}

/// Site-visit verification record for a client. One document per client
/// (document id = clientId) holding up to 5 photos and a verified flag that
/// the client can set after checking the photos.
class SiteVisitModel {
  static const int maxPhotos = 5;

  final String id;
  final String clientId;
  final List<SiteVisitPhoto> photos;
  final String? note;
  final bool verified;
  final DateTime? verifiedAt;
  final DateTime createdAt;
  final DateTime updatedAt;

  SiteVisitModel({
    required this.id,
    required this.clientId,
    List<SiteVisitPhoto>? photos,
    this.note,
    this.verified = false,
    this.verifiedAt,
    required this.createdAt,
    required this.updatedAt,
  }) : photos = photos ?? [];

  factory SiteVisitModel.fromJson(Map<String, dynamic> json) => SiteVisitModel(
        id: (json['id'] as String?) ?? (json['clientId'] as String),
        clientId: json['clientId'] as String,
        photos: (json['photos'] as List<dynamic>? ?? [])
            .map((e) => SiteVisitPhoto.fromJson(e as Map<String, dynamic>))
            .toList(),
        note: json['note'] as String?,
        verified: json['verified'] as bool? ?? false,
        verifiedAt: json['verifiedAt'] != null
            ? DateTime.parse(json['verifiedAt'] as String)
            : null,
        createdAt: json['createdAt'] != null
            ? DateTime.parse(json['createdAt'] as String)
            : DateTime.now(),
        updatedAt: json['updatedAt'] != null
            ? DateTime.parse(json['updatedAt'] as String)
            : DateTime.now(),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'clientId': clientId,
        'photos': photos.map((p) => p.toJson()).toList(),
        'note': note,
        'verified': verified,
        'verifiedAt': verifiedAt?.toIso8601String(),
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
      };

  SiteVisitModel copyWith({
    List<SiteVisitPhoto>? photos,
    String? note,
    bool? verified,
    DateTime? verifiedAt,
    bool clearVerifiedAt = false,
    DateTime? updatedAt,
  }) =>
      SiteVisitModel(
        id: id,
        clientId: clientId,
        photos: photos ?? this.photos,
        note: note ?? this.note,
        verified: verified ?? this.verified,
        verifiedAt: clearVerifiedAt ? null : (verifiedAt ?? this.verifiedAt),
        createdAt: createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
      );
}
