// Профили в стиле Telegram: обложка цвета профиля, рамка аватара, виджеты; инфо о группе/канале.
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme.dart' show hexColor;
import '../../widgets/common.dart' show StoreCtx;
import '../backend.dart' show MemberInfo;
import '../messenger.dart' show msRoute;
import '../models.dart';
import '../theme.dart';
import 'chat_screen.dart';
import 'common.dart';
import 'contact_sheet.dart';
import 'device_gate.dart' show remsgSignOut;
import 'media.dart';
import 'settings_screens.dart' show PrivacyScreen;
import 'shell.dart';

const coverStyles = ['gradient', 'solid', 'aurora', 'pattern'];
String coverTitle(String c) => switch (c) {
      'solid' => tr('Однотонная', 'Solid'),
      'aurora' => tr('Сияние', 'Aurora'),
      'pattern' => tr('Узор', 'Pattern'),
      _ => tr('Градиент', 'Gradient'),
    };

const statusEmojis = ['🦊', '🔥', '💜', '⭐️', '🚀', '🎧', '☕️', '🌸', '🎮', '📚', '💼', '🏖', '😎', '🌙', '⚡️', '🍀', '🎨', '🐱', '🏃', '✈️'];

/// Обложка профиля в цвете профиля.
class ProfileCover extends StatelessWidget {
  const ProfileCover({super.key, required this.accent, required this.style, required this.child, this.height = 300});
  final Color accent;
  final String style;
  final Widget child;
  final double height;
  @override
  Widget build(BuildContext context) {
    final dark = Color.lerp(accent, Colors.black, .35)!;
    final light = Color.lerp(accent, Colors.white, .18)!;
    final Decoration deco = switch (style) {
      'solid' => BoxDecoration(color: accent),
      'aurora' => BoxDecoration(gradient: SweepGradient(center: const Alignment(-.4, -.6), colors: [light, Color.lerp(accent, Colors.pinkAccent, .45)!, Color.lerp(accent, Colors.cyanAccent, .35)!, dark, light])),
      _ => BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [light, dark])),
    };
    return Container(
      height: height,
      decoration: deco,
      child: Stack(fit: StackFit.expand, children: [
        if (style == 'pattern' || style == 'aurora') CustomPaint(painter: _SparklePainter(Colors.white.withValues(alpha: style == 'pattern' ? .16 : .1))),
        child,
      ]),
    );
  }
}

class _SparklePainter extends CustomPainter {
  _SparklePainter(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final rnd = math.Random(7);
    final p = Paint()..color = color;
    for (var i = 0; i < 46; i++) {
      final o = Offset(rnd.nextDouble() * size.width, rnd.nextDouble() * size.height);
      final r = 2 + rnd.nextDouble() * 5;
      final path = Path()
        ..moveTo(o.dx, o.dy - r * 2)
        ..quadraticBezierTo(o.dx, o.dy, o.dx + r * 2, o.dy)
        ..quadraticBezierTo(o.dx, o.dy, o.dx, o.dy + r * 2)
        ..quadraticBezierTo(o.dx, o.dy, o.dx - r * 2, o.dy)
        ..quadraticBezierTo(o.dx, o.dy, o.dx, o.dy - r * 2);
      canvas.drawPath(path, p);
    }
  }

  @override
  bool shouldRepaint(covariant _SparklePainter old) => old.color != color;
}

class UserProfileScreen extends StatefulWidget {
  const UserProfileScreen({super.key, required this.userId, this.fromChat = false});
  final String userId;
  final bool fromChat;
  @override
  State<UserProfileScreen> createState() => _UserProfileScreenState();
}

class _UserProfileScreenState extends State<UserProfileScreen> {
  @override
  void initState() {
    super.initState();
    final ms = context.msRead;
    if (widget.userId != ms.uid) ms.ensureUsers([widget.userId], force: true);
  }

