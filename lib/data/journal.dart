import 'package:sqflite/sqflite.dart';
import 'models.dart';

/// رموز حسابات النظام (دليل الحسابات الثابت).
class Acc {
  static const cash = '1000'; // النقدية
  static const ar = '1100'; // العملاء (ذمم مدينة)
  static const inventory = '1200'; // المخزون
  static const supplierClaims = '1250'; // مستحقات من الموردين
  static const ap = '2000'; // الموردون (ذمم دائنة)
  static const customerCredit = '2100'; // أرصدة دائنة للعملاء
  static const capital = '3000'; // رأس المال
  static const drawings = '3100'; // مسحوبات المالك
  static const salesRev = '4000'; // إيرادات المبيعات
  static const salesRet = '4100'; // مردودات ومسموحات المبيعات
  static const otherIncome = '4200'; // إيرادات أخرى
  static const cogs = '5000'; // تكلفة البضاعة المباعة
  static const purchRet = '5100'; // مردودات المشتريات (حسم من التكلفة)
  static const invAdj = '5900'; // فروقات وتسويات المخزون
  static const opExpenses = '6000'; // أب لحسابات المصروفات
}

class JLine {
  final String code; // رمز حساب النظام
  final int? accountId; // أو معرف رقمي مباشر (حسابات ديناميكية)
  final int debit;
  final int credit;
  final String? memo;
  const JLine(this.code, {this.debit = 0, this.credit = 0, this.memo}) : accountId = null;
  const JLine.byId(this.accountId, {this.debit = 0, this.credit = 0, this.memo}) : code = '';
}

class StockLine {
  final int? productId;
  final double qty; // موجب = دخول للمخزون، سالب = خروج
  final int unitCost;
  const StockLine({required this.productId, required this.qty, this.unitCost = 0});
}

/// محرك القيود اليومية: كل عملية مالية تُرحَّل كقيد متوازن داخل معاملة sqflite واحدة.
class Journal {
  static String _now() => DateTime.now().toIso8601String();

  // ───────────────── دليل الحسابات ─────────────────

  static const List<(String, String, String, String?)> _systemAccounts = [
    (Acc.cash, 'النقدية', 'asset', null),
    (Acc.ar, 'العملاء (ذمم مدينة)', 'asset', null),
    (Acc.inventory, 'المخزون', 'asset', null),
    (Acc.supplierClaims, 'مستحقات من الموردين', 'asset', null),
    (Acc.ap, 'الموردون (ذمم دائنة)', 'liability', null),
    (Acc.customerCredit, 'أرصدة دائنة للعملاء', 'liability', null),
    (Acc.capital, 'رأس المال', 'equity', null),
    (Acc.drawings, 'مسحوبات المالك', 'equity', null),
    (Acc.salesRev, 'إيرادات المبيعات', 'revenue', null),
    (Acc.salesRet, 'مردودات ومسموحات المبيعات', 'revenue', null),
    (Acc.otherIncome, 'إيرادات أخرى', 'revenue', null),
    (Acc.cogs, 'تكلفة البضاعة المباعة', 'expense', null),
    (Acc.purchRet, 'مردودات المشتريات', 'expense', null),
    (Acc.invAdj, 'فروقات وتسويات المخزون', 'expense', null),
    (Acc.opExpenses, 'مصروفات تشغيلية', 'expense', null),
  ];

  static Future<void> seedAccounts(DatabaseExecutor db) async {
    final now = _now();
    for (final (code, name, type, parentCode) in _systemAccounts) {
      final existing = await db.query('accounts', columns: ['id'], where: 'code = ?', whereArgs: [code]);
      if (existing.isNotEmpty) continue;
      int? parentId;
      if (parentCode != null) {
        final p = await db.query('accounts', columns: ['id'], where: 'code = ?', whereArgs: [parentCode]);
        if (p.isNotEmpty) parentId = p.first['id'] as int;
      }
      await db.insert('accounts', {
        'code': code,
        'name': name,
        'type': type,
        'parent_id': parentId,
        'system': 1,
        'created_at': now,
      });
    }
  }

