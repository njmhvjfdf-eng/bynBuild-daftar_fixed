import 'package:flutter/material.dart';
import '../core/format.dart';
import '../data/analytics.dart';
import '../data/models.dart';
import 'accounts_page.dart';
import 'invoice_form_page.dart';
import 'widgets.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  bool _monthly = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('دفتر')),
      body: Loader<Dash>(
        depKey: _monthly,
        load: () => Analytics.dashboard(monthly: _monthly),
        builder: (context, d) => _body(context, d),
      ),
    );
  }

  Widget _body(BuildContext context, Dash d) {
    final s = d.stats;
    final wide = MediaQuery.sizeOf(context).width > 700;
    final cards = <Widget>[
      StatCard(title: 'النقدية المتوفرة', value: Fmt.money(d.cash), icon: Icons.payments_outlined, color: kGreen),
      StatCard(title: 'إجمالي المبيعات', value: Fmt.money(s.sales), icon: Icons.point_of_sale, color: kNavy),
      StatCard(title: 'إجمالي المشتريات', value: Fmt.money(s.purchases), icon: Icons.shopping_cart_outlined, color: kOrange),
      StatCard(title: s.net >= 0 ? 'صافي الأرباح' : 'صافي الخسارة', value: Fmt.money(s.net), icon: Icons.savings_outlined, color: s.net >= 0 ? kGreen : kRed),
      StatCard(title: 'إجمالي المصروفات', value: Fmt.money(s.expenses), icon: Icons.trending_down, color: kRed),
      StatCard(title: 'ديون العملاء (لي)', value: Fmt.money(d.recv), icon: Icons.call_received, color: kOrange),
      StatCard(title: 'ديون الموردين (عليّ)', value: Fmt.money(d.supplierPay), icon: Icons.call_made, color: kRed),
      StatCard(title: 'قيمة المخزون', value: Fmt.money(d.stockValue), icon: Icons.warehouse_outlined, color: kGreen),
    ];
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const InvoiceFormPage())),
              icon: const Icon(Icons.add),
              label: const Text('فاتورة جديدة'),
            ),
            FilledButton.tonalIcon(
              onPressed: () => showTxnSheet(context, type: 'income'),
              icon: const Icon(Icons.arrow_downward),
              label: const Text('إيراد'),
            ),
            FilledButton.tonalIcon(
              onPressed: () => showTxnSheet(context, type: 'expense'),
              icon: const Icon(Icons.arrow_upward),
              label: const Text('مصروف'),
            ),
            FilledButton.tonalIcon(
              onPressed: () => showTxnSheet(context, type: 'capital'),
              icon: const Icon(Icons.account_balance),
              label: const Text('رأس مال'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        GridView(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: wide ? 4 : 2,
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            mainAxisExtent: 76,
          ),
          children: cards,
        ),
        if (d.low.isNotEmpty) ...[
          const SizedBox(height: 12),
          Card(
            color: kOrange.withOpacity(0.12),
            child: ListTile(
              leading: const Icon(Icons.warning_amber_rounded, color: kOrange),
              title: Text('${d.low.length} منتج منخفض المخزون'),
              subtitle: Text(d.low.take(3).map((p) => '${p.name} (${Fmt.qty(p.qty)})').join('، ')),
            ),
          ),
        ],
        SectionTitle(
          'الأداء المالي',
          trailing: SegmentedButton<bool>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: false, label: Text('7 أيام')),
              ButtonSegment(value: true, label: Text('12 شهراً')),
            ],
            selected: {_monthly},
            onSelectionChanged: (v) => setState(() => _monthly = v.first),
          ),
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Legend(names: ['الإيرادات (مبيعات + إيرادات أخرى)', 'المصروفات (تكلفة + مصروفات)']),
                const SizedBox(height: 4),
                BarsChart(
                  points: [for (final b in d.buckets) ChartPoint(b.label, [b.income / 1.0, b.expense / 1.0])],
                ),
              ],
            ),
          ),
        ),
        const SectionTitle('آخر العمليات'),
        if (d.recent.isEmpty)
          const SizedBox(height: 120, child: EmptyState(icon: Icons.history, text: 'لا توجد عمليات بعد.\nابدأ بإضافة فاتورة أو إيراد أو مصروف.'))
        else
          Card(
            child: Column(children: [for (final r in d.recent) _recentTile(context, r)]),
          ),
      ],
    );
  }

  Widget _recentTile(BuildContext context, RecentOp r) {
    late IconData icon;
    late Color color;
    late String title;
    var sign = '+';
    switch (r.kind) {
      case 'sale':
        icon = Icons.receipt_long;
        color = kNavy;
        title = 'فاتورة #${r.ref}';
        break;
      case 'purchase':
        icon = Icons.shopping_cart;
        color = kOrange;
        title = 'فاتورة شراء #${r.ref}';
        sign = '-';
        break;
      case 'sreturn':
        icon = Icons.assignment_return_outlined;
        color = kRed;
        title = 'مرتجع مبيعات #${r.ref}';
        sign = '-';
        break;
      case 'preturn':
        icon = Icons.assignment_returned_outlined;
        color = kGreen;
        title = 'مرتجع مشتريات #${r.ref}';
        break;
      case 'income':
        icon = Icons.arrow_downward;
        color = kGreen;
        title = 'إيراد: ${r.ref}';
        break;
      case 'expense':
        icon = Icons.arrow_upward;
        color = kRed;
        title = 'مصروف: ${r.ref}';
        sign = '-';
        break;
      case 'capital':
        icon = Icons.account_balance;
        color = kNavy;
        title = 'رأس مال';
        break;
      case 'withdrawal':
        icon = Icons.output;
        color = kOrange;
        title = 'مسحوبات المالك';
        sign = '-';
        break;
      case 'pay_in':
        icon = Icons.call_received;
        color = kOrange;
        title = 'دفعة مستلمة من ${r.ref}';
        break;
      default:
        icon = Icons.call_made;
        color = kRed;
        title = 'دفعة مسددة إلى ${r.ref}';
        sign = '-';
    }
    return ListTile(
      dense: true,
      leading: CircleAvatar(radius: 18, backgroundColor: color.withOpacity(0.14), child: Icon(icon, size: 18, color: color)),
      title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(r.date),
      trailing: Text('$sign${Fmt.money(r.amount)}', style: TextStyle(color: color, fontWeight: FontWeight.bold)),
    );
  }
}
