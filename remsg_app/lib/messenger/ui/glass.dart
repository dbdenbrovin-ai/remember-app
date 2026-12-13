// Liquid Glass (iOS 26) — общие стеклянные примитивы REMsg 1.1.0:
// размытая подложка, полупрозрачная заливка, бликовая рамка 1px, мягкая тень и пружинное нажатие.
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../settings.dart';
import '../theme.dart';

class Glass {
  Glass._();
  static const blur = 20.0;
  static const rimAlpha = .14;

  /// Заливка стекла: тёплый тёмный полупрозрачный / светлый молочный.
  static Color fill(MsPalette p, {double? alpha}) =>
      p.dark ? const Color(0xFF1E1A1C).withValues(alpha: alpha ?? .62) : Colors.white.withValues(alpha: alpha ?? .72);

  /// Бликовая рамка 1px.
  static Color rim(MsPalette p) => p.dark ? Colors.white.withValues(alpha: rimAlpha) : Colors.white.withValues(alpha: .9);

  static List<BoxShadow> shadow(MsPalette p, {double strength = 1}) => [
        BoxShadow(color: Colors.black.withValues(alpha: (p.dark ? .32 : .09) * strength), blurRadius: 22, offset: const Offset(0, 8)),
      ];

  /// Без размытия в режиме экономии батареи — заливка плотнее.
  static bool get cheap => MsSettings.instance.batterySaver;
}

/// Стеклянная подложка: капсула, карточка или круг.
class GlassBox extends StatelessWidget {
  const GlassBox({
    super.key,
    required this.child,
    this.radius = 28,
    this.padding,
    this.width,
    this.height,
    this.fill,
    this.blur = Glass.blur,
    this.shadow = true,
    this.circle = false,
    this.rim = true,
  });
  final Widget child;
  final double radius, blur;
  final EdgeInsetsGeometry? padding;
  final double? width, height;
  final Color? fill;
  final bool shadow, circle, rim;

  @override
  Widget build(BuildContext context) {
    final p = MsPalette.of(context);
    final cheap = Glass.cheap;
    final base = fill ?? Glass.fill(p, alpha: cheap ? (p.dark ? .94 : .96) : null);
    final br = circle ? null : BorderRadius.circular(radius);
    final deco = BoxDecoration(
      shape: circle ? BoxShape.circle : BoxShape.rectangle,
      borderRadius: br,
      // блик сверху: заливка чуть светлее у верхнего края
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color.alphaBlend(Colors.white.withValues(alpha: p.dark ? .07 : .25), base), base],
      ),
      border: rim ? Border.all(color: Glass.rim(p), width: 1) : null,
    );
    Widget box = Container(width: width, height: height, padding: padding, decoration: deco, child: child);
    if (!cheap && blur > 0) {
      box = BackdropFilter(filter: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur), child: box);
    }
    box = circle ? ClipOval(child: box) : ClipRRect(borderRadius: br!, child: box);
    if (!shadow) return box;
    return DecoratedBox(
      decoration: BoxDecoration(shape: circle ? BoxShape.circle : BoxShape.rectangle, borderRadius: br, boxShadow: Glass.shadow(p)),
      child: box,
    );
  }
}

/// Пружинное «вдавливание» при нажатии (микро-взаимодействие как в iOS 26).
class PressScale extends StatefulWidget {
  const PressScale({super.key, required this.child, this.onTap, this.onLongPress, this.scale = .9, this.haptic = true});
  final Widget child;
  final VoidCallback? onTap, onLongPress;
  final double scale;
  final bool haptic;
  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale> {
  bool _down = false;
  void _set(bool v) {
    if (_down != v && mounted) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null || widget.onLongPress != null;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: enabled ? (_) => _set(true) : null,
      onTapUp: enabled ? (_) => _set(false) : null,
      onTapCancel: () => _set(false),
      onTap: widget.onTap == null
          ? null
          : () {
              if (widget.haptic && MsSettings.instance.animations) HapticFeedback.selectionClick();
              widget.onTap!();
            },
      onLongPress: widget.onLongPress,
      child: AnimatedScale(
        scale: _down ? widget.scale : 1,
        duration: Duration(milliseconds: _down ? 90 : 420),
        curve: _down ? Curves.easeOut : Curves.elasticOut,
        child: widget.child,
      ),
    );
  }
}

