import 'package:flutter/material.dart';
import '../core/format.dart';
import '../data/models.dart';
import '../data/repo.dart';
import 'widgets.dart';

Future<void> showTxnSheet(BuildContext context, {required String type, Txn? existing}) {
  return showSheet<void>(context, (c) => _TxnSheet(type: type, existing: existing));
}

class _TxnSheet extends StatefulWidget {
  final String type;
  final Txn? existing;
  const _TxnSheet({required this.type, this.existing});
  @override
  State<_TxnSheet> createState() => _TxnSheetState();
}

class _TxnSheetState extends State<_TxnSheet> {
  final _key = GlobalKey<FormState>();
  final _amount = TextEditingController();
  final _desc = TextEditingController();
  DateTime _date = DateTime.now();
  String? _category;
  List<String> _cats = [];
  bool _saving = false;

  bool get _fixedCategory => widget.type == 'capital' || widget.type == 'withdrawal';
  String get _label => switch (widget.type) {
        'income' => 'إيراد',
        'capital' => 'رأس مال',
        'withdrawal' => 'مسحوبات المالك',
        _ => 'مصروف',
      };

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    if (e != null) {
      _amount.text = Fmt.centsText(e.amount);
      _desc.text = e.description ?? '';
      _date = DateTime.tryParse(e.date) ?? DateTime.now();
      _category = e.category;
    }
    _loadCats();
  }

  Future<void> _loadCats() async {
    if (_fixedCategory) return;
    final cats = await Repo.instance.categoryNames(widget.type);
    if (!mounted) return;
    setState(() {
      _cats = cats;
      if (_category != null && !_cats.contains(_category)) _cats = [..._cats, _category!];
    });
  }

  @override
  void dispose() {
    _amount.dispose();
    _desc.dispose();
    super.dispose();
  }

  Future<void> _addCategory() async {
    final name = await promptText(context, 'تصنيف جديد', 'اسم التصنيف');
    if (name == null || name.isEmpty || !mounted) return;
    final ok = await guard(context, () => Repo.instance.addCategory(name, widget.type));
    if (ok) {
      await _loadCats();
      if (mounted) setState(() => _category = name);
    }
  }

  Future<void> _save() async {
    if (!_key.currentState!.validate()) return;
    setState(() => _saving = true);
    final t = Txn(
      id: widget.existing?.id,
      type: widget.type,
      category: _fixedCategory ? '' : _category!,
      amount: Fmt.parseCents(_amount.text)!,
      date: Fmt.date(_date),
      description: _desc.text,
    );
    final ok = await guard(context, () => Repo.instance.saveTxn(t));
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Form(
        key: _key,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${widget.existing == null ? 'إضافة' : 'تعديل'} $_label',
              style: Theme.of(context).textTheme.titleLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            if (_fixedCategory)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  widget.type == 'capital'
                      ? 'يزيد النقدية وحقوق الملكية، ولا يُحتسب ربحاً ولا إيراداً.'
                      : 'ينقص النقدية وحقوق الملكية، ولا يُحتسب مصروفاً.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              )
            else
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    value: _category,
                    decoration: const InputDecoration(labelText: 'التصنيف'),
                    items: [for (final c in _cats) DropdownMenuItem(value: c, child: Text(c))],
                    onChanged: (v) => setState(() => _category = v),
                    validator: (v) => v == null ? 'اختر التصنيف' : null,
                  ),
                ),
                IconButton(onPressed: _addCategory, icon: const Icon(Icons.add_circle_outline), tooltip: 'تصنيف جديد'),
              ],
            ),
            const SizedBox(height: 12),
            MoneyField(controller: _amount, label: 'المبلغ'),
            const SizedBox(height: 12),
            DateField(value: _date, onChanged: (d) => setState(() => _date = d)),
            const SizedBox(height: 12),
            TextFormField(controller: _desc, decoration: const InputDecoration(labelText: 'الوصف (اختياري)')),
            const SizedBox(height: 16),
            FilledButton(onPressed: _saving ? null : _save, child: const Text('حفظ')),
          ],
        ),
      ),
    );
  }
}

class _AccData {
  final List<Txn> list;
  final List<String> cats;
  _AccData(this.list, this.cats);
}

class AccountsPage extends StatefulWidget {
  const AccountsPage({super.key});
  @override
  State<AccountsPage> createState() => _AccountsPageState();
}

class _AccountsPageState extends State<AccountsPage> {
  DateTimeRange? _range;
  String _type = 'all';
  String? _category;
  String _q = '';

  Future<_AccData> _load() async {
    final r = _range;
    final list = await Repo.instance.txns(
      from: r == null ? null : Fmt.date(r.start),
      to: r == null ? null : Fmt.date(r.end),
      type: _type == 'all' ? null : _type,
      category: _category,
      q: _q,
    );
    return _AccData(list, await Repo.instance.allCategoryNames());
  }

