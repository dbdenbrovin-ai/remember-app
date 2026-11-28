import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models.dart';
import '../store.dart';
import '../theme.dart';

// ------------------------------------------------------------ scope
class AppScope extends InheritedNotifier<AppStore> {
  const AppScope({super.key, required AppStore store, required super.child}) : super(notifier: store);
  static AppStore of(BuildContext c) => c.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;
  static AppStore read(BuildContext c) => c.getInheritedWidgetOfExactType<AppScope>()!.notifier!;
}

extension StoreCtx on BuildContext {
  AppStore get store => AppScope.of(this);
  AppStore get storeRead => AppScope.read(this);
  void toast(String m) {
    ScaffoldMessenger.of(this)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m, style: const TextStyle(fontWeight: FontWeight.w600))));
  }
}

final themeMode = ValueNotifier<ThemeMode>(ThemeMode.system);
Future<void> loadThemeMode() async {
  final p = await SharedPreferences.getInstance();
  themeMode.value = ThemeMode.values[p.getInt('themeMode') ?? 0];
}

Future<void> saveThemeMode(ThemeMode m) async {
  themeMode.value = m;
  final p = await SharedPreferences.getInstance();
  await p.setInt('themeMode', m.index);
}

// ------------------------------------------------------------ avatar
class Avatar extends StatelessWidget {
  const Avatar(this.p, {super.key, this.size = 40, this.ring = false, this.zoomable = false});
  final Profile? p;
  final double size;
  final bool ring;

  /// Нажатие открывает аватар на весь экран с масштабированием
  final bool zoomable;

  Widget _fallback(BuildContext context, Color c) {
    final emoji = p?.avatarEmoji;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight,
            colors: [Color.lerp(c, Colors.white, 0.25)!, c]),
      ),
      alignment: Alignment.center,
      child: emoji != null && emoji.isNotEmpty
          ? Text(emoji, style: TextStyle(fontSize: size * 0.5))
          : Text(p?.initials ?? '?',
              style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: size * 0.38)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = hexColor(p?.avatarColor ?? '#5B6CF0');
    final url = p?.avatarUrl;
    Widget inner = _fallback(context, c);
    if (url != null && url.isNotEmpty) {
      final dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 2;
      final img = url.startsWith('file:')
          ? Image.file(File(url.substring(5)), width: size, height: size, fit: BoxFit.cover)
          : Image.network(
              url,
              width: size,
              height: size,
              fit: BoxFit.cover,
              cacheWidth: (size * dpr).round(),
              gaplessPlayback: true,
              errorBuilder: (_, _, _) => _fallback(context, c),
              loadingBuilder: (ctx, child, prog) => prog == null ? child : _fallback(ctx, c),
            );
      inner = ClipOval(child: SizedBox(width: size, height: size, child: img));
    }
    final box = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: ring ? Border.all(color: context.card, width: size * 0.07) : null,
        boxShadow: [BoxShadow(color: c.withValues(alpha: 0.25), blurRadius: size * 0.2, offset: Offset(0, size * 0.06))],
      ),
      child: ring ? ClipOval(child: inner) : inner,
    );
    if (!zoomable || p == null) return box;
    return GestureDetector(onTap: () => showAvatarViewer(context, p!), child: box);
  }
}

/// Аватар на весь экран: щипок — масштаб, перетаскивание, двойной тап — приблизить.
Future<void> showAvatarViewer(BuildContext context, Profile p) {
  return Navigator.of(context).push(PageRouteBuilder<void>(
    opaque: false,
    barrierColor: Colors.black.withValues(alpha: 0.92),
    transitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (c, a, _) => FadeTransition(opacity: a, child: _AvatarViewer(p)),
  ));
}

class _AvatarViewer extends StatefulWidget {
  const _AvatarViewer(this.p);
  final Profile p;
  @override
  State<_AvatarViewer> createState() => _AvatarViewerState();
}

class _AvatarViewerState extends State<_AvatarViewer> with SingleTickerProviderStateMixin {
  final _ctl = TransformationController();
  late final AnimationController _anim = AnimationController(vsync: this, duration: const Duration(milliseconds: 220));
  Animation<Matrix4>? _tween;
  TapDownDetails? _tap;

  @override
  void initState() {
    super.initState();
    _anim.addListener(() => _ctl.value = _tween!.value);
  }

  @override
  void dispose() {
    _anim.dispose();
    _ctl.dispose();
    super.dispose();
  }

