import 'package:flutter/material.dart';
import '../core/format.dart';
import '../core/l10n.dart';
import '../data/models.dart';
import '../data/repo.dart';
import 'widgets.dart';

class ProductsPage extends StatefulWidget {
  const ProductsPage({super.key});
  @override
  State<ProductsPage> createState() => _ProductsPageState();
}

class _ProductsPageState extends State<ProductsPage> {
  String _q = '';
  bool _lowOnly = false;

  Future<void> _delete(Product p) async {
    final ok = await confirmDialog(context, L10n.tr('prod_delete_title'), L10n.tr('prod_delete_msg').replaceAll('{name}', p.name));
    if (!ok || !mounted) return;
    await guard(context, () => Repo.instance.deleteProduct(p.id!));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: appBar(context, 'prod_title'),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showSheet<void>(context, (c) => const _ProductSheet()),
        icon: const Icon(Icons.add),
        label: Text(L10n.tr('prod_new')),
      ),
      body: Column(
        children: [
          SearchField(hintKey: 'prod_search_hint', onChanged: (v) => setState(() => _q = v)),
          Expanded(
            child: Loader<List<Product>>(
              depKey: _q,
              load: () => Repo.instance.products(q: _q),
              builder: (context, all) {
                final list = _lowOnly ? all.where((p) => p.low).toList() : all;
                var stock = 0;
                for (final p in all) {
                  stock += (p.qty * p.cost).round();
                }
                final lowCount = all.where((p) => p.low).length;
                return ListView(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 90),
                  children: [
                    AppCard(
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          _info(L10n.tr('prod_count'), '${all.length}', kNavy),
                          _info(L10n.tr('prod_stock_value'), Fmt.money(stock), kGreen),
                          InkWell(
                            onTap: () => setState(() => _lowOnly = !_lowOnly),
                            child: _info(_lowOnly ? L10n.tr('prod_show_all') : L10n.tr('prod_low_filter'), '$lowCount', lowCount > 0 ? kOrange : kNavy),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (list.isEmpty)
                      SizedBox(
                        height: 260,
                        child: EmptyState(
                          icon: Icons.inventory_2_outlined,
                          text: all.isEmpty ? L10n.tr('prod_empty') : L10n.tr('prod_empty_filtered'),
                        ),
                      )
                    else
                      for (final p in list) _tile(p),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _info(String label, String value, Color c) => Column(
        children: [
          Text(label, style: Theme.of(context).textTheme.labelMedium),
          const SizedBox(height: 4),
          Text(value, style: TextStyle(color: c, fontWeight: FontWeight.bold)),
        ],
      );

  Widget _tile(Product p) {
    final low = p.low;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: AppCard(
        padding: EdgeInsets.zero,
        onTap: () => showSheet<void>(context, (c) => _ProductSheet(existing: p)),
        child: ListTile(
          leading: CircleAvatar(
            backgroundColor: (low ? kOrange : kRoyal).withOpacity(0.14),
            child: Icon(low ? Icons.warning_amber_rounded : Icons.inventory_2_outlined, color: low ? kOrange : kRoyal),
          ),
          title: Text(p.name),
          subtitle: Text(
            '${(p.code ?? '').isEmpty ? '' : '${L10n.tr('prod_code')}: ${p.code} • '}${L10n.trv(p.unit)} • ${L10n.tr('prod_buy')}: ${Fmt.money(p.cost)} • ${L10n.tr('prod_sell')}: ${Fmt.money(p.price)}',
          ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(Fmt.qty(p.qty), style: TextStyle(fontWeight: FontWeight.bold, color: low ? kOrange : null)),
                  Text(low ? (p.qty <= 0 ? L10n.tr('prod_out') : L10n.tr('prod_low')) : L10n.tr('prod_available'), style: Theme.of(context).textTheme.labelSmall),
                ],
              ),
              IconButton(onPressed: () => _delete(p), icon: const Icon(Icons.delete_outline), tooltip: L10n.tr('delete_')),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProductSheet extends StatefulWidget {
  final Product? existing;
  const _ProductSheet({this.existing});
  @override
  State<_ProductSheet> createState() => _ProductSheetState();
}

class _ProductSheetState extends State<_ProductSheet> {
  final _key = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _code = TextEditingController();
  final _unit = TextEditingController(text: 'قطعة');
  final _cost = TextEditingController();
  final _price = TextEditingController();
  final _qty = TextEditingController(text: '0');
  final _min = TextEditingController(text: '5');
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final p = widget.existing;
    if (p != null) {
      _name.text = p.name;
      _code.text = p.code ?? '';
      _unit.text = p.unit;
      _cost.text = Fmt.centsText(p.cost);
      _price.text = Fmt.centsText(p.price);
      _qty.text = Fmt.qty(p.qty);
      _min.text = Fmt.qty(p.minQty);
    }
  }

  @override
  void dispose() {
    for (final c in [_name, _code, _unit, _cost, _price, _qty, _min]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_key.currentState!.validate()) return;
    setState(() => _saving = true);
    final p = Product(
      id: widget.existing?.id,
      name: _name.text,
      code: _code.text,
      unit: _unit.text,
      cost: Fmt.parseCents(_cost.text)!,
      price: Fmt.parseCents(_price.text)!,
      qty: Fmt.parseQty(_qty.text)!,
      minQty: Fmt.parseQty(_min.text)!,
    );
    final ok = await guard(context, () => Repo.instance.saveProduct(p));
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) Navigator.pop(context);
  }

  Future<void> _adjust() async {
    final p = widget.existing!;
    final r = await showDialog<(double, String?)>(
      context: context,
      builder: (c) => _AdjustDialog(product: p),
    );
    if (r == null || !mounted) return;
    final ok = await guard(context, () => Repo.instance.adjustStock(
          productId: p.id!,
          delta: r.$1,
          cost: p.cost,
          date: Fmt.date(DateTime.now()),
          note: r.$2,
        ));
    if (ok && mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final existing = widget.existing;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Form(
        key: _key,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(L10n.tr(existing == null ? 'prod_new_title' : 'prod_edit_title'), style: Theme.of(context).textTheme.titleLarge, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            TextFormField(
              controller: _name,
              decoration: InputDecoration(labelText: L10n.tr('name')),
              validator: (v) => (v ?? '').trim().isEmpty ? L10n.tr('required_field') : null,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(child: TextFormField(controller: _code, decoration: InputDecoration(labelText: L10n.tr('prod_code_optional')))),
                const SizedBox(width: 8),
                Expanded(child: TextFormField(controller: _unit, decoration: InputDecoration(labelText: L10n.tr('prod_unit')))),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: MoneyField(controller: _cost, label: L10n.tr('prod_cost'), allowZero: true)),
                const SizedBox(width: 8),
                Expanded(child: MoneyField(controller: _price, label: L10n.tr('prod_price'), allowZero: true)),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: QtyField(
                    controller: _qty,
                    label: L10n.tr('prod_qty_available'),
                    helper: existing == null ? L10n.tr('prod_qty_helper_new') : L10n.tr('prod_qty_helper_edit'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(child: QtyField(controller: _min, label: L10n.tr('prod_min_qty'))),
              ],
            ),
            const SizedBox(height: 16),
            FilledButton(onPressed: _saving ? null : _save, child: Text(L10n.tr('save'))),
            if (existing != null) ...[
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _adjust,
                icon: const Icon(Icons.tune),
                label: Text(L10n.tr('prod_adjust')),
              ),
              const SizedBox(height: 16),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text(L10n.tr('prod_stock_log'), style: Theme.of(context).textTheme.titleSmall),
              ),
              const SizedBox(height: 8),
              FutureBuilder<List<StockMove>>(
                future: Repo.instance.stockMoves(existing.id!),
                builder: (context, snap) {
                  final moves = snap.data ?? [];
                  if (moves.isEmpty) {
                    return Padding(
                      padding: const EdgeInsets.all(8),
                      child: Text(L10n.tr('prod_no_moves'), style: const TextStyle(color: Colors.grey)),
                    );
                  }
                  return Column(
                    children: [
                      for (final m in moves.take(15))
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(
                            m.qty > 0 ? Icons.arrow_circle_down : Icons.arrow_circle_up,
                            color: m.qty > 0 ? kGreen : kRed,
                            size: 20,
                          ),
                          title: Text('${Fmt.qty(m.qty.abs())} × ${Fmt.money(m.unitCost)}', style: const TextStyle(fontSize: 13)),
                          subtitle: Text('${m.date} • ${_kindLabel(m.kind)}${(m.note ?? '').isEmpty ? '' : ' • ${m.note}'}', style: const TextStyle(fontSize: 11)),
                          trailing: Text(Fmt.money((m.qty.abs() * m.unitCost).round()), style: const TextStyle(fontSize: 13)),
                        ),
                    ],
                  );
                },
              ),
            ],
          ],
        ),
      ),
    );
  }

  String _kindLabel(String kind) => switch (kind) {
        'sale' => L10n.tr('prod_sell'),
        'purchase' => L10n.tr('pur_invoice'),
        'return_in' => L10n.trv('مرتجع وارد'),
        'return_out' => L10n.trv('مرتجع صادر'),
        'adjust_in' => L10n.trv('إدخال يدوي'),
        'adjust_out' => L10n.trv('إخراج يدوي'),
        'cancel_in' => L10n.trv('إلغاء فاتورة'),
        _ => kind,
      };
}

class _AdjustDialog extends StatefulWidget {
  final Product product;
  const _AdjustDialog({required this.product});
  @override
  State<_AdjustDialog> createState() => _AdjustDialogState();
}

class _AdjustDialogState extends State<_AdjustDialog> {
  final _qty = TextEditingController();
  final _note = TextEditingController();
  bool _in = true;

  @override
  void dispose() {
    _qty.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(L10n.tr('prod_adjust_title')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('${L10n.tr('prod_current_balance')}: ${Fmt.qty(widget.product.qty)} ${L10n.trv(widget.product.unit)}'),
          const SizedBox(height: 12),
          SegmentedButton<bool>(
            showSelectedIcon: false,
            segments: [
              ButtonSegment(value: true, label: Text(L10n.tr('prod_adjust_in')), icon: const Icon(Icons.arrow_downward)),
              ButtonSegment(value: false, label: Text(L10n.tr('prod_adjust_out')), icon: const Icon(Icons.arrow_upward)),
            ],
            selected: {_in},
            onSelectionChanged: (v) => setState(() => _in = v.first),
          ),
          const SizedBox(height: 12),
          QtyField(controller: _qty, label: L10n.tr('quantity'), allowZero: false),
          const SizedBox(height: 12),
          TextField(controller: _note, decoration: InputDecoration(labelText: L10n.tr('prod_adjust_reason'))),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(L10n.tr('cancel'))),
        FilledButton(
          onPressed: () {
            final q = Fmt.parseQty(_qty.text);
            if (q == null || q <= 0) {
              showMsg(context, L10n.tr('prod_adjust_err'), error: true);
              return;
            }
            Navigator.pop(context, (_in ? q : -q, _note.text.trim().isEmpty ? null : _note.text.trim()));
          },
          child: Text(L10n.tr('prod_execute')),
        ),
      ],
    );
  }
}