/// Круглая стеклянная кнопка (42–46 px). [filled] — залитая акцентом (например, «Сохранить» ✓).
class GlassIconButton extends StatelessWidget {
  const GlassIconButton({super.key, this.icon, this.onTap, this.onLongPress, this.size = 44, this.tooltip, this.color, this.filled, this.child, this.badge, this.glassFill});
  /// Своя заливка стекла (например, полупрозрачная белая поверх цветного баннера).
  final Color? glassFill;
  final IconData? icon;
  final VoidCallback? onTap, onLongPress;
  final double size;
  final String? tooltip;
  final Color? color, filled;
  final Widget? child;
  final Widget? badge;

  @override
  Widget build(BuildContext context) {
    final p = MsPalette.of(context);
    final f = filled;
    final ink = color ?? (f != null ? (f.computeLuminance() > .3 ? const Color(0xFF1B1416) : Colors.white) : p.ink);
    final inner = child ?? Icon(icon, size: size * .5, color: ink);
    Widget body = f != null
        ? Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: f,
              border: Border.all(color: Colors.white.withValues(alpha: .22)),
              boxShadow: [BoxShadow(color: f.withValues(alpha: .45), blurRadius: 16, offset: const Offset(0, 6))],
            ),
            alignment: Alignment.center,
            child: inner,
          )
        : GlassBox(circle: true, width: size, height: size, fill: glassFill, child: Center(child: inner));
    if (badge != null) body = Stack(clipBehavior: Clip.none, children: [body, Positioned(right: -4, top: -4, child: badge!)]);
    return Semantics(
      button: true,
      label: tooltip,
      child: PressScale(onTap: onTap, onLongPress: onLongPress, child: body),
    );
  }
}

/// Стеклянная капсула с текстом (например, «Изм.»).
class GlassPillButton extends StatelessWidget {
  const GlassPillButton({super.key, required this.label, this.onTap, this.height = 44, this.color, this.icon, this.glassFill});
  final String label;
  final Color? glassFill;
  final VoidCallback? onTap;
  final double height;
  final Color? color;
  final IconData? icon;
  @override
  Widget build(BuildContext context) {
    final p = MsPalette.of(context);
    return PressScale(
      onTap: onTap,
      child: GlassBox(
        radius: height / 2,
        height: height,
        fill: glassFill,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[Icon(icon, size: 19, color: color ?? p.ink), const SizedBox(width: 6)],
          Text(label, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: color ?? p.ink)),
        ]),
      ),
    );
  }
}

/// Плавающая верхняя стеклянная панель: слева / по центру / справа.
class GlassTopBar extends StatelessWidget {
  const GlassTopBar({super.key, this.leading, this.center, this.trailing = const [], this.bottom});
  final Widget? leading, center, bottom;
  final List<Widget> trailing;
  static const height = 60.0;
  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return Padding(
      padding: EdgeInsets.fromLTRB(12, top + 6, 12, 6),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        SizedBox(
          height: 48,
          child: Row(children: [
            ?leading,
            const SizedBox(width: 8),
            Expanded(child: Center(child: center ?? const SizedBox())),
            const SizedBox(width: 8),
            for (var i = 0; i < trailing.length; i++) ...[if (i > 0) const SizedBox(width: 8), trailing[i]],
          ]),
        ),
        ?bottom,
      ]),
    );
  }
}

/// Плавное появление: сдвиг + прозрачность + лёгкая пружина. Без таймеров — через Interval.
class SlideFadeIn extends StatefulWidget {
  const SlideFadeIn({
    super.key,
    required this.child,
    this.delay = Duration.zero,
    this.duration = const Duration(milliseconds: 420),
    this.offset = const Offset(0, .25),
    this.enabled = true,
    this.scaleFrom = .96,
    this.alignment = Alignment.center,
  });
  final Widget child;
  final Duration delay, duration;
  final Offset offset;
  final bool enabled;
  final double scaleFrom;
  final Alignment alignment;
  @override
  State<SlideFadeIn> createState() => _SlideFadeInState();
}

class _SlideFadeInState extends State<SlideFadeIn> with SingleTickerProviderStateMixin {
  late final AnimationController _c;
  late final Animation<double> _fade, _move, _scale;

  @override
  void initState() {
    super.initState();
    final total = widget.delay + widget.duration;
    _c = AnimationController(vsync: this, duration: total);
    final start = total.inMicroseconds == 0 ? 0.0 : widget.delay.inMicroseconds / total.inMicroseconds;
    _fade = CurvedAnimation(parent: _c, curve: Interval(start, math.min(1, start + (1 - start) * .6), curve: Curves.easeOut));
    _move = CurvedAnimation(parent: _c, curve: Interval(start, 1, curve: Curves.easeOutCubic));
    _scale = CurvedAnimation(parent: _c, curve: Interval(start, 1, curve: Curves.easeOutBack));
    if (!widget.enabled || MsSettings.instance.reduceMotion) {
      _c.value = 1;
    } else {
      _c.forward();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      child: widget.child,
      builder: (context, child) {
        return Opacity(
          opacity: _fade.value.clamp(0, 1),
          child: FractionalTranslation(
            translation: widget.offset * (1 - _move.value),
            child: Transform.scale(scale: widget.scaleFrom + (1 - widget.scaleFrom) * _scale.value, alignment: widget.alignment, child: child),
          ),
        );
      },
    );
  }
}