  static Future<int> _accountId(DatabaseExecutor db, String code) async {
    final r = await db.query('accounts', columns: ['id'], where: 'code = ?', whereArgs: [code]);
    if (r.isEmpty) throw AppException('حساب النظام غير موجود: $code');
    return r.first['id'] as int;
  }

  /// يعيد حساب التصنيف (يُنشئه تحت حساب الأب إن لزم) لترحيل الإيرادات/المصروفات التفصيلية.
  static Future<int> ensureCategoryAccount(DatabaseExecutor db, {required String category, required bool income}) async {
    final byName = await db.query('accounts',
        columns: ['id'],
        where: 'name = ? AND type = ?',
        whereArgs: [category, income ? 'revenue' : 'expense'],
        limit: 1);
    if (byName.isNotEmpty) return byName.first['id'] as int;
    final parentId = await _accountId(db, income ? Acc.otherIncome : Acc.opExpenses);
    final id = await db.insert('accounts', {
      'code': income ? '4tmp' : '6tmp',
      'name': category,
      'type': income ? 'revenue' : 'expense',
      'parent_id': parentId,
      'system': 1,
      'created_at': _now(),
    });
    final code = '${income ? 4 : 6}$id';
    await db.update('accounts', {'code': code}, where: 'id = ?', whereArgs: [id]);
    return id;
  }

  // ───────────────── ترحيل القيود ─────────────────

  /// ترحيل قيد متوازن. يرفض أي قيد لا يساوي فيه مجموع المدين مجموع الدائن.
  /// إن وُجد قيد سابق لنفس المصدر يستبدله (يستخدم عند التعديل).
  static Future<int> post(
    DatabaseExecutor db, {
    required String date,
    required String description,
    required String sourceType,
    required int sourceId,
    required List<JLine> lines,
  }) async {
    final filtered = lines.where((l) => l.debit > 0 || l.credit > 0).toList();
    var d = 0, c = 0;
    for (final l in filtered) {
      d += l.debit;
      c += l.credit;
    }
    if (filtered.isEmpty || d == 0) throw AppException('قيد فارغ: $description');
    if (d != c) {
      throw AppException('قيد غير متوازن (مدين $d ≠ دائن $c): $description');
    }
    await deleteSource(db, sourceType, sourceId);
    final n = await db.rawQuery('SELECT COALESCE(MAX(number), 0) + 1 AS n FROM journal_entries');
    final entryId = await db.insert('journal_entries', {
      'number': asInt(n.first['n']),
      'date': date,
      'description': description,
      'source_type': sourceType,
      'source_id': sourceId,
      'created_at': _now(),
    });
    for (final l in filtered) {
      await db.insert('journal_lines', {
        'entry_id': entryId,
        'account_id': l.accountId ?? await _accountId(db, l.code),
        'debit': l.debit,
        'credit': l.credit,
        'memo': l.memo,
      });
    }
    return entryId;
  }

  /// حذف قيد مرتبط بعملية ما (يُستخدم عند حذف/تعديل العملية المصدر).
  static Future<void> deleteSource(DatabaseExecutor db, String sourceType, int sourceId) async {
    await db.delete('journal_entries', where: 'source_type = ? AND source_id = ?', whereArgs: [sourceType, sourceId]);
  }

  // ───────────────── قوالب القيود حسب العملية ─────────────────

