import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../core/format.dart';
import '../data/models.dart';
import '../data/repo.dart';
import 'customers_page.dart';
import 'suppliers_page.dart';
import 'widgets.dart';

class _RLine {
  final int? productId;
  final String name;
  int unitCost;
  final TextEditingController qty;
  final TextEditingController price;

  _RLine({required this.productId, required this.name, required this.unitCost, required double q, required int p})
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

Future<Product?> _pickProduct(BuildContext context, {required bool inStockOnly}) {
  return showModalBottomSheet<Product>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (c) => _Picker(inStockOnly: inStockOnly),
  );
}

class _Picker extends StatefulWidget {
  final bool inStockOnly;
  const _Picker({required this.inStockOnly});
  @override
  State<_Picker> createState() => _PickerState();
}

class _PickerState extends State<_Picker> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.7,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: TextField(
                decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'ابحث عن منتج', isDense: true),
                onChanged: (v) => setState(() => _q = v),
              ),
            ),
            Expanded(
              child: FutureBuilder<List<Product>>(
                key: ValueKey(_q),
                future: Repo.instance.products(q: _q, inStockOnly: widget.inStockOnly),
                builder: (context, snap) {
                  if (snap.hasError) return Center(child: Text('${snap.error}'));
                  if (!snap.hasData) return const Center(child: CircularProgressIndicator());
                  final list = snap.data!;
                  if (list.isEmpty) {
                    return const EmptyState(icon: Icons.inventory_2_outlined, text: 'لا توجد منتجات مطابقة');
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

// ─────────────────────────── مرتجع مبيعات ───────────────────────────

class SalesReturnFormPage extends StatefulWidget {
  final InvoiceDetail? invoice;
  const SalesReturnFormPage({super.key, this.invoice});
  @override
  State<SalesReturnFormPage> createState() => _SalesReturnFormPageState();
}

class _SalesReturnFormPageState extends State<SalesReturnFormPage> {
  final List<_RLine> _lines = [];
  final _paid = TextEditingController(text: '0');
  final _note = TextEditingController();
  bool _paidTouched = false;
  bool _saving = false;
  String _method = kPaymentMethods.first;
  DateTime _date = DateTime.now();
  int? _customerId;

  int get _total => _lines.fold<int>(0, (s, l) => s + l.total);
  int get _paidC => Fmt.parseCents(_paid.text) ?? 0;

  @override
  void initState() {
    super.initState();
    final inv = widget.invoice;
    if (inv != null) {
      _customerId = inv.invoice.customerId;
      for (final it in inv.items) {
        _lines.add(_RLine(productId: it.productId, name: it.name, unitCost: it.unitCost, q: it.qty, p: it.unitPrice));
      }
      _recalc();
    }
  }

  @override
  void dispose() {
    for (final l in _lines) {
      l.dispose();
    }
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
    final p = await _pickProduct(context, inStockOnly: false);
    if (p == null) return;
    final idx = _lines.indexWhere((l) => l.productId == p.id);
    if (idx >= 0) {
      _lines[idx].qty.text = Fmt.qty(_lines[idx].q + 1);
    } else {
      _lines.add(_RLine(productId: p.id, name: p.name, unitCost: p.cost, q: 1, p: p.price));
    }
    _recalc();
  }

  Future<void> _save() async {
    if (_lines.isEmpty) {
      showMsg(context, 'أضف صنفاً واحداً على الأقل', error: true);
      return;
    }
    for (final l in _lines) {
      if (l.q <= 0) {
        showMsg(context, 'الكمية يجب أن تكون أكبر من صفر: ${l.name}', error: true);
        return;
      }
    }
    final total = _total;
    final paid = _paidC;
    if (paid > total) {
      showMsg(context, 'المبلغ المسترد أكبر من إجمالي المرتجع', error: true);
      return;
    }
    if (total - paid > 0 && _customerId == null) {
      showMsg(context, 'اختر العميل لتسجيل المتبقي كرصيد مستحق له', error: true);
      return;
    }
    setState(() => _saving = true);
    final ok = await guard(context, () => Repo.instance.saveSalesReturn(
          invoiceId: widget.invoice?.invoice.id,
          customerId: _customerId,
          date: Fmt.date(_date),
          paid: paid,
          method: _method,
          note: _note.text,
          lines: [
            for (final l in _lines) DraftLine(productId: l.productId, name: l.name, qty: l.q, unitPrice: l.p, unitCost: l.unitCost),
          ],
        ));
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) {
      Navigator.pop(context, true);
      showMsg(context, 'تم حفظ مرتجع المبيعات');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.invoice == null ? 'مرتجع مبيعات' : 'مرتجع عن فاتورة #${widget.invoice!.invoice.number}')),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          if (widget.invoice == null)
            FutureBuilder<List<Customer>>(
              future: Repo.instance.customerList(),
              builder: (context, snap) {
                final list = snap.data ?? [];
                return DropdownButtonFormField<int?>(
                  value: list.any((c) => c.id == _customerId) ? _customerId : null,
                  decoration: const InputDecoration(labelText: 'العميل'),
                  items: [
                    const DropdownMenuItem<int?>(value: null, child: Text('بدون عميل')),
                    for (final c in list) DropdownMenuItem<int?>(value: c.id, child: Text(c.name)),
                  ],
                  onChanged: (v) => setState(() => _customerId = v),
                );
              },
            )
          else
            Card(
              child: ListTile(
                leading: const Icon(Icons.person_outline),
                title: Text(widget.invoice!.invoice.customerName ?? 'بدون عميل'),
                trailing: TextButton.icon(
                  onPressed: () async {
                    final id = await showCustomerDialog(context);
                    if (id != null) setState(() => _customerId = id);
                  },
                  icon: const Icon(Icons.edit),
                  label: const Text('تغيير'),
                ),
              ),
            ),
          const SizedBox(height: 12),
          DateField(value: _date, onChanged: (d) => setState(() => _date = d)),
          SectionTitle('الأصناف المرتجعة', trailing: FilledButton.tonalIcon(onPressed: _addProduct, icon: const Icon(Icons.add), label: const Text('إضافة'))),
          if (_lines.isEmpty)
            const SizedBox(height: 100, child: EmptyState(icon: Icons.assignment_return_outlined, text: 'لم تتم إضافة أي صنف بعد'))
          else
            for (var i = 0; i < _lines.length; i++)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Expanded(child: Text(_lines[i].name, style: const TextStyle(fontWeight: FontWeight.bold))),
                          IconButton(
                            onPressed: () {
                              final removed = _lines.removeAt(i);
                              removed.dispose();
                              _recalc();
                            },
                            icon: const Icon(Icons.close),
                          ),
                        ],
                      ),
                      Row(
                        children: [
                          Expanded(child: QtyField(controller: _lines[i].qty, label: 'الكمية المرتجعة', allowZero: false, onChanged: (_) => _recalc())),
                          const SizedBox(width: 8),
                          Expanded(child: MoneyField(controller: _lines[i].price, label: 'سعر الوحدة', allowZero: true, onChanged: (_) => _recalc())),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: Text('الإجمالي: ${Fmt.money(_lines[i].total)}', style: const TextStyle(fontWeight: FontWeight.bold)),
                      ),
                    ],
                  ),
                ),
              ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  value: _method,
                  decoration: const InputDecoration(labelText: 'طريقة الرد'),
                  items: [for (final m in kPaymentMethods) DropdownMenuItem(value: m, child: Text(m))],
                  onChanged: (v) => setState(() => _method = v ?? _method),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: MoneyField(
                  controller: _paid,
                  label: 'المبلغ المسترد',
                  allowZero: true,
                  onChanged: (_) => setState(() => _paidTouched = true),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextFormField(controller: _note, decoration: const InputDecoration(labelText: 'ملاحظة (اختياري)')),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                children: [
                  _row('إجمالي المرتجع', Fmt.money(_total), bold: true),
                  _row('المسترد نقداً', Fmt.money(math.min(_paidC, _total)), color: kGreen),
                  _row('رصيد مستحق للعميل', Fmt.money(math.max(0, _total - _paidC)), bold: true, color: _total - _paidC > 0 ? kOrange : kGreen),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _saving ? null : _save,
            icon: const Icon(Icons.assignment_return_outlined),
            label: const Text('حفظ المرتجع وإرجاع الكميات للمخزون'),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _row(String l, String v, {bool bold = false, Color? color}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [Text(l), Text(v, style: TextStyle(fontWeight: bold ? FontWeight.bold : null, color: color))],
        ),
      );
}

