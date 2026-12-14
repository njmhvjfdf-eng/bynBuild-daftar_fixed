import 'package:flutter/material.dart';
import '../core/format.dart';
import '../core/l10n.dart';
import '../data/models.dart';
import '../data/repo.dart';
import 'invoice_detail_page.dart';
import 'widgets.dart';

/// نافذة إضافة/تعديل عميل. تعيد معرّف العميل عند الحفظ.
Future<int?> showCustomerDialog(BuildContext context, {Customer? existing}) {
  final name = TextEditingController(text: existing?.name ?? '');
  final phone = TextEditingController(text: existing?.phone ?? '');
  final key = GlobalKey<FormState>();
  return showDialog<int>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(L10n.tr(existing == null ? 'cust_new_title' : 'cust_edit_title')),
      content: Form(
        key: key,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: name,
              autofocus: true,
              decoration: InputDecoration(labelText: L10n.tr('name')),
              validator: (v) => (v ?? '').trim().isEmpty ? L10n.tr('required_field') : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: phone,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(labelText: L10n.tr('phone_optional')),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: Text(L10n.tr('cancel'))),
        FilledButton(
          onPressed: () async {
            if (!key.currentState!.validate()) return;
            int? id;
            final ok = await guard(c, () async {
              id = await Repo.instance.saveCustomer(Customer(id: existing?.id, name: name.text, phone: phone.text));
            });
            if (ok && c.mounted) Navigator.pop(c, id);
          },
          child: Text(L10n.tr('save')),
        ),
      ],
    ),
  );
}

class CustomersPage extends StatefulWidget {
  const CustomersPage({super.key});
  @override
  State<CustomersPage> createState() => _CustomersPageState();
}

