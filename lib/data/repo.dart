import 'package:sqflite/sqflite.dart';
import 'db.dart';
import 'journal.dart';
import 'models.dart';

class Repo {
  Repo._();
  static final Repo instance = Repo._();

  void Function()? onChanged;
  Future<Database> get _db => AppDb.get();
  void _changed() => onChanged?.call();
  String _now() => DateTime.now().toIso8601String();

  // ───────────────── التصنيفات ─────────────────
  Future<List<String>> categoryNames(String type) async {
    final db = await _db;
    final r = await db.query('categories', where: 'type = ?', whereArgs: [type], orderBy: 'id');
    return r.map((e) => e['name'] as String).toList();
  }

  Future<List<String>> allCategoryNames() async {
    final db = await _db;
    final r = await db.rawQuery("SELECT name FROM categories UNION SELECT category AS name FROM transactions WHERE type IN ('income','expense') ORDER BY name");
    return r.map((e) => e['name'] as String).toList();
  }

  Future<void> addCategory(String name, String type) async {
    final n = name.trim();
    if (n.isEmpty) throw AppException('اكتب اسم التصنيف');
    if (type == 'income' && isCapitalName(n)) {
      throw AppException('رأس المال لا يُسجَّل كإيراد. استخدم زر «رأس المال».');
    }
    final db = await _db;
    await db.insert('categories', {'name': n, 'type': type}, conflictAlgorithm: ConflictAlgorithm.ignore);
  }

  // ───────────────── العمليات المالية اليدوية ─────────────────
  Future<List<Txn>> txns({String? from, String? to, String? type, String? category, String? q}) async {
    final db = await _db;
    final where = <String>[];
    final args = <Object?>[];
    if (from != null) {
      where.add('date >= ?');
      args.add(from);
    }
    if (to != null) {
      where.add('date <= ?');
      args.add(to);
    }
    if (type != null) {
      where.add('type = ?');
      args.add(type);
    }
    if (category != null) {
      where.add('category = ?');
      args.add(category);
    }
    if (q != null && q.trim().isNotEmpty) {
      where.add('(description LIKE ? OR category LIKE ?)');
      args.add('%${q.trim()}%');
      args.add('%${q.trim()}%');
    }
    final r = await db.query('transactions',
        where: where.isEmpty ? null : where.join(' AND '),
        whereArgs: args.isEmpty ? null : args,
        orderBy: 'date DESC, id DESC');
    return r.map(Txn.fromMap).toList();
  }

  Future<void> saveTxn(Txn t) async {
    const valid = {'income', 'expense', 'capital', 'withdrawal'};
    if (!valid.contains(t.type)) throw AppException('نوع العملية غير صحيح');
    if (t.amount <= 0) throw AppException('المبلغ يجب أن يكون أكبر من صفر');
    if (t.type == 'capital') t.category = kCapitalCategory;
    if (t.type == 'withdrawal') t.category = kWithdrawalCategory;
    if (t.category.trim().isEmpty && (t.type == 'income' || t.type == 'expense')) {
      throw AppException('اختر التصنيف');
    }
    if (t.type == 'income' && isCapitalName(t.category)) {
      throw AppException('رأس المال لا يُسجَّل كإيراد. استخدم زر «رأس المال».');
    }
    final db = await _db;
    final values = <String, Object?>{
      'type': t.type,
      'category': t.category.trim(),
      'amount': t.amount,
      'date': t.date,
      'description': (t.description ?? '').trim(),
    };
    await db.transaction((txn) async {
      if (t.id == null) {
        final id = await txn.insert('transactions', {...values, 'created_at': _now()});
        await Journal.postTxn(txn, id: id, type: t.type, category: values['category']! as String, amount: t.amount, date: t.date);
      } else {
        await txn.update('transactions', values, where: 'id = ?', whereArgs: [t.id]);
        await Journal.postTxn(txn, id: t.id!, type: t.type, category: values['category']! as String, amount: t.amount, date: t.date);
      }
    });
    _changed();
  }

  Future<void> deleteTxn(int id) async {
    final db = await _db;
    await db.transaction((txn) async {
      await txn.delete('transactions', where: 'id = ?', whereArgs: [id]);
      await Journal.deleteSource(txn, 'txn', id);
    });
    _changed();
  }

  // ───────────────── المنتجات والمخزون ─────────────────
  Future<List<Product>> products({String? q, bool inStockOnly = false}) async {
    final db = await _db;
    final where = <String>[];
    final args = <Object?>[];
    if (q != null && q.trim().isNotEmpty) {
      where.add('(name LIKE ? OR code LIKE ?)');
      args.add('%${q.trim()}%');
      args.add('%${q.trim()}%');
    }
    if (inStockOnly) where.add('qty > 0');
    final r = await db.query('products',
        where: where.isEmpty ? null : where.join(' AND '),
        whereArgs: args.isEmpty ? null : args,
        orderBy: 'name COLLATE NOCASE');
    return r.map(Product.fromMap).toList();
  }

  Future<Product?> product(int id) async {
    final db = await _db;
    final r = await db.query('products', where: 'id = ?', whereArgs: [id]);
    return r.isEmpty ? null : Product.fromMap(r.first);
  }

  Future<void> saveProduct(Product p) async {
    if (p.name.trim().isEmpty) throw AppException('اكتب اسم المنتج');
    if (p.cost < 0 || p.price < 0) throw AppException('الأسعار لا يمكن أن تكون سالبة');
    if (p.qty < 0 || p.minQty < 0) throw AppException('الكمية لا يمكن أن تكون سالبة');
    final db = await _db;
    final code = (p.code ?? '').trim();
    if (code.isNotEmpty) {
      final dup = await db.query('products', columns: ['id'], where: 'code = ? AND id != ?', whereArgs: [code, p.id ?? -1]);
      if (dup.isNotEmpty) throw AppException('رمز المنتج مستخدم لمنتج آخر');
    }
    final values = <String, Object?>{
      'name': p.name.trim(),
      'code': code.isEmpty ? null : code,
      'unit': p.unit.trim().isEmpty ? 'قطعة' : p.unit.trim(),
      'cost': p.cost,
      'price': p.price,
      'qty': p.qty,
      'min_qty': p.minQty,
    };
    await db.transaction((txn) async {
      if (p.id == null) {
        final id = await txn.insert('products', {...values, 'created_at': _now()});
        p.id = id;
        // رصيد افتتاحي: يُثبَّت كقيد (ذ/المخزون ← ح/رأس المال)
        if (p.qty > 0 && p.cost > 0) {
          await Journal.recordStockMoves(txn,
              productLines: [StockLine(productId: id, qty: p.qty, unitCost: p.cost)],
              date: _now().substring(0, 10),
              kind: 'adjust_in',
              ref: 'product:$id:opening');
          await Journal.post(txn,
              date: _now().substring(0, 10),
              description: 'رصيد مخزون افتتاحي: ${p.name}',
              sourceType: 'stock-opening',
              sourceId: id,
              lines: [
                JLine(Acc.inventory, debit: (p.qty * p.cost).round()),
                JLine(Acc.capital, credit: (p.qty * p.cost).round()),
              ]);
        }
      } else {
        final old = await txn.query('products', where: 'id = ?', whereArgs: [p.id]);
        if (old.isEmpty) throw AppException('المنتج غير موجود');
        final oldQty = asDouble(old.first['qty']);
        await txn.update('products', values, where: 'id = ?', whereArgs: [p.id]);
        final delta = p.qty - oldQty;
        if (delta != 0) {
          await _postAdjustment(txn, productId: p.id!, name: p.name, delta: delta, cost: p.cost, date: _now().substring(0, 10));
        }
      }
    });
    _changed();
  }

