import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'journal.dart';
import 'models.dart';

class AppDb {
  static Future<Database>? _future;

  /// ترتيب الجداول مهم: الجداول المُشار إليها قبل المُشارِكة، والحذف يتم بالعكس.
  static const List<String> tables = [
    'categories',
    'accounts',
    'products',
    'customers',
    'suppliers',
    'invoices',
    'invoice_items',
    'purchases',
    'purchase_items',
    'sales_returns',
    'sales_return_items',
    'purchase_returns',
    'purchase_return_items',
    'transactions',
    'debts',
    'debt_payments',
    'supplier_debts',
    'supplier_payments',
    'stock_moves',
    'journal_entries',
    'journal_lines',
  ];

  static const Map<String, List<String>> moneyColumns = {
    'products': ['cost', 'price'],
    'invoices': ['subtotal', 'discount', 'total', 'paid'],
    'invoice_items': ['unit_price', 'unit_cost', 'total', 'cost_total'],
    'purchases': ['subtotal', 'discount', 'total', 'paid'],
    'purchase_items': ['unit_cost', 'total'],
    'sales_returns': ['total', 'paid'],
    'sales_return_items': ['unit_price', 'total'],
    'purchase_returns': ['total', 'paid'],
    'purchase_return_items': ['unit_cost', 'total'],
    'transactions': ['amount'],
    'debts': ['amount'],
    'debt_payments': ['amount'],
    'supplier_debts': ['amount'],
    'supplier_payments': ['amount'],
    'stock_moves': ['unit_cost'],
    'journal_lines': ['debit', 'credit'],
  };

  static Future<Database> get() async {
    try {
      return await (_future ??= _open());
    } catch (e) {
      _future = null;
      rethrow;
    }
  }

  /// رقم إصدار المخطط.
  /// v2: فصل رأس المال والمسحوبات عن الإيرادات.
  /// v3: الموردون والمشتريات، القيود اليومية ودليل الحسابات، حركة المخزون، المرتجعات.
  static const int schemaVersion = 3;

  /// لاستعمال الاختبارات فقط: مسار قاعدة بيانات بديل.
  static String? overridePath;

  static Future<void> close() async {
    final f = _future;
    _future = null;
    if (f != null) {
      try {
        await (await f).close();
      } catch (_) {}
    }
  }

  static Future<Database> _open() async {
    final path = overridePath ?? p.join(await getDatabasesPath(), 'daftar.db');
    if (path != inMemoryDatabasePath) await _backupBeforeUpgrade(path);
    return openDatabase(
      path,
      version: schemaVersion,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: (db, version) async {
        for (final s in _schema) {
          await db.execute(s);
        }
        await seedCategories(db);
        await Journal.seedAccounts(db);
      },
      onUpgrade: (db, from, to) async {
        // sqflite ينفذ onUpgrade داخل معاملة واحدة: أي فشل يُرجع كل التغييرات.
        if (from < 2) await _migrateV1ToV2(db);
        if (from < 3) await _migrateV2ToV3(db);
      },
    );
  }

  /// نسخة من ملف القاعدة قبل أي ترحيل، حتى يمكن الرجوع إليها عند الحاجة.
  static Future<void> _backupBeforeUpgrade(String path) async {
    final file = File(path);
    if (!file.existsSync()) return;
    final probe = await openDatabase(path, readOnly: true, singleInstance: false);
    int v;
    try {
      v = await probe.getVersion();
    } finally {
      await probe.close();
    }
    if (v <= 0 || v >= schemaVersion) return;
    final bak = File('$path.v$v.bak');
    if (bak.existsSync()) return;
    try {
      await file.copy(bak.path);
    } catch (_) {
      throw AppException('تعذر إنشاء نسخة أمان قبل تحديث قاعدة البيانات. لم يتم تعديل أي بيانات.');
    }
  }

  /// v1 → v2: السماح بنوعي capital / withdrawal ونقل «رأس مال» من الإيرادات.
  static Future<void> _migrateV1ToV2(DatabaseExecutor db) async {
    await db.execute('ALTER TABLE transactions RENAME TO transactions_v1');
    await db.execute('DROP INDEX IF EXISTS idx_tx_date');
    await db.execute(_txTableSql);
    await db.execute(
      "INSERT INTO transactions(id, type, category, amount, date, description, created_at) "
      "SELECT id, CASE WHEN type = 'income' AND category = 'رأس مال' THEN 'capital' ELSE type END, "
      "category, amount, date, description, created_at FROM transactions_v1",
    );
    await db.execute('DROP TABLE transactions_v1');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_tx_date ON transactions(date)');
    await db.execute("DELETE FROM categories WHERE type = 'income' AND name = 'رأس مال'");
  }

