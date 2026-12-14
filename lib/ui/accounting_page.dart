import 'package:flutter/material.dart';
import '../core/format.dart';
import '../data/models.dart';
import '../data/repo.dart';
import 'widgets.dart';

class AccountingPage extends StatefulWidget {
  const AccountingPage({super.key});
  @override
  State<AccountingPage> createState() => _AccountingPageState();
}

class _AccountingPageState extends State<AccountingPage> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('المحاسبة'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(48),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
            child: SegmentedButton<int>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: 0, label: Text('دليل الحسابات'), icon: Icon(Icons.account_tree_outlined)),
                ButtonSegment(value: 1, label: Text('دفتر اليومية'), icon: Icon(Icons.book_outlined)),
                ButtonSegment(value: 2, label: Text('دفتر الأستاذ'), icon: Icon(Icons.menu_book_outlined)),
              ],
              selected: {_tab},
              onSelectionChanged: (v) => setState(() => _tab = v.first),
            ),
          ),
        ),
      ),
      body: switch (_tab) {
        0 => const _AccountsTab(),
        1 => const _JournalTab(),
        _ => const _LedgerTab(),
      },
    );
  }
}

// ─────────────────────────── دليل الحسابات ───────────────────────────

const Map<String, (String, Color)> kAccountTypeMeta = {
  'asset': ('أصول', kNavy),
  'liability': ('التزامات', kRed),
  'equity': ('حقوق ملكية', kOrange),
  'revenue': ('إيرادات', kGreen),
  'expense': ('مصروفات', kRed),
};

class _AccountsTab extends StatelessWidget {
  const _AccountsTab();

  @override
  Widget build(BuildContext context) {
    return Loader<(List<Account>, List<TrialRow>)>(
      load: () async => (await Repo.instance.accounts(), await Repo.instance.trialBalance()),
      builder: (context, data) {
        final accounts = data.$1;
        final bal = {for (final t in data.$2) t.account.id: t};
        final groups = <String, List<Account>>{};
        for (final a in accounts) {
          groups.putIfAbsent(a.type, () => []).add(a);
        }
        return ListView(
          padding: const EdgeInsets.all(12),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    for (final e in kAccountTypeMeta.entries)
                      Column(
                        children: [
                          Text(e.value.$1, style: Theme.of(context).textTheme.labelMedium),
                          const SizedBox(height: 4),
                          Text('${groups[e.key]?.length ?? 0}', style: TextStyle(color: e.value.$2, fontWeight: FontWeight.bold)),
                        ],
                      ),
                  ],
                ),
              ),
            ),
            for (final e in kAccountTypeMeta.entries) ...[
              SectionTitle(e.value.$1),
              Card(
                child: Column(
                  children: [
                    for (final a in groups[e.key] ?? [])
                      Builder(builder: (context) {
                        final b = bal[a.id];
                        final balance = b == null ? 0 : (e.key == 'asset' || e.key == 'expense') ? b.debit - b.credit : b.credit - b.debit;
                        return ListTile(
                          dense: true,
                          leading: Text(a.code, style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
                          title: Text(a.name),
                          subtitle: a.parentId != null ? const Text('حساب فرعي') : null,
                          trailing: Text(
                            balance == 0 ? '—' : Fmt.money(balance),
                            style: TextStyle(fontWeight: FontWeight.bold, color: balance == 0 ? null : e.value.$2),
                          ),
                        );
                      }),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 24),
          ],
        );
      },
    );
  }
}

// ─────────────────────────── دفتر اليومية ───────────────────────────

class _JournalTab extends StatefulWidget {
  const _JournalTab();
  @override
  State<_JournalTab> createState() => _JournalTabState();
}

