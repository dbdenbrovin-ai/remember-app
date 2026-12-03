// Палитра REMsg в духе Telegram (светлая «Day» и тёмная «Night»).
import 'dart:io';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme.dart' show hexColor;
import 'settings.dart';

const tgBlue = Color(0xFF3390EC);

/// Акценты на выбор (первый — классический Telegram, второй — фирменный лавандовый Remember!).
const accentPresets = ['#3390EC', '#5B6CF0', '#8C64D8', '#E25C8F', '#F08A3C', '#4FAE4E', '#21A5A8', '#E0533F'];

class MsPalette {
  MsPalette._(this.dark, this.accent);
  final bool dark;
  final Color accent;

  factory MsPalette.of(BuildContext context) => MsPalette.forDark(Theme.of(context).brightness == Brightness.dark);
  factory MsPalette.forDark(bool dark) => MsPalette._(dark, hexColor(MsSettings.instance.accent));

  bool get classic => accent.toARGB32() == tgBlue.toARGB32();
  Color get bg => dark ? const Color(0xFF0E1621) : Colors.white;
  Color get groupedBg => dark ? const Color(0xFF0E1621) : const Color(0xFFF0F0F4);
  Color get panel => dark ? const Color(0xFF17212B) : Colors.white;
  Color get card => dark ? const Color(0xFF17212B) : Colors.white;
  Color get raised => dark ? const Color(0xFF232E3C) : const Color(0xFFF1F2F6);
  Color get ink => dark ? const Color(0xFFF5F5F5) : const Color(0xFF000000);
  Color get muted => dark ? const Color(0xFF7F91A4) : const Color(0xFF8E8E93);
  Color get separator => dark ? const Color(0xFF0B121A) : const Color(0xFFE6E6EB);
  Color get online => dark ? const Color(0xFF5DB2F4) : accent;
  Color get green => const Color(0xFF4FAE4E);
  Color get danger => const Color(0xFFE53935);
  Color get badgeMuted => dark ? const Color(0xFF3E546A) : const Color(0xFFB8BCC4);
  Color get search => dark ? const Color(0xFF242F3D) : const Color(0xFFEFEFF3);
  Color get bubbleOut => dark
      ? (classic ? const Color(0xFF2B5278) : Color.lerp(const Color(0xFF17212B), accent, 0.55)!)
      : (classic ? const Color(0xFFEFFEDD) : Color.lerp(Colors.white, accent, 0.16)!);
  Color get bubbleIn => dark ? const Color(0xFF182533) : Colors.white;
  Color get outInk => dark ? Colors.white : const Color(0xFF000000);
  Color get inInk => dark ? Colors.white : const Color(0xFF000000);
  Color get outMeta => dark ? const Color(0xFF7DA8D3) : (classic ? const Color(0xFF5DAE53) : accent);
  Color get inMeta => dark ? const Color(0xFF6D7F8F) : const Color(0xFFA1AAB3);
  Color get checks => dark ? const Color(0xFF7DB8F2) : (classic ? const Color(0xFF4FAE4E) : accent);
  Color get link => dark ? const Color(0xFF6AB2F2) : const Color(0xFF168ACD);
}

// ------------------------------------------------------------------ wallpapers
class WallpaperPreset {
  const WallpaperPreset(this.id, this.title, this.light, this.dark, {this.pattern = true});
  final String id, title;
  final List<Color> light, dark;
  final bool pattern;
}

