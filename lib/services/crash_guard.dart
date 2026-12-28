import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Запись перехваченного сбоя приложения для локального журнала и отправки в облако.
class CrashLogEntry {
  const CrashLogEntry({
    required this.id,
    required this.timestamp,
    required this.platform,
    required this.errorMessage,
    this.stackTrace,
    this.contextLabel = 'runtime',
    this.uploaded = false,
  });

  final String id;
  final DateTime timestamp;
  final String platform;
  final String errorMessage;
  final String? stackTrace;
  final String contextLabel;
  final bool uploaded;

  CrashLogEntry copyWith({bool? uploaded}) {
    return CrashLogEntry(
      id: id,
      timestamp: timestamp,
      platform: platform,
      errorMessage: errorMessage,
      stackTrace: stackTrace,
      contextLabel: contextLabel,
      uploaded: uploaded ?? this.uploaded,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'timestamp': timestamp.toIso8601String(),
        'platform': platform,
        'errorMessage': errorMessage,
        'stackTrace': stackTrace,
        'contextLabel': contextLabel,
        'uploaded': uploaded,
      };

  factory CrashLogEntry.fromJson(Map<String, dynamic> json) {
    return CrashLogEntry(
      id: json['id'] as String? ?? 'err_0',
      timestamp: DateTime.tryParse(json['timestamp'] as String? ?? '') ?? DateTime.now(),
      platform: json['platform'] as String? ?? 'unknown',
      errorMessage: json['errorMessage'] as String? ?? 'Unknown error',
      stackTrace: json['stackTrace'] as String?,
      contextLabel: json['contextLabel'] as String? ?? 'runtime',
      uploaded: json['uploaded'] as bool? ?? false,
    );
  }
}

/// Глобальный перехватчик сбоев «Броня от падений» (Crash Guard).
/// Предотвращает падения в белый/красный экран, сохраняет ошибки локально
/// и позволяет безопасно выгружать их в таблицу `crash_reports` Supabase.
class CrashGuard {
  CrashGuard._();

  static final CrashGuard instance = CrashGuard._();

  static const String _storageKey = 'zhora_crash_logs_v1';
  static const int _maxEntries = 25;

  final List<CrashLogEntry> _logs = [];
  bool _installed = false;
  bool _loaded = false;
  Future<void> Function(CrashLogEntry entry)? _remoteReporter;

  List<CrashLogEntry> get logs => List.unmodifiable(_logs);
  List<CrashLogEntry> get pendingUploads =>
      _logs.where((e) => !e.uploaded).toList(growable: false);

  static String currentPlatformName() {
    if (kIsWeb) return 'web';
    return defaultTargetPlatform.name;
  }

  void setRemoteReporter(Future<void> Function(CrashLogEntry entry)? reporter) {
    _remoteReporter = reporter;
  }

  /// Подключает глобальные перехватчики Flutter/Dart и заменяет «красный экран смерти»
  /// на спокойную карточку безопасного восстановления.
  void install() {
    if (_installed) return;
    _installed = true;

    final previousFlutterError = FlutterError.onError;
    FlutterError.onError = (FlutterErrorDetails details) {
      recordError(
        details.exception,
        details.stack,
        contextLabel: details.context?.toDescription() ?? 'flutter_ui',
      );
      if (kDebugMode) {
        previousFlutterError?.call(details);
      }
    };

    PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
      recordError(error, stack, contextLabel: 'platform_dispatcher');
      return true; // Не даём процессу упасть при некритичном асинхронном сбое
    };

    ErrorWidget.builder = (FlutterErrorDetails details) {
      return Material(
        color: const Color(0xFFF2F2F7),
        child: Center(
          child: Container(
            margin: const EdgeInsets.all(20),
            padding: const EdgeInsets.all(20),
            constraints: const BoxConstraints(maxWidth: 360),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: const Color(0xFFE5E5EA)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.shield_outlined, size: 36, color: Color(0xFF007AFF)),
                const SizedBox(height: 10),
                const Text(
                  'Блок интерфейса защищён от сбоя',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Color(0xFF1D1D1F)),
                ),
                const SizedBox(height: 6),
                Text(
                  'Отчёт сохранён в Crash Guard. Остальные разделы диагностики продолжают работу.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 12.5, color: Color(0xFF6E6E73)),
                ),
              ],
            ),
          ),
        ),
      );
    };
  }

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw) as List<dynamic>;
      _logs
        ..clear()
        ..addAll(decoded.map((e) => CrashLogEntry.fromJson(e as Map<String, dynamic>)));
    } catch (_) {
      // Игнорируем повреждённый локальный буфер
    }
  }

  Future<void> _save() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _storageKey,
        jsonEncode(_logs.map((e) => e.toJson()).toList()),
      );
    } catch (_) {}
  }

  /// Фиксирует ошибку локально и (если подключён облачный репортер) пытается отправить в Supabase.
  CrashLogEntry recordError(
    Object error,
    StackTrace? stack, {
    String contextLabel = 'runtime',
  }) {
    final msg = error.toString().trim();
    final safeMsg = msg.length > 500 ? '${msg.substring(0, 500)}…' : msg;
    final stackStr = stack?.toString();
    final safeStack = (stackStr != null && stackStr.length > 2000)
        ? '${stackStr.substring(0, 2000)}…'
        : stackStr;

    final entry = CrashLogEntry(
      id: 'err_${DateTime.now().microsecondsSinceEpoch}',
      timestamp: DateTime.now(),
      platform: currentPlatformName(),
      errorMessage: safeMsg,
      stackTrace: safeStack,
      contextLabel: contextLabel,
    );

    _logs.insert(0, entry);
    if (_logs.length > _maxEntries) {
      _logs.removeRange(_maxEntries, _logs.length);
    }
    _save();

    final reporter = _remoteReporter;
    if (reporter != null) {
      reporter(entry).then((_) => markUploaded(entry.id)).catchError((_) {});
    }
    return entry;
  }

  Future<void> markUploaded(String id) async {
    final idx = _logs.indexWhere((e) => e.id == id);
    if (idx == -1) return;
    _logs[idx] = _logs[idx].copyWith(uploaded: true);
    await _save();
  }

  Future<void> clearLogs() async {
    _logs.clear();
    await _save();
  }

  String exportLogsText() {
    if (_logs.isEmpty) return 'Журнал Crash Guard пуст — сбоев не зафиксировано.';
    final buf = StringBuffer()..writeln('=== Жора Диагност — Crash Guard ===');
    for (final e in _logs) {
      buf
        ..writeln('[${e.timestamp.toIso8601String()}] (${e.platform} / ${e.contextLabel})')
        ..writeln('  ${e.errorMessage}');
    }
    return buf.toString();
  }
}
