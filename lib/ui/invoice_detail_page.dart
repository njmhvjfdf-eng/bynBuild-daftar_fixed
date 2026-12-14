import 'package:flutter/material.dart';
import '../core/format.dart';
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
          return Scaffold(appBar: AppBar(), body: const EmptyState(icon: Icons.receipt_long_outlined, text: 'الفاتورة غير موجودة'));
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
    final r = await showPaymentDialog(context, title: 'تسجيل دفعة على الفاتورة', max: inv.remaining);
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
          title: const Text('تعديل بيانات الفاتورة'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('سُجلت دفعات لاحقة على هذه الفاتورة، لذلك يمكن تعديل التاريخ وطريقة الدفع والملاحظة فقط.'),
                const SizedBox(height: 12),
                DateField(value: date, onChanged: (d) => setS(() => date = d)),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: kPaymentMethods.contains(method) ? method : kPaymentMethods.first,
                  decoration: const InputDecoration(labelText: 'طريقة الدفع'),
                  items: [for (final m in kPaymentMethods) DropdownMenuItem(value: m, child: Text(m))],
                  onChanged: (v) => setS(() => method = v ?? method),
                ),
                const SizedBox(height: 12),
                TextField(controller: note, decoration: const InputDecoration(labelText: 'ملاحظة')),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('حفظ')),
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
      'إلغاء الفاتورة',
      'ستبقى الفاتورة في السجل بحالة «ملغاة» ولا يمكن تعديلها، وتُعاد الكميات إلى المخزون، '
      'ويُرد المبلغ المحصَّل (${Fmt.money(inv.paidTotal)}) نقداً ويُشطب المتبقي على العميل. '
      'سيُرحَّل قيد عكسي كامل في دفتر اليومية. هل تريد المتابعة؟',
      confirmText: 'إلغاء الفاتورة',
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
      appBar: AppBar(
        title: Text('فاتورة #${inv.number}'),
        actions: [
          if (!inv.cancelled) ...[
            IconButton(onPressed: () => _edit(context), icon: const Icon(Icons.edit_outlined), tooltip: 'تعديل'),
            IconButton(onPressed: () => _return(context), icon: const Icon(Icons.assignment_return_outlined), tooltip: 'مرتجع مبيعات'),
            IconButton(onPressed: () => _cancel(context), icon: const Icon(Icons.cancel_outlined), tooltip: 'إلغاء الفاتورة'),
          ],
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
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(inv.date, style: Theme.of(context).textTheme.titleMedium),
                      Chip(label: Text(inv.statusLabel, style: TextStyle(color: color)), side: BorderSide(color: color)),
                    ],
                  ),
                  row('العميل', (inv.customerName ?? '').isEmpty ? 'بدون عميل' : inv.customerName!),
                  row('طريقة الدفع', inv.method),
                  if ((inv.note ?? '').isNotEmpty) row('ملاحظة', inv.note!),
                ],
              ),
            ),
          ),
          const SectionTitle('الأصناف'),
          Card(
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
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                children: [
                  row('المجموع', Fmt.money(inv.subtotal)),
                  row('الخصم', Fmt.money(inv.discount)),
                  const Divider(),
                  row('الإجمالي', Fmt.money(inv.total), bold: true),
                  row('المدفوع', Fmt.money(inv.paidTotal), c: kGreen),
                  row('المتبقي', Fmt.money(inv.remaining < 0 ? 0 : inv.remaining), bold: true, c: inv.remaining > 0 ? kRed : kGreen),
                ],
              ),
            ),
          ),
          if (inv.remaining > 0 && detail.debtId != null && !inv.cancelled) ...[
            const SizedBox(height: 12),
            FilledButton.icon(onPressed: () => _pay(context), icon: const Icon(Icons.payments_outlined), label: const Text('تسجيل دفعة')),
          ],
        ],
      ),
    );
  }
}