const wallpaperPresets = [
  WallpaperPreset('tg', 'Классика', [Color(0xFFD1E7B4), Color(0xFFE8E2A4), Color(0xFFB9D9A9), Color(0xFFDDE5B0)],
      [Color(0xFF0F1B2A), Color(0xFF1B2B3B), Color(0xFF0F2030), Color(0xFF16263A)]),
  WallpaperPreset('lavender', 'Лаванда', [Color(0xFFDCD6FF), Color(0xFFF1E3FF), Color(0xFFCFE0FF), Color(0xFFE9DDFF)],
      [Color(0xFF1C1A3B), Color(0xFF2A1F4A), Color(0xFF161C3F), Color(0xFF241C45)]),
  WallpaperPreset('ocean', 'Океан', [Color(0xFFA8DDF0), Color(0xFFCDEBFA), Color(0xFF9CCDE8), Color(0xFFC1E4F2)],
      [Color(0xFF0B2233), Color(0xFF0F3047), Color(0xFF0A1E30), Color(0xFF123349)]),
  WallpaperPreset('sunset', 'Закат', [Color(0xFFFFD1B3), Color(0xFFFFE7C2), Color(0xFFF9B9C3), Color(0xFFFFD9C9)],
      [Color(0xFF2B1621), Color(0xFF3A1E25), Color(0xFF261426), Color(0xFF34202B)]),
  WallpaperPreset('mint', 'Мята', [Color(0xFFBFF0DD), Color(0xFFE1F7D6), Color(0xFFB1E5D6), Color(0xFFD5F2E3)],
      [Color(0xFF0D2420), Color(0xFF123028), Color(0xFF0B1F1E), Color(0xFF15302A)]),
  WallpaperPreset('rose', 'Роза', [Color(0xFFF8C8DC), Color(0xFFFBE3EE), Color(0xFFEFC0E6), Color(0xFFF9D7E5)],
      [Color(0xFF2A1426), Color(0xFF3A1A31), Color(0xFF241128), Color(0xFF33182E)]),
  WallpaperPreset('night', 'Космос', [Color(0xFF2B3A67), Color(0xFF3E2F6B), Color(0xFF1E3157), Color(0xFF412E62)],
      [Color(0xFF070B19), Color(0xFF130C26), Color(0xFF060E1D), Color(0xFF120B22)]),
  WallpaperPreset('plain', 'Без узора', [Color(0xFFCAD6E0), Color(0xFFDCE3EA), Color(0xFFC3D0DB), Color(0xFFD6DEE6)],
      [Color(0xFF0E1621), Color(0xFF111B27), Color(0xFF0E1621), Color(0xFF111B27)], pattern: false),
];

WallpaperPreset? presetById(String id) {
  for (final p in wallpaperPresets) {
    if (p.id == id) return p;
  }
  return null;
}

/// Фон чата: пресет с узором, однотонный, градиент из двух цветов или своё фото.
class ChatWallpaper extends StatelessWidget {
  const ChatWallpaper({super.key, required this.spec, this.child, this.dim = 0});
  final String spec;
  final Widget? child;
  final double dim;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    Widget bg;
    if (spec.startsWith('image:')) {
      final f = File(spec.substring(6));
      bg = f.existsSync()
          ? Image.file(f, fit: BoxFit.cover, width: double.infinity, height: double.infinity)
          : _preset(presetById('tg')!, dark);
    } else if (spec.startsWith('solid:')) {
      bg = ColoredBox(color: hexColor(spec.substring(6)));
    } else if (spec.startsWith('gradient:')) {
      final cs = spec.substring(9).split(',').map(hexColor).toList();
      bg = DecoratedBox(
          decoration: BoxDecoration(
              gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: cs.length < 2 ? [cs.first, cs.first] : cs)),
          child: const SizedBox.expand());
    } else {
      bg = _preset(presetById(spec) ?? wallpaperPresets.first, dark);
    }
    final d = dark ? math.max(dim, spec.startsWith('image:') ? 0.25 : 0.0) : dim;
    return Stack(fit: StackFit.expand, children: [
      RepaintBoundary(child: bg),
      if (d > 0) ColoredBox(color: Colors.black.withValues(alpha: d)),
      ?child,
    ]);
  }

  Widget _preset(WallpaperPreset p, bool dark) => CustomPaint(
        painter: _MeshPainter(dark ? p.dark : p.light, pattern: p.pattern, dark: dark),
        child: const SizedBox.expand(),
      );
}

/// Мягкий «меш»-градиент из четырёх цветов + узор из дудлов, как у Telegram.
class _MeshPainter extends CustomPainter {
  _MeshPainter(this.colors, {required this.pattern, required this.dark});
  final List<Color> colors;
  final bool pattern, dark;

