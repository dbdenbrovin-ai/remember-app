// Точка входа REMsg: тема, маршруты, баннеры уведомлений, первый запуск.
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../screens/home.dart' show HomeShell;
import '../theme.dart' show buildTheme;
import '../widgets/common.dart' show themeMode;
import 'controller.dart';
import 'models.dart';
import 'settings.dart';
import 'theme.dart';
import 'ui/chat_screen.dart';
import 'ui/common.dart';
import 'ui/onboarding.dart';
import 'ui/shell.dart';

export 'ui/common.dart' show MsScope, installMessengerErrorWidget;

/// Корневой навигатор приложения (для перехода в чат из уведомления/баннера).
final rootNavigatorKey = GlobalKey<NavigatorState>();

/// Применяет тему мессенджера (своя светлая/тёмная, акцент) к любому экрану REMsg.
class MsThemed extends StatelessWidget {
  const MsThemed({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([MsSettings.instance, themeMode]),
    builder: (context, _) {
      final mode = MsSettings.instance.resolveMode(themeMode.value);
      final dark = switch (mode) {
        ThemeMode.dark => true,
        ThemeMode.light => false,
        ThemeMode.system => MediaQuery.platformBrightnessOf(context) == Brightness.dark,
      };
      final base = buildTheme(dark ? Brightness.dark : Brightness.light);
      final s = MsSettings.instance;
      return Theme(
        data: messengerTheme(base.copyWith(platform: Theme.of(context).platform), MsPalette.forDark(dark)),
        child: MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: s.reduceMotion || MediaQuery.of(context).disableAnimations),
          child: child,
        ),
      );
    },
  );
}

Route<T> msRoute<T>(Widget page) => MaterialPageRoute<T>(builder: (_) => MsThemed(child: page));

/// Открыть мессенджер из Remember!.
Future<void> openMessenger(BuildContext context) => Navigator.of(context).push(msRoute(const MessengerEntry()));

/// Вернуться из мессенджера в Remember!: закрыть все экраны REMsg до главного экрана
/// приложения, а если мессенджер открыт корнем (например, из уведомления) — заменить его главным.
void leaveMessenger(BuildContext context) {
  final nav = Navigator.of(context);
  if (nav.canPop()) {
    nav.popUntil((r) => r.isFirst);
  } else {
    nav.pushReplacement(MaterialPageRoute<void>(builder: (_) => const HomeShell()));
  }
}

Future<void> openChatFromAnywhere(String chatId) async {
  final nav = rootNavigatorKey.currentState;
  if (nav == null || !MsController.hasInstance) return;
  final ms = MsController.instance;
  if (ms.status != MsStatus.ready) await ms.start();
  if (!ms.chats.containsKey(chatId)) await ms.refreshChats();
  if (!ms.chats.containsKey(chatId)) return;
  nav.push(msRoute(ChatScreen(chatId: chatId)));
}

class MessengerEntry extends StatefulWidget {
  const MessengerEntry({super.key});
  @override
  State<MessengerEntry> createState() => _MessengerEntryState();
}

class _MessengerEntryState extends State<MessengerEntry> {
  @override
  void initState() {
    super.initState();
    final ms = context.msRead;
    if (ms.status == MsStatus.idle || ms.status == MsStatus.error) unawaited(ms.start());
  }

