/// Публичная конфигурация бэкенда «Жора Диагност» (Supabase).
///
/// Безопасность: в клиенте используется ТОЛЬКО публичный publishable-ключ.
/// Секретные ключи (service_role) никогда не включаются в клиентский код.
/// Для переезда на собственный/российский self-hosted сервер Supabase достаточно
/// передать `--dart-define=SUPABASE_URL=...` и `--dart-define=SUPABASE_PUBLISHABLE_KEY=...`.
class BackendConfig {
  static const String appVersion = '1.1.0';

  static const String supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://oknwjwnzkgarvpadwljl.supabase.co',
  );

  static const String supabasePublishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
    defaultValue: 'sb_publishable_Q4tfqrHJnXfzc0IgMa4DuQ_PdhroK_i',
  );

  static bool get isConfigured =>
      supabaseUrl.isNotEmpty && supabasePublishableKey.isNotEmpty;
}