  void _doubleTap() {
    final zoomed = _ctl.value.getMaxScaleOnAxis() > 1.05;
    Matrix4 end;
    if (zoomed) {
      end = Matrix4.identity();
    } else {
      final pos = _tap?.localPosition ?? Offset.zero;
      end = Matrix4.identity()
        ..translateByDouble(-pos.dx * 1.5, -pos.dy * 1.5, 0, 1)
        ..scaleByDouble(2.5, 2.5, 1, 1);
    }
    _tween = Matrix4Tween(begin: _ctl.value, end: end).animate(CurvedAnimation(parent: _anim, curve: Curves.easeOutCubic));
    _anim.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.p;
    final side = MediaQuery.sizeOf(context).shortestSide - 32;
    final url = p.avatarUrl;
    Widget pic;
    if (url == null) {
      pic = Avatar(p, size: side * 0.7);
    } else {
      final full = url.startsWith('file:')
          ? Image.file(File(url.substring(5)), fit: BoxFit.contain)
          : Image.network(url, fit: BoxFit.contain,
              errorBuilder: (_, _, _) => Avatar(Profile(id: p.id, nickname: p.nickname, displayName: p.displayName,
                  avatarColor: p.avatarColor, avatarEmoji: p.avatarEmoji), size: side * 0.7),
              loadingBuilder: (c, child, prog) => prog == null
                  ? child
                  : const Center(child: CircularProgressIndicator(color: Colors.white)));
      pic = ClipRRect(borderRadius: BorderRadius.circular(24), child: SizedBox(width: side, height: side, child: full));
    }
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(children: [
        Positioned.fill(
          child: GestureDetector(
            onTap: () => Navigator.pop(context),
            onDoubleTapDown: (d) => _tap = d,
            onDoubleTap: _doubleTap,
            child: InteractiveViewer(
              transformationController: _ctl,
              minScale: 1,
              maxScale: 5,
              child: Center(child: GestureDetector(onTap: () {}, onDoubleTapDown: (d) => _tap = d, onDoubleTap: _doubleTap, child: pic)),
            ),
          ),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 4, 16, 0),
            child: Row(children: [
              IconButton(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close_rounded, color: Colors.white, size: 28),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  UserName(p, style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800)),
                  Text('@${p.nickname}', style: TextStyle(color: Colors.white.withValues(alpha: 0.7), fontWeight: FontWeight.w600)),
                ]),
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}

// ------------------------------------------------------------ offline
/// Метка «ещё не отправлено на сервер»
class PendingMark extends StatelessWidget {
  const PendingMark({super.key, this.size = 15});
  final double size;
  @override
  Widget build(BuildContext context) => Tooltip(
        message: 'Сохранено на телефоне, отправится, когда появится интернет',
        child: Icon(Icons.cloud_upload_outlined, size: size, color: RC.primary.withValues(alpha: 0.75)),
      );
}

/// Тонкая полоска сверху: «Нет интернета» / «Синхронизация…». Оборачивает весь интерфейс.
class OfflineBanner extends StatelessWidget {
  const OfflineBanner({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppScope>();
    final s = scope?.notifier;
    final mq = MediaQuery.of(context);
    final demoDown = s != null && s.demo && (s.forceOffline || s.forceServerDown);
    final signedIn = s != null && (s.demo ? demoDown : s.uid != null);
    final serverDown = signedIn && (s.demo ? s.forceServerDown : s.serverDown);
    final offline = signedIn && (s.demo ? demoDown : !s.online);
    final syncingPending = signedIn && !offline && s.syncing && s.pendingCount > 0;
    final show = offline || syncingPending;
    final n = s?.pendingCount ?? 0;
    final pending = '$n ${plural(n, 'изменение', 'изменения', 'изменений')} ждут отправки';
    final String text;
    if (serverDown) {
      text = n > 0 ? 'Нет подключения к серверу · $n в очереди' : 'Нет подключения к серверу · всё сохраняется';
    } else if (offline) {
      text = n > 0 ? 'Нет интернета · $pending' : 'Нет интернета · всё сохраняется на телефоне';
    } else {
      text = 'Синхронизация…';
    }
    final dark = context.isDark;
    // «нет интернета» — лавандовая, «сервер не отвечает» — янтарная (заметнее)
    final Color bg, fg;
    if (serverDown) {
      bg = dark ? const Color(0xFF4A2F12) : const Color(0xFFFFE2B8);
      fg = dark ? const Color(0xFFFFC98A) : const Color(0xFF8A3D00);
    } else if (offline) {
      bg = dark ? const Color(0xFF2E2A45) : const Color(0xFFE9E5FF);
      fg = dark ? const Color(0xFFCFC8FF) : const Color(0xFF4B3FB0);
    } else {
      bg = RC.primary.withValues(alpha: 0.12);
      fg = dark ? const Color(0xFFCFC8FF) : const Color(0xFF4B3FB0);
    }
    const bar = 28.0;
    return Material(
      color: bg,
      child: Column(children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
          height: show ? mq.padding.top + bar : 0,
          padding: EdgeInsets.only(top: mq.padding.top),
          child: ClipRect(
            child: show
                ? MediaQuery.withClampedTextScaling(
                    maxScaleFactor: 1.15,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Icon(
                            serverDown
                                ? Icons.dns_rounded
                                : (offline ? Icons.cloud_off_rounded : Icons.sync_rounded),
                            size: 15,
                            color: serverDown ? fg : RC.primary),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(text,
                              key: const ValueKey('net-banner'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: fg)),
                        ),
                      ]),
                    ),
                  )
                : const SizedBox.shrink(),
          ),
        ),
        Expanded(
          child: MediaQuery(
            data: show ? mq.removePadding(removeTop: true) : mq,
            child: child,
          ),
        ),
      ]),
    );
  }
}