  @override
  Widget build(BuildContext context) {
    final ms = context.ms;
    final p = context.pal;
    final Widget body = switch (ms.status) {
      MsStatus.ready => const MessengerShell(),
      MsStatus.needsOnboarding => const OnboardingScreen(),
      MsStatus.needsMigration => _Notice(
        icon: Icons.storage_rounded,
        title: tr('Нужно обновить базу данных', 'Database update required'),
        text: tr(
          'Новый мессенджер REMsg 2.0 ждёт обновления сервера. Выполните файл supabase/migrations/20261203120000_remsg_v2_telegram.sql в Supabase → SQL Editor и откройте мессенджер снова.',
          'REMsg 2.0 needs a server update. Run supabase/migrations/20261203120000_remsg_v2_telegram.sql in Supabase → SQL Editor and reopen the messenger.',
        ),
        action: tr('Проверить снова', 'Check again'),
        onAction: () => ms.start(),
      ),
      MsStatus.error => _Notice(
        icon: Icons.cloud_off_rounded,
        title: tr('Не удалось подключиться', 'Could not connect'),
        text: tr('Проверьте интернет и попробуйте ещё раз.', 'Check your connection and try again.'),
        action: tr('Повторить', 'Retry'),
        onAction: () => ms.start(),
      ),
      _ => Scaffold(
        body: Center(child: CircularProgressIndicator(color: p.accent)),
      ),
    };
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 350),
      child: KeyedSubtree(key: ValueKey(ms.status), child: body),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.icon, required this.title, required this.text, required this.action, required this.onAction});
  final IconData icon;
  final String title, text, action;
  final VoidCallback onAction;
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Scaffold(
      appBar: AppBar(leading: const BackToRemember(), leadingWidth: BackToRemember.width, title: const Text('REMsg')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 92,
                height: 92,
                decoration: BoxDecoration(color: p.accent.withValues(alpha: .12), shape: BoxShape.circle),
                child: Icon(icon, size: 44, color: p.accent),
              ),
              const SizedBox(height: 20),
              Text(
                title,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800, color: p.ink),
              ),
              const SizedBox(height: 10),
              Text(
                text,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 15, height: 1.4, color: p.muted),
              ),
              const SizedBox(height: 22),
              FilledButton(
                onPressed: onAction,
                style: FilledButton.styleFrom(backgroundColor: p.accent, minimumSize: const Size(200, 48)),
                child: Text(action),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Баннер нового сообщения поверх приложения (как всплывашка Telegram).
class MsBannerHost extends StatefulWidget {
  const MsBannerHost({super.key, required this.child});
  final Widget child;
  @override
  State<MsBannerHost> createState() => _MsBannerHostState();
}

class _MsBannerHostState extends State<MsBannerHost> with SingleTickerProviderStateMixin {
  StreamSubscription<MsBannerEvent>? _sub;
  MsBannerEvent? _event;
  Timer? _hide;
  late final _anim = AnimationController(vsync: this, duration: const Duration(milliseconds: 320));
  double _drag = 0;

  @override
  void initState() {
    super.initState();
    if (MsController.hasInstance) _sub = MsController.instance.banners.listen(_show);
  }

  void _show(MsBannerEvent e) {
    setState(() {
      _event = e;
      _drag = 0;
    });
    _anim.forward(from: 0);
    _hide?.cancel();
    _hide = Timer(const Duration(seconds: 4), _dismiss);
  }

  void _dismiss() {
    if (!mounted) return;
    _anim.reverse();
  }

  @override
  void dispose() {
    _sub?.cancel();
    _hide?.cancel();
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final e = _event;
    return Stack(
      children: [
        widget.child,
        if (e != null)
          Positioned(
            left: 8,
            right: 8,
            top: 0,
            child: SafeArea(
              bottom: false,
              child: AnimatedBuilder(
                animation: _anim,
                builder: (context, child) {
                  final t = Curves.easeOutBack.transform(_anim.value.clamp(0, 1));
                  return Transform.translate(
                    offset: Offset(0, -120 * (1 - t) + _drag),
                    child: Opacity(opacity: _anim.value.clamp(0, 1), child: child),
                  );
                },
                child: MsThemed(
                  child: Builder(
                    builder: (context) => _BannerCard(
                      event: e,
                      onTap: () {
                        _dismiss();
                        openChatFromAnywhere(e.chat.id);
                      },
                      onDrag: (dy) => setState(() => _drag = (_drag + dy).clamp(-120, 0)),
                      onDragEnd: () {
                        if (_drag < -30) {
                          _dismiss();
                        } else {
                          setState(() => _drag = 0);
                        }
                      },
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _BannerCard extends StatelessWidget {
  const _BannerCard({required this.event, required this.onTap, required this.onDrag, required this.onDragEnd});
  final MsBannerEvent event;
  final VoidCallback onTap, onDragEnd;
  final ValueChanged<double> onDrag;
  @override
  Widget build(BuildContext context) {
    final p = MsPalette.of(context);
    final ms = MsController.instance;
    final c = event.chat;
    final title = ms.titleOf(c);
    final sender = event.sender;
    return GestureDetector(
      onTap: onTap,
      onVerticalDragUpdate: (d) => onDrag(d.delta.dy),
      onVerticalDragEnd: (_) => onDragEnd(),
      child: Container(
        decoration: BoxDecoration(
          color: p.dark ? const Color(0xF2202B38) : const Color(0xF7FFFFFF),
          borderRadius: BorderRadius.circular(18),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: p.dark ? .35 : .14),
              blurRadius: 24,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Material(
          type: MaterialType.transparency,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 14, 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                MsScope(controller: ms, child: ChatAvatar(c, size: 42, showOnline: false)),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: NameLine(
                              name: title,
                              verified: c.kind == ChatKind.direct && (sender?.verified ?? false),
                              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: p.ink),
                            ),
                          ),
                          Text(tr('сейчас', 'now'), style: TextStyle(fontSize: 12, color: p.muted)),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text.rich(
                        TextSpan(
                          children: [
                            if (c.kind == ChatKind.group && sender != null)
                              TextSpan(
                                text: '${sender.name}: ',
                                style: TextStyle(fontWeight: FontWeight.w700, color: p.accent),
                              ),
                            TextSpan(text: event.text),
                          ],
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 14.5, color: p.ink.withValues(alpha: .85), height: 1.25),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