  /// v2 → v3: إنشاء جداول الموردين/المشتريات/القيود/المرتجعات/حركة المخزون ثم
  /// تعبئة القيود اليومية من البيانات التاريخية الموجودة.
  static Future<void> _migrateV2ToV3(DatabaseExecutor db) async {
    // قواعد قديمة جداً قد تفتقد جداول أساسية (products/invoices/...): ننشئ ما غاب
    for (final s in _schema) {
      var stmt = s;
      if (!stmt.contains('IF NOT EXISTS')) {
        stmt = stmt
            .replaceFirst('CREATE TABLE', 'CREATE TABLE IF NOT EXISTS')
            .replaceFirst('CREATE INDEX', 'CREATE INDEX IF NOT EXISTS');
      }
      await db.execute(stmt);
    }
    for (final s in _schemaV3New) {
      await db.execute(s);
    }
    await _addColumnIfMissing(db, 'products', 'unit', "unit TEXT NOT NULL DEFAULT 'قطعة'");
    await _addColumnIfMissing(db, 'invoices', 'status', "status TEXT NOT NULL DEFAULT 'active'");
    await _addColumnIfMissing(db, 'purchases', 'status', "status TEXT NOT NULL DEFAULT 'active'");
    await Journal.seedAccounts(db);
    await _backfillJournal(db);
  }

  static Future<void> _addColumnIfMissing(DatabaseExecutor db, String table, String column, String ddl) async {
    final cols = await db.rawQuery('PRAGMA table_info($table)');
    if (cols.any((c) => c['name'] == column)) return;
    await db.execute('ALTER TABLE $table ADD COLUMN $ddl');
  }

  /// تعبئة القيود اليومية من بيانات الإصدارات القديمة (v1/v2) التي لم تكن تولّد قيوداً.
  /// تُستدعى من الترحيل ومن استيراد نسخ احتياطية قديمة، دائماً داخل معاملة.
  static Future<void> _backfillJournal(DatabaseExecutor db) async {
    if (await _journalFilled(db)) return;
    // العمليات اليدوية
    final txns = await db.query('transactions', orderBy: 'date, id');
    for (final r in txns) {
      await Journal.postTxn(db,
          id: r['id'] as int,
          type: r['type'] as String,
          category: r['category'] as String,
          amount: asInt(r['amount']),
          date: r['date'] as String);
    }
    // فواتير البيع النشطة
    final invoices = await db.rawQuery(
      "SELECT i.*, COALESCE((SELECT SUM(p.amount) FROM debt_payments p JOIN debts d ON d.id = p.debt_id WHERE d.invoice_id = i.id), 0) AS extra "
      "FROM invoices i WHERE i.status = 'active' ORDER BY i.date, i.id",
    );
    for (final r in invoices) {
      final id = r['id'] as int;
      final items = await db.query('invoice_items', where: 'invoice_id = ?', whereArgs: [id]);
      final cogs = items.fold<int>(0, (a, it) => a + asInt(it['cost_total']));
      await Journal.postSale(db,
          invoiceId: id,
          number: asInt(r['number']),
          total: asInt(r['total']),
          paid: asInt(r['paid']),
          cogs: cogs,
          date: r['date'] as String);
      await Journal.recordStockMoves(db,
          productLines: [
            for (final it in items)
              StockLine(productId: it['product_id'] as int?, qty: -asDouble(it['qty']), unitCost: asInt(it['unit_cost']))
          ],
          date: r['date'] as String,
          kind: 'sale',
          ref: 'invoice:$id');
    }
    // دفعات فواتير البيع
    final invPays = await db.rawQuery(
      'SELECT p.* FROM debt_payments p JOIN debts d ON d.id = p.debt_id WHERE d.invoice_id IS NOT NULL ORDER BY p.date, p.id',
    );
    for (final r in invPays) {
      await Journal.post(db,
          date: r['date'] as String,
          description: 'تحصيل دفعة فاتورة',
          sourceType: 'invpay',
          sourceId: r['id'] as int,
          lines: [JLine(Acc.cash, debit: asInt(r['amount'])), JLine(Acc.ar, credit: asInt(r['amount']))]);
    }
    // الديون اليدوية للعملاء ودفعاتها
    final debts = await db.query('debts', where: 'invoice_id IS NULL', orderBy: 'date, id');
    for (final r in debts) {
      await Journal.postManualDebt(db,
          id: r['id'] as int,
          party: 'customer',
          direction: r['direction'] as String,
          amount: asInt(r['amount']),
          date: r['date'] as String);
    }
    final custPays = await db.rawQuery(
      'SELECT p.*, d.direction, d.invoice_id FROM debt_payments p JOIN debts d ON d.id = p.debt_id WHERE d.invoice_id IS NULL ORDER BY p.date, p.id',
    );
    for (final r in custPays) {
      final recv = r['direction'] == 'receivable';
      await Journal.post(db,
          date: r['date'] as String,
          description: recv ? 'دفعة مستلمة من عميل' : 'دفعة مسددة لعميل',
          sourceType: 'custpay',
          sourceId: r['id'] as int,
          lines: recv
              ? [JLine(Acc.cash, debit: asInt(r['amount'])), JLine(Acc.ar, credit: asInt(r['amount']))]
              : [JLine(Acc.customerCredit, debit: asInt(r['amount'])), JLine(Acc.cash, credit: asInt(r['amount']))]);
    }
  }

