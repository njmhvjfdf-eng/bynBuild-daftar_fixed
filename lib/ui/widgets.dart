import 'dart:math' as math;
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../core/app_state.dart';
import '../core/format.dart';
import '../data/models.dart';

const kNavy = Color(0xFF1B2F55);
const kGreen = Color(0xFF2E9E6B);
const kRed = Color(0xFFD64545);
const kOrange = Color(0xFFE08A1E);

const List<String> kPaymentMethods = ['نقدي', 'تحويل بنكي', 'بطاقة', 'أخرى'];

/// يحمّل البيانات ويعيد التحميل تلقائياً عند أي تغيير في قاعدة البيانات أو تغيّر [depKey].
class Loader<T> extends StatefulWidget {
  const Loader({super.key, required this.load, required this.builder, this.depKey});
  final Future<T> Function() load;
  final Widget Function(BuildContext context, T data) builder;
  final Object? depKey;

  @override
  State<Loader<T>> createState() => _LoaderState<T>();
}

class _LoaderState<T> extends State<Loader<T>> {
  Future<T>? _future;
  int _rev = -1;
  Object? _dep;

  @override
  Widget build(BuildContext context) {
    final rev = context.watch<AppState>().revision;
    if (_future == null || rev != _rev || widget.depKey != _dep) {
      _rev = rev;
      _dep = widget.depKey;
      _future = widget.load();
    }
    return FutureBuilder<T>(
      future: _future,
      builder: (context, snap) {
        if (snap.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text('تعذّر تحميل البيانات\n${snap.error}', textAlign: TextAlign.center),
            ),
          );
        }
        if (snap.connectionState == ConnectionState.done || snap.hasData) {
          return widget.builder(context, snap.data as T);
        }
        return const Center(child: CircularProgressIndicator());
      },
    );
  }
}

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String text;
  const EmptyState({super.key, required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 56, color: Theme.of(context).disabledColor),
            const SizedBox(height: 12),
            Text(text, textAlign: TextAlign.center, style: TextStyle(color: Theme.of(context).hintColor)),
          ],
        ),
      ),
    );
  }
}

class StatCard extends StatelessWidget {
  final String title;
  final String value;
  final IconData icon;
  final Color color;
  const StatCard({super.key, required this.title, required this.value, required this.icon, required this.color});

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            CircleAvatar(backgroundColor: color.withOpacity(0.14), child: Icon(icon, color: color)),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.labelMedium),
                  const SizedBox(height: 2),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(value, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class SectionTitle extends StatelessWidget {
  final String text;
  final Widget? trailing;
  const SectionTitle(this.text, {super.key, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
      child: Row(
        children: [
          Expanded(child: Text(text, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold))),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

Future<bool> confirmDialog(BuildContext context, String title, String message, {String confirmText = 'حذف'}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(confirmText)),
      ],
    ),
  );
  return r ?? false;
}

void showMsg(BuildContext context, String text, {bool error = false}) {
  final m = ScaffoldMessenger.of(context);
  m.hideCurrentSnackBar();
  m.showSnackBar(SnackBar(
    content: Text(text),
    backgroundColor: error ? Colors.red.shade700 : null,
    behavior: SnackBarBehavior.floating,
  ));
}

/// ينفّذ عملية ويعرض رسالة خطأ مفهومة عند الفشل. يعيد true عند النجاح.
Future<bool> guard(BuildContext context, Future<void> Function() action) async {
  try {
    await action();
    return true;
  } on AppException catch (e) {
    if (context.mounted) showMsg(context, e.message, error: true);
  } catch (e) {
    if (context.mounted) showMsg(context, 'حدث خطأ أثناء تنفيذ العملية: $e', error: true);
  }
  return false;
}

Future<T?> showSheet<T>(BuildContext context, WidgetBuilder builder) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (c) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(c).bottom),
      child: builder(c),
    ),
  );
}

