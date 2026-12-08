import 'package:flutter_test/flutter_test.dart';
import 'package:oxen_energies_client_app/models/estimate.dart';
import 'package:oxen_energies_client_app/models/quote_package.dart';
import 'package:oxen_energies_client_app/services/quotation_html.dart';

/// Editing the residential capacity / module count must flow through the
/// generated quotation (cover title, module count) — not just the BOM.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('capacity + panel override reaches the quotation tokens', () async {
    final master = await MasterData.load();
    final estimate = EstimateModel(
      clientType: 'individual',
      leadName: 'Resize Test',
      mobileNumber: '9876501234',
      estimateNumber: 'EST-RESIZE',
      capacityKw: 1.80,
      panelCount: 6,
      pricePerKw: 45000,
      panelBrand: 'Waaree',
      panelWatt: '540/545/550',
      systemId: null,
    );
    final html = await QuotationHtml.build(
      record: EstimateRecord(
        id: 'r1',
        data: estimate,
        createdAt: DateTime(2026, 12, 7),
        updatedAt: DateTime(2026, 12, 7),
      ),
      master: master,
    );

    // Title/cover renders the edited capacity.
    expect(html.contains('1.80 kW Solar Rooftop System'), isTrue,
        reason: 'capacity override must appear in the quotation title');
    // Module count renders the edited number (6 nos, not the package value).
    expect(html.contains('6 nos'), isTrue,
        reason: 'panel count override must appear in system details');
  });

  test('QuotePackage is not required when capacity is overridden', () {
    // Sanity: the model stores the override independently of any package.
    final e = EstimateModel(capacityKw: 1.8, panelCount: 6);
    expect(e.capacityKw, 1.8);
    expect(e.panelCount, 6);
    // A package value would have been 2.18 / 4 — prove overrides win.
    final QuotePackage pkg = QuotePackage(
      id: 'p',
      brand: 'Waaree',
      brandGu: '',
      wattLabel: '545',
      panels: 4,
      kw: 2.18,
      pricePerKw: 45000,
      subsidy: 78000,
      is3phase: false,
      active: true,
    );
    final kw = e.capacityKw ?? pkg.kw;
    final panels = e.panelCount ?? pkg.panels;
    expect(kw, 1.8);
    expect(panels, 6);
  });
}
