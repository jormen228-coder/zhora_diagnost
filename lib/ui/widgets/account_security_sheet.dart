import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../services/cloud_backend_service.dart';
import '../../services/crash_guard.dart';
import '../app_theme.dart';
import 'apple_components.dart';

/// Модальная шторка «Аккаунт и защита» (Supabase Auth + Offline-First + Crash Guard + ECU Shield).
class AccountSecuritySheet extends StatefulWidget {
  const AccountSecuritySheet({
    super.key,
    required this.cloud,
    required this.crashGuard,
    required this.onSyncNow,
    required this.onStateChanged,
  });

  final CloudBackendService cloud;
  final CrashGuard crashGuard;
  final Future<bool> Function() onSyncNow;
  final VoidCallback onStateChanged;

  @override
  State<AccountSecuritySheet> createState() => _AccountSecuritySheetState();
}

class _AccountSecuritySheetState extends State<AccountSecuritySheet> {
  final TextEditingController _emailCtrl = TextEditingController();
  final TextEditingController _passwordCtrl = TextEditingController();

  bool _isRegisterMode = false;
  bool _busy = false;
  String? _feedback;
  bool _feedbackIsError = false;

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _submitAuth() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _feedback = null;
    });

    final result = _isRegisterMode
        ? await widget.cloud.signUp(
            email: _emailCtrl.text,
            password: _passwordCtrl.text,
          )
        : await widget.cloud.signIn(
            email: _emailCtrl.text,
            password: _passwordCtrl.text,
          );

    if (!mounted) return;
    setState(() {
      _busy = false;
      _feedback = result.message;
      _feedbackIsError = !result.ok;
    });

    if (result.ok && !result.requiresEmailConfirmation) {
      await widget.onSyncNow();
    }
    widget.onStateChanged();
  }

  Future<void> _syncNow() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _feedback = null;
    });
    final ok = await widget.onSyncNow();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _feedback = ok
          ? 'Гараж и бэкапы Time Machine синхронизированы'
          : widget.cloud.statusMessage;
      _feedbackIsError = !ok;
    });
    widget.onStateChanged();
  }

  Future<void> _signOut() async {
    if (_busy) return;
    setState(() => _busy = true);
    await widget.cloud.signOut();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _feedback = 'Вы вышли из аккаунта. Локальная диагностика продолжает работу.';
      _feedbackIsError = false;
    });
    widget.onStateChanged();
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final signedIn = widget.cloud.isSignedIn;
    final crashLogs = widget.crashGuard.logs;

    final (pillLabel, pillColor) = switch (widget.cloud.syncState) {
      CloudSyncState.synced => ('Облако активно', p.ok),
      CloudSyncState.syncing => ('Синхронизация…', p.accent),
      CloudSyncState.offlineFallback => ('Офлайн-режим', p.warning),
      CloudSyncState.guestOffline => ('Локальный режим', p.textFaint),
    };

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Аккаунт и защита',
                    style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700, letterSpacing: -0.3),
                  ),
                ),
                AppleStatusPill(label: pillLabel, color: pillColor),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: 10),

            // --- Профиль / Вход в облако Supabase ---
            if (signedIn)
              AppleGroupedCard(
                children: [
                  ListTile(
                    leading: Icon(Icons.cloud_done_outlined, color: p.ok),
                    title: Text(
                      widget.cloud.session!.email,
                      style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      widget.cloud.lastSyncAt != null
                          ? 'Синхр.: ${widget.cloud.lastSyncAt!.toLocal().toString().substring(11, 16)} • RLS-защита'
                          : widget.cloud.statusMessage,
                      style: TextStyle(fontSize: 12, color: p.textMuted),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                    child: Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: _busy ? null : _syncNow,
                            icon: _busy
                                ? const SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                  )
                                : const Icon(Icons.sync, size: 17),
                            label: const Text('Синхронизировать'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        OutlinedButton(
                          onPressed: _busy ? null : _signOut,
                          child: const Text('Выйти'),
                        ),
                      ],
                    ),
                  ),
                ],
              )
            else
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          ChoiceChip(
                            label: const Text('Вход'),
                            selected: !_isRegisterMode,
                            onSelected: (_) => setState(() {
                              _isRegisterMode = false;
                              _feedback = null;
                            }),
                          ),
                          const SizedBox(width: 8),
                          ChoiceChip(
                            label: const Text('Регистрация'),
                            selected: _isRegisterMode,
                            onSelected: (_) => setState(() {
                              _isRegisterMode = true;
                              _feedback = null;
                            }),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'Облачный аккаунт Supabase синхронизирует Гараж, историю здоровья и заводские бэкапы Time Machine. В гараже без интернета диагностика работает полностью офлайн.',
                        style: TextStyle(fontSize: 12.5, height: 1.35, color: p.textMuted),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _emailCtrl,
                        keyboardType: TextInputType.emailAddress,
                        decoration: InputDecoration(
                          labelText: 'Email',
                          isDense: true,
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
                        controller: _passwordCtrl,
                        obscureText: true,
                        decoration: InputDecoration(
                          labelText: 'Пароль (от 6 символов)',
                          isDense: true,
                          filled: true,
                          fillColor: p.bg,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide.none,
                          ),
                        ),
                        onSubmitted: (_) => _submitAuth(),
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: _busy ? null : _submitAuth,
                          child: _busy
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                )
                              : Text(_isRegisterMode ? 'Создать аккаунт' : 'Войти в облако'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

            if (_feedback != null) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color: (_feedbackIsError ? p.danger : p.ok).withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  _feedback!,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: _feedbackIsError ? p.danger : p.textPrimary,
                  ),
                ),
              ),
            ],

            // --- Контур безопасности и Crash Guard ---
            const AppleSectionHeader(title: 'Защита системы и авто'),
            AppleGroupedCard(
              children: [
                AppleKeyValueRow(
                  label: 'Изоляция БД (RLS)',
                  value: 'PostgreSQL • Вкл',
                  valueColor: p.ok,
                ),
                AppleKeyValueRow(
                  label: 'Защита ЭБУ (АКБ)',
                  value: 'Блок < 11.8 V',
                  valueColor: p.ok,
                ),
                AppleKeyValueRow(
                  label: 'Offline-First',
                  value: 'Работает без сети',
                  valueColor: p.ok,
                ),
                AppleKeyValueRow(
                  label: 'Crash Guard',
                  value: crashLogs.isEmpty ? '0 сбоев' : 'Записей: ${crashLogs.length}',
                  valueColor: crashLogs.isEmpty ? p.ok : p.warning,
                ),
              ],
            ),

            if (crashLogs.isNotEmpty) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  OutlinedButton.icon(
                    onPressed: () async {
                      try {
                        await Clipboard.setData(
                          ClipboardData(text: widget.crashGuard.exportLogsText()),
                        );
                      } catch (_) {}
                      if (!context.mounted) return;
                      showAppleSnackBar(context, 'Журнал Crash Guard скопирован');
                    },
                    icon: const Icon(Icons.copy_outlined, size: 16),
                    label: const Text('Копировать сбои'),
                  ),
                  const SizedBox(width: 8),
                  TextButton(
                    onPressed: () async {
                      await widget.crashGuard.clearLogs();
                      if (mounted) setState(() {});
                    },
                    child: const Text('Очистить'),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