  Future<void> adjustStock({required int productId, required double delta, required int cost, required String date, String? note}) async {
    if (delta == 0) throw AppException('لا توجد كمية للتعديل');
    final db = await _db;
    await db.transaction((txn) async {
      final r = await txn.query('products', where: 'id = ?', whereArgs: [productId]);
      if (r.isEmpty) throw AppException('المنتج غير موجود');
      final name = r.first['name'] as String;
      final qty = asDouble(r.first['qty']);
      if (delta < 0 && qty + delta < -0.000001) {
        throw AppException('الكمية المتوفرة من "$name" غير كافية للتصريف');
      }
      await _postAdjustment(txn, productId: productId, name: name, delta: delta, cost: cost, date: date, note: note);
    });
    _changed();
  }

  Future<void> _postAdjustment(DatabaseExecutor txn,
      {required int productId, required String name, required double delta, required int cost, required String date, String? note}) async {
    await txn.rawUpdate('UPDATE products SET qty = qty + ? WHERE id = ?', [delta, productId]);
    await Journal.recordStockMoves(txn,
        productLines: [StockLine(productId: productId, qty: delta, unitCost: cost)],
        date: date,
        kind: delta > 0 ? 'adjust_in' : 'adjust_out',
        ref: 'product:$productId:adj:${DateTime.now().microsecondsSinceEpoch}');
    final amount = (delta.abs() * cost).round();
    if (amount <= 0) return;
    if (delta > 0) {
      await Journal.post(txn,
          date: date,
          description: 'إدخال مخزون: $name',
          sourceType: 'adj',
          sourceId: DateTime.now().microsecondsSinceEpoch,
          lines: [JLine(Acc.inventory, debit: amount), JLine(Acc.invAdj, credit: amount, memo: note)]);
    } else {
      await Journal.post(txn,
          date: date,
          description: 'إخراج مخزون: $name',
          sourceType: 'adj',
          sourceId: DateTime.now().microsecondsSinceEpoch,
          lines: [JLine(Acc.invAdj, debit: amount, memo: note), JLine(Acc.inventory, credit: amount)]);
    }
  }

  Future<List<StockMove>> stockMoves(int productId) async {
    final db = await _db;
    final r = await db.query('stock_moves', where: 'product_id = ?', whereArgs: [productId], orderBy: 'date DESC, id DESC', limit: 200);
    return r.map(StockMove.fromMap).toList();
  }

  Future<void> deleteProduct(int id) async {
    final db = await _db;
    final refs = await db.rawQuery(
      'SELECT (SELECT COUNT(*) FROM invoice_items WHERE product_id = ?) + '
      '(SELECT COUNT(*) FROM purchase_items WHERE product_id = ?) + '
      '(SELECT COUNT(*) FROM stock_moves WHERE product_id = ?) AS n',
      [id, id, id],
    );
    if (asInt(refs.first['n']) > 0) {
      throw AppException('لا يمكن حذف منتج له فواتير أو حركات مخزون. عدّل كميته إلى صفر بدلاً من ذلك.');
    }
    await db.delete('products', where: 'id = ?', whereArgs: [id]);
    _changed();
  }

  // ───────────────── العملاء ─────────────────
  static const String _balSql = '''
SELECT c.*,
 COALESCE((SELECT SUM(d.amount) FROM debts d WHERE d.customer_id = c.id AND d.direction = 'receivable'), 0)
 - COALESCE((SELECT SUM(p.amount) FROM debt_payments p JOIN debts d ON d.id = p.debt_id WHERE d.customer_id = c.id AND d.direction = 'receivable'), 0) AS recv,
 COALESCE((SELECT SUM(d.amount) FROM debts d WHERE d.customer_id = c.id AND d.direction = 'payable'), 0)
 - COALESCE((SELECT SUM(p.amount) FROM debt_payments p JOIN debts d ON d.id = p.debt_id WHERE d.customer_id = c.id AND d.direction = 'payable'), 0) AS pay
FROM customers c''';

  Future<List<CustomerBal>> customers({String? q}) async {
    final db = await _db;
    final qq = (q ?? '').trim();
    final has = qq.isNotEmpty;
    final r = await db.rawQuery(
      '$_balSql ${has ? 'WHERE c.name LIKE ? OR c.phone LIKE ?' : ''} ORDER BY c.name COLLATE NOCASE',
      has ? ['%$qq%', '%$qq%'] : null,
    );
    return r.map((m) => CustomerBal(Customer.fromMap(m), asInt(m['recv']), asInt(m['pay']))).toList();
  }

  Future<List<Customer>> customerList() async {
    final db = await _db;
    final r = await db.query('customers', orderBy: 'name COLLATE NOCASE');
    return r.map(Customer.fromMap).toList();
  }

  Future<CustomerBal?> customerBal(int id) async {
    final db = await _db;
    final r = await db.rawQuery('$_balSql WHERE c.id = ?', [id]);
    if (r.isEmpty) return null;
    final m = r.first;
    return CustomerBal(Customer.fromMap(m), asInt(m['recv']), asInt(m['pay']));
  }

  Future<int> saveCustomer(Customer c) async {
    if (c.name.trim().isEmpty) throw AppException('اكتب اسم العميل');
    final db = await _db;
    final phone = (c.phone ?? '').trim();
    final values = <String, Object?>{'name': c.name.trim(), 'phone': phone.isEmpty ? null : phone};
    int id;
    if (c.id == null) {
      id = await db.insert('customers', {...values, 'created_at': _now()});
    } else {
      await db.update('customers', values, where: 'id = ?', whereArgs: [c.id]);
      id = c.id!;
    }
    _changed();
    return id;
  }

  Future<void> deleteCustomer(int id) async {
    final db = await _db;
    final a = await db.rawQuery('SELECT (SELECT COUNT(*) FROM invoices WHERE customer_id = ?) + (SELECT COUNT(*) FROM debts WHERE customer_id = ?) AS n', [id, id]);
    if (asInt(a.first['n']) > 0) {
      throw AppException('لا يمكن حذف عميل لديه فواتير أو ديون مسجلة');
    }
    await db.delete('customers', where: 'id = ?', whereArgs: [id]);
    _changed();
  }

  // ───────────────── الموردون ─────────────────
  static const String _sBalSql = '''
SELECT s.*,
 COALESCE((SELECT SUM(d.amount) FROM supplier_debts d WHERE d.supplier_id = s.id AND d.direction = 'receivable'), 0)
 - COALESCE((SELECT SUM(p.amount) FROM supplier_payments p JOIN supplier_debts d ON d.id = p.debt_id WHERE d.supplier_id = s.id AND d.direction = 'receivable'), 0) AS recv,
 COALESCE((SELECT SUM(d.amount) FROM supplier_debts d WHERE d.supplier_id = s.id AND d.direction = 'payable'), 0)
 - COALESCE((SELECT SUM(p.amount) FROM supplier_payments p JOIN supplier_debts d ON d.id = p.debt_id WHERE d.supplier_id = s.id AND d.direction = 'payable'), 0) AS pay
FROM suppliers s''';

  Future<List<SupplierBal>> suppliers({String? q}) async {
    final db = await _db;
    final qq = (q ?? '').trim();
    final has = qq.isNotEmpty;
    final r = await db.rawQuery(
      '$_sBalSql ${has ? 'WHERE s.name LIKE ? OR s.phone LIKE ?' : ''} ORDER BY s.name COLLATE NOCASE',
      has ? ['%$qq%', '%$qq%'] : null,
    );
    return r.map((m) => SupplierBal(Supplier.fromMap(m), asInt(m['recv']), asInt(m['pay']))).toList();
  }

