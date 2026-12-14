import '../core/format.dart';
import '../core/l10n.dart';
import 'analytics.dart';
import 'db.dart';
import 'journal.dart';
import 'models.dart';
import 'repo.dart';

class ReportData {
  final String title;
  final String period;
  final List<List<String>> summary; // [label, value]
  final List<String> headers;
  final List<List<String>> rows;
  final List<ChartPoint> chart;
  final List<String> legend;
  final bool highlightTotalRow; // تمييز آخر صف (صافي/إجمالي)
  ReportData({
    required this.title,
    required this.period,
    required this.summary,
    required this.headers,
    required this.rows,
    this.chart = const [],
    this.legend = const [],
    this.highlightTotalRow = false,
  });
}

/// رصيد حساب (دائن - مدين أو العكس حسب النوع) من القيود حتى تاريخ ما.
class _AccBal {
  final Account account;
  final int balance; // موجب = رصيد طبيعي (دائن للإيرادات/الحقوق/الالتزامات، مدين للأصول/المصروفات)
  _AccBal(this.account, this.balance);
}

class Reports {
  static Map<String, String> get kinds => {
        'pnl': L10n.tr('rep_t_pnl'),
        'balance': L10n.tr('rep_t_balance'),
        'trial': L10n.tr('rep_t_trial'),
        'cashflow': L10n.tr('rep_t_cashflow'),
        'daily': L10n.tr('rep_t_sales_daily'),
        'monthly': L10n.tr('rep_t_sales_monthly'),
        'purchases': L10n.tr('rep_t_purchases'),
        'cash': L10n.tr('rep_t_cash'),
        'capital': L10n.tr('rep_t_capital'),
        'inventory': L10n.tr('rep_t_inventory'),
        'debts': L10n.tr('rep_t_debts'),
        'sdebts': L10n.tr('rep_t_sdebts'),
      };

  static bool usesPeriod(String kind) => kind != 'inventory' && kind != 'debts' && kind != 'sdebts';

  static Future<ReportData> build(String kind, DateTime? from, DateTime? to) async {
    final f = from == null ? null : Fmt.date(from);
    final t = to == null ? null : Fmt.date(to);
    final period = !usesPeriod(kind)
        ? L10n.tr('rep_period_current')
        : (f == null && t == null
            ? L10n.tr('rep_period_all')
            : L10n.tr('rep_period_from_to').replaceAll('{f}', f ?? '...').replaceAll('{t}', t ?? '...'));
    switch (kind) {
      case 'pnl':
        return _pnl(f, t, period);
      case 'balance':
        return _balanceSheet(f, t, period);
      case 'trial':
        return _trial(f, t, period);
      case 'cashflow':
        return _cashFlow(f, t, period);
      case 'daily':
        return _sales(f, t, period, false);
      case 'monthly':
        return _sales(f, t, period, true);
      case 'purchases':
        return _purchases(f, t, period);
      case 'cash':
        return _cash(from, to, f, t, period);
      case 'capital':
        return _capital(f, t, period);
      case 'inventory':
        return _inventory(period);
      case 'debts':
        return _debts(period);
      case 'sdebts':
        return _sdebts(period);
    }
    throw AppException(L10n.tr('rep_unknown_kind'));
  }

  /// أرصدة الحسابات من القيود حتى تاريخ معين، مقيدة بنوع الحساب.
  static Future<List<_AccBal>> _balances({String? from, String? to}) async {
    final db = await AppDb.get();
    final where = <String>[];
    final args = <Object?>[];
    if (from != null) {
      where.add('e.date >= ?');
      args.add(from);
    }
    if (to != null) {
      where.add('e.date <= ?');
      args.add(to);
    }
    final r = await db.rawQuery(
      'SELECT a.id, a.code, a.name, a.type, a.parent_id, a.system, '
      'COALESCE(SUM(l.debit), 0) AS d, COALESCE(SUM(l.credit), 0) AS c '
      'FROM journal_lines l JOIN journal_entries e ON e.id = l.entry_id JOIN accounts a ON a.id = l.account_id '
      '${where.isEmpty ? '' : 'WHERE ${where.join(' AND ')}'} GROUP BY a.id ORDER BY a.code',
      args,
    );
    final out = <_AccBal>[];
    for (final m in r) {
      final acc = Account.fromMap(m);
      final naturalCredit = acc.type == 'revenue' || acc.type == 'liability' || acc.type == 'equity';
      final bal = naturalCredit ? asInt(m['c']) - asInt(m['d']) : asInt(m['d']) - asInt(m['c']);
      if (bal != 0) out.add(_AccBal(acc, bal));
    }
    return out;
  }