  /// عملية يدوية: إيراد / مصروف / رأس مال / مسحوبات.
  static Future<void> postTxn(DatabaseExecutor db,
      {required int id, required String type, required String category, required int amount, required String date}) async {
    switch (type) {
      case 'income':
        final acc = await ensureCategoryAccount(db, category: category, income: true);
        await post(db,
            date: date,
            description: 'إيراد: $category',
            sourceType: 'txn',
            sourceId: id,
            lines: [JLine(Acc.cash, debit: amount), JLine.byId(acc, credit: amount)]);
      case 'expense':
        final acc = await ensureCategoryAccount(db, category: category, income: false);
        await post(db,
            date: date,
            description: 'مصروف: $category',
            sourceType: 'txn',
            sourceId: id,
            lines: [JLine.byId(acc, debit: amount), JLine(Acc.cash, credit: amount)]);
      case 'capital':
        await post(db,
            date: date,
            description: 'إضافة رأس مال',
            sourceType: 'txn',
            sourceId: id,
            lines: [JLine(Acc.cash, debit: amount), JLine(Acc.capital, credit: amount)]);
      case 'withdrawal':
        await post(db,
            date: date,
            description: 'مسحوبات المالك',
            sourceType: 'txn',
            sourceId: id,
            lines: [JLine(Acc.drawings, debit: amount), JLine(Acc.cash, credit: amount)]);
      default:
        throw AppException('نوع العملية غير صحيح');
    }
  }

  /// فاتورة بيع: ذ/النقدية (المدفوع) + ذ/العملاء (المتبقي) ← ح/المبيعات،
  /// وذ/تكلفة البضاعة ← ح/المخزون.
  static Future<void> postSale(DatabaseExecutor db,
      {required int invoiceId, required int number, required int total, required int paid, required int cogs, required String date}) async {
    final remaining = total - paid;
    await post(db,
        date: date,
        description: 'فاتورة بيع #$number',
        sourceType: 'invoice',
        sourceId: invoiceId,
        lines: [
          JLine(Acc.cash, debit: paid, memo: 'مدفوع عند البيع'),
          if (remaining > 0) JLine(Acc.ar, debit: remaining, memo: 'متبقي على العميل'),
          JLine(Acc.salesRev, credit: total),
        ]);
    if (cogs > 0) {
      await post(db,
          date: date,
          description: 'تكلفة بضاعة مباعة - فاتورة #$number',
          sourceType: 'invoice-cogs',
          sourceId: invoiceId,
          lines: [JLine(Acc.cogs, debit: cogs), JLine(Acc.inventory, credit: cogs)]);
    }
  }

  /// فاتورة شراء: ذ/المخزون ← ح/النقدية (المدفوع) + ح/الموردون (المتبقي).
  static Future<void> postPurchase(DatabaseExecutor db,
      {required int purchaseId, required int number, required int total, required int paid, required String date}) async {
    final remaining = total - paid;
    await post(db,
        date: date,
        description: 'فاتورة شراء #$number',
        sourceType: 'purchase',
        sourceId: purchaseId,
        lines: [
          JLine(Acc.inventory, debit: total),
          JLine(Acc.cash, credit: paid, memo: 'مدفوع عند الشراء'),
          if (remaining > 0) JLine(Acc.ap, credit: remaining, memo: 'متبقي للمورد'),
        ]);
  }

  /// مرتجع بيع: ذ/مردودات المبيعات ← ح/النقدية (المسترد) + ح/رصيد دائن للعميل،
  /// وذ/المخزون ← ح/تكلفة البضاعة.
  static Future<void> postSalesReturn(DatabaseExecutor db,
      {required int returnId, required int number, required int total, required int paid, required int cogs, required String date}) async {
    final remaining = total - paid;
    await post(db,
        date: date,
        description: 'مرتجع مبيعات #$number',
        sourceType: 'sreturn',
        sourceId: returnId,
        lines: [
          JLine(Acc.salesRet, debit: total),
          JLine(Acc.cash, credit: paid, memo: 'مبلغ مسترد للعميل'),
          if (remaining > 0) JLine(Acc.customerCredit, credit: remaining, memo: 'رصيد مستحق للعميل'),
        ]);
    if (cogs > 0) {
      await post(db,
          date: date,
          description: 'إرجاع تكلفة - مرتجع #$number',
          sourceType: 'sreturn-cogs',
          sourceId: returnId,
          lines: [JLine(Acc.inventory, debit: cogs), JLine(Acc.cogs, credit: cogs)]);
    }
  }