  Future<List<Supplier>> supplierList() async {
    final db = await _db;
    final r = await db.query('suppliers', orderBy: 'name COLLATE NOCASE');
    return r.map(Supplier.fromMap).toList();
  }

  Future<SupplierBal?> supplierBal(int id) async {
    final db = await _db;
    final r = await db.rawQuery('$_sBalSql WHERE s.id = ?', [id]);
    if (r.isEmpty) return null;
    final m = r.first;
    return SupplierBal(Supplier.fromMap(m), asInt(m['recv']), asInt(m['pay']));
  }

  Future<int> saveSupplier(Supplier s) async {
    if (s.name.trim().isEmpty) throw AppException('اكتب اسم المورد');
    final db = await _db;
    final phone = (s.phone ?? '').trim();
    final values = <String, Object?>{'name': s.name.trim(), 'phone': phone.isEmpty ? null : phone};
    int id;
    if (s.id == null) {
      id = await db.insert('suppliers', {...values, 'created_at': _now()});
    } else {
      await db.update('suppliers', values, where: 'id = ?', whereArgs: [s.id]);
      id = s.id!;
    }
    _changed();
    return id;
  }

  Future<void> deleteSupplier(int id) async {
    final db = await _db;
    final a = await db.rawQuery('SELECT (SELECT COUNT(*) FROM purchases WHERE supplier_id = ?) + (SELECT COUNT(*) FROM supplier_debts WHERE supplier_id = ?) AS n', [id, id]);
    if (asInt(a.first['n']) > 0) {
      throw AppException('لا يمكن حذف مورد لديه فواتير شراء أو ديون مسجلة');
    }
    await db.delete('suppliers', where: 'id = ?', whereArgs: [id]);
    _changed();
  }

  // ───────────────── ديون العملاء ودفعاتهم ─────────────────
  Future<void> addDebt({required int customerId, required String direction, required int amount, required String date, String? note}) async {
    if (amount <= 0) throw AppException('المبلغ يجب أن يكون أكبر من صفر');
    final db = await _db;
    await db.transaction((txn) async {
      final id = await txn.insert('debts', {
        'customer_id': customerId,
        'direction': direction,
        'amount': amount,
        'date': date,
        'note': (note ?? '').trim(),
        'created_at': _now(),
      });
      await Journal.postManualDebt(txn, id: id, party: 'customer', direction: direction, amount: amount, date: date);
    });
    _changed();
  }

  Future<void> addCustomerPayment({required int customerId, required String direction, required int amount, required String date, String? note}) async {
    if (amount <= 0) throw AppException('المبلغ يجب أن يكون أكبر من صفر');
    final db = await _db;
    await db.transaction((txn) async {
      final debts = await txn.rawQuery(
        'SELECT d.id, d.amount - COALESCE((SELECT SUM(p.amount) FROM debt_payments p WHERE p.debt_id = d.id), 0) AS remaining '
        'FROM debts d WHERE d.customer_id = ? AND d.direction = ? ORDER BY d.date, d.id',
        [customerId, direction],
      );
      var left = amount;
      for (final r in debts) {
        if (left <= 0) break;
        final rem = asInt(r['remaining']);
        if (rem <= 0) continue;
        final pay = rem < left ? rem : left;
        final payId = await txn.insert('debt_payments', {
          'debt_id': r['id'],
          'amount': pay,
          'date': date,
          'note': (note ?? '').trim(),
          'created_at': _now(),
        });
        // قيد التحصيل/السداد: لا يمس الإيرادات ولا المصروفات
        if (direction == 'receivable') {
          await Journal.post(txn,
              date: date,
              description: 'تحصيل دفعة من عميل',
              sourceType: 'custpay',
              sourceId: payId,
              lines: [JLine(Acc.cash, debit: pay), JLine(Acc.ar, credit: pay)]);
        } else {
          await Journal.post(txn,
              date: date,
              description: 'سداد دفعة لعميل',
              sourceType: 'custpay',
              sourceId: payId,
              lines: [JLine(Acc.customerCredit, debit: pay), JLine(Acc.cash, credit: pay)]);
        }
        left -= pay;
      }
      if (left > 0) throw AppException('المبلغ أكبر من الرصيد المتبقي');
    });
    _changed();
  }

  Future<void> addInvoicePayment({required int invoiceId, required int amount, required String date, String? note}) async {
    if (amount <= 0) throw AppException('المبلغ يجب أن يكون أكبر من صفر');
    final db = await _db;
    await db.transaction((txn) async {
      final r = await txn.rawQuery(
        'SELECT d.id, d.amount - COALESCE((SELECT SUM(p.amount) FROM debt_payments p WHERE p.debt_id = d.id), 0) AS remaining '
        'FROM debts d WHERE d.invoice_id = ?',
        [invoiceId],
      );
      if (r.isEmpty) throw AppException('لا يوجد مبلغ متبقٍ على هذه الفاتورة');
      final rem = asInt(r.first['remaining']);
      if (amount > rem) throw AppException('المبلغ أكبر من المتبقي على الفاتورة');
      final payId = await txn.insert('debt_payments', {
        'debt_id': r.first['id'],
        'amount': amount,
        'date': date,
        'note': (note ?? '').trim(),
        'created_at': _now(),
      });
      await Journal.post(txn,
          date: date,
          description: 'تحصيل دفعة فاتورة',
          sourceType: 'invpay',
          sourceId: payId,
          lines: [JLine(Acc.cash, debit: amount), JLine(Acc.ar, credit: amount)]);
    });
    _changed();
  }

  Future<void> deleteDebt(int id) async {
    final db = await _db;
    await db.transaction((txn) async {
      final r = await txn.query('debts', columns: ['invoice_id'], where: 'id = ?', whereArgs: [id]);
      if (r.isNotEmpty && r.first['invoice_id'] != null) {
        throw AppException('دين الفاتورة يُدار من شاشة الفاتورة');
      }
      final pays = await txn.rawQuery('SELECT COUNT(*) AS n FROM debt_payments WHERE debt_id = ?', [id]);
      if (asInt(pays.first['n']) > 0) {
        throw AppException('لا يمكن حذف دين عليه دفعات مسجلة');
      }
      await txn.delete('debts', where: 'id = ?', whereArgs: [id]);
      await Journal.deleteSource(txn, 'debt', id);
    });
    _changed();
  }

  Future<void> deletePayment(int id) async {
    final db = await _db;
    await db.transaction((txn) async {
      final r = await txn.rawQuery(
        'SELECT d.invoice_id, d.id AS debt_id, d.direction FROM debt_payments p JOIN debts d ON d.id = p.debt_id WHERE p.id = ?',
        [id],
      );
      if (r.isEmpty) return;
      if (r.first['invoice_id'] != null) {
        throw AppException('دفعات الفواتير لا تُحذف حفاظاً على السجل المحاسبي. عالجها بإلغاء الفاتورة أو بمرتجع.');
      }
      await txn.delete('debt_payments', where: 'id = ?', whereArgs: [id]);
      await Journal.deleteSource(txn, 'custpay', id);
    });
    _changed();
  }