class _CustomersPageState extends State<CustomersPage> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: appBar(context, 'cust_title'),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showCustomerDialog(context),
        icon: const Icon(Icons.person_add_alt_1),
        label: Text(L10n.tr('cust_new')),
      ),
      body: Column(
        children: [
          SearchField(hintKey: 'cust_search_hint', onChanged: (v) => setState(() => _q = v)),
          Expanded(
            child: Loader<List<CustomerBal>>(
              depKey: _q,
              load: () => Repo.instance.customers(q: _q),
              builder: (context, list) {
                final recv = list.fold<int>(0, (a, c) => a + c.recv);
                final pay = list.fold<int>(0, (a, c) => a + c.pay);
                return ListView(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 90),
                  children: [
                    AppCard(
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          _info(L10n.tr('cust_due_to_me'), recv, kOrange),
                          _info(L10n.tr('cust_due_on_me'), pay, kRed),
                          _info(L10n.tr('cust_net'), recv - pay, recv - pay >= 0 ? kGreen : kRed),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (list.isEmpty)
                      SizedBox(height: 260, child: EmptyState(icon: Icons.people_outline, text: L10n.tr('cust_empty')))
                    else
                      for (final c in list)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: AppCard(
                            padding: EdgeInsets.zero,
                            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => CustomerDetailPage(customerId: c.customer.id!))),
                            child: ListTile(
                              leading: CircleAvatar(
                                backgroundColor: kRoyal.withOpacity(0.14),
                                child: Text(c.customer.name.runes.isEmpty ? '?' : String.fromCharCode(c.customer.name.runes.first), style: const TextStyle(color: kRoyal, fontWeight: FontWeight.bold)),
                              ),
                              title: Text(c.customer.name),
                              subtitle: Text((c.customer.phone ?? '').isEmpty ? L10n.tr('no_phone') : c.customer.phone!),
                              trailing: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  if (c.recv > 0) Text('${L10n.tr('cust_to_me_short')}: ${Fmt.money(c.recv)}', style: const TextStyle(color: kOrange, fontWeight: FontWeight.bold)),
                                  if (c.pay > 0) Text('${L10n.tr('cust_on_me_short')}: ${Fmt.money(c.pay)}', style: const TextStyle(color: kRed, fontWeight: FontWeight.bold)),
                                  if (c.recv <= 0 && c.pay <= 0) Text(L10n.tr('settled'), style: Theme.of(context).textTheme.labelMedium),
                                ],
                              ),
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

class CustomerDetailPage extends StatelessWidget {
  final int customerId;
  const CustomerDetailPage({super.key, required this.customerId});

  @override
  Widget build(BuildContext context) {
    return Loader<(CustomerBal?, List<LedgerEntry>)>(
      load: () async => (await Repo.instance.customerBal(customerId), await Repo.instance.ledger(customerId)),
      builder: (context, data) {
        final bal = data.$1;
        if (bal == null) {
          return Scaffold(appBar: appBar(context, 'cust_title'), body: EmptyState(icon: Icons.person_off_outlined, text: L10n.tr('cust_not_found')));
        }
        return _CustomerView(bal: bal, ledger: data.$2);
      },
    );
  }
}

class _CustomerView extends StatelessWidget {
  final CustomerBal bal;
  final List<LedgerEntry> ledger;
  const _CustomerView({required this.bal, required this.ledger});

  Customer get c => bal.customer;

  Future<void> _addDebt(BuildContext context, String direction) async {
    final r = await showPaymentDialog(
      context,
      title: L10n.tr(direction == 'receivable' ? 'cust_debt_on_title' : 'cust_debt_for_title'),
    );
    if (r == null || !context.mounted) return;
    await guard(context, () => Repo.instance.addDebt(customerId: c.id!, direction: direction, amount: r.amount, date: Fmt.date(r.date), note: r.note));
  }

  Future<void> _addPayment(BuildContext context, String direction) async {
    final max = direction == 'receivable' ? bal.recv : bal.pay;
    final r = await showPaymentDialog(
      context,
      title: L10n.tr(direction == 'receivable' ? 'cust_pay_received_title' : 'cust_pay_sent_title'),
      max: max,
    );
    if (r == null || !context.mounted) return;
    await guard(context, () => Repo.instance.addCustomerPayment(customerId: c.id!, direction: direction, amount: r.amount, date: Fmt.date(r.date), note: r.note));
  }

  Future<void> _delete(BuildContext context, LedgerEntry e) async {
    final ok = await confirmDialog(
      context,
      L10n.tr('cust_delete_record'),
      L10n.tr(e.kind == 'debt' ? 'cust_del_debt_msg' : 'cust_del_pay_msg'),
    );
    if (!ok || !context.mounted) return;
    await guard(context, () => e.kind == 'debt' ? Repo.instance.deleteDebt(e.id) : Repo.instance.deletePayment(e.id));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: appBar(
        context,
        'cust_title',
        actions: [
          IconButton(onPressed: () => showCustomerDialog(context, existing: c), icon: const Icon(Icons.edit_outlined), tooltip: L10n.tr('edit')),
          IconButton(
            tooltip: L10n.tr('delete'),
            icon: const Icon(Icons.delete_outline),
            onPressed: () async {
              final nav = Navigator.of(context);
              final ok = await confirmDialog(context, L10n.tr('cust_delete_title'), L10n.tr('cust_delete_msg').replaceAll('{name}', c.name));
              if (!ok || !context.mounted) return;
              final done = await guard(context, () => Repo.instance.deleteCustomer(c.id!));
              if (done) nav.pop();
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          AppCard(
            child: Column(
              children: [
                if ((c.phone ?? '').isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [const Icon(Icons.phone, size: 16), const SizedBox(width: 6), Text(c.phone!)]),
                  ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    Column(children: [Text(L10n.tr('cust_due_to_me')), const SizedBox(height: 4), Text(Fmt.money(bal.recv), style: const TextStyle(color: kOrange, fontWeight: FontWeight.bold, fontSize: 16))]),
                    Column(children: [Text(L10n.tr('cust_due_on_me')), const SizedBox(height: 4), Text(Fmt.money(bal.pay), style: const TextStyle(color: kRed, fontWeight: FontWeight.bold, fontSize: 16))]),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.tonalIcon(onPressed: () => _addDebt(context, 'receivable'), icon: const Icon(Icons.add), label: Text(L10n.tr('cust_debt_on'))),
              FilledButton.tonalIcon(onPressed: () => _addDebt(context, 'payable'), icon: const Icon(Icons.add), label: Text(L10n.tr('cust_debt_for'))),
              if (bal.recv > 0) FilledButton.icon(onPressed: () => _addPayment(context, 'receivable'), icon: const Icon(Icons.call_received), label: Text(L10n.tr('cust_pay_received'))),
              if (bal.pay > 0) FilledButton.icon(onPressed: () => _addPayment(context, 'payable'), icon: const Icon(Icons.call_made), label: Text(L10n.tr('cust_pay_sent'))),
            ],
          ),
          TSectionTitle('cust_ledger'),
          if (ledger.isEmpty)
            SizedBox(height: 160, child: EmptyState(icon: Icons.history, text: L10n.tr('cust_ledger_empty')))
          else
            for (final e in ledger) _entry(context, e),
        ],
      ),
    );
  }

  Widget _entry(BuildContext context, LedgerEntry e) {
    final isPay = e.kind == 'payment';
    final recv = e.direction == 'receivable';
    final color = isPay ? kGreen : (recv ? kOrange : kRed);
    final icon = e.kind == 'invoice' ? Icons.receipt_long : (isPay ? Icons.payments_outlined : Icons.request_quote_outlined);
    final subs = <String>[e.date];
    if (e.kind == 'invoice') subs.add('${L10n.tr('cust_paid_at_sale')}: ${Fmt.money(e.extra)}');
    if ((e.sub ?? '').isNotEmpty) subs.add(e.sub!);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: AppCard(
        padding: EdgeInsets.zero,
        onTap: e.invoiceId == null ? null : () => Navigator.push(context, MaterialPageRoute(builder: (_) => InvoiceDetailPage(invoiceId: e.invoiceId!))),
        child: ListTile(
          leading: CircleAvatar(backgroundColor: color.withOpacity(0.14), child: Icon(icon, color: color)),
          title: Text(L10n.trv(e.title)),
          subtitle: Text(subs.join(' • ')),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(Fmt.money(e.amount), style: TextStyle(color: color, fontWeight: FontWeight.bold)),
              if (e.kind != 'invoice') IconButton(onPressed: () => _delete(context, e), icon: const Icon(Icons.delete_outline), tooltip: L10n.tr('delete_')),
            ],
          ),
        ),
      ),
    );
  }
}
