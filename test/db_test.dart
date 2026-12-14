import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:daftar/data/analytics.dart';
import 'package:daftar/data/db.dart';
import 'package:daftar/data/models.dart';
import 'package:daftar/data/repo.dart';

Future<void> _tx(String type, int amount, {String category = 'خدمات', String date = '2026-01-10'}) =>
    Repo.instance.saveTxn(Txn(type: type, category: category, amount: amount, date: date));

Future<int> _product({int cost = 600, int price = 1000, double qty = 10}) async {
  await Repo.instance.saveProduct(Product(name: 'منتج', cost: cost, price: price, qty: qty));
  return (await Repo.instance.products()).first.id!;
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    await AppDb.close();
    AppDb.overridePath = inMemoryDatabasePath;
  });

  tearDown(() async {
    await AppDb.close();
  });

  group('رأس المال', () {
    test('لا يدخل في الإيرادات ولا في صافي الربح', () async {
      await _tx('capital', 1000000, category: '');
      await _tx('income', 50000);
      await _tx('expense', 20000, category: 'إيجار');
      await _tx('withdrawal', 10000, category: '');
      final s = await Analytics.stats();
      expect(s.capital, 1000000);
      expect(s.withdrawals, 10000);
      expect(s.income, 50000);
      expect(s.expenses, 20000);
      expect(s.net, 30000);
    });

    test('لا يمكن تسجيله كإيراد', () async {
      expect(() => _tx('income', 100, category: 'رأس مال'), throwsA(isA<AppException>()));
      expect(() => Repo.instance.addCategory('رأس المال', 'income'), throwsA(isA<AppException>()));
    });

    test('لا يظهر في تجميع التصنيفات ولا في التدفق التشغيلي', () async {
      await _tx('capital', 500000, category: '');
      await _tx('income', 1000);
      final cats = await Analytics.categoryTotals();
      expect(cats.every((c) => c.type == 'income' || c.type == 'expense'), isTrue);
      final flow = await Analytics.flowByKey(monthly: true);
      expect(flow['2026-01']![0], 1000);
    });
  });

  group('المبيعات والمخزون والديون', () {
    test('البيع ينقص المخزون ويحسب المبيعات والتكلفة والربح', () async {
      final pid = await _product();
      await Repo.instance.saveInvoice(InvoiceDraft(
        date: '2026-01-10',
        discount: 0,
        paid: 3000,
        method: 'cash',
        lines: [DraftLine(productId: pid, name: 'منتج', qty: 3, unitPrice: 1000, unitCost: 600)],
      ));
      expect((await Repo.instance.product(pid))!.qty, 7);
      final s = await Analytics.stats();
      expect(s.sales, 3000);
      expect(s.cogs, 1800);
      expect(s.net, 1200);
    });

    test('لا يسمح بكمية سالبة في المخزون', () async {
      final pid = await _product(qty: 2);
      expect(
        () => Repo.instance.saveInvoice(InvoiceDraft(
          date: '2026-01-10',
          discount: 0,
          paid: 5000,
          method: 'cash',
          lines: [DraftLine(productId: pid, name: 'منتج', qty: 5, unitPrice: 1000, unitCost: 600)],
        )),
        throwsA(isA<AppException>()),
      );
      expect((await Repo.instance.product(pid))!.qty, 2);
    });

    test('تسديد الدين لا يُحتسب إيراداً ولا يغيّر الربح', () async {
      final pid = await _product();
      final cid = await Repo.instance.saveCustomer(Customer(name: 'عميل'));
      final inv = await Repo.instance.saveInvoice(InvoiceDraft(
        customerId: cid,
        date: '2026-01-10',
        discount: 0,
        paid: 400,
        method: 'credit',
        lines: [DraftLine(productId: pid, name: 'منتج', qty: 1, unitPrice: 1000, unitCost: 600)],
      ));
      expect(await Analytics.debtTotal('receivable'), 600);
      final before = await Analytics.stats();
      await Repo.instance.addInvoicePayment(invoiceId: inv, amount: 600, date: '2026-01-11');
      expect(await Analytics.debtTotal('receivable'), 0);
      final after = await Analytics.stats();
      expect(after.income, before.income);
      expect(after.net, before.net);
    });
  });

  group('النسخ الاحتياطي', () {
    test('تصدير ثم استعادة يعيد نفس الأرقام', () async {
      await _tx('capital', 70000, category: '');
      await _tx('income', 5000);
      final json = jsonDecode(jsonEncode(await AppDb.exportAll('SYP'))) as Map<String, dynamic>;
      await AppDb.clearAll();
      expect((await Analytics.stats()).capital, 0);
      await AppDb.importAll(json);
      final s = await Analytics.stats();
      expect(s.capital, 70000);
      expect(s.income, 5000);
    });

    test('نسخة قديمة v1 تُحوَّل: «رأس مال» يصبح capital', () async {
      await AppDb.importAll({
        'app': 'daftar',
        'version': 1,
        'data': {
          'categories': [
            {'id': 1, 'name': 'رأس مال', 'type': 'income'},
            {'id': 2, 'name': 'خدمات', 'type': 'income'},
          ],
          'transactions': [
            {'id': 1, 'type': 'income', 'category': 'رأس مال', 'amount': 5000, 'date': '2026-01-01', 'description': '', 'created_at': 'x'},
            {'id': 2, 'type': 'income', 'category': 'خدمات', 'amount': 700, 'date': '2026-01-02', 'description': '', 'created_at': 'x'},
          ],
        },
      });
      final s = await Analytics.stats();
      expect(s.capital, 5000);
      expect(s.income, 700);
      expect(await Repo.instance.categoryNames('income'), isNot(contains('رأس مال')));
    });

    test('نسخة غير صالحة تُرفض ولا تمس البيانات الحالية', () async {
      await _tx('income', 1234);
      expect(
        () => AppDb.importAll({
          'app': 'daftar',
          'version': 2,
          'data': {
            'transactions': [
              {'id': 1, 'type': 'income', 'category': 'خدمات', 'amount': -5, 'date': '2026-01-01', 'description': '', 'created_at': 'x'},
            ],
          },
        }),
        throwsA(isA<AppException>()),
      );
      expect((await Analytics.stats()).income, 1234);
      expect(() => AppDb.importAll({'app': 'other', 'data': {}}), throwsA(isA<AppException>()));
      expect(() => AppDb.importAll({'app': 'daftar', 'version': 99, 'data': {}}), throwsA(isA<AppException>()));
    });
  });

  group('ترحيل قاعدة قديمة', () {
    test('v1 → v2 يحفظ البيانات وينقل رأس المال وينشئ نسخة أمان', () async {
      final dir = Directory.systemTemp.createTempSync('daftar_mig');
      final path = '${dir.path}/daftar.db';
      final old = await databaseFactoryFfi.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (db, _) async {
            await db.execute("CREATE TABLE categories(id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, type TEXT NOT NULL CHECK(type IN ('income','expense')), UNIQUE(name, type))");
            await db.execute("CREATE TABLE transactions(id INTEGER PRIMARY KEY AUTOINCREMENT, type TEXT NOT NULL CHECK(type IN ('income','expense')), category TEXT NOT NULL, amount INTEGER NOT NULL CHECK(amount > 0), date TEXT NOT NULL, description TEXT, created_at TEXT NOT NULL)");
            await db.execute('CREATE INDEX idx_tx_date ON transactions(date)');
            await db.insert('categories', {'name': 'رأس مال', 'type': 'income'});
            await db.insert('categories', {'name': 'خدمات', 'type': 'income'});
            await db.insert('transactions', {'type': 'income', 'category': 'رأس مال', 'amount': 9000, 'date': '2025-12-01', 'created_at': 'x'});
            await db.insert('transactions', {'type': 'income', 'category': 'خدمات', 'amount': 300, 'date': '2025-12-02', 'created_at': 'x'});
            await db.insert('transactions', {'type': 'expense', 'category': 'إيجار', 'amount': 100, 'date': '2025-12-03', 'created_at': 'x'});
          },
        ),
      );
      await old.close();

      await AppDb.close();
      AppDb.overridePath = path;
      final db = await AppDb.get();
      final rows = await db.query('transactions', orderBy: 'id');
      expect(rows.map((r) => r['type']).toList(), ['capital', 'income', 'expense']);
      expect(rows.map((r) => r['amount']).toList(), [9000, 300, 100]);
      final cats = await db.query('categories', where: "type = 'income'");
      expect(cats.map((r) => r['name']), isNot(contains('رأس مال')));
      expect(File('$path.v1.bak').existsSync(), isTrue);
      await db.insert('transactions', {'type': 'withdrawal', 'category': 'مسحوبات المالك', 'amount': 5, 'date': '2025-12-04', 'created_at': 'x'});

      await AppDb.close();
      dir.deleteSync(recursive: true);
    });
  });

  group('المشتريات والتكلفة المرجحة', () {
    test('الشراء يحدّث الكمية والتكلفة بالمتوسط المرجح المتحرك', () async {
      final pid = await _product(); // 10 × 600
      final sid = await Repo.instance.saveSupplier(Supplier(name: 'مورد'));
      await Repo.instance.savePurchase(PurchaseDraft(
        supplierId: sid,
        date: '2026-01-10',
        discount: 0,
        paid: 5000,
        method: 'cash',
        lines: [DraftPurchaseLine(productId: pid, name: 'منتج', qty: 10, unitCost: 800)],
      ));
      final p = (await Repo.instance.product(pid))!;
      expect(p.qty, 20);
      expect(p.cost, 700); // (10×600 + 10×800) / 20
      expect(await Analytics.supplierDebtTotal('payable'), 3000);
    });

    test('تسديد المورد يقلل الدين ولا يغيّر صافي الربح', () async {
      final pid = await _product();
      final sid = await Repo.instance.saveSupplier(Supplier(name: 'مورد'));
      final pur = await Repo.instance.savePurchase(PurchaseDraft(
        supplierId: sid,
        date: '2026-01-10',
        discount: 0,
        paid: 0,
        method: 'credit',
        lines: [DraftPurchaseLine(productId: pid, name: 'منتج', qty: 5, unitCost: 600)],
      ));
      expect(await Analytics.supplierDebtTotal('payable'), 3000);
      final before = await Analytics.stats();
      await Repo.instance.addPurchasePayment(purchaseId: pur, amount: 3000, date: '2026-01-11');
      expect(await Analytics.supplierDebtTotal('payable'), 0);
      final after = await Analytics.stats();
      expect(after.net, before.net);
      expect(after.income, before.income);
    });

    test('لا يسمح بدفع أكبر من إجمالي فاتورة الشراء', () {
      final sid = Repo.instance.saveSupplier(Supplier(name: 'مورد'));
      expect(
        sid.then((id) => Repo.instance.savePurchase(PurchaseDraft(
              supplierId: id,
              date: '2026-01-10',
              discount: 0,
              paid: 99999,
              method: 'cash',
              lines: [DraftPurchaseLine(name: 'صنف', qty: 1, unitCost: 100)],
            ))),
        throwsA(isA<AppException>()),
      );
    });
  });

  group('القيود المحاسبية', () {
    test('كل قيود اليومية متوازنة وميزانية المراجعة متسقة', () async {
      await _tx('capital', 100000, category: '');
      await _tx('income', 5000);
      await _tx('expense', 2000, category: 'إيجار');
      await _tx('withdrawal', 1000, category: '');
      final pid = await _product();
      final cid = await Repo.instance.saveCustomer(Customer(name: 'عميل'));
      await Repo.instance.saveInvoice(InvoiceDraft(
        customerId: cid,
        date: '2026-01-10',
        discount: 0,
        paid: 3000,
        method: 'credit',
        lines: [DraftLine(productId: pid, name: 'منتج', qty: 3, unitPrice: 1000, unitCost: 600)],
      ));
      final sid = await Repo.instance.saveSupplier(Supplier(name: 'مورد'));
      await Repo.instance.savePurchase(PurchaseDraft(
        supplierId: sid,
        date: '2026-01-10',
        discount: 0,
        paid: 2000,
        method: 'cash',
        lines: [DraftPurchaseLine(productId: pid, name: 'منتج', qty: 5, unitCost: 600)],
      ));

      final entries = await Repo.instance.journal();
      expect(entries, isNotEmpty);
      for (final e in entries) {
        expect(e.balanced, isTrue, reason: 'قيد غير متوازن: ${e.description}');
      }
      final trial = await Repo.instance.trialBalance();
      final d = trial.fold<int>(0, (a, r) => a + r.debit);
      final c = trial.fold<int>(0, (a, r) => a + r.credit);
      expect(d, c);
      // النقدية: 100000 + 5000 − 2000 − 1000 + 3000 − 2000
      expect(await Analytics.cashBalance(), 103000);
    });

    test('رأس المال ليس إيراداً والمسحوبات ليست مصروفاً', () async {
      await _tx('capital', 50000, category: '');
      await _tx('withdrawal', 3000, category: '');
      final accounts = await Repo.instance.accounts();
      final revenue = accounts.where((a) => a.type == 'revenue').map((a) => a.name).toList();
      final expense = accounts.where((a) => a.type == 'expense').map((a) => a.name).toList();
      final equity = accounts.where((a) => a.type == 'equity').map((a) => a.name).toList();
      expect(revenue, isNot(contains('رأس المال')));
      expect(expense, isNot(contains('مسحوبات المالك')));
      expect(equity, contains('رأس المال'));
      expect(equity, contains('مسحوبات المالك'));
    });
  });

  group('إلغاء فاتورة البيع', () {
    test('الإلغاء يرجع المخزون ويرد المحصّل ويشطب المتبقي ويبقي التاريخ', () async {
      await _tx('capital', 50000, category: '');
      final pid = await _product();
      final cid = await Repo.instance.saveCustomer(Customer(name: 'عميل'));
      final inv = await Repo.instance.saveInvoice(InvoiceDraft(
        customerId: cid,
        date: '2026-01-10',
        discount: 0,
        paid: 1000,
        method: 'credit',
        lines: [DraftLine(productId: pid, name: 'منتج', qty: 2, unitPrice: 1000, unitCost: 600)],
      ));
      expect(await Analytics.debtTotal('receivable'), 1000);
      await Repo.instance.cancelInvoice(inv, date: '2026-01-11');

      expect((await Repo.instance.product(pid))!.qty, 10); // رجوع الكمية
      expect(await Analytics.debtTotal('receivable'), 0); // شطب الدين
      expect((await Analytics.stats()).sales, 0); // لا تُحتسب كمبيعات
      expect(await Analytics.cashBalance(), 50000); // قبض 1000 عند البيع ثم ردّها عند الإلغاء
      final invRow = await Repo.instance.invoiceDetail(inv);
      expect(invRow!.invoice.status, 'cancelled'); // التاريخ محفوظ
      final cancel = await Repo.instance.journal(q: 'إلغاء');
      expect(cancel, isNotEmpty);
      expect(cancel.every((e) => e.balanced), isTrue);
    });

    test('لا يمكن إلغاء الفاتورة مرتين', () async {
      final pid = await _product();
      final inv = await Repo.instance.saveInvoice(InvoiceDraft(
        date: '2026-01-10',
        discount: 0,
        paid: 1000,
        method: 'cash',
        lines: [DraftLine(productId: pid, name: 'منتج', qty: 1, unitPrice: 1000, unitCost: 600)],
      ));
      await Repo.instance.cancelInvoice(inv, date: '2026-01-11');
      expect(() => Repo.instance.cancelInvoice(inv, date: '2026-01-12'), throwsA(isA<AppException>()));
    });
  });

  group('المرتجعات', () {
    test('مرتجع المبيعات يعيد الكمية للمخزون ويرد المبلغ', () async {
      await _tx('capital', 50000, category: '');
      final pid = await _product();
      final cid = await Repo.instance.saveCustomer(Customer(name: 'عميل'));
      await Repo.instance.saveInvoice(InvoiceDraft(
        date: '2026-01-10',
        discount: 0,
        paid: 3000,
        method: 'cash',
        lines: [DraftLine(productId: pid, name: 'منتج', qty: 3, unitPrice: 1000, unitCost: 600)],
      ));
      expect((await Repo.instance.product(pid))!.qty, 7);
      await Repo.instance.saveSalesReturn(
        customerId: cid,
        invoiceId: null,
        date: '2026-01-11',
        paid: 500,
        method: 'cash',
        lines: [DraftLine(productId: pid, name: 'منتج', qty: 1, unitPrice: 1000, unitCost: 600)],
      );
      expect((await Repo.instance.product(pid))!.qty, 8);
      expect(await Analytics.cashBalance(), 52500); // 50000 + 3000 − 500
      expect(await Analytics.debtTotal('payable'), 500); // المتبقي رصيد مستحق للعميل
      final moves = await Repo.instance.stockMoves(pid);
      expect(moves.any((m) => m.kind == 'return_in'), isTrue);
    });

    test('مرتجع المشتريات يخرج الكمية ويسجّل المستحق من المورد', () async {
      final pid = await _product();
      final sid = await Repo.instance.saveSupplier(Supplier(name: 'مورد'));
      final pur = await Repo.instance.savePurchase(PurchaseDraft(
        supplierId: sid,
        date: '2026-01-10',
        discount: 0,
        paid: 8000,
        method: 'cash',
        lines: [DraftPurchaseLine(productId: pid, name: 'منتج', qty: 10, unitCost: 800)],
      ));
      expect((await Repo.instance.product(pid))!.qty, 20);
      await Repo.instance.savePurchaseReturn(
        purchaseId: pur,
        supplierId: sid,
        date: '2026-01-11',
        paid: 0,
        method: 'cash',
        lines: [DraftPurchaseLine(productId: pid, name: 'منتج', qty: 5, unitCost: 800)],
      );
      expect((await Repo.instance.product(pid))!.qty, 15);
      expect(await Analytics.supplierDebtTotal('receivable'), 4000);
    });

    test('لا يسمح بمرتجع شراء بكمية أكبر من المخزون', () async {
      final pid = await _product(qty: 3);
      final sid = await Repo.instance.saveSupplier(Supplier(name: 'مورد'));
      expect(
        () => Repo.instance.savePurchaseReturn(
              purchaseId: null,
              supplierId: sid,
              date: '2026-01-11',
              paid: 0,
              method: 'cash',
              lines: [DraftPurchaseLine(productId: pid, name: 'منتج', qty: 10, unitCost: 500)],
            ),
        throwsA(isA<AppException>()),
      );
      expect((await Repo.instance.product(pid))!.qty, 3);
    });
  });

  group('النسخ الاحتياطي والقيود', () {
    test('تصدير واستعادة يحافظان على القيود وتوازنها والأرصدة', () async {
      await _tx('capital', 80000, category: '');
      await _tx('income', 4000);
      final pid = await _product();
      await Repo.instance.saveInvoice(InvoiceDraft(
        date: '2026-01-10',
        discount: 0,
        paid: 2000,
        method: 'cash',
        lines: [DraftLine(productId: pid, name: 'منتج', qty: 2, unitPrice: 1000, unitCost: 600)],
      ));
      final before = await Analytics.stats();
      final entriesBefore = await Repo.instance.journal();
      final json = jsonDecode(jsonEncode(await AppDb.exportAll('SYP'))) as Map<String, dynamic>;

      await AppDb.clearAll();
      expect(await Repo.instance.journal(), isEmpty);

      await AppDb.importAll(json);
      final after = await Analytics.stats();
      expect(after.capital, before.capital);
      expect(after.sales, before.sales);
      expect(after.net, before.net);
      final entriesAfter = await Repo.instance.journal();
      expect(entriesAfter.length, entriesBefore.length);
      expect(entriesAfter.every((e) => e.balanced), isTrue);
      final trial = await Repo.instance.trialBalance();
      final d = trial.fold<int>(0, (a, r) => a + r.debit);
      final c = trial.fold<int>(0, (a, r) => a + r.credit);
      expect(d, c);
      expect(await Analytics.cashBalance(), 86000); // 80000 + 4000 + 2000
    });

    test('نسخة احتياطية بقيود غير متوازنة تُرفض', () async {
      await _tx('income', 1000);
      final json = jsonDecode(jsonEncode(await AppDb.exportAll('SYP'))) as Map<String, dynamic>;
      // إتلاف قيد عمداً: جعل أحد الأسطر مديناً دون مقابل
      final data = json['data'] as Map<String, dynamic>;
      final lines = (data['journal_lines'] as List).cast<Map<String, dynamic>>();
      if (lines.isNotEmpty) {
        lines.first['debit'] = (lines.first['debit'] as int) + 99999;
      }
      expect(() => AppDb.importAll(json), throwsA(isA<AppException>()));
      expect((await Analytics.stats()).income, 1000); // البيانات الحالية باقية
    });
  });
}