  @override
  Widget build(BuildContext context) {
    final ms = context.ms;
    final p = context.pal;
    final own = widget.userId == ms.uid;
    final u = own ? ms.me : ms.user(widget.userId);
    if (u == null) return Scaffold(appBar: const GlassAppBar(), body: Center(child: CircularProgressIndicator(color: p.accent)));
    final accent = hexColor(u.accent);
    final top = MediaQuery.paddingOf(context).top;
    final direct = ms.chats.values.where((c) => c.kind == ChatKind.direct && c.peerId == u.id).firstOrNull;

    Widget action(IconData icon, String label, VoidCallback onTap) => Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Material(
              color: Colors.white.withValues(alpha: .16),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: BorderSide(color: Colors.white.withValues(alpha: .22))),
              child: InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: onTap,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  child: Column(children: [Icon(icon, color: Colors.white, size: 22), const SizedBox(height: 3), Text(label, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700))]),
                ),
              ),
            ),
          ),
        );

    final widgets = <Widget>[];
    final seen = <String>{};
    for (final w in u.widgets) {
      if (!seen.add(w.type)) continue;
      final card = _widgetCard(context, u, w);
      if (card != null) widgets.add(card);
    }

    return Scaffold(
      backgroundColor: p.groupedBg,
      body: ListView(padding: EdgeInsets.zero, children: [
        ProfileCover(
          accent: accent,
          style: u.cover,
          height: 330 + top,
          child: Padding(
            padding: EdgeInsets.only(top: top),
            child: Column(children: [
              Row(children: [
                Padding(padding: const EdgeInsets.fromLTRB(12, 6, 0, 6), child: GlassIconButton(key: const ValueKey('glass-back'), icon: Icons.arrow_back_ios_new_rounded, color: Colors.white, glassFill: const Color(0x33FFFFFF), tooltip: tr('Назад', 'Back'), onTap: () => Navigator.maybePop(context))),
                const Spacer(),
                if (own)
                  Padding(padding: const EdgeInsets.only(right: 12), child: GlassPillButton(label: tr('Изм.', 'Edit'), color: Colors.white, glassFill: const Color(0x33FFFFFF), onTap: () => Navigator.of(context).push(msRoute(const ProfileEditScreen())))),
              ]),
              GestureDetector(
                onTap: u.avatarUrl == null ? null : () => _viewAvatar(context, u),
                child: MsAvatar.user(u, size: 112, showFrame: true),
              ),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: NameLine(name: u.name, verified: u.verified, emoji: u.emojiStatus, emojiUrl: u.statusEmojiUrl, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: Colors.white)),
              ),
              const SizedBox(height: 3),
              Text(own ? tr('в сети', 'online') : presence(u), style: TextStyle(color: Colors.white.withValues(alpha: .85), fontSize: 15)),
              const Spacer(),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 14),
                child: Row(children: [
                  if (!own) action(Icons.chat_bubble_rounded, tr('Чат', 'Message'), () => widget.fromChat ? Navigator.pop(context) : messageUser(context, u.id)),
                  if (own) action(Icons.bookmark_rounded, tr('Избранное', 'Saved'), () => messageUser(context, u.id)),
                  if (direct != null)
                    action(direct.muted ? Icons.volume_up_rounded : Icons.volume_off_rounded, direct.muted ? tr('Звук', 'Unmute') : tr('Без звука', 'Mute'), () => ms.setMuted(direct, !direct.muted)),
                  action(Icons.call_rounded, tr('Звонок', 'Call'), () => context.msToast(tr('Звонки скоро появятся', 'Calls are coming soon'))),
                  if (own) action(Icons.edit_rounded, tr('Изменить', 'Edit'), () => Navigator.of(context).push(msRoute(const ProfileEditScreen()))),
                  if (!own)
                    action(Icons.share_rounded, tr('Поделиться', 'Share'), () {
                      Clipboard.setData(ClipboardData(text: '@${u.username}'));
                      context.msToast(tr('@${u.username} скопирован', '@${u.username} copied'));
                    }),
                ]),
              ),
            ]),
          ),
        ),
        MsSection(children: [
          _InfoRow(label: 'username', value: '@${u.username}', onTap: () {
            Clipboard.setData(ClipboardData(text: '@${u.username}'));
            context.msToast(tr('Скопировано', 'Copied'), icon: Icons.copy_rounded);
          }),
          if (u.verified) _InfoRow(label: tr('статус', 'status'), value: tr('Подтверждённый аккаунт', 'Verified account'), leading: VerifiedMark(color: accent)),
          if (!own && ms.contactOf(u.id) != null && ms.originalName(u.id) != u.name && ms.originalName(u.id).isNotEmpty)
            _InfoRow(label: tr('имя в профиле', 'profile name'), value: ms.originalName(u.id)),
        ]),
        if (!own)
          MsSection(children: [
            if (ms.contactOf(u.id) == null)
              MsTile(key: const ValueKey('profile-add-contact'), icon: Icons.person_add_alt_1_rounded, iconColor: p.accent, title: tr('Добавить в контакты', 'Add to contacts'), onTap: () => showContactSheet(context, u.id))
            else ...[
              MsTile(key: const ValueKey('profile-edit-contact'), icon: Icons.edit_rounded, iconColor: p.accent, title: tr('Изменить контакт', 'Edit contact'), onTap: () => showContactSheet(context, u.id)),
              MsTile(
                key: const ValueKey('profile-delete-contact'),
                icon: Icons.person_remove_rounded,
                iconColor: p.danger,
                danger: true,
                title: tr('Удалить из контактов', 'Remove from contacts'),
                onTap: () async {
                  try {
                    await ms.deleteContact(u.id);
                    if (context.mounted) context.msToast(tr('Удалено из контактов', 'Removed from contacts'), icon: Icons.person_remove_rounded);
                  } catch (e) {
                    if (context.mounted) context.msToast(errorText(e));
                  }
                },
              ),
            ],
          ]),
        ...widgets,
        const SizedBox(height: 30),
      ]),
    );
  }

  void _viewAvatar(BuildContext context, MsUser u) => Navigator.of(context).push(PageRouteBuilder<void>(
        opaque: false,
        barrierColor: Colors.black,
        pageBuilder: (c, a, _) => FadeTransition(
          opacity: a,
          child: GestureDetector(onTap: () => Navigator.pop(c), child: InteractiveViewer(maxScale: 5, child: Center(child: Image.network(u.avatarUrl!)))),
        ),
      ));

  Widget? _widgetCard(BuildContext context, MsUser u, ProfileWidget w) {
    final p = context.pal;
    final accent = hexColor(u.accent);
    switch (w.type) {
      case 'bio':
        if (u.bio.isEmpty) return null;
        return MsSection(children: [_InfoRow(label: tr('о себе', 'bio'), value: u.bio)]);
      case 'status':
        if (u.statusText.isEmpty) return null;
        return MsSection(children: [_InfoRow(label: tr('статус', 'status'), value: '${u.emojiStatus ?? ''} ${u.statusText}'.trim())]);
      case 'birthday':
        final b = u.birthday;
        if (b == null) return null;
        const ru = ['января', 'февраля', 'марта', 'апреля', 'мая', 'июня', 'июля', 'августа', 'сентября', 'октября', 'ноября', 'декабря'];
        final now = DateTime.now();
        var next = DateTime(now.year, b.month, b.day);
        if (next.isBefore(DateTime(now.year, now.month, now.day))) next = DateTime(now.year + 1, b.month, b.day);
        final days = next.difference(DateTime(now.year, now.month, now.day)).inDays;
        return MsSection(children: [
          _InfoRow(label: tr('день рождения', 'birthday'), value: tr('${b.day} ${ru[b.month - 1]}', '${b.month}/${b.day}'), trailing: Text(days == 0 ? '🎂 ${tr('сегодня!', 'today!')}' : tr('через $days дн.', 'in $days d'), style: TextStyle(color: p.muted))),
        ]);
      case 'links':
        if (u.links.isEmpty) return null;
        return MsSection(title: tr('Ссылки', 'Links'), children: [
          for (final l in u.links)
            _InfoRow(label: l.title, value: l.url, valueColor: p.link, onTap: () {
              Clipboard.setData(ClipboardData(text: l.url));
              context.msToast(tr('Ссылка скопирована', 'Link copied'));
            }),
        ]);
      case 'music':
        final t = w.data['title']?.toString() ?? '';
        if (t.isEmpty) return null;
        return MsSection(children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(10), gradient: LinearGradient(colors: [accent, Color.lerp(accent, Colors.pinkAccent, .5)!])),
                child: const Icon(Icons.music_note_rounded, color: Colors.white),
              ),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(t, style: TextStyle(fontWeight: FontWeight.w800, color: p.ink, fontSize: 15.5)),
                Text(w.data['artist']?.toString() ?? '', style: TextStyle(color: p.muted)),
              ])),
              Icon(Icons.graphic_eq_rounded, color: accent),
            ]),
          ),
        ]);
      case 'pinned':
        final t = w.data['text']?.toString() ?? '';
        if (t.isEmpty) return null;
        return MsSection(children: [
          Padding(
            padding: const EdgeInsets.all(14),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(Icons.push_pin_rounded, color: accent, size: 20),
              const SizedBox(width: 10),
              Expanded(child: Text(t, style: TextStyle(color: p.ink, fontSize: 15, height: 1.35))),
            ]),
          ),
        ]);
      case 'location':
        final t = w.data['text']?.toString() ?? '';
        if (t.isEmpty) return null;
        return MsSection(children: [_InfoRow(label: tr('город', 'location'), value: t, leading: Icon(Icons.place_outlined, color: accent))]);
      case 'channel':
        final t = w.data['title']?.toString() ?? '';
        if (t.isEmpty) return null;
        return MsSection(title: tr('Личный канал', 'Personal channel'), children: [
          MsTile(icon: Icons.campaign_rounded, iconColor: accent, title: t, subtitle: w.data['link']?.toString()),
        ]);
    }
    return null;
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value, this.onTap, this.leading, this.trailing, this.valueColor});
  final String label, value;
  final VoidCallback? onTap;
  final Widget? leading, trailing;
  final Color? valueColor;
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
        child: Row(children: [
          if (leading != null) ...[leading!, const SizedBox(width: 12)],
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(value, style: TextStyle(fontSize: 16, color: valueColor ?? p.ink, height: 1.3)),
              const SizedBox(height: 2),
              Text(label, style: TextStyle(fontSize: 13.5, color: p.muted)),
            ]),
          ),
          ?trailing,
        ]),
      ),
    );
  }
}

