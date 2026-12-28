import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../config/backend_config.dart';
import '../models/vehicle_snapshot.dart';
import 'coding_safety_guard.dart';
import 'crash_guard.dart';
import 'garage_repository.dart';
import 'snapshot_repository.dart';

/// Состояние подключения к облачному бэкенду (Offline-First).
enum CloudSyncState {
  guestOffline,
  syncing,
  synced,
  offlineFallback,
}

/// Сохранённая JWT-сессия пользователя Supabase Auth.
class CloudSession {
  const CloudSession({
    required this.accessToken,
    required this.refreshToken,
    required this.userId,
    required this.email,
    required this.expiresAtEpochSec,
  });

  final String accessToken;
  final String refreshToken;
  final String userId;
  final String email;
  final int expiresAtEpochSec;

  bool get isExpiringSoon {
    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    return nowSec >= (expiresAtEpochSec - 60);
  }

  Map<String, dynamic> toJson() => {
        'accessToken': accessToken,
        'refreshToken': refreshToken,
        'userId': userId,
        'email': email,
        'expiresAtEpochSec': expiresAtEpochSec,
      };

  factory CloudSession.fromJson(Map<String, dynamic> json) {
    return CloudSession(
      accessToken: json['accessToken'] as String? ?? '',
      refreshToken: json['refreshToken'] as String? ?? '',
      userId: json['userId'] as String? ?? '',
      email: json['email'] as String? ?? '',
      expiresAtEpochSec: (json['expiresAtEpochSec'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Результат попытки входа или регистрации в Supabase Auth.
class CloudAuthResult {
  const CloudAuthResult({
    required this.ok,
    required this.message,
    this.requiresEmailConfirmation = false,
  });

  final bool ok;
  final String message;
  final bool requiresEmailConfirmation;
}

/// Клиент облачного бэкенда Supabase (GoTrue Auth + PostgREST с Row Level Security).
///
/// Принцип Offline-First:
/// - При сбое сети, паузе БД или отсутствии интернета в гараже НИКОГДА не роняет приложение,
///   а спокойно переходит в [CloudSyncState.offlineFallback].
/// - Использует только публичный publishable-ключ + персональный JWT-токен пользователя.
class CloudBackendService {
  CloudBackendService({
    http.Client? client,
    String? baseUrl,
    String? publishableKey,
  })  : _client = client ?? http.Client(),
        _ownsClient = client == null,
        _baseUrl = (baseUrl ?? BackendConfig.supabaseUrl).replaceAll(RegExp(r'/+$'), ''),
        _publishableKey = publishableKey ?? BackendConfig.supabasePublishableKey;

  static const String _sessionPrefKey = 'zhora_cloud_session_v1';
  static const Duration _timeout = Duration(seconds: 6);

  final http.Client _client;
  final bool _ownsClient;
  final String _baseUrl;
  final String _publishableKey;

  CloudSession? _session;
  CloudSyncState _syncState = CloudSyncState.guestOffline;
  DateTime? _lastSyncAt;
  String _statusMessage = 'Локальный режим (без аккаунта)';
  bool _cloudReachable = false;

  CloudSession? get session => _session;
  bool get isSignedIn => _session != null && _session!.accessToken.isNotEmpty;
  CloudSyncState get syncState => _syncState;
  DateTime? get lastSyncAt => _lastSyncAt;
  String get statusMessage => _statusMessage;
  bool get cloudReachable => _cloudReachable;

  Map<String, String> _baseHeaders({String? bearerToken, Map<String, String>? extra}) {
    final headers = <String, String>{
      'apikey': _publishableKey,
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };
    if (bearerToken != null && bearerToken.isNotEmpty) {
      headers['Authorization'] = 'Bearer $bearerToken';
    }
    if (extra != null) headers.addAll(extra);
    return headers;
  }

  /// Загружает сохранённую JWT-сессию из локального хранилища.
  Future<void> loadSession() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_sessionPrefKey);
      if (raw == null || raw.isEmpty) {
        _syncState = CloudSyncState.guestOffline;
        return;
      }
      final parsed = CloudSession.fromJson(jsonDecode(raw) as Map<String, dynamic>);
      if (parsed.accessToken.isNotEmpty && parsed.userId.isNotEmpty) {
        _session = parsed;
        _syncState = CloudSyncState.synced;
        _statusMessage = 'Аккаунт: ${parsed.email}';
      }
    } catch (_) {
      _session = null;
      _syncState = CloudSyncState.guestOffline;
    }
  }

  Future<void> _saveSession(CloudSession? next) async {
    _session = next;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (next == null) {
        await prefs.remove(_sessionPrefKey);
      } else {
        await prefs.setString(_sessionPrefKey, jsonEncode(next.toJson()));
      }
    } catch (_) {}
  }

  /// Проверяет доступность облака Supabase (`GET /rest/v1/app_status`).
  /// Никогда не выбрасывает исключение — безопасно работает в офлайне.
  Future<bool> checkHealth() async {
    if (_baseUrl.isEmpty || _publishableKey.isEmpty) {
      _cloudReachable = false;
      return false;
    }
    try {
      final resp = await _client
          .get(
            Uri.parse('$_baseUrl/rest/v1/app_status?select=id,min_version,maintenance_mode&limit=1'),
            headers: _baseHeaders(),
          )
          .timeout(_timeout);
      _cloudReachable = resp.statusCode == 200;
      if (!_cloudReachable && isSignedIn) {
        _syncState = CloudSyncState.offlineFallback;
        _statusMessage = 'Облако временно недоступно — работаем локально';
      }
      return _cloudReachable;
    } catch (_) {
      _cloudReachable = false;
      if (isSignedIn) {
        _syncState = CloudSyncState.offlineFallback;
        _statusMessage = 'Нет связи с облаком — данные сохраняются локально';
      }
      return false;
    }
  }

  /// Регистрация нового аккаунта по Email + пароль (Supabase Auth).
  Future<CloudAuthResult> signUp({
    required String email,
    required String password,
  }) async {
    final cleanEmail = email.trim().toLowerCase();
    if (!_looksLikeEmail(cleanEmail)) {
      return const CloudAuthResult(ok: false, message: 'Введите корректный email');
    }
    if (password.length < 6) {
      return const CloudAuthResult(ok: false, message: 'Пароль должен содержать минимум 6 символов');
    }

    try {
      final resp = await _client
          .post(
            Uri.parse('$_baseUrl/auth/v1/signup'),
            headers: _baseHeaders(),
            body: jsonEncode({'email': cleanEmail, 'password': password}),
          )
          .timeout(_timeout);

      final body = _tryDecodeMap(utf8.decode(resp.bodyBytes));
      if (resp.statusCode >= 200 && resp.statusCode < 300) {
        final session = _parseAuthSession(body, fallbackEmail: cleanEmail);
        if (session != null) {
          await _saveSession(session);
          _syncState = CloudSyncState.synced;
          _cloudReachable = true;
          _statusMessage = 'Вход выполнен: ${session.email}';
          return const CloudAuthResult(ok: true, message: 'Аккаунт создан и подключён к облаку');
        }
        return const CloudAuthResult(
          ok: true,
          requiresEmailConfirmation: true,
          message: 'Аккаунт создан! Подтвердите email по ссылке из письма, затем войдите.',
        );
      }

      return CloudAuthResult(ok: false, message: _translateAuthError(body, resp.statusCode));
    } catch (_) {
      return const CloudAuthResult(
        ok: false,
        message: 'Нет связи с сервером. Диагностика продолжает работать в офлайн-режиме.',
      );
    }
  }

  /// Вход по Email + пароль (Supabase Auth).
  Future<CloudAuthResult> signIn({
    required String email,
    required String password,
  }) async {
    final cleanEmail = email.trim().toLowerCase();
    if (!_looksLikeEmail(cleanEmail)) {
      return const CloudAuthResult(ok: false, message: 'Введите корректный email');
    }
    if (password.isEmpty) {
      return const CloudAuthResult(ok: false, message: 'Введите пароль');
    }

    try {
      final resp = await _client
          .post(
            Uri.parse('$_baseUrl/auth/v1/token?grant_type=password'),
            headers: _baseHeaders(),
            body: jsonEncode({'email': cleanEmail, 'password': password}),
          )
          .timeout(_timeout);

      final body = _tryDecodeMap(utf8.decode(resp.bodyBytes));
      if (resp.statusCode >= 200 && resp.statusCode < 300) {
        final session = _parseAuthSession(body, fallbackEmail: cleanEmail);
        if (session != null) {
          await _saveSession(session);
          _syncState = CloudSyncState.synced;
          _cloudReachable = true;
          _statusMessage = 'Вход выполнен: ${session.email}';
          return const CloudAuthResult(ok: true, message: 'Вход выполнен');
        }
      }
      return CloudAuthResult(ok: false, message: _translateAuthError(body, resp.statusCode));
    } catch (_) {
      return const CloudAuthResult(
        ok: false,
        message: 'Нет связи с облаком. Вы можете продолжить работу в офлайн-режиме.',
      );
    }
  }

  /// Прозрачно обновляет истёкший JWT access_token по refresh_token.
  Future<bool> refreshSession() async {
    final current = _session;
    if (current == null || current.refreshToken.isEmpty) return false;
    try {
      final resp = await _client
          .post(
            Uri.parse('$_baseUrl/auth/v1/token?grant_type=refresh_token'),
            headers: _baseHeaders(),
            body: jsonEncode({'refresh_token': current.refreshToken}),
          )
          .timeout(_timeout);
      if (resp.statusCode >= 200 && resp.statusCode < 300) {
      final next = _parseAuthSession(
          _tryDecodeMap(utf8.decode(resp.bodyBytes)),
          fallbackEmail: current.email,
        );
        if (next != null) {
          await _saveSession(next);
          return true;
        }
      }
      if (resp.statusCode == 400 || resp.statusCode == 401) {
        await _saveSession(null);
        _syncState = CloudSyncState.guestOffline;
        _statusMessage = 'Сессия истекла — войдите повторно';
      }
      return false;
    } catch (_) {
      return false;
    }
  }

  /// Выход из аккаунта с отзывом токена на сервере Supabase.
  Future<void> signOut() async {
    final token = _session?.accessToken;
    if (token != null && token.isNotEmpty) {
      try {
        await _client
            .post(
              Uri.parse('$_baseUrl/auth/v1/logout'),
              headers: _baseHeaders(bearerToken: token),
            )
            .timeout(const Duration(seconds: 3));
      } catch (_) {}
    }
    await _saveSession(null);
    _syncState = CloudSyncState.guestOffline;
    _statusMessage = 'Локальный режим (без аккаунта)';
  }

  /// Отправляет один краш-репорт в таблицу `crash_reports` (RLS: только свой `user_id`).
  Future<bool> uploadCrashReport(CrashLogEntry entry) async {
    final token = await _validAccessToken();
    if (token == null) return false;
    try {
      final resp = await _client
          .post(
            Uri.parse('$_baseUrl/rest/v1/crash_reports'),
            headers: _baseHeaders(
              bearerToken: token,
              extra: {'Prefer': 'return=minimal'},
            ),
            body: jsonEncode({
              'user_id': _session!.userId,
              'app_version': BackendConfig.appVersion,
              'platform': entry.platform,
              'error_message': entry.errorMessage,
              'stack_trace': entry.stackTrace,
              'context_info': {'label': entry.contextLabel, 'client_id': entry.id},
            }),
          )
          .timeout(_timeout);
      return resp.statusCode >= 200 && resp.statusCode < 300;
    } catch (_) {
      return false;
    }
  }

  /// Удаляет запись ТО из облака (best-effort; не мешает локальному удалению в офлайне).
  Future<void> deleteServiceLogRemote(String clientId) async {
    final token = await _validAccessToken();
    if (token == null) return;
    try {
      await _client
          .delete(
            Uri.parse('$_baseUrl/rest/v1/service_logs?client_id=eq.${Uri.encodeQueryComponent(clientId)}'),
            headers: _baseHeaders(bearerToken: token),
          )
          .timeout(_timeout);
    } catch (_) {}
  }

  /// Двусторонняя Offline-First синхронизация Гаража, ТО, снимков Time Machine и Crash Guard.
  Future<bool> syncAll({
    required GarageRepository garage,
    required SnapshotRepository snapshots,
    required CrashGuard crashGuard,
  }) async {
    if (!isSignedIn) {
      _syncState = CloudSyncState.guestOffline;
      _statusMessage = 'Локальный режим (без аккаунта)';
      return false;
    }

    _syncState = CloudSyncState.syncing;
    _statusMessage = 'Синхронизация с облаком…';

    try {
      final token = await _validAccessToken();
      if (token == null) {
        _syncState = CloudSyncState.offlineFallback;
        _statusMessage = 'Облако недоступно — работаем локально';
        return false;
      }

      final userId = _session!.userId;

      // 1. Push локальных автомобилей Гаража
      final localVehicles = garage.vehicles;
      if (localVehicles.isNotEmpty) {
        final rows = localVehicles
            .map((v) => {
                  'user_id': userId,
                  'vin': v.vin,
                  'name': v.name,
                  'engine_code': v.engineCode,
                  'gearbox_code': v.gearboxCode,
                  'plate_number': v.plateNumber,
                  'last_oil_change_km': v.lastOilChangeKm,
                  'last_dsg_oil_change_km': v.lastDsgOilChangeKm,
                })
            .toList();
        await _postUpsert('vehicles', 'user_id,vin', rows, token);
      }

      // 2. Push записей сервисной книжки
      final logRows = <Map<String, dynamic>>[];
      for (final v in localVehicles) {
        for (final log in v.serviceLogs) {
          logRows.add({
            'user_id': userId,
            'client_id': log.id,
            'vin': v.vin,
            'service_date': log.date.toIso8601String(),
            'mileage_km': log.mileageKm,
            'title': log.title,
            'cost_rub': log.costRub,
            'notes': log.notes,
          });
        }
      }
      if (logRows.isNotEmpty) {
        await _postUpsert('service_logs', 'user_id,client_id', logRows, token);
      }

      // 3. Push реальных диагностических снимков и бэкапов Time Machine (с контрольной суммой)
      final userSnaps = snapshots.allUserSnapshots;
      if (userSnaps.isNotEmpty) {
        final snapRows = userSnaps
            .map((s) => {
                  'user_id': userId,
                  'client_id': s.id,
                  'vin': s.vin,
                  'vehicle_label': s.vehicleLabel,
                  'adapter_name': s.adapterName,
                  'captured_at': s.timestamp.toIso8601String(),
                  'note': s.note,
                  'dtc_count': s.allDtcs.length,
                  'max_mileage_km': s.maxMileageKm,
                  'coding_checksum': CodingSafetyGuard.computeCodingsChecksum(s.codingsByModule),
                  'payload': s.toJson(),
                })
            .toList();
        await _postUpsert('diagnostic_snapshots', 'user_id,client_id', snapRows, token);
      }

      // 4. Push неотправленных краш-репортов
      for (final err in crashGuard.pendingUploads) {
        final ok = await uploadCrashReport(err);
        if (ok) {
          await crashGuard.markUploaded(err.id);
        }
      }

      // 5. Pull из облака и мягкое слияние с локальными данными
      final remoteVehiclesRaw = await _getList('vehicles?select=*', token);
      final remoteLogsRaw = await _getList('service_logs?select=*&order=service_date.desc', token);
      final remoteSnapsRaw = await _getList(
        'diagnostic_snapshots?select=payload&order=captured_at.asc&limit=50',
        token,
      );

      final logsByVin = <String, List<ServiceLogEntry>>{};
      for (final row in remoteLogsRaw) {
        final vin = row['vin'] as String? ?? '';
        if (vin.isEmpty) continue;
        logsByVin.putIfAbsent(vin, () => []).add(
              ServiceLogEntry(
                id: row['client_id'] as String? ?? (row['id'] as String? ?? ''),
                date: DateTime.tryParse(row['service_date'] as String? ?? '') ?? DateTime.now(),
                mileageKm: (row['mileage_km'] as num?)?.toInt() ?? 0,
                title: row['title'] as String? ?? '',
                costRub: (row['cost_rub'] as num?)?.toInt() ?? 0,
                notes: row['notes'] as String?,
              ),
            );
      }

      final remoteVehicles = remoteVehiclesRaw.map((row) {
        final vin = row['vin'] as String? ?? '';
        return GarageVehicle(
          vin: vin,
          name: row['name'] as String? ?? 'VAG',
          engineCode: row['engine_code'] as String? ?? '',
          gearboxCode: row['gearbox_code'] as String? ?? '',
          plateNumber: row['plate_number'] as String? ?? 'Не указан',
          lastOilChangeKm: (row['last_oil_change_km'] as num?)?.toInt() ?? 0,
          lastDsgOilChangeKm: (row['last_dsg_oil_change_km'] as num?)?.toInt() ?? 0,
          serviceLogs: logsByVin[vin] ?? const [],
        );
      }).toList();

      if (remoteVehicles.isNotEmpty || logsByVin.isNotEmpty) {
        await garage.mergeFromCloud(
          remoteVehicles: remoteVehicles,
          remoteLogsByVin: logsByVin,
        );
      }

      final remoteSnaps = <VehicleSnapshot>[];
      for (final row in remoteSnapsRaw) {
        final payload = row['payload'];
        if (payload is Map<String, dynamic>) {
          remoteSnaps.add(VehicleSnapshot.fromJson(payload));
        }
      }
      if (remoteSnaps.isNotEmpty) {
        await snapshots.mergeFromCloud(remoteSnaps);
      }

      _lastSyncAt = DateTime.now();
      _cloudReachable = true;
      _syncState = CloudSyncState.synced;
      _statusMessage = 'Синхронизировано с облаком';
      return true;
    } catch (_) {
      _cloudReachable = false;
      _syncState = CloudSyncState.offlineFallback;
      _statusMessage = 'Облако недоступно — данные сохранены локально';
      return false;
    }
  }

  Future<String?> _validAccessToken() async {
    final s = _session;
    if (s == null || s.accessToken.isEmpty) return null;
    if (s.isExpiringSoon) {
      final refreshed = await refreshSession();
      if (!refreshed) return _session?.accessToken;
    }
    return _session?.accessToken;
  }

  Future<void> _postUpsert(
    String table,
    String onConflict,
    List<Map<String, dynamic>> rows,
    String token,
  ) async {
    final resp = await _client
        .post(
          Uri.parse('$_baseUrl/rest/v1/$table?on_conflict=$onConflict'),
          headers: _baseHeaders(
            bearerToken: token,
            extra: {'Prefer': 'resolution=merge-duplicates,return=minimal'},
          ),
          body: jsonEncode(rows),
        )
        .timeout(_timeout);
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      throw StateError('Supabase upsert $table HTTP ${resp.statusCode}');
    }
  }

