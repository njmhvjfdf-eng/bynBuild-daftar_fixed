import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../core/app_state.dart';
import '../core/format.dart';
import '../data/db.dart';
import '../data/models.dart';
import '../services/export.dart';
import 'widgets.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  Future<void> _changeCurrency(BuildContext context, CurrencyDef nc) async {
    final state = context.read<AppState>();
    final old = Fmt.currency;
    if (nc.code == old.code) return;
    final empty = await AppDb.isEmpty();
    if (!context.mounted) return;
    if (empty) {
      await state.setCurrency(nc);
      return;
    }
    final choice = await showDialog<_CurrencyChoice>(context: context, builder: (c) => _CurrencyDialog(from: old, to: nc));
    if (choice == null || !context.mounted) return;
    final ok = await guard(context, () async {
      if (choice.rate != null) await AppDb.convertMoney(choice.rate!);
      await state.setCurrency(nc);
    });
    if (ok && context.mounted) {
      showMsg(context, choice.rate != null ? 'تم تحويل المبالغ إلى ${nc.name}' : 'تم تغيير رمز العملة إلى ${nc.name} دون تحويل المبالغ');
    }
  }

  Future<bool> _setupPin(BuildContext context) async {
    final state = context.read<AppState>();
    if (state.hasPin) {
      final current = await _pinDialog(context, 'أدخل الرمز الحالي');
      if (current == null) return false;
      if (!state.verifyPin(current)) {
        if (context.mounted) showMsg(context, 'الرمز الحالي غير صحيح', error: true);
        return false;
      }
    }
    final pin = await _pinDialog(context, 'رمز PIN جديد (4-8 أرقام)');
    if (pin == null) return false;
    final confirm = await _pinDialog(context, 'أكد رمز PIN');
    if (confirm == null) return false;
    if (pin != confirm) {
      if (context.mounted) showMsg(context, 'الرمزان غير متطابقين', error: true);
      return false;
    }
    try {
      await state.setPin(pin);
      return true;
    } catch (e) {
      if (context.mounted) showMsg(context, 'رمز غير صالح: يجب أن يكون من 4 إلى 8 أرقام', error: true);
      return false;
    }
  }

  Future<String?> _pinDialog(BuildContext context, String title) {
    final ctl = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: ctl,
          autofocus: true,
          obscureText: true,
          keyboardType: TextInputType.number,
          maxLength: 8,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: const InputDecoration(labelText: 'رمز PIN'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(c, ctl.text), child: const Text('تأكيد')),
        ],
      ),
    );
  }

  Future<void> _backup(BuildContext context) async {
    await guard(context, () async {
      final json = await AppDb.exportAll(Fmt.currency.code);
      await ExportService.shareBackup(json);
    });
  }

  Future<void> _restore(BuildContext context) async {
    final state = context.read<AppState>();
    Map<String, dynamic>? json;
    final ok1 = await guard(context, () async {
      final res = await FilePicker.platform.pickFiles(type: FileType.any, withData: true);
      if (res == null || res.files.isEmpty) return;
      final f = res.files.single;
      List<int>? bytes = f.bytes;
      if (bytes == null && f.path != null) bytes = await File(f.path!).readAsBytes();
      if (bytes == null) throw AppException('تعذّرت قراءة الملف');
      try {
        final decoded = jsonDecode(utf8.decode(bytes));
        if (decoded is! Map<String, dynamic>) throw const FormatException();
        json = decoded;
      } on FormatException {
        throw AppException('الملف ليس نسخة احتياطية صالحة (JSON غير صحيح)');
      }
    });
    if (!ok1 || json == null || !context.mounted) return;
    final data = json!;
    final confirmed = await confirmDialog(
      context,
      'استعادة نسخة احتياطية',
      'سيتم استبدال جميع البيانات الحالية بمحتوى النسخة الاحتياطية. هل تريد المتابعة؟',
      confirmText: 'استعادة',
    );
    if (!confirmed || !context.mounted) return;
    final ok = await guard(context, () async {
      await AppDb.importAll(data);
      final code = data['currency'];
      final match = kCurrencies.where((c) => c.code == code);
      if (match.isNotEmpty) {
        await state.setCurrency(match.first);
      } else {
        state.bump();
      }
    });
    if (ok && context.mounted) showMsg(context, 'تمت استعادة البيانات بنجاح');
  }

  Future<void> _clear(BuildContext context) async {
    final state = context.read<AppState>();
    final go = await showDialog<bool>(context: context, builder: (c) => const _ClearDialog());
    if (go != true || !context.mounted) return;
    final ok = await guard(context, () async {
      await AppDb.clearAll();
      state.bump();
    });
    if (ok && context.mounted) showMsg(context, 'تم مسح جميع البيانات');
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return Scaffold(
      appBar: AppBar(title: const Text('الإعدادات')),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          const SectionTitle('العملة الأساسية'),
          Card(
            child: Column(
              children: [
                for (final c in kCurrencies)
                  RadioListTile<String>(
                    value: c.code,
                    groupValue: state.currency.code,
                    title: Text('${c.name} (${c.symbol})'),
                    onChanged: (_) => _changeCurrency(context, c),
                  ),
              ],
            ),
          ),
          const SectionTitle('قفل التطبيق'),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: Icon(state.hasPin ? Icons.lock_outline : Icons.lock_open_outlined),
                  title: Text(state.hasPin ? 'تغيير رمز PIN' : 'تفعيل قفل PIN'),
                  subtitle: Text(state.hasPin ? 'يطلب الرمز عند فتح التطبيق' : 'حماية إضافية لبياناتك المحلية'),
                  onTap: () async {
                    final ok = await _setupPin(context);
                    if (ok && context.mounted) showMsg(context, state.hasPin ? 'تم تفعيل القفل' : 'تم تغيير الرمز');
                  },
                ),
                if (state.hasPin)
                  ListTile(
                    leading: const Icon(Icons.lock_open, color: kRed),
                    title: const Text('إلغاء القفل', style: TextStyle(color: kRed)),
                    onTap: () async {
                      final ok = await confirmDialog(context, 'إلغاء القفل', 'سيتم إيقاف طلب رمز PIN عند فتح التطبيق.', confirmText: 'إلغاء القفل');
                      if (ok) await context.read<AppState>().removePin();
                    },
                  ),
              ],
            ),
          ),
          const SectionTitle('المظهر'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: SegmentedButton<ThemeMode>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: ThemeMode.light, label: Text('فاتح'), icon: Icon(Icons.light_mode_outlined)),
                  ButtonSegment(value: ThemeMode.dark, label: Text('داكن'), icon: Icon(Icons.dark_mode_outlined)),
                  ButtonSegment(value: ThemeMode.system, label: Text('النظام'), icon: Icon(Icons.phone_android)),
                ],
                selected: {state.themeMode},
                onSelectionChanged: (v) => state.setTheme(v.first),
              ),
            ),
          ),
          const SectionTitle('النسخ الاحتياطي'),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.upload_file_outlined),
                  title: const Text('تصدير نسخة احتياطية كاملة (JSON)'),
                  subtitle: const Text('احفظ الملف في مكان آمن أو شاركه مع نفسك'),
                  onTap: () => _backup(context),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.restore),
                  title: const Text('استعادة من نسخة احتياطية'),
                  subtitle: const Text('يستبدل البيانات الحالية'),
                  onTap: () => _restore(context),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.delete_forever_outlined, color: kRed),
                  title: const Text('مسح جميع البيانات', style: TextStyle(color: kRed)),
                  subtitle: const Text('لا يمكن التراجع عن هذا الإجراء'),
                  onTap: () => _clear(context),
                ),
              ],
            ),
          ),
          const SectionTitle('حول التطبيق'),
          const Card(
            child: ListTile(
              leading: Icon(Icons.menu_book_outlined),
              title: Text('دفتر - المحاسب الشخصي وإدارة المتاجر'),
              subtitle: Text('الإصدار 2.0.0 • جميع البيانات محفوظة على جهازك ويعمل دون إنترنت'),
            ),
          ),
        ],
      ),
    );
  }
}

