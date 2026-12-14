import 'package:flutter/material.dart';
import '../core/format.dart';
import '../core/l10n.dart';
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
      appBar: appBar(
        context,
        'acct_title',
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(48),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
            child: SegmentedButton<int>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(value: 0, label: Text(L10n.tr('acct_guide')), icon: const Icon(Icons.account_tree_outlined)),
                ButtonSegment(value: 1, label: Text(L10n.tr('acct_journal')), icon: const Icon(Icons.book_outlined)),
                ButtonSegment(value: 2, label: Text(L10n.tr('acct_ledger')), icon: const Icon(Icons.menu_book_outlined)),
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

const List<String> kAccountTypes = ['asset', 'liability', 'equity', 'revenue', 'expense'];

const Map<String, Color> kAccountTypeColors = {
  'asset': kNavy,
  'liability': kRed,
  'equity': kOrange,
  'revenue': kGreen,
  'expense': kRed,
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
            AppCard(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  for (final type in kAccountTypes)
                    Column(
                      children: [
                        Text(L10n.accType(type), style: Theme.of(context).textTheme.labelMedium),
                        const SizedBox(height: 4),
                        Text('${groups[type]?.length ?? 0}', style: TextStyle(color: kAccountTypeColors[type], fontWeight: FontWeight.bold)),
                      ],
                    ),
                ],
              ),
            ),
            for (final type in kAccountTypes) ...[
              SectionTitle(L10n.accType(type)),
              AppCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    for (final a in groups[type] ?? [])
                      Builder(builder: (context) {
                        final b = bal[a.id];
                        final balance = b == null ? 0 : (type == 'asset' || type == 'expense') ? b.debit - b.credit : b.credit - b.debit;
                        return ListTile(
                          dense: true,
                          leading: Text(a.code, style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
                          title: Text(L10n.trv(a.name)),
                          subtitle: a.parentId != null ? Text(L10n.tr('acc_sub_account')) : null,
                          trailing: Text(
                            balance == 0 ? L10n.tr('none') : Fmt.money(balance),
                            style: TextStyle(fontWeight: FontWeight.bold, color: balance == 0 ? null : kAccountTypeColors[type]),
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
        SearchField(hintKey: 'acct_journal_search', onChanged: (v) => setState(() => _q = v)),
        Expanded(
          child: Loader<List<JournalEntry>>(
            depKey: _q,
            load: () => Repo.instance.journal(q: _q),
            builder: (context, list) {
              if (list.isEmpty) {
                return EmptyState(icon: Icons.book_outlined, text: L10n.tr('acct_journal_empty'));
              }
              return ListView(
                padding: const EdgeInsets.all(12),
                children: [
                  for (final e in list)
                    AppCard(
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
                              Expanded(child: Text('${L10n.tr('acct_entry')} #${e.number} • ${e.date}', style: const TextStyle(fontWeight: FontWeight.bold))),
                              Text(L10n.trv(e.description), style: Theme.of(context).textTheme.bodySmall),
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
                                      child: Text(L10n.trv(l.accountName), style: const TextStyle(fontSize: 13)),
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
                              Text(L10n.tr('acct_total'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                              Text('${Fmt.money(e.totalDebit)} / ${Fmt.money(e.totalCredit)}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                            ],
                          ),
                        ],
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
                decoration: InputDecoration(labelText: L10n.tr('acct_choose_account'), isDense: true),
                items: [for (final a in accounts) DropdownMenuItem(value: a.id, child: Text('${a.code} - ${L10n.trv(a.name)}'))],
                onChanged: (v) => setState(() => _accountId = v),
              ),
            ),
            Expanded(
              child: _accountId == null
                  ? EmptyState(icon: Icons.menu_book_outlined, text: L10n.tr('acct_ledger_hint'))
                  : Loader<List<(JournalEntry, JournalLine)>>(
                      depKey: _accountId,
                      load: () => Repo.instance.accountLedger(_accountId!),
                      builder: (context, list) {
                        if (list.isEmpty) {
                          return EmptyState(icon: Icons.menu_book_outlined, text: L10n.tr('acct_no_movements'));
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
                            AppCard(
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.spaceAround,
                                children: [
                                  Column(children: [Text(L10n.tr('acct_current_balance'), style: Theme.of(context).textTheme.labelMedium), const SizedBox(height: 4), Text(Fmt.money(running), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16))]),
                                  Column(children: [Text(L10n.tr('acct_move_count'), style: Theme.of(context).textTheme.labelMedium), const SizedBox(height: 4), Text('${list.length}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16))]),
                                ],
                              ),
                            ),
                            for (final r in rows.reversed)
                              Padding(
                                padding: const EdgeInsets.only(top: 8),
                                child: AppCard(
                                  padding: EdgeInsets.zero,
                                  child: ListTile(
                                    dense: true,
                                    title: Text(L10n.trv(r.$1.description), maxLines: 1, overflow: TextOverflow.ellipsis),
                                    subtitle: Text('${r.$1.date} • ${L10n.tr('acct_entry')} #${r.$1.number}${(r.$2.memo ?? '').isEmpty ? '' : ' • ${L10n.trv(r.$2.memo)}'}'),
                                    trailing: Column(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      crossAxisAlignment: CrossAxisAlignment.end,
                                      children: [
                                        Text(
                                          '${r.$2.debit > 0 ? '+' : ''}${Fmt.money(r.$2.debit - r.$2.credit, symbol: false)}',
                                          style: TextStyle(fontWeight: FontWeight.bold, color: r.$2.debit > 0 ? kGreen : kRed, fontSize: 13),
                                        ),
                                        Text('${L10n.tr('acct_balance')}: ${Fmt.money(r.$3, symbol: false)}', style: Theme.of(context).textTheme.labelSmall),
                                      ],
                                    ),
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
