import 'package:sqflite/sqflite.dart';
import '../core/format.dart';
import 'db.dart';
import 'models.dart';
import 'repo.dart';

class _R {
  final String sql;
  final List<Object?> args;
  _R(this.sql, this.args);
}

_R _range(String col, String? from, String? to) {
  final sb = StringBuffer();
  final a = <Object?>[];
  if (from != null) {
    sb.write(' AND $col >= ?');
    a.add(from);
  }
  if (to != null) {
    sb.write(' AND $col <= ?');
    a.add(to);
  }
  return _R(sb.toString(), a);
}

class CatTotal {
  final String type;
  final String category;
  final int count;
  final int total;
  CatTotal(this.type, this.category, this.count, this.total);
}

class SalesRow {
  final String key;
  final int count;
  final int sales;
  final int cogs;
  SalesRow(this.key, this.count, this.sales, this.cogs);
  int get profit => sales - cogs;
}

class Dash {
  final Stats stats;
  final int productCount;
  final int stockValue;
  final int recv;
  final int pay;
  final int supplierPay; // ديون الموردين (عليّ)
  final int cash; // النقدية من القيود
  final List<Product> low;
  final List<RecentOp> recent;
  final List<Bucket> buckets;
  Dash(this.stats, this.productCount, this.stockValue, this.recv, this.pay, this.supplierPay, this.cash, this.low, this.recent, this.buckets);
}

class Analytics {
  static Future<Database> get _db => AppDb.get();

  static Future<Stats> stats({String? from, String? to}) async {
    final db = await _db;
    final s = Stats();
    final a = _range('date', from, to);
    final r1 = await db.rawQuery("SELECT COALESCE(SUM(total),0) AS t, COUNT(*) AS n FROM invoices WHERE status = 'active' AND 1=1${a.sql}", a.args);
    s.sales = asInt(r1.first['t']);
    s.invoiceCount = asInt(r1.first['n']);
    final b = _range('i.date', from, to);
    final r2 = await db.rawQuery(
      "SELECT COALESCE(SUM(ii.cost_total),0) AS t FROM invoice_items ii JOIN invoices i ON i.id = ii.invoice_id WHERE i.status = 'active' AND 1=1${b.sql}",
      b.args,
    );
    s.cogs = asInt(r2.first['t']);
    final rp = await db.rawQuery("SELECT COALESCE(SUM(total),0) AS t, COUNT(*) AS n FROM purchases WHERE status = 'active' AND 1=1${a.sql}", a.args);
    s.purchases = asInt(rp.first['t']);
    s.purchaseCount = asInt(rp.first['n']);
    final r3 = await db.rawQuery('SELECT type, COALESCE(SUM(amount),0) AS t FROM transactions WHERE 1=1${a.sql} GROUP BY type', a.args);
    for (final r in r3) {
      if (r['type'] == 'income') s.income = asInt(r['t']);
      if (r['type'] == 'expense') s.expenses = asInt(r['t']);
      if (r['type'] == 'capital') s.capital = asInt(r['t']);
      if (r['type'] == 'withdrawal') s.withdrawals = asInt(r['t']);
    }
    return s;
  }

  static Future<int> debtTotal(String direction) async {
    final db = await _db;
    final r = await db.rawQuery(
      'SELECT COALESCE((SELECT SUM(amount) FROM debts WHERE direction = ?), 0) '
      '- COALESCE((SELECT SUM(p.amount) FROM debt_payments p JOIN debts d ON d.id = p.debt_id WHERE d.direction = ?), 0) AS t',
      [direction, direction],
    );
    return asInt(r.first['t']);
  }

  static Future<int> supplierDebtTotal(String direction) async {
    final db = await _db;
    final r = await db.rawQuery(
      'SELECT COALESCE((SELECT SUM(amount) FROM supplier_debts WHERE direction = ?), 0) '
      '- COALESCE((SELECT SUM(p.amount) FROM supplier_payments p JOIN supplier_debts d ON d.id = p.debt_id WHERE d.direction = ?), 0) AS t',
      [direction, direction],
    );
    return asInt(r.first['t']);
  }

  static Future<int> cashBalance() => Repo.instance.cashBalance();

  static Future<List<CatTotal>> categoryTotals({String? from, String? to}) async {
    final db = await _db;
    final a = _range('date', from, to);
    final r = await db.rawQuery(
      "SELECT type, category, COUNT(*) AS n, SUM(amount) AS t FROM transactions WHERE type IN ('income','expense')${a.sql} GROUP BY type, category ORDER BY type, t DESC",
      a.args,
    );
    return r.map((m) => CatTotal(m['type'] as String, m['category'] as String, asInt(m['n']), asInt(m['t']))).toList();
  }

