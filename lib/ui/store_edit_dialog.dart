import 'package:flutter/material.dart';

import '../core/l10n.dart';
import '../services/store_service.dart';
import 'widgets.dart';

/// نموذج تعديل بيانات المتجر: الاسم إلزامي، الهاتف والعنوان اختياريان.
class StoreEditDialog extends StatefulWidget {
  const StoreEditDialog({super.key});

  @override
  State<StoreEditDialog> createState() => _StoreEditDialogState();
}

class _StoreEditDialogState extends State<StoreEditDialog> {
  final _key = GlobalKey<FormState>();
  late final TextEditingController _name = TextEditingController(text: StoreService.instance.profile.name);
  late final TextEditingController _phone = TextEditingController(text: StoreService.instance.profile.phone ?? '');
  late final TextEditingController _address = TextEditingController(text: StoreService.instance.profile.address ?? '');

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _address.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_key.currentState!.validate()) return;
    try {
      await StoreService.instance.save(name: _name.text, phone: _phone.text, address: _address.text);
    } catch (_) {
      return;
    }
    if (!mounted) return;
    Navigator.pop(context);
    showMsg(context, L10n.tr('store_saved'));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(L10n.tr('store_edit_title')),
      content: Form(
        key: _key,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _name,
                autofocus: true,
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(labelText: L10n.tr('store_name')),
                validator: (v) => (v == null || v.trim().isEmpty) ? L10n.tr('store_name_required') : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                decoration: InputDecoration(labelText: L10n.tr('phone_optional')),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _address,
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(labelText: L10n.tr('store_address')),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(L10n.tr('cancel'))),
        FilledButton(onPressed: _save, child: Text(L10n.tr('save'))),
      ],
    );
  }
}
