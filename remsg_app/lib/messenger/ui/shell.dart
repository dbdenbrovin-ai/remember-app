// Нижние вкладки как в Telegram: Контакты · Звонки · Чаты · Настройки.
import 'package:material_ui/material_ui.dart';

import '../../widgets/common.dart' show StoreCtx;
import '../messenger.dart' show msRoute;
import '../models.dart';
import 'chat_list.dart';
import 'chat_screen.dart';
import 'common.dart';
import 'contact_sheet.dart';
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
    final me = ms.me;
    final items = [
      LiquidNavItem(label: tr('Контакты', 'Contacts'), icon: Icons.person_outline_rounded, activeIcon: Icons.person_rounded),
      LiquidNavItem(label: tr('Звонки', 'Calls'), icon: Icons.call_outlined, activeIcon: Icons.call_rounded),
      LiquidNavItem(label: tr('Чаты', 'Chats'), icon: Icons.chat_bubble_outline_rounded, activeIcon: Icons.chat_bubble_rounded, badge: ms.totalUnread),
      LiquidNavItem(
        label: tr('Настройки', 'Settings'),
        icon: Icons.settings_outlined,
        dot: me != null && ms.pendingCount > 0,
        // мини-аватар пользователя вместо шестерёнки, как в Telegram iOS 26
        custom: me == null
            ? null
            : (active) => AnimatedContainer(
                  duration: const Duration(milliseconds: 250),
                  padding: const EdgeInsets.all(1.5),
                  decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: active ? p.accent : Colors.transparent, width: 1.6)),
                  child: MsAvatar.user(me, size: 24),
                ),
      ),
    ];
    return Scaffold(
      extendBody: true,
      backgroundColor: p.bg,
      body: IndexedStack(index: _tab, children: const [ContactsTab(), CallsTab(), ChatListTab(), SettingsTab()]),
      bottomNavigationBar: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.1,
        child: LiquidNavBar(items: items, index: _tab, onTap: (i) => setState(() => _tab = i)),
      ),
    );
  }
}

/// Заголовок вкладки: плавающие стеклянные кнопки и капсула с названием (iOS 26 Liquid Glass).
class TabHeader extends StatelessWidget implements PreferredSizeWidget {
  const TabHeader({super.key, required this.title, this.leading, this.actions = const [], this.subtitle});
  final String title;
  final Widget? leading, subtitle;
  final List<Widget> actions;
  @override
  Size get preferredSize => const Size.fromHeight(64);
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return GlassTopBar(
      leading: leading ?? (actions.isEmpty ? null : SizedBox(width: 44.0 * actions.length + 8.0 * (actions.length - 1))),
      center: GlassBox(
        radius: 22,
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 18),
        child: Center(
          widthFactor: 1,
          child: DefaultTextStyle.merge(
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: p.ink),
            child: subtitle ?? Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
        ),
      ),
      trailing: actions,
    );
  }
}

// ------------------------------------------------------------------ контакты
class ContactsTab extends StatefulWidget {
  const ContactsTab({super.key, this.standalone = false});

  /// Открыт как отдельный экран из настроек — с кнопкой «назад».
  final bool standalone;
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
    // сохранённые контакты (своё имя) — сверху по алфавиту, затем друзья из Remember
    final saved = ms.contactUsers;
    final savedIds = {for (final u in saved) u.id};
    final mine = [...saved, for (final f in friends) if (!savedIds.contains(f.id)) f];
    final list = _found ?? mine;
    return Scaffold(
      backgroundColor: p.bg,
      extendBodyBehindAppBar: true,
      appBar: TabHeader(title: tr('Контакты', 'Contacts'), leading: widget.standalone ? GlassIconButton(icon: Icons.arrow_back_ios_new_rounded, tooltip: tr('Назад', 'Back'), onTap: () => Navigator.maybePop(context)) : null, actions: [
        GlassIconButton(key: const ValueKey('contacts-add'), icon: Icons.add_rounded, tooltip: tr('Новый контакт', 'Add contact'), onTap: () => showAddContactByUsername(context)),
      ]),
      body: ListView(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: GlassSearchField(controller: _q, onChanged: _search, hint: tr('Поиск по @username и имени', 'Search by @username or name')),
        ),
        if (_found == null)
          MsTile(icon: Icons.group_add_rounded, iconColor: const Color(0xFF4FAE4E), title: tr('Пригласить друзей', 'Invite friends'), subtitle: tr('Поделитесь своим @username', 'Share your @username'), onTap: () => context.msToast(ms.me == null ? tr('Друзья найдут вас по @username через поиск', 'Friends can find you by @username in search') : tr('Ваш username: @${ms.me!.username} — друзья найдут вас через поиск', 'Your username: @${ms.me!.username} — friends can find you in search'))),
        if (_loading) LinearProgressIndicator(minHeight: 2, color: p.accent),
        if (_found == null && mine.isNotEmpty)
          Padding(padding: const EdgeInsets.fromLTRB(16, 14, 16, 6), child: Text(tr('Мои контакты', 'My contacts'), style: TextStyle(fontWeight: FontWeight.w800, color: p.muted, fontSize: 13.5))),
        for (final u in list)
          UserRow(
            u,
            key: ValueKey('contact-row-${u.id}'),
            onTap: () => openUser(context, u.id),
            onLongPress: u.id == ms.uid ? null : () => showContactSheet(context, u.id),
            trailing: ms.contactOf(u.id) != null && _found != null ? Icon(Icons.person_rounded, size: 18, color: p.muted) : null,
          ),
        if (list.isEmpty && !_loading)
          Padding(
            padding: const EdgeInsets.all(40),
            child: Text(_found == null ? tr('Найдите друзей по @username — они появятся здесь', 'Find friends by @username — they will appear here') : tr('Никого не нашли', 'No one found'),
                textAlign: TextAlign.center, style: TextStyle(color: p.muted)),
          ),
        SizedBox(height: LiquidNavBar.reserve(context)),
      ]),
    );
  }
}

class UserRow extends StatelessWidget {
  const UserRow(this.u, {super.key, this.onTap, this.trailing, this.subtitle, this.onLongPress});
  final MsUser u;
  final VoidCallback? onTap, onLongPress;
  final Widget? trailing;
  final String? subtitle;
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final sub = subtitle ?? presence(u);
    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        child: Row(children: [
          MsAvatar.user(u, size: 50, showOnline: true),
          const SizedBox(width: 13),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              NameLine(name: u.name, verified: u.verified, emoji: u.emojiStatus, emojiUrl: u.statusEmojiUrl, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: p.ink)),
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
      extendBodyBehindAppBar: true,
      appBar: TabHeader(title: tr('Звонки', 'Calls')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            SlideFadeIn(child: GlassBox(circle: true, width: 104, height: 104, child: Icon(Icons.call_rounded, size: 46, color: p.accent))),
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