// ------------------------------------------------------------------ редактор профиля
class ProfileEditScreen extends StatefulWidget {
  const ProfileEditScreen({super.key});
  @override
  State<ProfileEditScreen> createState() => _ProfileEditScreenState();
}

class _ProfileEditScreenState extends State<ProfileEditScreen> {
  late MsUser _u = context.msRead.me!;
  late final _name = TextEditingController(text: _u.name);
  late final _first = TextEditingController(text: _splitName(_u.name).$1);
  late final _last = TextEditingController(text: _splitName(_u.name).$2);

  static (String, String) _splitName(String n) {
    final t = n.trim();
    final i = t.indexOf(' ');
    return i < 0 ? (t, '') : (t.substring(0, i), t.substring(i + 1).trim());
  }

  String get _fullName => '${_first.text.trim()} ${_last.text.trim()}'.trim();
  late final _bio = TextEditingController(text: _u.bio);
  late final _username = TextEditingController(text: _u.username);
  String? _usernameServerError;
  late final _status = TextEditingController(text: _u.statusText);
  bool _busy = false;

  static const _allWidgets = ['bio', 'status', 'music', 'links', 'birthday', 'pinned', 'location', 'channel'];
  String _wTitle(String t) => switch (t) {
        'bio' => tr('О себе', 'Bio'),
        'status' => tr('Статус', 'Status'),
        'music' => tr('Музыка', 'Music'),
        'links' => tr('Ссылки', 'Links'),
        'birthday' => tr('День рождения', 'Birthday'),
        'pinned' => tr('Закреплённая заметка', 'Pinned note'),
        'location' => tr('Город', 'Location'),
        'channel' => tr('Личный канал', 'Personal channel'),
        _ => t,
      };
  IconData _wIcon(String t) => switch (t) {
        'bio' => Icons.notes_rounded,
        'status' => Icons.emoji_emotions_outlined,
        'music' => Icons.music_note_rounded,
        'links' => Icons.link_rounded,
        'birthday' => Icons.cake_outlined,
        'pinned' => Icons.push_pin_outlined,
        'location' => Icons.place_outlined,
        _ => Icons.campaign_outlined,
      };

  /// Подсказка к полю @username (живая проверка).
  String? get _usernameHint {
    final raw = _username.text.trim().replaceFirst('@', '');
    if (raw.toLowerCase() == _u.username.toLowerCase()) return null;
    return switch (usernameError(raw)) {
      'short' => tr('Минимум 3 символа', 'At least 3 characters'),
      'long' => tr('Максимум 24 символа', 'At most 24 characters'),
      'chars' => tr('Только латиница a–z, цифры и _', 'Only a–z, 0–9 and _'),
      'reserved' => tr('Этот username зарезервирован', 'This username is reserved'),
      _ => _usernameServerError,
    };
  }

  bool get _usernameChanged => _username.text.trim().replaceFirst('@', '').toLowerCase() != _u.username.toLowerCase();

