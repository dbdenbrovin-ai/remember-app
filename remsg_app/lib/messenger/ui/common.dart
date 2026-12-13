// Общие виджеты REMsg: аватары с рамками, галочка, бейджи, форматирование времени.
import 'dart:io';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../theme.dart' show hexColor;
import '../controller.dart';
import '../models.dart';
import '../settings.dart';
import '../theme.dart';
import 'glass.dart';

export 'glass.dart';

/// Короткий перевод: `tr('Чаты', 'Chats')`.
String tr(String ru, String en) => MsSettings.instance.language == 'en' ? en : ru;

class MsScope extends InheritedNotifier<MsController> {
  const MsScope({super.key, required MsController controller, required super.child}) : super(notifier: controller);
  static MsController of(BuildContext c) => c.dependOnInheritedWidgetOfExactType<MsScope>()!.notifier!;
  static MsController read(BuildContext c) => c.getInheritedWidgetOfExactType<MsScope>()!.notifier!;
}

extension MsCtx on BuildContext {
  MsController get ms => MsScope.of(this);
  MsController get msRead => MsScope.read(this);
  MsPalette get pal => MsPalette.of(this);
  void msToast(String text, {IconData icon = Icons.info_outline_rounded}) {
    final p = MsPalette.of(this);
    ScaffoldMessenger.of(this)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: p.dark ? const Color(0xF22A2527) : const Color(0xEE2C2C2E),
          elevation: 0,
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 96),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22), side: BorderSide(color: Colors.white.withValues(alpha: .12))),
          content: Row(
            children: [
              Icon(icon, color: Colors.white, size: 20),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  text,
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
      );
  }
}

String errorText(Object e) {
  final s = e.toString();
  if (s.contains('privacy_restricted')) return tr('Пользователь ограничил, кто может ему писать', 'This user restricts who can message them');
  if (s.contains('forbidden')) return tr('Недостаточно прав', 'Not allowed');
  if (s.contains('username_taken')) return tr('Этот username уже занят — попробуйте другой', 'This username is taken — try another one');
  if (s.contains('username_reserved')) return tr('Этот username зарезервирован', 'This username is reserved');
  if (s.contains('username_invalid')) return tr('Username: 3–24 символа, латиница, цифры и _', 'Username: 3–24 chars, a-z, 0-9 and _');
  if (s.contains('not_custom_emoji')) return tr('В статус можно поставить только эмодзи, не стикер', 'Only emoji (not stickers) can be a status');
  if (s.contains('short_name_taken')) return tr('Такая ссылка на пак уже занята', 'This pack link is taken');
  if (s.contains('short_name_invalid')) return tr('Ссылка пака: 3–32 символа, латиница, цифры и _', 'Pack link: 3–32 chars, a-z, 0-9, _');
  if (s.contains('pack_empty')) return tr('Сначала добавьте в пак хотя бы одну картинку', 'Add at least one image first');
  if (s.contains('pack_full')) return tr('В паке уже 120 картинок', 'The pack is full (120)');
  if (s.contains('first_name_required')) return tr('Укажите имя контакта', 'Enter a first name');
  if (s.contains('network')) return tr('Нет подключения — повторим, когда появится интернет', 'No connection — will retry when online');
  if (s.contains('Bucket not found')) return tr('Хранилище медиа не настроено: выполните SQL REMsg 2.0', 'Media storage missing: run the REMsg 2.0 SQL');
  return tr('Что-то пошло не так. Попробуйте ещё раз.', 'Something went wrong. Please try again.');
}

// ------------------------------------------------------------------ time
const _ruMonths = ['янв', 'фев', 'мар', 'апр', 'мая', 'июн', 'июл', 'авг', 'сен', 'окт', 'ноя', 'дек'];
const _enMonths = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const _ruDays = ['пн', 'вт', 'ср', 'чт', 'пт', 'сб', 'вс'];
const _enDays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

String hm(DateTime d) => '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

/// Время в списке чатов: сегодня — 14:05, на неделе — «ср», раньше — «12 ноя».
String listTime(DateTime d) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(d.year, d.month, d.day);
  final diff = today.difference(day).inDays;
  final en = MsSettings.instance.language == 'en';
  if (diff == 0) return hm(d);
  if (diff < 7) return (en ? _enDays : _ruDays)[d.weekday - 1];
  if (d.year == now.year) return en ? '${_enMonths[d.month - 1]} ${d.day}' : '${d.day} ${_ruMonths[d.month - 1]}';
  return '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year % 100}';
}

