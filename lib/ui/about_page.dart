import 'package:flutter/material.dart';

import '../core/l10n.dart';
import 'widgets.dart';

class AboutPage extends StatelessWidget {
  const AboutPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: appBar(context, 'more_about'),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const SizedBox(height: 24),
          const Center(child: DaftarMark(size: 84, radius: 22)),
          const SizedBox(height: 16),
          Center(
            child: Text(
              'Daftar | ${L10n.tr('app_name')}',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
            ),
          ),
          const SizedBox(height: 4),
          Center(
            child: Text(
              '${L10n.tr('set_version')} 2.1.0',
              style: TextStyle(color: Theme.of(context).hintColor),
            ),
          ),
          const SizedBox(height: 20),
          AppCard(
            child: Text(L10n.tr('about_desc'), style: const TextStyle(height: 1.6)),
          ),
          const SizedBox(height: 12),
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.wifi_off_outlined),
                  title: Text(L10n.tr('set_about_sub')),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.balance_outlined),
                  title: Text(L10n.tr('more_accounting_sub')),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.translate),
                  title: Text(L10n.tr('set_language_sub')),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
