// Нижние вкладки как в Telegram: Контакты · Звонки · Чаты · Настройки.
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../widgets/common.dart' show StoreCtx;
import '../messenger.dart' show msRoute, leaveMessenger;
import '../models.dart';
import 'chat_list.dart';
import 'chat_screen.dart';
import 'common.dart';
import 'create.dart';
import 'profile.dart';
import 'settings_screens.dart';

class MessengerShell extends StatefulWidget {
  const MessengerShell({super.key, this.initialTab = 2});
  final int initialTab;
  @override
  State<MessengerShell> createState() => _MessengerShellState();
}

class _MessengerShellState extends State<MessengerShell> {
  late int _tab = widget.initialTab;

  @override
  Widget build(BuildContext context) {
    final ms = context.ms;
    final p = context.pal;
    final ios = Theme.of(context).platform == TargetPlatform.iOS;
    final items = [
      (Icons.person_rounded, Icons.person_outline_rounded, tr('Контакты', 'Contacts')),
      (Icons.call_rounded, Icons.call_outlined, tr('Звонки', 'Calls')),
      (Icons.chat_bubble_rounded, Icons.chat_bubble_outline_rounded, tr('Чаты', 'Chats')),
      (Icons.settings_rounded, Icons.settings_outlined, tr('Настройки', 'Settings')),
    ];
    final unread = ms.totalUnread;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    Widget bar = Container(
      decoration: BoxDecoration(
        color: ios ? p.panel.withValues(alpha: p.dark ? .9 : .92) : p.panel,
        border: Border(top: BorderSide(color: p.separator, width: .6)),
      ),
      padding: EdgeInsets.only(bottom: bottomInset > 0 ? bottomInset : 6, top: 6),
      child: Row(children: [
        for (var i = 0; i < items.length; i++)
          Expanded(
            child: InkResponse(
              onTap: () => setState(() => _tab = i),
              radius: 36,
              child: SizedBox(
                height: 54,
                child: Column(mainAxisAlignment: MainAxisAlignment.center, mainAxisSize: MainAxisSize.min, children: [
                  Stack(clipBehavior: Clip.none, children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: EdgeInsets.symmetric(horizontal: ios ? 0 : 18, vertical: ios ? 0 : 3),
                      decoration: BoxDecoration(color: !ios && _tab == i ? p.accent.withValues(alpha: .14) : Colors.transparent, borderRadius: BorderRadius.circular(16)),
                      child: Icon(_tab == i ? items[i].$1 : items[i].$2, size: 27, color: _tab == i ? p.accent : p.muted),
                    ),
                    if (i == 2 && unread > 0)
                      Positioned(right: ios ? -12 : 2, top: -5, child: UnreadBadge(unread)),
                    if (i == 3 && ms.me != null && ms.pendingCount > 0)
                      Positioned(right: ios ? -8 : 6, top: -3, child: Container(width: 10, height: 10, decoration: BoxDecoration(color: p.danger, shape: BoxShape.circle))),
                  ]),
                  const SizedBox(height: 2),
                  Text(items[i].$3, maxLines: 1, style: TextStyle(fontSize: 11, height: 1.1, fontWeight: _tab == i ? FontWeight.w800 : FontWeight.w600, color: _tab == i ? p.accent : p.muted)),
                ]),
              ),
            ),
          ),
      ]),
    );
    if (ios) bar = ClipRect(child: BackdropFilter(filter: ui.ImageFilter.blur(sigmaX: 20, sigmaY: 20), child: bar));
    // Системная «Назад» (Android) на корне мессенджера ведёт в Remember!, а не закрывает приложение.
    return PopScope(
      canPop: Navigator.of(context).canPop(),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) leaveMessenger(context);
      },
      child: Scaffold(
        extendBody: ios,
        body: IndexedStack(index: _tab, children: const [ContactsTab(), CallsTab(), ChatListTab(), SettingsTab()]),
        bottomNavigationBar: MediaQuery.withClampedTextScaling(maxScaleFactor: 1.15, child: bar),
      ),
    );
  }
}

