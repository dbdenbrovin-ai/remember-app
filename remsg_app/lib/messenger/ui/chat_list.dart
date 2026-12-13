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

  final _searchFocus = FocusNode();
  final _mountedAt = DateTime.now();

  @override
  void dispose() {
    _q.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  /// Каскадное появление строк только при первом показе списка.
  bool get _intro => DateTime.now().difference(_mountedAt).inMilliseconds < 900;

  void _cancelSearch() {
    _q.clear();
    _searchFocus.unfocus();
    setState(() {
      _searching = false;
      _people = [];
      _public = [];
    });
  }

  Future<void> _editMenu() async {
    final ms = context.msRead;
    final p = context.pal;
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (s) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          MsSection(children: [
            MsTile(icon: Icons.mark_chat_read_rounded, iconColor: p.accent, title: tr('Прочитать все', 'Read all'), onTap: () => Navigator.pop(s, 'read')),
            MsTile(icon: Icons.folder_rounded, iconColor: const Color(0xFF32ADE6), title: tr('Папки чатов', 'Chat folders'), onTap: () => Navigator.pop(s, 'folders')),
            MsTile(icon: Icons.archive_rounded, iconColor: const Color(0xFF5856D6), title: tr('Архив', 'Archive'), value: '${ms.archivedChats.length}', onTap: () => Navigator.pop(s, 'archive')),
          ]),
          const SizedBox(height: 8),
        ]),
      ),
    );
    if (!mounted) return;
    switch (choice) {
      case 'read':
        for (final c in ms.sortedChats.where((c) => c.unread > 0).toList()) {
          ms.markRead(c.id);
        }
      case 'folders':
        Navigator.of(context).push(msRoute(const FoldersScreen()));
      case 'archive':
        Navigator.of(context).push(msRoute(const ArchiveScreen()));
    }
  }

  @override
  Widget build(BuildContext context) {
    final ms = context.ms;
    final p = context.pal;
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
        SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: p.accent)),
        const SizedBox(width: 8),
        Text(ms.pendingCount > 0 && ms.realtimeConnected ? tr('Отправка…', 'Sending…') : tr('Соединение…', 'Connecting…'), style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: p.ink)),
      ]);
    } else {
      title = Text(tr('Чаты', 'Chats'), style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: p.ink));
    }
    final showFolders = !_searching || q.isEmpty;
    final top = MediaQuery.paddingOf(context).top;
    final headerH = top + GlassTopBar.height + (showFolders ? 50 : 0);
    final intro = _intro;
    final extra = _searching ? _people.length + _public.length : 0;

    Widget? lead;
    if (_searching && q.isNotEmpty) {
      lead = _SearchHeader(found: chats.length);
    } else if (archived.isNotEmpty && folder == null) {
      lead = _ArchiveRow(count: archived.length, onTap: () => Navigator.of(context).push(msRoute(const ArchiveScreen())));
    } else if (chats.isEmpty) {
      lead = _Empty(folder: folder != null);
    }

    return Scaffold(
      backgroundColor: p.bg,
      body: Stack(children: [
        RefreshIndicator(
          color: p.accent,
          edgeOffset: headerH,
          onRefresh: ms.refreshChats,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
            slivers: [
              SliverPadding(padding: EdgeInsets.only(top: headerH)),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                  child: GlassSearchField(
                    controller: _q,
                    focusNode: _searchFocus,
                    hint: tr('Поиск', 'Search'),
                    onTap: () => setState(() => _searching = true),
                    onChanged: (v) {
                      setState(() {});
                      _search(v);
                    },
                    onClear: () => setState(() {
                      _people = [];
                      _public = [];
                    }),
                  ),
                ),
              ),
              if (lead != null) SliverToBoxAdapter(child: lead),
              SliverList.builder(
                itemCount: chats.length + extra,
                findChildIndexCallback: (key) {
                  if (key is! ValueKey<String>) return null;
                  final i = chats.indexWhere((c) => 'chat-${c.id}' == key.value);
                  return i < 0 ? null : i;
                },
                itemBuilder: (context, j) {
                  if (j < chats.length) {
                    final c = chats[j];
                    return SlideFadeIn(
                      key: ValueKey('chat-${c.id}'),
                      enabled: intro,
                      delay: Duration(milliseconds: 35 * (j < 12 ? j : 12)),
                      offset: const Offset(0, .3),
                      child: ChatTile(c),
                    );
                  }
                  final k = j - chats.length;
                  if (k < _people.length) {
                    final u = _people[k];
                    return UserRow(u, subtitle: '@${u.username}', onTap: () => messageUser(context, u.id));
                  }
                  return _PublicRow(_public[k - _people.length]);
                },
              ),
              SliverPadding(padding: EdgeInsets.only(bottom: LiquidNavBar.reserve(context))),
            ],
          ),
        ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            GlassTopBar(
              leading: _searching
                  ? GlassPillButton(label: tr('Отмена', 'Cancel'), onTap: _cancelSearch)
                  : GlassPillButton(key: const ValueKey('chats-edit'), label: tr('Изм.', 'Edit'), onTap: _editMenu),
              center: GlassBox(
                radius: 22,
                height: 44,
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: Center(widthFactor: 1, child: AnimatedSwitcher(duration: const Duration(milliseconds: 250), child: KeyedSubtree(key: ValueKey(title.runtimeType), child: title))),
              ),
              trailing: [
                GlassIconButton(
                  icon: Icons.search_rounded,
                  tooltip: tr('Поиск', 'Search'),
                  onTap: () {
                    setState(() => _searching = true);
                    _searchFocus.requestFocus();
                  },
                ),
                GlassIconButton(icon: Icons.edit_square, tooltip: tr('Новое сообщение', 'New message'), onTap: () => Navigator.of(context).push(msRoute(const NewMessageScreen()))),
              ],
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOutCubic,
              child: showFolders
                  ? _FolderTabs(folders: folders, selected: _folder, archived: archived.length, onSelect: (id) => setState(() => _folder = id))
                  : const SizedBox(width: double.infinity),
            ),
          ]),
        ),
      ]),
    );
  }
}