  static Future<bool> _journalFilled(DatabaseExecutor db) async {
    final r = await db.rawQuery('SELECT COUNT(*) AS n FROM journal_entries');
    return asInt(r.first['n']) > 0;
  }

  static const String _txTableSql = '''CREATE TABLE transactions(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      type TEXT NOT NULL CHECK(type IN ('income','expense','capital','withdrawal')),
      category TEXT NOT NULL,
      amount INTEGER NOT NULL CHECK(amount > 0),
      date TEXT NOT NULL,
      description TEXT,
      created_at TEXT NOT NULL)''';

  static const List<String> _schema = [
    '''CREATE TABLE categories(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      name TEXT NOT NULL,
      type TEXT NOT NULL CHECK(type IN ('income','expense')),
      UNIQUE(name, type))''',
    '''CREATE TABLE products(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      name TEXT NOT NULL,
      code TEXT,
      unit TEXT NOT NULL DEFAULT 'قطعة',
      cost INTEGER NOT NULL DEFAULT 0 CHECK(cost >= 0),
      price INTEGER NOT NULL DEFAULT 0 CHECK(price >= 0),
      qty REAL NOT NULL DEFAULT 0 CHECK(qty >= 0),
      min_qty REAL NOT NULL DEFAULT 0 CHECK(min_qty >= 0),
      created_at TEXT NOT NULL)''',
    '''CREATE TABLE customers(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      name TEXT NOT NULL,
      phone TEXT,
      created_at TEXT NOT NULL)''',
    '''CREATE TABLE suppliers(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      name TEXT NOT NULL,
      phone TEXT,
      created_at TEXT NOT NULL)''',
    '''CREATE TABLE invoices(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      number INTEGER NOT NULL,
      customer_id INTEGER REFERENCES customers(id) ON DELETE RESTRICT,
      date TEXT NOT NULL,
      subtotal INTEGER NOT NULL CHECK(subtotal >= 0),
      discount INTEGER NOT NULL DEFAULT 0 CHECK(discount >= 0),
      total INTEGER NOT NULL CHECK(total >= 0),
      paid INTEGER NOT NULL CHECK(paid >= 0),
      method TEXT NOT NULL,
      note TEXT,
      status TEXT NOT NULL DEFAULT 'active' CHECK(status IN ('active','cancelled')),
      created_at TEXT NOT NULL)''',
    '''CREATE TABLE invoice_items(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      invoice_id INTEGER NOT NULL REFERENCES invoices(id) ON DELETE CASCADE,
      product_id INTEGER REFERENCES products(id) ON DELETE SET NULL,
      name TEXT NOT NULL,
      qty REAL NOT NULL CHECK(qty > 0),
      unit_price INTEGER NOT NULL CHECK(unit_price >= 0),
      unit_cost INTEGER NOT NULL CHECK(unit_cost >= 0),
      total INTEGER NOT NULL,
      cost_total INTEGER NOT NULL)''',
    '''CREATE TABLE purchases(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      number INTEGER NOT NULL,
      supplier_id INTEGER REFERENCES suppliers(id) ON DELETE RESTRICT,
      date TEXT NOT NULL,
      subtotal INTEGER NOT NULL CHECK(subtotal >= 0),
      discount INTEGER NOT NULL DEFAULT 0 CHECK(discount >= 0),
      total INTEGER NOT NULL CHECK(total >= 0),
      paid INTEGER NOT NULL CHECK(paid >= 0),
      method TEXT NOT NULL,
      note TEXT,
      status TEXT NOT NULL DEFAULT 'active' CHECK(status IN ('active','cancelled')),
      created_at TEXT NOT NULL)''',
    '''CREATE TABLE purchase_items(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      purchase_id INTEGER NOT NULL REFERENCES purchases(id) ON DELETE CASCADE,
      product_id INTEGER REFERENCES products(id) ON DELETE SET NULL,
      name TEXT NOT NULL,
      qty REAL NOT NULL CHECK(qty > 0),
      unit_cost INTEGER NOT NULL CHECK(unit_cost >= 0),
      total INTEGER NOT NULL)''',
    '''CREATE TABLE sales_returns(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      number INTEGER NOT NULL,
      invoice_id INTEGER REFERENCES invoices(id) ON DELETE SET NULL,
      customer_id INTEGER REFERENCES customers(id) ON DELETE SET NULL,
      date TEXT NOT NULL,
      total INTEGER NOT NULL CHECK(total >= 0),
      paid INTEGER NOT NULL CHECK(paid >= 0),
      method TEXT NOT NULL,
      note TEXT,
      created_at TEXT NOT NULL)''',
    '''CREATE TABLE sales_return_items(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      return_id INTEGER NOT NULL REFERENCES sales_returns(id) ON DELETE CASCADE,
      product_id INTEGER REFERENCES products(id) ON DELETE SET NULL,
      name TEXT NOT NULL,
      qty REAL NOT NULL CHECK(qty > 0),
      unit_price INTEGER NOT NULL CHECK(unit_price >= 0),
      total INTEGER NOT NULL)''',
    '''CREATE TABLE purchase_returns(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      number INTEGER NOT NULL,
      purchase_id INTEGER REFERENCES purchases(id) ON DELETE SET NULL,
      supplier_id INTEGER REFERENCES suppliers(id) ON DELETE SET NULL,
      date TEXT NOT NULL,
      total INTEGER NOT NULL CHECK(total >= 0),
      paid INTEGER NOT NULL CHECK(paid >= 0),
      method TEXT NOT NULL,
      note TEXT,
      created_at TEXT NOT NULL)''',
    '''CREATE TABLE purchase_return_items(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      return_id INTEGER NOT NULL REFERENCES purchase_returns(id) ON DELETE CASCADE,
      product_id INTEGER REFERENCES products(id) ON DELETE SET NULL,
      name TEXT NOT NULL,
      qty REAL NOT NULL CHECK(qty > 0),
      unit_cost INTEGER NOT NULL CHECK(unit_cost >= 0),
      total INTEGER NOT NULL)''',
    _txTableSql,
    '''CREATE TABLE debts(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      customer_id INTEGER NOT NULL REFERENCES customers(id) ON DELETE RESTRICT,
      direction TEXT NOT NULL CHECK(direction IN ('receivable','payable')),
      amount INTEGER NOT NULL CHECK(amount > 0),
      date TEXT NOT NULL,
      note TEXT,
      invoice_id INTEGER REFERENCES invoices(id) ON DELETE CASCADE,
      created_at TEXT NOT NULL)''',
    '''CREATE TABLE debt_payments(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      debt_id INTEGER NOT NULL REFERENCES debts(id) ON DELETE CASCADE,
      amount INTEGER NOT NULL CHECK(amount > 0),
      date TEXT NOT NULL,
      note TEXT,
      created_at TEXT NOT NULL)''',
    '''CREATE TABLE supplier_debts(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      supplier_id INTEGER NOT NULL REFERENCES suppliers(id) ON DELETE RESTRICT,
      direction TEXT NOT NULL CHECK(direction IN ('payable','receivable')),
      amount INTEGER NOT NULL CHECK(amount > 0),
      date TEXT NOT NULL,
      note TEXT,
      purchase_id INTEGER REFERENCES purchases(id) ON DELETE CASCADE,
      created_at TEXT NOT NULL)''',
    '''CREATE TABLE supplier_payments(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      debt_id INTEGER NOT NULL REFERENCES supplier_debts(id) ON DELETE CASCADE,
      amount INTEGER NOT NULL CHECK(amount > 0),
      date TEXT NOT NULL,
      note TEXT,
      created_at TEXT NOT NULL)''',
    '''CREATE TABLE stock_moves(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      product_id INTEGER NOT NULL REFERENCES products(id) ON DELETE CASCADE,
      date TEXT NOT NULL,
      kind TEXT NOT NULL,
      qty REAL NOT NULL,
      unit_cost INTEGER NOT NULL DEFAULT 0,
      ref TEXT,
      note TEXT,
      created_at TEXT NOT NULL)''',
    '''CREATE TABLE accounts(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      code TEXT NOT NULL UNIQUE,
      name TEXT NOT NULL,
      type TEXT NOT NULL CHECK(type IN ('asset','liability','equity','revenue','expense')),
      parent_id INTEGER REFERENCES accounts(id),
      system INTEGER NOT NULL DEFAULT 0,
      created_at TEXT NOT NULL)''',
    '''CREATE TABLE journal_entries(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      number INTEGER NOT NULL,
      date TEXT NOT NULL,
      description TEXT NOT NULL,
      source_type TEXT NOT NULL,
      source_id INTEGER NOT NULL,
      created_at TEXT NOT NULL,
      UNIQUE(source_type, source_id))''',
    '''CREATE TABLE journal_lines(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      entry_id INTEGER NOT NULL REFERENCES journal_entries(id) ON DELETE CASCADE,
      account_id INTEGER NOT NULL REFERENCES accounts(id),
      debit INTEGER NOT NULL DEFAULT 0 CHECK(debit >= 0),
      credit INTEGER NOT NULL DEFAULT 0 CHECK(credit >= 0),
      memo TEXT,
      CHECK(debit = 0 OR credit = 0))''',
    'CREATE INDEX idx_tx_date ON transactions(date)',
    'CREATE INDEX idx_inv_date ON invoices(date)',
    'CREATE INDEX idx_items_inv ON invoice_items(invoice_id)',
    'CREATE INDEX idx_debts_cust ON debts(customer_id)',
    'CREATE INDEX idx_pay_debt ON debt_payments(debt_id)',
    'CREATE INDEX idx_purch_date ON purchases(date)',
    'CREATE INDEX idx_pitems_pur ON purchase_items(purchase_id)',
    'CREATE INDEX idx_sdebts_sup ON supplier_debts(supplier_id)',
    'CREATE INDEX idx_spay_debt ON supplier_payments(debt_id)',
    'CREATE INDEX idx_moves_prod ON stock_moves(product_id)',
    'CREATE INDEX idx_je_date ON journal_entries(date)',
    'CREATE INDEX idx_jl_entry ON journal_lines(entry_id)',
    'CREATE INDEX idx_jl_acc ON journal_lines(account_id)',
  ];