// ─────────────────────────── مرتجع مشتريات ───────────────────────────

class PurchaseReturnFormPage extends StatefulWidget {
  final PurchaseDetail? purchase;
  const PurchaseReturnFormPage({super.key, this.purchase});
  @override
  State<PurchaseReturnFormPage> createState() => _PurchaseReturnFormPageState();
}

class _PurchaseReturnFormPageState extends State<PurchaseReturnFormPage> {
  final List<_RLine> _lines = [];
  final _paid = TextEditingController(text: '0');
  final _note = TextEditingController();
  bool _paidTouched = false;
  bool _saving = false;
  String _method = kPaymentMethods.first;
  DateTime _date = DateTime.now();
  int? _supplierId;

  int get _total => _lines.fold<int>(0, (s, l) => s + l.total);
  int get _paidC => Fmt.parseCents(_paid.text) ?? 0;

  @override
  void initState() {
    super.initState();
    final pur = widget.purchase;
    if (pur != null) {
      _supplierId = pur.purchase.supplierId;
      for (final it in pur.items) {
        _lines.add(_RLine(productId: it.productId, name: it.name, unitCost: it.unitCost, q: it.qty, p: it.unitCost));
      }
      _recalc();
    }
  }

  @override
  void dispose() {
    for (final l in _lines) {
      l.dispose();
    }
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
    final p = await _pickProduct(context, inStockOnly: true);
    if (p == null) return;
    final idx = _lines.indexWhere((l) => l.productId == p.id);
    if (idx >= 0) {
      _lines[idx].qty.text = Fmt.qty(_lines[idx].q + 1);
    } else {
      _lines.add(_RLine(productId: p.id, name: p.name, unitCost: p.cost, q: 1, p: p.cost));
    }
    _recalc();
  }