String dayChip(DateTime d) {
  final now = DateTime.now();
  final diff = DateTime(now.year, now.month, now.day).difference(DateTime(d.year, d.month, d.day)).inDays;
  final en = MsSettings.instance.language == 'en';
  if (diff == 0) return en ? 'Today' : 'Сегодня';
  if (diff == 1) return en ? 'Yesterday' : 'Вчера';
  const ruFull = ['января', 'февраля', 'марта', 'апреля', 'мая', 'июня', 'июля', 'августа', 'сентября', 'октября', 'ноября', 'декабря'];
  return en ? '${_enMonths[d.month - 1]} ${d.day}' : '${d.day} ${ruFull[d.month - 1]}${d.year != now.year ? ' ${d.year}' : ''}';
}

String presence(MsUser? u) {
  if (u == null) return '';
  if (u.online) return tr('в сети', 'online');
  if (u.lastSeenHidden || u.lastSeen == null) return tr('был(а) недавно', 'last seen recently');
  final d = u.lastSeen!;
  final mins = DateTime.now().difference(d).inMinutes;
  if (mins < 60) return tr('был(а) $mins мин. назад', 'last seen $mins min ago');
  final diff = DateTime.now().difference(DateTime(d.year, d.month, d.day)).inDays;
  if (diff == 0) return tr('был(а) в ${hm(d)}', 'last seen at ${hm(d)}');
  if (diff == 1) return tr('был(а) вчера в ${hm(d)}', 'last seen yesterday at ${hm(d)}');
  return tr('был(а) ${listTime(d)}', 'last seen ${listTime(d)}');
}

String plural(int n, String one, String few, String many) {
  final m10 = n % 10, m100 = n % 100;
  if (m10 == 1 && m100 != 11) return one;
  if (m10 >= 2 && m10 <= 4 && (m100 < 12 || m100 > 14)) return few;
  return many;
}

String compactCount(int n) {
  if (n < 1000) return '$n';
  if (n < 10000) return '${(n / 1000).toStringAsFixed(1).replaceAll('.0', '')}K';
  if (n < 1000000) return '${(n / 1000).round()}K';
  return '${(n / 1000000).toStringAsFixed(1)}M';
}

String membersLabel(MsChat c) {
  final n = c.membersCount;
  if (c.kind == ChatKind.channel) {
    return tr('$n ${plural(n, 'подписчик', 'подписчика', 'подписчиков')}', '$n ${n == 1 ? 'subscriber' : 'subscribers'}');
  }
  return tr('$n ${plural(n, 'участник', 'участника', 'участников')}', '$n ${n == 1 ? 'member' : 'members'}');
}

// ------------------------------------------------------------------ avatars
/// Рамки аватара, которые можно выбрать в профиле.
const avatarFrames = ['none', 'accent', 'gradient', 'rainbow', 'gold', 'neon', 'dashed', 'double'];

String frameTitle(String f) => switch (f) {
  'accent' => tr('Акцент', 'Accent'),
  'gradient' => tr('Градиент', 'Gradient'),
  'rainbow' => tr('Радуга', 'Rainbow'),
  'gold' => tr('Золото', 'Gold'),
  'neon' => tr('Неон', 'Neon'),
  'dashed' => tr('Штрих', 'Dashed'),
  'double' => tr('Двойная', 'Double'),
  _ => tr('Без рамки', 'None'),
};

class MsAvatar extends StatelessWidget {
  const MsAvatar({
    super.key,
    required this.name,
    this.url,
    this.color = '#3390EC',
    this.size = 54,
    this.frame = 'none',
    this.accent,
    this.icon,
    this.online = false,
    this.emoji,
  });

  factory MsAvatar.user(MsUser? u, {double size = 54, bool showFrame = false, bool showOnline = false}) => MsAvatar(
    name: u?.name ?? '?',
    url: u?.avatarUrl,
    color: u?.avatarColor ?? '#3390EC',
    size: size,
    frame: showFrame ? (u?.frame ?? 'none') : 'none',
    accent: u == null ? null : hexColor(u.accent),
    online: showOnline && (u?.online ?? false),
  );

  final String name;
  final String? url;
  final String color;
  final double size;
  final String frame;
  final Color? accent;
  final IconData? icon;
  final bool online;
  final String? emoji;