  static Future<ReportData> _pnl(String? f, String? t, String period) async {
    final bal = await _balances(from: f, to: t);
    final revenue = bal.where((b) => b.account.type == 'revenue').toList();
    final expense = bal.where((b) => b.account.type == 'expense').toList();
    final totalRev = revenue.fold<int>(0, (a, b) => a + b.balance);
    final totalExp = expense.fold<int>(0, (a, b) => a + b.balance);
    final net = totalRev - totalExp;
    final rows = <List<String>>[
      ['الإيرادات', ''],
      for (final b in revenue) ['     ${b.account.name}', Fmt.money(b.balance)],
      ['إجمالي الإيرادات', Fmt.money(totalRev)],
      ['المصروفات', ''],
      for (final b in expense) ['     ${b.account.name}', Fmt.money(b.balance)],
      ['إجمالي المصروفات', Fmt.money(totalExp)],
      [net >= 0 ? 'صافي الربح' : 'صافي الخسارة', Fmt.money(net)],
    ];
    return ReportData(
      title: L10n.tr('rep_t_pnl'),
      period: period,
      summary: [
        [L10n.tr('rep_s_total_income'), Fmt.money(totalRev)],
        [L10n.tr('rep_s_total_expenses'), Fmt.money(totalExp)],
        [L10n.tr(net >= 0 ? 'rep_s_net_profit' : 'rep_s_net_loss'), Fmt.money(net)],
      ],
      headers: [L10n.tr('rep_h_item'), L10n.tr('rep_h_amount')],
      rows: rows,
      highlightTotalRow: true,
      chart: [
        for (final b in [...revenue, ...expense])
          ChartPoint(b.account.name.length > 10 ? '${b.account.name.substring(0, 10)}…' : b.account.name, [b.balance.abs() / 1.0]),
      ],
    );
  }

  static Future<ReportData> _balanceSheet(String? f, String? t, String period) async {
    // المركز المالي يُحسب تراكمياً حتى نهاية الفترة
    final bal = await _balances(to: t);
    int sum(String type) => bal.where((b) => b.account.type == type).fold(0, (a, b) => a + b.balance);
    final assets = bal.where((b) => b.account.type == 'asset').toList();
    final liabs = bal.where((b) => b.account.type == 'liability').toList();
    final equityAccs = bal.where((b) => b.account.type == 'equity').toList();
    final netIncome = sum('revenue') - sum('expense');
    final totalAssets = sum('asset');
    final totalLiabs = sum('liability');
    final totalEquity = sum('equity') + netIncome;
    final rows = <List<String>>[
      ['الأصول', ''],
      for (final b in assets) ['     ${b.account.name}', Fmt.money(b.balance)],
      ['إجمالي الأصول', Fmt.money(totalAssets)],
      ['الالتزامات', ''],
      for (final b in liabs) ['     ${b.account.name}', Fmt.money(b.balance)],
      ['إجمالي الالتزامات', Fmt.money(totalLiabs)],
      ['حقوق الملكية', ''],
      for (final b in equityAccs) ['     ${b.account.name}', Fmt.money(b.balance)],
      ['     ${L10n.tr('rep_s_retained')}', Fmt.money(netIncome)],
      [L10n.tr('rep_s_total_equity'), Fmt.money(totalEquity)],
      [L10n.tr('rep_s_liab_equity'), Fmt.money(totalLiabs + totalEquity)],
    ];
    return ReportData(
      title: L10n.tr('rep_t_balance'),
      period: period,
      summary: [
        [L10n.tr('rep_s_total_assets'), Fmt.money(totalAssets)],
        [L10n.tr('rep_s_total_liabilities'), Fmt.money(totalLiabs)],
        [L10n.tr('rep_s_total_equity'), Fmt.money(totalEquity)],
        [L10n.tr('rep_s_balance_zero'), Fmt.money(totalAssets - totalLiabs - totalEquity)],
      ],
      headers: [L10n.tr('rep_h_item'), L10n.tr('rep_h_amount')],
      rows: rows,
      highlightTotalRow: true,
    );
  }