  Future<void> _save() async {
    if (_lines.isEmpty) {
      showMsg(context, 'أضف صنفاً واحداً على الأقل', error: true);
      return;
    }
    for (final l in _lines) {
      if (l.q <= 0) {
        showMsg(context, 'الكمية يجب أن تكون أكبر من صفر: ${l.name}', error: true);
        return;
      }
    }
    final total = _total;
    final paid = _paidC;
    if (paid > total) {
      showMsg(context, 'المبلغ المسترد أكبر من إجمالي المرتجع', error: true);
      return;
    }
    if (total - paid > 0 && _supplierId == null) {
      showMsg(context, 'اختر المورد لتسجيل المتبقي كمستحق منه', error: true);
      return;
    }
    setState(() => _saving = true);
    final ok = await guard(context, () => Repo.instance.savePurchaseReturn(
          purchaseId: widget.purchase?.purchase.id,
          supplierId: _supplierId,
          date: Fmt.date(_date),
          paid: paid,
          method: _method,
          note: _note.text,
          lines: [
            for (final l in _lines) DraftPurchaseLine(productId: l.productId, name: l.name, qty: l.q, unitCost: l.p),
          ],
        ));
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) {
      Navigator.pop(context, true);
      showMsg(context, 'تم حفظ مرتجع المشتريات');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.purchase == null ? 'مرتجع مشتريات' : 'مرتجع عن شراء #${widget.purchase!.purchase.number}')),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          if (widget.purchase == null)
            FutureBuilder<List<Supplier>>(
              future: Repo.instance.supplierList(),
              builder: (context, snap) {
                final list = snap.data ?? [];
                return DropdownButtonFormField<int?>(
                  value: list.any((c) => c.id == _supplierId) ? _supplierId : null,
                  decoration: const InputDecoration(labelText: 'المورد'),
                  items: [
                    const DropdownMenuItem<int?>(value: null, child: Text('بدون مورد')),
                    for (final c in list) DropdownMenuItem<int?>(value: c.id, child: Text(c.name)),
                  ],
                  onChanged: (v) => setState(() => _supplierId = v),
                );
              },
            )
          else
            Card(
              child: ListTile(
                leading: const Icon(Icons.local_shipping_outlined),
                title: Text(widget.purchase!.purchase.supplierName ?? 'بدون مورد'),
                trailing: TextButton.icon(
                  onPressed: () async {
                    final id = await showSupplierDialog(context);
                    if (id != null) setState(() => _supplierId = id);
                  },
                  icon: const Icon(Icons.edit),
                  label: const Text('تغيير'),
                ),
              ),
            ),
          const SizedBox(height: 12),
          DateField(value: _date, onChanged: (d) => setState(() => _date = d)),
          SectionTitle('الأصناف المُرجعة للمورد', trailing: FilledButton.tonalIcon(onPressed: _addProduct, icon: const Icon(Icons.add), label: const Text('إضافة'))),
          if (_lines.isEmpty)
            const SizedBox(height: 100, child: EmptyState(icon: Icons.assignment_return_outlined, text: 'لم تتم إضافة أي صنف بعد'))
          else
            for (var i = 0; i < _lines.length; i++)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Expanded(child: Text(_lines[i].name, style: const TextStyle(fontWeight: FontWeight.bold))),
                          IconButton(
                            onPressed: () {
                              final removed = _lines.removeAt(i);
                              removed.dispose();
                              _recalc();
                            },
                            icon: const Icon(Icons.close),
                          ),
                        ],
                      ),
                      Row(
                        children: [
                          Expanded(child: QtyField(controller: _lines[i].qty, label: 'الكمية', allowZero: false, onChanged: (_) => _recalc())),
                          const SizedBox(width: 8),
                          Expanded(child: MoneyField(controller: _lines[i].price, label: 'تكلفة الوحدة', allowZero: true, onChanged: (_) => _recalc())),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: Text('الإجمالي: ${Fmt.money(_lines[i].total)}', style: const TextStyle(fontWeight: FontWeight.bold)),
                      ),
                    ],
                  ),
                ),
              ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  value: _method,
                  decoration: const InputDecoration(labelText: 'طريقة الاسترداد'),
                  items: [for (final m in kPaymentMethods) DropdownMenuItem(value: m, child: Text(m))],
                  onChanged: (v) => setState(() => _method = v ?? _method),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: MoneyField(
                  controller: _paid,
                  label: 'المبلغ المسترد',
                  allowZero: true,
                  onChanged: (_) => setState(() => _paidTouched = true),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextFormField(controller: _note, decoration: const InputDecoration(labelText: 'ملاحظة (اختياري)')),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                children: [
                  _row('إجمالي المرتجع', Fmt.money(_total), bold: true),
                  _row('المسترد نقداً', Fmt.money(math.min(_paidC, _total)), color: kGreen),
                  _row('مستحق من المورد', Fmt.money(math.max(0, _total - _paidC)), bold: true, color: _total - _paidC > 0 ? kOrange : kGreen),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _saving ? null : _save,
            icon: const Icon(Icons.assignment_return_outlined),
            label: const Text('حفظ المرتجع وإخراج الكميات من المخزون'),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _row(String l, String v, {bool bold = false, Color? color}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [Text(l), Text(v, style: TextStyle(fontWeight: bold ? FontWeight.bold : null, color: color))],
        ),
      );
}
