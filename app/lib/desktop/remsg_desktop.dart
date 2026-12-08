import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config.dart';
import '../messenger/backend.dart';
import '../messenger/controller.dart';
import '../messenger/models.dart';
import '../messenger/settings.dart';
import '../messenger/messenger.dart' show MsThemed, MsBannerHost, rootNavigatorKey;
import '../messenger/ui/common.dart' as mobile_ui;
import '../store.dart';
import '../widgets/common.dart' show AppScope;
import '../messenger/ui/chat_screen.dart' show ChatScreen;
import '../messenger/ui/settings_screens.dart' show SettingsTab;
import '../messenger/ui/profile.dart' show UserProfileScreen;

final _desktopCompatibilityStore = AppStore();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(url: AppConfig.supabaseUrl, publishableKey: AppConfig.supabaseKey);
  await MsSettings.instance.load();
  final c = MsController(SupabaseBackend(Supabase.instance.client));
  MsController.install(c);
  runApp(REMsgDesktop(controller: c));
}

class REMsgDesktop extends StatelessWidget {
  const REMsgDesktop({super.key, required this.controller});
  final MsController controller;
  @override
  Widget build(BuildContext context) => MaterialApp(
    navigatorKey: rootNavigatorKey,
    title: 'REMsg', debugShowCheckedModeBanner: false,
    theme: ThemeData(
      brightness: Brightness.dark, useMaterial3: true, fontFamily: 'Segoe UI',
      scaffoldBackgroundColor: const Color(0xFF0E1621),
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF3390EC), brightness: Brightness.dark, surface: const Color(0xFF17212B)),
      dividerColor: const Color(0xFF243342),
    ),
    builder: (context, child) => MsThemed(
      child: mobile_ui.MsScope(
        controller: controller,
        child: AppScope(
          store: _desktopCompatibilityStore,
          child: MsBannerHost(child: child ?? const SizedBox.shrink()),
        ),
      ),
    ),
    home: DesktopGate(controller: controller),
  );
}

class DesktopGate extends StatefulWidget {
  const DesktopGate({super.key, required this.controller});
  final MsController controller;
  @override State<DesktopGate> createState() => _DesktopGateState();
}
class _DesktopGateState extends State<DesktopGate> {
  StreamSubscription<AuthState>? sub;
  bool starting = false;
  @override void initState() {
    super.initState();
    sub = Supabase.instance.client.auth.onAuthStateChange.listen((_) {
      if (!mounted) return;
      setState(() {});
      if (Supabase.instance.client.auth.currentSession != null) {
        start();
      } else {
        widget.controller.stop();
      }
    });
    if (Supabase.instance.client.auth.currentSession != null) WidgetsBinding.instance.addPostFrameCallback((_) => start());
  }
  Future<void> start() async {
    if (starting) return;
    starting = true;
    try { await widget.controller.start(); } finally { starting = false; if (mounted) setState(() {}); }
  }
  @override void dispose() { sub?.cancel(); widget.controller.stop(); super.dispose(); }
  @override Widget build(BuildContext context) {
    if (Supabase.instance.client.auth.currentSession == null) return const DesktopLogin();
    return ListenableBuilder(listenable: widget.controller, builder: (context, _) {
      final c = widget.controller;
      switch (c.status) {
        case MsStatus.ready: return DesktopMessenger(controller: c);
        case MsStatus.needsOnboarding: return DesktopOnboarding(controller: c);
        case MsStatus.needsMigration: return const StatusPage(title: 'Требуется обновление сервера', text: 'Схема REMsg 2.0 ещё не доступна в Supabase.', icon: Icons.storage_rounded);
        case MsStatus.error: return StatusPage(title: 'Не удалось подключиться', text: c.error ?? 'Проверьте интернет.', icon: Icons.cloud_off_rounded, action: FilledButton(onPressed: start, child: const Text('Повторить')));
        default: return const StatusPage(title: 'REMsg', text: 'Подключаемся к серверу…', icon: Icons.forum_rounded, busy: true);
      }
    });
  }
}

class DesktopLogin extends StatefulWidget {
  const DesktopLogin({super.key});
  @override State<DesktopLogin> createState() => _DesktopLoginState();
}
class _DesktopLoginState extends State<DesktopLogin> {
  final email = TextEditingController(), password = TextEditingController();
  final displayName = TextEditingController(), username = TextEditingController();
  bool busy = false, hide = true, registering = false;
  String? error, notice;