  Future<void> _save() async {
    if (_usernameChanged && usernameError(_username.text.trim().replaceFirst('@', '')) != null) {
      context.msToast(_usernameHint ?? tr('Проверьте username', 'Check the username'));
      return;
    }
    setState(() => _busy = true);
    final nav = Navigator.of(context);
    final ms = context.msRead;
    try {
      if (_usernameChanged) {
        try {
          final nu = await ms.updateUsername(_username.text);
          _u = _u.copyWith(username: nu);
        } catch (e) {
          if (mounted) setState(() => _usernameServerError = errorText(e));
          if (mounted) context.msToast(errorText(e), icon: Icons.alternate_email_rounded);
          return;
        }
      }
      final cur = ms.me;
      if (cur?.statusEmojiUrl != null && _u.statusEmojiUrl == null) await ms.setStatusEmoji(text: _u.emojiStatus);
      await ms.updateProfile(_u.copyWith(name: _fullName.isEmpty ? _u.name : _fullName, bio: _bio.text.trim(), statusText: _status.text.trim()));
      nav.pop();
    } catch (e) {
      if (mounted) context.msToast(errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _photo() async {
    final ms = context.msRead;
    final jpeg = await pickAvatar(context);
    if (jpeg == null) return;
    setState(() => _busy = true);
    try {
      final url = await ms.uploadImage(jpeg);
      setState(() => _u = _u.copyWith(avatarUrl: url, source: 'custom'));
    } catch (e) {
      if (mounted) context.msToast(errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _syncAccount() {
    final r = context.msRead.account;
    final store = context.storeRead.me;
    final url = store?.avatarUrl ?? r?.avatarUrl;
    final name = store?.displayName ?? r?.displayName ?? _u.name;
    setState(() {
      _u = _u.copyWith(avatarUrl: url, clearAvatar: url == null, name: name, avatarColor: store?.avatarColor ?? r?.avatarColor, source: 'remember');
      _name.text = name;
      _first.text = _splitName(name).$1;
      _last.text = _splitName(name).$2;
    });
    context.msToast(tr('Аватар и имя взяты из аккаунта', 'Photo and name copied from your account'), icon: Icons.sync_rounded);
  }

  Future<void> _editWidgetData(ProfileWidget w) async {
    final p = context.pal;
    Map<String, dynamic>? data;
    if (w.type == 'music' || w.type == 'channel') {
      final a = TextEditingController(text: w.data[w.type == 'music' ? 'title' : 'title']?.toString() ?? '');
      final b = TextEditingController(text: w.data[w.type == 'music' ? 'artist' : 'link']?.toString() ?? '');
      data = await showDialog<Map<String, dynamic>>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(_wTitle(w.type)),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: a, decoration: InputDecoration(labelText: w.type == 'music' ? tr('Трек', 'Track') : tr('Название', 'Title'))),
            const SizedBox(height: 10),
            TextField(controller: b, decoration: InputDecoration(labelText: w.type == 'music' ? tr('Исполнитель', 'Artist') : tr('Ссылка', 'Link'))),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c), child: Text(tr('Отмена', 'Cancel'))),
            TextButton(onPressed: () => Navigator.pop(c, {w.type == 'music' ? 'title' : 'title': a.text.trim(), w.type == 'music' ? 'artist' : 'link': b.text.trim()}), child: Text(tr('Готово', 'Done'), style: TextStyle(color: p.accent))),
          ],
        ),
      );
    } else if (w.type == 'pinned' || w.type == 'location') {
      final a = TextEditingController(text: w.data['text']?.toString() ?? '');
      data = await showDialog<Map<String, dynamic>>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(_wTitle(w.type)),
          content: TextField(controller: a, maxLines: w.type == 'pinned' ? 4 : 1, maxLength: 200),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c), child: Text(tr('Отмена', 'Cancel'))),
            TextButton(onPressed: () => Navigator.pop(c, {'text': a.text.trim()}), child: Text(tr('Готово', 'Done'))),
          ],
        ),
      );
    } else if (w.type == 'birthday') {
      final d = await showDatePicker(context: context, firstDate: DateTime(1920), lastDate: DateTime.now(), initialDate: _u.birthday ?? DateTime(2000, 1, 1));
      if (d != null) setState(() => _u = _u.copyWith(birthday: d));
      return;
    } else if (w.type == 'links') {
      await _editLinks();
      return;
    }
    if (data != null) {
      setState(() => _u = _u.copyWith(widgets: [for (final x in _u.widgets) x.type == w.type ? x.copyWith(data!) : x]));
    }
  }

  Future<void> _editLinks() async {
    final t = TextEditingController(), url = TextEditingController();
    final r = await showDialog<ProfileLink>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(tr('Новая ссылка', 'New link')),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: t, decoration: InputDecoration(labelText: tr('Название', 'Title'))),
          const SizedBox(height: 10),
          TextField(controller: url, keyboardType: TextInputType.url, decoration: const InputDecoration(labelText: 'URL')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: Text(tr('Отмена', 'Cancel'))),
          TextButton(onPressed: () => Navigator.pop(c, ProfileLink(t.text.trim().isEmpty ? url.text.trim() : t.text.trim(), url.text.trim())), child: Text(tr('Добавить', 'Add'))),
        ],
      ),
    );
    if (r != null && r.url.isNotEmpty) setState(() => _u = _u.copyWith(links: [..._u.links, r].take(5).toList()));
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final accent = hexColor(_u.accent);
    final enabled = {for (final w in _u.widgets) w.type};
    final preview = _u.copyWith(name: _fullName.isEmpty ? _u.name : _fullName);
    final top = MediaQuery.paddingOf(context).top + 64;
    Widget field(TextEditingController c, String hint, {int maxLength = 64, int maxLines = 1, Key? key}) => TextField(
          key: key,
          controller: c,
          maxLength: maxLength,
          maxLines: maxLines,
          minLines: 1,
          onChanged: (_) => setState(() {}),
          style: TextStyle(fontSize: 16.5, color: p.ink),
          decoration: InputDecoration(
            hintText: hint,
            counterText: '',
            filled: false,
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
          ),
        );
    final swatchColors = [accent, for (final c in profileColorPresets.where((c) => c.toUpperCase() != _u.accent.toUpperCase()).take(2)) hexColor(c)];
    return Scaffold(
      backgroundColor: p.groupedBg,
      extendBodyBehindAppBar: true,
      appBar: GlassAppBar(
        leading: GlassIconButton(key: const ValueKey('profile-cancel'), icon: Icons.close_rounded, tooltip: tr('Отмена', 'Cancel'), onTap: () => Navigator.maybePop(context)),
        actions: [
          GlassIconButton(
            key: const ValueKey('profile-save'),
            icon: Icons.check_rounded,
            filled: p.accent,
            tooltip: tr('Готово', 'Done'),
            onTap: _busy ? null : _save,
          ),
        ],
      ),
      body: ListView(padding: EdgeInsets.only(top: top, bottom: 40), children: [
        Center(
          child: Hero(
            tag: 'me-avatar',
            child: PressScale(
              onTap: _photo,
              child: Stack(alignment: Alignment.center, children: [
                MsAvatar.user(preview, size: 110, showFrame: true),
                if (_busy) const CircularProgressIndicator(color: Colors.white),
              ]),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Center(
          child: TextButton(
            onPressed: _photo,
            child: Text(tr('Сменить фото', 'Set new photo'), style: TextStyle(color: p.accent, fontWeight: FontWeight.w700, fontSize: 16.5)),
          ),
        ),
        MsSection(
          footer: tr('Укажите имя и, если хотите, фамилию — так вас увидят друзья.', 'Enter your first and, optionally, last name.'),
          children: [
            field(_first, tr('Имя', 'First name'), key: const ValueKey('profile-first')),
            field(_last, tr('Фамилия', 'Last name'), key: const ValueKey('profile-last')),
          ],
        ),
        MsSection(
          footer: tr('Можно добавить пару слов о себе: например, о работе или увлечениях.', 'You can add a few lines about yourself.'),
          children: [field(_bio, tr('О себе', 'Bio'), maxLength: 300, maxLines: 4)],
        ),
        MsSection(
          footer: _usernameHint ??
              (_usernameChanged
                  ? tr('@${_username.text.trim().replaceFirst('@', '').toLowerCase()} — сохраните, чтобы занять. Старый username освободится.', 'Save to claim it.')
                  : tr('По username вас найдут в поиске. Можно использовать a–z, 0–9 и _, от 3 до 24 символов.', 'People can find you by username: a–z, 0–9, _, 3–24 chars.')),
          children: [
            TextField(
              key: const ValueKey('profile-username'),
              controller: _username,
              maxLength: 24,
              autocorrect: false,
              enableSuggestions: false,
              keyboardType: TextInputType.visiblePassword,
              inputFormatters: [FilteringTextInputFormatter.deny(RegExp(r'\s'))],
              onChanged: (_) => setState(() => _usernameServerError = null),
              style: TextStyle(fontSize: 16.5, color: p.ink),
              decoration: InputDecoration(
                prefixIcon: Padding(padding: const EdgeInsets.only(left: 16, right: 2), child: Text('@', style: TextStyle(fontSize: 16.5, color: p.muted, fontWeight: FontWeight.w700))),
                prefixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
                suffixIcon: !_usernameChanged
                    ? null
                    : Icon(_usernameHint == null ? Icons.check_circle_rounded : Icons.error_rounded, color: _usernameHint == null ? p.green : p.danger, size: 20),
                hintText: 'username',
                counterText: '',
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 15),
              ),
            ),
          ],
        ),
        MsSection(children: [
          MsTile(
            key: const ValueKey('profile-color'),
            icon: Icons.palette_rounded,
            iconColor: accent,
            title: tr('Ваш цвет', 'Your color'),
            onTap: () async {
              final c = await showProfileColorPicker(context, user: preview);
              if (c != null) setState(() => _u = _u.copyWith(accent: c, avatarColor: _u.avatarUrl == null ? c : null));
            },
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              ColorSwatches(colors: swatchColors),
              const SizedBox(width: 4),
              Icon(Icons.chevron_right_rounded, color: p.muted.withValues(alpha: .55), size: 22),
            ]),
          ),
        ]),
        MsSection(children: [
          if (_u.avatarUrl != null) MsTile(icon: Icons.hide_image_outlined, iconColor: p.danger, title: tr('Убрать фото', 'Remove photo'), onTap: () => setState(() => _u = _u.copyWith(clearAvatar: true))),
          MsTile(icon: Icons.sync_rounded, iconColor: const Color(0xFF5B6CF0), title: tr('Взять из аккаунта', 'Copy from account'), subtitle: tr('Аватар и имя из основного профиля', 'Photo and name from your main profile'), onTap: _syncAccount),
        ]),
        MsSection(title: tr('Эмодзи-статус', 'Emoji status'), children: [
          MsTile(
            key: const ValueKey('profile-custom-status'),
            icon: Icons.auto_awesome_rounded,
            iconColor: const Color(0xFFAF52DE),
            title: tr('Изменить эмодзи-статус', 'Change emoji status'),
            subtitle: tr('Кастомные эмодзи из паков', 'Custom emoji from packs'),
            trailing: _u.statusEmojiUrl == null ? null : CustomEmojiImage(_u.statusEmojiUrl!, size: 24),
            onTap: () async {
              final ms = context.msRead;
              await showStatusEmojiPicker(context);
              if (!mounted) return;
              final m = ms.me;
              setState(() => _u = _u.copyWith(statusEmojiUrl: m?.statusEmojiUrl, clearStatusEmojiUrl: m?.statusEmojiUrl == null, emojiStatus: m?.emojiStatus, clearEmojiStatus: m?.emojiStatus == null));
            },
          ),
          Padding(
            padding: const EdgeInsets.all(10),
            child: Wrap(spacing: 4, runSpacing: 4, children: [
              GestureDetector(onTap: () => setState(() => _u = _u.copyWith(clearEmojiStatus: true, clearStatusEmojiUrl: true)), child: Container(width: 42, height: 42, alignment: Alignment.center, decoration: BoxDecoration(borderRadius: BorderRadius.circular(10), color: _u.emojiStatus == null ? p.accent.withValues(alpha: .15) : null), child: Icon(Icons.block_rounded, color: p.muted))),
              for (final e in statusEmojis)
                GestureDetector(
                  onTap: () => setState(() => _u = _u.copyWith(emojiStatus: e, clearStatusEmojiUrl: true)),
                  child: Container(width: 42, height: 42, alignment: Alignment.center, decoration: BoxDecoration(borderRadius: BorderRadius.circular(10), color: _u.emojiStatus == e ? p.accent.withValues(alpha: .15) : null), child: Text(e, style: const TextStyle(fontSize: 24))),
                ),
            ]),
          ),
          Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 10), child: TextField(controller: _status, maxLength: 80, decoration: InputDecoration(labelText: tr('Текст статуса', 'Status text'), counterText: ''))),
        ]),
        MsSection(title: tr('Обложка профиля', 'Profile cover'), children: [
          SizedBox(
            height: 74,
            child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.fromLTRB(12, 0, 12, 12), children: [
              for (final s in coverStyles)
                GestureDetector(
                  onTap: () => setState(() => _u = _u.copyWith(cover: s)),
                  child: Container(
                    width: 96,
                    margin: const EdgeInsets.only(right: 8),
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: s == _u.cover ? p.accent : Colors.transparent, width: 2.5)),
                    clipBehavior: Clip.antiAlias,
                    child: ProfileCover(accent: accent, style: s, height: 62, child: Center(child: Text(coverTitle(s), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12.5)))),
                  ),
                ),
            ]),
          ),
        ]),
        MsSection(title: tr('Рамка аватара', 'Avatar frame'), children: [
          SizedBox(
            height: 104,
            child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.all(10), children: [
              for (final f in avatarFrames)
                GestureDetector(
                  onTap: () => setState(() => _u = _u.copyWith(frame: f)),
                  child: Container(
                    width: 76,
                    margin: const EdgeInsets.only(right: 6),
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), color: f == _u.frame ? p.accent.withValues(alpha: .12) : null),
                    child: Column(children: [
                      const SizedBox(height: 4),
                      MsAvatar(name: preview.name, url: _u.avatarUrl, color: _u.avatarColor, size: 54, frame: f, accent: accent),
                      const SizedBox(height: 5),
                      Text(frameTitle(f), style: TextStyle(fontSize: 12, color: f == _u.frame ? p.accent : p.muted, fontWeight: FontWeight.w700)),
                    ]),
                  ),
                ),
            ]),
          ),
        ]),
        MsSection(
          title: tr('Виджеты профиля', 'Profile widgets'),
          footer: tr('Включайте блоки и перетаскивайте их, чтобы поменять порядок. Нажмите на блок, чтобы заполнить его.', 'Toggle blocks and drag to reorder. Tap a block to fill it in.'),
          children: [
            ReorderableListView(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              buildDefaultDragHandles: false,
              onReorderItem: (a, b) {
                final l = List.of(_u.widgets);
                l.insert(b, l.removeAt(a));
                setState(() => _u = _u.copyWith(widgets: l));
              },
              children: [
                for (var i = 0; i < _u.widgets.length; i++)
                  Material(
                    key: ValueKey(_u.widgets[i].type),
                    color: p.card,
                    child: MsTile(
                      icon: _wIcon(_u.widgets[i].type),
                      title: _wTitle(_u.widgets[i].type),
                      onTap: () => _editWidgetData(_u.widgets[i]),
                      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                        IconButton(icon: Icon(Icons.remove_circle_rounded, color: p.danger), onPressed: () => setState(() => _u = _u.copyWith(widgets: [..._u.widgets]..removeAt(i)))),
                        ReorderableDragStartListener(index: i, child: Icon(Icons.drag_handle_rounded, color: p.muted)),
                      ]),
                    ),
                  ),
              ],
            ),
            for (final t in _allWidgets.where((t) => !enabled.contains(t)))
              MsTile(
                icon: _wIcon(t),
                iconColor: p.badgeMuted,
                title: _wTitle(t),
                trailing: Icon(Icons.add_circle_rounded, color: p.green),
                onTap: () {
                  final w = ProfileWidget(t);
                  setState(() => _u = _u.copyWith(widgets: [..._u.widgets, w]));
                  _editWidgetData(w);
                },
              ),
          ],
        ),
        if (_u.links.isNotEmpty)
          MsSection(title: tr('Ссылки', 'Links'), children: [
            for (final l in _u.links)
              MsTile(title: l.title, subtitle: l.url, trailing: IconButton(icon: Icon(Icons.delete_outline_rounded, color: p.danger), onPressed: () => setState(() => _u = _u.copyWith(links: [..._u.links]..remove(l))))),
            MsTile(icon: Icons.add_link_rounded, title: tr('Добавить ссылку', 'Add link'), onTap: _editLinks),
          ]),
        MsSection(children: [
          MsTile(icon: Icons.lock_rounded, iconColor: const Color(0xFF8E8E93), title: tr('Конфиденциальность', 'Privacy'), onTap: () => Navigator.of(context).push(msRoute(const PrivacyScreen()))),
        ]),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
          child: PressScale(
            key: const ValueKey('profile-sign-out'),
            scale: .97,
            onTap: () => confirmSignOut(context),
            child: Container(
              height: 52,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: p.card, borderRadius: BorderRadius.circular(26), border: p.dark ? Border.all(color: Colors.white.withValues(alpha: .05)) : null),
              child: Text(tr('Выйти', 'Log out'), style: TextStyle(color: p.danger, fontWeight: FontWeight.w700, fontSize: 16.5)),
            ),
          ),
        ),
      ]),
    );
  }
}