Future<String?> promptText(BuildContext context, String title, String label) {
  final ctl = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: TextField(controller: ctl, autofocus: true, decoration: InputDecoration(labelText: label)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(c, ctl.text.trim()), child: const Text('حفظ')),
      ],
    ),
  );
}

final _numFormatter = FilteringTextInputFormatter.allow(RegExp(r'[0-9\u0660-\u0669\u06F0-\u06F9.\u066B]'));

class MoneyField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final bool required;
  final bool allowZero;
  final ValueChanged<String>? onChanged;
  const MoneyField({super.key, required this.controller, required this.label, this.required = true, this.allowZero = false, this.onChanged});

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [_numFormatter],
      onChanged: onChanged,
      decoration: InputDecoration(labelText: label, suffixText: Fmt.currency.symbol),
      validator: (v) {
        final t = (v ?? '').trim();
        if (t.isEmpty) return required ? 'هذا الحقل مطلوب' : null;
        final c = Fmt.parseCents(t);
        if (c == null) return 'قيمة غير صحيحة';
        if (c < 0) return 'لا يمكن أن تكون القيمة سالبة';
        if (!allowZero && c == 0) return 'يجب أن تكون القيمة أكبر من صفر';
        return null;
      },
    );
  }
}

class QtyField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final bool allowZero;
  final ValueChanged<String>? onChanged;
  final String? helper;
  const QtyField({super.key, required this.controller, required this.label, this.allowZero = true, this.onChanged, this.helper});

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [_numFormatter],
      onChanged: onChanged,
      decoration: InputDecoration(labelText: label, helperText: helper),
      validator: (v) {
        final q = Fmt.parseQty(v ?? '');
        if (q == null) return 'قيمة غير صحيحة';
        if (q < 0) return 'لا يمكن أن تكون سالبة';
        if (!allowZero && q == 0) return 'يجب أن تكون أكبر من صفر';
        return null;
      },
    );
  }
}

class DateField extends StatelessWidget {
  final DateTime value;
  final ValueChanged<DateTime> onChanged;
  final String label;
  const DateField({super.key, required this.value, required this.onChanged, this.label = 'التاريخ'});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () async {
        final d = await showDatePicker(
          context: context,
          initialDate: value,
          firstDate: DateTime(2000),
          lastDate: DateTime(2100),
        );
        if (d != null) onChanged(d);
      },
      child: InputDecorator(
        decoration: InputDecoration(labelText: label, suffixIcon: const Icon(Icons.calendar_today)),
        child: Text(Fmt.date(value)),
      ),
    );
  }
}

class PaymentInput {
  final int amount;
  final DateTime date;
  final String? note;
  PaymentInput(this.amount, this.date, this.note);
}

Future<PaymentInput?> showPaymentDialog(BuildContext context, {required String title, int? max}) {
  return showDialog<PaymentInput>(context: context, builder: (c) => _PaymentDialog(title: title, max: max));
}

class _PaymentDialog extends StatefulWidget {
  final String title;
  final int? max;
  const _PaymentDialog({required this.title, required this.max});
  @override
  State<_PaymentDialog> createState() => _PaymentDialogState();
}

class _PaymentDialogState extends State<_PaymentDialog> {
  final _key = GlobalKey<FormState>();
  late final TextEditingController _amount = TextEditingController(text: widget.max == null ? '' : Fmt.centsText(widget.max!));
  final _note = TextEditingController();
  DateTime _date = DateTime.now();

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: SingleChildScrollView(
        child: Form(
          key: _key,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.max != null) ...[Text('الحد الأقصى: ${Fmt.money(widget.max!)}'), const SizedBox(height: 12)],
              MoneyField(controller: _amount, label: 'المبلغ'),
              const SizedBox(height: 12),
              DateField(value: _date, onChanged: (d) => setState(() => _date = d)),
              const SizedBox(height: 12),
              TextFormField(controller: _note, decoration: const InputDecoration(labelText: 'ملاحظة (اختياري)')),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
        FilledButton(
          onPressed: () {
            if (!_key.currentState!.validate()) return;
            final a = Fmt.parseCents(_amount.text)!;
            if (widget.max != null && a > widget.max!) {
              showMsg(context, 'المبلغ أكبر من المتبقي', error: true);
              return;
            }
            Navigator.pop(context, PaymentInput(a, _date, _note.text.trim()));
          },
          child: const Text('حفظ'),
        ),
      ],
    );
  }
}

