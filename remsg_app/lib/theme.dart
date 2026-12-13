import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoPageTransitionsBuilder;
import 'package:material_ui/material_ui.dart';

Color hexColor(String h) {
  var s = h.replaceFirst('#', '');
  if (s.length == 6) s = 'FF$s';
  return Color(int.tryParse(s, radix: 16) ?? 0xFF5B6CF0);
}

class RC {
  static const primary = Color(0xFF5B6CF0);
  static const violet = Color(0xFF7B5CF0);
  static const sky = Color(0xFF6C8CFF);
  static const ink = Color(0xFF23264F);
  static const muted = Color(0xFF8A8FB8);
  static const peach = Color(0xFFFFE9DC);
  static const peachInk = Color(0xFFF28C4B);
  static const danger = Color(0xFFE5484D);
  static const gold = Color(0xFFF5B53F);

  static const gradient = LinearGradient(
      begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [sky, violet]);

  /// 10 пастельных цветов для списков
  static const listColors = [
    '#5B6CF0', '#9B6CF0', '#F06C9B', '#F28C6C', '#F2B84B',
    '#7BC86C', '#3EBFA6', '#4BA8F2', '#7A84A8', '#E86C6C',
  ];

  static const listEmojis = [
    '✅', '🛒', '🏡', '💼', '🏃', '🎬', '🍿', '📚', '✈️', '🎁', '💡', '🎮',
    '🐱', '🌱', '💊', '🍳', '🎓', '💰', '🎵', '❤️', '⭐', '🔥', '🧹', '🚗',
    '👨‍👩‍👧', '🎂', '🧳', '📝', '🏋️', '🌙',
  ];
}

class Bg {
  static LinearGradient of(BuildContext c) {
    final dark = Theme.of(c).brightness == Brightness.dark;
    return dark
        ? const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter,
            colors: [Color(0xFF15173A), Color(0xFF0E1029)])
        : const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight,
            colors: [Color(0xFFEAEDFF), Color(0xFFF4F1FF), Color(0xFFFBF8FF)]);
  }

  static LinearGradient forList(BuildContext c, Color base) {
    final dark = Theme.of(c).brightness == Brightness.dark;
    if (dark) {
      return LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter,
          colors: [Color.lerp(const Color(0xFF15173A), base, 0.28)!, const Color(0xFF0E1029)]);
    }
    return LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [
      Color.lerp(Colors.white, base, 0.20)!,
      Color.lerp(Colors.white, base, 0.08)!,
      const Color(0xFFFBF9FF),
    ]);
  }
}

extension Ctx on BuildContext {
  bool get isDark => Theme.of(this).brightness == Brightness.dark;
  Color get card => isDark ? const Color(0xFF1E2146) : Colors.white;
  Color get ink => isDark ? const Color(0xFFEDEEFF) : RC.ink;
  Color get muted => isDark ? const Color(0xFF9CA0CC) : RC.muted;
  Color get line => isDark ? const Color(0xFF2C3060) : const Color(0xFFE7E8F7);
}

ThemeData buildTheme(Brightness b) {
  final dark = b == Brightness.dark;
  final scheme = ColorScheme.fromSeed(seedColor: RC.primary, brightness: b, primary: RC.primary);
  final ink = dark ? const Color(0xFFEDEEFF) : RC.ink;
  final base = ThemeData(useMaterial3: true, colorScheme: scheme, brightness: b, fontFamily: 'Nunito',
      fontFamilyFallback: const ['Noto Color Emoji']);
  return base.copyWith(
    scaffoldBackgroundColor: dark ? const Color(0xFF0E1029) : const Color(0xFFF1F2FF),
    textTheme: base.textTheme.apply(bodyColor: ink, displayColor: ink, fontFamily: 'Nunito'),
    appBarTheme: AppBarTheme(backgroundColor: Colors.transparent, elevation: 0, foregroundColor: ink,
        surfaceTintColor: Colors.transparent, centerTitle: false),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: dark ? const Color(0xFF1E2146) : Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: dark ? const Color(0xFF2C3060) : const Color(0xFFE4E6FA))),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: RC.primary, width: 1.6)),
      hintStyle: TextStyle(color: dark ? const Color(0xFF7D81AD) : const Color(0xFFA3A7CC)),
    ),
    snackBarTheme: SnackBarThemeData(behavior: SnackBarBehavior.floating,
        backgroundColor: dark ? const Color(0xFF2C3060) : RC.ink,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
    bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: dark ? const Color(0xFF181B3E) : Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28)))),
    dialogTheme: DialogThemeData(
        backgroundColor: dark ? const Color(0xFF181B3E) : Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24))),
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      // iOS-подобный слайд со свайпом назад и на Android — как в современных мессенджерах
      TargetPlatform.android: CupertinoPageTransitionsBuilder(),
      TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
    }),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) => Colors.white),
      trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? RC.primary : (dark ? const Color(0xFF3A3F72) : const Color(0xFFD5D8F0))),
      trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
    ),
  );
}
