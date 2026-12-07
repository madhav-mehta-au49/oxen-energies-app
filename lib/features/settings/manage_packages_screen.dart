import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../models/quote_package.dart';
import '../../providers/data_hub.dart';

/// Add / edit / delete residential quotation packages.
///
/// The list lives in Firestore (`packages`), so changes sync to every device
/// without an app update.
class ManagePackagesScreen extends StatelessWidget {
  const ManagePackagesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final hub = context.watch<DataHub>();
    final packages = hub.packages;

    return Scaffold(
      backgroundColor: const Color(0xFFF2F6FC),
      appBar: AppBar(
        backgroundColor: const Color(0xFF071440),
        foregroundColor: Colors.white,
        title: const Text('Manage Packages',
            style: TextStyle(fontFamily: 'Outfit', fontSize: 17)),
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: const Color(0xFFF9B417),
        foregroundColor: const Color(0xFF071440),
        icon: const Icon(Icons.add),
        label: const Text('Add Package',
            style: TextStyle(fontWeight: FontWeight.w700)),
        onPressed: () => _openEditor(context, hub, null),
      ),
      body: packages.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'No packages yet.\nTap "Add Package" to create one.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, color: Color(0xFF627193)),
                ),
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
              itemCount: packages.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, i) {
                final p = packages[i];
                return Card(
                  elevation: 0,
                  color: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: const BorderSide(color: Color(0xFFE2E8F0)),
                  ),
                  child: ListTile(
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    leading: CircleAvatar(
                      backgroundColor: p.active
                          ? const Color(0xFFE8F1FF)
                          : const Color(0xFFF1F5F9),
                      child: Text('${p.panels}',
                          style: TextStyle(
                              fontWeight: FontWeight.w800,
                              color: p.active
                                  ? const Color(0xFF0B1F5C)
                                  : const Color(0xFF94A3B8))),
                    ),
                    title: Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${p.kw.toStringAsFixed(2)} kW • ${p.brand} ${p.wattLabel}',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: p.active
                                  ? const Color(0xFF071440)
                                  : const Color(0xFF94A3B8),
                            ),
                          ),
                        ),
                        if (p.is3phase)
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: const Color(0xFFEDE9FE),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Text('3φ',
                                style: TextStyle(
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w800,
                                    color: Color(0xFF6D28D9))),
                          ),
                        if (p.isCustom)
                          const Padding(
                            padding: EdgeInsets.only(left: 6),
                            child: Text('custom',
                                style: TextStyle(
                                    fontSize: 9,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFFB45309))),
                          ),
                      ],
                    ),
                    subtitle: Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Text(
                        '₹${_inr(p.pricePerKw)}/kW  •  Amount ₹${_inr(p.amount)}  •  Subsidy ₹${_inr(p.subsidy)}  •  Net ₹${_inr(p.costToCustomer)}',
                        style: const TextStyle(
                            fontSize: 11, color: Color(0xFF627193)),
                      ),
                    ),
                    trailing: PopupMenuButton<String>(
                      icon: const Icon(Icons.more_vert,
                          color: Color(0xFF627193)),
                      onSelected: (v) async {
                        if (v == 'edit') {
                          _openEditor(context, hub, p);
                        } else if (v == 'toggle') {
                          await hub.savePackage(p.copyWith(active: !p.active));
                        } else if (v == 'delete') {
                          final ok = await _confirmDelete(context, p);
                          if (ok) await hub.deletePackage(p.id);
                        }
                      },
                      itemBuilder: (_) => [
                        const PopupMenuItem(
                            value: 'edit',
                            child: Text('Edit', style: TextStyle(fontSize: 13))),
                        PopupMenuItem(
                            value: 'toggle',
                            child: Text(p.active ? 'Disable' : 'Enable',
                                style: const TextStyle(fontSize: 13))),
                        const PopupMenuItem(
                            value: 'delete',
                            child: Text('Delete',
                                style: TextStyle(
                                    fontSize: 13, color: Color(0xFFDC2626)))),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }

  static String _inr(num v) {
    final s = v.round().toString();
    // simple Indian grouping
    if (s.length <= 3) return s;
    final last3 = s.substring(s.length - 3);
    var rest = s.substring(0, s.length - 3);
    final parts = <String>[];
    while (rest.length > 2) {
      parts.insert(0, rest.substring(rest.length - 2));
      rest = rest.substring(0, rest.length - 2);
    }
    if (rest.isNotEmpty) parts.insert(0, rest);
    return '${parts.join(',')},$last3';
  }

  Future<bool> _confirmDelete(BuildContext context, QuotePackage p) async {
    final r = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('Delete package?'),
        content: Text(
            '${p.kw.toStringAsFixed(2)} kW • ${p.brand} ${p.wattLabel}\n\n'
            'This removes it for everyone. Existing quotations are not affected.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel')),
          TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Delete',
                  style: TextStyle(color: Color(0xFFDC2626)))),
        ],
      ),
    );
    return r ?? false;
  }

  Future<void> _openEditor(
      BuildContext context, DataHub hub, QuotePackage? existing) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PackageEditorScreen(existing: existing),
      ),
    );
  }
}

/// Add / edit form for a single package.
class PackageEditorScreen extends StatefulWidget {
  final QuotePackage? existing;
  const PackageEditorScreen({super.key, this.existing});

