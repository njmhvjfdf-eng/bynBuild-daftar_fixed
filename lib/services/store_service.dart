import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// هوية المتجر: الاسم إلزامي، والبقية اختيارية.
/// تُستخدم في الشاشة الرئيسية والفواتير والتقارير وملفات PDF.
/// التخزين في SharedPreferences مع نسخ الشعار داخل مجلد مستندات التطبيق.
class StoreProfile {
  final String name;
  final String? phone;
  final String? address;
  final String? logoPath; // مسار محلي داخل التطبيق

  const StoreProfile({required this.name, this.phone, this.address, this.logoPath});

  bool get hasLogo => logoPath != null && File(logoPath!).existsSync();
}

class StoreService extends ChangeNotifier {
  StoreService._();
  static final StoreService instance = StoreService._();

  SharedPreferences? _prefs;
  StoreProfile _profile = const StoreProfile(name: '');

  StoreProfile get profile => _profile;
  bool get isSetup => _profile.name.trim().isNotEmpty;

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    _profile = StoreProfile(
      name: (_prefs!.getString('store_name') ?? '').trim(),
      phone: _prefs!.getString('store_phone'),
      address: _prefs!.getString('store_address'),
      logoPath: _prefs!.getString('store_logo'),
    );
    notifyListeners();
  }

  Future<void> save({required String name, String? phone, String? address}) async {
    final n = name.trim();
    if (n.isEmpty) throw ArgumentError('store_name_required');
    await _prefs!.setString('store_name', n);
    await _prefs!.setString('store_phone', (phone ?? '').trim());
    await _prefs!.setString('store_address', (address ?? '').trim());
    _profile = StoreProfile(name: n, phone: (phone ?? '').trim(), address: (address ?? '').trim(), logoPath: _profile.logoPath);
    notifyListeners();
  }

  /// حفظ شعار جديد (استبدال القديم) أو إزالته عند تمرير null.
  Future<void> setLogo(File? image) async {
    if (image == null) {
      final old = _profile.logoPath;
      if (old != null) {
        try {
          await File(old).delete();
        } catch (_) {}
      }
      await _prefs!.remove('store_logo');
      _profile = StoreProfile(name: _profile.name, phone: _profile.phone, address: _profile.address);
      notifyListeners();
      return;
    }
    final dir = await getApplicationDocumentsDirectory();
    final logosDir = Directory(p.join(dir.path, 'store'));
    if (!logosDir.existsSync()) logosDir.createSync(recursive: true);
    final ext = p.extension(image.path).toLowerCase();
    final safeExt = (ext == '.png' || ext == '.jpg' || ext == '.jpeg') ? ext : '.jpg';
    final dest = File(p.join(logosDir.path, 'logo$safeExt'));
    // حذف أي امتداد سابق مختلف
    for (final f in logosDir.listSync()) {
      if (f.path != dest.path) f.deleteSync();
    }
    await image.copy(dest.path);
    await _prefs!.setString('store_logo', dest.path);
    _profile = StoreProfile(
      name: _profile.name,
      phone: _profile.phone,
      address: _profile.address,
      logoPath: dest.path,
    );
    notifyListeners();
  }
}
