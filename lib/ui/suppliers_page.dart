import 'package:flutter/material.dart';
import '../core/format.dart';
import '../data/models.dart';
import '../data/repo.dart';
import 'purchases_page.dart';
import 'widgets.dart';

/// نافذة إضافة/تعديل مورد. تعيد معرّف المورد عند الحفظ.
Future<int?> showSupplierDialog(BuildContext context, {Supplier? existing}) {
  final name = TextEditingController(text: existing?.name ?? '');
  final phone = TextEditingController(text: existing?.phone ?? '');
  final key = GlobalKey<FormState>();
  return showDialog<int>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(existing == null ? 'مورد جديد' : 'تعديل المورد'),
      content: Form(
        key: key,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: name,
              autofocus: true,
              decoration: const InputDecoration(labelText: 'الاسم'),
              validator: (v) => (v ?? '').trim().isEmpty ? 'هذا الحقل مطلوب' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: phone,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'رقم الهاتف (اختياري)'),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: const Text('إلغاء')),
        FilledButton(
          onPressed: () async {
            if (!key.currentState!.validate()) return;
            int? id;
            final ok = await guard(c, () async {
              id = await Repo.instance.saveSupplier(Supplier(id: existing?.id, name: name.text, phone: phone.text));
            });
            if (ok && c.mounted) Navigator.pop(c, id);
          },
          child: const Text('حفظ'),
        ),
      ],
    ),
  );
}

class SuppliersPage extends StatefulWidget {
  const SuppliersPage({super.key});
  @override
  State<SuppliersPage> createState() => _SuppliersPageState();
}

class _SuppliersPageState extends State<SuppliersPage> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('الموردون والديون')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showSupplierDialog(context),
        icon: const Icon(Icons.person_add_alt_1),
        label: const Text('مورد جديد'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
            child: TextField(
              decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'بحث بالاسم أو الهاتف', isDense: true),
              onChanged: (v) => setState(() => _q = v),
            ),
          ),
          Expanded(
            child: Loader<List<SupplierBal>>(
              depKey: _q,
              load: () => Repo.instance.suppliers(q: _q),
              builder: (context, list) {
                final recv = list.fold<int>(0, (a, c) => a + c.recv);
                final pay = list.fold<int>(0, (a, c) => a + c.pay);
                return ListView(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 90),
                  children: [
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceAround,
                          children: [
                            _info('مستحق منهم', recv, kGreen),
                            _info('مستحق لهم', pay, kRed),
                            _info('الصافي', pay - recv, pay - recv >= 0 ? kOrange : kGreen),
                          ],
                        ),
                      ),
                    ),
                    if (list.isEmpty)
                      const SizedBox(height: 260, child: EmptyState(icon: Icons.local_shipping_outlined, text: 'لا يوجد موردون بعد.\nأضف مورداً بالزر أدناه.'))
                    else
                      for (final c in list)
                        Card(
                          child: ListTile(
                            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => SupplierDetailPage(supplierId: c.supplier.id!))),
                            leading: CircleAvatar(child: Text(c.supplier.name.runes.isEmpty ? '?' : String.fromCharCode(c.supplier.name.runes.first))),
                            title: Text(c.supplier.name),
                            subtitle: Text((c.supplier.phone ?? '').isEmpty ? 'بدون هاتف' : c.supplier.phone!),
                            trailing: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                if (c.pay > 0) Text('لهم: ${Fmt.money(c.pay)}', style: const TextStyle(color: kRed, fontWeight: FontWeight.bold)),
                                if (c.recv > 0) Text('منهم: ${Fmt.money(c.recv)}', style: const TextStyle(color: kGreen, fontWeight: FontWeight.bold)),
                                if (c.recv <= 0 && c.pay <= 0) Text('مسدد', style: Theme.of(context).textTheme.labelMedium),
                              ],
                            ),
                          ),
                        ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _info(String label, int v, Color c) => Column(
        children: [
          Text(label, style: Theme.of(context).textTheme.labelMedium),
          const SizedBox(height: 4),
          Text(Fmt.money(v), style: TextStyle(color: c, fontWeight: FontWeight.bold)),
        ],
      );
}

class SupplierDetailPage extends StatelessWidget {
  final int supplierId;
  const SupplierDetailPage({super.key, required this.supplierId});

  @override
  Widget build(BuildContext context) {
    return Loader<(SupplierBal?, List<LedgerEntry>)>(
      load: () async => (await Repo.instance.supplierBal(supplierId), await Repo.instance.supplierLedger(supplierId)),
      builder: (context, data) {
        final bal = data.$1;
        if (bal == null) {
          return Scaffold(appBar: AppBar(), body: const EmptyState(icon: Icons.person_off_outlined, text: 'المورد غير موجود'));
        }
        return _SupplierView(bal: bal, ledger: data.$2);
      },
    );
  }
}