class LiquidNavItem {
  const LiquidNavItem({required this.label, this.icon, this.activeIcon, this.badge = 0, this.dot = false, this.custom});
  final String label;
  final IconData? icon, activeIcon;
  final int badge;
  final bool dot;

  /// Своя иконка (например, мини-аватар пользователя на вкладке «Настройки»).
  final Widget Function(bool active)? custom;
}

/// Плавающая стеклянная нижняя панель-капсула со скользящей «линзой» активной вкладки.
class LiquidNavBar extends StatelessWidget {
  const LiquidNavBar({super.key, required this.items, required this.index, required this.onTap});
  final List<LiquidNavItem> items;
  final int index;
  final ValueChanged<int> onTap;
  static const barHeight = 64.0;

  /// Сколько места оставить снизу в списках под плавающую панель.
  static double reserve(BuildContext context) => barHeight + math.max(12, MediaQuery.viewPaddingOf(context).bottom) + 18;

  @override
  Widget build(BuildContext context) {
    final p = MsPalette.of(context);
    final bottom = MediaQuery.paddingOf(context).bottom;
    final slow = MsSettings.instance.reduceMotion;
    return Padding(
      padding: EdgeInsets.fromLTRB(18, 0, 18, math.max(12, bottom)),
      child: GlassBox(
        radius: 34,
        height: barHeight,
        padding: const EdgeInsets.all(5),
        child: LayoutBuilder(builder: (context, c) {
          final w = c.maxWidth / items.length;
          return Stack(children: [
            AnimatedPositioned(
              duration: Duration(milliseconds: slow ? 0 : 520),
              curve: Curves.easeOutBack,
              left: index * w,
              top: 0,
              bottom: 0,
              width: w,
              child: DecoratedBox(
                key: const ValueKey('liquid-nav-indicator'),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(28),
                  color: p.dark ? Colors.white.withValues(alpha: .11) : p.accent.withValues(alpha: .13),
                  border: Border.all(color: Colors.white.withValues(alpha: p.dark ? .10 : .7)),
                ),
              ),
            ),
            Row(children: [
              for (var i = 0; i < items.length; i++)
                Expanded(
                  child: PressScale(
                    key: ValueKey('nav-tab-$i'),
                    onTap: () => onTap(i),
                    scale: .86,
                    child: _NavCell(item: items[i], active: i == index),
                  ),
                ),
            ]),
          ]);
        }),
      ),
    );
  }
}

class _NavCell extends StatelessWidget {
  const _NavCell({required this.item, required this.active});
  final LiquidNavItem item;
  final bool active;
  @override
  Widget build(BuildContext context) {
    final p = MsPalette.of(context);
    final color = active ? p.accent : p.ink.withValues(alpha: .78);
    final icon = item.custom?.call(active) ?? Icon(active ? (item.activeIcon ?? item.icon) : item.icon, size: 25, color: color);
    return Column(mainAxisAlignment: MainAxisAlignment.center, children: [
      Stack(clipBehavior: Clip.none, children: [
        AnimatedScale(scale: active ? 1.08 : 1, duration: const Duration(milliseconds: 300), curve: Curves.easeOutBack, child: icon),
        if (item.badge > 0)
          Positioned(
            right: -14,
            top: -6,
            child: Container(
              constraints: const BoxConstraints(minWidth: 19),
              height: 19,
              padding: const EdgeInsets.symmetric(horizontal: 5),
              decoration: BoxDecoration(
                color: p.danger,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: p.dark ? const Color(0xFF1E1A1C) : Colors.white, width: 1.5),
              ),
              alignment: Alignment.center,
              child: Text(item.badge > 99 ? '99+' : item.badge.toString(), style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800, height: 1)),
            ),
          ),
        if (item.dot)
          Positioned(right: -3, top: -2, child: Container(width: 10, height: 10, decoration: BoxDecoration(color: p.danger, shape: BoxShape.circle))),
      ]),
      const SizedBox(height: 3),
      Text(
        item.label,
        maxLines: 1,
        overflow: TextOverflow.fade,
        softWrap: false,
        style: TextStyle(fontSize: 10.5, height: 1.1, fontWeight: active ? FontWeight.w800 : FontWeight.w600, color: color),
      ),
    ]);
  }
}

