import 'package:flutter/material.dart';
import '../core/format.dart';
import '../core/l10n.dart';
import '../data/models.dart';
import '../data/repo.dart';
import 'invoice_form_page.dart';
import 'returns_pages.dart';
import 'sales_page.dart';
import 'widgets.dart';

class InvoiceDetailPage extends StatelessWidget {
  final int invoiceId;
  const InvoiceDetailPage({super.key, required this.invoiceId});

  @override
  Widget build(BuildContext context) {
    return Loader<InvoiceDetail?>(
      load: () => Repo.instance.invoiceDetail(invoiceId),
      builder: (context, d) {
        if (d == null) {
          return Scaffold(appBar: appBar(context, 'sales_title'), body: EmptyState(icon: Icons.receipt_long_outlined, text: L10n.tr('sales_empty_filtered')));
        }
        return _View(detail: d);
      },
    );
  }
}

class _View extends StatelessWidget {
  final InvoiceDetail detail;
  const _View({required this.detail});

  Invoice get inv => detail.invoice;

  Future<void> _pay(BuildContext context) async {
    final r = await showPaymentDialog(context, title: L10n.tr('detail_payment_title'), max: inv.remaining);
    if (r == null || !context.mounted) return;
    await guard(context, () => Repo.instance.addInvoicePayment(invoiceId: inv.id, amount: r.amount, date: Fmt.date(r.date), note: r.note));
  }

  Future<void> _edit(BuildContext context) async {
    if (inv.extraPaid > 0) {
      await _editMeta(context);
    } else {
      await Navigator.push(context, MaterialPageRoute(builder: (_) => InvoiceFormPage(existing: detail)));
    }
  }

  Future<void> _editMeta(BuildContext context) async {
    var method = inv.method;
    var date = DateTime.tryParse(inv.date) ?? DateTime.now();
    final note = TextEditingController(text: inv.note ?? '');
    final save = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setS) => AlertDialog(
          title: Text(L10n.tr('detail_edit_invoice')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(L10n.tr('detail_edit_limited')),
                const SizedBox(height: 12),
                DateField(value: date, onChanged: (d) => setS(() => date = d)),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: kPaymentMethods.contains(method) ? method : kPaymentMethods.first,
                  decoration: InputDecoration(labelText: L10n.tr('payment_method')),
                  items: paymentMethodItems(),
                  onChanged: (v) => setS(() => method = v ?? method),
                ),
                const SizedBox(height: 12),
                TextField(controller: note, decoration: InputDecoration(labelText: L10n.tr('note'))),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: Text(L10n.tr('cancel'))),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(L10n.tr('save'))),
          ],
        ),
      ),
    );
    if (save == true && context.mounted) {
      await guard(context, () => Repo.instance.updateInvoiceMeta(id: inv.id, method: method, note: note.text, date: Fmt.date(date)));
    }
  }

  Future<void> _cancel(BuildContext context) async {
    final nav = Navigator.of(context);
    final ok = await confirmDialog(
      context,
      L10n.tr('detail_cancel_invoice'),
      L10n.tr('detail_cancel_msg').replaceAll('{paid}', Fmt.money(inv.paidTotal)),
      confirmTextKey: 'detail_cancel_invoice',
    );
    if (!ok || !context.mounted) return;
    final done = await guard(context, () => Repo.instance.cancelInvoice(inv.id, date: Fmt.date(DateTime.now())));
    if (done) nav.pop();
  }

  Future<void> _return(BuildContext context) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => SalesReturnFormPage(invoice: detail)));
  }

  @override
  Widget build(BuildContext context) {
    final color = statusColor(inv.payStatus);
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
        'sales_invoice',
        actions: [
          if (!inv.cancelled) ...[
            IconButton(onPressed: () => _edit(context), icon: const Icon(Icons.edit_outlined), tooltip: L10n.tr('edit')),
            IconButton(onPressed: () => _return(context), icon: const Icon(Icons.assignment_return_outlined), tooltip: L10n.tr('detail_sales_return')),
            IconButton(onPressed: () => _cancel(context), icon: const Icon(Icons.cancel_outlined), tooltip: L10n.tr('detail_cancel_invoice')),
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
                    Text('${L10n.tr('sales_invoice')} #${inv.number}', style: Theme.of(context).textTheme.titleMedium),
                    Chip(label: Text(L10n.invoiceStatusLabel(cancelled: inv.cancelled, payStatus: inv.payStatus), style: TextStyle(color: color)), side: BorderSide(color: color)),
                  ],
                ),
                row(L10n.tr('date'), inv.date),
                row(L10n.tr('form_customer'), (inv.customerName ?? '').isEmpty ? L10n.tr('detail_no_customer') : inv.customerName!),
                row(L10n.tr('payment_method'), L10n.trv(inv.method)),
                if ((inv.note ?? '').isNotEmpty) row(L10n.tr('note'), inv.note!),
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
                    subtitle: Text('${Fmt.qty(it.qty)} × ${Fmt.money(it.unitPrice)}'),
                    trailing: Text(Fmt.money(it.total), style: const TextStyle(fontWeight: FontWeight.bold)),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          AppCard(
            child: Column(
              children: [
                row(L10n.tr('subtotal'), Fmt.money(inv.subtotal)),
                row(L10n.tr('discount'), Fmt.money(inv.discount)),
                const Divider(),
                row(L10n.tr('total'), Fmt.money(inv.total), bold: true),
                row(L10n.tr('paid'), Fmt.money(inv.paidTotal), c: kGreen),
                row(L10n.tr('remaining'), Fmt.money(inv.remaining < 0 ? 0 : inv.remaining), bold: true, c: inv.remaining > 0 ? kRed : kGreen),
              ],
            ),
          ),
          if (inv.remaining > 0 && detail.debtId != null && !inv.cancelled) ...[
            const SizedBox(height: 12),
            FilledButton.icon(onPressed: () => _pay(context), icon: const Icon(Icons.payments_outlined), label: Text(L10n.tr('detail_register_payment'))),
          ],
        ],
      ),
    );
  }
}
