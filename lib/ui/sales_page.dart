import 'package:flutter/material.dart';
import '../core/format.dart';
import '../data/models.dart';
import '../data/repo.dart';
import 'invoice_detail_page.dart';
import 'invoice_form_page.dart';
import 'widgets.dart';

Color statusColor(String status) => status == 'paid' ? kGreen : (status == 'partial' ? kOrange : (status == 'cancelled' ? Colors.grey : kRed));

class SalesPage extends StatefulWidget {
  const SalesPage({super.key});
  @override
  State<SalesPage> createState() => _SalesPageState();
}

class _SalesPageState extends State<SalesPage> {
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
    final r = _range;
    return Scaffold(
      appBar: AppBar(title: const Text('المبيعات والفواتير')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const InvoiceFormPage())),
        icon: const Icon(Icons.add),
        label: const Text('فاتورة جديدة'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
            child: TextField(
              decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'بحث برقم الفاتورة أو اسم العميل', isDense: true),
              onChanged: (v) => setState(() => _q = v),
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Row(
              children: [
                for (final e in const {'all': 'الكل', 'paid': 'مدفوعة', 'partial': 'جزئية', 'unpaid': 'غير مدفوعة', 'cancelled': 'ملغاة'}.entries)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 6),
                    child: ChoiceChip(label: Text(e.value), selected: _status == e.key, onSelected: (_) => setState(() => _status = e.key)),
                  ),
                ActionChip(
                  avatar: const Icon(Icons.date_range, size: 18),
                  label: Text(r == null ? 'كل التواريخ' : '${Fmt.date(r.start)} ← ${Fmt.date(r.end)}'),
                  onPressed: _pickRange,
                ),
                if (r != null) IconButton(onPressed: () => setState(() => _range = null), icon: const Icon(Icons.close), tooltip: 'إزالة الفترة'),
              ],
            ),
          ),
          Expanded(
            child: Loader<List<Invoice>>(
              depKey: '$_q|${_range?.start}|${_range?.end}',
              load: () => Repo.instance.invoices(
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
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceAround,
                          children: [
                            _info('عدد الفواتير', '${list.length}', kNavy),
                            _info('الإجمالي', Fmt.money(total), kGreen),
                            _info('المتبقي', Fmt.money(remaining), remaining > 0 ? kOrange : kNavy),
                          ],
                        ),
                      ),
                    ),
                    if (list.isEmpty)
                      SizedBox(
                        height: 260,
                        child: EmptyState(
                          icon: Icons.receipt_long_outlined,
                          text: all.isEmpty && _q.isEmpty && _range == null ? 'لا توجد فواتير بعد.\nأنشئ أول فاتورة بالزر أدناه.' : 'لا توجد فواتير مطابقة.',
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

  Widget _info(String label, String value, Color c) => Column(
        children: [
          Text(label, style: Theme.of(context).textTheme.labelMedium),
          const SizedBox(height: 4),
          Text(value, style: TextStyle(color: c, fontWeight: FontWeight.bold)),
        ],
      );

  Widget _tile(BuildContext context, Invoice i) {
    final color = statusColor(i.payStatus);
    return Card(
      child: ListTile(
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => InvoiceDetailPage(invoiceId: i.id))),
        leading: CircleAvatar(backgroundColor: color.withOpacity(0.14), child: Icon(Icons.receipt_long, color: color)),
        title: Text('فاتورة #${i.number}${(i.customerName ?? '').isEmpty ? '' : ' • ${i.customerName}'}'),
        subtitle: Text('${i.date} • ${i.method}'),
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(Fmt.money(i.total), style: const TextStyle(fontWeight: FontWeight.bold)),
            Text(i.statusLabel, style: TextStyle(color: color, fontSize: 12)),
          ],
        ),
      ),
    );
  }
}
