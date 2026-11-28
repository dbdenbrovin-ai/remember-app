import 'dart:async';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:package_info_plus/package_info_plus.dart';
import '../avatar_picker.dart';
import '../config.dart';
import '../models.dart';
import '../notifications.dart';
import '../theme.dart';
import '../updater.dart';
import '../widgets/common.dart';
import 'home.dart';
import 'notifications_tab.dart';
import 'sheets.dart';
import 'welcome.dart';

class ProfileTab extends StatelessWidget {
  const ProfileTab({super.key});
  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final me = s.me;
    Widget row(IconData i, Color c, String t, VoidCallback onTap, {String? trailing}) => InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            child: Row(children: [
              SmartIcon(i, c, size: 38),
              const SizedBox(width: 14),
              Expanded(child: Text(t, style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: context.ink))),
              if (trailing != null) Text(trailing, style: TextStyle(color: context.muted, fontWeight: FontWeight.w600)),
              Icon(Icons.chevron_right_rounded, color: context.muted),
            ]),
          ),
        );
    return SafeArea(
      bottom: false,
      child: ListView(padding: EdgeInsets.fromLTRB(18, 12, 18, MediaQuery.paddingOf(context).bottom + 24), children: [
        Text('Профиль', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: context.ink)),
        const SizedBox(height: 18),
        Center(
          child: GestureDetector(
            onTap: () => showAvatarMenu(context,
                onEditPreset: () => Navigator.of(context).push(softRoute(const EditProfileScreen()))),
            child: Stack(clipBehavior: Clip.none, children: [
              Avatar(me, size: 104),
              Positioned(
                right: 0,
                bottom: 2,
                child: Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(gradient: RC.gradient, shape: BoxShape.circle,
                      border: Border.all(color: context.card, width: 3)),
                  child: const Icon(Icons.photo_camera_rounded, color: Colors.white, size: 16),
                ),
              ),
            ]),
          ),
        ),
        const SizedBox(height: 12),
        Center(child: UserName(me, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: context.ink))),
        Center(child: Text(s.email, style: TextStyle(color: context.muted, fontWeight: FontWeight.w600))),
        if (me != null)
          Center(
            child: Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: BoxDecoration(color: RC.primary.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(12)),
                child: Text('@${me.nickname}', style: const TextStyle(color: RC.primary, fontWeight: FontWeight.w800)),
              ),
            ),
          ),
        const SizedBox(height: 20),
        Row(children: [
          Expanded(
            child: _StatCard(
              icon: Icons.people_alt_rounded,
              color: RC.primary,
              title: 'Мои друзья',
              value: '${s.friends.length}',
              onTap: () => Navigator.of(context).push(softRoute(const FriendsScreen())),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _StatCard(
              icon: Icons.mail_rounded,
              color: const Color(0xFFF06C9B),
              title: 'Приглашения',
              value: '${s.incoming.length}',
              badge: s.incoming.isNotEmpty,
              onTap: () => Navigator.of(context).push(softRoute(const InvitesScreen())),
            ),
          ),
        ]),
        const SizedBox(height: 16),
        SoftCard(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(children: [
            row(Icons.settings_rounded, const Color(0xFF7A84A8), 'Настройки',
                () => Navigator.of(context).push(softRoute(const EditProfileScreen()))),
            row(Icons.notifications_rounded, const Color(0xFFF2A33A), 'Уведомления',
                () => Navigator.of(context).push(softRoute(const NotifySettingsScreen()))),
            row(Icons.palette_rounded, const Color(0xFF9B6CF0), 'Оформление', () => showAppearance(context),
                trailing: switch (themeMode.value) { ThemeMode.light => 'Светлая', ThemeMode.dark => 'Тёмная', _ => 'Как в системе' }),
            row(Icons.info_rounded, const Color(0xFF3EBFA6), 'О приложении', () => showAbout(context)),
          ]),
        ),
        const SizedBox(height: 16),
        SoftCard(
          onTap: () async {
            final ok = await confirm(context, 'Выйти из аккаунта?', 'Ваши списки сохранятся на сервере.', 'Выйти');
            if (ok && !s.demo) await Supabase.instance.client.auth.signOut();
          },
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(Icons.logout_rounded, color: RC.danger),
            SizedBox(width: 8),
            Text('Выйти', style: TextStyle(color: RC.danger, fontWeight: FontWeight.w800, fontSize: 16)),
          ]),
        ),
      ]),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({required this.icon, required this.color, required this.title, required this.value, required this.onTap, this.badge = false});
  final IconData icon;
  final Color color;
  final String title, value;
  final VoidCallback onTap;
  final bool badge;
  @override
  Widget build(BuildContext context) => SoftCard(
        onTap: onTap,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            SmartIcon(icon, color, size: 40),
            const Spacer(),
            if (badge) Container(width: 10, height: 10, decoration: const BoxDecoration(color: Color(0xFFFF5A6E), shape: BoxShape.circle)),
          ]),
          const SizedBox(height: 12),
          Text(value, style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: context.ink)),
          Text(title, style: TextStyle(color: context.muted, fontWeight: FontWeight.w700)),
        ]),
      );
}

