import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/app_state.dart';
import '../core/format.dart';
import '../core/l10n.dart';
import '../data/db.dart';
import '../data/models.dart';
import '../services/export.dart';
import 'widgets.dart';

/// النسخ الاحتياطي والاستعادة: تصدير كامل، استعادة تحققية آمنة، ومسح شامل.
/// تُستخدم من الإعدادات ومن قائمة «المزيد».
class BackupPage extends StatelessWidget {
  const BackupPage({super.key});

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
    return Scaffold(
      appBar: appBar(context, 'set_backup'),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                ListTile(
                  leading: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(color: kGreen.withOpacity(0.12), borderRadius: BorderRadius.circular(12)),
                    child: const Icon(Icons.upload_file_outlined, color: kGreen),
                  ),
                  title: Text(L10n.tr('set_backup_export')),
                  subtitle: Text(L10n.tr('set_backup_export_sub')),
                  onTap: () => _backup(context),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(color: kRoyal.withOpacity(0.12), borderRadius: BorderRadius.circular(12)),
                    child: const Icon(Icons.restore, color: kRoyal),
                  ),
                  title: Text(L10n.tr('set_backup_import')),
                  subtitle: Text(L10n.tr('set_backup_import_sub')),
                  onTap: () => _restore(context),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          AppCard(
            padding: EdgeInsets.zero,
            child: ListTile(
              leading: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(color: kRed.withOpacity(0.12), borderRadius: BorderRadius.circular(12)),
                child: const Icon(Icons.delete_forever_outlined, color: kRed),
              ),
              title: Text(L10n.tr('set_backup_clear'), style: const TextStyle(color: kRed)),
              subtitle: Text(L10n.tr('set_backup_clear_sub')),
              onTap: () => _clear(context),
            ),
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Text(
              L10n.tr('bk_note'),
              style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor),
            ),
          ),
        ],
      ),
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