  static Future<ReportData> _trial(String? f, String? t, String period) async {
    final rows = await Repo.instance.trialBalance(to: t);
    var td = 0, tc = 0;
    for (final r in rows) {
      td += r.debit;
      tc += r.credit;
    }
    return ReportData(
      title: L10n.tr('rep_t_trial'),
      period: period,
      summary: [
        [L10n.tr('rep_s_accounts_count'), '${rows.length}'],
        [L10n.tr('rep_s_total_debits'), Fmt.money(td)],
        [L10n.tr('rep_s_total_credits'), Fmt.money(tc)],
        [L10n.tr('rep_s_diff'), Fmt.money(td - tc)],
      ],
      headers: [L10n.tr('rep_h_code'), L10n.tr('rep_h_account'), L10n.tr('rep_h_debit'), L10n.tr('rep_h_credit')],
      rows: [
        for (final r in rows)
          [r.account.code, r.account.name, r.debit > 0 ? Fmt.money(r.debit) : '', r.credit > 0 ? Fmt.money(r.credit) : ''],
      ],
      highlightTotalRow: false,
    );
  }

  static Future<ReportData> _cashFlow(String? f, String? t, String period) async {
    final db = await AppDb.get();
    final start = f == null ? null : _prevDay(f);
    final endBal = await _cashAt(t);
    final startBal = start == null ? 0 : await _cashAt(start);
    // حركات النقدية في الفترة مجمعة حسب الطرف الآخر
    final r = await db.rawQuery(
      "SELECT a.type AS ttype, a.name AS aname, "
      "COALESCE(SUM(CASE WHEN l.debit > 0 THEN l.debit END), 0) AS inn, "
      "COALESCE(SUM(CASE WHEN l.credit > 0 THEN l.credit END), 0) AS outt "
      "FROM journal_lines l JOIN journal_entries e ON e.id = l.entry_id JOIN accounts a ON a.id = l.account_id "
      "WHERE l.account_id = (SELECT id FROM accounts WHERE code = '${Acc.cash}') "
      "${f == null ? '' : 'AND e.date >= ?'} ${t == null ? '' : 'AND e.date <= ?'} "
      "GROUP BY a.id ORDER BY a.code",
      [if (f != null) f, if (t != null) t],
    );
    var totalIn = 0, totalOut = 0;
    final rows = <List<String>>[];
    for (final m in r) {
      final inn = asInt(m['inn']);
      final out = asInt(m['outt']);
      if (inn == 0 && out == 0) continue;
      totalIn += inn;
      totalOut += out;
      rows.add([m['aname'] as String, Fmt.money(inn), Fmt.money(out), Fmt.money(inn - out)]);
    }
    return ReportData(
      title: L10n.tr('rep_t_cashflow'),
      period: period,
      summary: [
        [L10n.tr('rep_s_cash_start'), Fmt.money(startBal)],
        [L10n.tr('rep_s_total_in'), Fmt.money(totalIn)],
        [L10n.tr('rep_s_total_out'), Fmt.money(totalOut)],
        [L10n.tr('rep_s_cash_end'), Fmt.money(endBal)],
      ],
      headers: [L10n.tr('rep_h_counter'), L10n.tr('rep_h_in'), L10n.tr('rep_h_out'), L10n.tr('rep_h_net')],
      rows: rows,
      highlightTotalRow: false,
    );
  }

  static String _prevDay(String date) {
    final d = DateTime.tryParse(date);
    if (d == null) return date;
    return Fmt.date(d.subtract(const Duration(days: 1)));
  }

  static Future<int> _cashAt(String? to) async {
    final db = await AppDb.get();
    final r = await db.rawQuery(
      "SELECT COALESCE(SUM(l.debit - l.credit), 0) AS t FROM journal_lines l JOIN journal_entries e ON e.id = l.entry_id "
      "WHERE l.account_id = (SELECT id FROM accounts WHERE code = '${Acc.cash}') ${to == null ? '' : 'AND e.date <= ?'}",
      to == null ? null : [to],
    );
    return asInt(r.first['t']);
  }

  static Future<ReportData> _sales(String? f, String? t, String period, bool monthly) async {
    final rows = await Analytics.salesGrouped(from: f, to: t, monthly: monthly);
    final sales = rows.fold<int>(0, (a, r) => a + r.sales);
    final cogs = rows.fold<int>(0, (a, r) => a + r.cogs);
    final count = rows.fold<int>(0, (a, r) => a + r.count);
    return ReportData(
      title: L10n.tr(monthly ? 'rep_t_sales_monthly' : 'rep_t_sales_daily'),
      period: period,
      summary: [
        [L10n.tr('rep_s_invoices_count'), '$count'],
        [L10n.tr('rep_s_total_sales'), Fmt.money(sales)],
        [L10n.tr('rep_s_cogs'), Fmt.money(cogs)],
        [L10n.tr('rep_s_gross_profit'), Fmt.money(sales - cogs)],
      ],
      headers: [
        L10n.tr(monthly ? 'rep_h_month' : 'rep_h_date'),
        L10n.tr('rep_h_invoices'),
        L10n.tr('rep_h_sales'),
        L10n.tr('rep_h_cost'),
        L10n.tr('rep_h_profit'),
      ],
      rows: [for (final r in rows) [r.key, '${r.count}', Fmt.money(r.sales), Fmt.money(r.cogs), Fmt.money(r.profit)]],
      legend: ['المبيعات', 'الربح'],
      chart: [
        for (final r in rows)
          ChartPoint(monthly ? r.key : r.key.substring(5), [r.sales / 1.0, r.profit / 1.0]),
      ],
    );
  }

