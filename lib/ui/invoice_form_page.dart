import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../core/format.dart';
import '../data/models.dart';
import '../data/repo.dart';
import 'customers_page.dart';
import 'widgets.dart';

class _Line {
  final int? productId;
  final String name;
  final double maxQty;
  final int unitCost;
  final TextEditingController qty;
  final TextEditingController price;

  _Line({required this.productId, required this.name, required this.maxQty, required this.unitCost, required double q, required int p})
      : qty = TextEditingController(text: Fmt.qty(q)),
        price = TextEditingController(text: Fmt.centsText(p));

  double get q => Fmt.parseQty(qty.text) ?? 0;
  int get p => Fmt.parseCents(price.text) ?? 0;
  int get total => (q * p).round();

  void dispose() {
    qty.dispose();
    price.dispose();
  }
}

class InvoiceFormPage extends StatefulWidget {
  final InvoiceDetail? existing;
  const InvoiceFormPage({super.key, this.existing});
  @override
  State<InvoiceFormPage> createState() => _InvoiceFormPageState();
}

class _InvoiceFormPageState extends State<InvoiceFormPage> {
  final _key = GlobalKey<FormState>();
  final List<_Line> _lines = [];
  final _discount = TextEditingController();
  final _paid = TextEditingController(text: '0');
  final _note = TextEditingController();
  bool _paidTouched = false;
  bool _loading = true;
  bool _saving = false;
  String _method = kPaymentMethods.first;
  DateTime _date = DateTime.now();
  int? _customerId;
  List<Customer> _customers = [];

  int get _subtotal => _lines.fold<int>(0, (s, l) => s + l.total);
  int get _discountC => Fmt.parseCents(_discount.text) ?? 0;
  int get _total => math.max(0, _subtotal - _discountC);
  int get _paidC => Fmt.parseCents(_paid.text) ?? 0;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    _customers = await Repo.instance.customerList();
    final e = widget.existing;
    if (e != null) {
      final inv = e.invoice;
      _customerId = inv.customerId;
      _date = DateTime.tryParse(inv.date) ?? DateTime.now();
      _method = kPaymentMethods.contains(inv.method) ? inv.method : kPaymentMethods.first;
      _note.text = inv.note ?? '';
      _discount.text = inv.discount == 0 ? '' : Fmt.centsText(inv.discount);
      _paid.text = Fmt.centsText(inv.paid);
      _paidTouched = true;
      for (final it in e.items) {
        double max = 1e12;
        if (it.productId != null) {
          final p = await Repo.instance.product(it.productId!);
          max = p == null ? 1e12 : p.qty + it.qty;
        }
        _lines.add(_Line(productId: it.productId, name: it.name, maxQty: max, unitCost: it.unitCost, q: it.qty, p: it.unitPrice));
      }
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  void dispose() {
    for (final l in _lines) {
      l.dispose();
    }
    _discount.dispose();
    _paid.dispose();
    _note.dispose();
    super.dispose();
  }

  void _recalc() {
    setState(() {
      if (!_paidTouched) _paid.text = Fmt.centsText(_total);
    });
  }

  Future<void> _addProduct() async {
    final p = await showModalBottomSheet<Product>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (c) => const _ProductPicker(),
    );
    if (p == null) return;
    final existingIdx = _lines.indexWhere((l) => l.productId == p.id);
    if (existingIdx >= 0) {
      final l = _lines[existingIdx];
      if (l.q + 1 > l.maxQty + 0.000001) {
        if (mounted) showMsg(context, 'لا توجد كمية إضافية متوفرة من "${p.name}"', error: true);
        return;
      }
      l.qty.text = Fmt.qty(l.q + 1);
    } else {
      _lines.add(_Line(productId: p.id, name: p.name, maxQty: p.qty, unitCost: p.cost, q: 1, p: p.price));
    }
    _recalc();
  }

