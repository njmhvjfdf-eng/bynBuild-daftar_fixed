import 'package:flutter/material.dart';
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
          destinations: const [
            NavigationDestination(icon: Icon(Icons.dashboard_outlined), selectedIcon: Icon(Icons.dashboard), label: 'الرئيسية'),
            NavigationDestination(icon: Icon(Icons.receipt_long_outlined), selectedIcon: Icon(Icons.receipt_long), label: 'المبيعات'),
            NavigationDestination(icon: Icon(Icons.shopping_cart_outlined), selectedIcon: Icon(Icons.shopping_cart), label: 'المشتريات'),
            NavigationDestination(icon: Icon(Icons.inventory_2_outlined), selectedIcon: Icon(Icons.inventory_2), label: 'المخزون'),
            NavigationDestination(icon: Icon(Icons.more_horiz), label: 'المزيد'),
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
    Widget tile(IconData icon, String title, String sub, Widget page) => Card(
          child: ListTile(
            leading: Icon(icon, color: Theme.of(context).colorScheme.secondary),
            title: Text(title),
            subtitle: Text(sub),
            trailing: const Icon(Icons.chevron_left),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => page)),
          ),
        );
    return Scaffold(
      appBar: AppBar(title: const Text('المزيد')),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          tile(Icons.people_alt_outlined, 'العملاء والديون', 'إدارة العملاء والدفعات والأرصدة', const CustomersPage()),
          tile(Icons.local_shipping_outlined, 'الموردون والديون', 'إدارة الموردين وتسديد ديونهم', const SuppliersPage()),
          tile(Icons.account_balance_wallet_outlined, 'الحسابات', 'إيرادات ومصروفات ورأس المال والمسحوبات', const AccountsPage()),
          tile(Icons.menu_book_outlined, 'المحاسبة', 'دليل الحسابات، اليومية، الأستاذ، ميزان المراجعة', const AccountingPage()),
          tile(Icons.bar_chart_outlined, 'التقارير', 'القوائم المالية والمبيعات والمخزون والديون', const ReportsPage()),
          tile(Icons.settings_outlined, 'الإعدادات', 'العملة والمظهر والقفل والنسخ الاحتياطي', const SettingsPage()),
        ],
      ),
    );
  }
}