/// Заголовок вкладки в стиле Telegram iOS/Android.
class TabHeader extends StatelessWidget implements PreferredSizeWidget {
  const TabHeader({super.key, required this.title, this.leading, this.actions = const [], this.subtitle});
  final String title;
  final Widget? leading, subtitle;
  final List<Widget> actions;
  @override
  Size get preferredSize => const Size.fromHeight(56);
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final ios = Theme.of(context).platform == TargetPlatform.iOS;
    return AppBar(
      backgroundColor: p.panel,
      leading: leading ?? const BackToRemember(),
      leadingWidth: leading == null ? BackToRemember.width : null,
      titleSpacing: leading == null ? 14 : null,
      centerTitle: ios,
      title: subtitle ?? Text(title, style: TextStyle(fontSize: ios ? 17.5 : 20, fontWeight: FontWeight.w800, color: p.ink)),
      actions: actions,
    );
  }
}

/// Всегда видимая кнопка «‹ Remember!» на корневых вкладках мессенджера.
class BackToRemember extends StatelessWidget {
  const BackToRemember({super.key});
  static const width = 128.0;
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final platform = Theme.of(context).platform;
    final ios = platform == TargetPlatform.iOS;
    final desktop = platform == TargetPlatform.windows;
    return Semantics(
      button: true,
      label: desktop ? 'Back to REMsg' : tr('Назад в Remember!', 'Back to Remember!'),
      child: InkWell(
        key: const ValueKey('remsg-back-to-remember'),
        borderRadius: BorderRadius.circular(20),
        onTap: () {
          if (desktop) {
            Navigator.of(context).maybePop();
          } else {
            leaveMessenger(context);
          }
        },
        child: Padding(
          padding: EdgeInsets.only(left: ios ? 6 : 10, right: 4),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(ios ? Icons.arrow_back_ios_new_rounded : Icons.arrow_back_rounded, size: ios ? 20 : 22, color: p.accent),
            SizedBox(width: ios ? 2 : 6),
            Flexible(
              child: Text(desktop ? 'REMsg' : 'Remember!', maxLines: 1, overflow: TextOverflow.fade, softWrap: false,
                  style: TextStyle(fontSize: ios ? 17 : 15.5, fontWeight: ios ? FontWeight.w600 : FontWeight.w800, color: p.accent)),
            ),
          ]),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------ контакты
class ContactsTab extends StatefulWidget {
  const ContactsTab({super.key});
  @override
  State<ContactsTab> createState() => _ContactsTabState();
}

class _ContactsTabState extends State<ContactsTab> {
  final _q = TextEditingController();
  List<MsUser>? _found;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadFriends());
  }

  Future<void> _loadFriends() async {
    if (!mounted) return;
    final friends = context.storeRead.friends.map((f) => f.id).toList();
    await context.msRead.ensureUsers(friends);
  }

