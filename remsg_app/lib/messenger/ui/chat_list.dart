// Список чатов в стиле Telegram: папки-вкладки, закрепы, непрочитанные, статус связи.
import 'package:material_ui/material_ui.dart';

import '../backend.dart' show PublicChat;
import '../controller.dart';
import '../messenger.dart' show msRoute;
import '../models.dart';
import 'chat_screen.dart';
import 'common.dart';
import 'create.dart';
import 'settings_screens.dart' show FoldersScreen;
import 'shell.dart';

class ChatListTab extends StatefulWidget {
  const ChatListTab({super.key});
  @override
  State<ChatListTab> createState() => _ChatListTabState();
}

class _ChatListTabState extends State<ChatListTab> {
  String _folder = 'all';
  bool _searching = false;
  final _q = TextEditingController();
  List<MsUser> _people = [];
  List<PublicChat> _public = [];

  Future<void> _search(String q) async {
    final ms = context.msRead;
    if (q.trim().length < 2) {
      setState(() {
        _people = [];
        _public = [];
      });
      return;
    }
    try {
      final r = await Future.wait([ms.searchUsers(q), ms.findPublic(q)]);
      if (!mounted || _q.text != q) return;
      setState(() {
        _people = r[0] as List<MsUser>;
        _public = r[1] as List<PublicChat>;
      });
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final ms = context.ms;
    final p = context.pal;
    final ios = Theme.of(context).platform == TargetPlatform.iOS;
    final folders = ms.folders;
    MsFolder? folder;
    for (final f in folders) {
      if (f.id == _folder) folder = f;
    }
    var chats = ms.sortedChats;
    if (folder != null) chats = chats.where(folder.contains).toList();
    final q = _q.text.trim().toLowerCase();
    if (_searching && q.isNotEmpty) chats = ms.sortedChats.where((c) => ms.titleOf(c).toLowerCase().contains(q) || c.lastPreview.toLowerCase().contains(q)).toList();
    final archived = ms.archivedChats;

    Widget title;
    if (!ms.realtimeConnected || ms.pendingCount > 0) {
      title = Row(mainAxisSize: MainAxisSize.min, children: [
        SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2, color: p.muted)),
        const SizedBox(width: 9),
        Text(ms.pendingCount > 0 && ms.realtimeConnected ? tr('Отправка…', 'Sending…') : tr('Соединение…', 'Connecting…'), style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: p.ink)),
      ]);
    } else {
      title = Text(tr('Чаты', 'Chats'), style: TextStyle(fontSize: ios ? 17.5 : 20, fontWeight: FontWeight.w800, color: p.ink));
    }

    return Scaffold(
      backgroundColor: p.bg,
      appBar: TabHeader(
        title: tr('Чаты', 'Chats'),
        subtitle: title,
        actions: [
          if (!ios) IconButton(icon: const Icon(Icons.search_rounded), onPressed: () => setState(() => _searching = !_searching)),
          IconButton(icon: Icon(ios ? Icons.edit_square : Icons.edit_outlined), tooltip: tr('Новое сообщение', 'New message'), onPressed: () => Navigator.of(context).push(msRoute(const NewMessageScreen()))),
        ],
      ),
      floatingActionButton: ios
          ? null
          : Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: _Fab(onTap: () => Navigator.of(context).push(msRoute(const NewMessageScreen()))),
            ),
      body: Column(children: [
        if (ios || _searching)
          Container(
            color: p.panel,
            padding: const EdgeInsets.fromLTRB(12, 2, 12, 8),
            child: TextField(
              controller: _q,
              onTap: () => setState(() => _searching = true),
              onChanged: (v) {
                setState(() {});
                _search(v);
              },
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                prefixIcon: Icon(Icons.search_rounded, color: p.muted, size: 21),
                hintText: tr('Поиск', 'Search'),
                contentPadding: const EdgeInsets.symmetric(vertical: 9),
                suffixIcon: _q.text.isEmpty
                    ? null
                    : IconButton(icon: Icon(Icons.cancel_rounded, color: p.muted, size: 19), onPressed: () {
                        _q.clear();
                        setState(() {
                          _people = [];
                          _public = [];
                        });
                      }),
              ),
            ),
          ),
        if (!_searching || q.isEmpty) _FolderTabs(folders: folders, selected: _folder, onSelect: (id) => setState(() => _folder = id)),
        Expanded(
          child: RefreshIndicator(
            color: p.accent,
            onRefresh: ms.refreshChats,
            child: ListView.builder(
              padding: EdgeInsets.only(bottom: 110 + MediaQuery.paddingOf(context).bottom),
              itemCount: chats.length + 1 + (_searching ? _people.length + _public.length : 0),
              itemBuilder: (context, i) {
                if (i == 0) {
                  if (_searching && q.isNotEmpty) return _SearchHeader(found: chats.length);
                  if (archived.isNotEmpty && folder == null) return _ArchiveRow(count: archived.length, onTap: () => Navigator.of(context).push(msRoute(const ArchiveScreen())));
                  if (chats.isEmpty) return _Empty(folder: folder != null);
                  return const SizedBox.shrink();
                }
                final j = i - 1;
                if (j < chats.length) return ChatTile(chats[j]);
                final k = j - chats.length;
                if (k < _people.length) {
                  final u = _people[k];
                  return UserRow(u, subtitle: '@${u.username}', onTap: () => messageUser(context, u.id));
                }
                final pc = _public[k - _people.length];
                return _PublicRow(pc);
              },
            ),
          ),
        ),
      ]),
    );
  }
}