  Future<List<LedgerEntry>> ledger(int customerId) async {
    final db = await _db;
    final out = <LedgerEntry>[];
    final inv = await db.query('invoices', where: 'customer_id = ?', whereArgs: [customerId]);
    for (final r in inv) {
      out.add(LedgerEntry(
        kind: 'invoice',
        id: r['id'] as int,
        date: r['date'] as String,
        createdAt: r['created_at'] as String,
        title: 'فاتورة #${r['number']}${r['status'] == 'cancelled' ? ' (ملغاة)' : ''}',
        amount: asInt(r['total']),
        extra: asInt(r['paid']),
        direction: 'receivable',
        invoiceId: r['id'] as int,
      ));
    }
    final debts = await db.query('debts', where: 'customer_id = ? AND invoice_id IS NULL', whereArgs: [customerId]);
    for (final r in debts) {
      final recv = r['direction'] == 'receivable';
      out.add(LedgerEntry(
        kind: 'debt',
        id: r['id'] as int,
        date: r['date'] as String,
        createdAt: r['created_at'] as String,
        title: recv ? 'دين على العميل' : 'رصيد دائن للعميل',
        amount: asInt(r['amount']),
        sub: r['note'] as String?,
        direction: r['direction'] as String,
      ));
    }
    final pays = await db.rawQuery(
      'SELECT p.*, d.direction, i.number AS inv_no FROM debt_payments p '
      'JOIN debts d ON d.id = p.debt_id LEFT JOIN invoices i ON i.id = d.invoice_id WHERE d.customer_id = ?',
      [customerId],
    );
    for (final r in pays) {
      final recv = r['direction'] == 'receivable';
      final inv = r['inv_no'];
      out.add(LedgerEntry(
        kind: 'payment',
        id: r['id'] as int,
        date: r['date'] as String,
        createdAt: r['created_at'] as String,
        title: '${recv ? 'دفعة مستلمة' : 'دفعة مسددة'}${inv != null ? ' (فاتورة #$inv)' : ''}',
        amount: asInt(r['amount']),
        sub: r['note'] as String?,
        direction: r['direction'] as String,
      ));
    }
    out.sort((a, b) {
      final c = b.date.compareTo(a.date);
      return c != 0 ? c : b.createdAt.compareTo(a.createdAt);
    });
    return out;
  }

  // ───────────────── فواتير البيع ─────────────────
  static const String _invoiceSql = '''
SELECT i.*, c.name AS customer_name,
 COALESCE((SELECT SUM(p.amount) FROM debt_payments p JOIN debts d ON d.id = p.debt_id WHERE d.invoice_id = i.id), 0) AS extra_paid
FROM invoices i LEFT JOIN customers c ON c.id = i.customer_id''';

  Future<List<Invoice>> invoices({String? from, String? to, String? q}) async {
    final db = await _db;
    final where = <String>[];
    final args = <Object?>[];
    if (from != null) {
      where.add('i.date >= ?');
      args.add(from);
    }
    if (to != null) {
      where.add('i.date <= ?');
      args.add(to);
    }
    if (q != null && q.trim().isNotEmpty) {
      where.add('(CAST(i.number AS TEXT) LIKE ? OR c.name LIKE ?)');
      args.add('%${q.trim()}%');
      args.add('%${q.trim()}%');
    }
    final r = await db.rawQuery(
      '$_invoiceSql ${where.isEmpty ? '' : 'WHERE ${where.join(' AND ')}'} ORDER BY i.date DESC, i.id DESC',
      args.isEmpty ? null : args,
    );
    return r.map(Invoice.fromMap).toList();
  }

  Future<InvoiceDetail?> invoiceDetail(int id) async {
    final db = await _db;
    final r = await db.rawQuery('$_invoiceSql WHERE i.id = ?', [id]);
    if (r.isEmpty) return null;
    final items = await db.query('invoice_items', where: 'invoice_id = ?', whereArgs: [id], orderBy: 'id');
    final debt = await db.query('debts', columns: ['id'], where: 'invoice_id = ?', whereArgs: [id]);
    return InvoiceDetail(
      Invoice.fromMap(r.first),
      items.map(InvoiceItem.fromMap).toList(),
      debt.isEmpty ? null : debt.first['id'] as int,
    );
  }

  Future<int> saveInvoice(InvoiceDraft d) async {
    if (d.lines.isEmpty) throw AppException('أضف منتجاً واحداً على الأقل');
    final db = await _db;
    var invoiceId = d.id ?? 0;
    await db.transaction((txn) async {
      int number;
      var createdAt = _now();
      if (d.id != null) {
        final old = await txn.query('invoices', where: 'id = ?', whereArgs: [d.id]);
        if (old.isEmpty) throw AppException('الفاتورة غير موجودة');
        if (old.first['status'] == 'cancelled') throw AppException('الفاتورة ملغاة ولا يمكن تعديلها');
        number = asInt(old.first['number']);
        createdAt = old.first['created_at'] as String;
        final pays = await txn.rawQuery(
          'SELECT COUNT(*) AS n FROM debt_payments p JOIN debts d ON d.id = p.debt_id WHERE d.invoice_id = ?',
          [d.id],
        );
        if (asInt(pays.first['n']) > 0) {
          throw AppException('لا يمكن تعديل أصناف فاتورة سُجلت عليها دفعات لاحقة');
        }
        // إرجاع الكميات القديمة إلى المخزون وحذف القيود والحركات القديمة
        final items = await txn.query('invoice_items', where: 'invoice_id = ?', whereArgs: [d.id]);
        for (final it in items) {
          final pid = it['product_id'] as int?;
          if (pid != null) {
            await txn.rawUpdate('UPDATE products SET qty = qty + ? WHERE id = ?', [asDouble(it['qty']), pid]);
          }
        }
        await txn.delete('invoice_items', where: 'invoice_id = ?', whereArgs: [d.id]);
        await txn.delete('debts', where: 'invoice_id = ?', whereArgs: [d.id]);
        await Journal.deleteSource(txn, 'invoice', d.id!);
        await Journal.deleteSource(txn, 'invoice-cogs', d.id!);
        await Journal.deleteStockMoves(txn, 'invoice:${d.id}');
      } else {
        final r = await txn.rawQuery('SELECT COALESCE(MAX(number), 0) + 1 AS n FROM invoices');
        number = asInt(r.first['n']);
      }

      var subtotal = 0;
      var cogs = 0;
      final rows = <Map<String, Object?>>[];
      final moves = <StockLine>[];
      for (final l in d.lines) {
        if (l.qty <= 0) throw AppException('الكمية يجب أن تكون أكبر من صفر');
        if (l.unitPrice < 0) throw AppException('السعر لا يمكن أن يكون سالباً');
        final total = (l.qty * l.unitPrice).round();
        final costTotal = (l.qty * l.unitCost).round();
        subtotal += total;
        cogs += costTotal;
        if (l.productId != null) {
          final n = await txn.rawUpdate(
            'UPDATE products SET qty = MAX(qty - ?, 0) WHERE id = ? AND qty + 0.000001 >= ?',
            [l.qty, l.productId, l.qty],
          );
          if (n == 0) throw AppException('الكمية المتوفرة من "${l.name}" غير كافية');
          moves.add(StockLine(productId: l.productId, qty: -l.qty, unitCost: l.unitCost));
        }
        rows.add({
          'product_id': l.productId,
          'name': l.name,
          'qty': l.qty,
          'unit_price': l.unitPrice,
          'unit_cost': l.unitCost,
          'total': total,
          'cost_total': costTotal,
        });
      }
      if (d.discount < 0 || d.discount > subtotal) throw AppException('قيمة الخصم غير صحيحة');
      final total = subtotal - d.discount;
      if (d.paid < 0 || d.paid > total) throw AppException('المبلغ المدفوع غير صحيح');
      final remaining = total - d.paid;
      if (remaining > 0 && d.customerId == null) {
        throw AppException('اختر العميل لتسجيل المبلغ المتبقي كدين');
      }
      final values = <String, Object?>{
        'customer_id': d.customerId,
        'date': d.date,
        'subtotal': subtotal,
        'discount': d.discount,
        'total': total,
        'paid': d.paid,
        'method': d.method,
        'note': (d.note ?? '').trim(),
      };
      if (d.id == null) {
        invoiceId = await txn.insert('invoices', {...values, 'number': number, 'created_at': createdAt});
      } else {
        await txn.update('invoices', values, where: 'id = ?', whereArgs: [d.id]);
        invoiceId = d.id!;
      }
      for (final r in rows) {
        await txn.insert('invoice_items', {...r, 'invoice_id': invoiceId});
      }
      if (remaining > 0) {
        await txn.insert('debts', {
          'customer_id': d.customerId,
          'direction': 'receivable',
          'amount': remaining,
          'date': d.date,
          'note': 'متبقي فاتورة #$number',
          'invoice_id': invoiceId,
          'created_at': createdAt,
        });
      }
      await Journal.postSale(txn, invoiceId: invoiceId, number: number, total: total, paid: d.paid, cogs: cogs, date: d.date);
      await Journal.recordStockMoves(txn, productLines: moves, date: d.date, kind: 'sale', ref: 'invoice:$invoiceId');
    });
    _changed();
    return invoiceId;
  }

  Future<void> updateInvoiceMeta({required int id, required String method, String? note, required String date}) async {
    final db = await _db;
    await db.transaction((txn) async {
      await txn.update('invoices', {'method': method, 'note': (note ?? '').trim(), 'date': date}, where: 'id = ?', whereArgs: [id]);
      await txn.update('debts', {'date': date}, where: 'invoice_id = ?', whereArgs: [id]);
    });
    _changed();
  }

  /// إلغاء فاتورة محاسبياً: تبقى في السجل بحالة «ملغاة»، تُعاد الكميات للمخزون،
  /// يُرد المبلغ المحصَّل، ويُشطب المتبقي، ويُرحَّل قيد عكس كامل.
  Future<void> cancelInvoice(int id, {required String date}) async {
    final db = await _db;
    await db.transaction((txn) async {
      final r = await txn.query('invoices', where: 'id = ?', whereArgs: [id]);
      if (r.isEmpty) throw AppException('الفاتورة غير موجودة');
      if (r.first['status'] == 'cancelled') throw AppException('الفاتورة ملغاة سابقاً');
      final inv = r.first;
      final items = await txn.query('invoice_items', where: 'invoice_id = ?', whereArgs: [id]);
      var cogs = 0;
      final moves = <StockLine>[];
      for (final it in items) {
        final pid = it['product_id'] as int?;
        cogs += asInt(it['cost_total']);
        if (pid != null) {
          await txn.rawUpdate('UPDATE products SET qty = qty + ? WHERE id = ?', [asDouble(it['qty']), pid]);
          moves.add(StockLine(productId: pid, qty: asDouble(it['qty']), unitCost: asInt(it['unit_cost'])));
        }
      }
      final total = asInt(inv['total']);
      final paid = asInt(inv['paid']);
      final extra = await txn.rawQuery(
        'SELECT COALESCE(SUM(p.amount), 0) AS t FROM debt_payments p JOIN debts d ON d.id = p.debt_id WHERE d.invoice_id = ?',
        [id],
      );
      final paidTotal = paid + asInt(extra.first['t']);
      // شطب ديون الفاتورة (بعد تسجيل أثرها في القيد العكسي)
      await txn.delete('debts', where: 'invoice_id = ?', whereArgs: [id]);
      await txn.update('invoices', {'status': 'cancelled'}, where: 'id = ?', whereArgs: [id]);
      await Journal.postInvoiceCancellation(txn,
          invoiceId: id,
          number: asInt(inv['number']),
          total: total,
          paidTotal: paidTotal,
          cogs: cogs,
          date: date);
      await Journal.recordStockMoves(txn, productLines: moves, date: date, kind: 'cancel_in', ref: 'invoice-cancel:$id');
    });
    _changed();
  }

  // ───────────────── فواتير الشراء ─────────────────
  static const String _purchaseSql = '''
SELECT p.*, s.name AS supplier_name,
 COALESCE((SELECT SUM(x.amount) FROM supplier_payments x JOIN supplier_debts d ON d.id = x.debt_id WHERE d.purchase_id = p.id), 0) AS extra_paid
FROM purchases p LEFT JOIN suppliers s ON s.id = p.supplier_id''';

  Future<List<PurchaseInvoice>> purchases({String? from, String? to, String? q}) async {
    final db = await _db;
    final where = <String>[];
    final args = <Object?>[];
    if (from != null) {
      where.add('p.date >= ?');
      args.add(from);
    }
    if (to != null) {
      where.add('p.date <= ?');
      args.add(to);
    }
    if (q != null && q.trim().isNotEmpty) {
      where.add('(CAST(p.number AS TEXT) LIKE ? OR s.name LIKE ?)');
      args.add('%${q.trim()}%');
      args.add('%${q.trim()}%');
    }
    final r = await db.rawQuery(
      '$_purchaseSql ${where.isEmpty ? '' : 'WHERE ${where.join(' AND ')}'} ORDER BY p.date DESC, p.id DESC',
      args.isEmpty ? null : args,
    );
    return r.map(PurchaseInvoice.fromMap).toList();
  }

  Future<PurchaseDetail?> purchaseDetail(int id) async {
    final db = await _db;
    final r = await db.rawQuery('$_purchaseSql WHERE p.id = ?', [id]);
    if (r.isEmpty) return null;
    final items = await db.query('purchase_items', where: 'purchase_id = ?', whereArgs: [id], orderBy: 'id');
    final debt = await db.query('supplier_debts', columns: ['id'], where: 'purchase_id = ?', whereArgs: [id]);
    return PurchaseDetail(
      PurchaseInvoice.fromMap(r.first),
      items.map(PurchaseItem.fromMap).toList(),
      debt.isEmpty ? null : debt.first['id'] as int,
    );
  }

  Future<int> savePurchase(PurchaseDraft d) async {
    if (d.lines.isEmpty) throw AppException('أضف صنفاً واحداً على الأقل');
    if (d.id != null) throw AppException('لا يمكن تعديل أصناف فاتورة شراء بعد حفظها حفاظاً على تكلفة المخزون. ألغِها وأنشئ فاتورة جديدة.');
    final db = await _db;
    var purchaseId = 0;
    await db.transaction((txn) async {
      final n = await txn.rawQuery('SELECT COALESCE(MAX(number), 0) + 1 AS n FROM purchases');
      final number = asInt(n.first['n']);
      var subtotal = 0;
      final rows = <Map<String, Object?>>[];
      final moves = <StockLine>[];
      for (final l in d.lines) {
        if (l.qty <= 0) throw AppException('الكمية يجب أن تكون أكبر من صفر');
        if (l.unitCost < 0) throw AppException('سعر الشراء لا يمكن أن يكون سالباً');
        final total = (l.qty * l.unitCost).round();
        subtotal += total;
        if (l.productId != null) {
          // تحديث الكمية والتكلفة بالمتوسط المرجح المتحرك
          final pr = await txn.query('products', columns: ['qty', 'cost'], where: 'id = ?', whereArgs: [l.productId]);
          if (pr.isNotEmpty) {
            final curQty = asDouble(pr.first['qty']);
            final curCost = asInt(pr.first['cost']);
            final newQty = curQty + l.qty;
            final newCost = newQty > 0 ? ((curQty * curCost + l.qty * l.unitCost) / newQty).round() : l.unitCost;
            await txn.rawUpdate('UPDATE products SET qty = ?, cost = ? WHERE id = ?', [newQty, newCost, l.productId]);
          }
          moves.add(StockLine(productId: l.productId, qty: l.qty, unitCost: l.unitCost));
        }
        rows.add({'product_id': l.productId, 'name': l.name, 'qty': l.qty, 'unit_cost': l.unitCost, 'total': total});
      }
      if (d.discount < 0 || d.discount > subtotal) throw AppException('قيمة الخصم غير صحيحة');
      final total = subtotal - d.discount;
      if (d.paid < 0 || d.paid > total) throw AppException('المبلغ المدفوع غير صحيح');
      final remaining = total - d.paid;
      if (remaining > 0 && d.supplierId == null) {
        throw AppException('اختر المورد لتسجيل المبلغ المتبقي كدين');
      }
      purchaseId = await txn.insert('purchases', {
        'number': number,
        'supplier_id': d.supplierId,
        'date': d.date,
        'subtotal': subtotal,
        'discount': d.discount,
        'total': total,
        'paid': d.paid,
        'method': d.method,
        'note': (d.note ?? '').trim(),
        'created_at': _now(),
      });
      for (final r in rows) {
        await txn.insert('purchase_items', {...r, 'purchase_id': purchaseId});
      }
      if (remaining > 0) {
        await txn.insert('supplier_debts', {
          'supplier_id': d.supplierId,
          'direction': 'payable',
          'amount': remaining,
          'date': d.date,
          'note': 'متبقي فاتورة شراء #$number',
          'purchase_id': purchaseId,
          'created_at': _now(),
        });
      }
      await Journal.postPurchase(txn, purchaseId: purchaseId, number: number, total: total, paid: d.paid, date: d.date);
      await Journal.recordStockMoves(txn, productLines: moves, date: d.date, kind: 'purchase', ref: 'purchase:$purchaseId');
    });
    _changed();
    return purchaseId;
  }

  /// إلغاء فاتورة شراء محاسبياً: تبقى بحالة «ملغاة»، تُخرج الكميات من المخزون
  /// بقيمتها الأصلية، ويُحوَّل المدفوع إلى مستحقات من المورد والمتبقي يُشطب.
  Future<void> cancelPurchase(int id, {required String date}) async {
    final db = await _db;
    await db.transaction((txn) async {
      final r = await txn.query('purchases', where: 'id = ?', whereArgs: [id]);
      if (r.isEmpty) throw AppException('فاتورة الشراء غير موجودة');
      if (r.first['status'] == 'cancelled') throw AppException('فاتورة الشراء ملغاة سابقاً');
      final pur = r.first;
      final items = await txn.query('purchase_items', where: 'purchase_id = ?', whereArgs: [id]);
      var total = 0;
      final moves = <StockLine>[];
      for (final it in items) {
        final pid = it['product_id'] as int?;
        total += asInt(it['total']);
        if (pid != null) {
          final chk = await txn.rawUpdate(
            'UPDATE products SET qty = MAX(qty - ?, 0) WHERE id = ? AND qty + 0.000001 >= ?',
            [asDouble(it['qty']), pid, asDouble(it['qty'])],
          );
          if (chk == 0) throw AppException('الكمية المتوفرة من "${it['name']}" غير كافية لإلغاء فاتورة الشراء');
          moves.add(StockLine(productId: pid, qty: -asDouble(it['qty']), unitCost: asInt(it['unit_cost'])));
        }
      }
      final paid = asInt(pur['paid']);
      final extra = await txn.rawQuery(
        'SELECT COALESCE(SUM(x.amount), 0) AS t FROM supplier_payments x JOIN supplier_debts d ON d.id = x.debt_id WHERE d.purchase_id = ?',
        [id],
      );
      final paidTotal = paid + asInt(extra.first['t']);
      final remaining = total - paidTotal;
      await txn.delete('supplier_debts', where: 'purchase_id = ?', whereArgs: [id]);
      await txn.update('purchases', {'status': 'cancelled'}, where: 'id = ?', whereArgs: [id]);
      await Journal.post(txn,
          date: date,
          description: 'إلغاء فاتورة شراء #${pur['number']}',
          sourceType: 'pur-cancel',
          sourceId: id,
          lines: [
            if (paidTotal > 0) JLine(Acc.supplierClaims, debit: paidTotal, memo: 'مبلغ مدفوع يصبح مستحقاً من المورد'),
            if (remaining > 0) JLine(Acc.ap, debit: remaining, memo: 'شطب متبقي المورد'),
            JLine(Acc.inventory, credit: total),
          ]);
      await Journal.recordStockMoves(txn, productLines: moves, date: date, kind: 'return_out', ref: 'purchase-cancel:$id');
    });
    _changed();
  }

  Future<void> addPurchasePayment({required int purchaseId, required int amount, required String date, String? note}) async {
    if (amount <= 0) throw AppException('المبلغ يجب أن يكون أكبر من صفر');
    final db = await _db;
    await db.transaction((txn) async {
      final r = await txn.rawQuery(
        'SELECT d.id, d.amount - COALESCE((SELECT SUM(x.amount) FROM supplier_payments x WHERE x.debt_id = d.id), 0) AS remaining '
        'FROM supplier_debts d WHERE d.purchase_id = ?',
        [purchaseId],
      );
      if (r.isEmpty) throw AppException('لا يوجد مبلغ متبقٍ على فاتورة الشراء هذه');
      final rem = asInt(r.first['remaining']);
      if (amount > rem) throw AppException('المبلغ أكبر من المتبقي على فاتورة الشراء');
      final payId = await txn.insert('supplier_payments', {
        'debt_id': r.first['id'],
        'amount': amount,
        'date': date,
        'note': (note ?? '').trim(),
        'created_at': _now(),
      });
      await Journal.post(txn,
          date: date,
          description: 'سداد دفعة لمورد',
          sourceType: 'ppay',
          sourceId: payId,
          lines: [JLine(Acc.ap, debit: amount), JLine(Acc.cash, credit: amount)]);
    });
    _changed();
  }

  Future<void> addSupplierDebt({required int supplierId, required String direction, required int amount, required String date, String? note}) async {
    if (amount <= 0) throw AppException('المبلغ يجب أن يكون أكبر من صفر');
    final db = await _db;
    await db.transaction((txn) async {
      final id = await txn.insert('supplier_debts', {
        'supplier_id': supplierId,
        'direction': direction,
        'amount': amount,
        'date': date,
        'note': (note ?? '').trim(),
        'created_at': _now(),
      });
      await Journal.postManualDebt(txn, id: id, party: 'supplier', direction: direction, amount: amount, date: date);
    });
    _changed();
  }

  Future<void> addSupplierPayment({required int supplierId, required String direction, required int amount, required String date, String? note}) async {
    if (amount <= 0) throw AppException('المبلغ يجب أن يكون أكبر من صفر');
    final db = await _db;
    await db.transaction((txn) async {
      final debts = await txn.rawQuery(
        'SELECT d.id, d.amount - COALESCE((SELECT SUM(x.amount) FROM supplier_payments x WHERE x.debt_id = d.id), 0) AS remaining '
        'FROM supplier_debts d WHERE d.supplier_id = ? AND d.direction = ? ORDER BY d.date, d.id',
        [supplierId, direction],
      );
      var left = amount;
      for (final r in debts) {
        if (left <= 0) break;
        final rem = asInt(r['remaining']);
        if (rem <= 0) continue;
        final pay = rem < left ? rem : left;
        final payId = await txn.insert('supplier_payments', {
          'debt_id': r['id'],
          'amount': pay,
          'date': date,
          'note': (note ?? '').trim(),
          'created_at': _now(),
        });
        if (direction == 'payable') {
          await Journal.post(txn,
              date: date,
              description: 'سداد دفعة لمورد',
              sourceType: 'suppay',
              sourceId: payId,
              lines: [JLine(Acc.ap, debit: pay), JLine(Acc.cash, credit: pay)]);
        } else {
          await Journal.post(txn,
              date: date,
              description: 'تحصيل دفعة من مورد',
              sourceType: 'suppay',
              sourceId: payId,
              lines: [JLine(Acc.cash, debit: pay), JLine(Acc.supplierClaims, credit: pay)]);
        }
        left -= pay;
      }
      if (left > 0) throw AppException('المبلغ أكبر من الرصيد المتبقي');
    });
    _changed();
  }

  Future<void> deleteSupplierDebt(int id) async {
    final db = await _db;
    await db.transaction((txn) async {
      final r = await txn.query('supplier_debts', columns: ['purchase_id'], where: 'id = ?', whereArgs: [id]);
      if (r.isNotEmpty && r.first['purchase_id'] != null) {
        throw AppException('دين فاتورة الشراء يُدار من شاشة الفاتورة');
      }
      final pays = await txn.rawQuery('SELECT COUNT(*) AS n FROM supplier_payments WHERE debt_id = ?', [id]);
      if (asInt(pays.first['n']) > 0) {
        throw AppException('لا يمكن حذف دين عليه دفعات مسجلة');
      }
      await txn.delete('supplier_debts', where: 'id = ?', whereArgs: [id]);
      await Journal.deleteSource(txn, 'sdebt', id);
    });
    _changed();
  }

  Future<void> deleteSupplierPayment(int id) async {
    final db = await _db;
    await db.transaction((txn) async {
      final r = await txn.rawQuery(
        'SELECT d.purchase_id FROM supplier_payments x JOIN supplier_debts d ON d.id = x.debt_id WHERE x.id = ?',
        [id],
      );
      if (r.isEmpty) return;
      if (r.first['purchase_id'] != null) {
        throw AppException('دفعات فواتير الشراء لا تُحذف حفاظاً على السجل المحاسبي.');
      }
      await txn.delete('supplier_payments', where: 'id = ?', whereArgs: [id]);
      await Journal.deleteSource(txn, 'suppay', id);
    });
    _changed();
  }

  Future<List<LedgerEntry>> supplierLedger(int supplierId) async {
    final db = await _db;
    final out = <LedgerEntry>[];
    final pur = await db.query('purchases', where: 'supplier_id = ?', whereArgs: [supplierId]);
    for (final r in pur) {
      out.add(LedgerEntry(
        kind: 'purchase',
        id: r['id'] as int,
        date: r['date'] as String,
        createdAt: r['created_at'] as String,
        title: 'فاتورة شراء #${r['number']}',
        amount: asInt(r['total']),
        extra: asInt(r['paid']),
        direction: 'payable',
        purchaseId: r['id'] as int,
      ));
    }
    final debts = await db.query('supplier_debts', where: 'supplier_id = ? AND purchase_id IS NULL', whereArgs: [supplierId]);
    for (final r in debts) {
      final recv = r['direction'] == 'receivable';
      out.add(LedgerEntry(
        kind: 'pdebt',
        id: r['id'] as int,
        date: r['date'] as String,
        createdAt: r['created_at'] as String,
        title: recv ? 'مستحق من المورد' : 'دين يدوي للمورد',
        amount: asInt(r['amount']),
        sub: r['note'] as String?,
        direction: r['direction'] as String,
      ));
    }
    final pays = await db.rawQuery(
      'SELECT x.*, d.direction, p.number AS pur_no FROM supplier_payments x '
      'JOIN supplier_debts d ON d.id = x.debt_id LEFT JOIN purchases p ON p.id = d.purchase_id WHERE d.supplier_id = ?',
      [supplierId],
    );
    for (final r in pays) {
      final recv = r['direction'] == 'receivable';
      final pur = r['pur_no'];
      out.add(LedgerEntry(
        kind: 'ppayment',
        id: r['id'] as int,
        date: r['date'] as String,
        createdAt: r['created_at'] as String,
        title: '${recv ? 'دفعة مستلمة من المورد' : 'دفعة مسددة للمورد'}${pur != null ? ' (فاتورة شراء #$pur)' : ''}',
        amount: asInt(r['amount']),
        sub: r['note'] as String?,
        direction: r['direction'] as String,
      ));
    }
    out.sort((a, b) {
      final c = b.date.compareTo(a.date);
      return c != 0 ? c : b.createdAt.compareTo(a.createdAt);
    });
    return out;
  }

  // ───────────────── المرتجعات ─────────────────

  Future<int> saveSalesReturn({
    required int? invoiceId,
    required int? customerId,
    required String date,
    required int paid,
    required String method,
    String? note,
    required List<DraftLine> lines,
  }) async {
    if (lines.isEmpty) throw AppException('أضف صنفاً واحداً على الأقل');
    final db = await _db;
    var returnId = 0;
    await db.transaction((txn) async {
      final n = await txn.rawQuery('SELECT COALESCE(MAX(number), 0) + 1 AS n FROM sales_returns');
      final number = asInt(n.first['n']);
      var total = 0;
      var cogs = 0;
      final rows = <Map<String, Object?>>[];
      final moves = <StockLine>[];
      for (final l in lines) {
        if (l.qty <= 0) throw AppException('الكمية يجب أن تكون أكبر من صفر');
        if (l.unitPrice < 0) throw AppException('السعر لا يمكن أن يكون سالباً');
        final lineTotal = (l.qty * l.unitPrice).round();
        total += lineTotal;
        int unitCost = l.unitCost;
        if (l.productId != null) {
          final pr = await txn.query('products', columns: ['cost'], where: 'id = ?', whereArgs: [l.productId]);
          if (pr.isNotEmpty) unitCost = asInt(pr.first['cost']);
          await txn.rawUpdate('UPDATE products SET qty = qty + ? WHERE id = ?', [l.qty, l.productId]);
          moves.add(StockLine(productId: l.productId, qty: l.qty, unitCost: unitCost));
        }
        cogs += (l.qty * unitCost).round();
        rows.add({'product_id': l.productId, 'name': l.name, 'qty': l.qty, 'unit_price': l.unitPrice, 'total': lineTotal});
      }
      if (paid < 0 || paid > total) throw AppException('المبلغ المسترد غير صحيح');
      final remaining = total - paid;
      if (remaining > 0 && customerId == null) {
        throw AppException('اختر العميل لتسجيل المتبقي كرصيد مستحق له');
      }
      returnId = await txn.insert('sales_returns', {
        'number': number,
        'invoice_id': invoiceId,
        'customer_id': customerId,
        'date': date,
        'total': total,
        'paid': paid,
        'method': method,
        'note': (note ?? '').trim(),
        'created_at': _now(),
      });
      for (final r in rows) {
        await txn.insert('sales_return_items', {...r, 'return_id': returnId});
      }
      if (remaining > 0) {
        await txn.insert('debts', {
          'customer_id': customerId,
          'direction': 'payable',
          'amount': remaining,
          'date': date,
          'note': 'رصيد مرتجع بيع #$number',
          'created_at': _now(),
        });
      }
      await Journal.postSalesReturn(txn, returnId: returnId, number: number, total: total, paid: paid, cogs: cogs, date: date);
      await Journal.recordStockMoves(txn, productLines: moves, date: date, kind: 'return_in', ref: 'sreturn:$returnId');
    });
    _changed();
    return returnId;
  }

  Future<int> savePurchaseReturn({
    required int? purchaseId,
    required int? supplierId,
    required String date,
    required int paid,
    required String method,
    String? note,
    required List<DraftPurchaseLine> lines,
  }) async {
    if (lines.isEmpty) throw AppException('أضف صنفاً واحداً على الأقل');
    final db = await _db;
    var returnId = 0;
    await db.transaction((txn) async {
      final n = await txn.rawQuery('SELECT COALESCE(MAX(number), 0) + 1 AS n FROM purchase_returns');
      final number = asInt(n.first['n']);
      var total = 0;
      final rows = <Map<String, Object?>>[];
      final moves = <StockLine>[];
      for (final l in lines) {
        if (l.qty <= 0) throw AppException('الكمية يجب أن تكون أكبر من صفر');
        if (l.unitCost < 0) throw AppException('التكلفة لا يمكن أن تكون سالبة');
        final lineTotal = (l.qty * l.unitCost).round();
        total += lineTotal;
        if (l.productId != null) {
          final chk = await txn.rawUpdate(
            'UPDATE products SET qty = MAX(qty - ?, 0) WHERE id = ? AND qty + 0.000001 >= ?',
            [l.qty, l.productId, l.qty],
          );
          if (chk == 0) throw AppException('الكمية المتوفرة من "${l.name}" غير كافية للإرجاع');
          moves.add(StockLine(productId: l.productId, qty: -l.qty, unitCost: l.unitCost));
        }
        rows.add({'product_id': l.productId, 'name': l.name, 'qty': l.qty, 'unit_cost': l.unitCost, 'total': lineTotal});
      }
      if (paid < 0 || paid > total) throw AppException('المبلغ المسترد غير صحيح');
      final remaining = total - paid;
      if (remaining > 0 && supplierId == null) {
        throw AppException('اختر المورد لتسجيل المتبقي كمستحق منه');
      }
      returnId = await txn.insert('purchase_returns', {
        'number': number,
        'purchase_id': purchaseId,
        'supplier_id': supplierId,
        'date': date,
        'total': total,
        'paid': paid,
        'method': method,
        'note': (note ?? '').trim(),
        'created_at': _now(),
      });
      for (final r in rows) {
        await txn.insert('purchase_return_items', {...r, 'return_id': returnId});
      }
      if (remaining > 0) {
        await txn.insert('supplier_debts', {
          'supplier_id': supplierId,
          'direction': 'receivable',
          'amount': remaining,
          'date': date,
          'note': 'مستحق مرتجع شراء #$number',
          'created_at': _now(),
        });
      }
      await Journal.postPurchaseReturn(txn, returnId: returnId, number: number, total: total, paid: paid, date: date);
      await Journal.recordStockMoves(txn, productLines: moves, date: date, kind: 'return_out', ref: 'preturn:$returnId');
    });
    _changed();
    return returnId;
  }

  // ───────────────── القراءات المحاسبية ─────────────────

  Future<int> cashBalance() async {
    final db = await _db;
    final r = await db.rawQuery(
      "SELECT COALESCE(SUM(l.debit - l.credit), 0) AS t FROM journal_lines l WHERE l.account_id = (SELECT id FROM accounts WHERE code = '${Acc.cash}')",
    );
    return asInt(r.first['t']);
  }

  Future<List<Account>> accounts() async {
    final db = await _db;
    final r = await db.query('accounts', orderBy: 'code');
    return r.map(Account.fromMap).toList();
  }

  Future<List<JournalEntry>> journal({String? from, String? to, String? q, int limit = 300}) async {
    final db = await _db;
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
    if (q != null && q.trim().isNotEmpty) {
      where.add('e.description LIKE ?');
      args.add('%${q.trim()}%');
    }
    final rows = await db.rawQuery(
      'SELECT e.* FROM journal_entries e ${where.isEmpty ? '' : 'WHERE ${where.join(' AND ')}'} ORDER BY e.date DESC, e.number DESC LIMIT ?',
      [...args, limit],
    );
    final out = <JournalEntry>[];
    for (final e in rows) {
      final lines = await db.rawQuery(
        'SELECT l.*, a.code AS acc_code, a.name AS acc_name FROM journal_lines l JOIN accounts a ON a.id = l.account_id WHERE l.entry_id = ? ORDER BY l.id',
        [e['id']],
      );
      out.add(JournalEntry(
        id: e['id'] as int,
        number: asInt(e['number']),
        date: e['date'] as String,
        description: e['description'] as String,
        sourceType: e['source_type'] as String,
        sourceId: e['source_id'] as int,
        lines: [
          for (final l in lines)
            JournalLine(
              id: l['id'] as int,
              accountId: l['account_id'] as int,
              accountCode: l['acc_code'] as String,
              accountName: l['acc_name'] as String,
              debit: asInt(l['debit']),
              credit: asInt(l['credit']),
              memo: l['memo'] as String?,
            )
        ],
      ));
    }
    return out;
  }

  /// ميزان المراجعة حتى تاريخ معين (null = كل الفترات).
  Future<List<TrialRow>> trialBalance({String? to}) async {
    final db = await _db;
    final args = <Object?>[];
    var dateFilter = '';
    if (to != null) {
      dateFilter = ' AND e.date <= ?';
      args.add(to);
    }
    final r = await db.rawQuery(
      'SELECT a.id, a.code, a.name, a.type, a.parent_id, a.system, '
      'COALESCE(SUM(l.debit), 0) AS d, '
      'COALESCE(SUM(l.credit), 0) AS c '
      'FROM journal_lines l JOIN journal_entries e ON e.id = l.entry_id JOIN accounts a ON a.id = l.account_id '
      'WHERE 1 = 1$dateFilter GROUP BY a.id ORDER BY a.code',
      args,
    );
    final rows = r.map((m) => TrialRow(Account.fromMap(m), asInt(m['d']), asInt(m['c']))).toList();
    rows.removeWhere((t) => t.debit == 0 && t.credit == 0);
    return rows;
  }

  /// دفتر أستاذ لحساب واحد: الحركات مع الرصيد الجاري.
  Future<List<(JournalEntry, JournalLine)>> accountLedger(int accountId, {String? from, String? to}) async {
    final db = await _db;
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
    final rows = await db.rawQuery(
      'SELECT l.*, e.number AS e_number, e.date AS e_date, e.description AS e_desc, e.source_type, e.source_id '
      'FROM journal_lines l JOIN journal_entries e ON e.id = l.entry_id '
      'WHERE l.account_id = ? ${where.isEmpty ? '' : 'AND ${where.join(' AND ')}'} ORDER BY e.date, e.number, l.id',
      [accountId, ...args],
    );
    return [
      for (final m in rows)
        (
          JournalEntry(
            id: m['entry_id'] as int,
            number: asInt(m['e_number']),
            date: m['e_date'] as String,
            description: m['e_desc'] as String,
            sourceType: m['source_type'] as String,
            sourceId: m['source_id'] as int,
            lines: const [],
          ),
          JournalLine(
            id: m['id'] as int,
            accountId: accountId,
            accountCode: '',
            accountName: '',
            debit: asInt(m['debit']),
            credit: asInt(m['credit']),
            memo: m['memo'] as String?,
          )
        )
    ];
  }
}
