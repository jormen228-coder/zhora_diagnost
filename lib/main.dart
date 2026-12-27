import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'ui/app_theme.dart';
import 'ui/home_shell.dart';

/// Секретный ключ для закрытого доступа «только по ссылке» (?key=...).
const String kPreviewAccessKey = 'boss123';

void main() {
  runApp(const ZhoraDiagnostApp());
}

class ZhoraDiagnostApp extends StatefulWidget {
  const ZhoraDiagnostApp({super.key, this.initialThemeMode});

  final ThemeMode? initialThemeMode;

  @override
  State<ZhoraDiagnostApp> createState() => _ZhoraDiagnostAppState();
}

class _ZhoraDiagnostAppState extends State<ZhoraDiagnostApp> {
  late ThemeMode _themeMode;

  @override
  void initState() {
    super.initState();
    _themeMode = widget.initialThemeMode ?? ThemeMode.light;
    if (widget.initialThemeMode == null) {
      AppThemeConfig.loadSavedMode().then((saved) {
        if (mounted && saved != _themeMode) {
          setState(() => _themeMode = saved);
        }
      });
    }
  }

  void _toggleTheme() {
    final next = _themeMode == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
    setState(() => _themeMode = next);
    AppThemeConfig.saveMode(next);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Жора Диагност',
      debugShowCheckedModeBanner: false,
      theme: AppThemeConfig.buildLightTheme(),
      darkTheme: AppThemeConfig.buildDarkTheme(),
      themeMode: _themeMode,
      home: _LinkAccessGate(
        child: HomeShell(
          themeMode: _themeMode,
          onToggleTheme: _toggleTheme,
        ),
      ),
    );
  }
}

/// Проверяет секретный параметр `?key=...` при открытии по внешней веб-ссылке.
class _LinkAccessGate extends StatefulWidget {
  const _LinkAccessGate({required this.child});

  final Widget child;

  @override
  State<_LinkAccessGate> createState() => _LinkAccessGateState();
}

class _LinkAccessGateState extends State<_LinkAccessGate> {
  late bool _granted;
  final TextEditingController _controller = TextEditingController();
  String? _error;

  @override
  void initState() {
    super.initState();
    _granted = _checkInitialAccess();
  }

  bool _checkInitialAccess() {
    if (!kIsWeb) return true;
    final uri = Uri.base;
    final host = uri.host.toLowerCase();
    if (host.isEmpty || host == 'localhost' || host == '127.0.0.1') {
      return true;
    }
    if (uri.queryParameters['key'] == kPreviewAccessKey) {
      return true;
    }
    if (uri.fragment.contains('key=$kPreviewAccessKey')) {
      return true;
    }
    return false;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_granted) return widget.child;
    final p = AppPalette.of(context);

    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Card(
            margin: const EdgeInsets.all(24),
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(18),
                    child: Image.asset(
                      'assets/images/app_icon.png',
                      width: 64,
                      height: 64,
                      errorBuilder: (_, _, _) => Icon(Icons.lock_outline, size: 40, color: p.accent),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Жора Диагност',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.4,
                      color: p.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Введите ключ доступа',
                    style: TextStyle(fontSize: 14, color: p.textMuted),
                  ),
                  const SizedBox(height: 20),
                  TextField(
                    controller: _controller,
                    obscureText: true,
                    decoration: InputDecoration(
                      hintText: 'Ключ',
                      errorText: _error,
                      filled: true,
                      fillColor: p.bg,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                    ),
                    onSubmitted: (_) => _tryUnlock(),
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: _tryUnlock,
                      child: const Text('Войти'),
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

  void _tryUnlock() {
    if (_controller.text.trim() == kPreviewAccessKey) {
      setState(() {
        _granted = true;
        _error = null;
      });
    } else {
      setState(() => _error = 'Неверный ключ');
    }
  }
}