class _CurrencyChoice {
  final double? rate; // null = تغيير الرمز فقط
  _CurrencyChoice(this.rate);
}

class _CurrencyDialog extends StatefulWidget {
  final CurrencyDef from;
  final CurrencyDef to;
  const _CurrencyDialog({required this.from, required this.to});
  @override
  State<_CurrencyDialog> createState() => _CurrencyDialogState();
}

class _CurrencyDialogState extends State<_CurrencyDialog> {
  final _rate = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _rate.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('تغيير العملة'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('لديك بيانات مسجلة بعملة ${widget.from.name}. لن يتم أي تحويل تلقائي. اختر:'),
            const SizedBox(height: 8),
            const Text('• تحويل المبالغ: أدخل سعر الصرف لتُضرب جميع المبالغ المسجلة به.'),
            const Text('• تغيير الرمز فقط: تبقى الأرقام كما هي ويتغير رمز العملة.'),
            const SizedBox(height: 12),
            TextField(
              controller: _rate,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: '1 ${widget.from.code} = ؟ ${widget.to.code}',
                errorText: _error,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
        TextButton(onPressed: () => Navigator.pop(context, _CurrencyChoice(null)), child: const Text('تغيير الرمز فقط')),
        FilledButton(
          onPressed: () {
            final v = double.tryParse(Fmt.digits(_rate.text.trim()));
            if (v == null || v <= 0 || v > 1e9) {
              setState(() => _error = 'أدخل سعر صرف صحيحاً أكبر من صفر');
              return;
            }
            Navigator.pop(context, _CurrencyChoice(v));
          },
          child: const Text('تحويل المبالغ'),
        ),
      ],
    );
  }
}

class _ClearDialog extends StatefulWidget {
  const _ClearDialog();
  @override
  State<_ClearDialog> createState() => _ClearDialogState();
}

class _ClearDialogState extends State<_ClearDialog> {
  final _ctl = TextEditingController();

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('مسح جميع البيانات'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('سيتم حذف جميع المنتجات والفواتير والعملاء والديون والعمليات المالية نهائياً. يُنصح بتصدير نسخة احتياطية أولاً.'),
          const SizedBox(height: 12),
          TextField(
            controller: _ctl,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(labelText: 'اكتب كلمة «حذف» للتأكيد'),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: kRed),
          onPressed: _ctl.text.trim() == 'حذف' ? () => Navigator.pop(context, true) : null,
          child: const Text('مسح نهائياً'),
        ),
      ],
    );
  }
}
