import 'dart:ui' show Color;

class AppException implements Exception {
  final String message;
  AppException(this.message);
  @override
  String toString() => message;
}

const String kCapitalCategory = 'رأس مال';
const String kWithdrawalCategory = 'مسحوبات المالك';

/// هل الاسم يدل على رأس المال (بصيغتي «رأس مال» و«رأس المال»)؟
bool isCapitalName(String n) {
  final t = n.trim().replaceAll('ـ', '');
  return t == 'رأس مال' || t == 'رأس المال';
}

int asInt(Object? v) => (v as num?)?.toInt() ?? 0;
double asDouble(Object? v) => (v as num?)?.toDouble() ?? 0;

class Product {
  int? id;
  String name;
  String? code;
  String unit;
  int cost;
  int price;
  double qty;
  double minQty;
  Product({this.id, required this.name, this.code, this.unit = 'قطعة', this.cost = 0, this.price = 0, this.qty = 0, this.minQty = 5});
  factory Product.fromMap(Map<String, Object?> m) => Product(
        id: m['id'] as int?,
        name: m['name'] as String,
        code: m['code'] as String?,
        unit: (m['unit'] as String?) ?? 'قطعة',
        cost: asInt(m['cost']),
        price: asInt(m['price']),
        qty: asDouble(m['qty']),
        minQty: asDouble(m['min_qty']),
      );
  bool get low => qty <= minQty;
}

class Customer {
  int? id;
  String name;
  String? phone;
  Customer({this.id, required this.name, this.phone});
  factory Customer.fromMap(Map<String, Object?> m) =>
      Customer(id: m['id'] as int?, name: m['name'] as String, phone: m['phone'] as String?);
}

class CustomerBal {
  final Customer customer;
  final int recv; // المتبقي لي عند العميل
  final int pay; // المتبقي علي للعميل
  CustomerBal(this.customer, this.recv, this.pay);
}

class Supplier {
  int? id;
  String name;
  String? phone;
  Supplier({this.id, required this.name, this.phone});
  factory Supplier.fromMap(Map<String, Object?> m) =>
      Supplier(id: m['id'] as int?, name: m['name'] as String, phone: m['phone'] as String?);
}

class SupplierBal {
  final Supplier supplier;
  final int recv; // دين للمورد عليه (مستحق منه للمتجر)
  final int pay; // دين عليّ للمورد
  SupplierBal(this.supplier, this.recv, this.pay);
}

class Txn {
  int? id;
  String type; // income | expense | capital | withdrawal
  String category;
  int amount;
  String date;
  String? description;
  Txn({this.id, required this.type, required this.category, required this.amount, required this.date, this.description});
  factory Txn.fromMap(Map<String, Object?> m) => Txn(
        id: m['id'] as int?,
        type: m['type'] as String,
        category: m['category'] as String,
        amount: asInt(m['amount']),
        date: m['date'] as String,
        description: m['description'] as String?,
      );
}

class Invoice {
  final int id;
  final int number;
  final int? customerId;
  final String? customerName;
  final String date;
  final int subtotal;
  final int discount;
  final int total;
  final int paid;
  final int extraPaid;
  final String method;
  final String? note;
  final String status; // active | cancelled
  Invoice({
    required this.id,
    required this.number,
    this.customerId,
    this.customerName,
    required this.date,
    required this.subtotal,
    required this.discount,
    required this.total,
    required this.paid,
    required this.extraPaid,
    required this.method,
    this.note,
    this.status = 'active',
  });
  factory Invoice.fromMap(Map<String, Object?> m) => Invoice(
        id: m['id'] as int,
        number: asInt(m['number']),
        customerId: m['customer_id'] as int?,
        customerName: m['customer_name'] as String?,
        date: m['date'] as String,
        subtotal: asInt(m['subtotal']),
        discount: asInt(m['discount']),
        total: asInt(m['total']),
        paid: asInt(m['paid']),
        extraPaid: asInt(m['extra_paid']),
        method: m['method'] as String,
        note: m['note'] as String?,
        status: (m['status'] as String?) ?? 'active',
      );
  bool get cancelled => status == 'cancelled';
  int get paidTotal => paid + extraPaid;
  int get remaining => total - paidTotal;
  /// حالة السداد (paid | partial | unpaid | cancelled)
  String get payStatus => cancelled ? 'cancelled' : (remaining <= 0 ? 'paid' : (paidTotal > 0 ? 'partial' : 'unpaid'));
  String get statusLabel => cancelled
      ? 'ملغاة'
      : (payStatus == 'paid' ? 'مدفوعة' : (payStatus == 'partial' ? 'مدفوعة جزئياً' : 'غير مدفوعة'));
}

