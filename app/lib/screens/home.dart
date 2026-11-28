import 'package:material_ui/material_ui.dart';
import '../models.dart';
import '../theme.dart';
import '../updater.dart';
import '../widgets/common.dart';
import 'create_list.dart';
import 'list_screen.dart';
import 'notifications_tab.dart';
import 'profile.dart';
import 'search.dart';
import 'sheets.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key, this.initialTab = 0});
  final int initialTab;
  @override
  State<HomeShell> createState() => HomeShellState();
}

class HomeShellState extends State<HomeShell> {
  late int tab = widget.initialTab;
  final scaffoldKey = GlobalKey<ScaffoldState>();
  AppLifecycleListener? _life;
  bool _wasOnline = true;

  @override
  void initState() {
    super.initState();
    // Проверка обновлений (Android): при запуске, при возвращении в приложение
    // и когда появляется интернет — не чаще раза в 6 часов.
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkUpdate());
    _life = AppLifecycleListener(onResume: _checkUpdate);
  }

  void _checkUpdate() {
    if (!mounted || context.storeRead.demo) return;
    Updater.check(context);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final online = context.store.online;
    if (online && !_wasOnline) WidgetsBinding.instance.addPostFrameCallback((_) => _checkUpdate());
    _wasOnline = online;
  }

  @override
  void dispose() {
    _life?.dispose();
    super.dispose();
  }

  void go(int i) => setState(() => tab = i);

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final pages = [
      ListsTab(onSearch: () => go(1), onProfile: () => go(3), onMenu: () => scaffoldKey.currentState?.openDrawer()),
      const SearchTab(),
      const NotificationsTab(),
      const ProfileTab(),
    ];
    return Scaffold(
      key: scaffoldKey,
      extendBody: true,
      drawer: const SmartDrawer(),
      body: GradientScaffoldBody(
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 260),
          switchInCurve: Curves.easeOutCubic,
          transitionBuilder: (c, a) => FadeTransition(
              opacity: a,
              child: SlideTransition(position: Tween(begin: const Offset(0, 0.015), end: Offset.zero).animate(a), child: c)),
          child: KeyedSubtree(key: ValueKey(tab), child: pages[tab]),
        ),
      ),
      floatingActionButton: tab == 0
          ? GradientFab(onPressed: () => showQuickAdd(context))
          : null,
      bottomNavigationBar: _BottomBar(
        index: tab,
        onTap: go,
        badge: s.incoming.length,
      ),
    );
  }
}

class _BottomBar extends StatelessWidget {
  const _BottomBar({required this.index, required this.onTap, required this.badge});
  final int index;
  final ValueChanged<int> onTap;
  final int badge;
  @override
  Widget build(BuildContext context) {
    const items = [
      (Icons.checklist_rounded, 'Списки'),
      (Icons.search_rounded, 'Поиск'),
      (Icons.notifications_none_rounded, 'Уведомления'),
      (Icons.person_outline_rounded, 'Профиль'),
    ];
    return Container(
      margin: EdgeInsets.fromLTRB(14, 0, 14, 10 + MediaQuery.of(context).padding.bottom * 0.4),
      height: 68,
      decoration: BoxDecoration(
        color: context.card.withValues(alpha: context.isDark ? 0.95 : 0.97),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [BoxShadow(color: RC.primary.withValues(alpha: context.isDark ? 0.0 : 0.12), blurRadius: 24, offset: const Offset(0, 8))],
      ),
      child: SafeArea(
        top: false,
        minimum: EdgeInsets.zero,
        child: Row(children: [
          for (var i = 0; i < items.length; i++)
            Expanded(
              child: InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: () => onTap(i),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                    decoration: BoxDecoration(
                      color: index == i ? RC.primary.withValues(alpha: 0.12) : Colors.transparent,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Badge2(
                      count: i == 2 ? badge : 0,
                      child: Icon(items[i].$1, color: index == i ? RC.primary : context.muted, size: 24),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(items[i].$2,
                      style: TextStyle(fontSize: 11.5, fontWeight: index == i ? FontWeight.w800 : FontWeight.w600,
                          color: index == i ? RC.primary : context.muted)),
                ]),
              ),
            ),
        ]),
      ),
    );
  }
}