  Future<void> submit() async {
    if (busy) return;
    setState(() { busy = true; error = null; notice = null; });
    final sb = Supabase.instance.client;
    try {
      if (registering) {
        final mail = email.text.trim().toLowerCase();
        final nick = username.text.trim().replaceFirst(RegExp(r'^@'), '');
        if (displayName.text.trim().isEmpty) throw AuthException('Укажите имя');
        if (!RegExp(r'^[A-Za-z0-9_.]{3,24}$').hasMatch(nick)) {
          throw AuthException('Ник должен содержать 3–24 символа: латинские буквы, цифры, точку или подчёркивание');
        }
        if (password.text.length < 8) throw AuthException('Пароль должен содержать не менее 8 символов');
        final response = await sb.auth.signUp(
          email: mail,
          password: password.text,
          data: {
            'app_origin': 'remsg',
            'nickname': nick,
            'display_name': displayName.text.trim(),
            'avatar_color': '#3390EC',
          },
        );
        if (response.user?.identities?.isEmpty == true) {
          setState(() => notice = 'Эта почта уже зарегистрирована. Переключитесь на «Войти» и используйте прежний пароль — аккаунт и данные Remember! сохранятся.');
        } else if (response.session == null) {
          setState(() => notice = 'Проверьте почту и подтвердите регистрацию. После подтверждения войдите в REMsg.');
        }
      } else {
        await sb.auth.signInWithPassword(email: email.text.trim(), password: password.text);
      }
    } on AuthException catch (e) {
      setState(() => error = e.message);
    } catch (e) {
      setState(() => error = 'Не удалось выполнить операцию: $e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override void dispose() {
    email.dispose(); password.dispose(); displayName.dispose(); username.dispose(); super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Stack(children: [
      const Positioned.fill(child: DecoratedBox(decoration: BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight,
          colors: [Color(0xFF152A3E), Color(0xFF0E1621), Color(0xFF1C2637)]),
      ))),
      Positioned(top: -150, right: -80, child: Container(width: 420, height: 420,
        decoration: BoxDecoration(shape: BoxShape.circle, color: const Color(0xFF3390EC).withValues(alpha: .10)))),
      Center(child: LayoutBuilder(builder: (context, constraints) {
        final wide = constraints.maxWidth > 900;
        return ConstrainedBox(
          constraints: BoxConstraints(maxWidth: wide ? 920 : 480),
          child: Card(color: const Color(0xFF17212B), clipBehavior: Clip.antiAlias,
            child: wide ? IntrinsicHeight(child: Row(children: [
              Expanded(flex: 5, child: Container(padding: const EdgeInsets.all(42),
                decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight,
                  colors: [Color(0xFF1D4D78), Color(0xFF17212B)])),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                  Container(width: 66, height: 66, decoration: BoxDecoration(color: const Color(0xFF3390EC), borderRadius: BorderRadius.circular(20)),
                    child: const Icon(Icons.send_rounded, size: 36, color: Colors.white)),
                  const SizedBox(height: 26),
                  const Text('REMsg', style: TextStyle(fontSize: 42, fontWeight: FontWeight.w900, letterSpacing: -.8)),
                  const SizedBox(height: 10),
                  const Text('Ваши разговоры.\\nВаши сообщества. В одном месте.',
                    style: TextStyle(fontSize: 19, height: 1.4, color: Color(0xFFD8E7F5), fontWeight: FontWeight.w600)),
                  const SizedBox(height: 32),
                  const _LoginFeature(icon: Icons.translate_rounded, text: 'Автоматический перевод'),
                  const _LoginFeature(icon: Icons.groups_rounded, text: 'Группы и каналы'),
                  const _LoginFeature(icon: Icons.devices_rounded, text: 'Один аккаунт на всех устройствах'),
                ]))),
              Container(width: 1, color: const Color(0xFF263747)),
              Expanded(flex: 4, child: Padding(padding: const EdgeInsets.all(38), child: _authForm())),
            ])) : Padding(padding: const EdgeInsets.all(30), child: _authForm()),
          ),
        );
      })),
    ]),
  );

  Widget _authForm() => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    Text(registering ? 'Создать аккаунт REMsg' : 'Вход в REMsg', style: const TextStyle(fontSize: 25, fontWeight: FontWeight.w800)),
    const SizedBox(height: 7),
    Text(registering ? 'Самостоятельный аккаунт мессенджера' : 'Войдите в REMsg или используйте аккаунт Remember!',
      style: const TextStyle(color: Color(0xFF8FA3B8), fontSize: 13)),
    if (registering) ...[
      const SizedBox(height: 20),
      TextField(controller: displayName, textCapitalization: TextCapitalization.words,
        decoration: const InputDecoration(prefixIcon: Icon(Icons.person_outline), hintText: 'Ваше имя')),
      const SizedBox(height: 12),
      TextField(controller: username, decoration: const InputDecoration(prefixIcon: Icon(Icons.alternate_email), hintText: 'Уникальный ник')),
    ],
    const SizedBox(height: 14),
    TextField(controller: email, keyboardType: TextInputType.emailAddress,
      decoration: const InputDecoration(prefixIcon: Icon(Icons.mail_outline), hintText: 'Электронная почта')),
    const SizedBox(height: 14),
    TextField(controller: password, obscureText: hide, onSubmitted: (_) => submit(),
      decoration: InputDecoration(prefixIcon: const Icon(Icons.lock_outline), hintText: 'Пароль',
        suffixIcon: IconButton(onPressed: () => setState(() => hide = !hide),
          icon: Icon(hide ? Icons.visibility_outlined : Icons.visibility_off_outlined)))),
    if (error != null) Padding(padding: const EdgeInsets.only(top: 12),
      child: Text(error!, style: const TextStyle(color: Color(0xFFFF7777)))),
    if (notice != null) Padding(padding: const EdgeInsets.only(top: 12),
      child: Text(notice!, style: const TextStyle(color: Color(0xFF79C99A)))),
    const SizedBox(height: 22),
    SizedBox(height: 48, child: FilledButton(onPressed: busy ? null : submit,
      child: busy ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)) : Text(registering ? 'Зарегистрироваться' : 'Войти'))),
    const SizedBox(height: 10),
    TextButton(onPressed: busy ? null : () => setState(() { registering = !registering; error = null; notice = null; }),
      child: Text(registering ? 'Уже есть аккаунт? Войти' : 'Создать новый аккаунт')),
    const SizedBox(height: 8),
    const Text('Аккаунт Remember! можно использовать для входа — профиль и аватар будут предложены к переносу.',
      textAlign: TextAlign.center, style: TextStyle(fontSize: 11, color: Color(0xFF71869B))),
  ]);
}

