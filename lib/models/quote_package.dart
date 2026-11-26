/// A residential quotation package (panel brand + size + price).
///
/// Stored in the Firestore `packages` collection so the whole list is
/// data-driven: the admin can add / edit / disable packages without an app
/// update, and every device sees the same list.
class QuotePackage {
  final String id;
  final String brand; // e.g. 'Waaree TOPCon'
  final String brandGu; // e.g. 'àªµàª¾àª°à«€ àªŸà«‹àªªàª•à«‹àª¨'
  final String wattLabel; // e.g. '540/545' or '615'
  final int panels;
  final double kw;
  final int pricePerKw; // GST-INCLUSIVE rate per kW
  final int subsidy; // PM Surya Ghar subsidy for this package
  final bool is3phase;
  final int order; // display order
  final bool active; // hidden from the picker when false
  final bool isCustom; // true when added by the user in the app
  final int schema; // defaults version that seeded this doc

  const QuotePackage({
    required this.id,
    required this.brand,
    this.brandGu = '',
    required this.wattLabel,
    required this.panels,
    required this.kw,
    required this.pricePerKw,
    required this.subsidy,
    this.is3phase = false,
    this.order = 0,
    this.active = true,
    this.isCustom = false,
    this.schema = 0,
  });

  /// GST-inclusive package amount (before subsidy / extras).
  int get amount => (pricePerKw * kw).round();

  /// Customer cost after subsidy (before extra charges).
  int get costToCustomer => amount - subsidy;

  String get label => '${kw.toStringAsFixed(2)} kW  â€¢  $panels panels';

  String get brandLine => '$brand $wattLabel Wp';

  /// Panel-count design image (assets/images/solar_plant_N_panels.*).
  String get panelImageBase => 'assets/images/solar_plant_${panels}_panels';

  QuotePackage copyWithId(String newId) => copyWith(id: newId);

  factory QuotePackage.fromJson(Map<String, dynamic> j) => QuotePackage(
        id: j['id'] as String,
        brand: j['brand'] as String? ?? 'Waaree TOPCon',
        brandGu: j['brand_gu'] as String? ?? '',
        wattLabel: j['watt_label'] as String? ?? '',
        panels: (j['panels'] as num?)?.toInt() ?? 0,
        kw: (j['kw'] as num?)?.toDouble() ?? 0,
        pricePerKw: (j['price_per_kw'] as num?)?.toInt() ?? 0,
        subsidy: (j['subsidy'] as num?)?.toInt() ?? 0,
        is3phase: j['is_3phase'] as bool? ?? false,
        order: (j['order'] as num?)?.toInt() ?? 0,
        active: j['active'] as bool? ?? true,
        isCustom: j['is_custom'] as bool? ?? false,
        schema: (j['schema'] as num?)?.toInt() ?? 0,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'brand': brand,
        'brand_gu': brandGu,
        'watt_label': wattLabel,
        'panels': panels,
        'kw': kw,
        'price_per_kw': pricePerKw,
        'subsidy': subsidy,
        'is_3phase': is3phase,
        'order': order,
        'active': active,
        'is_custom': isCustom,
        'schema': schema,
      };

  QuotePackage copyWith({
    String? id,
    String? brand,
    String? brandGu,
    String? wattLabel,
    int? panels,
    double? kw,
    int? pricePerKw,
    int? subsidy,
    bool? is3phase,
    int? order,
    bool? active,
    bool? isCustom,
    int? schema,
  }) =>
      QuotePackage(
        id: id ?? this.id,
        brand: brand ?? this.brand,
        brandGu: brandGu ?? this.brandGu,
        wattLabel: wattLabel ?? this.wattLabel,
        panels: panels ?? this.panels,
        kw: kw ?? this.kw,
        pricePerKw: pricePerKw ?? this.pricePerKw,
        subsidy: subsidy ?? this.subsidy,
        is3phase: is3phase ?? this.is3phase,
        order: order ?? this.order,
        active: active ?? this.active,
        isCustom: isCustom ?? this.isCustom,
        schema: schema ?? this.schema,
      );
}
