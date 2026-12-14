import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../core/format.dart';
import '../core/l10n.dart';
import '../data/models.dart';
import '../data/repo.dart';
import 'returns_pages.dart';
import 'sales_page.dart';
import 'suppliers_page.dart';
import 'widgets.dart';

class PurchasesPage extends StatefulWidget {
  const PurchasesPage({super.key});
  @override
  State<PurchasesPage> createState() => _PurchasesPageState();
}

class _PurchasesPageState extends State<PurchasesPage> {
  DateTimeRange? _range;
  String _status = 'all';
  String _q = '';

  Future<void> _pickRange() async {
    final r = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      initialDateRange: _range,
    );
    if (r != null) setState(() => _range = r);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: appBar(context, 'pur_title'),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PurchaseFormPage())),
        icon: const Icon(Icons.add),
        label: Text(L10n.tr('pur_new')),
      ),
      body: Column(
        children: [
          SearchField(hintKey: 'pur_search_hint', onChanged: (v) => setState(() => _q = v)),
          StatusFilterChips(selected: _status, onChanged: (v) => setState(() => _status = v)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: DateRangeChip(range: _range, onPick: _pickRange, onClear: () => setState(() => _range = null)),
            ),
          ),
          Expanded(
            child: Loader<List<PurchaseInvoice>>(
              depKey: '$_q|${_range?.start}|${_range?.end}',
              load: () => Repo.instance.purchases(
                from: _range == null ? null : Fmt.date(_range!.start),
                to: _range == null ? null : Fmt.date(_range!.end),
                q: _q,
              ),
              builder: (context, all) {
                final list = _status == 'all' ? all : all.where((i) => i.payStatus == _status).toList();
                final total = list.fold<int>(0, (a, i) => a + i.total);
                final remaining = list.fold<int>(0, (a, i) => a + (i.remaining > 0 ? i.remaining : 0));
                return ListView(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 90),
                  children: [
                    SummaryBar(
                      label1Key: 'sales_invoice_count',
                      value1: '${list.length}',
                      value2: Fmt.money(total),
                      value3: Fmt.money(remaining),
                      color3: remaining > 0 ? kOrange : kNavy,
                    ),
                    const SizedBox(height: 8),
                    if (list.isEmpty)
                      SizedBox(
                        height: 260,
                        child: EmptyState(
                          icon: Icons.shopping_cart_outlined,
                          text: all.isEmpty && _q.isEmpty && _range == null ? L10n.tr('pur_empty') : L10n.tr('pur_empty_filtered'),
                        ),
                      )
                    else
                      for (final i in list) _tile(context, i),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _tile(BuildContext context, PurchaseInvoice i) {
    final color = statusColor(i.payStatus);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: AppCard(
        padding: EdgeInsets.zero,
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PurchaseDetailPage(purchaseId: i.id))),
        child: ListTile(
          leading: CircleAvatar(backgroundColor: color.withOpacity(0.14), child: Icon(Icons.shopping_cart, color: color)),
          title: Text('${L10n.tr('pur_invoice')} #${i.number}${(i.supplierName ?? '').isEmpty ? '' : ' • ${i.supplierName}'}'),
          subtitle: Text('${i.date} • ${L10n.trv(i.method)}'),
          trailing: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(Fmt.money(i.total), style: const TextStyle(fontWeight: FontWeight.bold)),
              Text(L10n.invoiceStatusLabel(cancelled: i.cancelled, payStatus: i.payStatus), style: TextStyle(color: color, fontSize: 12)),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────── فاتورة شراء جديدة ───────────────────────────

class PurchaseFormPage extends StatefulWidget {
  const PurchaseFormPage({super.key});
  @override
  State<PurchaseFormPage> createState() => _PurchaseFormPageState();
}

class _PLine {
  final int? productId;
  final String name;
  final TextEditingController qty;
  final TextEditingController cost;

  _PLine({required this.productId, required this.name, required double q, required int c})
      : qty = TextEditingController(text: Fmt.qty(q)),
        cost = TextEditingController(text: Fmt.centsText(c));

  double get q => Fmt.parseQty(qty.text) ?? 0;
  int get c => Fmt.parseCents(cost.text) ?? 0;
  int get total => (q * c).round();

  void dispose() {
    qty.dispose();
    cost.dispose();
  }
}

class _PurchaseFormPageState extends State<PurchaseFormPage> {
  final _key = GlobalKey<FormState>();
  final List<_PLine> _lines = [];
  final _discount = TextEditingController();
  final _paid = TextEditingController(text: '0');
  final _note = TextEditingController();
  bool _paidTouched = false;
  bool _loading = true;
  bool _saving = false;
  String _method = kPaymentMethods.first;
  DateTime _date = DateTime.now();
  int? _supplierId;
  List<Supplier> _suppliers = [];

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
    _suppliers = await Repo.instance.supplierList();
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
    final idx = _lines.indexWhere((l) => l.productId == p.id);
    if (idx >= 0) {
      _lines[idx].qty.text = Fmt.qty(_lines[idx].q + 1);
    } else {
      _lines.add(_PLine(productId: p.id, name: p.name, q: 1, c: p.cost));
    }
    _recalc();
  }

  Future<void> _addSupplier() async {
    final id = await showSupplierDialog(context);
    if (id == null) return;
    final list = await Repo.instance.supplierList();
    if (!mounted) return;
    setState(() {
      _suppliers = list;
      _supplierId = id;
    });
  }

  Future<void> _save() async {
    if (!_key.currentState!.validate()) return;
    if (_lines.isEmpty) {
      showMsg(context, L10n.tr('pur_err_no_items'), error: true);
      return;
    }
    for (final l in _lines) {
      if (l.q <= 0) {
        showMsg(context, '${L10n.tr('form_err_qty_zero')}: ${l.name}', error: true);
        return;
      }
    }
    final discount = _discountC;
    if (discount > _subtotal) {
      showMsg(context, L10n.tr('form_err_discount'), error: true);
      return;
    }
    final total = _total;
    final paid = _paidC;
    if (paid > total) {
      showMsg(context, L10n.tr('form_err_paid_gt_total'), error: true);
      return;
    }
    if (total - paid > 0 && _supplierId == null) {
      showMsg(context, L10n.tr('pur_err_need_supplier'), error: true);
      return;
    }
    final draft = PurchaseDraft(
      supplierId: _supplierId,
      date: Fmt.date(_date),
      discount: discount,
      paid: paid,
      method: _method,
      note: _note.text,
      lines: [
        for (final l in _lines) DraftPurchaseLine(productId: l.productId, name: l.name, qty: l.q, unitCost: l.c),
      ],
    );
    setState(() => _saving = true);
    final ok = await guard(context, () async {
      await Repo.instance.savePurchase(draft);
    });
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) {
      Navigator.pop(context, true);
      showMsg(context, L10n.tr('pur_saved'));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: appBar(context, 'pur_form_title'),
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
                          value: _suppliers.any((c) => c.id == _supplierId) ? _supplierId : null,
                          decoration: InputDecoration(labelText: L10n.tr('pur_supplier')),
                          items: [
                            DropdownMenuItem<int?>(value: null, child: Text(L10n.tr('pur_no_supplier'))),
                            for (final c in _suppliers) DropdownMenuItem<int?>(value: c.id, child: Text(c.name)),
                          ],
                          onChanged: (v) => setState(() => _supplierId = v),
                        ),
                      ),
                      IconButton(onPressed: _addSupplier, icon: const Icon(Icons.person_add_alt_1), tooltip: L10n.tr('pur_new_supplier')),
                    ],
                  ),
                  const SizedBox(height: 12),
                  DateField(value: _date, onChanged: (d) => setState(() => _date = d)),
                  SectionTitle(
                    L10n.tr('pur_items'),
                    trailing: FilledButton.tonalIcon(onPressed: _addProduct, icon: const Icon(Icons.add), label: Text(L10n.tr('pur_add_item'))),
                  ),
                  if (_lines.isEmpty)
                    SizedBox(height: 100, child: EmptyState(icon: Icons.shopping_bag_outlined, text: L10n.tr('pur_no_items')))
                  else
                    for (var i = 0; i < _lines.length; i++) _lineCard(i),
                  const SizedBox(height: 12),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: MoneyField(controller: _discount, label: L10n.tr('discount'), required: false, allowZero: true, onChanged: (_) => _recalc())),
                      const SizedBox(width: 8),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          value: _method,
                          decoration: InputDecoration(labelText: L10n.tr('payment_method')),
                          items: paymentMethodItems(),
                          onChanged: (v) => setState(() => _method = v ?? _method),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  MoneyField(
                    controller: _paid,
                    label: L10n.tr('paid_amount'),
                    allowZero: true,
                    onChanged: (_) => setState(() => _paidTouched = true),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(controller: _note, decoration: InputDecoration(labelText: L10n.tr('note_optional'))),
                  const SizedBox(height: 12),
                  AppCard(
                    child: Column(
                      children: [
                        _sumRow(L10n.tr('subtotal'), Fmt.money(_subtotal)),
                        _sumRow(L10n.tr('discount'), Fmt.money(math.min(_discountC, _subtotal))),
                        const Divider(),
                        _sumRow(L10n.tr('total'), Fmt.money(_total), bold: true),
                        _sumRow(L10n.tr('paid'), Fmt.money(_paidC), color: kGreen),
                        _sumRow(L10n.tr('remaining'), Fmt.money(math.max(0, _total - _paidC)), bold: true, color: _total - _paidC > 0 ? kRed : kGreen),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: _saving ? null : _save,
                    icon: const Icon(Icons.save_outlined),
                    label: Text(L10n.tr('pur_save')),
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
    return AppCard(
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
                tooltip: L10n.tr('remove'),
              ),
            ],
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: QtyField(controller: l.qty, label: L10n.tr('quantity'), allowZero: false, onChanged: (_) => _recalc())),
              const SizedBox(width: 8),
              Expanded(child: MoneyField(controller: l.cost, label: L10n.tr('pur_cost_price'), allowZero: true, onChanged: (_) => _recalc())),
            ],
          ),
          const SizedBox(height: 6),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: Text('${L10n.tr('total')}: ${Fmt.money(l.total)}', style: const TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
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
                decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: L10n.tr('pur_search_hint2'), isDense: true),
                onChanged: (v) => setState(() => _q = v),
              ),
            ),
            Expanded(
              child: FutureBuilder<List<Product>>(
                key: ValueKey(_q),
                future: Repo.instance.products(q: _q),
                builder: (context, snap) {
                  if (snap.hasError) return Center(child: Text('${snap.error}'));
                  if (!snap.hasData) return const Center(child: CircularProgressIndicator());
                  final list = snap.data!;
                  if (list.isEmpty) {
                    return EmptyState(icon: Icons.inventory_2_outlined, text: L10n.tr('pur_no_products'));
                  }
                  return ListView.builder(
                    itemCount: list.length,
                    itemBuilder: (c, i) {
                      final p = list[i];
                      return ListTile(
                        title: Text(p.name),
                        subtitle: Text('${L10n.tr('form_available_short')}: ${Fmt.qty(p.qty)} • ${L10n.tr('pur_current_avg')}: ${Fmt.money(p.cost)}${(p.code ?? '').isEmpty ? '' : ' • ${p.code}'}'),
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

// ─────────────────────────── تفاصيل فاتورة شراء ───────────────────────────

class PurchaseDetailPage extends StatelessWidget {
  final int purchaseId;
  const PurchaseDetailPage({super.key, required this.purchaseId});

  @override
  Widget build(BuildContext context) {
    return Loader<PurchaseDetail?>(
      load: () => Repo.instance.purchaseDetail(purchaseId),
      builder: (context, d) {
        if (d == null) {
          return Scaffold(appBar: appBar(context, 'pur_title'), body: EmptyState(icon: Icons.shopping_cart_outlined, text: L10n.tr('pur_detail_missing')));
        }
        return _View(detail: d);
      },
    );
  }
}

class _View extends StatelessWidget {
  final PurchaseDetail detail;
  const _View({required this.detail});

  PurchaseInvoice get pur => detail.purchase;

  Future<void> _pay(BuildContext context) async {
    final r = await showPaymentDialog(context, title: L10n.tr('pur_pay_title'), max: pur.remaining);
    if (r == null || !context.mounted) return;
    await guard(context, () => Repo.instance.addPurchasePayment(purchaseId: pur.id, amount: r.amount, date: Fmt.date(r.date), note: r.note));
  }

  Future<void> _cancel(BuildContext context) async {
    final nav = Navigator.of(context);
    final ok = await confirmDialog(
      context,
      L10n.tr('pur_cancel_title'),
      L10n.tr('pur_cancel_msg'),
      confirmTextKey: 'pur_cancel_btn',
    );
    if (!ok || !context.mounted) return;
    final done = await guard(context, () => Repo.instance.cancelPurchase(pur.id, date: Fmt.date(DateTime.now())));
    if (done) nav.pop();
  }

  Future<void> _return(BuildContext context) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => PurchaseReturnFormPage(purchase: detail)));
  }

  @override
  Widget build(BuildContext context) {
    final color = statusColor(pur.payStatus);
    Widget row(String l, String v, {bool bold = false, Color? c}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(l),
              Text(v, style: TextStyle(fontWeight: bold ? FontWeight.bold : null, color: c)),
            ],
          ),
        );
    return Scaffold(
      appBar: appBar(
        context,
        'pur_invoice',
        actions: [
          if (!pur.cancelled) ...[
            IconButton(onPressed: () => _return(context), icon: const Icon(Icons.assignment_return_outlined), tooltip: L10n.tr('pur_return')),
            IconButton(onPressed: () => _cancel(context), icon: const Icon(Icons.cancel_outlined), tooltip: L10n.tr('pur_cancel_btn')),
          ],
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          AppCard(
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('${L10n.tr('pur_invoice')} #${pur.number}', style: Theme.of(context).textTheme.titleMedium),
                    Chip(label: Text(L10n.invoiceStatusLabel(cancelled: pur.cancelled, payStatus: pur.payStatus), style: TextStyle(color: color)), side: BorderSide(color: color)),
                  ],
                ),
                row(L10n.tr('date'), pur.date),
                row(L10n.tr('pur_supplier'), (pur.supplierName ?? '').isEmpty ? L10n.tr('pur_no_supplier') : pur.supplierName!),
                row(L10n.tr('payment_method'), L10n.trv(pur.method)),
                if ((pur.note ?? '').isNotEmpty) row(L10n.tr('note'), pur.note!),
              ],
            ),
          ),
          TSectionTitle('form_items'),
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (final it in detail.items)
                  ListTile(
                    dense: true,
                    title: Text(it.name),
                    subtitle: Text('${Fmt.qty(it.qty)} × ${Fmt.money(it.unitCost)}'),
                    trailing: Text(Fmt.money(it.total), style: const TextStyle(fontWeight: FontWeight.bold)),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          AppCard(
            child: Column(
              children: [
                row(L10n.tr('subtotal'), Fmt.money(pur.subtotal)),
                row(L10n.tr('discount'), Fmt.money(pur.discount)),
                const Divider(),
                row(L10n.tr('total'), Fmt.money(pur.total), bold: true),
                row(L10n.tr('paid'), Fmt.money(pur.paidTotal), c: kGreen),
                row(L10n.tr('remaining'), Fmt.money(pur.remaining < 0 ? 0 : pur.remaining), bold: true, c: pur.remaining > 0 ? kRed : kGreen),
              ],
            ),
          ),
          if (pur.remaining > 0 && detail.debtId != null && !pur.cancelled) ...[
            const SizedBox(height: 12),
            FilledButton.icon(onPressed: () => _pay(context), icon: const Icon(Icons.payments_outlined), label: Text(L10n.tr('pur_pay_supplier'))),
          ],
        ],
      ),
    );
  }
}