  static Future<ReportData> _purchases(String? f, String? t, String period) async {
    final list = await Repo.instance.purchases(from: f, to: t);
    final active = list.where((p) => !p.cancelled).toList();
    final total = active.fold<int>(0, (a, p) => a + p.total);
    final paid = active.fold<int>(0, (a, p) => a + p.paidTotal);
    return ReportData(
      title: L10n.tr('rep_t_purchases'),
      period: period,
      summary: [
        [L10n.tr('rep_s_purchase_invoices'), '${active.length}'],
        [L10n.tr('rep_s_total_purchases'), Fmt.money(total)],
        [L10n.tr('rep_s_settled'), Fmt.money(paid)],
        [L10n.tr('rep_s_remaining_suppliers'), Fmt.money(total - paid)],
      ],
      headers: [
        L10n.tr('rep_h_number'),
        L10n.tr('rep_h_date'),
        L10n.tr('rep_h_supplier'),
        L10n.tr('rep_h_total'),
        L10n.tr('rep_h_paid'),
        L10n.tr('rep_h_remaining'),
        L10n.tr('rep_h_status'),
      ],
      rows: [
        for (final p in active)
          [
            '#${p.number}',
            p.date,
            p.supplierName ?? '-',
            Fmt.money(p.total),
            Fmt.money(p.paidTotal),
            Fmt.money(p.remaining),
            p.statusLabel,
          ],
      ],
      legend: ['المشتريات'],
      chart: [
        for (final p in active.take(12)) ChartPoint('#${p.number}', [p.total / 1.0]),
      ],
    );
  }

  static Future<ReportData> _cash(DateTime? from, DateTime? to, String? f, String? t, String period) async {
    final cats = await Analytics.categoryTotals(from: f, to: t);
    final income = cats.where((c) => c.type == 'income').fold<int>(0, (a, c) => a + c.total);
    final expense = cats.where((c) => c.type == 'expense').fold<int>(0, (a, c) => a + c.total);
    final daily = from != null && to != null && to.difference(from).inDays <= 45;
    // مخطط الإيرادات مقابل المصروفات اليدوية فقط (بدون المبيعات) لتجنب الاحتساب المزدوج
    final byKey = <String, List<int>>{};
    final txns = await Repo.instance.txns(from: f, to: t);
    for (final x in txns) {
      if (x.type != 'income' && x.type != 'expense') continue; // رأس المال والمسحوبات ليست تشغيلية
      final k = daily ? x.date : x.date.substring(0, 7);
      final slot = byKey.putIfAbsent(k, () => [0, 0]);
      if (x.type == 'income') {
        slot[0] += x.amount;
      } else if (x.type == 'expense') {
        slot[1] += x.amount;
      }
    }
    final keys = byKey.keys.toList()..sort();
    return ReportData(
      title: L10n.tr('rep_t_cash'),
      period: period,
      summary: [
        [L10n.tr('rep_s_total_income'), Fmt.money(income)],
        [L10n.tr('rep_s_total_expenses'), Fmt.money(expense)],
        [L10n.tr('rep_s_diff'), Fmt.money(income - expense)],
      ],
      headers: [
        L10n.tr('rep_h_type'),
        L10n.tr('rep_h_category'),
        L10n.tr('rep_h_count'),
        L10n.tr('rep_h_sum'),
      ],
      rows: [for (final c in cats) [c.type == 'income' ? 'إيراد' : 'مصروف', c.category, '${c.count}', Fmt.money(c.total)]],
      legend: ['الإيرادات', 'المصروفات'],
      chart: [
        for (final k in keys) ChartPoint(daily ? k.substring(5) : k, [byKey[k]![0] / 1.0, byKey[k]![1] / 1.0]),
      ],
    );
  }