  Future<void> _addCustomer() async {
    final id = await showCustomerDialog(context);
    if (id == null) return;
    final list = await Repo.instance.customerList();
    if (!mounted) return;
    setState(() {
      _customers = list;
      _customerId = id;
    });
  }

  Future<void> _save() async {
    if (!_key.currentState!.validate()) return;
    if (_lines.isEmpty) {
      showMsg(context, 'أضف منتجاً واحداً على الأقل', error: true);
      return;
    }
    for (final l in _lines) {
      if (l.q <= 0) {
        showMsg(context, 'الكمية يجب أن تكون أكبر من صفر: ${l.name}', error: true);
        return;
      }
      if (l.q > l.maxQty + 0.000001) {
        showMsg(context, 'الكمية المتاحة من "${l.name}" هي ${Fmt.qty(l.maxQty)} فقط', error: true);
        return;
      }
    }
    final discount = _discountC;
    if (discount > _subtotal) {
      showMsg(context, 'الخصم أكبر من مجموع الفاتورة', error: true);
      return;
    }
    final total = _total;
    final paid = _paidC;
    if (paid > total) {
      showMsg(context, 'المبلغ المدفوع أكبر من إجمالي الفاتورة', error: true);
      return;
    }
    if (total - paid > 0 && _customerId == null) {
      showMsg(context, 'اختر العميل لتسجيل المبلغ المتبقي كدين', error: true);
      return;
    }
    final draft = InvoiceDraft(
      id: widget.existing?.invoice.id,
      customerId: _customerId,
      date: Fmt.date(_date),
      discount: discount,
      paid: paid,
      method: _method,
      note: _note.text,
      lines: [
        for (final l in _lines) DraftLine(productId: l.productId, name: l.name, qty: l.q, unitPrice: l.p, unitCost: l.unitCost),
      ],
    );
    setState(() => _saving = true);
    final ok = await guard(context, () => Repo.instance.saveInvoice(draft));
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) {
      Navigator.pop(context, true);
      showMsg(context, 'تم حفظ الفاتورة');
    }
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.existing != null;
    return Scaffold(
      appBar: AppBar(title: Text(editing ? 'تعديل فاتورة #${widget.existing!.invoice.number}' : 'فاتورة جديدة')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Form(
              key: _key,
              child: ListView(
                padding: const EdgeInsets.all(12),
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<int?>(
                          value: _customers.any((c) => c.id == _customerId) ? _customerId : null,
                          decoration: const InputDecoration(labelText: 'العميل'),
                          items: [
                            const DropdownMenuItem<int?>(value: null, child: Text('بدون عميل (بيع نقدي)')),
                            for (final c in _customers) DropdownMenuItem<int?>(value: c.id, child: Text(c.name)),
                          ],
                          onChanged: (v) => setState(() => _customerId = v),
                        ),
                      ),
                      IconButton(onPressed: _addCustomer, icon: const Icon(Icons.person_add_alt_1), tooltip: 'عميل جديد'),
                    ],
                  ),
                  const SizedBox(height: 12),
                  DateField(value: _date, onChanged: (d) => setState(() => _date = d)),
                  SectionTitle(
                    'الأصناف',
                    trailing: FilledButton.tonalIcon(onPressed: _addProduct, icon: const Icon(Icons.add), label: const Text('إضافة منتج')),
                  ),
                  if (_lines.isEmpty)
                    const SizedBox(height: 100, child: EmptyState(icon: Icons.shopping_cart_outlined, text: 'لم تتم إضافة أي منتج بعد'))
                  else
                    for (var i = 0; i < _lines.length; i++) _lineCard(i),
                  const SizedBox(height: 12),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: MoneyField(controller: _discount, label: 'الخصم', required: false, allowZero: true, onChanged: (_) => _recalc())),
                      const SizedBox(width: 8),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          value: _method,
                          decoration: const InputDecoration(labelText: 'طريقة الدفع'),
                          items: [for (final m in kPaymentMethods) DropdownMenuItem(value: m, child: Text(m))],
                          onChanged: (v) => setState(() => _method = v ?? _method),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  MoneyField(
                    controller: _paid,
                    label: 'المبلغ المدفوع',
                    allowZero: true,
                    onChanged: (_) => setState(() => _paidTouched = true),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(controller: _note, decoration: const InputDecoration(labelText: 'ملاحظة (اختياري)')),
                  const SizedBox(height: 12),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        children: [
                          _sumRow('المجموع', Fmt.money(_subtotal)),
                          _sumRow('الخصم', Fmt.money(math.min(_discountC, _subtotal))),
                          const Divider(),
                          _sumRow('الإجمالي', Fmt.money(_total), bold: true),
                          _sumRow('المدفوع', Fmt.money(_paidC), color: kGreen),
                          _sumRow('المتبقي', Fmt.money(math.max(0, _total - _paidC)), bold: true, color: _total - _paidC > 0 ? kRed : kGreen),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: _saving ? null : _save,
                    icon: const Icon(Icons.save_outlined),
                    label: Text(editing ? 'حفظ التعديلات' : 'حفظ الفاتورة'),
                  ),
                  const SizedBox(height: 24),
                ],
              ),
            ),
    );
  }

  Widget _sumRow(String l, String v, {bool bold = false, Color? color}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [Text(l), Text(v, style: TextStyle(fontWeight: bold ? FontWeight.bold : null, color: color))],
        ),
      );

  Widget _lineCard(int i) {
    final l = _lines[i];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(child: Text(l.name, style: const TextStyle(fontWeight: FontWeight.bold))),
                IconButton(
                  onPressed: () {
                    final removed = _lines.removeAt(i);
                    removed.dispose();
                    _recalc();
                  },
                  icon: const Icon(Icons.close),
                  tooltip: 'إزالة',
                ),
              ],
            ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: QtyField(
                    controller: l.qty,
                    label: 'الكمية',
                    allowZero: false,
                    helper: l.maxQty >= 1e11 ? null : 'المتاح: ${Fmt.qty(l.maxQty)}',
                    onChanged: (_) => _recalc(),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(child: MoneyField(controller: l.price, label: 'سعر الوحدة', allowZero: true, onChanged: (_) => _recalc())),
              ],
            ),
            const SizedBox(height: 6),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: Text('الإجمالي: ${Fmt.money(l.total)}', style: const TextStyle(fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProductPicker extends StatefulWidget {
  const _ProductPicker();
  @override
  State<_ProductPicker> createState() => _ProductPickerState();
}

class _ProductPickerState extends State<_ProductPicker> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.75,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: TextField(
                autofocus: false,
                decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'ابحث عن منتج', isDense: true),
                onChanged: (v) => setState(() => _q = v),
              ),
            ),
            Expanded(
              child: FutureBuilder<List<Product>>(
                key: ValueKey(_q),
                future: Repo.instance.products(q: _q, inStockOnly: true),
                builder: (context, snap) {
                  if (snap.hasError) return Center(child: Text('${snap.error}'));
                  if (!snap.hasData) return const Center(child: CircularProgressIndicator());
                  final list = snap.data!;
                  if (list.isEmpty) {
                    return const EmptyState(icon: Icons.inventory_2_outlined, text: 'لا توجد منتجات متوفرة في المخزون');
                  }
                  return ListView.builder(
                    itemCount: list.length,
                    itemBuilder: (c, i) {
                      final p = list[i];
                      return ListTile(
                        title: Text(p.name),
                        subtitle: Text('المتوفر: ${Fmt.qty(p.qty)}${(p.code ?? '').isEmpty ? '' : ' • ${p.code}'}'),
                        trailing: Text(Fmt.money(p.price), style: const TextStyle(fontWeight: FontWeight.bold)),
                        onTap: () => Navigator.pop(context, p),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