class _LoginFeature extends StatelessWidget {
  const _LoginFeature({required this.icon, required this.text});
  final IconData icon;
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 15),
    child: Row(children: [
      Icon(icon, size: 20, color: const Color(0xFF62B0F6)),
      const SizedBox(width: 12),
      Text(text, style: const TextStyle(color: Color(0xFFD8E7F5), fontSize: 13)),
    ]),
  );
}

class DesktopOnboarding extends StatefulWidget {
  const DesktopOnboarding({super.key, required this.controller});
  final MsController controller;
  @override State<DesktopOnboarding> createState() => _DesktopOnboardingState();
}
class _DesktopOnboardingState extends State<DesktopOnboarding> {
  late final TextEditingController name;
  late final TextEditingController nick;
  bool busy = false;
  String? error;

  @override void initState() {
    super.initState();
    final meta = Supabase.instance.client.auth.currentUser?.userMetadata ?? const <String, dynamic>{};
    name = TextEditingController(text: meta['display_name']?.toString() ?? '');
    nick = TextEditingController(text: meta['nickname']?.toString() ?? '');
  }
  @override void dispose() { name.dispose(); nick.dispose(); super.dispose(); }

  Future<void> createOwn() async {
    if (busy) return;
    setState(() { busy = true; error = null; });
    try {
      await widget.controller.completeOnboarding(
        fromRemember: false,
        name: name.text.trim(),
        username: nick.text.trim().replaceFirst(RegExp(r'^@'), ''),
      );
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally { if (mounted) setState(() => busy = false); }
  }

  Future<void> importRemember() async {
    if (busy) return;
    setState(() { busy = true; error = null; });
    try { await widget.controller.completeOnboarding(fromRemember: true); }
    catch (e) { if (mounted) setState(() => error = e.toString()); }
    finally { if (mounted) setState(() => busy = false); }
  }

  @override Widget build(BuildContext context) {
    final existing = widget.controller.remember;
    return Scaffold(
      body: Center(child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Card(
          color: const Color(0xFF17212B),
          child: Padding(padding: const EdgeInsets.all(32), child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Icon(Icons.send_rounded, size: 46, color: Color(0xFF7C5CFF)),
              const SizedBox(height: 18),
              Text(existing == null ? 'Настроим ваш профиль REMsg' : 'Добро пожаловать в REMsg',
                textAlign: TextAlign.center, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
              const SizedBox(height: 10),
              Text(existing == null
                ? 'Это отдельный профиль мессенджера. Он не создаёт профиль Remember!.'
                : 'Мы нашли профиль Remember! с этой учётной записью. Можно перенести имя и аватар или создать отдельный профиль REMsg.',
                textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFF8FA3B8), height: 1.45)),
              if (existing != null) ...[
                const SizedBox(height: 22),
                OutlinedButton.icon(
                  onPressed: busy ? null : importRemember,
                  icon: const Icon(Icons.person_add_alt_1_rounded),
                  label: const Text('Перенести профиль из Remember!'),
                ),
                const SizedBox(height: 18),
                const Divider(),
                const SizedBox(height: 12),
                const Text('Или создать профиль REMsg отдельно', style: TextStyle(fontWeight: FontWeight.w700)),
              ],
              const SizedBox(height: 14),
              TextField(controller: name, decoration: const InputDecoration(labelText: 'Имя в REMsg', prefixIcon: Icon(Icons.person_outline))),
              const SizedBox(height: 12),
              TextField(controller: nick, decoration: const InputDecoration(labelText: '@ник (латиница)', prefixIcon: Icon(Icons.alternate_email))),
              if (error != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(error!, style: const TextStyle(color: Color(0xFFFF7777)))),
              const SizedBox(height: 20),
              SizedBox(height: 46, child: FilledButton(
                onPressed: busy ? null : createOwn,
                child: busy ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Продолжить в REMsg'),
              )),
            ],
          )),
        ),
      )),
    );
  }
}

