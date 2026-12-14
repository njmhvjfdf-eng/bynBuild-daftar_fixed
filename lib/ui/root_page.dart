import 'package:flutter/material.dart';
import '../core/l10n.dart';
import 'accounting_page.dart';
import 'accounts_page.dart';
import 'customers_page.dart';
import 'home_page.dart';
import 'products_page.dart';
import 'purchases_page.dart';
import 'reports_page.dart';
import 'sales_page.dart';
import 'settings_page.dart';
import 'suppliers_page.dart';
import 'widgets.dart';

class RootPage extends StatefulWidget {
  const RootPage({super.key});
  @override
  State<RootPage> createState() => _RootPageState();
}

class _RootPageState extends State<RootPage> {
  int _index = 0;

  late final List<Widget> _pages = [
    const HomePage(),
    const SalesPage(),
    const PurchasesPage(),
    const ProductsPage(),
    const MorePage(),
  ];

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _index == 0,
      onPopInvoked: (didPop) {
        if (!didPop) setState(() => _index = 0);
      },
      child: Scaffold(
        body: IndexedStack(index: _index, children: _pages),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _index,
          onDestinationSelected: (i) => setState(() => _index = i),
          destinations: [
            NavigationDestination(icon: const Icon(Icons.home_outlined), selectedIcon: const Icon(Icons.home), label: L10n.tr('nav_home')),
            NavigationDestination(icon: const Icon(Icons.receipt_long_outlined), selectedIcon: const Icon(Icons.receipt_long), label: L10n.tr('nav_sales')),
            NavigationDestination(icon: const Icon(Icons.shopping_cart_outlined), selectedIcon: const Icon(Icons.shopping_cart), label: L10n.tr('nav_purchases')),
            NavigationDestination(icon: const Icon(Icons.inventory_2_outlined), selectedIcon: const Icon(Icons.inventory_2), label: L10n.tr('nav_stock')),
            NavigationDestination(icon: const Icon(Icons.more_horiz), label: L10n.tr('nav_more')),
          ],
        ),
      ),
    );
  }
}

class MorePage extends StatelessWidget {
  const MorePage({super.key});

  @override
  Widget build(BuildContext context) {
    Widget tile(IconData icon, String titleKey, String subKey, Color color, Widget page) => AppCard(
          padding: EdgeInsets.zero,
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => page)),
          child: ListTile(
            leading: Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(color: color.withOpacity(0.12), borderRadius: BorderRadius.circular(12)),
              child: Icon(icon, color: color),
            ),
            title: Text(L10n.tr(titleKey), style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: Text(L10n.tr(subKey), maxLines: 2),
            trailing: Icon(Icons.chevron_left, color: Theme.of(context).hintColor),
          ),
        );
    return Scaffold(
      appBar: appBar(context, 'nav_more'),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          const SizedBox(height: 4),
          tile(Icons.people_alt_outlined, 'more_cust_debts', 'more_cust_debts_sub', kRoyal, const CustomersPage()),
          const SizedBox(height: 8),
          tile(Icons.local_shipping_outlined, 'more_supp_debts', 'more_supp_debts_sub', kOrange, const SuppliersPage()),
          const SizedBox(height: 8),
          tile(Icons.account_balance_wallet_outlined, 'more_accounts', 'more_accounts_sub', kGreen, const AccountsPage()),
          const SizedBox(height: 8),
          tile(Icons.menu_book_outlined, 'more_accounting', 'more_accounting_sub', kNavy, const AccountingPage()),
          const SizedBox(height: 8),
          tile(Icons.bar_chart_outlined, 'more_reports', 'more_reports_sub', kRed, const ReportsPage()),
          const SizedBox(height: 8),
          tile(Icons.settings_outlined, 'more_settings', 'more_settings_sub', Colors.grey, const SettingsPage()),
        ],
      ),
    );
  }
}
