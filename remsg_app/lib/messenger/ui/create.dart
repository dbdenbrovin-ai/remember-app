// Новое сообщение, создание группы и канала.
import 'package:material_ui/material_ui.dart';

import '../../theme.dart' show hexColor;
import '../../widgets/common.dart' show StoreCtx;
import '../messenger.dart' show msRoute;
import '../models.dart';
import '../theme.dart';
import 'chat_screen.dart';
import 'common.dart';
import 'media.dart' show pickAvatar;
import 'shell.dart';

class NewMessageScreen extends StatefulWidget {
  const NewMessageScreen({super.key});
  @override
  State<NewMessageScreen> createState() => _NewMessageScreenState();
}

class _NewMessageScreenState extends State<NewMessageScreen> {
  final _q = TextEditingController();
  List<MsUser>? _found;

  Future<void> _search(String q) async {
    if (q.trim().length < 2) return setState(() => _found = null);
    try {
      final r = await context.msRead.searchUsers(q);
      if (mounted && _q.text == q) setState(() => _found = r);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final ms = context.ms;
    final p = context.pal;
    final friends = [for (final f in context.store.friends) ms.users[f.id] ?? MsUser(id: f.id, username: f.nickname, name: f.displayName, verified: f.verified, avatarUrl: f.avatarUrl, avatarColor: f.avatarColor)];
    final list = _found ?? friends;
    return Scaffold(
      backgroundColor: p.bg,
      appBar: GlassAppBar(title: tr('Новое сообщение', 'New message')),
      body: ListView(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          child: TextField(controller: _q, autofocus: false, onChanged: _search, decoration: InputDecoration(prefixIcon: Icon(Icons.search_rounded, color: p.muted), hintText: tr('Имя или @username', 'Name or @username'))),
        ),
        if (_found == null) ...[
          MsTile(icon: Icons.group_rounded, iconColor: const Color(0xFF4FAE4E), title: tr('Создать группу', 'New group'), onTap: () => Navigator.of(context).pushReplacement(msRoute(const CreateChatScreen(kind: ChatKind.group)))),
          MsTile(icon: Icons.campaign_rounded, iconColor: const Color(0xFFF08A3C), title: tr('Создать канал', 'New channel'), onTap: () => Navigator.of(context).pushReplacement(msRoute(const CreateChatScreen(kind: ChatKind.channel)))),
          MsTile(icon: Icons.bookmark_rounded, iconColor: tgBlue, title: tr('Избранное', 'Saved Messages'), onTap: () => messageUser(context, ms.uid!)),
          Padding(padding: const EdgeInsets.fromLTRB(16, 16, 16, 6), child: Text(tr('Контакты', 'Contacts'), style: TextStyle(fontWeight: FontWeight.w800, color: p.muted, fontSize: 13.5))),
        ],
        for (final u in list) UserRow(u, onTap: () => messageUser(context, u.id)),
      ]),
    );
  }
}

class CreateChatScreen extends StatefulWidget {
  const CreateChatScreen({super.key, required this.kind});
  final ChatKind kind;
  @override
  State<CreateChatScreen> createState() => _CreateChatScreenState();
}

class _CreateChatScreenState extends State<CreateChatScreen> {
  final _title = TextEditingController();
  final _desc = TextEditingController();
  final _link = TextEditingController();
  final _selected = <String>{};
  bool _public = false;
  String _color = accentPresets[2];
  bool _busy = false;
  bool _uploading = false;
  String? _avatarUrl;
  int _step = 0;

  bool get _channel => widget.kind == ChatKind.channel;

