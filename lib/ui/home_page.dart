import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/app_state.dart';
import '../core/format.dart';
import '../core/l10n.dart';
import '../data/analytics.dart';
import '../data/models.dart';
import '../services/store_service.dart';
import 'accounts_page.dart';
import 'customers_page.dart';
import 'products_page.dart';
import 'purchases_page.dart';
import 'reports_page.dart';
import 'sales_page.dart';
import 'settings_page.dart';
import 'widgets.dart';

class _HomeData {
  final Dash dash;
  final Stats today;
  _HomeData(this.dash, this.today);
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  bool _monthly = false;
  String _query = '';

  Future<_HomeData> _load() async {
    final now = DateTime.now();
    final today = Fmt.date(now);
    final dash = await Analytics.dashboard(monthly: _monthly);
    final stats = await Analytics.stats(from: today, to: today);
    return _HomeData(dash, stats);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Loader<_HomeData>(
        depKey: '$_monthly|$_query|${context.watch<AppState>().revision}|${StoreService.instance.profile.name}',
        load: _load,
        builder: (context, d) => _body(context, d),
      ),
    );
  }

  // ───────────────── الأقسام ─────────────────

  List<_Section> _sections(BuildContext context) => [
        _Section('sec_stock', Icons.inventory_2_outlined, kRoyal, () => const ProductsPage()),
        _Section('sec_sales', Icons.receipt_long_outlined, kGreen, () => const SalesPage()),
        _Section('sec_purchases', Icons.shopping_cart_outlined, kOrange, () => const PurchasesPage()),
        _Section('sec_parties', Icons.people_alt_outlined, kPurple, () => const CustomersPage()),
        _Section('sec_cash', Icons.account_balance_wallet_outlined, kNavy, () => const AccountsPage()),
        _Section('sec_reports', Icons.bar_chart_outlined, kRed, () => const ReportsPage()),
      ];

  Widget _body(BuildContext context, _HomeData d) {
    final store = StoreService.instance.profile;
    final wide = MediaQuery.sizeOf(context).width > 700;
    final sections = _sections(context);
    final q = _query.trim().toLowerCase();
    final visible = q.isEmpty
        ? sections
        : sections
            .where((s) =>
                L10n.tr(s.key).toLowerCase().contains(q) ||
                L10n.tr('${s.key}_sub').toLowerCase().contains(q))
            .toList();

    return ListView(
      padding: EdgeInsets.zero,
      children: [
        _header(context, d, store),
        if (d.dash.low.isNotEmpty) ...[
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: AppCard(
              color: kOrange.withOpacity(0.10),
              padding: EdgeInsets.zero,
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ProductsPage())),
              child: ListTile(
                leading: const Icon(Icons.warning_amber_rounded, color: kOrange),
                title: Text('${d.dash.low.length} ${L10n.tr(d.dash.low.length == 1 ? 'low_stock' : 'low_stock_count')}'),
                subtitle: Text(d.dash.low.take(3).map((p) => '${p.name} (${Fmt.qty(p.qty)})').join(L10n.isAr ? '، ' : ', '), maxLines: 1, overflow: TextOverflow.ellipsis),
                trailing: const Icon(Icons.chevron_left, color: kOrange),
              ),
            ),
          ),
        ],
        // ── بطاقات الأقسام ──
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: Text(L10n.tr('home_quick_access'), style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: visible.isEmpty
              ? SizedBox(
                  height: 120,
                  child: EmptyState(icon: Icons.search_off, text: L10n.tr('home_no_section')),
                )
              : GridView.count(
                  crossAxisCount: wide ? 3 : 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: wide ? 3.4 : 2.15,
                  children: [
                    for (final s in visible)
                      SectionCard(
                        icon: s.icon,
                        color: s.color,
                        title: L10n.tr(s.key),
                        sub: L10n.tr('${s.key}_sub'),
                        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => s.build())),
                      ),
                  ],
                ),
        ),
        // ── ملخص اليوم ──
        SectionTitle(L10n.tr('home_today')),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: AppCard(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Row(
              children: [
                _todayCell(context, L10n.tr('home_today_sales'), Fmt.money(d.today.sales), kRoyal),
                _divider(),
                _todayCell(context, L10n.tr('home_today_purchases'), Fmt.money(d.today.purchases), kOrange),
                _divider(),
                _todayCell(context, L10n.tr('home_today_profit'), Fmt.money(d.today.net), d.today.net >= 0 ? kGreen : kRed),
              ],
            ),
          ),
        ),
        // ── الأداء ──
        SectionTitle(
          L10n.tr('home_performance'),
          trailing: SegmentedButton<bool>(
            showSelectedIcon: false,
            style: const ButtonStyle(visualDensity: VisualDensity.compact),
            segments: [
              ButtonSegment(value: false, label: Text(L10n.tr('home_last_7_days'))),
              ButtonSegment(value: true, label: Text(L10n.tr('home_12_months'))),
            ],
            selected: {_monthly},
            onSelectionChanged: (v) => setState(() => _monthly = v.first),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Legend(names: [L10n.tr('home_legend_income'), L10n.tr('home_legend_expense')]),
                const SizedBox(height: 4),
                BarsChart(
                  points: [for (final b in d.dash.buckets) ChartPoint(b.label, [b.income / 1.0, b.expense / 1.0])],
                ),
              ],
            ),
          ),
        ),
        // ── آخر العمليات ──
        SectionTitle(L10n.tr('home_recent_ops')),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: d.dash.recent.isEmpty
              ? SizedBox(
                  height: 140,
                  child: EmptyState(icon: Icons.history, text: L10n.tr('home_no_ops')),
                )
              : AppCard(
                  padding: EdgeInsets.zero,
                  child: Column(children: [for (final r in d.dash.recent) _recentTile(context, r)]),
                ),
        ),
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _divider() => Container(width: 1, height: 44, color: Theme.of(context).dividerColor.withOpacity(0.4));

  Widget _todayCell(BuildContext context, String label, String value, Color color) {
    return Expanded(
      child: Column(
        children: [
          Text(label, style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor)),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(value, style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: color)),
          ),
        ],
      ),
    );
  }

  // ───────────────── الهيدر ─────────────────

  Widget _header(BuildContext context, _HomeData d, StoreProfile store) {
    final hasName = store.name.trim().isNotEmpty;
    return Container(
      decoration: const BoxDecoration(
        gradient: kHeaderGradient,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      padding: EdgeInsets.only(
        top: MediaQuery.paddingOf(context).top + 8,
        left: 16,
        right: 16,
        bottom: 18,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const DaftarMark(size: 46),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      hasName ? store.name : L10n.tr('app_name'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold),
                    ),
                    Text(
                      L10n.tr('home_tagline'),
                      style: TextStyle(color: Colors.white.withOpacity(0.75), fontSize: 12.5),
                    ),
                  ],
                ),
              ),
              // تنبيهات انخفاض المخزون
              Material(
                color: Colors.white.withOpacity(0.14),
                shape: const CircleBorder(),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () => _showAlertsSheet(context, d.dash),
                  child: Padding(
                    padding: const EdgeInsets.all(9),
                    child: Badge(
                      isLabelVisible: d.dash.low.isNotEmpty,
                      label: Text('${d.dash.low.length}'),
                      child: const Icon(Icons.notifications_outlined, color: Colors.white, size: 22),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              // الإعدادات
              Material(
                color: Colors.white.withOpacity(0.14),
                shape: const CircleBorder(),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsPage())),
                  child: const Padding(
                    padding: EdgeInsets.all(9),
                    child: Icon(Icons.settings_outlined, color: Colors.white, size: 22),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          // مربع بحث الأقسام
          TextField(
            onChanged: (v) => setState(() => _query = v),
            style: const TextStyle(fontSize: 14),
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search, size: 20),
              hintText: L10n.tr('home_search_hint'),
              isDense: true,
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
              contentPadding: const EdgeInsets.symmetric(vertical: 12),
            ),
          ),
        ],
      ),
    );
  }

  void _showAlertsSheet(BuildContext context, Dash d) {
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          children: [
            Text(L10n.tr(d.low.length == 1 ? 'low_stock' : 'low_stock_count'), style: Theme.of(c).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            if (d.low.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 20),
                child: Center(child: Text(L10n.tr('prod_empty'), style: TextStyle(color: Theme.of(c).hintColor))),
              )
            else
              for (final p in d.low)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.warning_amber_rounded, color: p.qty <= 0 ? kRed : kOrange),
                  title: Text(p.name),
                  subtitle: Text('${L10n.tr('prod_min_qty')}: ${Fmt.qty(p.minQty)}'),
                  trailing: Text(
                    '${Fmt.qty(p.qty)} ${L10n.trv(p.unit)}',
                    style: TextStyle(fontWeight: FontWeight.bold, color: p.qty <= 0 ? kRed : kOrange),
                  ),
                ),
          ],
        ),
      ),
    );
  }

  Widget _recentTile(BuildContext context, RecentOp r) {
    final (icon, color, sign) = switch (r.kind) {
      'sale' => (Icons.receipt_long_outlined, kRoyal, '+'),
      'purchase' => (Icons.shopping_cart_outlined, kOrange, '-'),
      'income' => (Icons.arrow_downward, kGreen, '+'),
      'expense' => (Icons.arrow_upward, kRed, '-'),
      'capital' => (Icons.account_balance, kGreen, '+'),
      'withdrawal' => (Icons.account_balance, kRed, '-'),
      'pay_in' => (Icons.call_received, kGreen, '+'),
      'pay_out' => (Icons.call_made, kRed, '-'),
      'sreturn' => (Icons.assignment_return_outlined, kOrange, '-'),
      'preturn' => (Icons.assignment_returned_outlined, kOrange, '+'),
      _ => (Icons.swap_horiz, Colors.grey, ''),
    };
    final title = switch (r.kind) {
      'sale' => L10n.tr('home_invoice_sale'),
      'purchase' => L10n.tr('home_invoice_purchase'),
      'income' => L10n.tr('home_income_ref'),
      'expense' => L10n.tr('home_expense_ref'),
      'capital' => L10n.tr('home_capital_ref'),
      'withdrawal' => L10n.tr('home_capital_ref'),
      'sreturn' => L10n.tr('home_sreturn'),
      'preturn' => L10n.tr('home_preturn'),
      _ => r.kind,
    };
    return ListTile(
      dense: true,
      leading: Icon(icon, color: color, size: 20),
      title: Text('$title #${r.ref}', maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(r.date, style: Theme.of(context).textTheme.labelSmall),
      trailing: Text(
        '$sign${Fmt.money(r.amount)}',
        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: color),
      ),
    );
  }
}

class _Section {
  final String key;
  final IconData icon;
  final Color color;
  final Widget Function() build;
  _Section(this.key, this.icon, this.color, this.build);
}