String plural(int n, String one, String few, String many) {
  final m10 = n % 10, m100 = n % 100;
  if (m10 == 1 && m100 != 11) return one;
  if (m10 >= 2 && m10 <= 4 && (m100 < 10 || m100 >= 20)) return few;
  return many;
}

/// Галочка подтверждённого пользователя (лавандово-фиолетовая, как у X/Telegram)
class VerifiedBadge extends StatelessWidget {
  const VerifiedBadge({super.key, this.size = 18});
  final double size;
  @override
  Widget build(BuildContext context) => Tooltip(
        message: 'Подтверждённый пользователь',
        child: ShaderMask(
          blendMode: BlendMode.srcIn,
          shaderCallback: (r) => const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF8FA2FF), Color(0xFF7B5CF0)],
          ).createShader(r),
          child: Icon(Icons.verified_rounded, size: size, color: Colors.white),
        ),
      );
}

/// Имя пользователя + галочка, если подтверждён
class UserName extends StatelessWidget {
  const UserName(this.p, {super.key, this.style, this.suffix = '', this.badgeSize});
  final Profile? p;
  final TextStyle? style;
  final String suffix;
  final double? badgeSize;
  @override
  Widget build(BuildContext context) {
    final st = DefaultTextStyle.of(context).style.merge(style);
    final fs = st.fontSize ?? 16;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Flexible(child: Text('${p?.displayName ?? ''}$suffix', maxLines: 1, overflow: TextOverflow.ellipsis, style: style)),
      if (p?.verified == true) ...[SizedBox(width: fs * 0.25), VerifiedBadge(size: badgeSize ?? fs * 1.05)],
    ]);
  }
}

class AvatarStack extends StatelessWidget {
  const AvatarStack(this.people, {super.key, this.size = 26, this.max = 3});
  final List<Profile> people;
  final double size;
  final int max;
  @override
  Widget build(BuildContext context) {
    final shown = people.take(max).toList();
    final extra = people.length - shown.length;
    final overlap = size * 0.62;
    final n = shown.length + (extra > 0 ? 1 : 0);
    return SizedBox(
      width: n == 0 ? 0 : size + overlap * (n - 1),
      height: size,
      child: Stack(children: [
        for (var i = 0; i < shown.length; i++) Positioned(left: i * overlap, child: Avatar(shown[i], size: size, ring: true)),
        if (extra > 0)
          Positioned(
            left: shown.length * overlap,
            child: Container(
              width: size,
              height: size,
              decoration: BoxDecoration(shape: BoxShape.circle, color: const Color(0xFFE6E8FF),
                  border: Border.all(color: context.card, width: size * 0.07)),
              alignment: Alignment.center,
              child: Text('+$extra', style: TextStyle(fontSize: size * 0.36, fontWeight: FontWeight.w800, color: RC.primary)),
            ),
          ),
      ]),
    );
  }
}

// ------------------------------------------------------------ list icon
class ListIcon extends StatelessWidget {
  const ListIcon({super.key, required this.emoji, required this.color, this.size = 44});
  final String? emoji;
  final Color color;
  final double size;
  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.32),
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [
          Color.lerp(Colors.white, color, context.isDark ? 0.45 : 0.22)!,
          Color.lerp(Colors.white, color, context.isDark ? 0.6 : 0.36)!,
        ]),
      ),
      alignment: Alignment.center,
      child: Text(emoji ?? '📋', style: TextStyle(fontSize: size * 0.48)),
    );
  }
}

class SmartIcon extends StatelessWidget {
  const SmartIcon(this.icon, this.color, {super.key, this.size = 44});
  final IconData icon;
  final Color color;
  final double size;
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(size * 0.32),
            color: color.withValues(alpha: context.isDark ? 0.25 : 0.14)),
        alignment: Alignment.center,
        child: Icon(icon, color: color, size: size * 0.52),
      );
}

