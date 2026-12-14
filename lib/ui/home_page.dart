import 'package:flutter/material.dart';
import '../core/format.dart';
import '../core/l10n.dart';
import '../data/analytics.dart';
import '../data/models.dart';
import 'accounting_page.dart';
import 'accounts_page.dart';
import 'customers_page.dart';
import 'invoice_form_page.dart';
import 'products_page.dart';
import 'purchases_page.dart';
import 'reports_page.dart';
import 'sales_page.dart';
import 'settings_page.dart';
import 'suppliers_page.dart';
import 'widgets.dart';

const kPurple = Color(0xFF7C5CD6);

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
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        _header(context, d),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
          child: GridView(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: wide ? 4 : 2,
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              mainAxisExtent: 96,
            ),
            children: [
              StatCard(
                title: L10n.tr(s.net >= 0 ? 'home_net_profit' : 'home_net_loss'),
                value: Fmt.money(s.net),
                icon: Icons.emoji_events_outlined,
                color: s.net >= 0 ? kPurple : kRed,
              ),
              StatCard(title: L10n.tr('home_income_ref'), value: Fmt.money(s.sales + s.income), icon: Icons.savings_outlined, color: kGreen),
              StatCard(title: L10n.tr('home_total_expenses'), value: Fmt.money(s.expenses), icon: Icons.account_balance_wallet_outlined, color: kRed, up: false),
              StatCard(title: L10n.tr('home_total_sales'), value: Fmt.money(s.sales), icon: Icons.point_of_sale, color: kRoyal),
              StatCard(title: L10n.tr('home_total_purchases'), value: Fmt.money(s.purchases), icon: Icons.shopping_cart_outlined, color: kOrange),
              StatCard(title: L10n.tr('home_cash_available'), value: Fmt.money(d.cash), icon: Icons.payments_outlined, color: kNavy),
              StatCard(title: L10n.tr('home_cust_debts'), value: Fmt.money(d.recv), icon: Icons.call_received, color: kOrange),
              StatCard(title: L10n.tr('home_supp_debts'), value: Fmt.money(d.supplierPay), icon: Icons.call_made, color: kRed, up: false),
            ],
          ),
        ),
        if (d.low.isNotEmpty) ...[
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: AppCard(
              color: kOrange.withOpacity(0.10),
              padding: EdgeInsets.zero,
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ProductsPage())),
              child: ListTile(
                leading: const Icon(Icons.warning_amber_rounded, color: kOrange),
                title: Text('${d.low.length} ${L10n.tr(d.low.length == 1 ? 'low_stock' : 'low_stock_count')}'),
                subtitle: Text(d.low.take(3).map((p) => '${p.name} (${Fmt.qty(p.qty)})').join(L10n.isAr ? '، ' : ', '), maxLines: 1, overflow: TextOverflow.ellipsis),
                trailing: const Icon(Icons.chevron_left, color: kOrange),
              ),
            ),
          ),
        ],
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: Row(
            children: [
              Expanded(child: Text(L10n.tr('home_quick_actions'), style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold))),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const InvoiceFormPage())),
                icon: const Icon(Icons.add),
                label: Text(L10n.tr('home_new_invoice')),
              ),
              FilledButton.tonalIcon(
                onPressed: () => showTxnSheet(context, type: 'income'),
                icon: const Icon(Icons.arrow_downward),
                label: Text(L10n.tr('home_income')),
              ),
              FilledButton.tonalIcon(
                onPressed: () => showTxnSheet(context, type: 'expense'),
                icon: const Icon(Icons.arrow_upward),
                label: Text(L10n.tr('home_expense')),
              ),
              FilledButton.tonalIcon(
                onPressed: () => showTxnSheet(context, type: 'capital'),
                icon: const Icon(Icons.account_balance),
                label: Text(L10n.tr('home_capital')),
              ),
            ],
          ),
        ),
        // بطاقتا الديون والصندوق
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
          child: Row(
            children: [
              Expanded(
                child: _wideCard(
                  context,
                  color: kOrange,
                  icon: Icons.groups_outlined,
                  title: L10n.tr('home_debts_card'),
                  value: Fmt.money(d.recv),
                  sub: L10n.tr('home_debts_sub'),
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CustomersPage())),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _wideCard(
                  context,
                  color: kGreen,
                  icon: Icons.account_balance_wallet_outlined,
                  title: L10n.tr('home_cash_card'),
                  value: Fmt.money(d.cash),
                  sub: L10n.tr('home_cash_sub'),
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AccountsPage())),
                ),
              ),
            ],
          ),
        ),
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
                  points: [for (final b in d.buckets) ChartPoint(b.label, [b.income / 1.0, b.expense / 1.0])],
                ),
              ],
            ),
          ),
        ),
        SectionTitle(L10n.tr('home_quick_access')),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: GridView.count(
            crossAxisCount: wide ? 6 : 3,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 1.1,
            children: [
              _quickAccess(context, Icons.bar_chart, kRed, 'qa_reports', const ReportsPage()),
              _quickAccess(context, Icons.local_shipping_outlined, kOrange, 'qa_suppliers', const SuppliersPage()),
              _quickAccess(context, Icons.people_alt_outlined, kRoyal, 'qa_customers', const CustomersPage()),
              _quickAccess(context, Icons.inventory_2_outlined, kNavy, 'qa_products', const ProductsPage()),
              _quickAccess(context, Icons.shopping_cart_outlined, kGreen, 'nav_purchases', const PurchasesPage()),
              _quickAccess(context, Icons.receipt_long_outlined, kPurple, 'nav_sales', const SalesPage()),
            ],
          ),
        ),
        SectionTitle(L10n.tr('home_recent_ops')),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: d.recent.isEmpty
              ? SizedBox(
                  height: 140,
                  child: EmptyState(icon: Icons.history, text: L10n.tr('home_no_ops')),
                )
              : AppCard(
                  padding: EdgeInsets.zero,
                  child: Column(children: [for (final r in d.recent) _recentTile(context, r)]),
                ),
        ),
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _header(BuildContext context, Dash d) {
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
              // جرس تنبيهات المخزون المنخفض
              Material(
                color: Colors.white.withOpacity(0.14),
                shape: const CircleBorder(),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () => _showAlertsSheet(context, d),
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Badge(
                      isLabelVisible: d.low.isNotEmpty,
                      label: Text('${d.low.length}'),
                      child: const Icon(Icons.notifications_outlined, color: Colors.white),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      L10n.tr('app_name'),
                      style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold),
                    ),
                    Text(
                      'Daftar',
                      style: TextStyle(color: Colors.white.withOpacity(0.75), fontSize: 13),
                    ),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                icon: const Icon(Icons.menu, color: Colors.white),
                tooltip: L10n.tr('nav_more'),
                onSelected: (v) {
                  final page = switch (v) {
                    'reports' => const ReportsPage(),
                    'accounting' => const AccountingPage(),
                    _ => const SettingsPage(),
                  };
                  Navigator.push(context, MaterialPageRoute(builder: (_) => page));
                },
                itemBuilder: (c) => [
                  PopupMenuItem(value: 'reports', child: Text(L10n.tr('more_reports'))),
                  PopupMenuItem(value: 'accounting', child: Text(L10n.tr('more_accounting'))),
                  PopupMenuItem(value: 'settings', child: Text(L10n.tr('more_settings'))),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.14),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.storefront_outlined, color: Colors.white, size: 16),
                const SizedBox(width: 6),
                Text(
                  Fmt.currency.name,
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                ),
              ],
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
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: d.low.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.check_circle_outline, color: kGreen, size: 40),
                      const SizedBox(height: 8),
                      Text(L10n.tr('prod_available'), style: const TextStyle(fontWeight: FontWeight.bold)),
                    ],
                  ),
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${d.low.length} ${L10n.tr(d.low.length == 1 ? 'low_stock' : 'low_stock_count')}',
                        style: Theme.of(c).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 8),
                    Flexible(
                      child: ListView(
                        shrinkWrap: true,
                        children: [
                          for (final p in d.low)
                            ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              leading: const Icon(Icons.warning_amber_rounded, color: kOrange),
                              title: Text(p.name),
                              trailing: Text(
                                p.qty <= 0 ? L10n.tr('prod_out') : '${L10n.tr('prod_low')} (${Fmt.qty(p.qty)})',
                                style: const TextStyle(color: kOrange, fontWeight: FontWeight.w600),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _wideCard(BuildContext context, {required Color color, required IconData icon, required String title, required String value, required String sub, required VoidCallback onTap}) {
    return AppCard(
      color: color.withOpacity(0.10),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: color, size: 22),
              const SizedBox(width: 6),
              Expanded(child: Text(title, style: TextStyle(color: color.withOpacity(0.9), fontWeight: FontWeight.w600, fontSize: 13))),
              Icon(Icons.chevron_left, size: 18, color: color.withOpacity(0.7)),
            ],
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(value, style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold, color: color)),
          ),
          Text(sub, style: TextStyle(fontSize: 12, color: color.withOpacity(0.75))),
        ],
      ),
    );
  }

  Widget _quickAccess(BuildContext context, IconData icon, Color color, String labelKey, Widget page) {
    return AppCard(
      padding: const EdgeInsets.symmetric(vertical: 10),
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => page)),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(color: color.withOpacity(0.12), borderRadius: BorderRadius.circular(12)),
            child: Icon(icon, color: color),
          ),
          const SizedBox(height: 6),
          Text(L10n.tr(labelKey), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
        ],
      ),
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
        color = kRoyal;
        title = '${L10n.tr('home_invoice_sale')} #${r.ref}';
        break;
      case 'purchase':
        icon = Icons.shopping_cart;
        color = kOrange;
        title = '${L10n.tr('home_invoice_purchase')} #${r.ref}';
        sign = '-';
        break;
      case 'sreturn':
        icon = Icons.assignment_return_outlined;
        color = kRed;
        title = '${L10n.tr('home_sreturn')} #${r.ref}';
        sign = '-';
        break;
      case 'preturn':
        icon = Icons.assignment_returned_outlined;
        color = kGreen;
        title = '${L10n.tr('home_preturn')} #${r.ref}';
        break;
      case 'income':
        icon = Icons.arrow_downward;
        color = kGreen;
        title = '${L10n.tr('home_income_ref')}: ${r.ref}';
        break;
      case 'expense':
        icon = Icons.arrow_upward;
        color = kRed;
        title = '${L10n.tr('home_expense_ref')}: ${r.ref}';
        sign = '-';
        break;
      case 'capital':
        icon = Icons.account_balance;
        color = kNavy;
        title = L10n.tr('home_capital_ref');
        break;
      case 'withdrawal':
        icon = Icons.output;
        color = kOrange;
        title = L10n.tr('home_withdrawal_ref');
        sign = '-';
        break;
      case 'pay_in':
        icon = Icons.call_received;
        color = kOrange;
        title = '${L10n.tr('home_pay_in')} ${r.ref}';
        break;
      default:
        icon = Icons.call_made;
        color = kRed;
        title = '${L10n.tr('home_pay_out')} ${r.ref}';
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
