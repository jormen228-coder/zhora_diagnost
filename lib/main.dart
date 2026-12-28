import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'services/cloud_backend_service.dart';
import 'services/crash_guard.dart';
import 'ui/app_theme.dart';
import 'ui/home_shell.dart';

/// Ключ для гостевого превью по закрытой веб-ссылке (?key=...).
/// Для полноценного использования рекомендуется вход через аккаунт Supabase (Email + пароль).
const String kPreviewAccessKey = 'boss123';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  CrashGuard.instance.install();
  runApp(const ZhoraDiagnostApp());
}

class ZhoraDiagnostApp extends StatefulWidget {
  const ZhoraDiagnostApp({
    super.key,
    this.initialThemeMode,
    this.cloudService,
  });

  final ThemeMode? initialThemeMode;
  final CloudBackendService? cloudService;

  @override
  State<ZhoraDiagnostApp> createState() => _ZhoraDiagnostAppState();
}

class _ZhoraDiagnostAppState extends State<ZhoraDiagnostApp> {
  late ThemeMode _themeMode;
  late final CloudBackendService _cloudService;
  late final bool _ownsCloud;

  @override
  void initState() {
    super.initState();
    _ownsCloud = widget.cloudService == null;
    _cloudService = widget.cloudService ?? CloudBackendService();
    _themeMode = widget.initialThemeMode ?? ThemeMode.light;
    if (widget.initialThemeMode == null) {
      AppThemeConfig.loadSavedMode().then((saved) {
        if (mounted && saved != _themeMode) {
          setState(() => _themeMode = saved);
        }
      });
    }
  }

  @override
  void dispose() {
    if (_ownsCloud) {
      _cloudService.dispose();
    }
    super.dispose();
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
        cloudService: _cloudService,
        child: HomeShell(
          themeMode: _themeMode,
          onToggleTheme: _toggleTheme,
          cloudService: _cloudService,
        ),
      ),
    );
  }
}

/// Экран доступа для Web: пропускает по сохранённой сессии Supabase, по Email+паролю,
/// или по гостевой ссылке `?key=...`. На Android/iOS/Windows сразу открывает Offline-First режим.
class _LinkAccessGate extends StatefulWidget {
  const _LinkAccessGate({
    required this.cloudService,
    required this.child,
  });

  final CloudBackendService cloudService;
  final Widget child;

  @override
  State<_LinkAccessGate> createState() => _LinkAccessGateState();
}

class _LinkAccessGateState extends State<_LinkAccessGate> {
  late bool _granted;
  bool _useKeyMode = false;
  bool _isRegister = false;
  bool _busy = false;
  final TextEditingController _emailCtrl = TextEditingController();
  final TextEditingController _passCtrl = TextEditingController();
  final TextEditingController _keyCtrl = TextEditingController();
  String? _error;

  @override
  void initState() {
    super.initState();
    _granted = _checkInitialAccess();
    if (!_granted) {
      widget.cloudService.loadSession().then((_) {
        if (mounted && widget.cloudService.isSignedIn) {
          setState(() => _granted = true);
        }
      });
    }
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
    _emailCtrl.dispose();
    _passCtrl.dispose();
    _keyCtrl.dispose();
    super.dispose();
  }

  Future<void> _submitCloudAuth() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final res = _isRegister
        ? await widget.cloudService.signUp(
            email: _emailCtrl.text,
            password: _passCtrl.text,
          )
        : await widget.cloudService.signIn(
            email: _emailCtrl.text,
            password: _passCtrl.text,
          );
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (res.ok && !res.requiresEmailConfirmation) {
        _granted = true;
      } else {
        _error = res.message;
      }
    });
  }

  void _tryUnlockKey() {
    if (_keyCtrl.text.trim() == kPreviewAccessKey) {
      setState(() {
        _granted = true;
        _error = null;
      });
    } else {
      setState(() => _error = 'Неверный ключ доступа');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_granted) return widget.child;
    final p = AppPalette.of(context);

    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(18),
                      child: Image.asset(
                        'assets/images/app_icon.png',
                        width: 60,
                        height: 60,
                        errorBuilder: (_, _, _) => Icon(Icons.shield_outlined, size: 40, color: p.accent),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'Жора Диагност',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.4,
                        color: p.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Защищённый вход • Supabase + RLS',
                      style: TextStyle(fontSize: 12.5, color: p.textMuted),
                    ),
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 8,
                      children: [
                        ChoiceChip(
                          label: const Text('Аккаунт'),
                          selected: !_useKeyMode,
                          onSelected: (_) => setState(() {
                            _useKeyMode = false;
                            _error = null;
                          }),
                        ),
                        ChoiceChip(
                          label: const Text('Ключ превью'),
                          selected: _useKeyMode,
                          onSelected: (_) => setState(() {
                            _useKeyMode = true;
                            _error = null;
                          }),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    if (_useKeyMode) ...[
                      TextField(
                        controller: _keyCtrl,
                        obscureText: true,
                        decoration: InputDecoration(
                          hintText: 'Ключ доступа',
                          errorText: _error,
                          filled: true,
                          fillColor: p.bg,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide.none,
                          ),
                        ),
                        onSubmitted: (_) => _tryUnlockKey(),
                      ),
                      const SizedBox(height: 14),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: _tryUnlockKey,
                          child: const Text('Войти по ключу'),
                        ),
                      ),
                    ] else ...[
                      TextField(
                        controller: _emailCtrl,
                        keyboardType: TextInputType.emailAddress,
                        decoration: InputDecoration(
                          hintText: 'Email',
                          filled: true,
                          fillColor: p.bg,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _passCtrl,
                        obscureText: true,
                        decoration: InputDecoration(
                          hintText: 'Пароль (от 6 символов)',
                          filled: true,
                          fillColor: p.bg,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide.none,
                          ),
                        ),
                        onSubmitted: (_) => _submitCloudAuth(),
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: 10),
                        Text(
                          _error!,
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 12.5, color: p.danger),
                        ),
                      ],
                      const SizedBox(height: 14),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: _busy ? null : _submitCloudAuth,
                          child: _busy
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                )
                              : Text(_isRegister ? 'Создать аккаунт' : 'Войти'),
                        ),
                      ),
                      const SizedBox(height: 6),
                      TextButton(
                        onPressed: _busy
                            ? null
                            : () => setState(() {
                                  _isRegister = !_isRegister;
                                  _error = null;
                                }),
                        child: Text(
                          _isRegister ? 'Уже есть аккаунт? Войти' : 'Нет аккаунта? Регистрация',
                          style: const TextStyle(fontSize: 13),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