class _SupplierView extends StatelessWidget {
  final SupplierBal bal;
  final List<LedgerEntry> ledger;
  const _SupplierView({required this.bal, required this.ledger});

  Supplier get s => bal.supplier;

  Future<void> _addDebt(BuildContext context, String direction) async {
    final r = await showPaymentDialog(
      context,
      title: direction == 'payable' ? 'تسجيل دين يدوي للمورد' : 'تسجيل مستحق من المورد',
    );
    if (r == null || !context.mounted) return;
    await guard(context, () => Repo.instance.addSupplierDebt(supplierId: s.id!, direction: direction, amount: r.amount, date: Fmt.date(r.date), note: r.note));
  }

  Future<void> _addPayment(BuildContext context, String direction) async {
    final max = direction == 'payable' ? bal.pay : bal.recv;
    final r = await showPaymentDialog(
      context,
      title: direction == 'payable' ? 'تسجيل دفعة مسددة للمورد' : 'تسجيل دفعة مستلمة من المورد',
      max: max,
    );
    if (r == null || !context.mounted) return;
    await guard(context, () => Repo.instance.addSupplierPayment(supplierId: s.id!, direction: direction, amount: r.amount, date: Fmt.date(r.date), note: r.note));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(s.name),
        actions: [
          IconButton(onPressed: () => showSupplierDialog(context, existing: s), icon: const Icon(Icons.edit_outlined), tooltip: 'تعديل'),
          IconButton(
            tooltip: 'حذف',
            icon: const Icon(Icons.delete_outline),
            onPressed: () async {
              final nav = Navigator.of(context);
              final ok = await confirmDialog(context, 'حذف المورد', 'هل تريد حذف "${s.name}"؟');
              if (!ok || !context.mounted) return;
              final done = await guard(context, () => Repo.instance.deleteSupplier(s.id!));
              if (done) nav.pop();
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                children: [
                  if ((s.phone ?? '').isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [const Icon(Icons.phone, size: 16), const SizedBox(width: 6), Text(s.phone!)]),
                    ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      Column(children: [const Text('مستحق لهم'), const SizedBox(height: 4), Text(Fmt.money(bal.pay), style: const TextStyle(color: kRed, fontWeight: FontWeight.bold, fontSize: 16))]),
                      Column(children: [const Text('مستحق منهم'), const SizedBox(height: 4), Text(Fmt.money(bal.recv), style: const TextStyle(color: kGreen, fontWeight: FontWeight.bold, fontSize: 16))]),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.tonalIcon(onPressed: () => _addDebt(context, 'payable'), icon: const Icon(Icons.add), label: const Text('دين للمورد')),
              FilledButton.tonalIcon(onPressed: () => _addDebt(context, 'receivable'), icon: const Icon(Icons.add), label: const Text('مستحق من المورد')),
              if (bal.pay > 0) FilledButton.icon(onPressed: () => _addPayment(context, 'payable'), icon: const Icon(Icons.call_made), label: const Text('دفعة للمورد')),
              if (bal.recv > 0) FilledButton.icon(onPressed: () => _addPayment(context, 'receivable'), icon: const Icon(Icons.call_received), label: const Text('تحصيل من المورد')),
            ],
          ),
          const SectionTitle('سجل العمليات'),
          if (ledger.isEmpty)
            const SizedBox(height: 160, child: EmptyState(icon: Icons.history, text: 'لا توجد عمليات لهذا المورد بعد.'))
          else
            for (final e in ledger) _entry(context, e),
        ],
      ),
    );
  }

  Widget _entry(BuildContext context, LedgerEntry e) {
    final isPay = e.kind == 'ppayment';
    final recv = e.direction == 'receivable';
    final color = isPay ? kGreen : (recv ? kOrange : kRed);
    final icon = e.kind == 'purchase' ? Icons.shopping_cart : (isPay ? Icons.payments_outlined : Icons.request_quote_outlined);
    final subs = <String>[e.date];
    if (e.kind == 'purchase') subs.add('مدفوع عند الشراء: ${Fmt.money(e.extra)}');
    if ((e.sub ?? '').isNotEmpty) subs.add(e.sub!);
    return Card(
      child: ListTile(
        onTap: e.purchaseId == null ? null : () => Navigator.push(context, MaterialPageRoute(builder: (_) => PurchaseDetailPage(purchaseId: e.purchaseId!))),
        leading: CircleAvatar(backgroundColor: color.withOpacity(0.14), child: Icon(icon, color: color)),
        title: Text(e.title),
        subtitle: Text(subs.join(' • ')),
        trailing: Text(Fmt.money(e.amount), style: TextStyle(color: color, fontWeight: FontWeight.bold)),
      ),
    );
  }
}