  /// الجداول/الأعمدة المضافة في v3 (تُستخدم CREATE IF NOT EXISTS لأن قواعد v2 تفتقدها كلياً).
  static const List<String> _schemaV3New = [
    '''CREATE TABLE IF NOT EXISTS suppliers(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      name TEXT NOT NULL,
      phone TEXT,
      created_at TEXT NOT NULL)''',
    '''CREATE TABLE IF NOT EXISTS purchases(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      number INTEGER NOT NULL,
      supplier_id INTEGER REFERENCES suppliers(id) ON DELETE RESTRICT,
      date TEXT NOT NULL,
      subtotal INTEGER NOT NULL CHECK(subtotal >= 0),
      discount INTEGER NOT NULL DEFAULT 0 CHECK(discount >= 0),
      total INTEGER NOT NULL CHECK(total >= 0),
      paid INTEGER NOT NULL CHECK(paid >= 0),
      method TEXT NOT NULL,
      note TEXT,
      status TEXT NOT NULL DEFAULT 'active' CHECK(status IN ('active','cancelled')),
      created_at TEXT NOT NULL)''',
    '''CREATE TABLE IF NOT EXISTS purchase_items(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      purchase_id INTEGER NOT NULL REFERENCES purchases(id) ON DELETE CASCADE,
      product_id INTEGER REFERENCES products(id) ON DELETE SET NULL,
      name TEXT NOT NULL,
      qty REAL NOT NULL CHECK(qty > 0),
      unit_cost INTEGER NOT NULL CHECK(unit_cost >= 0),
      total INTEGER NOT NULL)''',
    '''CREATE TABLE IF NOT EXISTS sales_returns(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      number INTEGER NOT NULL,
      invoice_id INTEGER REFERENCES invoices(id) ON DELETE SET NULL,
      customer_id INTEGER REFERENCES customers(id) ON DELETE SET NULL,
      date TEXT NOT NULL,
      total INTEGER NOT NULL CHECK(total >= 0),
      paid INTEGER NOT NULL CHECK(paid >= 0),
      method TEXT NOT NULL,
      note TEXT,
      created_at TEXT NOT NULL)''',
    '''CREATE TABLE IF NOT EXISTS sales_return_items(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      return_id INTEGER NOT NULL REFERENCES sales_returns(id) ON DELETE CASCADE,
      product_id INTEGER REFERENCES products(id) ON DELETE SET NULL,
      name TEXT NOT NULL,
      qty REAL NOT NULL CHECK(qty > 0),
      unit_price INTEGER NOT NULL CHECK(unit_price >= 0),
      total INTEGER NOT NULL)''',
    '''CREATE TABLE IF NOT EXISTS purchase_returns(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      number INTEGER NOT NULL,
      purchase_id INTEGER REFERENCES purchases(id) ON DELETE SET NULL,
      supplier_id INTEGER REFERENCES suppliers(id) ON DELETE SET NULL,
      date TEXT NOT NULL,
      total INTEGER NOT NULL CHECK(total >= 0),
      paid INTEGER NOT NULL CHECK(paid >= 0),
      method TEXT NOT NULL,
      note TEXT,
      created_at TEXT NOT NULL)''',
    '''CREATE TABLE IF NOT EXISTS purchase_return_items(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      return_id INTEGER NOT NULL REFERENCES purchase_returns(id) ON DELETE CASCADE,
      product_id INTEGER REFERENCES products(id) ON DELETE SET NULL,
      name TEXT NOT NULL,
      qty REAL NOT NULL CHECK(qty > 0),
      unit_cost INTEGER NOT NULL CHECK(unit_cost >= 0),
      total INTEGER NOT NULL)''',
    '''CREATE TABLE IF NOT EXISTS supplier_debts(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      supplier_id INTEGER NOT NULL REFERENCES suppliers(id) ON DELETE RESTRICT,
      direction TEXT NOT NULL CHECK(direction IN ('payable','receivable')),
      amount INTEGER NOT NULL CHECK(amount > 0),
      date TEXT NOT NULL,
      note TEXT,
      purchase_id INTEGER REFERENCES purchases(id) ON DELETE CASCADE,
      created_at TEXT NOT NULL)''',
    '''CREATE TABLE IF NOT EXISTS supplier_payments(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      debt_id INTEGER NOT NULL REFERENCES supplier_debts(id) ON DELETE CASCADE,
      amount INTEGER NOT NULL CHECK(amount > 0),
      date TEXT NOT NULL,
      note TEXT,
      created_at TEXT NOT NULL)''',
    '''CREATE TABLE IF NOT EXISTS stock_moves(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      product_id INTEGER NOT NULL REFERENCES products(id) ON DELETE CASCADE,
      date TEXT NOT NULL,
      kind TEXT NOT NULL,
      qty REAL NOT NULL,
      unit_cost INTEGER NOT NULL DEFAULT 0,
      ref TEXT,
      note TEXT,
      created_at TEXT NOT NULL)''',
    '''CREATE TABLE IF NOT EXISTS accounts(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      code TEXT NOT NULL UNIQUE,
      name TEXT NOT NULL,
      type TEXT NOT NULL CHECK(type IN ('asset','liability','equity','revenue','expense')),
      parent_id INTEGER REFERENCES accounts(id),
      system INTEGER NOT NULL DEFAULT 0,
      created_at TEXT NOT NULL)''',
    '''CREATE TABLE IF NOT EXISTS journal_entries(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      number INTEGER NOT NULL,
      date TEXT NOT NULL,
      description TEXT NOT NULL,
      source_type TEXT NOT NULL,
      source_id INTEGER NOT NULL,
      created_at TEXT NOT NULL,
      UNIQUE(source_type, source_id))''',
    '''CREATE TABLE IF NOT EXISTS journal_lines(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      entry_id INTEGER NOT NULL REFERENCES journal_entries(id) ON DELETE CASCADE,
      account_id INTEGER NOT NULL REFERENCES accounts(id),
      debit INTEGER NOT NULL DEFAULT 0 CHECK(debit >= 0),
      credit INTEGER NOT NULL DEFAULT 0 CHECK(credit >= 0),
      memo TEXT,
      CHECK(debit = 0 OR credit = 0))''',
    'CREATE INDEX IF NOT EXISTS idx_purch_date ON purchases(date)',
    'CREATE INDEX IF NOT EXISTS idx_pitems_pur ON purchase_items(purchase_id)',
    'CREATE INDEX IF NOT EXISTS idx_sdebts_sup ON supplier_debts(supplier_id)',
    'CREATE INDEX IF NOT EXISTS idx_spay_debt ON supplier_payments(debt_id)',
    'CREATE INDEX IF NOT EXISTS idx_moves_prod ON stock_moves(product_id)',
    'CREATE INDEX IF NOT EXISTS idx_je_date ON journal_entries(date)',
    'CREATE INDEX IF NOT EXISTS idx_jl_entry ON journal_lines(entry_id)',
    'CREATE INDEX IF NOT EXISTS idx_jl_acc ON journal_lines(account_id)',
  ];