  /// مرتجع شراء: ذ/النقدية (المسترد) + ذ/مستحقات الموردين ← ح/المخزون.
  static Future<void> postPurchaseReturn(DatabaseExecutor db,
      {required int returnId, required int number, required int total, required int paid, required String date}) async {
    final remaining = total - paid;
    await post(db,
        date: date,
        description: 'مرتجع مشتريات #$number',
        sourceType: 'preturn',
        sourceId: returnId,
        lines: [
          JLine(Acc.cash, debit: paid, memo: 'مبلغ مسترد من المورد'),
          if (remaining > 0) JLine(Acc.supplierClaims, debit: remaining, memo: 'مستحق من المورد'),
          JLine(Acc.inventory, credit: total),
        ]);
  }

  /// إلغاء فاتورة بيع: عكس كامل عبر مردودات المبيعات مع رد المبلغ المحصّل وشطب المتبقي.
  static Future<void> postInvoiceCancellation(DatabaseExecutor db,
      {required int invoiceId, required int number, required int total, required int paidTotal, required int cogs, required String date}) async {
    final remaining = total - paidTotal;
    await post(db,
        date: date,
        description: 'إلغاء فاتورة بيع #$number',
        sourceType: 'inv-cancel',
        sourceId: invoiceId,
        lines: [
          JLine(Acc.salesRet, debit: total),
          JLine(Acc.cash, credit: paidTotal, memo: 'مبلغ مسترد'),
          if (remaining > 0) JLine(Acc.ar, credit: remaining, memo: 'شطب متبقي العميل'),
        ]);
    if (cogs > 0) {
      await post(db,
          date: date,
          description: 'إرجاع تكلفة إلغاء فاتورة #$number',
          sourceType: 'inv-cancel-cogs',
          sourceId: invoiceId,
          lines: [JLine(Acc.inventory, debit: cogs), JLine(Acc.cogs, credit: cogs)]);
    }
  }

  /// دين يدوي على عميل/مورد (غير مرتبط بفاتورة).
  static Future<void> postManualDebt(DatabaseExecutor db,
      {required int id, required String party, required String direction, required int amount, required String date}) async {
    if (party == 'customer') {
      if (direction == 'receivable') {
        await post(db,
            date: date,
            description: 'دين يدوي على عميل',
            sourceType: 'debt',
            sourceId: id,
            lines: [JLine(Acc.ar, debit: amount), JLine(Acc.otherIncome, credit: amount, memo: 'بضاعة/خدمة على الاحتساب')]);
      } else {
        await post(db,
            date: date,
            description: 'رصيد دائن لعميل',
            sourceType: 'debt',
            sourceId: id,
            lines: [JLine(Acc.otherIncome, debit: amount), JLine(Acc.customerCredit, credit: amount)]);
      }
    } else {
      if (direction == 'payable') {
        await post(db,
            date: date,
            description: 'دين يدوي لمورد',
            sourceType: 'sdebt',
            sourceId: id,
            lines: [JLine(Acc.purchRet, debit: amount, memo: 'التزام تجاه المورد'), JLine(Acc.ap, credit: amount)]);
      } else {
        await post(db,
            date: date,
            description: 'مستحق من مورد',
            sourceType: 'sdebt',
            sourceId: id,
            lines: [JLine(Acc.supplierClaims, debit: amount), JLine(Acc.purchRet, credit: amount, memo: 'تخفيض التزام')]);
      }
    }
  }

  /// تسجيل حركة مخزون (سجل كميات موقَّت بمرجع العملية).
  static Future<void> recordStockMoves(DatabaseExecutor db,
      {required List<StockLine> productLines, required String date, required String kind, required String ref}) async {
    final now = _now();
    for (final l in productLines) {
      if (l.productId == null || l.qty == 0) continue;
      await db.insert('stock_moves', {
        'product_id': l.productId,
        'date': date,
        'kind': kind,
        'qty': l.qty,
        'unit_cost': l.unitCost,
        'ref': ref,
        'created_at': now,
      });
    }
  }

  /// حذف حركات مخزون مرتبطة بمرجع عملية (عند تعديل/إلغاء العملية).
  static Future<void> deleteStockMoves(DatabaseExecutor db, String ref) async {
    await db.delete('stock_moves', where: 'ref = ?', whereArgs: [ref]);
  }
}