class InvoiceItem {
  final int? productId;
  final String name;
  final double qty;
  final int unitPrice;
  final int unitCost;
  final int total;
  InvoiceItem({this.productId, required this.name, required this.qty, required this.unitPrice, required this.unitCost, required this.total});
  factory InvoiceItem.fromMap(Map<String, Object?> m) => InvoiceItem(
        productId: m['product_id'] as int?,
        name: m['name'] as String,
        qty: asDouble(m['qty']),
        unitPrice: asInt(m['unit_price']),
        unitCost: asInt(m['unit_cost']),
        total: asInt(m['total']),
      );
}

class InvoiceDetail {
  final Invoice invoice;
  final List<InvoiceItem> items;
  final int? debtId;
  InvoiceDetail(this.invoice, this.items, this.debtId);
}

class DraftLine {
  final int? productId;
  final String name;
  final double qty;
  final int unitPrice;
  final int unitCost;
  DraftLine({this.productId, required this.name, required this.qty, required this.unitPrice, required this.unitCost});
}

class InvoiceDraft {
  final int? id;
  final int? customerId;
  final String date;
  final int discount;
  final int paid;
  final String method;
  final String? note;
  final List<DraftLine> lines;
  InvoiceDraft({this.id, this.customerId, required this.date, required this.discount, required this.paid, required this.method, this.note, required this.lines});
}

class PurchaseInvoice {
  final int id;
  final int number;
  final int? supplierId;
  final String? supplierName;
  final String date;
  final int subtotal;
  final int discount;
  final int total;
  final int paid;
  final int extraPaid;
  final String method;
  final String? note;
  final String status;
  PurchaseInvoice({
    required this.id,
    required this.number,
    this.supplierId,
    this.supplierName,
    required this.date,
    required this.subtotal,
    required this.discount,
    required this.total,
    required this.paid,
    required this.extraPaid,
    required this.method,
    this.note,
    this.status = 'active',
  });
  factory PurchaseInvoice.fromMap(Map<String, Object?> m) => PurchaseInvoice(
        id: m['id'] as int,
        number: asInt(m['number']),
        supplierId: m['supplier_id'] as int?,
        supplierName: m['supplier_name'] as String?,
        date: m['date'] as String,
        subtotal: asInt(m['subtotal']),
        discount: asInt(m['discount']),
        total: asInt(m['total']),
        paid: asInt(m['paid']),
        extraPaid: asInt(m['extra_paid']),
        method: m['method'] as String,
        note: m['note'] as String?,
        status: (m['status'] as String?) ?? 'active',
      );
  bool get cancelled => status == 'cancelled';
  int get paidTotal => paid + extraPaid;
  int get remaining => total - paidTotal;
  /// حالة السداد (paid | partial | unpaid | cancelled)
  String get payStatus => cancelled ? 'cancelled' : (remaining <= 0 ? 'paid' : (paidTotal > 0 ? 'partial' : 'unpaid'));
  String get statusLabel => cancelled
      ? 'ملغاة'
      : (payStatus == 'paid' ? 'مدفوعة' : (payStatus == 'partial' ? 'مدفوعة جزئياً' : 'غير مدفوعة'));
}

class PurchaseItem {
  final int? productId;
  final String name;
  final double qty;
  final int unitCost;
  final int total;
  PurchaseItem({this.productId, required this.name, required this.qty, required this.unitCost, required this.total});
  factory PurchaseItem.fromMap(Map<String, Object?> m) => PurchaseItem(
        productId: m['product_id'] as int?,
        name: m['name'] as String,
        qty: asDouble(m['qty']),
        unitCost: asInt(m['unit_cost']),
        total: asInt(m['total']),
      );
}

class PurchaseDetail {
  final PurchaseInvoice purchase;
  final List<PurchaseItem> items;
  final int? debtId;
  PurchaseDetail(this.purchase, this.items, this.debtId);
}