// ======================================================================
class ListsTab extends StatelessWidget {
  const ListsTab({super.key, required this.onSearch, required this.onProfile, required this.onMenu});
  final VoidCallback onSearch, onProfile, onMenu;

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final personal = s.personalLists;
    final shared = s.sharedLists;
    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        onRefresh: s.refresh,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 4, 18, 120),
          children: [
            Row(children: [
              IconButton(onPressed: onMenu, icon: const Icon(Icons.menu_rounded, size: 28)),
              const SizedBox(width: 4),
              Expanded(child: Text('Мои списки', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: context.ink))),
              IconButton(onPressed: onSearch, icon: const Icon(Icons.search_rounded, size: 26)),
              GestureDetector(onTap: onProfile, child: Avatar(s.me, size: 38)),
              const SizedBox(width: 4),
            ]),
            const SizedBox(height: 14),
            if (!s.loaded)
              const Padding(padding: EdgeInsets.only(top: 80), child: Center(child: CircularProgressIndicator()))
            else ...[
              _FavCard(count: s.smartCount(SmartList.important)),
              const SizedBox(height: 14),
              SoftCard(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(children: [
                  for (final l in personal) ListRow(list: l),
                  _CreateRow(onTap: () => openCreateList(context)),
                ]),
              ),
              const SizedBox(height: 22),
              Row(children: [
                const SizedBox(width: 4),
                Expanded(child: Text('Общие списки', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: context.ink))),
                _CircleBtn(icon: Icons.add_rounded, onTap: () => openCreateList(context, shared: true)),
              ]),
              const SizedBox(height: 10),
              if (shared.isEmpty)
                SoftCard(
                  onTap: () => openCreateList(context, shared: true),
                  child: Row(children: [
                    const SmartIcon(Icons.group_add_rounded, RC.primary),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text('Создайте общий список и пригласите друзей — редактируйте вместе в реальном времени',
                          style: TextStyle(color: context.muted, fontWeight: FontWeight.w600)),
                    ),
                  ]),
                )
              else
                SoftCard(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Column(children: [for (final l in shared) ListRow(list: l, showMembers: true)]),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _FavCard extends StatelessWidget {
  const _FavCard({required this.count});
  final int count;
  @override
  Widget build(BuildContext context) {
    return SoftCard(
      color: context.isDark ? const Color(0xFF3A2C3A) : RC.peach,
      onTap: () => openSmart(context, SmartList.important),
      padding: const EdgeInsets.fromLTRB(16, 14, 18, 14),
      child: Row(children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(color: Colors.white.withValues(alpha: context.isDark ? 0.12 : 0.8), borderRadius: BorderRadius.circular(14)),
          child: const Icon(Icons.star_rounded, color: RC.peachInk, size: 28),
        ),
        const SizedBox(width: 14),
        Expanded(child: Text('Избранное', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: context.ink))),
        Text('$count', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: RC.peachInk)),
        const SizedBox(width: 6),
        const Icon(Icons.chevron_right_rounded, color: RC.peachInk),
      ]),
    );
  }
}

class ListRow extends StatelessWidget {
  const ListRow({super.key, required this.list, this.showMembers = false, this.dense = false});
  final TodoList list;
  final bool showMembers;
  final bool dense;
  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final count = s.openCount(list.id);
    final mem = s.membersOf(list.id);
    return InkWell(
      onTap: () => openList(context, list),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 14, vertical: dense ? 6 : 9),
        child: Row(children: [
          Hero(tag: 'icon-${list.id}', child: ListIcon(emoji: list.emoji, color: hexColor(list.color), size: dense ? 36 : 42)),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(list.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: context.ink)),
              if (showMembers)
                Text('${mem.length} ${plural(mem.length, 'участник', 'участника', 'участников')}',
                    style: TextStyle(fontSize: 12.5, color: context.muted, fontWeight: FontWeight.w600)),
            ]),
          ),
          if (s.listPending(list.id)) ...[const PendingMark(), const SizedBox(width: 8)],
          if (showMembers) ...[AvatarStack(mem.map((m) => m.profile).toList(), size: 26), const SizedBox(width: 10)]
          else if (s.isShared(list)) ...[Icon(Icons.people_alt_outlined, size: 18, color: context.muted), const SizedBox(width: 10)],
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 250),
            transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
            child: Text(count == 0 ? '' : '$count', key: ValueKey(count),
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: context.muted)),
          ),
        ]),
      ),
    );
  }
}

class _CreateRow extends StatelessWidget {
  const _CreateRow({required this.onTap});
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: RC.primary.withValues(alpha: 0.35), width: 1.6)),
              child: const Icon(Icons.add_rounded, color: RC.primary),
            ),
            const SizedBox(width: 14),
            const Text('Создать список', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: RC.primary)),
          ]),
        ),
      );
}

