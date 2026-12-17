import 'package:flutter/material.dart';

import '../core/l10n.dart';
import 'about_page.dart';
import 'accounting_page.dart';
import 'accounts_page.dart';
import 'backup_page.dart';
import 'customers_page.dart';
import 'home_page.dart';
import 'products_page.dart';
import 'reports_page.dart';
import 'returns_pages.dart';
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
    const ProductsPage(),
    const ReportsPage(),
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
            NavigationDestination(icon: const Icon(Icons.inventory_2_outlined), selectedIcon: const Icon(Icons.inventory_2), label: L10n.tr('nav_stock')),
            NavigationDestination(icon: const Icon(Icons.bar_chart_outlined), selectedIcon: const Icon(Icons.bar_chart), label: L10n.tr('nav_reports')),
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
    Widget tile(IconData icon, String titleKey, String subKey, Color color, Widget page) => SectionCard(
          icon: icon,
          color: color,
          title: L10n.tr(titleKey),
          sub: L10n.tr(subKey),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => page)),
        );
    return Scaffold(
      appBar: appBar(context, 'nav_more'),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          TSectionTitle('sec_parties'),
          tile(Icons.people_alt_outlined, 'more_cust_debts', 'more_cust_debts_sub', kRoyal, const CustomersPage()),
          const SizedBox(height: 8),
          tile(Icons.local_shipping_outlined, 'more_supp_debts', 'more_supp_debts_sub', kOrange, const SuppliersPage()),
          const SizedBox(height: 16),
          TSectionTitle('more_accounting'),
          tile(Icons.account_balance_wallet_outlined, 'more_accounts', 'more_accounts_sub', kGreen, const AccountsPage()),
          const SizedBox(height: 8),
          tile(Icons.menu_book_outlined, 'more_accounting', 'more_accounting_sub', kNavy, const AccountingPage()),
          const SizedBox(height: 16),
          TSectionTitle('home_sreturn'),
          tile(Icons.assignment_return_outlined, 'more_sreturns', 'more_sreturns_sub', kRed, const SalesReturnFormPage()),
          const SizedBox(height: 8),
          tile(Icons.assignment_returned_outlined, 'more_preturns', 'more_preturns_sub', kPurple, const PurchaseReturnFormPage()),
          const SizedBox(height: 16),
          TSectionTitle('more_settings'),
          tile(Icons.settings_backup_restore_outlined, 'more_backup', 'more_backup_sub', kRoyal, const BackupPage()),
          const SizedBox(height: 8),
          tile(Icons.settings_outlined, 'more_settings', 'more_settings_sub', Colors.grey, const SettingsPage()),
          const SizedBox(height: 8),
          tile(Icons.info_outline, 'more_about', 'more_about_sub', kNavy, const AboutPage()),
          // ملاحظة: «سلة المحذوفات» تُضاف هنا في المرحلة الثانية مع تنفيذ الحذف الناعم.
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}
