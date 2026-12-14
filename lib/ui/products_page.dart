import 'package:flutter/material.dart';
import '../core/format.dart';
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
    final ok = await confirmDialog(context, 'حذف المنتج', 'هل تريد حذف "${p.name}"؟\nستبقى الفواتير السابقة محفوظة كما هي.');
    if (!ok || !mounted) return;
    await guard(context, () => Repo.instance.deleteProduct(p.id!));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('المنتجات والمخزون')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showSheet<void>(context, (c) => const _ProductSheet()),
        icon: const Icon(Icons.add),
        label: const Text('منتج جديد'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
            child: TextField(
              decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'بحث بالاسم أو الرمز', isDense: true),
              onChanged: (v) => setState(() => _q = v),
            ),
          ),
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
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceAround,
                          children: [
                            _info('عدد المنتجات', '${all.length}', kNavy),
                            _info('قيمة المخزون', Fmt.money(stock), kGreen),
                            InkWell(
                              onTap: () => setState(() => _lowOnly = !_lowOnly),
                              child: _info(_lowOnly ? 'عرض الكل' : 'منخفضة المخزون', '$lowCount', lowCount > 0 ? kOrange : kNavy),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (list.isEmpty)
                      SizedBox(
                        height: 260,
                        child: EmptyState(
                          icon: Icons.inventory_2_outlined,
                          text: all.isEmpty ? 'لا توجد منتجات بعد.\nأضف أول منتج بالزر أدناه.' : 'لا توجد منتجات مطابقة.',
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
    return Card(
      child: ListTile(
        onTap: () => showSheet<void>(context, (c) => _ProductSheet(existing: p)),
        leading: CircleAvatar(
          backgroundColor: (low ? kOrange : kNavy).withOpacity(0.14),
          child: Icon(low ? Icons.warning_amber_rounded : Icons.inventory_2_outlined, color: low ? kOrange : kNavy),
        ),
        title: Text(p.name),
        subtitle: Text(
          '${(p.code ?? '').isEmpty ? '' : 'الرمز: ${p.code} • '}${p.unit} • شراء: ${Fmt.money(p.cost)} • بيع: ${Fmt.money(p.price)}',
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(Fmt.qty(p.qty), style: TextStyle(fontWeight: FontWeight.bold, color: low ? kOrange : null)),
                Text(low ? (p.qty <= 0 ? 'نفد' : 'منخفض') : 'متوفر', style: Theme.of(context).textTheme.labelSmall),
              ],
            ),
            IconButton(onPressed: () => _delete(p), icon: const Icon(Icons.delete_outline), tooltip: 'حذف'),
          ],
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
            Text(existing == null ? 'منتج جديد' : 'تعديل المنتج', style: Theme.of(context).textTheme.titleLarge, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            TextFormField(
              controller: _name,
              decoration: const InputDecoration(labelText: 'اسم المنتج'),
              validator: (v) => (v ?? '').trim().isEmpty ? 'هذا الحقل مطلوب' : null,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(child: TextFormField(controller: _code, decoration: const InputDecoration(labelText: 'رمز المنتج (اختياري)'))),
                const SizedBox(width: 8),
                Expanded(child: TextFormField(controller: _unit, decoration: const InputDecoration(labelText: 'وحدة القياس'))),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: MoneyField(controller: _cost, label: 'سعر الشراء', allowZero: true)),
                const SizedBox(width: 8),
                Expanded(child: MoneyField(controller: _price, label: 'سعر البيع', allowZero: true)),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: QtyField(
                    controller: _qty,
                    label: 'الكمية المتوفرة',
                    helper: existing == null ? 'الرصيد الافتتاحي يُثبَّت كقيد مخزون/رأس مال' : 'أي تغيير يُسجَّل كتسوية محاسبية',
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(child: QtyField(controller: _min, label: 'حد التنبيه')),
              ],
            ),
            const SizedBox(height: 16),
            FilledButton(onPressed: _saving ? null : _save, child: const Text('حفظ')),
            if (existing != null) ...[
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _adjust,
                icon: const Icon(Icons.tune),
                label: const Text('تسوية كمية (إدخال/إخراج)'),
              ),
              const SizedBox(height: 16),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text('سجل حركة المخزون', style: Theme.of(context).textTheme.titleSmall),
              ),
              const SizedBox(height: 8),
              FutureBuilder<List<StockMove>>(
                future: Repo.instance.stockMoves(existing.id!),
                builder: (context, snap) {
                  final moves = snap.data ?? [];
                  if (moves.isEmpty) {
                    return const Padding(
                      padding: EdgeInsets.all(8),
                      child: Text('لا توجد حركات مسجلة بعد', style: TextStyle(color: Colors.grey)),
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
        'sale' => 'بيع',
        'purchase' => 'شراء',
        'return_in' => 'مرتجع وارد',
        'return_out' => 'مرتجع صادر',
        'adjust_in' => 'إدخال يدوي',
        'adjust_out' => 'إخراج يدوي',
        'cancel_in' => 'إلغاء فاتورة',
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
      title: const Text('تسوية المخزون'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('الرصيد الحالي: ${Fmt.qty(widget.product.qty)} ${widget.product.unit}'),
          const SizedBox(height: 12),
          SegmentedButton<bool>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: true, label: Text('إدخال'), icon: Icon(Icons.arrow_downward)),
              ButtonSegment(value: false, label: Text('إخراج'), icon: Icon(Icons.arrow_upward)),
            ],
            selected: {_in},
            onSelectionChanged: (v) => setState(() => _in = v.first),
          ),
          const SizedBox(height: 12),
          QtyField(controller: _qty, label: 'الكمية', allowZero: false),
          const SizedBox(height: 12),
          TextField(controller: _note, decoration: const InputDecoration(labelText: 'سبب التسوية (اختياري)')),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
        FilledButton(
          onPressed: () {
            final q = Fmt.parseQty(_qty.text);
            if (q == null || q <= 0) {
              showMsg(context, 'أدخل كمية صحيحة', error: true);
              return;
            }
            Navigator.pop(context, (_in ? q : -q, _note.text.trim().isEmpty ? null : _note.text.trim()));
          },
          child: const Text('تنفيذ'),
        ),
      ],
    );
  }
}
