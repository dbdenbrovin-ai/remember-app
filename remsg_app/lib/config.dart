/// Публичные настройки подключения. Здесь только URL и publishable-ключ —
/// секретный ключ НИКОГДА не попадает в приложение.
class AppConfig {
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL',
      defaultValue: 'https://bountqocqhmpexzviwrj.supabase.co');
  static const supabaseKey = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY',
      defaultValue: 'sb_publishable_hA0hQZpR3vFKoXqSIhcasw_b6o1szkS');
  static const appName = 'REMsg';
  static const tagline = 'Быстро. Просто. По делу.';
  // Версия приложения задаётся в pubspec.yaml; здесь — для экрана «О REMsg».
  static const version = '1.1.0';
}