/// Стеклянная капсула папок: «Все», свои папки, «Архив»; активная — подсвеченная «линза».
class _FolderTabs extends StatelessWidget {
  const _FolderTabs({required this.folders, required this.selected, required this.onSelect, this.archived = 0});
  final List<MsFolder> folders;
  final String selected;
  final ValueChanged<String> onSelect;
  final int archived;
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final ms = context.ms;
    final tabs = [('all', tr('Все', 'All'), ms.totalUnread), for (final f in folders) (f.id, f.title, ms.sortedChats.where(f.contains).where((c) => !c.muted).fold<int>(0, (a, c) => a + (c.unread > 0 ? 1 : 0)))];
    Widget pill(String id, String label, int count, {VoidCallback? onTap}) {
      final on = id == selected;
      return PressScale(
        key: ValueKey('folder-$id'),
        scale: .92,
        onTap: onTap ?? () => onSelect(id),
        onLongPress: () => Navigator.of(context).push(msRoute(const FoldersScreen())),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 320),
          curve: Curves.easeOutCubic,
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            color: on ? (p.dark ? Colors.white.withValues(alpha: .14) : p.accent.withValues(alpha: .15)) : Colors.transparent,
            border: Border.all(color: on ? Colors.white.withValues(alpha: p.dark ? .12 : .8) : Colors.transparent),
          ),
          alignment: Alignment.center,
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Text(label, style: TextStyle(fontSize: 15, fontWeight: on ? FontWeight.w800 : FontWeight.w700, color: on ? (p.dark ? p.ink : p.accent) : p.muted)),
            if (count > 0) ...[
              const SizedBox(width: 6),
              Container(
                constraints: const BoxConstraints(minWidth: 20),
                height: 20,
                padding: const EdgeInsets.symmetric(horizontal: 6),
                alignment: Alignment.center,
                decoration: BoxDecoration(color: on ? p.accent : p.badgeMuted, borderRadius: BorderRadius.circular(10)),
                child: Text('$count', style: TextStyle(color: on ? p.onAccent : Colors.white, fontSize: 12, fontWeight: FontWeight.w800, height: 1)),
              ),
            ],
          ]),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
      child: GlassBox(
        radius: 22,
        height: 44,
        padding: const EdgeInsets.all(4),
        child: ListView(scrollDirection: Axis.horizontal, padding: EdgeInsets.zero, children: [
          for (final (id, label, count) in tabs) pill(id, label, count),
          if (archived > 0) pill('archive', tr('Архив', 'Archive'), 0, onTap: () => Navigator.of(context).push(msRoute(const ArchiveScreen()))),
        ]),
      ),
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
      color: c.pinned ? (p.dark ? const Color(0xFF181517) : const Color(0xFFF7F7FA)) : p.bg,
      child: InkWell(
        onTap: () => Navigator.of(context).push(msRoute(ChatScreen(chatId: c.id))),
        onLongPress: () => _menu(context),
        splashColor: p.accent.withValues(alpha: .08),
        highlightColor: p.dark ? Colors.white.withValues(alpha: .04) : Colors.black.withValues(alpha: .03),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 14, 0),
          child: SizedBox(
            height: 76,
            child: Row(children: [
              ChatAvatar(c, size: 56, hero: true),
              const SizedBox(width: 12),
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
                            emojiUrl: c.kind == ChatKind.direct && !c.isSaved ? peer?.statusEmojiUrl : null,
                            bot: c.isBot,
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
                        Text(c.lastMessageAt == null ? '' : listTime(c.lastMessageAt!), style: TextStyle(fontSize: 13.5, fontWeight: c.unread > 0 ? FontWeight.w700 : FontWeight.w500, color: c.unread > 0 && !c.muted ? p.accent : p.muted)),
                      ]),
                      const SizedBox(height: 3),
                      Expanded(
                        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Expanded(child: preview),
                          const SizedBox(width: 6),
                          if (c.unread > 0)
                            Padding(padding: const EdgeInsets.only(top: 8), child: AnimatedSwitcher(duration: const Duration(milliseconds: 250), transitionBuilder: (w, a) => ScaleTransition(scale: CurvedAnimation(parent: a, curve: Curves.easeOutBack), child: w), child: UnreadBadge(c.unread, key: ValueKey(c.unread), muted: c.muted)))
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
        padding: const EdgeInsets.fromLTRB(12, 6, 14, 6),
        child: Row(children: [
          Container(width: 56, height: 56, decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color.lerp(p.badgeMuted, Colors.white, .15)!, p.badgeMuted]), shape: BoxShape.circle), child: const Icon(Icons.archive_rounded, color: Colors.white, size: 27)),
          const SizedBox(width: 12),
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
    final p = context.pal;
    return Scaffold(
      backgroundColor: p.bg,
      extendBodyBehindAppBar: true,
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(64),
        child: GlassTopBar(
          leading: GlassIconButton(icon: Icons.arrow_back_ios_new_rounded, tooltip: tr('Назад', 'Back'), onTap: () => Navigator.maybePop(context)),
          center: GlassBox(radius: 22, height: 44, padding: const EdgeInsets.symmetric(horizontal: 18), child: Center(widthFactor: 1, child: Text(tr('Архив', 'Archive'), style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: p.ink)))),
          trailing: const [SizedBox(width: 44)],
        ),
      ),
      body: ListView(children: [
        for (var i = 0; i < ms.archivedChats.length; i++)
          SlideFadeIn(key: ValueKey('arch-${ms.archivedChats[i].id}'), delay: Duration(milliseconds: 40 * (i < 10 ? i : 10)), child: ChatTile(ms.archivedChats[i])),
      ]),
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
        SlideFadeIn(child: GlassBox(circle: true, width: 112, height: 112, child: Icon(Icons.forum_rounded, size: 52, color: p.accent))),
        const SizedBox(height: 14),
        Text(folder ? tr('В этой папке пока пусто', 'This folder is empty') : tr('Здесь будут ваши чаты', 'Your chats will appear here'), style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: p.ink)),
        const SizedBox(height: 6),
        Text(tr('Напишите другу, создайте группу или канал', 'Message a friend, create a group or a channel'), textAlign: TextAlign.center, style: TextStyle(color: p.muted)),
        const SizedBox(height: 16),
        FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: p.accent, foregroundColor: p.onAccent, shape: const StadiumBorder(), padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14)),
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
    if (c.kind == ChatKind.bot || c.botHandle != null) {
      final handle = c.botHandle ?? (c.username ?? 'remsg').toLowerCase();
      return ListTile(
        key: ValueKey('public-bot-$handle'),
        leading: BotAvatar(handle: handle, size: 46),
        title: NameLine(name: c.title, verified: c.isVerified, bot: true, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: p.ink)),
        subtitle: Text('@${c.username ?? handle} · ${c.description.isNotEmpty ? c.description : tr('официальный бот', 'official bot')}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: p.muted)),
        onTap: () async {
          try {
            final id = await context.msRead.openBotChat(handle);
            if (context.mounted) Navigator.of(context).push(msRoute(ChatScreen(chatId: id)));
          } catch (e) {
            if (context.mounted) context.msToast(errorText(e));
          }
        },
      );
    }
    return ListTile(
      leading: MsAvatar(name: c.title, url: c.avatarUrl, color: c.avatarColor, size: 46),
      title: NameLine(name: c.title, verified: c.isVerified, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: p.ink)),
      subtitle: Text('${c.username != null ? '@${c.username} · ' : ''}${compactCount(c.members)} ${c.kind == ChatKind.channel ? tr('подписчиков', 'subscribers') : tr('участников', 'members')}', style: TextStyle(color: p.muted)),
      trailing: joined
          ? null
          : FilledButton(
              style: FilledButton.styleFrom(backgroundColor: p.accent, foregroundColor: p.onAccent, shape: const StadiumBorder(), visualDensity: VisualDensity.compact),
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