  Future<List<Map<String, dynamic>>> _getList(String pathAndQuery, String token) async {
    final resp = await _client
        .get(
          Uri.parse('$_baseUrl/rest/v1/$pathAndQuery'),
          headers: _baseHeaders(bearerToken: token),
        )
        .timeout(_timeout);
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      throw StateError('Supabase get $pathAndQuery HTTP ${resp.statusCode}');
    }
    final decoded = jsonDecode(utf8.decode(resp.bodyBytes));
    if (decoded is List) {
      return decoded.whereType<Map<String, dynamic>>().toList();
    }
    return const [];
  }

  static CloudSession? _parseAuthSession(
    Map<String, dynamic> body, {
    required String fallbackEmail,
  }) {
    final token = body['access_token'] as String?;
    if (token == null || token.isEmpty) return null;
    final refresh = body['refresh_token'] as String? ?? '';
    final user = body['user'] as Map<String, dynamic>?;
    final userId = user?['id'] as String? ?? '';
    if (userId.isEmpty) return null;
    final email = user?['email'] as String? ?? fallbackEmail;
    final expiresAt = (body['expires_at'] as num?)?.toInt() ??
        ((DateTime.now().millisecondsSinceEpoch ~/ 1000) +
            ((body['expires_in'] as num?)?.toInt() ?? 3600));
    return CloudSession(
      accessToken: token,
      refreshToken: refresh,
      userId: userId,
      email: email,
      expiresAtEpochSec: expiresAt,
    );
  }

  static Map<String, dynamic> _tryDecodeMap(String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (_) {}
    return const {};
  }

  static String _translateAuthError(Map<String, dynamic> body, int statusCode) {
    final msg = (body['msg'] ?? body['error_description'] ?? body['message'] ?? '').toString().toLowerCase();
    if (msg.contains('invalid login') || msg.contains('invalid_credentials')) {
      return 'Неверный email или пароль';
    }
    if (msg.contains('email not confirmed')) {
      return 'Email ещё не подтверждён — перейдите по ссылке из письма';
    }
    if (msg.contains('already registered') || msg.contains('already exists')) {
      return 'Пользователь с таким email уже зарегистрирован — нажмите «Войти»';
    }
    if (msg.contains('rate limit') || statusCode == 429) {
      return 'Слишком много попыток — подождите пару минут и повторите';
    }
    if (statusCode >= 500) {
      return 'Сервер временно недоступен — можно работать в офлайн-режиме';
    }
    return 'Ошибка авторизации ($statusCode)';
  }

  static bool _looksLikeEmail(String email) {
    return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email);
  }

  void dispose() {
    if (_ownsClient) {
      _client.close();
    }
  }
}