  String get _initials {
    final p = name.trim().split(RegExp(r'\s+')).where((e) => e.isNotEmpty && RegExp(r'[\p{L}\p{N}]', unicode: true).hasMatch(e)).toList();
    String first(String s) => String.fromCharCodes(s.runes.take(1));
    if (p.isEmpty) return '?';
    if (p.length == 1) return first(p[0]).toUpperCase();
    return (first(p[0]) + first(p[1])).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final base = hexColor(color);
    final fallback = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color.lerp(base, Colors.white, .28)!, base]),
      ),
      alignment: Alignment.center,
      child: icon != null
          ? Icon(icon, color: Colors.white, size: size * .5)
          : emoji != null
          ? Text(emoji!, style: TextStyle(fontSize: size * .48))
          : Text(
              _initials,
              style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: size * .38, height: 1),
            ),
    );
    Widget img = fallback;
    final u = url;
    if (u != null && u.isNotEmpty) {
      final dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 2;
      final Widget pic = u.startsWith('file:')
          ? Image.file(File(u.substring(5)), fit: BoxFit.cover, width: size, height: size)
          : u.startsWith('asset:')
          ? Image.asset(u.substring(6), fit: BoxFit.cover, width: size, height: size)
          : Image.network(
              u,
              fit: BoxFit.cover,
              width: size,
              height: size,
              cacheWidth: (size * dpr).round(),
              gaplessPlayback: true,
              errorBuilder: (_, _, _) => fallback,
            );
      img = ClipOval(
        child: SizedBox(width: size, height: size, child: pic),
      );
    }
    Widget out = img;
    if (frame != 'none') {
      final pad = size * (frame == 'double' ? .12 : .085);
      out = CustomPaint(
        painter: _FramePainter(frame, accent ?? MsPalette.of(context).accent, MsPalette.of(context).bg),
        child: Padding(
          padding: EdgeInsets.all(pad),
          child: SizedBox(
            width: size - pad * 2,
            height: size - pad * 2,
            child: FittedBox(child: img),
          ),
        ),
      );
      out = SizedBox(width: size, height: size, child: out);
    }
    if (!online) return out;
    final dot = size * .27;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          out,
          Positioned(
            right: 0,
            bottom: 0,
            child: Container(
              width: dot,
              height: dot,
              decoration: BoxDecoration(
                color: const Color(0xFF4FCE5D),
                shape: BoxShape.circle,
                border: Border.all(color: MsPalette.of(context).bg, width: dot * .2),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FramePainter extends CustomPainter {
  _FramePainter(this.frame, this.accent, this.gap);
  final String frame;
  final Color accent, gap;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    final stroke = size.width * .055;
    final rect = Rect.fromCircle(center: c, radius: r - stroke / 2);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    switch (frame) {
      case 'accent':
        p.color = accent;
      case 'gradient':
        p.shader = SweepGradient(colors: [accent, Color.lerp(accent, Colors.pinkAccent, .6)!, Color.lerp(accent, Colors.cyanAccent, .5)!, accent])
            .createShader(rect);
      case 'rainbow':
        p.shader = const SweepGradient(
          colors: [Color(0xFFFF5F6D), Color(0xFFFFC371), Color(0xFF7BE495), Color(0xFF4FACFE), Color(0xFFB06AB3), Color(0xFFFF5F6D)],
        ).createShader(rect);
      case 'gold':
        p.shader = const SweepGradient(colors: [Color(0xFFF7D774), Color(0xFFC8962E), Color(0xFFFFF1B8), Color(0xFFB8860B), Color(0xFFF7D774)])
            .createShader(rect);
      case 'neon':
        canvas.drawCircle(
          c,
          r - stroke,
          Paint()
            ..color = accent.withValues(alpha: .55)
            ..style = PaintingStyle.stroke
            ..strokeWidth = stroke * 1.4
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, stroke),
        );
        p.color = Color.lerp(accent, Colors.white, .35)!;
      case 'dashed':
        p.color = accent;
        const n = 18;
        for (var i = 0; i < n; i++) {
          canvas.drawArc(rect, i * 2 * math.pi / n, math.pi / n * 1.1, false, p);
        }
        return;
      case 'double':
        p.color = accent;
        p.strokeWidth = stroke * .7;
        canvas.drawCircle(c, r - p.strokeWidth / 2, p);
        canvas.drawCircle(c, r - stroke * 2.1, p..color = accent.withValues(alpha: .55));
        return;
    }
    canvas.drawCircle(c, r - stroke / 2, p);
  }

  @override
  bool shouldRepaint(covariant _FramePainter old) => old.frame != frame || old.accent != accent;
}

/// Аватар чата: собеседник, группа, канал или «Избранное».
class ChatAvatar extends StatelessWidget {
  const ChatAvatar(this.chat, {super.key, this.size = 54, this.showOnline = true, this.hero = false});
  final MsChat chat;
  final double size;
  final bool showOnline;

  /// Hero-переход аватара из списка чатов в шапку чата.
  final bool hero;
  @override
  Widget build(BuildContext context) {
    final ms = context.ms;
    final Widget a;
    if (chat.isSaved) {
      a = MsAvatar(name: 'S', color: '#3390EC', icon: Icons.bookmark_rounded, size: size);
    } else if (chat.kind == ChatKind.bot) {
      a = BotAvatar(handle: chat.botHandle ?? 'remsg', size: size);
    } else if (chat.kind == ChatKind.direct) {
      a = MsAvatar.user(ms.peerOf(chat), size: size, showOnline: showOnline);
    } else {
      a = MsAvatar(name: chat.title, url: chat.avatarUrl, color: chat.avatarColor, size: size);
    }
    if (!hero) return a;
    return Hero(
      tag: 'chat-avatar-${chat.id}',
      flightShuttleBuilder: (_, anim, _, _, to) => to.widget,
      child: a,
    );
  }
}

/// Галочка подтверждённого пользователя (флаг verified в profiles).
class VerifiedMark extends StatelessWidget {
  const VerifiedMark({super.key, this.size = 17, this.color});
  final double size;
  final Color? color;
  @override
  Widget build(BuildContext context) => Tooltip(
    message: tr('Подтверждённый аккаунт', 'Verified account'),
    child: Icon(Icons.verified_rounded, size: size, color: color ?? const Color(0xFF3390EC)),
  );
}

class UnreadBadge extends StatelessWidget {
  const UnreadBadge(this.count, {super.key, this.muted = false, this.mention = false});
  final int count;
  final bool muted, mention;
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Container(
      constraints: const BoxConstraints(minWidth: 22),
      height: 22,
      padding: const EdgeInsets.symmetric(horizontal: 7),
      decoration: BoxDecoration(color: muted ? p.badgeMuted : p.accent, borderRadius: BorderRadius.circular(11)),
      alignment: Alignment.center,
      child: Text(
        count > 999 ? '${count ~/ 1000}K' : '$count',
        style: TextStyle(color: muted ? Colors.white : p.onAccent, fontSize: 12.5, fontWeight: FontWeight.w800, height: 1),
      ),
    );
  }
}

