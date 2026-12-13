// Палитра REMsg в духе Telegram (светлая «Day» и тёмная «Night»).
import 'dart:io';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme.dart' show hexColor;
import 'settings.dart';

const tgBlue = Color(0xFF3390EC);

/// Акценты на выбор (Liquid Glass): роза как на iOS 26, классический Telegram, мята, фиалка, янтарь…
const accentPresets = ['#E497A3', '#3390EC', '#3DBE8B', '#8C64D8', '#F2A93B', '#E0533F', '#21A5A8', '#5B6CF0'];

String accentName(String hex) => switch (hex.toUpperCase()) {
      '#E497A3' => 'Роза',
      '#3390EC' => 'Telegram',
      '#3DBE8B' => 'Мята',
      '#8C64D8' => 'Фиалка',
      '#F2A93B' => 'Янтарь',
      '#E0533F' => 'Коралл',
      '#21A5A8' => 'Бирюза',
      '#5B6CF0' => 'Лаванда',
      _ => hex,
    };

/// Цвета профиля (обложка, кольцо аватара). Первый — тёплый малиновый, как на скриншотах iOS 26.
const profileColorPresets = ['#C0485F', '#E497A3', '#3390EC', '#3DBE8B', '#8C64D8', '#F2A93B', '#E0533F', '#21A5A8', '#5B6CF0', '#6E6A70'];

class MsPalette {
  MsPalette._(this.dark, this.accent);
  final bool dark;
  final Color accent;

  factory MsPalette.of(BuildContext context) => MsPalette.forDark(Theme.of(context).brightness == Brightness.dark);
  factory MsPalette.forDark(bool dark) => MsPalette._(dark, hexColor(MsSettings.instance.accent));

  bool get classic => accent.toARGB32() == tgBlue.toARGB32();
  // Liquid Glass (iOS 26): глубокий тёплый чёрный фон и карточки #1E1B1C / #242022.
  Color get bg => dark ? const Color(0xFF111011) : Colors.white;
  Color get groupedBg => dark ? const Color(0xFF111011) : const Color(0xFFF2F2F7);
  Color get panel => dark ? const Color(0xFF1A1718) : Colors.white;
  Color get card => dark ? const Color(0xFF1E1B1C) : Colors.white;
  Color get raised => dark ? const Color(0xFF242022) : const Color(0xFFF1F1F5);
  Color get ink => dark ? const Color(0xFFF7F3F4) : const Color(0xFF000000);
  Color get muted => dark ? const Color(0xFF9C9296) : const Color(0xFF8E8E93);
  Color get separator => dark ? const Color(0xFF2E2A2C) : const Color(0xFFE5E5EA);
  Color get online => dark ? Color.lerp(accent, Colors.white, .2)! : accent;
  Color get green => const Color(0xFF34C759);
  Color get danger => const Color(0xFFFF453A);
  Color get badgeMuted => dark ? const Color(0xFF4A4346) : const Color(0xFFB8BCC4);
  Color get search => dark ? const Color(0xFF231F21) : const Color(0xFFEEEEF2);
  /// Цвет текста поверх акцента (кнопки, исходящие пузыри): тёмный на светлых акцентах (роза, мята, янтарь).
  Color get onAccent => accent.computeLuminance() > .3 ? const Color(0xFF1B1416) : Colors.white;
  Color get bubbleOut => dark ? accent : Color.lerp(accent, Colors.white, .08)!;
  /// Входящие: тёмное матовое стекло rgba(26,23,25,.80) / светлое стекло.
  Color get bubbleIn => dark ? const Color(0xCC1A1719) : Colors.white.withValues(alpha: .9);
  Color get outInk => onAccent;
  Color get inInk => dark ? Colors.white : const Color(0xFF000000);
  Color get outMeta => onAccent.withValues(alpha: .62);
  Color get inMeta => dark ? Colors.white.withValues(alpha: .5) : const Color(0xFF8E8E93);
  Color get checks => accent;
  Color get link => dark ? const Color(0xFF7CC0FF) : const Color(0xFF168ACD);
}