class _FolderTabs extends StatelessWidget {
  const _FolderTabs({required this.folders, required this.selected, required this.onSelect});
  final List<MsFolder> folders;
  final String selected;
  final ValueChanged<String> onSelect;
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final ms = context.ms;
    final tabs = [('all', tr('Все', 'All'), ms.totalUnread), for (final f in folders) (f.id, f.title, ms.sortedChats.where(f.contains).where((c) => !c.muted).fold<int>(0, (a, c) => a + (c.unread > 0 ? 1 : 0)))];
    return Container(
      height: 44,
      decoration: BoxDecoration(color: p.panel, border: Border(bottom: BorderSide(color: p.separator, width: .6))),
      child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 8), children: [
        for (final (id, label, count) in tabs)
          GestureDetector(
            onTap: () => onSelect(id),
            onLongPress: () => Navigator.of(context).push(msRoute(const FoldersScreen())),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(border: Border(bottom: BorderSide(color: id == selected ? p.accent : Colors.transparent, width: 3))),
              alignment: Alignment.center,
              child: Row(children: [
                Text(label, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: id == selected ? p.accent : p.muted)),
                if (count > 0) ...[
                  const SizedBox(width: 5),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                    decoration: BoxDecoration(color: id == selected ? p.accent : p.badgeMuted, borderRadius: BorderRadius.circular(9)),
                    child: Text('$count', style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800)),
                  ),
                ],
              ]),
            ),
          ),
      ]),
    );
  }
}

class ChatTile extends StatelessWidget {
  const ChatTile(this.chat, {super.key});
  final MsChat chat;

  @override
  Widget build(BuildContext context) {
    final ms = context.ms;
    final p = context.pal;
    final c = chat;
    final peer = ms.peerOf(c);
    final title = ms.titleOf(c);
    final typing = ms.typingIn(c.id);
    final mine = c.lastSenderId == ms.uid;
    final sender = ms.user(c.lastSenderId);
    final pending = ms.messagesFor(c.id).where((m) => m.state == SendState.pending || m.state == SendState.failed).lastOrNull;
    final lastState = mine && c.lastMessageId != null
        ? ms.stateOf(ms.messagesFor(c.id).lastOrNull ?? MsMessage(id: c.lastMessageId!, chatId: c.id, senderId: ms.uid ?? '', createdAt: c.lastMessageAt ?? c.createdAt))
        : null;

    Widget preview;
    if (typing.isNotEmpty) {
      preview = Text(c.kind == ChatKind.direct ? tr('печатает…', 'typing…') : tr('${typing.first.name} печатает…', '${typing.first.name} is typing…'), maxLines: 1, style: TextStyle(fontSize: 15, color: p.accent));
    } else {
      final prefix = c.kind == ChatKind.group && c.lastSenderId != null
          ? (mine ? tr('Вы', 'You') : sender?.name.split(' ').first)
          : null;
      preview = Text.rich(
        TextSpan(children: [
          if (prefix != null) TextSpan(text: '$prefix\n', style: TextStyle(color: p.ink, fontWeight: FontWeight.w600)),
          TextSpan(text: c.lastPreview.isEmpty ? (c.kind == ChatKind.channel ? tr('Канал создан', 'Channel created') : tr('Нет сообщений', 'No messages yet')) : c.lastPreview.replaceAll('\n', ' ')),
        ]),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 15, color: p.muted, height: 1.25),
      );
    }

