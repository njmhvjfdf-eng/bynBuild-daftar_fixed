import 'package:flutter/material.dart';
import '../core/format.dart';
import '../core/l10n.dart';
import '../data/models.dart';
import '../data/repo.dart';
import 'invoice_detail_page.dart';
import 'invoice_form_page.dart';
import 'widgets.dart';

Color statusColor(String status) => status == 'paid' ? kGreen : (status == 'partial' ? kOrange : (status == 'cancelled' ? Colors.grey : kRed));

/// شريط مرشحات الحالة المشترك بين المبيعات والمشتريات.
class StatusFilterChips extends StatelessWidget {
  final String selected;
  final ValueChanged<String> onChanged;
  const StatusFilterChips({super.key, required this.selected, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Row(
        children: [
          for (final e in const {'all': 'all', 'paid': 'st_paid', 'partial': 'st_partial', 'unpaid': 'st_unpaid', 'cancelled': 'st_cancelled'}.entries)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 6),
              child: ChoiceChip(label: Text(L10n.tr(e.value)), selected: selected == e.key, onSelected: (_) => onChanged(e.key)),
            ),
        ],
      ),
    );
  }
}

/// شريحة اختيار فترة التاريخ المشترك.
class DateRangeChip extends StatelessWidget {
  final DateTimeRange? range;
  final VoidCallback onPick;
  final VoidCallback? onClear;
  const DateRangeChip({super.key, required this.range, required this.onPick, this.onClear});

  @override
  Widget build(BuildContext context) {
    final r = range;
    return Row(
      children: [
        ActionChip(
          avatar: const Icon(Icons.date_range, size: 18),
          label: Text(r == null ? L10n.tr('date_range_all') : '${Fmt.date(r.start)} ← ${Fmt.date(r.end)}'),
          onPressed: onPick,
        ),
        if (r != null)
          IconButton(onPressed: onClear, icon: const Icon(Icons.close), tooltip: L10n.tr('remove_period')),
      ],
    );
  }
}

/// شريط ملخص ثلاثي الأرقام المشترك.
class SummaryBar extends StatelessWidget {
  final String label1Key;
  final String value1;
  final String value2;
  final String value3;
  final Color color3;
  const SummaryBar({super.key, required this.label1Key, required this.value1, required this.value2, required this.value3, this.color3 = kOrange});

  @override
  Widget build(BuildContext context) {
    Widget info(String label, String value, Color c) => Column(
          children: [
            Text(label, style: Theme.of(context).textTheme.labelMedium),
            const SizedBox(height: 4),
            Text(value, style: TextStyle(color: c, fontWeight: FontWeight.bold)),
          ],
        );
    return AppCard(
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          info(L10n.tr(label1Key), value1, kNavy),
          info(L10n.tr('total'), value2, kGreen),
          info(L10n.tr('remaining'), value3, color3),
        ],
      ),
    );
  }
}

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
    return Scaffold(
      appBar: appBar(context, 'sales_title'),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const InvoiceFormPage())),
        icon: const Icon(Icons.add),
        label: Text(L10n.tr('home_new_invoice')),
      ),
      body: Column(
        children: [
          SearchField(hintKey: 'sales_search_hint', onChanged: (v) => setState(() => _q = v)),
          StatusFilterChips(selected: _status, onChanged: (v) => setState(() => _status = v)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: DateRangeChip(range: _range, onPick: _pickRange, onClear: () => setState(() => _range = null)),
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
                          icon: Icons.receipt_long_outlined,
                          text: all.isEmpty && _q.isEmpty && _range == null ? L10n.tr('sales_empty') : L10n.tr('sales_empty_filtered'),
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

  Widget _tile(BuildContext context, Invoice i) {
    final color = statusColor(i.payStatus);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: AppCard(
        padding: EdgeInsets.zero,
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => InvoiceDetailPage(invoiceId: i.id))),
        child: ListTile(
          leading: CircleAvatar(backgroundColor: color.withOpacity(0.14), child: Icon(Icons.receipt_long, color: color)),
          title: Text('${L10n.tr('sales_invoice')} #${i.number}${(i.customerName ?? '').isEmpty ? '' : ' • ${i.customerName}'}'),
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
