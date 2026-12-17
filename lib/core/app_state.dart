import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../data/db.dart';
import '../data/repo.dart';
import '../services/store_service.dart';
import 'format.dart';
import 'l10n.dart';

class AppState extends ChangeNotifier {
  ThemeMode themeMode = ThemeMode.light;
  int revision = 0;
  Object? dbError;
  SharedPreferences? _prefs;

  CurrencyDef get currency => Fmt.currency;

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    final code = _prefs!.getString('currency') ?? 'SYP';
    Fmt.currency = kCurrencies.firstWhere((c) => c.code == code, orElse: () => kCurrencies.first);
    final t = _prefs!.getString('theme') ?? 'light';
    themeMode = ThemeMode.values.firstWhere((m) => m.name == t, orElse: () => ThemeMode.light);
    L10n.lang = (_prefs!.getString('lang') ?? 'ar') == 'en' ? AppLang.en : AppLang.ar;
    Repo.instance.onChanged = bump;
    // أي تغيير في بيانات المتجر (الاسم/الشعار) يُحدّث الواجهات المعروضة
    StoreService.instance.addListener(bump);
    try {
      await AppDb.get();
    } catch (e) {
      dbError = e;
    }
  }

  void bump() {
    revision++;
    notifyListeners();
  }

  Future<void> setTheme(ThemeMode m) async {
    themeMode = m;
    await _prefs?.setString('theme', m.name);
    notifyListeners();
  }

  Future<void> setCurrency(CurrencyDef c) async {
    Fmt.currency = c;
    await _prefs?.setString('currency', c.code);
    bump();
  }

  Future<void> setLang(AppLang l) async {
    if (L10n.lang == l) return;
    L10n.lang = l;
    await _prefs?.setString('lang', l.name);
    notifyListeners();
  }

  // ───────────────── قفل PIN ─────────────────

  bool get hasPin => (_prefs?.getString('pin_hash') ?? '').isNotEmpty;

  static String hashPin(String pin) => sha256.convert('$pin::daftar'.codeUnits).toString();

  Future<void> setPin(String pin) async {
    if (pin.length < 4 || pin.length > 8 || !RegExp(r'^[0-9]+$').hasMatch(pin)) {
      throw ArgumentError('رمز PIN يجب أن يكون من 4 إلى 8 أرقام إنجليزية');
    }
    await _prefs?.setString('pin_hash', hashPin(pin));
    notifyListeners();
  }

  Future<void> removePin() async {
    await _prefs?.remove('pin_hash');
    notifyListeners();
  }

  bool verifyPin(String pin) => hashPin(pin) == (_prefs?.getString('pin_hash') ?? '');
}