    return Material(
      color: c.pinned ? (p.dark ? const Color(0xFF131C26) : const Color(0xFFF7F7F9)) : p.bg,
      child: InkWell(
        onTap: () => Navigator.of(context).push(msRoute(ChatScreen(chatId: c.id))),
        onLongPress: () => _menu(context),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 0, 12, 0),
          child: SizedBox(
            height: 78,
            child: Row(children: [
              ChatAvatar(c, size: 58),
              const SizedBox(width: 11),
              Expanded(
                child: DecoratedBox(
                  decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.separator, width: .5))),
                  child: Padding(
                    padding: const EdgeInsets.only(top: 9, bottom: 8),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Expanded(
                          child: NameLine(
                            name: title,
                            verified: (peer?.verified == true && !c.isSaved) || c.isVerified,
                            emoji: c.kind == ChatKind.direct && !c.isSaved ? peer?.emojiStatus : null,
                            muted: c.muted,
                            icon: c.kind == ChatKind.channel ? Icons.campaign_rounded : (c.kind == ChatKind.group ? Icons.group_rounded : null),
                            style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700, color: p.ink),
                          ),
                        ),
                        if (pending != null)
                          Padding(padding: const EdgeInsets.only(left: 4), child: SendTicks(pending.state, size: 16))
                        else if (lastState != null)
                          Padding(padding: const EdgeInsets.only(left: 4), child: SendTicks(lastState, size: 17)),
                        const SizedBox(width: 4),
                        Text(c.lastMessageAt == null ? '' : listTime(c.lastMessageAt!), style: TextStyle(fontSize: 13.5, color: c.unread > 0 && !c.muted ? p.accent : p.muted)),
                      ]),
                      const SizedBox(height: 3),
                      Expanded(
                        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Expanded(child: preview),
                          const SizedBox(width: 6),
                          if (c.unread > 0)
                            Padding(padding: const EdgeInsets.only(top: 8), child: UnreadBadge(c.unread, muted: c.muted))
                          else if (c.pinned)
                            Padding(padding: const EdgeInsets.only(top: 8), child: Transform.rotate(angle: .7, child: Icon(Icons.push_pin_rounded, size: 18, color: p.muted.withValues(alpha: .8)))),
                        ]),
                      ),
                    ]),
                  ),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  Future<void> _menu(BuildContext context) async {
    final ms = context.msRead;
    final c = chat;
    final p = context.pal;
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (s) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(ms.titleOf(c), style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: p.ink)),
          const SizedBox(height: 6),
          ListTile(leading: Icon(c.pinned ? Icons.push_pin_outlined : Icons.push_pin_rounded), title: Text(c.pinned ? tr('Открепить', 'Unpin') : tr('Закрепить', 'Pin')), onTap: () => Navigator.pop(s, 'pin')),
          ListTile(leading: Icon(c.muted ? Icons.volume_up_rounded : Icons.volume_off_rounded), title: Text(c.muted ? tr('Включить уведомления', 'Unmute') : tr('Без звука', 'Mute')), onTap: () => Navigator.pop(s, 'mute')),
          ListTile(leading: const Icon(Icons.mark_chat_read_outlined), title: Text(tr('Отметить прочитанным', 'Mark as read')), onTap: () => Navigator.pop(s, 'read')),
          ListTile(leading: Icon(c.archived ? Icons.unarchive_outlined : Icons.archive_outlined), title: Text(c.archived ? tr('Вернуть из архива', 'Unarchive') : tr('В архив', 'Archive')), onTap: () => Navigator.pop(s, 'archive')),
          if (c.kind != ChatKind.direct)
            ListTile(leading: Icon(Icons.logout_rounded, color: p.danger), title: Text(c.kind == ChatKind.channel ? tr('Покинуть канал', 'Leave channel') : tr('Покинуть группу', 'Leave group'), style: TextStyle(color: p.danger)), onTap: () => Navigator.pop(s, 'leave')),
          const SizedBox(height: 8),
        ]),
      ),
    );
    try {
      switch (choice) {
        case 'pin':
          await ms.setPinned(c, !c.pinned);
        case 'mute':
          await ms.setMuted(c, !c.muted);
        case 'read':
          ms.markRead(c.id);
        case 'archive':
          await ms.setArchived(c, !c.archived);
        case 'leave':
          await ms.leave(c.id);
      }
    } catch (e) {
      if (context.mounted) context.msToast(errorText(e));
    }
  }
}

