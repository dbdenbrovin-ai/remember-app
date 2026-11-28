/// Публичные настройки подключения. Здесь только URL и publishable-ключ —
/// секретный ключ НИКОГДА не попадает в приложение.
class AppConfig {
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL',
      defaultValue: 'https://bountqocqhmpexzviwrj.supabase.co');
  static const supabaseKey = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY',
      defaultValue: 'sb_publishable_hA0hQZpR3vFKoXqSIhcasw_b6o1szkS');
  static const appName = 'Remember!';
  static const tagline = 'Планируйте. Делитесь. Помните главное.';
  // Версия приложения берётся из pubspec.yaml через package_info_plus (см. О приложении)
}