  @override
  State<PackageEditorScreen> createState() => _PackageEditorScreenState();
}

class _PackageEditorScreenState extends State<PackageEditorScreen> {
  late final TextEditingController _brand;
  late final TextEditingController _watt;
  late final TextEditingController _panels;
  late final TextEditingController _kw;
  late final TextEditingController _price;
  late final TextEditingController _subsidy;
  bool _three = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _brand = TextEditingController(text: e?.brand ?? 'Waaree TOPCon');
    _watt = TextEditingController(text: e?.wattLabel ?? '');
    _panels = TextEditingController(text: e == null ? '' : '${e.panels}');
    _kw = TextEditingController(text: e == null ? '' : e.kw.toStringAsFixed(2));
    _price = TextEditingController(text: e == null ? '' : '${e.pricePerKw}');
    _subsidy = TextEditingController(text: e == null ? '78000' : '${e.subsidy}');
    _three = e?.is3phase ?? false;
  }

  @override
  void dispose() {
    for (final c in [_brand, _watt, _panels, _kw, _price, _subsidy]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final kw = double.tryParse(_kw.text.trim()) ?? 0;
    final price = int.tryParse(_price.text.trim()) ?? 0;
    if (kw <= 0 || price <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Enter a valid capacity (kW) and price per kW')));
      return;
    }
    setState(() => _saving = true);
    final hub = context.read<DataHub>();
    final id = widget.existing?.id ??
        'pkg_${DateTime.now().millisecondsSinceEpoch}';
    final order = widget.existing?.order ??
        (hub.packages.isEmpty
            ? 0
            : hub.packages.map((e) => e.order).reduce((a, b) => a > b ? a : b) +
                1);
    final pkg = QuotePackage(
      id: id,
      brand: _brand.text.trim().isEmpty ? 'Waaree TOPCon' : _brand.text.trim(),
      wattLabel: _watt.text.trim(),
      panels: int.tryParse(_panels.text.trim()) ?? 0,
      kw: kw,
      pricePerKw: price,
      subsidy: int.tryParse(_subsidy.text.trim()) ?? 0,
      is3phase: _three,
      order: order,
      active: widget.existing?.active ?? true,
      isCustom: widget.existing?.isCustom ?? true,
    );
    try {
      await hub.savePackage(pkg);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Failed to save: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF2F6FC),
      appBar: AppBar(
        backgroundColor: const Color(0xFF071440),
        foregroundColor: Colors.white,
        title: Text(widget.existing == null ? 'Add Package' : 'Edit Package',
            style: const TextStyle(fontFamily: 'Outfit', fontSize: 17)),
      ),
      body: SafeArea(
        top: false,
        child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _field('Panel Brand', _brand, hint: 'Waaree TOPCon'),
          _field('Watt Label', _watt, hint: '610/615'),
          Row(children: [
            Expanded(child: _field('No. of Panels', _panels, number: true)),
            const SizedBox(width: 10),
            Expanded(
                child: _field('Capacity (kW)', _kw,
                    number: true, decimal: true, hint: '6.16')),
          ]),
          _field('Price per kW (incl. GST)', _price,
              number: true, prefix: '₹'),
          _field('PM Surya Ghar Subsidy', _subsidy, number: true, prefix: '₹'),
          const SizedBox(height: 4),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _three,
            activeThumbColor: const Color(0xFFF9B417),
            title: const Text('3 Phase connection',
                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
            subtitle: const Text(
                'Shows the ₹1,960 PGVCL 3-phase meter charge (≤ 6 kW)',
                style: TextStyle(fontSize: 11, color: Color(0xFF627193))),
            onChanged: (v) => setState(() => _three = v),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 48,
            child: ElevatedButton(
              onPressed: _saving ? null : _save,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFF9B417),
                foregroundColor: const Color(0xFF071440),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
              ),
              child: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : Text(widget.existing == null ? 'Add Package' : 'Save Changes',
                      style: const TextStyle(
                          fontSize: 14, fontWeight: FontWeight.w800)),
            ),
          ),
        ],
        ),
      ),
    );
  }

  Widget _field(String label, TextEditingController c,
      {bool number = false,
      bool decimal = false,
      String? hint,
      String? prefix}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label.toUpperCase(),
              style: const TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.5,
                  color: Color(0xFF627193))),
          const SizedBox(height: 5),
          TextField(
            controller: c,
            keyboardType: number
                ? (decimal
                    ? const TextInputType.numberWithOptions(decimal: true)
                    : TextInputType.number)
                : TextInputType.text,
            inputFormatters: number
                ? [
                    FilteringTextInputFormatter.allow(
                        decimal ? RegExp(r'[0-9.]') : RegExp(r'[0-9]')),
                  ]
                : null,
            decoration: InputDecoration(
              hintText: hint,
              prefixText: prefix,
              filled: true,
              fillColor: const Color(0xFFEAF2FF),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
              border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: Color(0xFFD6E4F5))),
              enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: Color(0xFFD6E4F5))),
              focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide:
                      const BorderSide(color: Color(0xFF0B1F5C), width: 1.2)),
            ),
          ),
        ],
      ),
    );
  }
}