class _ArchiveRow extends StatelessWidget {
  const _ArchiveRow({required this.count, required this.onTap});
  final int count;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 8, 12, 8),
        child: Row(children: [
          Container(width: 58, height: 58, decoration: BoxDecoration(color: p.badgeMuted, shape: BoxShape.circle), child: const Icon(Icons.archive_rounded, color: Colors.white, size: 28)),
          const SizedBox(width: 11),
          Expanded(child: Text(tr('Архив', 'Archived chats'), style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700, color: p.ink))),
          Text('$count', style: TextStyle(color: p.muted)),
        ]),
      ),
    );
  }
}

class ArchiveScreen extends StatelessWidget {
  const ArchiveScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final ms = context.ms;
    return Scaffold(
      appBar: AppBar(title: Text(tr('Архив', 'Archive'))),
      body: ListView(children: [for (final c in ms.archivedChats) ChatTile(c)]),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.folder});
  final bool folder;
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 70, 32, 20),
      child: Column(children: [
        Icon(Icons.forum_outlined, size: 72, color: p.accent.withValues(alpha: .6)),
        const SizedBox(height: 14),
        Text(folder ? tr('В этой папке пока пусто', 'This folder is empty') : tr('Здесь будут ваши чаты', 'Your chats will appear here'), style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: p.ink)),
        const SizedBox(height: 6),
        Text(tr('Напишите другу, создайте группу или канал', 'Message a friend, create a group or a channel'), textAlign: TextAlign.center, style: TextStyle(color: p.muted)),
        const SizedBox(height: 16),
        FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: p.accent),
          onPressed: () => Navigator.of(context).push(msRoute(const NewMessageScreen())),
          icon: const Icon(Icons.edit_rounded),
          label: Text(tr('Новое сообщение', 'New message')),
        ),
      ]),
    );
  }
}

class _SearchHeader extends StatelessWidget {
  const _SearchHeader({required this.found});
  final int found;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
        child: Text(found == 0 ? tr('Чаты не найдены — люди и каналы ниже', 'No chats — people & channels below') : tr('Чаты', 'Chats'), style: TextStyle(color: context.pal.muted, fontWeight: FontWeight.w700)),
      );
}

class _PublicRow extends StatelessWidget {
  const _PublicRow(this.c);
  final PublicChat c;
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final ms = context.ms;
    final joined = ms.chats.containsKey(c.id);
    return ListTile(
      leading: MsAvatar(name: c.title, url: c.avatarUrl, color: c.avatarColor, size: 46),
      title: NameLine(name: c.title, verified: c.isVerified, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: p.ink)),
      subtitle: Text('${c.username != null ? '@${c.username} · ' : ''}${compactCount(c.members)} ${c.kind == ChatKind.channel ? tr('подписчиков', 'subscribers') : tr('участников', 'members')}', style: TextStyle(color: p.muted)),
      trailing: joined
          ? null
          : FilledButton(
              style: FilledButton.styleFrom(backgroundColor: p.accent, visualDensity: VisualDensity.compact),
              onPressed: () async {
                try {
                  await context.msRead.joinPublic(c.id);
                } catch (e) {
                  if (context.mounted) context.msToast(errorText(e));
                }
              },
              child: Text(tr('Вступить', 'Join')),
            ),
      onTap: joined ? () => Navigator.of(context).push(msRoute(ChatScreen(chatId: c.id))) : null,
    );
  }
}

/// Нужен для статуса «Соединение…» в тестах.
bool chatListConnecting(MsController ms) => !ms.realtimeConnected;

class _Fab extends StatelessWidget {
  const _Fab({required this.onTap});
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Container(
      width: 58,
      height: 58,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: p.accent,
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: p.dark ? .4 : .18), blurRadius: 12, offset: const Offset(0, 4))],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Tooltip(message: tr('Новое сообщение', 'New message'), child: const Icon(Icons.edit_rounded, color: Colors.white, size: 26)),
        ),
      ),
    );
  }
}