class StatusPage extends StatelessWidget {
  const StatusPage({super.key, required this.title, required this.text, required this.icon, this.action, this.busy = false});
  final String title, text; final IconData icon; final Widget? action; final bool busy;
  @override Widget build(BuildContext context) => Scaffold(body: Center(child: SizedBox(width: 540, child: Padding(padding: const EdgeInsets.all(30), child: Column(mainAxisSize: MainAxisSize.min, children: [
    Icon(icon, size: 58, color: const Color(0xFF3390EC)), const SizedBox(height: 20),
    Text(title, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800), textAlign: TextAlign.center),
    const SizedBox(height: 10), Text(text, style: const TextStyle(color: Color(0xFF8FA3B8), height: 1.5), textAlign: TextAlign.center),
    if (busy) ...[const SizedBox(height: 22), const CircularProgressIndicator()],
    if (action != null) ...[const SizedBox(height: 22), action!],
  ])))));
}

class DesktopMessenger extends StatefulWidget {
  const DesktopMessenger({super.key, required this.controller});
  final MsController controller;
  @override State<DesktopMessenger> createState() => _DesktopMessengerState();
}
class _DesktopMessengerState extends State<DesktopMessenger> {
  String? selected;
  String filter = 'Все чаты', query = '';
  final search = TextEditingController();
  final chatNavigator = GlobalKey<NavigatorState>();
  bool menu = false;
  List<MsChat> get chats => widget.controller.sortedChats.where((c) {
    final t = widget.controller.titleOf(c).toLowerCase();
    final matches = query.isEmpty || t.contains(query.toLowerCase()) || c.lastPreview.toLowerCase().contains(query.toLowerCase());
    final archived = filter == 'Архив' ? c.archived : !c.archived;
    final kind = filter == 'Группы' ? c.kind == ChatKind.group : filter == 'Каналы' ? c.kind == ChatKind.channel : filter == 'Личные' ? c.kind == ChatKind.direct : filter == 'Избранное' ? c.isSaved : true;
    return matches && kind && archived;
  }).toList();
  void select(MsChat c) {
    setState(() { selected = c.id; menu = false; });
    chatNavigator.currentState?.pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (_) => ChatScreen(chatId: c.id)),
      (route) => route.isFirst,
    );
  }
  @override void dispose() { search.dispose(); super.dispose(); }
  @override Widget build(BuildContext context) => Scaffold(body: Stack(children: [
    Row(children: [
    Container(width: 64, color: const Color(0xFF17212B), child: Column(children: [
      const SizedBox(height: 10), IconButton(onPressed: () => setState(() => menu = !menu), icon: const Icon(Icons.menu_rounded, color: Color(0xFF8FA3B8))),
      const SizedBox(height: 12),
      for (final item in [('Все чаты', Icons.forum_rounded), ('Избранное', Icons.bookmark_rounded), ('Личные', Icons.person_rounded), ('Группы', Icons.groups_rounded), ('Каналы', Icons.campaign_rounded), ('Архив', Icons.archive_rounded)])
        RailItem(label: item.$1, icon: item.$2, active: filter == item.$1, onTap: () => setState(() => filter = item.$1)),
      const Spacer(), RailItem(label: 'Новый чат', icon: Icons.edit_rounded, onTap: newChat), const SizedBox(height: 12),
    ])),
    SizedBox(width: 390, child: Container(color: const Color(0xFF17212B), child: Column(children: [
      Padding(padding: const EdgeInsets.fromLTRB(12, 12, 12, 9), child: Row(children: [
        Expanded(child: TextField(controller: search, onChanged: (v) => setState(() => query = v), decoration: const InputDecoration(prefixIcon: Icon(Icons.search_rounded, size: 19), hintText: 'Search'))),
        const SizedBox(width: 8), InkWell(onTap: profile, child: UserAvatar(user: widget.controller.me, size: 34)),
      ])),
      Expanded(child: chats.isEmpty ? const Center(child: Text('Чатов пока нет', style: TextStyle(color: Color(0xFF8296A9)))) : ListView.separated(
        itemCount: chats.length, separatorBuilder: (_, _) => const Divider(height: 1, indent: 76),
        itemBuilder: (context, i) {
          final c = chats[i], peer = widget.controller.peerOf(c), active = c.id == selected;
          return InkWell(
            onTap: () => select(c),
            onSecondaryTapDown: (details) async {
              final point = details.globalPosition;
              final choice = await showMenu<String>(
                context: context,
                position: RelativeRect.fromLTRB(point.dx, point.dy,
                  MediaQuery.sizeOf(context).width - point.dx,
                  MediaQuery.sizeOf(context).height - point.dy),
                items: [
                  PopupMenuItem(value: 'pin', child: Text(c.pinned ? 'Открепить' : 'Закрепить')),
                  PopupMenuItem(value: 'mute', child: Text(c.muted ? 'Включить звук' : 'Без звука')),
                  PopupMenuItem(value: 'archive', child: Text(c.archived ? 'Вернуть из архива' : 'В архив')),
                ],
              );
              if (choice == 'pin') await widget.controller.setPinned(c, !c.pinned);
              if (choice == 'mute') await widget.controller.setMuted(c, !c.muted);
              if (choice == 'archive') await widget.controller.setArchived(c, !c.archived);
            },
            child: Container(color: active ? const Color(0xFF243647) : Colors.transparent, padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9), child: Row(children: [
            mobile_ui.ChatAvatar(c, size: 48), const SizedBox(width: 11),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [Expanded(child: mobile_ui.NameLine(name: widget.controller.titleOf(c), verified: c.kind == ChatKind.direct && (peer?.verified ?? false), emoji: c.kind == ChatKind.direct ? peer?.emojiStatus : null, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700))), Text(time(c.sortAt), style: const TextStyle(fontSize: 11, color: Color(0xFF8296A9)))]),
              const SizedBox(height: 4), Row(children: [
                Expanded(child: Text(c.lastPreview.isEmpty ? 'Начните общение' : c.lastPreview, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: Color(0xFF8FA3B8)))),
                if (c.unread > 0) Container(padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2), decoration: BoxDecoration(color: const Color(0xFF3390EC), borderRadius: BorderRadius.circular(12)), child: Text('${c.unread}', style: const TextStyle(fontSize: 10))),
              ]),
            ])),
          ])));
        },
      )),
    ]))),
    Expanded(child: Navigator(
      key: chatNavigator,
      onGenerateInitialRoutes: (_, _) => [MaterialPageRoute<void>(builder: (_) => const EmptyPane())],
    )),
    ]),
    if (menu) Positioned.fill(child: GestureDetector(
      onTap: () => setState(() => menu = false),
      child: ColoredBox(color: Colors.black.withValues(alpha: .42)),
    )),
    AnimatedPositioned(
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
      left: menu ? 0 : -300,
      top: 0,
      bottom: 0,
      width: 280,
      child: SideMenu(
        controller: widget.controller,
        close: () => setState(() => menu = false),
        profile: () { setState(() => menu = false); profile(); },
        newChat: () { setState(() => menu = false); newChat(); },
        archive: () => setState(() { filter = 'Архив'; menu = false; }),
        openChat: select,
        settings: () {
          setState(() => menu = false);
          _showDesktopWindow(context, page: const SettingsTab(), width: 900, height: 720);
        },
      ),
    ),
  ]));
  Future<void> profile() async {
    final u = widget.controller.me;
    if (u == null) return;
    await _showDesktopWindow(context, page: UserProfileScreen(userId: u.id), width: 500, height: 620);
  }
  Future<void> newChat() async {
    final q = TextEditingController(); List<MsUser> results = []; bool loading = false;
    await showDialog<void>(context: context, builder: (d) => StatefulBuilder(builder: (ctx, setD) => AlertDialog(title: const Text('Новый чат'), content: SizedBox(width: 420, child: Column(mainAxisSize: MainAxisSize.min, children: [
      TextField(controller: q, autofocus: true, decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Имя или @ник'), onChanged: (v) async {
        if (v.trim().length < 2) { setD(() => results = []); return; }
        setD(() => loading = true); final found = await widget.controller.searchUsers(v.trim());
        if (d.mounted) setD(() { results = found; loading = false; });
      }),
      if (loading) const LinearProgressIndicator(),
      ...results.map((u) => ListTile(leading: UserAvatar(user: u, size: 38), title: Text(u.name), subtitle: Text('@${u.username}'), onTap: () async {
        Navigator.pop(d); final id = await widget.controller.openDirect(u.id); final chat = widget.controller.chats[id]; if (chat != null) select(chat);
      })),
    ])), actions: [TextButton(onPressed: () => Navigator.pop(d), child: const Text('Закрыть'))])));
    q.dispose();
  }
}