  static const _glyphs = [
    Icons.favorite_border_rounded, Icons.star_border_rounded, Icons.music_note_rounded, Icons.local_cafe_outlined,
    Icons.flight_rounded, Icons.pets_rounded, Icons.cake_outlined, Icons.wb_sunny_outlined, Icons.camera_alt_outlined,
    Icons.emoji_emotions_outlined, Icons.headphones_rounded, Icons.icecream_outlined, Icons.bolt_rounded,
    Icons.eco_outlined, Icons.rocket_launch_outlined, Icons.sports_esports_outlined, Icons.brush_outlined,
    Icons.check_circle_outline_rounded, Icons.cloud_outlined, Icons.anchor_rounded,
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(rect, Paint()..color = colors[0]);
    final spots = [Offset(0, 0), Offset(size.width, size.height * .35), Offset(size.width * .1, size.height * .75), Offset(size.width * .9, size.height)];
    for (var i = 0; i < 4; i++) {
      final r = math.max(size.width, size.height) * .75;
      canvas.drawCircle(
          spots[i],
          r,
          Paint()
            ..shader = RadialGradient(colors: [colors[i], colors[i].withValues(alpha: 0)])
                .createShader(Rect.fromCircle(center: spots[i], radius: r)));
    }
    if (!pattern) return;
    final ink = dark ? Colors.white.withValues(alpha: .055) : Colors.black.withValues(alpha: .075);
    const step = 64.0;
    var n = 0;
    for (double y = 10; y < size.height + step; y += step) {
      final row = (y / step).floor();
      for (double x = (row.isEven ? 8 : 40); x < size.width + step; x += step) {
        final g = _glyphs[(n * 7 + row * 3) % _glyphs.length];
        n++;
        final tp = TextPainter(
          text: TextSpan(text: String.fromCharCode(g.codePoint), style: TextStyle(fontFamily: g.fontFamily, package: g.fontPackage, fontSize: 24, color: ink)),
          textDirection: TextDirection.ltr,
        )..layout();
        canvas.save();
        canvas.translate(x, y);
        canvas.rotate(((n % 5) - 2) * 0.22);
        tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
        canvas.restore();
      }
    }
  }

  @override
  bool shouldRepaint(covariant _MeshPainter old) => old.colors != colors || old.dark != dark || old.pattern != pattern;
}

/// Тема всего мессенджера (Material 3, но с телеграмными цветами и плотностью).
ThemeData messengerTheme(ThemeData base, MsPalette p) {
  final scheme = base.colorScheme.copyWith(primary: p.accent, secondary: p.accent, surface: p.panel, onSurface: p.ink);
  return base.copyWith(
    colorScheme: scheme,
    scaffoldBackgroundColor: p.bg,
    dividerColor: p.separator,
    appBarTheme: AppBarTheme(
      backgroundColor: p.panel,
      surfaceTintColor: Colors.transparent,
      foregroundColor: p.ink,
      elevation: 0,
      scrolledUnderElevation: 0.5,
      centerTitle: base.platform == TargetPlatform.iOS,
      titleTextStyle: TextStyle(fontFamily: 'Nunito', fontFamilyFallback: const ['Noto Color Emoji'], fontSize: 18, fontWeight: FontWeight.w800, color: p.ink),
    ),
    textSelectionTheme: TextSelectionThemeData(cursorColor: p.accent, selectionHandleColor: p.accent),
    floatingActionButtonTheme: FloatingActionButtonThemeData(backgroundColor: p.accent, foregroundColor: Colors.white, shape: const CircleBorder(), elevation: 3, focusElevation: 3, hoverElevation: 4, highlightElevation: 5, focusColor: Colors.transparent),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.all(Colors.white),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? p.accent : (p.dark ? const Color(0xFF3E546A) : const Color(0xFFD5D5DA))),
      trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
    ),
    sliderTheme: SliderThemeData(activeTrackColor: p.accent, thumbColor: p.accent, inactiveTrackColor: p.accent.withValues(alpha: .2)),
    radioTheme: RadioThemeData(fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? p.accent : p.muted)),
    checkboxTheme: CheckboxThemeData(fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? p.accent : Colors.transparent)),
    bottomSheetTheme: BottomSheetThemeData(backgroundColor: p.card, surfaceTintColor: Colors.transparent),
    dialogTheme: DialogThemeData(backgroundColor: p.card, surfaceTintColor: Colors.transparent),
    popupMenuTheme: PopupMenuThemeData(color: p.card, surfaceTintColor: Colors.transparent, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: p.search,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: p.accent, width: 1.2)),
      hintStyle: TextStyle(color: p.muted),
    ),
    listTileTheme: ListTileThemeData(iconColor: p.accent, textColor: p.ink),
  );
}