  /// تصنيفات افتراضية (إعدادات أولية فقط، وليست بيانات مالية).
  static Future<void> seedCategories(DatabaseExecutor e) async {
    const income = ['خدمات', 'إيرادات أخرى'];
    const expense = ['إيجار', 'رواتب', 'كهرباء وماء', 'مواصلات', 'صيانة', 'اتصالات', 'مصروفات أخرى'];
    for (final n in income) {
      await e.insert('categories', {'name': n, 'type': 'income'}, conflictAlgorithm: ConflictAlgorithm.ignore);
    }
    for (final n in expense) {
      await e.insert('categories', {'name': n, 'type': 'expense'}, conflictAlgorithm: ConflictAlgorithm.ignore);
    }
  }

  static Future<Map<String, dynamic>> exportAll(String currencyCode) async {
    final db = await get();
    final data = <String, dynamic>{};
    for (final t in tables) {
      data[t] = await db.query(t);
    }
    return {
      'app': 'daftar',
      'version': schemaVersion,
      'exported_at': DateTime.now().toIso8601String(),
      'currency': currencyCode,
      'data': data,
    };
  }

  static const String _legacyCapital = 'رأس مال';

  /// يتحقق من بنية النسخة ويحوّلها إلى مخطط الإصدار الحالي دون لمس القاعدة.
  /// يعيد (البيانات، إصدار المصدر) — على المستدعي تعبئة القيود إن كان الإصدار قديماً.
  static (Map<String, List<Map<String, Object?>>>, int) normalizeBackup(Map<String, dynamic> json) {
    final data = json['data'];
    if (json['app'] != 'daftar' || data is! Map) {
      throw AppException('الملف ليس نسخة احتياطية صالحة لتطبيق دفتر');
    }
    final v = json['version'];
    if (v is! int || v < 1 || v > schemaVersion) {
      throw AppException('إصدار النسخة الاحتياطية غير مدعوم');
    }
    final out = <String, List<Map<String, Object?>>>{};
    for (final t in tables) {
      final rows = data[t];
      if (rows == null) {
        out[t] = [];
        continue;
      }
      if (rows is! List) throw AppException('بنية النسخة الاحتياطية غير صحيحة');
      final list = <Map<String, Object?>>[];
      for (final r in rows) {
        if (r is! Map) throw AppException('بنية النسخة الاحتياطية غير صحيحة');
        list.add(Map<String, Object?>.from(r));
      }
      out[t] = list;
    }
    if (v < 2) {
      for (final r in out['transactions']!) {
        if (r['type'] == 'income' && r['category'] == _legacyCapital) r['type'] = 'capital';
      }
      out['categories']!.removeWhere((r) => r['type'] == 'income' && r['name'] == _legacyCapital);
    }
    return (out, v);
  }

