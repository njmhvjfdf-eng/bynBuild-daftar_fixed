import 'dart:math' as math;
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../core/app_state.dart';
import '../core/format.dart';
import '../core/l10n.dart';
import '../data/models.dart';

// ─────────────────────────── نظام التصميم ───────────────────────────

/// لوحة الألوان الأساسية: كحلي داكن + سماوي + أبيض، مع ألوان حالات مالية مساعدة.
const kNavy = Color(0xFF153B65);
const kSky = Color(0xFF55BCEB);
const kRoyal = Color(0xFF1F6FBF);
const kGreen = Color(0xFF2E9E6B);
const kRed = Color(0xFFD64545);
const kOrange = Color(0xFFE08A1E);
const kPurple = Color(0xFF7B5CD6);
const kBg = Color(0xFFF3F6FA);

/// تدرّج الهيدر الأساسي (كحلي → أزرق متوسط).
const kHeaderGradient = LinearGradient(
  colors: [kNavy, Color(0xFF1E6DA8)],
  begin: AlignmentDirectional.topStart,
  end: AlignmentDirectional.bottomEnd,
);

/// شعار Daftar الداخلي: مربع كحلي متدرّج مع حرف D أبيض وشريط سماوي.
/// يُستخدم في الهيدر والإعدادات و«حول التطبيق».
class DaftarMark extends StatelessWidget {
  final double size;
  final double radius;
  const DaftarMark({super.key, this.size = 44, this.radius = 12});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(gradient: kHeaderGradient, borderRadius: BorderRadius.circular(radius)),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            'D',
            style: TextStyle(
              color: Colors.white,
              fontSize: size * 0.52,
              height: 0.9,
              fontWeight: FontWeight.w800,
              letterSpacing: -1,
            ),
          ),
          Container(
            width: size * 0.42,
            height: math.max(2, size * 0.06),
            decoration: BoxDecoration(color: kSky, borderRadius: BorderRadius.circular(99)),
          ),
        ],
      ),
    );
  }
}

/// بطاقة قسم كبيرة: أيقونة ملوّنة في مربع منعش + عنوان + وصف + سهم.
/// تُستخدم في الرئيسية وقائمة «المزيد».
class SectionCard extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String? sub;
  final VoidCallback onTap;
  final Widget? trailing;
  const SectionCard({super.key, required this.icon, required this.color, required this.title, this.sub, required this.onTap, this.trailing});

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: color.withOpacity(0.12),
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(icon, color: color, size: 24),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                if (sub != null && sub!.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(sub!, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor)),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          trailing ?? Icon(Icons.chevron_left, color: Theme.of(context).hintColor),
        ],
      ),
    );
  }
}

/// بطاقة حديثة بحواف ناعمة وظل خفيف.
class AppCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final VoidCallback? onTap;
  const AppCard({super.key, required this.child, this.padding = const EdgeInsets.all(12), this.color, this.onTap});

  @override
  Widget build(BuildContext context) {
    final card = Container(
      decoration: BoxDecoration(
        color: color ?? Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [BoxShadow(color: kNavy.withOpacity(0.06), blurRadius: 12, offset: const Offset(0, 4))],
      ),
      padding: padding,
      child: child,
    );
    if (onTap == null) return card;
    return InkWell(onTap: onTap, borderRadius: BorderRadius.circular(16), child: card);
  }
}

/// بطاقة إحصائية ملوّنة بنمط لوحة التحكم (خلفية فاتحة + أيقونة + قيمة كبيرة).
class StatCard extends StatelessWidget {
  final String title;
  final String value;
  final IconData icon;
  final Color color;
  final bool up;
  const StatCard({super.key, required this.title, required this.value, required this.icon, required this.color, this.up = true});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: color.withOpacity(0.10),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withOpacity(0.18)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: color.withOpacity(0.9), fontWeight: FontWeight.w600)),
              ),
              Icon(icon, size: 18, color: color),
            ],
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(value, style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: color)),
          ),
          const SizedBox(height: 2),
          Row(
            children: [
              Expanded(
                child: Text(Fmt.currency.symbol, style: TextStyle(fontSize: 11, color: color.withOpacity(0.75))),
              ),
              Icon(up ? Icons.trending_up : Icons.trending_down, size: 16, color: color.withOpacity(0.8)),
            ],
          ),
        ],
      ),
    );
  }
}

