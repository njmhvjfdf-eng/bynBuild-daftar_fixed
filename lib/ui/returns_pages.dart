import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../core/format.dart';
import '../core/l10n.dart';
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
                decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: L10n.tr('form_search_product'), isDense: true),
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
                    return EmptyState(icon: Icons.inventory_2_outlined, text: L10n.tr('prod_empty_filtered'));
                  }
                  return ListView.builder(
                    itemCount: list.length,
                    itemBuilder: (c, i) {
                      final p = list[i];
                      return ListTile(
                        title: Text(p.name),
                        subtitle: Text('${L10n.tr('form_available_short')}: ${Fmt.qty(p.qty)}${(p.code ?? '').isEmpty ? '' : ' • ${p.code}'}'),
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
      showMsg(context, L10n.tr('ret_err_no_items'), error: true);
      return;
    }
    for (final l in _lines) {
      if (l.q <= 0) {
        showMsg(context, '${L10n.tr('form_err_qty_zero')}: ${l.name}', error: true);
        return;
      }
    }
    final total = _total;
    final paid = _paidC;
    if (paid > total) {
      showMsg(context, L10n.tr('ret_err_refund_gt'), error: true);
      return;
    }
    if (total - paid > 0 && _customerId == null) {
      showMsg(context, L10n.tr('ret_err_need_customer'), error: true);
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
      showMsg(context, L10n.tr('ret_saved_sales'));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: appBar(context, widget.invoice == null ? 'ret_sales_title' : 'ret_sales_about'),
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
                  decoration: InputDecoration(labelText: L10n.tr('form_customer')),
                  items: [
                    DropdownMenuItem<int?>(value: null, child: Text(L10n.tr('ret_no_customer'))),
                    for (final c in list) DropdownMenuItem<int?>(value: c.id, child: Text(c.name)),
                  ],
                  onChanged: (v) => setState(() => _customerId = v),
                );
              },
            )
          else
            AppCard(
              padding: EdgeInsets.zero,
              child: ListTile(
                leading: const Icon(Icons.person_outline),
                title: Text(widget.invoice!.invoice.customerName ?? L10n.tr('detail_no_customer')),
                trailing: TextButton.icon(
                  onPressed: () async {
                    final id = await showCustomerDialog(context);
                    if (id != null) setState(() => _customerId = id);
                  },
                  icon: const Icon(Icons.edit),
                  label: Text(L10n.tr('change')),
                ),
              ),
            ),
          const SizedBox(height: 12),
          DateField(value: _date, onChanged: (d) => setState(() => _date = d)),
          SectionTitle(L10n.tr('ret_returned_items'), trailing: FilledButton.tonalIcon(onPressed: _addProduct, icon: const Icon(Icons.add), label: Text(L10n.tr('ret_add')))),
          if (_lines.isEmpty)
            SizedBox(height: 100, child: EmptyState(icon: Icons.assignment_return_outlined, text: L10n.tr('ret_empty_items')))
          else
            for (var i = 0; i < _lines.length; i++)
              AppCard(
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
                        Expanded(child: QtyField(controller: _lines[i].qty, label: L10n.tr('ret_returned_qty'), allowZero: false, onChanged: (_) => _recalc())),
                        const SizedBox(width: 8),
                        Expanded(child: MoneyField(controller: _lines[i].price, label: L10n.tr('unit_price'), allowZero: true, onChanged: (_) => _recalc())),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: Text('${L10n.tr('total')}: ${Fmt.money(_lines[i].total)}', style: const TextStyle(fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),
              ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  value: _method,
                  decoration: InputDecoration(labelText: L10n.tr('ret_method')),
                  items: paymentMethodItems(),
                  onChanged: (v) => setState(() => _method = v ?? _method),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: MoneyField(
                  controller: _paid,
                  label: L10n.tr('ret_refunded'),
                  allowZero: true,
                  onChanged: (_) => setState(() => _paidTouched = true),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextFormField(controller: _note, decoration: InputDecoration(labelText: L10n.tr('note_optional'))),
          const SizedBox(height: 12),
          AppCard(
            child: Column(
              children: [
                _row(L10n.tr('ret_total'), Fmt.money(_total), bold: true),
                _row(L10n.tr('ret_cash_refunded'), Fmt.money(math.min(_paidC, _total)), color: kGreen),
                _row(L10n.tr('ret_customer_credit'), Fmt.money(math.max(0, _total - _paidC)), bold: true, color: _total - _paidC > 0 ? kOrange : kGreen),
              ],
            ),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _saving ? null : _save,
            icon: const Icon(Icons.assignment_return_outlined),
            label: Text(L10n.tr('ret_save_sales')),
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
      showMsg(context, L10n.tr('ret_err_no_items'), error: true);
      return;
    }
    for (final l in _lines) {
      if (l.q <= 0) {
        showMsg(context, '${L10n.tr('form_err_qty_zero')}: ${l.name}', error: true);
        return;
      }
    }
    final total = _total;
    final paid = _paidC;
    if (paid > total) {
      showMsg(context, L10n.tr('ret_err_refund_gt'), error: true);
      return;
    }
    if (total - paid > 0 && _supplierId == null) {
      showMsg(context, L10n.tr('ret_err_need_supplier'), error: true);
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
      showMsg(context, L10n.tr('ret_saved_purchase'));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: appBar(context, widget.purchase == null ? 'ret_purchase_title' : 'ret_purchase_about'),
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
                  decoration: InputDecoration(labelText: L10n.tr('pur_supplier')),
                  items: [
                    DropdownMenuItem<int?>(value: null, child: Text(L10n.tr('ret_no_supplier'))),
                    for (final c in list) DropdownMenuItem<int?>(value: c.id, child: Text(c.name)),
                  ],
                  onChanged: (v) => setState(() => _supplierId = v),
                );
              },
            )
          else
            AppCard(
              padding: EdgeInsets.zero,
              child: ListTile(
                leading: const Icon(Icons.local_shipping_outlined),
                title: Text(widget.purchase!.purchase.supplierName ?? L10n.tr('detail_no_customer')),
                trailing: TextButton.icon(
                  onPressed: () async {
                    final id = await showSupplierDialog(context);
                    if (id != null) setState(() => _supplierId = id);
                  },
                  icon: const Icon(Icons.edit),
                  label: Text(L10n.tr('change')),
                ),
              ),
            ),
          const SizedBox(height: 12),
          DateField(value: _date, onChanged: (d) => setState(() => _date = d)),
          SectionTitle(L10n.tr('ret_returned_to_supplier'), trailing: FilledButton.tonalIcon(onPressed: _addProduct, icon: const Icon(Icons.add), label: Text(L10n.tr('ret_add')))),
          if (_lines.isEmpty)
            SizedBox(height: 100, child: EmptyState(icon: Icons.assignment_return_outlined, text: L10n.tr('ret_empty_items')))
          else
            for (var i = 0; i < _lines.length; i++)
              AppCard(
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
                        Expanded(child: QtyField(controller: _lines[i].qty, label: L10n.tr('quantity'), allowZero: false, onChanged: (_) => _recalc())),
                        const SizedBox(width: 8),
                        Expanded(child: MoneyField(controller: _lines[i].price, label: L10n.tr('ret_unit_cost'), allowZero: true, onChanged: (_) => _recalc())),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: Text('${L10n.tr('total')}: ${Fmt.money(_lines[i].total)}', style: const TextStyle(fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),
              ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  value: _method,
                  decoration: InputDecoration(labelText: L10n.tr('ret_method_purchase')),
                  items: paymentMethodItems(),
                  onChanged: (v) => setState(() => _method = v ?? _method),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: MoneyField(
                  controller: _paid,
                  label: L10n.tr('ret_refunded'),
                  allowZero: true,
                  onChanged: (_) => setState(() => _paidTouched = true),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextFormField(controller: _note, decoration: InputDecoration(labelText: L10n.tr('note_optional'))),
          const SizedBox(height: 12),
          AppCard(
            child: Column(
              children: [
                _row(L10n.tr('ret_total'), Fmt.money(_total), bold: true),
                _row(L10n.tr('ret_cash_refunded'), Fmt.money(math.min(_paidC, _total)), color: kGreen),
                _row(L10n.tr('ret_supplier_due'), Fmt.money(math.max(0, _total - _paidC)), bold: true, color: _total - _paidC > 0 ? kOrange : kGreen),
              ],
            ),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _saving ? null : _save,
            icon: const Icon(Icons.assignment_return_outlined),
            label: Text(L10n.tr('ret_save_purchase')),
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