  static Future<void> _insertAll(DatabaseExecutor e, Map<String, List<Map<String, Object?>>> rows) async {
    for (final t in tables) {
      for (final r in rows[t]!) {
        // REPLACE: عند التجربة على قاعدة مؤقتة تكون البذور موجودة مسبقاً،
        // وبيانات النسخة هي المرجع النهائي الذي يجب أن تطابقه القاعدة.
        await e.insert(t, r, conflictAlgorithm: ConflictAlgorithm.replace);
      }
    }
  }

  /// تجربة الاستعادة على قاعدة مؤقتة في الذاكرة للتحقق من القيود والمفاتيح الأجنبية
  /// وتوازن القيود، قبل لمس القاعدة الحقيقية.
  static Future<void> _trialImport(Map<String, List<Map<String, Object?>>> rows, int sourceVersion) async {
    final tmp = await openDatabase(
      inMemoryDatabasePath,
      singleInstance: false,
      version: schemaVersion,
      onConfigure: (db) async => db.execute('PRAGMA foreign_keys = ON'),
      onCreate: (db, _) async {
        for (final s in _schema) {
          await db.execute(s);
        }
        await seedCategories(db);
        await Journal.seedAccounts(db);
      },
    );
    try {
      await tmp.transaction((txn) async {
        await _insertAll(txn, rows);
        if (sourceVersion < 3) await _backfillJournal(txn);
      });
      await _verifyJournal(tmp);
    } catch (_) {
      throw AppException('النسخة الاحتياطية تحتوي بيانات غير صالحة أو غير متسقة. لم يتم تعديل بياناتك الحالية.');
    } finally {
      await tmp.close();
    }
  }