Future<void> _showDesktopWindow(
  BuildContext context, {
  required Widget page,
  required double width,
  required double height,
}) async {
  await showDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierColor: Colors.black.withValues(alpha: .58),
    builder: (dialogContext) {
      final size = MediaQuery.sizeOf(dialogContext);
      final dialogWidth = (size.width - 48).clamp(320.0, width).toDouble();
      final dialogHeight = (size.height - 48).clamp(320.0, height).toDouble();
      return Dialog(
        backgroundColor: const Color(0xFF17212B),
        surfaceTintColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(24),
        clipBehavior: Clip.antiAlias,
        child: SizedBox(
          width: dialogWidth,
          height: dialogHeight,
          child: Navigator(
            onGenerateInitialRoutes: (_, _) => [
              MaterialPageRoute<void>(builder: (_) => page),
            ],
          ),
        ),
      );
    },
  );
}

class RailItem extends StatelessWidget {
  const RailItem({super.key, required this.label, required this.icon, required this.onTap, this.active = false});
  final String label; final IconData icon; final VoidCallback onTap; final bool active;
  @override Widget build(BuildContext context) => Tooltip(message: label, child: InkWell(onTap: onTap, child: Container(width: 58, height: 60, margin: const EdgeInsets.symmetric(vertical: 2), decoration: BoxDecoration(color: active ? const Color(0xFF243647) : Colors.transparent, borderRadius: BorderRadius.circular(12)), child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
    Icon(icon, color: active ? const Color(0xFF62B0F6) : const Color(0xFF8296A9), size: 22), const SizedBox(height: 4), Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 9, color: active ? const Color(0xFF62B0F6) : const Color(0xFF8296A9))),
  ]))));
}