/// Имя + галочка + emoji-статус.
class NameLine extends StatelessWidget {
  const NameLine({super.key, required this.name, this.verified = false, this.emoji, this.style, this.muted = false, this.icon, this.emojiUrl, this.bot = false});
  final String name;
  final bool verified, muted;
  /// Официальный бот: бейдж «бот» после галочки.
  final bool bot;
  final String? emoji;
  /// Кастомный эмодзи-статус (картинка из эмодзи-пака), 18–20 px.
  final String? emojiUrl;
  final TextStyle? style;
  final IconData? icon;
  @override
  Widget build(BuildContext context) {
    final st = style ?? TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700, color: context.pal.ink);
    final fs = st.fontSize ?? 16;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[Icon(icon, size: fs * .95, color: st.color), const SizedBox(width: 3)],
        Flexible(
          child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: st),
        ),
        if (verified) ...[SizedBox(width: fs * .22), VerifiedMark(size: fs * 1.02, color: context.pal.accent)],
        if (bot) ...[SizedBox(width: fs * .3), BotBadge(color: verified ? context.pal.accent : null, size: fs)],
        if (emojiUrl != null && emojiUrl!.isNotEmpty)
          ...[SizedBox(width: fs * .25), CustomEmojiImage(emojiUrl!, size: (fs * 1.18).clamp(18.0, 28.0))]
        else if (emoji != null && emoji!.isNotEmpty) ...[SizedBox(width: fs * .2), Text(emoji!, style: TextStyle(fontSize: fs * .95))],
        if (muted) ...[SizedBox(width: fs * .2), Icon(Icons.volume_off_rounded, size: fs * .85, color: context.pal.muted)],
      ],
    );
  }
}