// ------------------------------------------------------------ check
class RoundCheck extends StatelessWidget {
  const RoundCheck({super.key, required this.value, required this.onTap, this.color = RC.primary, this.size = 26});
  final bool value;
  final VoidCallback onTap;
  final Color color;
  final double size;
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(6),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutBack,
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: value ? LinearGradient(colors: [Color.lerp(color, Colors.white, 0.15)!, Color.lerp(color, RC.violet, 0.35)!]) : null,
            border: value ? null : Border.all(color: color.withValues(alpha: 0.55), width: 2),
          ),
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
            child: value
                ? Icon(Icons.check_rounded, key: const ValueKey(1), size: size * 0.7, color: Colors.white)
                : const SizedBox.shrink(key: ValueKey(0)),
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------ buttons
class GradientButton extends StatelessWidget {
  const GradientButton({super.key, required this.label, required this.onPressed, this.loading = false, this.icon});
  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  final IconData? icon;
  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && !loading;
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 200),
      opacity: enabled ? 1 : 0.6,
      child: Container(
        height: 56,
        decoration: BoxDecoration(
          gradient: RC.gradient,
          borderRadius: BorderRadius.circular(18),
          boxShadow: [BoxShadow(color: RC.primary.withValues(alpha: 0.35), blurRadius: 18, offset: const Offset(0, 8))],
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: enabled ? onPressed : null,
            child: Center(
              child: loading
                  ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.6, color: Colors.white))
                  : Row(mainAxisSize: MainAxisSize.min, children: [
                      if (icon != null) ...[Icon(icon, color: Colors.white, size: 20), const SizedBox(width: 8)],
                      Text(label, style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800)),
                    ]),
            ),
          ),
        ),
      ),
    );
  }
}

class GradientFab extends StatelessWidget {
  const GradientFab({super.key, required this.onPressed, this.icon = Icons.add_rounded, this.heroTag});
  final VoidCallback onPressed;
  final IconData icon;
  final Object? heroTag;
  @override
  Widget build(BuildContext context) => Container(
        width: 62,
        height: 62,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RC.gradient,
          boxShadow: [BoxShadow(color: RC.primary.withValues(alpha: 0.45), blurRadius: 20, offset: const Offset(0, 8))],
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(customBorder: const CircleBorder(), onTap: onPressed,
              child: Icon(icon, color: Colors.white, size: 32)),
        ),
      );
}

// ------------------------------------------------------------ cards
class SoftCard extends StatelessWidget {
  const SoftCard({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.onTap, this.color, this.radius = 20});
  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;
  final Color? color;
  final double radius;
  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: color ?? context.card,
        borderRadius: BorderRadius.circular(radius),
        boxShadow: context.isDark
            ? null
            : [BoxShadow(color: const Color(0xFF5B6CF0).withValues(alpha: 0.07), blurRadius: 18, offset: const Offset(0, 6))],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(radius),
          onTap: onTap,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

class GradientScaffoldBody extends StatelessWidget {
  const GradientScaffoldBody({super.key, required this.child, this.gradient});
  final Widget child;
  final Gradient? gradient;
  @override
  Widget build(BuildContext context) =>
      DecoratedBox(decoration: BoxDecoration(gradient: gradient ?? Bg.of(context)), child: child);
}

class Badge2 extends StatelessWidget {
  const Badge2({super.key, required this.count, required this.child});
  final int count;
  final Widget child;
  @override
  Widget build(BuildContext context) => Stack(clipBehavior: Clip.none, children: [
        child,
        if (count > 0)
          Positioned(
            right: -6,
            top: -4,
            child: AnimatedScale(
              scale: 1,
              duration: const Duration(milliseconds: 300),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                constraints: const BoxConstraints(minWidth: 18),
                decoration: BoxDecoration(color: const Color(0xFFFF5A6E), borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: context.card, width: 1.5)),
                child: Text('$count', textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800)),
              ),
            ),
          ),
      ]);
}

// ------------------------------------------------------------ dates
const _months = ['янв.', 'февр.', 'мар.', 'апр.', 'мая', 'июн.', 'июл.', 'авг.', 'сент.', 'окт.', 'нояб.', 'дек.'];
const _wd = ['пн', 'вт', 'ср', 'чт', 'пт', 'сб', 'вс'];
String humanDate(DateTime d) {
  final t = today();
  final dd = DateTime(d.year, d.month, d.day);
  final diff = dd.difference(t).inDays;
  if (diff == 0) return 'Сегодня';
  if (diff == 1) return 'Завтра';
  if (diff == -1) return 'Вчера';
  final base = '${_wd[d.weekday - 1]}, ${d.day} ${_months[d.month - 1]}';
  return d.year == t.year ? base : '$base ${d.year}';
}

String humanDateTime(DateTime d) =>
    '${humanDate(d)}, ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