  static Future<List<SalesRow>> salesGrouped({String? from, String? to, required bool monthly}) async {
    final db = await _db;
    final len = monthly ? 7 : 10;
    final a = _range('date', from, to);
    final r1 = await db.rawQuery(
      "SELECT substr(date,1,$len) AS k, COUNT(*) AS n, SUM(total) AS t FROM invoices WHERE status = 'active' AND 1=1${a.sql} GROUP BY k ORDER BY k",
      a.args,
    );
    final b = _range('i.date', from, to);
    final r2 = await db.rawQuery(
      "SELECT substr(i.date,1,$len) AS k, SUM(ii.cost_total) AS c FROM invoice_items ii JOIN invoices i ON i.id = ii.invoice_id WHERE i.status = 'active' AND 1=1${b.sql} GROUP BY k",
      b.args,
    );
    final cost = {for (final r in r2) r['k'] as String: asInt(r['c'])};
    return r1.map((m) {
      final k = m['k'] as String;
      return SalesRow(k, asInt(m['n']), asInt(m['t']), cost[k] ?? 0);
    }).toList();
  }

  /// سلسلة الإيرادات (مبيعات + إيرادات أخرى) مقابل المصروفات (تكلفة البضاعة + مصروفات) لكل يوم/شهر.
  static Future<Map<String, List<int>>> flowByKey({String? from, String? to, required bool monthly}) async {
    final db = await _db;
    final len = monthly ? 7 : 10;
    final out = <String, List<int>>{};
    List<int> slot(String k) => out.putIfAbsent(k, () => [0, 0]);
    for (final r in await salesGrouped(from: from, to: to, monthly: monthly)) {
      slot(r.key)[0] += r.sales;
      slot(r.key)[1] += r.cogs;
    }
    final a = _range('date', from, to);
    final tx = await db.rawQuery(
      "SELECT substr(date,1,$len) AS k, type, SUM(amount) AS t FROM transactions WHERE type IN ('income','expense')${a.sql} GROUP BY k, type",
      a.args,
    );
    for (final r in tx) {
      final k = r['k'] as String;
      if (r['type'] == 'income') {
        slot(k)[0] += asInt(r['t']);
      } else {
        slot(k)[1] += asInt(r['t']);
      }
    }
    return out;
  }

  static Future<List<Bucket>> series({required bool monthly}) async {
    final now = DateTime.now();
    final keys = <String>[];
    final labels = <String>[];
    String from;
    String to;
    if (monthly) {
      for (var i = 0; i < 12; i++) {
        final d = DateTime(now.year, now.month - 11 + i, 1);
        final k = Fmt.date(d).substring(0, 7);
        keys.add(k);
        labels.add('${d.month}/${d.year % 100}');
      }
      from = '${keys.first}-01';
      to = '${keys.last}-31';
    } else {
      for (var i = 0; i < 7; i++) {
        final d = DateTime(now.year, now.month, now.day - 6 + i);
        keys.add(Fmt.date(d));
        labels.add('${d.day}/${d.month}');
      }
      from = keys.first;
      to = keys.last;
    }
    final flow = await flowByKey(from: from, to: to, monthly: monthly);
    return [
      for (var i = 0; i < keys.length; i++)
        Bucket(labels[i], flow[keys[i]]?[0] ?? 0, flow[keys[i]]?[1] ?? 0),
    ];
  }

  static Future<List<RecentOp>> recent({int limit = 10}) async {
    final db = await _db;
    final r = await db.rawQuery('''
SELECT 'sale' AS kind, total AS amount, date, CAST(number AS TEXT) AS ref, created_at FROM invoices WHERE status = 'active'
UNION ALL
SELECT 'purchase' AS kind, total AS amount, date, CAST(number AS TEXT) AS ref, created_at FROM purchases WHERE status = 'active'
UNION ALL
SELECT type AS kind, amount, date, category AS ref, created_at FROM transactions
UNION ALL
SELECT 'sreturn' AS kind, total AS amount, date, CAST(number AS TEXT) AS ref, created_at FROM sales_returns
UNION ALL
SELECT 'preturn' AS kind, total AS amount, date, CAST(number AS TEXT) AS ref, created_at FROM purchase_returns
UNION ALL
SELECT CASE d.direction WHEN 'receivable' THEN 'pay_in' ELSE 'pay_out' END AS kind, p.amount, p.date, c.name AS ref, p.created_at
FROM debt_payments p JOIN debts d ON d.id = p.debt_id JOIN customers c ON c.id = d.customer_id
UNION ALL
SELECT CASE d.direction WHEN 'payable' THEN 'pay_out' ELSE 'pay_in' END AS kind, x.amount, x.date, s.name AS ref, x.created_at
FROM supplier_payments x JOIN supplier_debts d ON d.id = x.debt_id JOIN suppliers s ON s.id = d.supplier_id
ORDER BY created_at DESC LIMIT ?''', [limit]);
    return r.map((m) => RecentOp(m['kind'] as String, asInt(m['amount']), m['date'] as String, m['ref'] as String)).toList();
  }

  static Future<Dash> dashboard({required bool monthly}) async {
    final db = await _db;
    final st = await stats();
    final pc = await db.rawQuery('SELECT COUNT(*) AS n, COALESCE(CAST(ROUND(SUM(qty * cost)) AS INTEGER), 0) AS v FROM products');
    final low = (await Repo.instance.products()).where((p) => p.low).toList();
    return Dash(
      st,
      asInt(pc.first['n']),
      asInt(pc.first['v']),
      await debtTotal('receivable'),
      await debtTotal('payable'),
      await supplierDebtTotal('payable'),
      await cashBalance(),
      low,
      await recent(),
      await series(monthly: monthly),
    );
  }
}