/// Галочки статуса доставки.
class SendTicks extends StatelessWidget {
  const SendTicks(this.state, {super.key, this.color, this.size = 16});
  final SendState state;
  final Color? color;
  final double size;
  @override
  Widget build(BuildContext context) {
    final c = color ?? context.pal.checks;
    return switch (state) {
      SendState.pending => Icon(Icons.schedule_rounded, size: size * .85, color: c),
      SendState.failed => Icon(Icons.error_rounded, size: size, color: context.pal.danger),
      SendState.sent => Icon(Icons.check_rounded, size: size, color: c),
      SendState.read => Icon(Icons.done_all_rounded, size: size, color: c),
    };
  }
}

/// Группа настроек в стиле Telegram (скруглённая карточка с разделителями).
class MsSection extends StatelessWidget {
  const MsSection({super.key, this.title, required this.children, this.footer});
  final String? title, footer;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final items = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      items.add(children[i]);
      if (i < children.length - 1) items.add(Divider(height: .5, thickness: .5, indent: 58, endIndent: 0, color: p.separator));
    }
    // Liquid Glass: всегда вставленные скруглённые карточки (радиус 24), как в iOS 26.
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 10, 16, 7),
              child: Text(
                title!.toUpperCase(),
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: p.muted, letterSpacing: .4),
              ),
            ),
          DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              boxShadow: p.dark ? null : [BoxShadow(color: Colors.black.withValues(alpha: .035), blurRadius: 10, offset: const Offset(0, 2))],
            ),
            child: Material(
              color: p.card,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24),
                side: p.dark ? BorderSide(color: Colors.white.withValues(alpha: .05)) : BorderSide.none,
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(children: items),
            ),
          ),
          if (footer != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 7, 16, 0),
              child: Text(footer!, style: TextStyle(fontSize: 13, color: p.muted, height: 1.3)),
            ),
        ],
      ),
    );
  }
}

/// Строка настроек: цветная иконка-плашка, заголовок, значение, стрелка.
class MsTile extends StatelessWidget {
  const MsTile({
    super.key,
    required this.title,
    this.icon,
    this.iconColor,
    this.value,
    this.subtitle,
    this.onTap,
    this.trailing,
    this.danger = false,
    this.dense = false,
  });
  final String title;
  final IconData? icon;
  final Color? iconColor;
  final String? value, subtitle;
  final VoidCallback? onTap;
  final Widget? trailing;
  final bool danger, dense;
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: dense ? 46 : 52),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          child: Row(
            children: [
              if (icon != null) ...[
                SquircleIcon(icon!, color: iconColor ?? p.accent),
                const SizedBox(width: 14),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: danger ? p.danger : p.ink),
                    ),
                    if (subtitle != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(subtitle!, style: TextStyle(fontSize: 13, color: p.muted)),
                      ),
                  ],
                ),
              ),
              if (value != null)
                Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: Text(value!, style: TextStyle(fontSize: 15.5, color: p.muted)),
                ),
              if (trailing != null)
                trailing!
              else if (onTap != null)
                Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: Icon(Icons.chevron_right_rounded, color: p.muted.withValues(alpha: .55), size: 22),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class MsSwitchTile extends StatelessWidget {
  const MsSwitchTile({super.key, required this.title, required this.value, required this.onChanged, this.icon, this.iconColor, this.subtitle});
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;
  final IconData? icon;
  final Color? iconColor;
  @override
  Widget build(BuildContext context) => MsTile(
    title: title,
    subtitle: subtitle,
    icon: icon,
    iconColor: iconColor,
    onTap: () => onChanged(!value),
    trailing: Switch.adaptive(value: value, onChanged: onChanged, activeTrackColor: context.pal.accent),
  );
}

/// Варианты выбора (радио) в стиле Telegram.
Future<String?> pickOption(BuildContext context, String title, List<(String, String)> options, String current) {
  final p = context.pal;
  return showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (c) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            title,
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: p.ink),
          ),
          const SizedBox(height: 8),
          for (final (id, label) in options)
            ListTile(
              title: Text(
                label,
                style: TextStyle(color: p.ink, fontWeight: FontWeight.w600),
              ),
              trailing: id == current ? Icon(Icons.check_rounded, color: p.accent) : null,
              onTap: () => Navigator.pop(c, id),
            ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
}

