import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'ui/home_shell.dart';

/// Секретный ключ для закрытого доступа «только по ссылке» (?key=...).
const String kPreviewAccessKey = 'boss123';

void main() {
  runApp(const ZhoraDiagnostApp());
}

class ZhoraDiagnostApp extends StatelessWidget {
  const ZhoraDiagnostApp({super.key});

  @override
  Widget build(BuildContext context) {
    const bgColor = Color(0xFF0E131B);
    const surfaceColor = Color(0xFF161D29);
    const accentCyan = Color(0xFF38BDF8);

    final colorScheme = ColorScheme.fromSeed(
      seedColor: accentCyan,
      brightness: Brightness.dark,
      surface: surfaceColor,
    );

    return MaterialApp(
      title: 'Жора Диагност — VAG',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorScheme: colorScheme,
        scaffoldBackgroundColor: bgColor,
        cardTheme: CardThemeData(
          color: surfaceColor,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: Color(0xFF263244)),
          ),
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF121822),
          surfaceTintColor: Colors.transparent,
          elevation: 0,
        ),
        navigationBarTheme: NavigationBarThemeData(
          backgroundColor: const Color(0xFF121822),
          indicatorColor: accentCyan.withValues(alpha: 0.18),
        ),
      ),
      home: const _LinkAccessGate(child: HomeShell()),
    );
  }
}

/// Проверяет секретный параметр `?key=...` при открытии по внешней веб-ссылке.
/// На localhost и в нативных сборках (Android/iOS/Windows) пропускает сразу.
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
    // Поддержка варианта, если ключ оказался после # (например, #/?key=...)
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

    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: Card(
            margin: const EdgeInsets.all(24),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.lock_outline, size: 42, color: Color(0xFF38BDF8)),
                  const SizedBox(height: 12),
                  const Text(
                    'Закрытый предпросмотр — Жора Диагност',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Доступ открыт только по персональной ссылке. '
                    'Если ссылка обрезалась, введите ключ доступа:',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13, color: Colors.white60),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _controller,
                    obscureText: true,
                    decoration: InputDecoration(
                      labelText: 'Ключ доступа',
                      errorText: _error,
                      border: const OutlineInputBorder(),
                    ),
                    onSubmitted: (_) => _tryUnlock(),
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: _tryUnlock,
                      child: const Text('Открыть приложение'),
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
      setState(() {
        _error = 'Неверный ключ доступа';
      });
    }
  }
}