/// شريط علوي بتدرّج الكحلي مع نص أبيض.
PreferredSizeWidget appBar(BuildContext context, String titleKey, {List<Widget>? actions, PreferredSizeWidget? bottom}) {
  return AppBar(
    title: Text(L10n.tr(titleKey)),
    actions: actions,
    bottom: bottom,
    flexibleSpace: Container(decoration: const BoxDecoration(gradient: kHeaderGradient)),
  );
}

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
              child: Text('${L10n.tr('load_error')}\n${snap.error}', textAlign: TextAlign.center),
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

/// عنوان قسم مترجم.
class TSectionTitle extends StatelessWidget {
  final String textKey;
  final Widget? trailing;
  const TSectionTitle(this.textKey, {super.key, this.trailing});

  @override
  Widget build(BuildContext context) => SectionTitle(L10n.tr(textKey), trailing: trailing);
}

Future<bool> confirmDialog(BuildContext context, String title, String message, {String? confirmTextKey}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: Text(L10n.tr('cancel'))),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(confirmTextKey == null ? L10n.tr('delete') : L10n.tr(confirmTextKey))),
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
    if (context.mounted) showMsg(context, L10n.trError(e.message), error: true);
  } catch (e) {
    if (context.mounted) showMsg(context, '${L10n.tr('op_error')}: $e', error: true);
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
        TextButton(onPressed: () => Navigator.pop(c), child: Text(L10n.tr('cancel'))),
        FilledButton(onPressed: () => Navigator.pop(c, ctl.text.trim()), child: Text(L10n.tr('save'))),
      ],
    ),
  );
}

/// يقبل الأرقام الإنجليزية وفاصلة عشرية إنجليزية فقط (تُعرض وتُخزن أرقام إنجليزية دائماً).
final _numFormatter = FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'));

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
        if (t.isEmpty) return required ? L10n.tr('required_field') : null;
        final c = Fmt.parseCents(t);
        if (c == null) return L10n.tr('invalid_value');
        if (c < 0) return L10n.tr('negative_value');
        if (!allowZero && c == 0) return L10n.tr('must_be_positive');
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
        if (q == null) return L10n.tr('invalid_value');
        if (q < 0) return L10n.tr('negative_value');
        if (!allowZero && q == 0) return L10n.tr('must_be_positive');
        return null;
      },
    );
  }
}

class DateField extends StatelessWidget {
  final DateTime value;
  final ValueChanged<DateTime> onChanged;
  final String? label;
  const DateField({super.key, required this.value, required this.onChanged, this.label});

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
        decoration: InputDecoration(labelText: label ?? L10n.tr('date'), suffixIcon: const Icon(Icons.calendar_today)),
        child: Text(Fmt.date(value)),
      ),
    );
  }
}

/// طرق الدفع المخزّنة (ثابتة في قاعدة البيانات) — تُعرض مترجمة عبر [L10n.trv].
const List<String> kPaymentMethods = ['نقدي', 'تحويل بنكي', 'بطاقة', 'أخرى'];

/// قائمة طرق الدفع كعناصر Dropdown مترجمة.
List<DropdownMenuItem<String>> paymentMethodItems() =>
    [for (final m in kPaymentMethods) DropdownMenuItem(value: m, child: Text(L10n.trv(m)))];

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
              if (widget.max != null) ...[Text('${L10n.tr('pay_max')}: ${Fmt.money(widget.max!)}'), const SizedBox(height: 12)],
              MoneyField(controller: _amount, label: L10n.tr('amount')),
              const SizedBox(height: 12),
              DateField(value: _date, onChanged: (d) => setState(() => _date = d)),
              const SizedBox(height: 12),
              TextFormField(controller: _note, decoration: InputDecoration(labelText: L10n.tr('pay_note'))),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(L10n.tr('cancel'))),
        FilledButton(
          onPressed: () {
            if (!_key.currentState!.validate()) return;
            final a = Fmt.parseCents(_amount.text)!;
            if (widget.max != null && a > widget.max!) {
              showMsg(context, L10n.tr('pay_too_much'), error: true);
              return;
            }
            Navigator.pop(context, PaymentInput(a, _date, _note.text.trim()));
          },
          child: Text(L10n.tr('save')),
        ),
      ],
    );
  }
}

/// شريط بحث موحد.
class SearchField extends StatelessWidget {
  final String hintKey;
  final ValueChanged<String> onChanged;
  const SearchField({super.key, required this.hintKey, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
      child: TextField(
        decoration: InputDecoration(
          prefixIcon: const Icon(Icons.search),
          hintText: L10n.tr(hintKey),
          isDense: true,
          filled: true,
          fillColor: Theme.of(context).colorScheme.surface,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
        ),
        onChanged: onChanged,
      ),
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