  /// يتحقق أن كل قيد متوازن (مدين = دائن). يستخدم بعد الاستيراد والترحيل.
  static Future<void> _verifyJournal(DatabaseExecutor db) async {
    final r = await db.rawQuery(
      'SELECT COUNT(*) AS n FROM journal_entries e WHERE '
      'COALESCE((SELECT SUM(debit) FROM journal_lines WHERE entry_id = e.id), 0) != '
      'COALESCE((SELECT SUM(credit) FROM journal_lines WHERE entry_id = e.id), 0)',
    );
    if (asInt(r.first['n']) > 0) {
      throw AppException('توجد قيود غير متوازنة في البيانات');
    }
  }

  /// استعادة آمنة: تحقق كامل أولاً (بما فيه التجربة على قاعدة مؤقتة وتوازن القيود)،
  /// ثم نسخة أمان من القاعدة الحالية، ثم الاستبدال داخل معاملة واحدة.
  static Future<void> importAll(Map<String, dynamic> json) async {
    final (rows, v) = normalizeBackup(json);
    await _trialImport(rows, v);
    await _verifyCurrentJournal();
    await _backupCurrent();
    final db = await get();
    await db.transaction((txn) async {
      for (final t in tables.reversed) {
        await txn.delete(t);
      }
      await _insertAll(txn, rows);
      if (v < 3) {
        // نسخ ما قبل v3 لا تحتوي دليل حسابات: نبذر حسابات النظام قبل التعبئة
        await Journal.seedAccounts(txn);
        await _backfillJournal(txn);
      }
    });
  }