/// رسم بياني أعمدة (مجموعات) مع تمرير أفقي عند كثرة النقاط.
class BarsChart extends StatelessWidget {
  final List<ChartPoint> points;
  final List<Color> seriesColors;
  final double height;
  const BarsChart({super.key, required this.points, this.seriesColors = const [kGreen, kOrange], this.height = 220});

  @override
  Widget build(BuildContext context) {
    if (points.isEmpty) return const SizedBox.shrink();
    final n = points.length;
    final seriesCount = points.first.values.length;
    var minV = 0.0;
    var maxV = 0.0;
    for (final p in points) {
      for (final v in p.values) {
        minV = math.min(minV, v);
        maxV = math.max(maxV, v);
      }
    }
    if (maxV == minV) maxV = minV + 100;
    final maxY = maxV > 0 ? maxV * 1.12 : 0.0;
    final minY = minV < 0 ? minV * 1.12 : 0.0;
    final groupW = seriesCount * 14.0 + 22;
    final width = math.max(MediaQuery.sizeOf(context).width - 64, n * groupW);
    final small = TextStyle(fontSize: 10, color: Theme.of(context).hintColor);

    return SizedBox(
      height: height,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SizedBox(
          width: width,
          child: Padding(
            padding: const EdgeInsets.only(top: 12, left: 4, right: 4),
            child: BarChart(
              BarChartData(
                minY: minY,
                maxY: maxY,
                alignment: BarChartAlignment.spaceAround,
                gridData: const FlGridData(show: true, drawVerticalLine: false),
                borderData: FlBorderData(show: false),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 46,
                      getTitlesWidget: (v, meta) => Text(Fmt.compactCents(v), style: small),
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 30,
                      getTitlesWidget: (v, meta) {
                        final i = v.toInt();
                        if (i < 0 || i >= n || v != i.toDouble()) return const SizedBox.shrink();
                        return Padding(padding: const EdgeInsets.only(top: 8), child: Text(points[i].label, style: small));
                      },
                    ),
                  ),
                ),
                barTouchData: BarTouchData(
                  touchTooltipData: BarTouchTooltipData(
                    getTooltipItem: (group, gi, rod, ri) => BarTooltipItem(
                      Fmt.money(rod.toY.round()),
                      const TextStyle(color: Colors.white, fontSize: 12),
                    ),
                  ),
                ),
                barGroups: [
                  for (var i = 0; i < n; i++)
                    BarChartGroupData(
                      x: i,
                      barsSpace: 3,
                      barRods: [
                        for (var s = 0; s < seriesCount; s++)
                          BarChartRodData(
                            toY: points[i].values[s],
                            width: 10,
                            color: points[i].color ?? seriesColors[s % seriesColors.length],
                            borderRadius: BorderRadius.circular(3),
                          ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class Legend extends StatelessWidget {
  final List<String> names;
  final List<Color> colors;
  const Legend({super.key, required this.names, this.colors = const [kGreen, kOrange]});

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 16,
      children: [
        for (var i = 0; i < names.length; i++)
          Row(mainAxisSize: MainAxisSize.min, children: [
            Container(width: 10, height: 10, decoration: BoxDecoration(color: colors[i % colors.length], shape: BoxShape.circle)),
            const SizedBox(width: 6),
            Text(names[i], style: Theme.of(context).textTheme.bodySmall),
          ]),
      ],
    );
  }
}