  Future<void> _pickRange() async {
    final r = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      initialDateRange: _range,
    );
    if (r != null) setState(() => _range = r);
  }

  Future<void> _delete(Txn t) async {
    final ok = await confirmDialog(context, 'حذف العملية', 'هل تريد حذف هذه العملية (${Fmt.money(t.amount)})؟');
    if (!ok || !mounted) return;
    await guard(context, () => Repo.instance.deleteTxn(t.id!));
  }

  @override
  Widget build(BuildContext context) {
    final r = _range;
    return Scaffold(
      appBar: AppBar(title: const Text('الحسابات')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: () => showTxnSheet(context, type: 'income'),
                  icon: const Icon(Icons.add),
                  label: const Text('إضافة إيراد'),
                  style: FilledButton.styleFrom(backgroundColor: kGreen),
                ),
                FilledButton.icon(
                  onPressed: () => showTxnSheet(context, type: 'expense'),
                  icon: const Icon(Icons.remove),
                  label: const Text('إضافة مصروف'),
                  style: FilledButton.styleFrom(backgroundColor: kRed),
                ),
                FilledButton.icon(
                  onPressed: () => showTxnSheet(context, type: 'capital'),
                  icon: const Icon(Icons.account_balance),
                  label: const Text('رأس مال'),
                  style: FilledButton.styleFrom(backgroundColor: kNavy),
                ),
                FilledButton.icon(
                  onPressed: () => showTxnSheet(context, type: 'withdrawal'),
                  icon: const Icon(Icons.output),
                  label: const Text('مسحوبات المالك'),
                  style: FilledButton.styleFrom(backgroundColor: kOrange),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: TextField(
              decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'بحث في الوصف أو التصنيف', isDense: true),
              onChanged: (v) => setState(() => _q = v),
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Row(
              children: [
                for (final e in const {'all': 'الكل', 'income': 'إيرادات', 'expense': 'مصروفات', 'capital': 'رأس المال', 'withdrawal': 'مسحوبات'}.entries)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 6),
                    child: ChoiceChip(label: Text(e.value), selected: _type == e.key, onSelected: (_) => setState(() => _type = e.key)),
                  ),
                ActionChip(
                  avatar: const Icon(Icons.date_range, size: 18),
                  label: Text(r == null ? 'كل التواريخ' : '${Fmt.date(r.start)} ← ${Fmt.date(r.end)}'),
                  onPressed: _pickRange,
                ),
                if (r != null)
                  IconButton(onPressed: () => setState(() => _range = null), icon: const Icon(Icons.close), tooltip: 'إزالة الفترة'),
                const SizedBox(width: 6),
                Loader<List<String>>(
                  load: () => Repo.instance.allCategoryNames(),
                  builder: (c, cats) => DropdownButton<String?>(
                    value: cats.contains(_category) ? _category : null,
                    hint: const Text('كل التصنيفات'),
                    underline: const SizedBox.shrink(),
                    items: [
                      const DropdownMenuItem<String?>(value: null, child: Text('كل التصنيفات')),
                      for (final c in cats) DropdownMenuItem<String?>(value: c, child: Text(c)),
                    ],
                    onChanged: (v) => setState(() => _category = v),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Loader<_AccData>(
              depKey: '$_type|$_category|$_q|${_range?.start}|${_range?.end}',
              load: _load,
              builder: (context, data) {
                var inc = 0;
                var exp = 0;
                var cap = 0;
                var wd = 0;
                for (final t in data.list) {
                  switch (t.type) {
                    case 'income':
                      inc += t.amount;
                    case 'expense':
                      exp += t.amount;
                    case 'capital':
                      cap += t.amount;
                    case 'withdrawal':
                      wd += t.amount;
                  }
                }
                return ListView(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
                  children: [
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceAround,
                          children: [
                            _sum('الإيرادات', inc, kGreen),
                            _sum('المصروفات', exp, kRed),
                            _sum('الرصيد', inc - exp, inc - exp >= 0 ? kNavy : kRed),
                          ],
                        ),
                      ),
                    ),
                    if (cap > 0 || wd > 0)
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceAround,
                            children: [
                              _sum('رأس المال', cap, kNavy),
                              _sum('المسحوبات', wd, kOrange),
                              _sum('صافي الحركة', cap - wd, kNavy),
                            ],
                          ),
                        ),
                      ),
                    if (data.list.isEmpty)
                      const SizedBox(height: 260, child: EmptyState(icon: Icons.account_balance_wallet_outlined, text: 'لا توجد عمليات مطابقة.\nأضف إيراداً أو مصروفاً من الأزرار أعلاه.'))
                    else
                      for (final t in data.list) _tile(t),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _sum(String label, int v, Color c) => Column(
        children: [
          Text(label, style: Theme.of(context).textTheme.labelMedium),
          const SizedBox(height: 4),
          Text(Fmt.money(v), style: TextStyle(color: c, fontWeight: FontWeight.bold)),
        ],
      );

  Widget _tile(Txn t) {
    final income = t.type == 'income' || t.type == 'capital';
    final color = switch (t.type) {
      'income' => kGreen,
      'capital' => kNavy,
      'withdrawal' => kOrange,
      _ => kRed,
    };
    return Card(
      child: ListTile(
        onTap: () => showTxnSheet(context, type: t.type, existing: t),
        leading: CircleAvatar(
          backgroundColor: color.withOpacity(0.14),
          child: Icon(income ? Icons.arrow_downward : Icons.arrow_upward, color: color),
        ),
        title: Text(t.type == 'capital' ? 'رأس مال' : (t.type == 'withdrawal' ? 'مسحوبات المالك' : t.category)),
        subtitle: Text([t.date, if ((t.description ?? '').isNotEmpty) t.description!].join(' • ')),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('${income ? '+' : '-'}${Fmt.money(t.amount)}', style: TextStyle(color: color, fontWeight: FontWeight.bold)),
            IconButton(onPressed: () => _delete(t), icon: const Icon(Icons.delete_outline), tooltip: 'حذف'),
          ],
        ),
      ),
    );
  }
}