/// Цветная квадратная иконка iOS (30×30, радиус 8) с лёгким градиентом.
class SquircleIcon extends StatelessWidget {
  const SquircleIcon(this.icon, {super.key, required this.color, this.size = 30});
  final IconData icon;
  final Color color;
  final double size;
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(size * .27),
          gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color.lerp(color, Colors.white, .14)!, color]),
        ),
        child: Icon(icon, color: Colors.white, size: size * .62),
      );
}

/// Перекрывающиеся кружки цветов (строка «Ваш цвет»).
class ColorSwatches extends StatelessWidget {
  const ColorSwatches({super.key, required this.colors, this.size = 24});
  final List<Color> colors;
  final double size;
  @override
  Widget build(BuildContext context) {
    final p = MsPalette.of(context);
    return SizedBox(
      width: size + (colors.length - 1) * size * .62,
      height: size,
      child: Stack(children: [
        for (var i = colors.length - 1; i >= 0; i--)
          Positioned(
            left: i * size * .62,
            child: Container(
              width: size,
              height: size,
              decoration: BoxDecoration(shape: BoxShape.circle, color: colors[i], border: Border.all(color: p.card, width: 2)),
            ),
          ),
      ]),
    );
  }
}

/// Капсула поиска (радиус 22) с полупрозрачной заливкой.
class GlassSearchField extends StatelessWidget {
  const GlassSearchField({super.key, required this.controller, this.onChanged, this.onTap, this.onClear, this.hint = 'Поиск', this.focusNode});
  final TextEditingController controller;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onTap, onClear;
  final String hint;
  final FocusNode? focusNode;
  @override
  Widget build(BuildContext context) {
    final p = MsPalette.of(context);
    return GlassBox(
      radius: 22,
      height: 44,
      shadow: false,
      fill: p.dark ? Colors.white.withValues(alpha: .08) : Colors.black.withValues(alpha: .055),
      rim: p.dark,
      padding: const EdgeInsets.only(left: 12, right: 4),
      child: Row(children: [
        Icon(Icons.search_rounded, color: p.muted, size: 21),
        const SizedBox(width: 8),
        Expanded(
          child: TextField(
            controller: controller,
            focusNode: focusNode,
            onChanged: onChanged,
            onTap: onTap,
            textInputAction: TextInputAction.search,
            style: TextStyle(fontSize: 16, color: p.ink),
            decoration: InputDecoration(
              isCollapsed: true,
              filled: false,
              hintText: hint,
              hintStyle: TextStyle(color: p.muted, fontSize: 16),
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
            ),
          ),
        ),
        ListenableBuilder(
          listenable: controller,
          builder: (context, _) => controller.text.isEmpty
              ? const SizedBox(width: 8)
              : IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: Icon(Icons.cancel_rounded, color: p.muted, size: 19),
                  onPressed: () {
                    controller.clear();
                    onChanged?.call('');
                    onClear?.call();
                  },
                ),
        ),
      ]),
    );
  }
}

/// Стеклянная шапка экрана: круглая кнопка «назад», капсула-заголовок, действия справа.
class GlassAppBar extends StatelessWidget implements PreferredSizeWidget {
  const GlassAppBar({super.key, this.title, this.titleWidget, this.actions = const [], this.leading});
  final String? title;
  final Widget? titleWidget, leading;
  final List<Widget> actions;
  @override
  Size get preferredSize => const Size.fromHeight(64);
  @override
  Widget build(BuildContext context) {
    final p = MsPalette.of(context);
    final canPop = ModalRoute.of(context)?.canPop ?? false;
    final lead = leading ??
        (canPop
            ? GlassIconButton(key: const ValueKey('glass-back'), icon: Icons.arrow_back_ios_new_rounded, tooltip: 'Назад', onTap: () => Navigator.maybePop(context))
            : const SizedBox(width: 44));
    final hasTitle = title != null || titleWidget != null;
    return GlassTopBar(
      leading: lead,
      center: hasTitle
          ? GlassBox(
              radius: 22,
              height: 44,
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: Center(
                widthFactor: 1,
                child: DefaultTextStyle.merge(
                  style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800, color: p.ink),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  child: titleWidget ?? Text(title!),
                ),
              ),
            )
          : null,
      trailing: actions.isEmpty ? const [SizedBox(width: 44)] : actions,
    );
  }
}