class ConversationPane extends StatelessWidget {
  const ConversationPane({super.key, required this.controller, required this.chat, required this.scroll, required this.composer, required this.sending, required this.onSend, required this.onProfile});
  final MsController controller; final MsChat? chat; final ScrollController scroll; final TextEditingController composer; final bool sending; final VoidCallback onSend, onProfile;
  @override Widget build(BuildContext context) {
    final c = chat; if (c == null) return const EmptyPane();
    return ListenableBuilder(listenable: controller, builder: (context, _) {
      final messages = controller.messagesFor(c.id);
      final peer = controller.peerOf(c);
      return Column(children: [
        Container(height: 66, padding: const EdgeInsets.symmetric(horizontal: 22), decoration: const BoxDecoration(color: Color(0xFF17212B), border: Border(bottom: BorderSide(color: Color(0xFF243342)))), child: Row(children: [
          ChatAvatar(chat: c, peer: peer, size: 42), const SizedBox(width: 12),
          Expanded(child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(controller.titleOf(c), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            Text(c.kind == ChatKind.direct ? (peer?.online == true ? 'в сети' : 'был(а) недавно') : '${c.membersCount} участников', style: const TextStyle(color: Color(0xFF62B0F6), fontSize: 12)),
          ])),
          IconButton(onPressed: onProfile, icon: const Icon(Icons.more_vert_rounded)),
        ])),
        Expanded(child: Container(decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF111D2B), Color(0xFF0E1621)])), child: messages.isEmpty ? const Center(child: Text('Начните общение', style: TextStyle(color: Color(0xFF8296A9)))) : ListView.builder(
          controller: scroll, padding: const EdgeInsets.fromLTRB(24, 22, 24, 22), itemCount: messages.length,
          itemBuilder: (context, i) {
            final m = messages[i], mine = m.senderId == controller.uid;
            final sender = controller.user(m.senderId);
            return Align(alignment: mine ? Alignment.centerRight : Alignment.centerLeft, child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 680), child: Container(
              margin: const EdgeInsets.only(bottom: 7), padding: const EdgeInsets.fromLTRB(13, 9, 11, 7),
              decoration: BoxDecoration(color: mine ? const Color(0xFF2B5278) : const Color(0xFF182533), borderRadius: BorderRadius.only(topLeft: const Radius.circular(15), topRight: const Radius.circular(15), bottomLeft: Radius.circular(mine ? 15 : 4), bottomRight: Radius.circular(mine ? 4 : 15))),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (!mine && c.kind != ChatKind.direct && sender != null) Padding(padding: const EdgeInsets.only(bottom: 3), child: Text(sender.name, style: const TextStyle(color: Color(0xFF62B0F6), fontSize: 12, fontWeight: FontWeight.w700))),
                Text(m.isDeleted ? 'Сообщение удалено' : m.body, style: const TextStyle(fontSize: 14, height: 1.35)),
                const SizedBox(height: 3), Align(alignment: Alignment.bottomRight, child: Text('${time(m.createdAt)}${mine ? (m.state == SendState.read ? '  ✓✓' : '  ✓') : ''}', style: const TextStyle(fontSize: 10, color: Color(0xFF8FA3B8)))),
              ]),
            )));
          },
        ))),
        Container(padding: const EdgeInsets.fromLTRB(18, 10, 18, 12), decoration: const BoxDecoration(color: Color(0xFF17212B), border: Border(top: BorderSide(color: Color(0xFF243342)))), child: Row(children: [
          IconButton(onPressed: () {}, icon: const Icon(Icons.attach_file_rounded, color: Color(0xFF8FA3B8))),
          Expanded(child: TextField(controller: composer, minLines: 1, maxLines: 5, onSubmitted: (_) => onSend(), decoration: InputDecoration(hintText: 'Сообщение…', filled: true, fillColor: const Color(0xFF242F3D), border: OutlineInputBorder(borderRadius: BorderRadius.circular(22), borderSide: BorderSide.none), contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12)))),
          const SizedBox(width: 8), IconButton.filled(onPressed: sending ? null : onSend, style: IconButton.styleFrom(backgroundColor: const Color(0xFF3390EC), fixedSize: const Size(44, 44)), icon: sending ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.send_rounded)),
        ])),
      ]);
    });
  }
}