void showAppearance(BuildContext context) => showModalBottomSheet(
      context: context,
      builder: (c) => ValueListenableBuilder(
        valueListenable: themeMode,
        builder: (c, mode, _) {
          Widget o(ThemeMode m, IconData i, String t) => ListTile(
                leading: Icon(i, color: RC.primary),
                title: Text(t, style: const TextStyle(fontWeight: FontWeight.w700)),
                trailing: mode == m ? const Icon(Icons.check_circle_rounded, color: RC.primary) : null,
                onTap: () => saveThemeMode(m),
              );
          return SafeArea(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              sheetHandle(c),
              Text('Оформление', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: c.ink)),
              const SizedBox(height: 6),
              o(ThemeMode.system, Icons.brightness_auto_rounded, 'Как в системе'),
              o(ThemeMode.light, Icons.light_mode_rounded, 'Светлая'),
              o(ThemeMode.dark, Icons.dark_mode_rounded, 'Тёмная'),
              const SizedBox(height: 10),
            ]),
          );
        },
      ),
    );

void showAbout(BuildContext context) => showDialog(
      context: context,
      builder: (c) => const _AboutDialog(),
    );

class _AboutDialog extends StatefulWidget {
  const _AboutDialog();
  @override
  State<_AboutDialog> createState() => _AboutDialogState();
}

class _AboutDialogState extends State<_AboutDialog> {
  PackageInfo? _pi;
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    Updater.info().then((v) {
      if (mounted) setState(() => _pi = v);
    }).catchError((_) {});
  }

  @override
  Widget build(BuildContext context) {
    final c = context;
    final s = context.store;
    final ver = _pi == null ? '…' : '${_pi!.version} (сборка ${_pi!.buildNumber})';
    return AlertDialog(
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        const AppLogo(size: 80),
        const SizedBox(height: 14),
        Text(AppConfig.appName, style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: c.ink)),
        Text('Версия $ver', style: TextStyle(color: c.muted, fontWeight: FontWeight.w600)),
        const SizedBox(height: 10),
        Text(AppConfig.tagline, textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w700, color: c.ink)),
        const SizedBox(height: 6),
        Text('Общие списки, друзья и синхронизация в реальном времени. Работает и без интернета.',
            textAlign: TextAlign.center, style: TextStyle(color: c.muted)),
        const SizedBox(height: 12),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(
              (s.demo ? s.forceServerDown : s.serverDown)
                  ? Icons.dns_rounded
                  : (s.online && !s.forceOffline ? Icons.cloud_done_rounded : Icons.cloud_off_rounded),
              size: 16,
              color: RC.primary),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              (s.demo ? s.forceServerDown : s.serverDown)
                  ? 'Нет подключения к серверу · не отправлено: ${s.pendingCount}'
                  : s.online && !s.forceOffline
                      ? (s.pendingCount == 0 ? 'Всё синхронизировано' : 'Отправляем изменения: ${s.pendingCount}')
                      : 'Офлайн · не отправлено: ${s.pendingCount}',
              style: TextStyle(color: c.muted, fontWeight: FontWeight.w700, fontSize: 13),
            ),
          ),
        ]),
        if (Updater.supported) ...[
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: GradientButton(
              label: 'Проверить обновления',
              icon: Icons.system_update_rounded,
              loading: _checking,
              onPressed: _checking
                  ? null
                  : () async {
                      setState(() => _checking = true);
                      await Updater.check(context, force: true);
                      if (mounted) setState(() => _checking = false);
                    },
            ),
          ),
        ],
      ]),
      actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('Закрыть'))],
    );
  }
}

