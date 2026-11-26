import 'package:flutter/services.dart' show rootBundle;

/// Resolves the panel-count design image for a given number of panels.
///
/// Assets exist with mixed extensions (`solar_plant_11_panels.jpeg`,
/// `solar_plant_8_panels.png`, …) and not every count is available, so this
/// picks the closest existing file instead of showing a broken image.
class PanelImage {
  PanelImage._();

  /// Candidate counts: exact, then nearest lower, then nearest higher.
  static const List<int> _known = [4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 19];
  static const List<String> _exts = ['png', 'jpeg', 'jpg'];

  static final Map<int, String> _cache = {};

  /// Returns an asset path for [panels], or null if none can be loaded.
  static Future<String?> resolve(int panels) async {
    if (panels <= 0) return null;
    if (_cache.containsKey(panels)) return _cache[panels];

    // Build a candidate order: exact → nearest lower → nearest higher.
    final order = <int>[panels];
    final lower = _known.where((n) => n < panels).toList()..sort((a, b) => b.compareTo(a));
    final higher = _known.where((n) => n > panels).toList()..sort();
    order.addAll(lower);
    order.addAll(higher);

    for (final n in order) {
      for (final ext in _exts) {
        final path = 'assets/images/solar_plant_${n}_panels.$ext';
        try {
          await rootBundle.load(path);
          _cache[panels] = path;
          return path;
        } catch (_) {
          // try next
        }
      }
    }
    return null;
  }
}