  /// Фото канала/группы при создании: доступно всем. Файл кладётся в u/<мой id>/…,
  /// ссылка передаётся в remsg_create_chat(p_avatar_url).
  Future<void> _pickPhoto() async {
    if (_avatarUrl != null) {
      final remove = await showModalBottomSheet<bool>(
        context: context,
        showDragHandle: true,
        builder: (s) => SafeArea(child: Column(mainAxisSize: MainAxisSize.min, children: [
              ListTile(leading: const Icon(Icons.add_a_photo_outlined), title: Text(tr('Изменить фото', 'Change photo')), onTap: () => Navigator.pop(s, false)),
              ListTile(leading: Icon(Icons.hide_image_outlined, color: context.pal.danger), title: Text(tr('Удалить фото', 'Remove photo'), style: TextStyle(color: context.pal.danger)), onTap: () => Navigator.pop(s, true)),
            ])),
      );
      if (remove == null || !mounted) return;
      if (remove) return setState(() => _avatarUrl = null);
    }
    final ms = context.msRead;
    final jpeg = await pickAvatar(context);
    if (jpeg == null || !mounted) return;
    setState(() => _uploading = true);
    try {
      final url = await ms.uploadImage(jpeg);
      if (mounted) setState(() => _avatarUrl = url);
    } catch (e) {
      if (mounted) context.msToast(errorText(e));
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _create() async {
    if (_title.text.trim().isEmpty) return context.msToast(tr('Введите название', 'Enter a name'));
    if (_uploading) return context.msToast(tr('Фото ещё загружается…', 'Photo is still uploading…'));
    if (_public && !RegExp(r'^[A-Za-z][A-Za-z0-9_]{4,31}$').hasMatch(_link.text.trim())) {
      return context.msToast(tr('Ссылка: 5–32 латинских символа, цифры и _', 'Link: 5–32 latin letters, digits and _'));
    }
    setState(() => _busy = true);
    final ms = context.msRead;
    final nav = Navigator.of(context);
    try {
      final id = await ms.createChat(
        kind: widget.kind,
        title: _title.text.trim(),
        description: _desc.text.trim(),
        members: _selected.toList(),
        isPublic: _public,
        publicUsername: _public ? _link.text.trim() : null,
        avatarColor: _color,
        avatarUrl: _avatarUrl,
      );
      nav.pushReplacement(msRoute(ChatScreen(chatId: id)));
    } catch (e) {
      if (mounted) context.msToast(errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final ms = context.ms;
    final friends = [for (final f in context.store.friends) ms.users[f.id] ?? MsUser(id: f.id, username: f.nickname, name: f.displayName, verified: f.verified, avatarUrl: f.avatarUrl, avatarColor: f.avatarColor)];
    final title = _channel ? tr('Новый канал', 'New channel') : tr('Новая группа', 'New group');
    if (_step == 0 && !_channel) {
      return Scaffold(
        backgroundColor: p.bg,
        appBar: GlassAppBar(titleWidget: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(title),
          Text(tr('${_selected.length} выбрано', '${_selected.length} selected'), style: TextStyle(fontSize: 13, color: p.muted, fontWeight: FontWeight.w500)),
        ])),
        floatingActionButton: FloatingActionButton(onPressed: () => setState(() => _step = 1), child: const Icon(Icons.arrow_forward_rounded)),
        body: ListView(children: [
          if (_selected.isNotEmpty)
            SizedBox(
              height: 90,
              child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.all(8), children: [
                for (final id in _selected)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: GestureDetector(
                      onTap: () => setState(() => _selected.remove(id)),
                      child: Column(children: [MsAvatar.user(ms.user(id), size: 50), const SizedBox(height: 4), Text(ms.user(id)?.name.split(' ').first ?? '', style: TextStyle(fontSize: 12, color: p.ink))]),
                    ),
                  ),
              ]),
            ),
          for (final u in friends)
            UserRow(
              u,
              onTap: () => setState(() => _selected.contains(u.id) ? _selected.remove(u.id) : _selected.add(u.id)),
              trailing: Checkbox(value: _selected.contains(u.id), shape: const CircleBorder(), onChanged: (_) => setState(() => _selected.contains(u.id) ? _selected.remove(u.id) : _selected.add(u.id))),
            ),
          if (friends.isEmpty) Padding(padding: const EdgeInsets.all(32), child: Text(tr('Добавьте контакты через поиск по @username, чтобы пригласить их', 'Add contacts via @username search to invite them'), textAlign: TextAlign.center, style: TextStyle(color: p.muted))),
        ]),
      );
    }
    return Scaffold(
      backgroundColor: p.groupedBg,
      appBar: GlassAppBar(title: title, actions: [
        GlassIconButton(
          key: const ValueKey('create-submit'),
          filled: p.accent,
          tooltip: tr('Создать', 'Create'),
          icon: Icons.check_rounded,
          onTap: _busy ? null : _create,
          child: _busy ? SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: p.onAccent)) : null,
        ),
      ]),
      body: ListView(padding: const EdgeInsets.only(bottom: 40), children: [
        Container(
          color: p.card,
          padding: const EdgeInsets.all(16),
          child: Row(children: [
            GestureDetector(
              key: const ValueKey('create-avatar'),
              onTap: _uploading ? null : _pickPhoto,
              child: Stack(clipBehavior: Clip.none, children: [
                MsAvatar(name: _title.text.isEmpty ? (_channel ? 'К' : 'Г') : _title.text, url: _avatarUrl, color: _color, size: 64, icon: _title.text.isEmpty && _avatarUrl == null ? (_channel ? Icons.campaign_rounded : Icons.group_rounded) : null),
                if (_uploading)
                  const Positioned.fill(child: DecoratedBox(decoration: BoxDecoration(color: Colors.black38, shape: BoxShape.circle), child: Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))))),
                Positioned(
                  right: -2,
                  bottom: -2,
                  child: Container(
                    width: 26,
                    height: 26,
                    decoration: BoxDecoration(color: p.accent, shape: BoxShape.circle, border: Border.all(color: p.card, width: 2)),
                    child: const Icon(Icons.photo_camera_rounded, color: Colors.white, size: 14),
                  ),
                ),
              ]),
            ),
            const SizedBox(width: 14),
            Expanded(child: TextField(controller: _title, autofocus: true, maxLength: 128, onChanged: (_) => setState(() {}), decoration: InputDecoration(hintText: _channel ? tr('Название канала', 'Channel name') : tr('Название группы', 'Group name'), counterText: ''))),
          ]),
        ),
        MsSection(title: tr('Описание', 'Description'), children: [
          Padding(padding: const EdgeInsets.all(12), child: TextField(controller: _desc, maxLines: 3, minLines: 1, maxLength: 500, decoration: InputDecoration(hintText: tr('Необязательно', 'Optional'), counterText: ''))),
        ]),
        MsSection(title: tr('Цвет', 'Color'), children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Wrap(spacing: 10, runSpacing: 10, children: [
              for (final c in accentPresets)
                GestureDetector(
                  onTap: () => setState(() => _color = c),
                  child: Container(width: 36, height: 36, decoration: BoxDecoration(color: hexColor(c), shape: BoxShape.circle, border: Border.all(color: c == _color ? p.ink : Colors.transparent, width: 2.5))),
                ),
            ]),
          ),
        ]),
        MsSection(
          title: tr('Тип', 'Type'),
          footer: _public
              ? tr('Любой сможет найти ${_channel ? 'канал' : 'группу'} в поиске и вступить.', 'Anyone can find and join it via search.')
              : tr('Вступить можно только по приглашению администратора.', 'Only people added by admins can join.'),
          children: [
            MsTile(title: tr('Частный', 'Private'), trailing: _Check(!_public), onTap: () => setState(() => _public = false)),
            MsTile(title: tr('Публичный', 'Public'), trailing: _Check(_public), onTap: () => setState(() => _public = true)),
            if (_public) Padding(padding: const EdgeInsets.all(12), child: TextField(controller: _link, decoration: InputDecoration(prefixText: 'remsg/', hintText: tr('ссылка', 'link')))),
          ],
        ),
        if (_channel)
          MsSection(title: tr('Подписчики', 'Subscribers'), children: [
            for (final u in friends)
              UserRow(u, onTap: () => setState(() => _selected.contains(u.id) ? _selected.remove(u.id) : _selected.add(u.id)), trailing: Checkbox(value: _selected.contains(u.id), shape: const CircleBorder(), onChanged: (_) => setState(() => _selected.contains(u.id) ? _selected.remove(u.id) : _selected.add(u.id)))),
          ]),
      ]),
    );
  }
}

class _Check extends StatelessWidget {
  const _Check(this.on);
  final bool on;
  @override
  Widget build(BuildContext context) => AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        width: 22,
        height: 22,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: on ? context.pal.accent : Colors.transparent,
          border: Border.all(color: on ? context.pal.accent : context.pal.muted, width: 2),
        ),
        child: on ? const Icon(Icons.check_rounded, size: 15, color: Colors.white) : null,
      );
}