// ------------------------------------------------------------------ группа / канал
class ChatInfoScreen extends StatefulWidget {
  const ChatInfoScreen({super.key, required this.chatId});
  final String chatId;
  @override
  State<ChatInfoScreen> createState() => _ChatInfoScreenState();
}

class _ChatInfoScreenState extends State<ChatInfoScreen> {
  bool _avatarBusy = false;
  List<MemberInfo>? _members;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final m = await context.msRead.members(widget.chatId);
      final order = {MemberRole.owner: 0, MemberRole.admin: 1, MemberRole.member: 2, MemberRole.subscriber: 3};
      m.sort((a, b) => order[a.role]!.compareTo(order[b.role]!));
      if (mounted) setState(() => _members = m);
    } catch (e) {
      if (mounted) context.msToast(errorText(e));
    }
  }

  Future<void> _addMembers(MsChat c) async {
    final ms = context.msRead;
    final have = {for (final m in _members ?? <MemberInfo>[]) m.userId};
    final friends = context.storeRead.friends.where((f) => !have.contains(f.id)).toList();
    final picked = await showModalBottomSheet<Set<String>>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (s) {
        final sel = <String>{};
        return StatefulBuilder(builder: (s, set) => SafeArea(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(tr('Добавить участников', 'Add members'), style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: context.pal.ink)),
                Flexible(child: ListView(shrinkWrap: true, children: [
                  for (final f in friends)
                    CheckboxListTile(
                      value: sel.contains(f.id),
                      onChanged: (v) => set(() => v == true ? sel.add(f.id) : sel.remove(f.id)),
                      secondary: MsAvatar(name: f.displayName, url: f.avatarUrl, color: f.avatarColor, size: 40),
                      title: NameLine(name: f.displayName, verified: f.verified),
                      subtitle: Text('@${f.nickname}'),
                    ),
                  if (friends.isEmpty) Padding(padding: const EdgeInsets.all(24), child: Text(tr('Все друзья уже здесь', 'All friends are already here'), textAlign: TextAlign.center)),
                ])),
                Padding(padding: const EdgeInsets.all(12), child: FilledButton(onPressed: () => Navigator.pop(s, sel), style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)), child: Text(tr('Добавить', 'Add')))),
              ]),
            ));
      },
    );
    if (picked == null || picked.isEmpty) return;
    try {
      await ms.backend.addMembers(c.id, picked.toList());
      await ms.refreshChats();
      await _load();
    } catch (e) {
      if (mounted) context.msToast(errorText(e));
    }
  }

  Future<void> _memberMenu(MsChat c, MemberInfo m) async {
    final ms = context.msRead;
    if (m.userId == ms.uid || !c.role.canManage || m.role == MemberRole.owner) {
      openUser(context, m.userId);
      return;
    }
    final p = context.pal;
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (s) => SafeArea(child: Column(mainAxisSize: MainAxisSize.min, children: [
            ListTile(leading: const Icon(Icons.person_outline_rounded), title: Text(tr('Открыть профиль', 'Open profile')), onTap: () => Navigator.pop(s, 'open')),
            if (c.role == MemberRole.owner)
              ListTile(
                leading: const Icon(Icons.admin_panel_settings_outlined),
                title: Text(m.role == MemberRole.admin ? tr('Снять администратора', 'Dismiss admin') : tr('Назначить администратором', 'Promote to admin')),
                onTap: () => Navigator.pop(s, 'role'),
              ),
            if (c.role == MemberRole.owner || m.role != MemberRole.admin)
              ListTile(leading: Icon(Icons.person_remove_outlined, color: p.danger), title: Text(tr('Удалить из чата', 'Remove'), style: TextStyle(color: p.danger)), onTap: () => Navigator.pop(s, 'remove')),
          ])),
    );
    try {
      switch (choice) {
        case 'open':
          if (mounted) openUser(context, m.userId);
        case 'role':
          await ms.backend.setRole(c.id, m.userId, m.role == MemberRole.admin ? (c.kind == ChatKind.channel ? MemberRole.subscriber : MemberRole.member) : MemberRole.admin);
          await _load();
        case 'remove':
          await ms.backend.removeMember(c.id, m.userId);
          await ms.refreshChats();
          await _load();
      }
    } catch (e) {
      if (mounted) context.msToast(errorText(e));
    }
  }

  /// Фото канала/группы: выбрать, сжать в JPEG, загрузить в remsg-media и сохранить (любой владелец/админ).
  Future<void> _avatarMenu(MsChat c) async {
    final p = context.pal;
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (s) => SafeArea(child: Column(mainAxisSize: MainAxisSize.min, children: [
            ListTile(leading: const Icon(Icons.add_a_photo_outlined), title: Text(c.avatarUrl == null ? tr('Выбрать фото', 'Set photo') : tr('Изменить фото', 'Change photo')), onTap: () => Navigator.pop(s, 'pick')),
            if (c.avatarUrl != null)
              ListTile(leading: Icon(Icons.hide_image_outlined, color: p.danger), title: Text(tr('Удалить фото', 'Remove photo'), style: TextStyle(color: p.danger)), onTap: () => Navigator.pop(s, 'remove')),
          ])),
    );
    if (choice == null || !mounted) return;
    final ms = context.msRead;
    final prev = c.avatarUrl;
    try {
      if (choice == 'pick') {
        final jpeg = await pickAvatar(context);
        if (jpeg == null || !mounted) return;
        setState(() => _avatarBusy = true);
        c.avatarUrl = await ms.uploadImage(jpeg, chatId: c.id);
      } else {
        c.avatarUrl = null;
      }
      await ms.updateChat(c);
    } catch (e) {
      c.avatarUrl = prev;
      if (mounted) context.msToast(errorText(e));
    } finally {
      if (mounted) setState(() => _avatarBusy = false);
    }
  }

  Future<void> _toggleVerified(MsChat c, bool v) async {
    try {
      await context.msRead.setChatVerified(c, v);
      if (mounted) context.msToast(v ? tr('Галочка выдана', 'Channel verified') : tr('Галочка снята', 'Badge removed'), icon: Icons.verified_rounded);
    } catch (e) {
      if (mounted) context.msToast(errorText(e));
    }
  }

  Future<void> _edit(MsChat c) async {
    final title = TextEditingController(text: c.title), desc = TextEditingController(text: c.description);
    var comments = c.commentsEnabled;
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => StatefulBuilder(builder: (d, set) => AlertDialog(
            title: Text(tr('Изменить', 'Edit')),
            content: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: title, decoration: InputDecoration(labelText: tr('Название', 'Name'))),
              const SizedBox(height: 10),
              TextField(controller: desc, maxLines: 3, minLines: 1, decoration: InputDecoration(labelText: tr('Описание', 'Description'))),
              if (c.kind == ChatKind.channel) SwitchListTile.adaptive(contentPadding: EdgeInsets.zero, value: comments, onChanged: (v) => set(() => comments = v), title: Text(tr('Комментарии', 'Comments'))),
            ]),
            actions: [
              TextButton(onPressed: () => Navigator.pop(d), child: Text(tr('Отмена', 'Cancel'))),
              TextButton(onPressed: () => Navigator.pop(d, true), child: Text(tr('Сохранить', 'Save'))),
            ],
          )),
    );
    if (ok != true || !mounted) return;
    final ms = context.msRead;
    c
      ..title = title.text.trim().isEmpty ? c.title : title.text.trim()
      ..description = desc.text.trim()
      ..commentsEnabled = comments;
    try {
      await ms.updateChat(c);
    } catch (e) {
      if (mounted) context.msToast(errorText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final ms = context.ms;
    final p = context.pal;
    final c = ms.chats[widget.chatId];
    if (c == null) return const Scaffold(appBar: GlassAppBar());
    final top = MediaQuery.paddingOf(context).top;
    final accent = hexColor(c.avatarColor);
    String roleLabel(MemberRole r) => switch (r) {
          MemberRole.owner => tr('владелец', 'owner'),
          MemberRole.admin => tr('админ', 'admin'),
          _ => '',
        };
    return Scaffold(
      backgroundColor: p.groupedBg,
      body: ListView(padding: EdgeInsets.zero, children: [
        ProfileCover(
          accent: accent,
          style: 'gradient',
          height: 270 + top,
          child: Padding(
            padding: EdgeInsets.only(top: top),
            child: Column(children: [
              Row(children: [
                Padding(padding: const EdgeInsets.fromLTRB(12, 6, 0, 6), child: GlassIconButton(key: const ValueKey('glass-back'), icon: Icons.arrow_back_ios_new_rounded, color: Colors.white, glassFill: const Color(0x33FFFFFF), tooltip: tr('Назад', 'Back'), onTap: () => Navigator.maybePop(context))),
                const Spacer(),
                if (c.role.canManage) Padding(padding: const EdgeInsets.only(right: 12), child: GlassPillButton(label: tr('Изм.', 'Edit'), color: Colors.white, glassFill: const Color(0x33FFFFFF), onTap: () => _edit(c))),
              ]),
              GestureDetector(
                key: const ValueKey('chat-avatar'),
                onTap: c.role.canManage && !_avatarBusy ? () => _avatarMenu(c) : null,
                child: Stack(children: [
                  ChatAvatar(c, size: 104),
                  if (_avatarBusy)
                    const Positioned.fill(child: DecoratedBox(decoration: BoxDecoration(color: Colors.black38, shape: BoxShape.circle), child: Center(child: CircularProgressIndicator(color: Colors.white)))),
                  if (c.role.canManage)
                    Positioned(
                      right: 0,
                      bottom: 0,
                      child: Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(color: p.accent, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2)),
                        child: const Icon(Icons.photo_camera_rounded, color: Colors.white, size: 17),
                      ),
                    ),
                ]),
              ),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: NameLine(name: c.title, verified: c.isVerified, style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w900, color: Colors.white)),
              ),
              const SizedBox(height: 3),
              Text(membersLabel(c), style: TextStyle(color: Colors.white.withValues(alpha: .85))),
            ]),
          ),
        ),
        MsSection(children: [
          if (c.description.isNotEmpty) _InfoRow(label: tr('описание', 'description'), value: c.description),
          if (c.isPublic && c.publicUsername != null) _InfoRow(label: tr('ссылка', 'link'), value: 'remsg/${c.publicUsername}', valueColor: p.link),
          if (c.isVerified) _InfoRow(label: tr('статус', 'status'), value: tr('Подтверждённый канал', 'Verified channel'), leading: VerifiedMark(color: p.accent)),
          MsSwitchTile(icon: Icons.notifications_rounded, iconColor: const Color(0xFFE53935), title: tr('Уведомления', 'Notifications'), value: !c.muted, onChanged: (v) => ms.setMuted(c, !v)),
          if (c.role.canManage)
            MsTile(icon: Icons.add_a_photo_rounded, iconColor: p.accent, title: c.avatarUrl == null ? tr('Установить фото', 'Set photo') : tr('Изменить фото', 'Change photo'), onTap: _avatarBusy ? null : () => _avatarMenu(c)),
        ]),
        // Галочку видит и выдаёт только @mih (сервер проверяет это сам в remsg_set_chat_verified).
        if (ms.isMih && c.kind == ChatKind.channel)
          MsSection(
            title: tr('Верификация', 'Verification'),
            footer: tr('Видно только вам (@mih). Галочка появится у канала у всех пользователей.', 'Only you (@mih) can see this. The badge is shown to everyone.'),
            children: [
              MsSwitchTile(
                key: const ValueKey('verify-switch'),
                icon: Icons.verified_rounded,
                iconColor: const Color(0xFF3390EC),
                title: tr('Верифицированный канал', 'Verified channel'),
                subtitle: c.isVerified ? tr('Снять галочку', 'Remove badge') : tr('Выдать галочку', 'Grant badge'),
                value: c.isVerified,
                onChanged: (v) => _toggleVerified(c, v),
              ),
            ],
          ),
        MsSection(title: c.kind == ChatKind.channel ? tr('Подписчики', 'Subscribers') : tr('Участники', 'Members'), children: [
          if (c.role.canManage) MsTile(icon: Icons.person_add_alt_1_rounded, title: c.kind == ChatKind.channel ? tr('Добавить подписчиков', 'Add subscribers') : tr('Добавить участников', 'Add members'), onTap: () => _addMembers(c)),
          if (_members == null) Padding(padding: const EdgeInsets.all(18), child: Center(child: CircularProgressIndicator(color: p.accent))),
          for (final m in _members ?? <MemberInfo>[])
            if (ms.user(m.userId) != null)
              UserRow(ms.user(m.userId)!, onTap: () => _memberMenu(c, m), trailing: Text(roleLabel(m.role), style: TextStyle(color: p.accent, fontWeight: FontWeight.w700))),
        ]),
        MsSection(children: [
          MsTile(icon: Icons.logout_rounded, iconColor: p.danger, danger: true, title: c.kind == ChatKind.channel ? tr('Покинуть канал', 'Leave channel') : tr('Покинуть группу', 'Leave group'), onTap: () async {
            final nav = Navigator.of(context);
            try {
              await ms.leave(c.id);
              nav.pop();
              if (nav.canPop()) nav.pop();
            } catch (e) {
              if (context.mounted) context.msToast(errorText(e));
            }
          }),
        ]),
        const SizedBox(height: 30),
      ]),
    );
  }
}