class _CircleBtn extends StatelessWidget {
  const _CircleBtn({required this.icon, required this.onTap});
  final IconData icon;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Material(
        color: context.card,
        shape: const CircleBorder(),
        child: InkWell(customBorder: const CircleBorder(), onTap: onTap,
            child: Padding(padding: const EdgeInsets.all(7), child: Icon(icon, color: RC.primary))),
      );
}

// ======================================================================
class SmartMeta {
  final String title;
  final IconData icon;
  final Color color;
  const SmartMeta(this.title, this.icon, this.color);
  static SmartMeta of(SmartList s) => switch (s) {
        SmartList.myDay => const SmartMeta('Мой день', Icons.wb_sunny_outlined, Color(0xFFF2A33A)),
        SmartList.important => const SmartMeta('Избранное', Icons.star_rounded, Color(0xFFF28C4B)),
        SmartList.planned => const SmartMeta('Запланировано', Icons.calendar_month_rounded, Color(0xFF3EBFA6)),
        SmartList.all => const SmartMeta('Все', Icons.all_inclusive_rounded, Color(0xFF7A84A8)),
        SmartList.completed => const SmartMeta('Завершённые', Icons.check_circle_outline_rounded, Color(0xFF7BC86C)),
        SmartList.assigned => const SmartMeta('Назначено мне', Icons.person_pin_outlined, Color(0xFF4BA8F2)),
      };
}

class SmartDrawer extends StatelessWidget {
  const SmartDrawer({super.key});
  @override
  Widget build(BuildContext context) {
    final s = context.store;
    Widget smart(SmartList k) {
      final m = SmartMeta.of(k);
      final c = s.smartCount(k);
      return ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 18),
        leading: SmartIcon(m.icon, m.color, size: 36),
        title: Text(m.title, style: TextStyle(fontWeight: FontWeight.w700, color: context.ink)),
        trailing: Text(c == 0 ? '' : '$c', style: TextStyle(color: context.muted, fontWeight: FontWeight.w700)),
        onTap: () {
          Navigator.pop(context);
          openSmart(context, k);
        },
      );
    }

    return Drawer(
      backgroundColor: context.isDark ? const Color(0xFF13153A) : const Color(0xFFF7F7FF),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.horizontal(right: Radius.circular(28))),
      child: SafeArea(
        child: ListView(padding: const EdgeInsets.only(bottom: 20), children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 8, 14),
            child: Row(children: [
              Avatar(s.me, size: 48),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  UserName(s.me, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: context.ink)),
                  Text(s.email, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: context.muted, fontSize: 13)),
                ]),
              ),
              IconButton(
                  onPressed: () {
                    Navigator.pop(context);
                    context.findAncestorStateOfType<HomeShellState>()?.go(1);
                  },
                  icon: const Icon(Icons.search_rounded)),
            ]),
          ),
          for (final k in SmartList.values) smart(k),
          Padding(padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8), child: Divider(color: context.line)),
          for (final l in s.lists)
            ListRow(list: l, dense: true),
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 18),
            leading: const Icon(Icons.add_rounded, color: RC.primary),
            title: const Text('Создать список', style: TextStyle(color: RC.primary, fontWeight: FontWeight.w800)),
            onTap: () {
              Navigator.pop(context);
              openCreateList(context);
            },
          ),
        ]),
      ),
    );
  }
}

Route<T> softRoute<T>(Widget page) => PageRouteBuilder<T>(
      transitionDuration: const Duration(milliseconds: 380),
      reverseTransitionDuration: const Duration(milliseconds: 300),
      pageBuilder: (_, __, ___) => page,
      transitionsBuilder: (_, a, __, child) {
        final c = CurvedAnimation(parent: a, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
        return FadeTransition(
          opacity: c,
          child: SlideTransition(position: Tween(begin: const Offset(0.06, 0), end: Offset.zero).animate(c), child: child),
        );
      },
    );

void openList(BuildContext context, TodoList l) =>
    Navigator.of(context).push(softRoute(ListScreen(listId: l.id)));
void openSmart(BuildContext context, SmartList s) =>
    Navigator.of(context).push(softRoute(ListScreen(smart: s)));
void openCreateList(BuildContext context, {bool shared = false}) =>
    Navigator.of(context).push(softRoute(CreateListScreen(startShared: shared)));
