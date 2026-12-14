import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../core/app_state.dart';
import '../core/format.dart';
import '../core/l10n.dart';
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
      showMsg(context, L10n.tr(choice.rate != null ? 'set_currency_converted' : 'set_currency_changed').replaceAll('{name}', nc.name));
    }
  }

  Future<bool> _setupPin(BuildContext context) async {
    final state = context.read<AppState>();
    if (state.hasPin) {
      final current = await _pinDialog(context, L10n.tr('set_pin_current'));
      if (current == null) return false;
      if (!state.verifyPin(current)) {
        if (context.mounted) showMsg(context, L10n.tr('set_pin_wrong_current'), error: true);
        return false;
      }
    }
    final pin = await _pinDialog(context, L10n.tr('set_pin_new'));
    if (pin == null) return false;
    final confirm = await _pinDialog(context, L10n.tr('set_pin_confirm'));
    if (confirm == null) return false;
    if (pin != confirm) {
      if (context.mounted) showMsg(context, L10n.tr('set_pin_mismatch'), error: true);
      return false;
    }
    try {
      await state.setPin(pin);
      return true;
    } catch (e) {
      if (context.mounted) showMsg(context, L10n.tr('set_pin_invalid'), error: true);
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
          decoration: InputDecoration(labelText: L10n.tr('set_pin')),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: Text(L10n.tr('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(c, ctl.text), child: Text(L10n.tr('confirm'))),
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
      if (bytes == null) throw AppException(L10n.isAr ? 'تعذّرت قراءة الملف' : 'Could not read the file');
      try {
        final decoded = jsonDecode(utf8.decode(bytes));
        if (decoded is! Map<String, dynamic>) throw const FormatException();
        json = decoded;
      } on FormatException {
        throw AppException(L10n.isAr ? 'الملف ليس نسخة احتياطية صالحة (JSON غير صحيح)' : 'The file is not a valid backup (invalid JSON)');
      }
    });
    if (!ok1 || json == null || !context.mounted) return;
    final data = json!;
    final confirmed = await confirmDialog(
      context,
      L10n.tr('set_restore_title'),
      L10n.tr('set_restore_msg'),
      confirmTextKey: 'set_restore_btn',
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
    if (ok && context.mounted) showMsg(context, L10n.tr('set_restored'));
  }

  Future<void> _clear(BuildContext context) async {
    final state = context.read<AppState>();
    final go = await showDialog<bool>(context: context, builder: (c) => const _ClearDialog());
    if (go != true || !context.mounted) return;
    final ok = await guard(context, () async {
      await AppDb.clearAll();
      state.bump();
    });
    if (ok && context.mounted) showMsg(context, L10n.tr('set_cleared'));
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return Scaffold(
      appBar: appBar(context, 'set_title'),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          // ── اللغة ──
          TSectionTitle('set_language'),
          AppCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              children: [
                RadioListTile<AppLang>(
                  value: AppLang.ar,
                  groupValue: L10n.lang,
                  title: Text(L10n.tr('set_arabic')),
                  subtitle: Text(L10n.isAr ? 'واجهات عربية باتجاه من اليمين إلى اليسار' : 'Arabic interface with right-to-left direction'),
                  onChanged: (_) => state.setLang(AppLang.ar),
                ),
                const Divider(height: 1),
                RadioListTile<AppLang>(
                  value: AppLang.en,
                  groupValue: L10n.lang,
                  title: const Text('English'),
                  subtitle: Text(L10n.isAr ? 'واجهات إنجليزية باتجاه من اليسار إلى اليمين' : 'English interface with left-to-right direction'),
                  onChanged: (_) => state.setLang(AppLang.en),
                ),
              ],
            ),
          ),
          // ── العملة ──
          TSectionTitle('set_currency'),
          AppCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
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
          // ── قفل التطبيق ──
          TSectionTitle('set_lock'),
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                ListTile(
                  leading: Icon(state.hasPin ? Icons.lock_outline : Icons.lock_open_outlined),
                  title: Text(L10n.tr(state.hasPin ? 'set_pin_change' : 'set_pin_enable')),
                  subtitle: Text(L10n.tr(state.hasPin ? 'set_pin_on' : 'set_pin_off')),
                  onTap: () async {
                    final ok = await _setupPin(context);
                    if (ok && context.mounted) showMsg(context, L10n.tr('set_pin_lock_enabled'));
                  },
                ),
                if (state.hasPin)
                  ListTile(
                    leading: const Icon(Icons.lock_open, color: kRed),
                    title: Text(L10n.tr('set_unlock'), style: const TextStyle(color: kRed)),
                    onTap: () async {
                      final ok = await confirmDialog(context, L10n.tr('set_unlock'), L10n.tr('set_unlock_msg'), confirmTextKey: 'set_unlock_btn');
                      if (ok) await context.read<AppState>().removePin();
                    },
                  ),
              ],
            ),
          ),
          // ── المظهر ──
          TSectionTitle('set_appearance'),
          AppCard(
            child: SegmentedButton<ThemeMode>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(value: ThemeMode.light, label: Text(L10n.tr('set_theme_light')), icon: const Icon(Icons.light_mode_outlined)),
                ButtonSegment(value: ThemeMode.dark, label: Text(L10n.tr('set_theme_dark')), icon: const Icon(Icons.dark_mode_outlined)),
                ButtonSegment(value: ThemeMode.system, label: Text(L10n.tr('set_theme_system')), icon: const Icon(Icons.phone_android)),
              ],
              selected: {state.themeMode},
              onSelectionChanged: (v) => state.setTheme(v.first),
            ),
          ),
          // ── النسخ الاحتياطي ──
          TSectionTitle('set_backup'),
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.upload_file_outlined),
                  title: Text(L10n.tr('set_backup_export')),
                  subtitle: Text(L10n.tr('set_backup_export_sub')),
                  onTap: () => _backup(context),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.restore),
                  title: Text(L10n.tr('set_backup_import')),
                  subtitle: Text(L10n.tr('set_backup_import_sub')),
                  onTap: () => _restore(context),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.delete_forever_outlined, color: kRed),
                  title: Text(L10n.tr('set_backup_clear'), style: const TextStyle(color: kRed)),
                  subtitle: Text(L10n.tr('set_backup_clear_sub')),
                  onTap: () => _clear(context),
                ),
              ],
            ),
          ),
          // ── حول التطبيق ──
          TSectionTitle('set_about'),
          AppCard(
            padding: EdgeInsets.zero,
            child: ListTile(
              leading: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(gradient: kHeaderGradient, borderRadius: BorderRadius.circular(12)),
                child: const Icon(Icons.menu_book_outlined, color: Colors.white),
              ),
              title: Text(L10n.tr('set_about_title')),
              subtitle: Text('${L10n.tr('set_version')} 2.0.0 • ${L10n.tr('set_about_sub')}'),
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
      title: Text(L10n.tr('set_currency_dialog_title')),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(L10n.tr('set_currency_dialog_msg').replaceAll('{from}', widget.from.name)),
            const SizedBox(height: 8),
            Text(L10n.tr('set_currency_convert')),
            Text(L10n.tr('set_currency_symbol_only')),
            const SizedBox(height: 12),
            TextField(
              controller: _rate,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: L10n.tr('set_currency_rate_label').replaceAll('{from}', widget.from.code).replaceAll('{to}', widget.to.code),
                errorText: _error,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(L10n.tr('cancel'))),
        TextButton(onPressed: () => Navigator.pop(context, _CurrencyChoice(null)), child: Text(L10n.tr('set_currency_symbol_only_btn'))),
        FilledButton(
          onPressed: () {
            final v = double.tryParse(Fmt.digits(_rate.text.trim()));
            if (v == null || v <= 0 || v > 1e9) {
              setState(() => _error = L10n.tr('set_currency_rate_error'));
              return;
            }
            Navigator.pop(context, _CurrencyChoice(v));
          },
          child: Text(L10n.tr('set_currency_convert_btn')),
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
      title: Text(L10n.tr('set_clear_title')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(L10n.tr('set_clear_msg')),
          const SizedBox(height: 12),
          TextField(
            controller: _ctl,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(labelText: L10n.tr('set_clear_label')),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: Text(L10n.tr('cancel'))),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: kRed),
          onPressed: _ctl.text.trim() == (L10n.isAr ? 'حذف' : 'DELETE') ? () => Navigator.pop(context, true) : null,
          child: Text(L10n.tr('set_clear_confirm')),
        ),
      ],
    );
  }
}