// ======================================================================
class FriendsScreen extends StatefulWidget {
  const FriendsScreen({super.key});
  @override
  State<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends State<FriendsScreen> {
  final _nick = TextEditingController();
  bool busy = false;
  List<Profile> _found = [];
  Timer? _deb;

  void _onType(String v) {
    _deb?.cancel();
    _deb = Timer(const Duration(milliseconds: 350), () async {
      final r = await context.storeRead.searchPeople(v);
      if (mounted && _nick.text == v) setState(() => _found = r);
    });
  }

  @override
  void dispose() {
    _deb?.cancel();
    _nick.dispose();
    super.dispose();
  }

  Future<void> _send([String? nick]) async {
    final n = nick ?? _nick.text;
    if (n.trim().isEmpty) return;
    setState(() => busy = true);
    final r = await context.storeRead.sendFriendRequest(n);
    if (!mounted) return;
    setState(() => busy = false);
    if (!r.startsWith('Ошибка') && !r.contains('не найден') && !r.contains('Нельзя')) {
      _nick.clear();
      _found = [];
    }
    context.toast(r);
  }

  Future<void> _copyInviteCode() async {
    final code = context.store.friendCode;
    if (code == null) {
      context.toast('Код ещё загружается — попробуйте чуть позже');
      return;
    }
    await Clipboard.setData(ClipboardData(text: 'Привет! приглашаю тебя вместе пользоватся Remember!\nмой код друга: $code'));
    if (mounted) context.toast('Приглашение с кодом скопировано');
  }

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    return _SubPage(
      title: 'Мои друзья',
      children: [
        SoftCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const SmartIcon(Icons.group_add_rounded, RC.primary),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Ваш код друга', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: context.ink)),
                Text('Поделитесь им, чтобы вас нашли в Remember!', style: TextStyle(color: context.muted, fontSize: 13, fontWeight: FontWeight.w600)),
              ])),
            ]),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(child: Container(
                padding: const EdgeInsets.symmetric(vertical: 12),
                decoration: BoxDecoration(color: RC.primary.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(16)),
                child: Center(child: Text(context.store.friendCode ?? '·····', style: const TextStyle(fontSize: 26, letterSpacing: 7, fontWeight: FontWeight.w800, color: RC.primary))),
              )),
              const SizedBox(width: 10),
              FilledButton.tonalIcon(onPressed: context.store.friendCode == null ? null : _copyInviteCode,
                icon: const Icon(Icons.share_rounded), label: const Text('Поделиться')),
            ]),
          ]),
        ),
        const SizedBox(height: 12),
        SoftCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Добавить друга', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: context.ink)),
            const SizedBox(height: 4),
            Text('Введите никнейм или пятизначный код друга. Когда друг примет заявку, вы сможете вести общие списки.',
                style: TextStyle(color: context.muted, fontSize: 13, fontWeight: FontWeight.w600)),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: TextField(
                  controller: _nick,
                  autocorrect: false,
                  onChanged: _onType,
                  onSubmitted: (_) => _send(),
                  decoration: const InputDecoration(hintText: 'никнейм или код из 5 цифр', prefixIcon: Icon(Icons.alternate_email_rounded)),
                ),
              ),
              const SizedBox(width: 10),
              SizedBox(
                height: 54,
                child: FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: RC.primary,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
                  onPressed: busy ? null : () => _send(),
                  child: busy
                      ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Icon(Icons.send_rounded),
                ),
              ),
            ]),
          ]),
        ),
        if (_found.isNotEmpty) ...[
          const SizedBox(height: 12),
          _hdr(context, 'Найдено по нику'),
          SoftCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(children: [
              for (final p in _found)
                ListTile(
                  leading: Avatar(p, size: 42, zoomable: true),
                  title: UserName(p, style: const TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: Text('@${p.nickname}'),
                  trailing: s.friends.any((f) => f.id == p.id)
                      ? Text('В друзьях', style: TextStyle(color: context.muted, fontWeight: FontWeight.w700))
                      : s.outgoing.any((r) => r.to.id == p.id)
                          ? Text('Заявка отправлена', style: TextStyle(color: context.muted, fontWeight: FontWeight.w700))
                          : FilledButton.tonal(onPressed: busy ? null : () => _send(p.nickname), child: const Text('Добавить')),
                ),
            ]),
          ),
        ],
        const SizedBox(height: 16),
        if (s.incoming.isNotEmpty) ...[
          _hdr(context, 'Входящие заявки'),
          for (final r in s.incoming) RequestCard(r: r),
        ],
        if (s.outgoing.isNotEmpty) ...[
          _hdr(context, 'Ждут ответа'),
          SoftCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(children: [
              for (final r in s.outgoing)
                ListTile(
                  leading: Avatar(r.to, size: 40, zoomable: true),
                  title: UserName(r.to, style: const TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: Text('@${r.to.nickname}'),
                  trailing: TextButton(onPressed: () => s.cancelRequest(r), child: const Text('Отменить')),
                ),
            ]),
          ),
          const SizedBox(height: 16),
        ],
        _hdr(context, 'Друзья · ${s.friends.length}'),
        if (s.friends.isEmpty)
          Padding(
            padding: const EdgeInsets.all(20),
            child: Center(
                child: Text('Пока никого — пригласите друга по нику 👆',
                    style: TextStyle(color: context.muted, fontWeight: FontWeight.w600))),
          )
        else
          SoftCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(children: [
              for (final f in s.friends)
                ListTile(
                  leading: Avatar(f, size: 42, zoomable: true),
                  title: UserName(f, style: const TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: Text('@${f.nickname}'),
                  trailing: PopupMenuButton<String>(
                    icon: Icon(Icons.more_horiz_rounded, color: context.muted),
                    onSelected: (v) async {
                      final ok = await confirm(context, 'Удалить ${f.displayName} из друзей?',
                          'Общие списки останутся, но новые приглашения будут недоступны.', 'Удалить');
                      if (ok) s.removeFriend(f);
                    },
                    itemBuilder: (_) => [const PopupMenuItem(value: 'rm', child: Text('Удалить из друзей'))],
                  ),
                ),
            ]),
          ),
      ],
    );
  }
}