class EmptyPane extends StatelessWidget {
  const EmptyPane({super.key});
  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: Color(0xFF0E1621),
    child: Center(
      child: DecoratedBox(
        decoration: BoxDecoration(color: Color(0xFF17212B), borderRadius: BorderRadius.all(Radius.circular(18))),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 18, vertical: 10),
          child: Text('Выберите чат, чтобы начать общение', style: TextStyle(color: Color(0xFFB4C4D3), fontSize: 13)),
        ),
      ),
    ),
  );
}

class SideMenu extends StatelessWidget {
  const SideMenu({super.key, required this.controller, required this.close, required this.profile, required this.newChat, required this.settings, required this.archive, required this.openChat});
  final MsController controller; final VoidCallback close, profile, newChat, settings, archive;
  final ValueChanged<MsChat> openChat;
  @override Widget build(BuildContext context) => Container(width: 280, color: const Color(0xFF17212B), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    Container(height: 150, padding: const EdgeInsets.all(20), decoration: const BoxDecoration(gradient: LinearGradient(colors: [Color(0xFF225B91), Color(0xFF9B5B62)])), child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.end, children: [
      UserAvatar(user: controller.me, size: 52), const SizedBox(height: 10), mobile_ui.NameLine(name: controller.me?.name ?? 'REMsg', verified: controller.me?.verified ?? false, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17, color: Colors.white)), Text('@${controller.me?.username ?? ''}', style: const TextStyle(color: Color(0xFFD8E5F0), fontSize: 12)),
    ])),
    MenuRow(icon: Icons.account_circle_outlined, title: 'Мой профиль', onTap: profile),
    MenuRow(icon: Icons.archive_outlined, title: 'Архив чатов', onTap: archive),
    MenuRow(icon: Icons.person_add_alt_1_outlined, title: 'Новый чат', onTap: newChat),
    MenuRow(icon: Icons.group_add_outlined, title: 'Новая группа', onTap: () => createChat(context, ChatKind.group)),
    MenuRow(icon: Icons.campaign_outlined, title: 'Новый канал', onTap: () => createChat(context, ChatKind.channel)),
    MenuRow(icon: Icons.settings_outlined, title: 'Настройки', onTap: settings),
    const Spacer(), const Padding(padding: EdgeInsets.all(18), child: Text('REMsg for Windows • Beta', style: TextStyle(color: Color(0xFF71869B), fontSize: 11))),
  ]));
  Future<void> createChat(BuildContext context, ChatKind kind) async {
    final title = TextEditingController();
    final description = TextEditingController();
    final search = TextEditingController();
    final username = TextEditingController();
    final selected = <String, MsUser>{};
    List<MsUser> results = [];
    var loading = false;
    var isPublic = false;
    var creating = false;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (ctx, setDialog) => AlertDialog(
          title: Text(kind == ChatKind.group ? 'Новая группа' : 'Новый канал'),
          content: SizedBox(
            width: 470,
            height: 520,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(controller: title, maxLength: 100, onChanged: (_) => setDialog(() {}), decoration: const InputDecoration(labelText: 'Название')),
                const SizedBox(height: 8),
                TextField(controller: description, maxLines: 2, maxLength: 255, decoration: const InputDecoration(labelText: 'Описание')),
                if (kind == ChatKind.channel) ...[
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: isPublic,
                    onChanged: (v) => setDialog(() => isPublic = v),
                    title: const Text('Публичный канал'),
                    subtitle: const Text('Публичный канал можно найти по ссылке'),
                  ),
                  if (isPublic)
                    TextField(controller: username, decoration: const InputDecoration(prefixText: 't.me/', labelText: 'Ссылка канала')),
                ],
                if (kind == ChatKind.group) ...[
                  const SizedBox(height: 10),
                  const Text('Добавить участников', style: TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  TextField(
                    controller: search,
                    decoration: const InputDecoration(prefixIcon: Icon(Icons.search_rounded), hintText: 'Найти пользователя по имени или @нику'),
                    onChanged: (value) async {
                      if (value.trim().length < 2) {
                        setDialog(() => results = []);
                        return;
                      }
                      setDialog(() => loading = true);
                      final found = await controller.searchUsers(value.trim());
                      if (dialogContext.mounted) {
                        setDialog(() {
                          results = found.where((u) => !selected.containsKey(u.id)).toList();
                          loading = false;
                        });
                      }
                    },
                  ),
                  if (selected.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: selected.values.map((u) => InputChip(
                          avatar: UserAvatar(user: u, size: 24),
                          label: Text(u.name),
                          onDeleted: () => setDialog(() => selected.remove(u.id)),
                        )).toList(),
                      ),
                    ),
                  if (loading) const LinearProgressIndicator(),
                  Expanded(
                    child: ListView(
                      children: results.map((u) => ListTile(
                        dense: true,
                        leading: UserAvatar(user: u, size: 36),
                        title: mobile_ui.NameLine(name: u.name, verified: u.verified, style: const TextStyle(fontSize: 14)),
                        subtitle: Text('@${u.username}'),
                        trailing: IconButton(
                          tooltip: 'Добавить',
                          icon: const Icon(Icons.add_circle_outline_rounded, color: Color(0xFF3390EC)),
                          onPressed: () => setDialog(() {
                            selected[u.id] = u;
                            results.removeWhere((x) => x.id == u.id);
                          }),
                        ),
                      )).toList(),
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: creating ? null : () => Navigator.pop(ctx), child: const Text('Отмена')),
            FilledButton(
              onPressed: creating || title.text.trim().isEmpty ? null : () async {
                setDialog(() => creating = true);
                try {
                  final createdId = await controller.createChat(
                    kind: kind,
                    title: title.text.trim(),
                    description: description.text.trim(),
                    members: selected.keys.toList(),
                    isPublic: kind == ChatKind.channel && isPublic,
                    publicUsername: kind == ChatKind.channel && isPublic ? username.text.trim() : null,
                  );
                  if (dialogContext.mounted) Navigator.pop(dialogContext);
                  close();
                  final createdChat = controller.chats[createdId];
                  if (createdChat != null) openChat(createdChat);
                } catch (e) {
                  if (dialogContext.mounted) {
                    setDialog(() => creating = false);
                    ScaffoldMessenger.of(dialogContext).showSnackBar(SnackBar(content: Text('Не удалось создать: $e')));
                  }
                }
              },
              child: creating ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Создать'),
            ),
          ],
        ),
      ),
    );
    title.dispose();
    description.dispose();
    search.dispose();
    username.dispose();
  }
}

