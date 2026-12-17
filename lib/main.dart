import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';
import 'core/app_state.dart';
import 'core/l10n.dart';
import 'services/store_service.dart';
import 'ui/root_page.dart';
import 'ui/widgets.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp, DeviceOrientation.portraitDown]);
  final state = AppState();
  await state.init();
  await StoreService.instance.init();
  runApp(ChangeNotifierProvider.value(value: state, child: const DaftarApp()));
}

ThemeData _theme(Brightness b) {
  final dark = b == Brightness.dark;
  final scheme = ColorScheme.fromSeed(seedColor: kNavy, brightness: b).copyWith(
    primary: dark ? const Color(0xFF9DB7F0) : kNavy,
    secondary: kRoyal,
    surface: dark ? const Color(0xFF1A2233) : Colors.white,
  );
  final radius = BorderRadius.circular(14);
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: dark ? const Color(0xFF10151F) : kBg,
    appBarTheme: AppBarTheme(
      backgroundColor: dark ? const Color(0xFF161D2B) : kNavy,
      foregroundColor: Colors.white,
      centerTitle: true,
      elevation: 0,
    ),
    cardTheme: CardTheme(
      color: scheme.surface,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      border: OutlineInputBorder(borderRadius: radius),
      enabledBorder: OutlineInputBorder(borderRadius: radius, borderSide: BorderSide(color: scheme.outlineVariant)),
      focusedBorder: OutlineInputBorder(borderRadius: radius, borderSide: BorderSide(color: scheme.primary, width: 1.6)),
      filled: true,
      fillColor: dark ? scheme.surface : const Color(0xFFF7F9FC),
      isDense: true,
    ),
    dialogTheme: DialogTheme(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20))),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: scheme.surface,
      indicatorColor: kRoyal.withOpacity(0.14),
      labelTextStyle: WidgetStateProperty.all(const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)), padding: const EdgeInsets.symmetric(vertical: 12)),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: kRoyal,
      foregroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
  );
}

class DaftarApp extends StatelessWidget {
  const DaftarApp({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Daftar | دفتر',
      locale: L10n.locale,
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: _theme(Brightness.light),
      darkTheme: _theme(Brightness.dark),
      themeMode: state.themeMode,
      home: state.dbError != null ? DbErrorPage(error: state.dbError!) : (state.hasPin ? const LockScreen() : const RootPage()),
    );
  }
}

/// بوابة القفل: تطلب رمز PIN عند فتح التطبيق عند تفعيله.
class LockScreen extends StatefulWidget {
  const LockScreen({super.key});
  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  String _entered = '';
  bool _wrong = false;

  void _press(String d) {
    setState(() {
      _wrong = false;
      if (_entered.length < 8) _entered += d;
    });
  }

  void _backspace() {
    setState(() {
      if (_entered.isNotEmpty) _entered = _entered.substring(0, _entered.length - 1);
    });
  }

  void _check() {
    final state = context.read<AppState>();
    if (state.verifyPin(_entered)) {
      Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const RootPage()));
    } else {
      setState(() {
        _wrong = true;
        _entered = '';
      });
      HapticFeedback.vibrate();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(gradient: kHeaderGradient, borderRadius: BorderRadius.circular(22)),
                    child: const Icon(Icons.lock_outline, size: 34, color: Colors.white),
                  ),
                  const SizedBox(height: 16),
                  Text(L10n.tr('lock_title'), style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  Text(
                    _wrong ? L10n.tr('lock_wrong') : L10n.tr('lock_enter'),
                    style: TextStyle(color: _wrong ? kRed : Theme.of(context).hintColor),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (var i = 0; i < 4; i++)
                        Container(
                          margin: const EdgeInsets.symmetric(horizontal: 6),
                          width: 16,
                          height: 16,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: i < _entered.length ? (_wrong ? kRed : kGreen) : Theme.of(context).dividerColor,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  for (final row in const [['1', '2', '3'], ['4', '5', '6'], ['7', '8', '9']])
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          for (final d in row)
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 10),
                              child: _Key(label: d, onTap: () => _press(d)),
                            ),
                        ],
                      ),
                    ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 10),
                        child: SizedBox(width: 64, height: 64),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: _Key(label: '0', onTap: () => _press('0')),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: _Key(label: '⌫', onTap: _backspace, icon: Icons.backspace_outlined),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: _entered.length >= 4 ? _check : null,
                      icon: const Icon(Icons.lock_open_outlined),
                      label: Text(L10n.tr('lock_open')),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Key extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  final IconData? icon;
  const _Key({required this.label, required this.onTap, this.icon});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: 64,
          height: 64,
          child: Center(
            child: icon != null
                ? Icon(icon, size: 22)
                : Text(label, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
          ),
        ),
      ),
    );
  }
}

class DbErrorPage extends StatelessWidget {
  final Object error;
  const DbErrorPage({super.key, required this.error});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, size: 56, color: kRed),
              const SizedBox(height: 12),
              Text(L10n.tr('db_error_title'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              Text('$error', textAlign: TextAlign.center),
            ],
          ),
        ),
      ),
    );
  }
}