Widget _hdr(BuildContext c, String t) => Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(t, style: TextStyle(fontWeight: FontWeight.w800, color: c.muted)),
    );

class InvitesScreen extends StatelessWidget {
  const InvitesScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final s = context.store;
    return _SubPage(title: 'Приглашения', children: [
      if (s.incoming.isEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 80),
          child: Column(children: [
            const Text('💌', style: TextStyle(fontSize: 56)),
            const SizedBox(height: 10),
            Text('Новых приглашений нет', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17, color: context.ink)),
          ]),
        ),
      for (final r in s.incoming) RequestCard(r: r),
    ]);
  }
}

class _SubPage extends StatelessWidget {
  const _SubPage({required this.title, required this.children});
  final String title;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Scaffold(
        body: GradientScaffoldBody(
          child: SafeArea(
            child: Column(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 4, 6, 0),
                child: Row(children: [
                  IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.arrow_back_rounded)),
                  Text(title, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: context.ink)),
                ]),
              ),
              Expanded(child: ListView(padding: const EdgeInsets.fromLTRB(18, 10, 18, 30), children: children)),
            ]),
          ),
        ),
      );
}

// ======================================================================
class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});
  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  late final me = context.storeRead.me;
  late final _name = TextEditingController(text: me?.displayName ?? '');
  late final _nick = TextEditingController(text: me?.nickname ?? '');
  late String color = me?.avatarColor ?? '#5B6CF0';
  late String emoji = me?.avatarEmoji ?? '';
  bool busy = false;

  static const emojis = ['', '🦊', '🐱', '🐼', '🐨', '🦁', '🐸', '🐧', '🦄', '🐙', '🌸', '⭐', '🔥', '🎧', '🚀', '😎', '🍀', '🍩'];

  Future<void> _save() async {
    setState(() => busy = true);
    final err = await context.storeRead.updateProfile(
      displayName: _name.text.trim(),
      nickname: _nick.text.trim() == me?.nickname ? null : _nick.text.trim(),
      color: color,
      emoji: emoji,
    );
    if (!mounted) return;
    setState(() => busy = false);
    if (err != null) {
      context.toast(err);
    } else {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cur = context.store.me;
    final preview = Profile(id: 'x', nickname: _nick.text, displayName: _name.text.isEmpty ? '?' : _name.text,
        avatarColor: color, avatarEmoji: emoji.isEmpty ? null : emoji, avatarUrl: cur?.avatarUrl, verified: cur?.verified ?? false);
    return _SubPage(title: 'Настройки профиля', children: [
      Center(
        child: GestureDetector(
          onTap: () => showAvatarMenu(context),
          child: Stack(clipBehavior: Clip.none, children: [
            Avatar(preview, size: 104),
            Positioned(
              right: 0,
              bottom: 2,
              child: Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(gradient: RC.gradient, shape: BoxShape.circle, border: Border.all(color: context.card, width: 3)),
                child: const Icon(Icons.photo_camera_rounded, color: Colors.white, size: 16),
              ),
            ),
          ]),
        ),
      ),
      if (preview.avatarUrl != null)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Center(
              child: Text('Цвет и значок видны, если удалить фото',
                  style: TextStyle(color: context.muted, fontSize: 12.5, fontWeight: FontWeight.w600))),
        ),
      const SizedBox(height: 18),
      _hdr(context, 'Имя'),
      TextField(controller: _name, onChanged: (_) => setState(() {}), decoration: const InputDecoration(hintText: 'Ваше имя')),
      const SizedBox(height: 14),
      _hdr(context, 'Никнейм'),
      TextField(controller: _nick, decoration: const InputDecoration(prefixIcon: Icon(Icons.alternate_email_rounded))),
      const SizedBox(height: 18),
      _hdr(context, 'Цвет аватара'),
      Wrap(spacing: 10, runSpacing: 10, children: [
        for (final h in RC.listColors)
          GestureDetector(
            onTap: () => setState(() => color = h),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: 40,
              height: 40,
              decoration: BoxDecoration(color: hexColor(h), shape: BoxShape.circle,
                  border: Border.all(color: h == color ? context.ink : Colors.transparent, width: 3)),
            ),
          ),
      ]),
      const SizedBox(height: 18),
      _hdr(context, 'Значок вместо инициалов'),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final e in emojis)
          GestureDetector(
            onTap: () => setState(() => emoji = e),
            child: Container(
              width: 46,
              height: 46,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: e == emoji ? RC.primary.withValues(alpha: 0.15) : context.card,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: e == emoji ? RC.primary : context.line),
              ),
              child: e.isEmpty
                  ? Text('Аа', style: TextStyle(fontWeight: FontWeight.w800, color: context.muted))
                  : Text(e, style: const TextStyle(fontSize: 24)),
            ),
          ),
      ]),
      const SizedBox(height: 26),
      GradientButton(label: 'Сохранить', loading: busy, onPressed: _save),
    ]);
  }
}