// ------------------------------------------------------------------ wallpapers
class WallpaperPreset {
  const WallpaperPreset(this.id, this.title, this.light, this.dark, {this.pattern = true, this.style = 'doodle'});
  final String id, title;
  final List<Color> light, dark;
  final bool pattern;

  /// doodle — дудлы как в Telegram, stars — звёздное небо, petals — лепестки сакуры.
  final String style;
}

const wallpaperPresets = [
  WallpaperPreset('sakura', 'Сакура', [Color(0xFFF9D3DC), Color(0xFFFBE8EE), Color(0xFFF1C2D1), Color(0xFFFADCE4)],
      [Color(0xFF2A1218), Color(0xFF3A1822), Color(0xFF1C0D13), Color(0xFF33141F)], style: 'petals'),
  WallpaperPreset('midnight', 'Полночь', [Color(0xFFC9D3F2), Color(0xFFDDE3F8), Color(0xFFBFC9EE), Color(0xFFD4DBF5)],
      [Color(0xFF0A0B16), Color(0xFF16173A), Color(0xFF080A18), Color(0xFF1B1531)], style: 'stars'),
  WallpaperPreset('starry', 'Звёзды', [Color(0xFF26305C), Color(0xFF3B2C66), Color(0xFF1B2A52), Color(0xFF3A2A5C)],
      [Color(0xFF05060F), Color(0xFF0F0B22), Color(0xFF040915), Color(0xFF120A20)], style: 'stars'),
  WallpaperPreset('aurora', 'Сияние', [Color(0xFFC8F1E4), Color(0xFFD9E8FB), Color(0xFFE6D9FA), Color(0xFFC6EEF0)],
      [Color(0xFF061A1A), Color(0xFF0E2533), Color(0xFF1A1233), Color(0xFF07211F)], style: 'stars'),
  WallpaperPreset('velvet', 'Бархат', [Color(0xFFEAD3F2), Color(0xFFF6E4EE), Color(0xFFDCCBF0), Color(0xFFF1D9E6)],
      [Color(0xFF1B0F1A), Color(0xFF2B1426), Color(0xFF120A14), Color(0xFF24101E)], pattern: false),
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
  const ChatWallpaper({super.key, required this.spec, this.child, this.dim = 0, this.scrim = false});
  final String spec;
  final Widget? child;
  final double dim;
  final bool scrim;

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
      // мягкий scrim сверху и снизу — текст под стеклянными панелями всегда читается
      if (scrim)
        IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: const [0, .18, .8, 1],
                colors: [
                  Colors.black.withValues(alpha: dark ? .38 : .10),
                  Colors.transparent,
                  Colors.transparent,
                  Colors.black.withValues(alpha: dark ? .32 : .06),
                ],
              ),
            ),
          ),
        ),
      ?child,
    ]);
  }

  Widget _preset(WallpaperPreset p, bool dark) => CustomPaint(
        painter: _MeshPainter(dark ? p.dark : p.light, pattern: p.pattern, dark: dark || p.id == 'starry', style: p.style),
        child: const SizedBox.expand(),
      );
}

/// Мягкий «меш»-градиент из четырёх цветов + узор из дудлов, как у Telegram.
class _MeshPainter extends CustomPainter {
  _MeshPainter(this.colors, {required this.pattern, required this.dark, this.style = 'doodle'});
  final List<Color> colors;
  final bool pattern, dark;
  final String style;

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
    if (style == 'stars') return _stars(canvas, size);
    if (style == 'petals') return _petals(canvas, size);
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