class _JournalTabState extends State<_JournalTab> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: TextField(
            decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'بحث في وصف القيد', isDense: true),
            onChanged: (v) => setState(() => _q = v),
          ),
        ),
        Expanded(
          child: Loader<List<JournalEntry>>(
            depKey: _q,
            load: () => Repo.instance.journal(q: _q),
            builder: (context, list) {
              if (list.isEmpty) {
                return const EmptyState(icon: Icons.book_outlined, text: 'لا توجد قيود بعد.\nكل عملية بيع أو شراء أو دفع تُنشئ قيداً تلقائياً.');
              }
              return ListView(
                padding: const EdgeInsets.all(12),
                children: [
                  for (final e in list)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                CircleAvatar(
                                  radius: 14,
                                  backgroundColor: (e.balanced ? kGreen : kRed).withOpacity(0.14),
                                  child: Icon(e.balanced ? Icons.check : Icons.error_outline, size: 16, color: e.balanced ? kGreen : kRed),
                                ),
                                const SizedBox(width: 8),
                                Expanded(child: Text('قيد #${e.number} • ${e.date}', style: const TextStyle(fontWeight: FontWeight.bold))),
                                Text(e.description, style: Theme.of(context).textTheme.bodySmall),
                              ],
                            ),
                            const SizedBox(height: 8),
                            for (final l in e.lines)
                              Padding(
                                padding: const EdgeInsets.symmetric(vertical: 2),
                                child: Row(
                                  children: [
                                    Expanded(
                                      flex: 3,
                                      child: Padding(
                                        padding: EdgeInsetsDirectional.only(start: l.debit > 0 ? 0 : 20),
                                        child: Text(l.accountName, style: const TextStyle(fontSize: 13)),
                                      ),
                                    ),
                                    Expanded(flex: 2, child: Text(l.debit > 0 ? Fmt.money(l.debit) : '', textAlign: TextAlign.end, style: const TextStyle(fontSize: 13))),
                                    Expanded(flex: 2, child: Text(l.credit > 0 ? Fmt.money(l.credit) : '', textAlign: TextAlign.end, style: const TextStyle(fontSize: 13))),
                                  ],
                                ),
                              ),
                            const Divider(),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text('الإجمالي', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                                Text('${Fmt.money(e.totalDebit)} / ${Fmt.money(e.totalCredit)}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  const SizedBox(height: 24),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────── دفتر الأستاذ ───────────────────────────

class _LedgerTab extends StatefulWidget {
  const _LedgerTab();
  @override
  State<_LedgerTab> createState() => _LedgerTabState();
}

class _LedgerTabState extends State<_LedgerTab> {
  int? _accountId;

  @override
  Widget build(BuildContext context) {
    return Loader<List<Account>>(
      load: () => Repo.instance.accounts(),
      builder: (context, accounts) {
        final naturalCredit = (String t) => t == 'revenue' || t == 'liability' || t == 'equity';
        final selected = accounts.where((a) => a.id == _accountId).firstOrNull;
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: DropdownButtonFormField<int>(
                value: selected?.id,
                decoration: const InputDecoration(labelText: 'اختر الحساب', isDense: true),
                items: [for (final a in accounts) DropdownMenuItem(value: a.id, child: Text('${a.code} - ${a.name}'))],
                onChanged: (v) => setState(() => _accountId = v),
              ),
            ),
            Expanded(
              child: _accountId == null
                  ? const EmptyState(icon: Icons.menu_book_outlined, text: 'اختر حساباً لعرض حركاته ورصيده الجاري')
                  : Loader<List<(JournalEntry, JournalLine)>>(
                      depKey: _accountId,
                      load: () => Repo.instance.accountLedger(_accountId!),
                      builder: (context, list) {
                        if (list.isEmpty) {
                          return const EmptyState(icon: Icons.menu_book_outlined, text: 'لا توجد حركات على هذا الحساب');
                        }
                        var running = 0;
                        final rows = <(JournalEntry, JournalLine, int)>[];
                        for (final item in list) {
                          final signed = naturalCredit(selected!.type) ? item.$2.credit - item.$2.debit : item.$2.debit - item.$2.credit;
                          running += signed;
                          rows.add((item.$1, item.$2, running));
                        }
                        return ListView(
                          padding: const EdgeInsets.all(12),
                          children: [
                            Card(
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                                  children: [
                                    Column(children: [Text('الرصيد الحالي', style: Theme.of(context).textTheme.labelMedium), const SizedBox(height: 4), Text(Fmt.money(running), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16))]),
                                    Column(children: [Text('عدد الحركات', style: Theme.of(context).textTheme.labelMedium), const SizedBox(height: 4), Text('${list.length}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16))]),
                                  ],
                                ),
                              ),
                            ),
                            for (final r in rows.reversed)
                              Card(
                                child: ListTile(
                                  dense: true,
                                  title: Text(r.$1.description, maxLines: 1, overflow: TextOverflow.ellipsis),
                                  subtitle: Text('${r.$1.date} • قيد #${r.$1.number}${(r.$2.memo ?? '').isEmpty ? '' : ' • ${r.$2.memo}'}'),
                                  trailing: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Text(
                                        '${r.$2.debit > 0 ? '+' : ''}${Fmt.money(r.$2.debit - r.$2.credit, symbol: false)}',
                                        style: TextStyle(fontWeight: FontWeight.bold, color: r.$2.debit > 0 ? kGreen : kRed, fontSize: 13),
                                      ),
                                      Text('الرصيد: ${Fmt.money(r.$3, symbol: false)}', style: Theme.of(context).textTheme.labelSmall),
                                    ],
                                  ),
                                ),
                              ),
                            const SizedBox(height: 24),
                          ],
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }
}
