import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';
import 'core/app_state.dart';
import 'ui/root_page.dart';
import 'ui/widgets.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp, DeviceOrientation.portraitDown]);
  final state = AppState();
  await state.init();
  runApp(ChangeNotifierProvider.value(value: state, child: const DaftarApp()));
}

ThemeData _theme(Brightness b) {
  final dark = b == Brightness.dark;
  final scheme = ColorScheme.fromSeed(seedColor: kNavy, brightness: b).copyWith(
    primary: dark ? const Color(0xFF9DB7F0) : kNavy,
    secondary: kGreen,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: dark ? const Color(0xFF10151F) : const Color(0xFFF4F6FA),
    appBarTheme: AppBarTheme(
      backgroundColor: dark ? const Color(0xFF161D2B) : kNavy,
      foregroundColor: Colors.white,
      centerTitle: true,
    ),
    inputDecorationTheme: const InputDecorationTheme(border: OutlineInputBorder()),
  );
}

class DaftarApp extends StatelessWidget {
  const DaftarApp({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'دفتر',
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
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
                  CircleAvatar(
                    radius: 36,
                    backgroundColor: kNavy.withOpacity(0.1),
                    child: const Icon(Icons.lock_outline, size: 36, color: kNavy),
                  ),
                  const SizedBox(height: 16),
                  Text('التطبيق مقفل', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  Text(
                    _wrong ? 'رمز خاطئ، حاول مجدداً' : 'أدخل رمز PIN للمتابعة',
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
                      label: const Text('فتح'),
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
              const Text('تعذّر فتح قاعدة البيانات', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              Text('$error', textAlign: TextAlign.center),
            ],
          ),
        ),
      ),
    );
  }
}