  /// Звёздное небо: россыпь точек и редкие четырёхлучевые искры.
  void _stars(Canvas canvas, Size size) {
    final rnd = math.Random(11);
    final n = (size.width * size.height / 1500).clamp(40, 900).round();
    final base = dark ? Colors.white : const Color(0xFF2A2F5A);
    final dot = Paint();
    for (var i = 0; i < n; i++) {
      final o = Offset(rnd.nextDouble() * size.width, rnd.nextDouble() * size.height);
      final r = .35 + rnd.nextDouble() * 1.15;
      dot.color = base.withValues(alpha: (dark ? .25 : .12) + rnd.nextDouble() * (dark ? .55 : .2));
      canvas.drawCircle(o, r, dot);
    }
    final glow = Paint()..color = base.withValues(alpha: dark ? .7 : .25);
    for (var i = 0; i < n ~/ 40 + 3; i++) {
      final o = Offset(rnd.nextDouble() * size.width, rnd.nextDouble() * size.height);
      final r = 3 + rnd.nextDouble() * 4;
      final path = Path()
        ..moveTo(o.dx, o.dy - r * 2)
        ..quadraticBezierTo(o.dx, o.dy, o.dx + r * 2, o.dy)
        ..quadraticBezierTo(o.dx, o.dy, o.dx, o.dy + r * 2)
        ..quadraticBezierTo(o.dx, o.dy, o.dx - r * 2, o.dy)
        ..quadraticBezierTo(o.dx, o.dy, o.dx, o.dy - r * 2);
      canvas.drawPath(path, glow);
    }
  }

  /// Лепестки сакуры: цветки из пяти лепестков и отдельные падающие лепестки.
  void _petals(Canvas canvas, Size size) {
    final rnd = math.Random(5);
    final ink = Paint()..color = dark ? const Color(0xFFFFB7C9).withValues(alpha: .10) : const Color(0xFFB2405F).withValues(alpha: .09);
    const step = 78.0;
    var row = 0;
    for (double y = 20; y < size.height + step; y += step, row++) {
      for (double x = row.isEven ? 18 : 56; x < size.width + step; x += step) {
        final c = Offset(x + (rnd.nextDouble() - .5) * 26, y + (rnd.nextDouble() - .5) * 26);
        canvas.save();
        canvas.translate(c.dx, c.dy);
        canvas.rotate(rnd.nextDouble() * math.pi);
        if (rnd.nextDouble() < .45) {
          final r = 6 + rnd.nextDouble() * 4;
          for (var k = 0; k < 5; k++) {
            canvas.drawOval(Rect.fromCenter(center: Offset(0, -r * .95), width: r * 1.0, height: r * 1.7), ink);
            canvas.rotate(2 * math.pi / 5);
          }
        } else {
          final r = 4 + rnd.nextDouble() * 4;
          canvas.drawOval(Rect.fromCenter(center: Offset.zero, width: r, height: r * 1.8), ink);
        }
        canvas.restore();
      }
    }
  }

  @override
  bool shouldRepaint(covariant _MeshPainter old) => old.colors != colors || old.dark != dark || old.pattern != pattern || old.style != style;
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
    bottomSheetTheme: BottomSheetThemeData(backgroundColor: p.card, surfaceTintColor: Colors.transparent, dragHandleColor: p.muted.withValues(alpha: .5), shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(30)))),
    dialogTheme: DialogThemeData(backgroundColor: p.card, surfaceTintColor: Colors.transparent, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26))),
    popupMenuTheme: PopupMenuThemeData(color: p.dark ? const Color(0xF2242022) : const Color(0xF7FFFFFF), surfaceTintColor: Colors.transparent, elevation: 8, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: BorderSide(color: Colors.white.withValues(alpha: p.dark ? .1 : .6)))),
    snackBarTheme: SnackBarThemeData(behavior: SnackBarBehavior.floating, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20))),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: p.search,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: p.accent, width: 1.2)),
      hintStyle: TextStyle(color: p.muted),
    ),
    listTileTheme: ListTileThemeData(iconColor: p.accent, textColor: p.ink),
  );
}