/// Оборачивает пузырь: ErrorWidget.builder рисует компактный fallback, а не серый ящик на весь список.
class MsSafeItem extends StatelessWidget {
  const MsSafeItem({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => child;
}

class MsErrorFallback extends StatelessWidget {
  const MsErrorFallback({super.key});
  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      height: 56,
      width: double.infinity,
      child: Center(
        child: Text(
          'Не удалось показать сообщение',
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 13, color: Color(0xFF8E8E93)),
        ),
      ),
    );
  }
}

ErrorWidgetBuilder? _previousErrorWidget;

/// Компактный ErrorWidget: в списке сообщений (и в релизе) вместо серого экрана на всю область.
void installMessengerErrorWidget() {
  if (_previousErrorWidget != null) return;
  _previousErrorWidget = ErrorWidget.builder;
  ErrorWidget.builder = (details) {
    // Всегда ограниченная высота: дефолтный ErrorWidget в списке раздувается
    // до ~100000 px и закрашивает всю ленту сообщений серым.
    return const MsErrorFallback();
  };
}

/// Для тестов: вернуть стандартный ErrorWidget.builder, иначе flutter_test ругается.
void restoreMessengerErrorWidget() {
  final prev = _previousErrorWidget;
  if (prev == null) return;
  ErrorWidget.builder = prev;
  _previousErrorWidget = null;
}


// ------------------------------------------------------------------ REMsg 1.2.0
/// Картинка кастомного эмодзи / стикера из сети (или memory:/asset: в демо).
class CustomEmojiImage extends StatelessWidget {
  const CustomEmojiImage(this.url, {super.key, this.size = 20, this.radius = 4});
  final String url;
  final double size, radius;
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    Widget fallback() => Container(
          width: size,
          height: size,
          decoration: BoxDecoration(color: p.accent.withValues(alpha: .18), borderRadius: BorderRadius.circular(size / 3)),
          alignment: Alignment.center,
          child: Text('✨', style: TextStyle(fontSize: size * .62, height: 1)),
        );
    if (url.startsWith('memory:')) return fallback();
    final Widget img = url.startsWith('asset:')
        ? Image.asset(url.substring(6), width: size, height: size, fit: BoxFit.contain, errorBuilder: (_, _, _) => fallback())
        : Image.network(url, width: size, height: size, fit: BoxFit.contain, filterQuality: FilterQuality.medium, gaplessPlayback: true, errorBuilder: (_, _, _) => fallback());
    return SizedBox(width: size, height: size, child: ClipRRect(borderRadius: BorderRadius.circular(radius), child: img));
  }
}

/// Маленькая капсула «бот» рядом с именем официального бота.
class BotBadge extends StatelessWidget {
  const BotBadge({super.key, this.color, this.size = 16});
  final Color? color;
  final double size;
  @override
  Widget build(BuildContext context) {
    final c = color ?? context.pal.muted;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: size * .32, vertical: size * .06),
      decoration: BoxDecoration(color: c.withValues(alpha: .14), borderRadius: BorderRadius.circular(size)),
      child: Text(tr('бот', 'bot'), style: TextStyle(fontSize: size * .66, fontWeight: FontWeight.w800, color: c, height: 1.2)),
    );
  }
}

/// Аватар официального бота: @remsg — логотип REMsg на синем, @stickers — яркий градиент.
class BotAvatar extends StatelessWidget {
  const BotAvatar({super.key, required this.handle, this.size = 54});
  final String handle;
  final double size;
  @override
  Widget build(BuildContext context) {
    final stickers = handle == 'stickers';
    return Container(
      key: ValueKey('bot-avatar-$handle'),
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: stickers ? const [Color(0xFFFFB13D), Color(0xFFFF5E8A), Color(0xFFB45CFF)] : const [Color(0xFF5AB8FF), Color(0xFF2F7CF6)],
        ),
      ),
      alignment: Alignment.center,
      child: stickers
          ? Text('🎨', style: TextStyle(fontSize: size * .48, height: 1))
          : ClipOval(child: Image.asset('assets/images/logo.png', width: size * .7, height: size * .7, fit: BoxFit.cover, errorBuilder: (_, _, _) => Icon(Icons.shield_rounded, color: Colors.white, size: size * .5))),
    );
  }
}