  static Future<void> _verifyCurrentJournal() async {
    final db = await get();
    await _verifyJournal(db);
  }

  /// نسخة أمان من قاعدة البيانات الحالية قبل الاستبدال.
  static Future<void> _backupCurrent() async {
    final path = overridePath ?? p.join(await getDatabasesPath(), 'daftar.db');
    if (path == inMemoryDatabasePath || !File(path).existsSync()) return;
    final stamp = DateTime.now().toIso8601String().replaceAll(RegExp(r'[:.]'), '-');
    await File(path).copy('$path.pre-restore.$stamp.bak');
  }

  static Future<void> clearAll() async {
    final db = await get();
    await db.transaction((txn) async {
      for (final t in tables.reversed) {
        await txn.delete(t);
      }
      await txn.delete('sqlite_sequence');
      await seedCategories(txn);
      await Journal.seedAccounts(txn);
    });
  }

  /// تحويل جميع المبالغ المخزنة بسعر صرف يدخله المستخدم.
  static Future<void> convertMoney(double rate) async {
    if (rate <= 0 || rate.isNaN || rate.isInfinite) {
      throw AppException('سعر الصرف غير صحيح');
    }
    final db = await get();
    await db.transaction((txn) async {
      for (final e in moneyColumns.entries) {
        for (final c in e.value) {
          await txn.execute(
            'UPDATE ${e.key} SET $c = CASE WHEN $c > 0 THEN MAX(1, CAST(ROUND($c * ?) AS INTEGER)) ELSE 0 END',
            [rate],
          );
        }
      }
    });
  }

  static Future<bool> isEmpty() async {
    final db = await get();
    for (final t in ['products', 'customers', 'suppliers', 'invoices', 'purchases', 'transactions', 'debts']) {
      final r = await db.rawQuery('SELECT COUNT(*) AS n FROM $t');
      if (asInt(r.first['n']) > 0) return false;
    }
    return true;
  }
}