/// Открыть чат канала/группы по id (для вкладок).
void openChat(BuildContext context, String id) => Navigator.of(context).push(msRoute(ChatScreen(chatId: id)));

/// Подтвердить и выйти из аккаунта REMsg.
Future<void> confirmSignOut(BuildContext context) async {
  final nav = Navigator.of(context);
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(tr('Выйти из REMsg?', 'Sign out of REMsg?')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('Отмена', 'Cancel'))),
        TextButton(onPressed: () => Navigator.pop(c, true), child: Text(tr('Выйти', 'Sign out'), style: const TextStyle(color: Color(0xFFFF453A)))),
      ],
    ),
  );
  if (ok != true) return;
  nav.popUntil((r) => r.isFirst);
  await remsgSignOut();
}

/// Выбор цвета профиля: живое превью обложки и пресеты.
Future<String?> showProfileColorPicker(BuildContext context, {required MsUser user}) => showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _ProfileColorSheet(user: user),
    );

class _ProfileColorSheet extends StatefulWidget {
  const _ProfileColorSheet({required this.user});
  final MsUser user;
  @override
  State<_ProfileColorSheet> createState() => _ProfileColorSheetState();
}

class _ProfileColorSheetState extends State<_ProfileColorSheet> {
  late String _c = widget.user.accent;
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final colors = [...profileColorPresets, if (!profileColorPresets.any((c) => c.toUpperCase() == widget.user.accent.toUpperCase())) widget.user.accent];
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(tr('Цвет профиля', 'Profile color'), style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: p.ink)),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: TweenAnimationBuilder<Color?>(
              tween: ColorTween(end: hexColor(_c)),
              duration: const Duration(milliseconds: 350),
              curve: Curves.easeOutCubic,
              builder: (context, col, _) => ProfileCover(
                accent: col ?? hexColor(_c),
                style: 'pattern',
                height: 150,
                child: Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    MsAvatar.user(widget.user.copyWith(accent: _c), size: 66, showFrame: true),
                    const SizedBox(height: 8),
                    Text(widget.user.name, style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800)),
                  ]),
                ),
              ),
            ),
          ),
          const SizedBox(height: 18),
          Wrap(spacing: 12, runSpacing: 12, alignment: WrapAlignment.center, children: [
            for (final c in colors)
              PressScale(
                key: ValueKey('pcolor-$c'),
                onTap: () => setState(() => _c = c),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 250),
                  curve: Curves.easeOutBack,
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color.lerp(hexColor(c), Colors.white, .22)!, hexColor(c)]),
                    border: Border.all(color: c.toUpperCase() == _c.toUpperCase() ? p.ink : Colors.transparent, width: 3),
                  ),
                  child: c.toUpperCase() == _c.toUpperCase() ? const Icon(Icons.check_rounded, color: Colors.white) : null,
                ),
              ),
          ]),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: FilledButton(
              key: const ValueKey('pcolor-apply'),
              style: FilledButton.styleFrom(backgroundColor: hexColor(_c), foregroundColor: Colors.white, shape: const StadiumBorder()),
              onPressed: () => Navigator.pop(context, _c),
              child: Text(tr('Применить', 'Apply'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            ),
          ),
        ]),
      ),
    );
  }
}