  Future<void> _search(String q) async {
    if (q.trim().length < 2) {
      setState(() => _found = null);
      return;
    }
    setState(() => _loading = true);
    try {
      final r = await context.msRead.searchUsers(q);
      if (mounted && _q.text == q) setState(() => _found = r);
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ms = context.ms;
    final p = context.pal;
    final friends = [
      for (final f in context.store.friends) ms.users[f.id] ?? MsUser(id: f.id, username: f.nickname, name: f.displayName, verified: f.verified, avatarUrl: f.avatarUrl, avatarColor: f.avatarColor, isContact: true)
    ]..sort((a, b) => (b.lastSeen ?? DateTime(2000)).compareTo(a.lastSeen ?? DateTime(2000)));
    final list = _found ?? friends;
    return Scaffold(
      backgroundColor: p.bg,
      appBar: TabHeader(title: tr('Контакты', 'Contacts'), actions: [
        IconButton(icon: const Icon(Icons.person_add_alt_1_outlined), tooltip: tr('Новый контакт', 'Add contact'), onPressed: () => Navigator.of(context).push(msRoute(const NewMessageScreen()))),
      ]),
      body: ListView(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
          child: TextField(
            controller: _q,
            onChanged: _search,
            decoration: InputDecoration(prefixIcon: Icon(Icons.search_rounded, color: p.muted), hintText: tr('Поиск по @username и имени', 'Search by @username or name')),
          ),
        ),
        if (_found == null)
          MsTile(icon: Icons.group_add_rounded, iconColor: const Color(0xFF4FAE4E), title: tr('Пригласить друзей', 'Invite friends'), subtitle: tr('Через код друга в Remember!', 'With a Remember! friend code'), onTap: () => context.msToast(tr('Откройте Remember! → Профиль → Код друга', 'Open Remember! → Profile → Friend code'))),
        if (_loading) LinearProgressIndicator(minHeight: 2, color: p.accent),
        if (_found == null && friends.isNotEmpty)
          Padding(padding: const EdgeInsets.fromLTRB(16, 14, 16, 6), child: Text(tr('Друзья из Remember!', 'Friends from Remember!'), style: TextStyle(fontWeight: FontWeight.w800, color: p.muted, fontSize: 13.5))),
        for (final u in list) UserRow(u, onTap: () => openUser(context, u.id)),
        if (list.isEmpty && !_loading)
          Padding(
            padding: const EdgeInsets.all(40),
            child: Text(_found == null ? tr('Добавьте друзей в Remember! — они появятся здесь', 'Add friends in Remember! — they will appear here') : tr('Никого не нашли', 'No one found'),
                textAlign: TextAlign.center, style: TextStyle(color: p.muted)),
          ),
        const SizedBox(height: 90),
      ]),
    );
  }
}

class UserRow extends StatelessWidget {
  const UserRow(this.u, {super.key, this.onTap, this.trailing, this.subtitle});
  final MsUser u;
  final VoidCallback? onTap;
  final Widget? trailing;
  final String? subtitle;
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final sub = subtitle ?? presence(u);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        child: Row(children: [
          MsAvatar.user(u, size: 46, showOnline: true),
          const SizedBox(width: 13),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              NameLine(name: u.name, verified: u.verified, emoji: u.emojiStatus, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: p.ink)),
              const SizedBox(height: 2),
              Text(sub, style: TextStyle(fontSize: 14, color: u.online && subtitle == null ? p.online : p.muted)),
            ]),
          ),
          ?trailing,
        ]),
      ),
    );
  }
}

/// Открыть профиль человека.
void openUser(BuildContext context, String userId) => Navigator.of(context).push(msRoute(UserProfileScreen(userId: userId)));

/// Написать человеку: найти/создать личный чат.
Future<void> messageUser(BuildContext context, String userId) async {
  final ms = context.msRead;
  final nav = Navigator.of(context);
  try {
    final id = await ms.openDirect(userId);
    nav.push(msRoute(ChatScreen(chatId: id)));
  } catch (e) {
    if (context.mounted) context.msToast(errorText(e), icon: Icons.lock_outline_rounded);
  }
}

// ------------------------------------------------------------------ звонки
class CallsTab extends StatelessWidget {
  const CallsTab({super.key});
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Scaffold(
      backgroundColor: p.bg,
      appBar: TabHeader(title: tr('Звонки', 'Calls')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(width: 96, height: 96, decoration: BoxDecoration(color: p.accent.withValues(alpha: .12), shape: BoxShape.circle), child: Icon(Icons.call_rounded, size: 44, color: p.accent)),
            const SizedBox(height: 18),
            Text(tr('Звонков пока нет', 'No calls yet'), style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: p.ink)),
            const SizedBox(height: 8),
            Text(tr('Аудио- и видеозвонки появятся в следующих версиях REMsg.', 'Voice and video calls are coming in a future REMsg update.'), textAlign: TextAlign.center, style: TextStyle(color: p.muted, height: 1.35)),
          ]),
        ),
      ),
    );
  }
}