class MenuRow extends StatelessWidget {
  const MenuRow({super.key, required this.icon, required this.title, required this.onTap});
  final IconData icon; final String title; final VoidCallback onTap;
  @override Widget build(BuildContext context) => ListTile(dense: true, leading: Icon(icon, color: const Color(0xFF8FA3B8)), title: Text(title, style: const TextStyle(fontSize: 13)), onTap: onTap);
}

class ProfileDialog extends StatelessWidget {
  const ProfileDialog({super.key, required this.user, required this.signOut});
  final MsUser user; final Future<void> Function() signOut;
  @override Widget build(BuildContext context) => AlertDialog(contentPadding: EdgeInsets.zero, content: SizedBox(width: 390, child: Column(mainAxisSize: MainAxisSize.min, children: [
    Container(width: double.infinity, padding: const EdgeInsets.all(24), decoration: const BoxDecoration(gradient: LinearGradient(colors: [Color(0xFF225B91), Color(0xFF9B5B62)]), borderRadius: BorderRadius.vertical(top: Radius.circular(28))), child: Column(children: [
      UserAvatar(user: user, size: 86), const SizedBox(height: 12), mobile_ui.NameLine(name: user.name, verified: user.verified, emoji: user.emojiStatus, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)), Text('@${user.username}', style: const TextStyle(color: Color(0xFFD8E5F0))), if (user.bio.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 10), child: Text(user.bio, textAlign: TextAlign.center)),
    ])),
    ListTile(leading: const Icon(Icons.logout_rounded), title: const Text('Выйти из аккаунта'), onTap: () async { Navigator.pop(context); await signOut(); }),
  ])));
}

class UserAvatar extends StatelessWidget {
  const UserAvatar({super.key, required this.user, required this.size});
  final MsUser? user; final double size;
  @override Widget build(BuildContext context) {
    final u = user;
    return mobile_ui.MsAvatar.user(u, size: size, showFrame: true, showOnline: true);
  }
}
class ChatAvatar extends StatelessWidget {
  const ChatAvatar({super.key, required this.chat, required this.peer, required this.size});
  final MsChat chat; final MsUser? peer; final double size;
  @override Widget build(BuildContext context) {
    final image = chat.kind == ChatKind.direct ? peer?.avatarUrl : chat.avatarUrl;
    final color = chat.kind == ChatKind.direct ? peer?.avatarColor : chat.avatarColor;
    final title = chat.kind == ChatKind.direct ? peer?.name : chat.title;
    return CircleAvatar(radius: size / 2, backgroundColor: hexColor(color ?? '#3390EC'), backgroundImage: image == null ? null : NetworkImage(image), child: image == null ? Text((title?.isNotEmpty == true ? title![0] : 'R').toUpperCase(), style: TextStyle(fontWeight: FontWeight.w800, fontSize: size * .32)) : null);
  }
}
Color hexColor(String v) { try { return Color(int.parse(v.replaceFirst('#', ''), radix: 16) | 0xFF000000); } catch (_) { return const Color(0xFF3390EC); } }
String time(DateTime d) { final n = DateTime.now(); if (d.year == n.year && d.month == n.month && d.day == n.day) return '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}'; return '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}'; }
