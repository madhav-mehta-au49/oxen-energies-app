import '../models/quote_package.dart';

/// Oxen Energies residential packages (defaults).
///
/// Prices are **GST-inclusive** ₹/kW. Used to seed the Firestore
/// `packages` collection on first run; after that the collection is the
/// source of truth (editable from Settings → Manage Packages).
const String _brand = 'Waaree TOPCon';
const String _brandGu = 'વારી ટોપકોન';

List<QuotePackage> defaultQuotePackages() {
  var order = 0;
  QuotePackage p({
    required String id,
    required String watt,
    required int panels,
    required double kw,
    required int pricePerKw,
    int subsidy = 78000,
    bool three = false,
  }) =>
      QuotePackage(
        id: id,
        brand: _brand,
        brandGu: _brandGu,
        wattLabel: watt,
        panels: panels,
        kw: kw,
        pricePerKw: pricePerKw,
        subsidy: subsidy,
        is3phase: three,
        order: order++,
      );

  return [
    // ── Waaree TOPCon 540/545 Wp ──
    p(id: 'w540_4', watt: '540/545', panels: 4, kw: 2.18, pricePerKw: 55181, subsidy: 62880),
    p(id: 'w540_6', watt: '540/545', panels: 6, kw: 3.24, pricePerKw: 47225),
    p(id: 'w540_8', watt: '540/545', panels: 8, kw: 4.32, pricePerKw: 46528),
    p(id: 'w540_10', watt: '540/545', panels: 10, kw: 5.40, pricePerKw: 47122),

    // ── Waaree TOPCon 580 Wp ──
    p(id: 'w580_6', watt: '580', panels: 6, kw: 3.48, pricePerKw: 47582),
    p(id: 'w580_7', watt: '580', panels: 7, kw: 4.06, pricePerKw: 49376),
    p(id: 'w580_8', watt: '580', panels: 8, kw: 4.64, pricePerKw: 47679),
    p(id: 'w580_10', watt: '580', panels: 10, kw: 5.80, pricePerKw: 47265),

    // ── Waaree 610/615 Wp TOPCon ──
    p(id: 'w615_6', watt: '610/615', panels: 6, kw: 3.69, pricePerKw: 48387),
    p(id: 'w615_7', watt: '610/615', panels: 7, kw: 4.31, pricePerKw: 49077),
    p(id: 'w615_8', watt: '610/615', panels: 8, kw: 4.92, pricePerKw: 49242),
    p(id: 'w615_10', watt: '610/615', panels: 10, kw: 6.16, pricePerKw: 47718),
    p(id: 'w615_12', watt: '610/615', panels: 12, kw: 7.38, pricePerKw: 47835, three: true),
    p(id: 'w615_14', watt: '610/615', panels: 14, kw: 8.61, pricePerKw: 47835, three: true),
    p(id: 'w615_16', watt: '610/615', panels: 16, kw: 9.84, pricePerKw: 47835, three: true),
  ];
}