class NotifySettingsScreen extends StatefulWidget {
  const NotifySettingsScreen({super.key});
  @override
  State<NotifySettingsScreen> createState() => _NotifySettingsScreenState();
}

class _NotifySettingsScreenState extends State<NotifySettingsScreen> {
  @override
  Widget build(BuildContext context) {
    return _SubPage(title: 'Уведомления', children: [
      SoftCard(
        child: Row(children: [
          const SmartIcon(Icons.alarm_rounded, Color(0xFFF2A33A)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Напоминания о задачах', style: TextStyle(fontWeight: FontWeight.w800, color: context.ink)),
              Text('Уведомление в указанное время', style: TextStyle(color: context.muted, fontSize: 12.5)),
            ]),
          ),
          Switch(
            value: Reminders.instance.enabled,
            onChanged: (v) async {
              await Reminders.instance.setEnabled(v);
              if (v) {
                await Reminders.instance.requestPermission();
                if (context.mounted) context.storeRead.refresh();
              }
              setState(() {});
            },
          ),
        ]),
      ),
      const SizedBox(height: 12),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Text('Напоминания приходят по задачам, которые созданы вами или назначены вам.',
            style: TextStyle(color: context.muted, fontWeight: FontWeight.w600)),
      ),
    ]);
  }
}
