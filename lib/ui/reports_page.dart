import 'package:flutter/material.dart';
import '../data/reports.dart';
import '../services/export.dart';
import 'widgets.dart';

class ReportsPage extends StatefulWidget {
  const ReportsPage({super.key});
  @override
  State<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends State<ReportsPage> {
  String _kind = 'pnl';
  String _preset = 'month';
  DateTimeRange? _custom;

  static const Map<String, String> _presets = {
    'today': 'اليوم',
    '7d': 'آخر 7 أيام',
    'month': 'هذا الشهر',
    'year': 'هذه السنة',
    'all': 'الكل',
  };

  (DateTime?, DateTime?) _period() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    switch (_preset) {
      case 'today':
        return (today, today);
      case '7d':
        return (today.subtract(const Duration(days: 6)), today);
      case 'month':
        return (DateTime(now.year, now.month, 1), DateTime(now.year, now.month + 1, 0));
      case 'year':
        return (DateTime(now.year, 1, 1), DateTime(now.year, 12, 31));
      case 'custom':
        return (_custom?.start, _custom?.end);
      default:
        return (null, null);
    }
  }

  Future<void> _pickRange() async {
    final r = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      initialDateRange: _custom,
    );
    if (r != null) {
      setState(() {
        _custom = r;
        _preset = 'custom';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final uses = Reports.usesPeriod(_kind);
    return Scaffold(
      appBar: AppBar(title: const Text('التقارير')),
      body: Column(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
            child: Row(
              children: [
                for (final e in Reports.kinds.entries)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 6),
                    child: ChoiceChip(label: Text(e.value), selected: _kind == e.key, onSelected: (_) => setState(() => _kind = e.key)),
                  ),
              ],
            ),
          ),
          if (uses)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
              child: Row(
                children: [
                  for (final e in _presets.entries)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 6),
                      child: FilterChip(label: Text(e.value), selected: _preset == e.key, onSelected: (_) => setState(() => _preset = e.key)),
                    ),
                  FilterChip(
                    avatar: const Icon(Icons.date_range, size: 18),
                    label: const Text('فترة مخصصة'),
                    selected: _preset == 'custom',
                    onSelected: (_) => _pickRange(),
                  ),
                ],
              ),
            ),
          Expanded(
            child: Loader<ReportData>(
              depKey: '$_kind|$_preset|${_custom?.start}|${_custom?.end}',
              load: () {
                final p = _period();
                return Reports.build(_kind, uses ? p.$1 : null, uses ? p.$2 : null);
              },
              builder: (context, d) => _report(context, d),
            ),
          ),
        ],
      ),
    );
  }

  Widget _report(BuildContext context, ReportData d) {
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Text(d.title, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
        Text(d.period, style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => guard(context, () => ExportService.shareCsv(d)),
                icon: const Icon(Icons.table_chart_outlined),
                label: const Text('تصدير CSV'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => guard(context, () => ExportService.sharePdf(d)),
                icon: const Icon(Icons.picture_as_pdf_outlined),
                label: const Text('تصدير PDF'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final s in d.summary)
              SizedBox(
                width: (MediaQuery.sizeOf(context).width - 40) / 2,
                child: Card(
                  margin: EdgeInsets.zero,
                  child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(s[0], style: Theme.of(context).textTheme.labelMedium),
                        const SizedBox(height: 4),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: AlignmentDirectional.centerStart,
                          child: Text(s[1], style: const TextStyle(fontWeight: FontWeight.bold)),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
        if (d.chart.isNotEmpty) ...[
          const SizedBox(height: 10),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (d.legend.isNotEmpty) Legend(names: d.legend),
                  BarsChart(points: d.chart, height: 230),
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: 10),
        if (d.rows.isEmpty)
          const SizedBox(height: 200, child: EmptyState(icon: Icons.insert_chart_outlined, text: 'لا توجد بيانات في هذه الفترة'))
        else
          Card(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                columnSpacing: 20,
                headingRowHeight: 44,
                dataRowMinHeight: 40,
                dataRowMaxHeight: 48,
                columns: [for (final h in d.headers) DataColumn(label: Text(h, style: const TextStyle(fontWeight: FontWeight.bold)))],
                rows: [
                  for (final r in d.rows) DataRow(cells: [for (final c in r) DataCell(Text(c))]),
                ],
              ),
            ),
          ),
        const SizedBox(height: 24),
      ],
    );
  }
}
