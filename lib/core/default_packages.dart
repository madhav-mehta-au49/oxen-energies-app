import '../models/quote_package.dart';

/// Oxen Energies residential packages — taken **exactly** from the client's
/// price list (Panels / kW / ₹/kW / Subsidy / Cost to customer).
///
/// Prices are **GST-INCLUSIVE** ₹/kW. Used to seed / sync the Firestore
/// `packages` collection; after that the collection is the source of truth
/// (editable from Settings → Manage Packages).
const String _brandGen = 'Waaree TOPCon';

/// Bump when the defaults change so already-seeded docs get refreshed once.
const int kPackageSchema = 2;

List<QuotePackage> defaultQuotePackages() {
  var order = 0;

  QuotePackage p({
    required String watt,
    required int panels,
    required double kw,
    required int pricePerKw,
    required int subsidy,
  }) {
    // 3-phase for anything above 6 kW (matches the client's rule).
    final three = kw > 6;
    return QuotePackage(
      id: 'w${_wattId(watt)}_$panels',
      brand: _brandGen,
      brandGu: 'વારી ટોપકોન',
      wattLabel: watt,
      panels: panels,
      kw: kw,
      pricePerKw: pricePerKw,
      subsidy: subsidy,
      is3phase: three,
      order: order++,
      schema: kPackageSchema,
    );
  }

  return [
    // ───────────────── Waaree TOPCon 540/545 Wp (13) ─────────────────
    p(watt: '540/545', panels: 4, kw: 2.16, pricePerKw: 55181, subsidy: 62880),
    p(watt: '540/545', panels: 5, kw: 2.70, pricePerKw: 51514, subsidy: 72600),
    p(watt: '540/545', panels: 6, kw: 3.24, pricePerKw: 47225, subsidy: 78000),
    p(watt: '540/545', panels: 7, kw: 3.78, pricePerKw: 47262, subsidy: 78000),
    p(watt: '540/545', panels: 8, kw: 4.32, pricePerKw: 46528, subsidy: 78000),
    p(watt: '540/545', panels: 9, kw: 4.86, pricePerKw: 47863, subsidy: 78000),
    p(watt: '540/545', panels: 10, kw: 5.40, pricePerKw: 47122, subsidy: 78000),
    p(watt: '540/545', panels: 11, kw: 5.94, pricePerKw: 47349, subsidy: 78000),
    p(watt: '540/545', panels: 14, kw: 7.56, pricePerKw: 48860, subsidy: 78000),
    p(watt: '540/545', panels: 15, kw: 8.10, pricePerKw: 48907, subsidy: 78000),
    p(watt: '540/545', panels: 16, kw: 8.64, pricePerKw: 48637, subsidy: 78000),
    p(watt: '540/545', panels: 18, kw: 9.72, pricePerKw: 47832, subsidy: 78000),
    p(watt: '540/545', panels: 20, kw: 10.80, pricePerKw: 48039, subsidy: 78000),

    // ───────────────── Waaree TOPCon 580 Wp (12) ─────────────────
    p(watt: '580', panels: 4, kw: 2.32, pricePerKw: 53345, subsidy: 65760),
    p(watt: '580', panels: 5, kw: 2.90, pricePerKw: 51522, subsidy: 76200),
    p(watt: '580', panels: 6, kw: 3.48, pricePerKw: 47582, subsidy: 78000),
    p(watt: '580', panels: 7, kw: 4.06, pricePerKw: 49376, subsidy: 78000),
    p(watt: '580', panels: 8, kw: 4.64, pricePerKw: 47679, subsidy: 78000),
    p(watt: '580', panels: 9, kw: 5.22, pricePerKw: 47437, subsidy: 78000),
    p(watt: '580', panels: 10, kw: 5.80, pricePerKw: 47265, subsidy: 78000),
    p(watt: '580', panels: 11, kw: 6.38, pricePerKw: 47341, subsidy: 78000),
    p(watt: '580', panels: 14, kw: 8.12, pricePerKw: 46367, subsidy: 78000),
    p(watt: '580', panels: 15, kw: 8.70, pricePerKw: 45703, subsidy: 78000),
    p(watt: '580', panels: 16, kw: 9.28, pricePerKw: 46186, subsidy: 78000),
    p(watt: '580', panels: 18, kw: 10.44, pricePerKw: 45929, subsidy: 78000),

    // ───────────────── Waaree 615 Wp TOPCon (11) ─────────────────
    p(watt: '615', panels: 4, kw: 2.46, pricePerKw: 52722, subsidy: 68280),
    p(watt: '615', panels: 5, kw: 3.075, pricePerKw: 50201, subsidy: 79350),
    p(watt: '615', panels: 6, kw: 3.69, pricePerKw: 48387, subsidy: 78000),
    p(watt: '615', panels: 7, kw: 4.305, pricePerKw: 49077, subsidy: 78000),
    p(watt: '615', panels: 8, kw: 4.92, pricePerKw: 49242, subsidy: 78000),
    p(watt: '615', panels: 9, kw: 5.535, pricePerKw: 48652, subsidy: 78000),
    p(watt: '615', panels: 10, kw: 6.15, pricePerKw: 47718, subsidy: 78000),
    p(watt: '615', panels: 16, kw: 9.84, pricePerKw: 47835, subsidy: 78000),
    p(watt: '615', panels: 17, kw: 10.455, pricePerKw: 47334, subsidy: 78000),
    p(watt: '615', panels: 18, kw: 11.07, pricePerKw: 47113, subsidy: 78000),
    p(watt: '615', panels: 19, kw: 11.685, pricePerKw: 47153, subsidy: 78000),
  ];
}

String _wattId(String watt) => watt.replaceAll('/', '').replaceAll('.', '');