class DraftPurchaseLine {
  final int? productId;
  final String name;
  final double qty;
  final int unitCost;
  DraftPurchaseLine({this.productId, required this.name, required this.qty, required this.unitCost});
}

class PurchaseDraft {
  final int? id;
  final int? supplierId;
  final String date;
  final int discount;
  final int paid;
  final String method;
  final String? note;
  final List<DraftPurchaseLine> lines;
  PurchaseDraft({this.id, this.supplierId, required this.date, required this.discount, required this.paid, required this.method, this.note, required this.lines});
}

class LedgerEntry {
  final String kind; // invoice | debt | payment | purchase | pdebt | ppayment
  final int id;
  final String date;
  final String createdAt;
  final String title;
  final int amount;
  final int extra;
  final String? sub;
  final String direction; // receivable | payable
  final int? invoiceId;
  final int? purchaseId;
  LedgerEntry({required this.kind, required this.id, required this.date, required this.createdAt, required this.title, required this.amount, this.extra = 0, this.sub, required this.direction, this.invoiceId, this.purchaseId});
}

class RecentOp {
  final String kind; // sale | purchase | income | expense | capital | withdrawal | pay_in | pay_out | sreturn | preturn
  final int amount;
  final String date;
  final String ref;
  RecentOp(this.kind, this.amount, this.date, this.ref);
}

class Bucket {
  final String label;
  final int income;
  final int expense;
  Bucket(this.label, this.income, this.expense);
}

class Stats {
  int sales = 0;
  int invoiceCount = 0;
  int cogs = 0;
  int purchases = 0;
  int purchaseCount = 0;
  int income = 0; // إيرادات تشغيلية أخرى (بدون رأس المال)
  int expenses = 0;
  int capital = 0; // رأس المال المضاف: حقوق ملكية وليس ربحاً
  int withdrawals = 0; // مسحوبات المالك: ليست مصروفاً
  int get gross => sales - cogs;
  int get net => sales - cogs + income - expenses;
}

class ChartPoint {
  final String label;
  final List<double> values;
  final Color? color;
  ChartPoint(this.label, this.values, {this.color});
}

// ─────────────────────────── الحسابات والقيود ───────────────────────────

class Account {
  final int id;
  final String code;
  final String name;
  final String type; // asset | liability | equity | revenue | expense
  final int? parentId;
  final bool system;
  Account({required this.id, required this.code, required this.name, required this.type, this.parentId, this.system = false});
  factory Account.fromMap(Map<String, Object?> m) => Account(
        id: m['id'] as int,
        code: m['code'] as String,
        name: m['name'] as String,
        type: m['type'] as String,
        parentId: m['parent_id'] as int?,
        system: (m['system'] as int?) == 1,
      );
}

class JournalLine {
  final int id;
  final int accountId;
  final String accountCode;
  final String accountName;
  final int debit;
  final int credit;
  final String? memo;
  JournalLine({required this.id, required this.accountId, required this.accountCode, required this.accountName, required this.debit, required this.credit, this.memo});
}

class JournalEntry {
  final int id;
  final int number;
  final String date;
  final String description;
  final String sourceType;
  final int sourceId;
  final List<JournalLine> lines;
  JournalEntry({required this.id, required this.number, required this.date, required this.description, required this.sourceType, required this.sourceId, required this.lines});
  int get totalDebit => lines.fold(0, (a, l) => a + l.debit);
  int get totalCredit => lines.fold(0, (a, l) => a + l.credit);
  bool get balanced => totalDebit == totalCredit;
}

class TrialRow {
  final Account account;
  final int debit;
  final int credit;
  TrialRow(this.account, this.debit, this.credit);
}

class StockMove {
  final int id;
  final String date;
  final String kind; // sale | purchase | return_in | return_out | adjust_in | adjust_out | cancel_in
  final double qty; // موجب = دخول، سالب = خروج
  final int unitCost;
  final String? ref;
  final String? note;
  StockMove({required this.id, required this.date, required this.kind, required this.qty, required this.unitCost, this.ref, this.note});
  factory StockMove.fromMap(Map<String, Object?> m) => StockMove(
        id: m['id'] as int,
        date: m['date'] as String,
        kind: m['kind'] as String,
        qty: asDouble(m['qty']),
        unitCost: asInt(m['unit_cost']),
        ref: m['ref'] as String?,
        note: m['note'] as String?,
      );
}