  static Future<ReportData> _capital(String? f, String? t, String period) async {
    final s = await Analytics.stats(from: f, to: t);
    final all = await Repo.instance.txns(from: f, to: t);
    final rows = [
      for (final x in all.where((x) => x.type == 'capital' || x.type == 'withdrawal'))
        [x.date, x.type == 'capital' ? 'رأس مال مضاف' : 'مسحوبات المالك', Fmt.money(x.amount), x.description ?? ''],
    ];
    return ReportData(
      title: L10n.tr('rep_t_capital'),
      period: period,
      summary: [
        [L10n.tr('rep_s_capital_added'), Fmt.money(s.capital)],
        [L10n.tr('rep_s_withdrawals'), Fmt.money(s.withdrawals)],
        [L10n.tr('rep_s_net_capital'), Fmt.money(s.capital - s.withdrawals)],
      ],
      headers: [
        L10n.tr('rep_h_date'),
        L10n.tr('rep_h_type'),
        L10n.tr('rep_h_amount'),
        L10n.tr('rep_h_desc'),
      ],
      rows: rows,
    );
  }

  static Future<ReportData> _inventory(String period) async {
    final list = await Repo.instance.products();
    var cost = 0;
    var sale = 0;
    for (final p in list) {
      cost += (p.qty * p.cost).round();
      sale += (p.qty * p.price).round();
    }
    final top = [...list]..sort((a, b) => (b.qty * b.cost).compareTo(a.qty * a.cost));
    return ReportData(
      title: L10n.tr('rep_t_inventory'),
      period: period,
      summary: [
        [L10n.tr('rep_s_products_count'), '${list.length}'],
        [L10n.tr('rep_s_inv_value'), Fmt.money(cost)],
        [L10n.tr('rep_s_inv_sale_value'), Fmt.money(sale)],
        [L10n.tr('rep_s_low_stock'), '${list.where((p) => p.low).length}'],
      ],
      headers: [
        L10n.tr('rep_h_product'),
        L10n.tr('rep_h_code'),
        L10n.tr('rep_h_unit'),
        L10n.tr('rep_h_qty'),
        L10n.tr('rep_h_avg_cost'),
        L10n.tr('rep_h_price'),
        L10n.tr('rep_h_value'),
      ],
      rows: [
        for (final p in list)
          [p.name, p.code ?? '-', p.unit, Fmt.qty(p.qty), Fmt.money(p.cost), Fmt.money(p.price), Fmt.money((p.qty * p.cost).round())],
      ],
      legend: ['قيمة المخزون'],
      chart: [
        for (final p in top.take(8).where((p) => p.qty * p.cost > 0))
          ChartPoint(p.name.length > 8 ? '${p.name.substring(0, 8)}…' : p.name, [p.qty * p.cost]),
      ],
    );
  }

  static Future<ReportData> _debts(String period) async {
    final all = await Repo.instance.customers();
    final list = all.where((c) => c.recv > 0 || c.pay > 0).toList();
    final recv = list.fold<int>(0, (a, c) => a + c.recv);
    final pay = list.fold<int>(0, (a, c) => a + c.pay);
    return ReportData(
      title: L10n.tr('rep_t_debts'),
      period: period,
      summary: [
        [L10n.tr('rep_s_due_to_me'), Fmt.money(recv)],
        [L10n.tr('rep_s_customer_credit'), Fmt.money(pay)],
        [L10n.tr('rep_s_net'), Fmt.money(recv - pay)],
      ],
      headers: [
        L10n.tr('rep_h_name'),
        L10n.tr('rep_h_phone'),
        L10n.tr('rep_h_due_to_me'),
        L10n.tr('rep_h_credit_bal'),
      ],
      rows: [for (final c in list) [c.customer.name, c.customer.phone ?? '-', Fmt.money(c.recv), Fmt.money(c.pay)]],
    );
  }

  static Future<ReportData> _sdebts(String period) async {
    final all = await Repo.instance.suppliers();
    final list = all.where((c) => c.recv > 0 || c.pay > 0).toList();
    final pay = list.fold<int>(0, (a, c) => a + c.pay);
    final recv = list.fold<int>(0, (a, c) => a + c.recv);
    return ReportData(
      title: L10n.tr('rep_t_sdebts'),
      period: period,
      summary: [
        [L10n.tr('rep_s_due_suppliers'), Fmt.money(pay)],
        [L10n.tr('rep_s_due_from_suppliers'), Fmt.money(recv)],
        [L10n.tr('rep_s_net'), Fmt.money(pay - recv)],
      ],
      headers: [
        L10n.tr('rep_h_name'),
        L10n.tr('rep_h_phone'),
        L10n.tr('rep_h_due_to_them'),
        L10n.tr('rep_h_due_from_them'),
      ],
      rows: [for (final c in list) [c.supplier.name, c.supplier.phone ?? '-', Fmt.money(c.pay), Fmt.money(c.recv)]],
    );
  }
}
