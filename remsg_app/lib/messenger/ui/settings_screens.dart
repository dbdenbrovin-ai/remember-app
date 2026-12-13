// Настройки REMsg: аккаунт, уведомления, конфиденциальность, чаты, папки, продвинутые, батарея, язык.
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../config.dart';
import '../../models.dart' show newId;
import '../../theme.dart' show hexColor;
import '../messenger.dart' show msRoute;
import '../models.dart';
import '../settings.dart';
import '../theme.dart';
import 'common.dart';
import 'contact_sheet.dart' show showStatusEmojiPicker;
import 'media.dart';
import 'security_screens.dart';
import 'profile.dart';
import 'chat_list.dart' show ArchiveScreen;
import 'shell.dart' show ContactsTab;

class SettingsTab extends StatelessWidget {
  const SettingsTab({super.key});

  static const _blue = Color(0xFF007AFF);
  static const _indigo = Color(0xFF5856D6);
  static const _purple = Color(0xFFAF52DE);
  static const _sky = Color(0xFF32ADE6);
  static const _red = Color(0xFFFF3B30);
  static const _grey = Color(0xFF8E8E93);
  static const _green = Color(0xFF34C759);
  static const _cyan = Color(0xFF30B0C7);
  static const _orange = Color(0xFFFF9500);

  /// Все пункты настроек — для поиска.
  static List<(IconData, Color, String, Widget Function())> entries() => [
        (Icons.notifications_rounded, _red, tr('Уведомления и звуки', 'Notifications and Sounds'), () => const NotificationsScreen()),
        (Icons.lock_rounded, _grey, tr('Конфиденциальность', 'Privacy and Security'), () => const PrivacyScreen()),
        (Icons.storage_rounded, _green, tr('Данные и память', 'Data and Storage'), () => const AdvancedScreen()),
        (Icons.palette_rounded, _cyan, tr('Оформление', 'Appearance'), () => const ChatSettingsScreen()),
        (Icons.wallpaper_rounded, _cyan, tr('Обои для чатов', 'Chat wallpaper'), () => const WallpaperScreen()),
        (Icons.folder_rounded, _sky, tr('Папки чатов', 'Chat Folders'), () => const FoldersScreen()),
        (Icons.language_rounded, const Color(0xFF8C64D8), tr('Язык и перевод', 'Language and Translation'), () => const LanguageScreen()),
        (Icons.headset_mic_rounded, const Color(0xFF21A5A8), tr('Звук и камера', 'Speakers and Camera'), () => const SpeakersScreen()),
        (Icons.battery_charging_full_rounded, _orange, tr('Батарея и анимация', 'Battery and Animations'), () => const BatteryScreen()),
        (Icons.person_rounded, _red, tr('Мой аккаунт', 'My Account'), () => const ProfileEditScreen()),
        (Icons.help_rounded, _orange, tr('Возможности REMsg', 'REMsg Features'), () => const FeaturesScreen()),
        (Icons.emoji_emotions_rounded, _orange, tr('Стикеры и эмодзи', 'Stickers and Emoji'), () => const StickerSettingsScreen()),
        (Icons.quiz_rounded, _grey, tr('Контрольный вопрос', 'Security question'), () => const SecurityQuestionScreen()),
        (Icons.devices_rounded, _blue, tr('Активные сеансы', 'Active sessions'), () => const SessionsScreen()),
      ];

  @override
  Widget build(BuildContext context) {
    final ms = context.ms;
    final p = context.pal;
    final me = ms.me;
    void go(Widget w) => Navigator.of(context).push(msRoute(w));
    final accent = me == null ? p.accent : hexColor(me.accent);
    return ListenableBuilder(
      listenable: MsSettings.instance,
      builder: (context, _) => Scaffold(
        backgroundColor: p.groupedBg,
        body: ListView(
          padding: EdgeInsets.only(bottom: LiquidNavBar.reserve(context)),
          children: [
            if (me != null)
              _ProfileHero(me: me, onEdit: () => go(const ProfileEditScreen()), onOpen: () => go(UserProfileScreen(userId: me.id)), onSearch: () => _search(context))
            else
              SizedBox(height: MediaQuery.paddingOf(context).top + 24),
            if (me != null)
              MsSection(
                children: [
                  _QuickAction(
                    key: const ValueKey('qa-color'),
                    icon: Icons.palette_outlined,
                    title: tr('Изменить цвет профиля', 'Change profile color'),
                    color: accent,
                    onTap: () async {
                      final c = await showProfileColorPicker(context, user: me);
                      if (c == null || !context.mounted) return;
                      try {
                        await context.msRead.updateProfile(me.copyWith(accent: c, avatarColor: me.avatarUrl == null ? c : null));
                      } catch (e) {
                        if (context.mounted) context.msToast(errorText(e));
                      }
                    },
                  ),
                  _QuickAction(key: const ValueKey('qa-status'), icon: Icons.auto_awesome_outlined, title: tr('Изменить эмодзи-статус', 'Change emoji status'), color: accent, onTap: () => showStatusEmojiPicker(context)),
                  _QuickAction(key: const ValueKey('qa-photo'), icon: Icons.add_a_photo_outlined, title: tr('Изменить фото профиля', 'Change profile photo'), color: accent, onTap: () => _changePhoto(context)),
                  _QuickAction(key: const ValueKey('qa-appearance'), icon: Icons.wallpaper_outlined, title: tr('Оформление и обои', 'Appearance and wallpaper'), color: accent, onTap: () => go(const ChatSettingsScreen())),
                ],
              ),
            MsSection(
              children: [
                MsTile(
                  icon: Icons.bookmark_rounded,
                  iconColor: _blue,
                  title: tr('Избранное', 'Saved Messages'),
                  onTap: () async {
                    final id = await ms.openDirect(ms.uid!);
                    if (context.mounted) openChat(context, id);
                  },
                ),
                MsTile(icon: Icons.archive_rounded, iconColor: _indigo, title: tr('Архив', 'Archive'), value: ms.archivedChats.isEmpty ? null : '${ms.archivedChats.length}', onTap: () => go(const ArchiveScreen())),
                MsTile(icon: Icons.people_alt_rounded, iconColor: _purple, title: tr('Контакты', 'Contacts'), onTap: () => go(const ContactsTab(standalone: true))),
                MsTile(icon: Icons.folder_rounded, iconColor: _sky, title: tr('Папки чатов', 'Chat Folders'), value: '${ms.folders.length}', onTap: () => go(const FoldersScreen())),
                MsTile(key: const ValueKey('settings-stickers'), icon: Icons.emoji_emotions_rounded, iconColor: _orange, title: tr('Стикеры и эмодзи', 'Stickers and Emoji'), onTap: () => go(const StickerSettingsScreen())),
              ],
            ),
            MsSection(
              children: [
                MsTile(icon: Icons.notifications_rounded, iconColor: _red, title: tr('Уведомления', 'Notifications'), onTap: () => go(const NotificationsScreen())),
                MsTile(icon: Icons.lock_rounded, iconColor: _grey, title: tr('Конфиденциальность', 'Privacy and Security'), onTap: () => go(const PrivacyScreen())),
                MsTile(icon: Icons.storage_rounded, iconColor: _green, title: tr('Данные и память', 'Data and Storage'), onTap: () => go(const AdvancedScreen())),
                MsTile(
                  key: const ValueKey('settings-appearance'),
                  icon: Icons.palette_rounded,
                  iconColor: _cyan,
                  title: tr('Оформление', 'Appearance'),
                  value: accentName(MsSettings.instance.accent),
                  onTap: () => go(const ChatSettingsScreen()),
                ),
              ],
            ),
            MsSection(
              children: [
                MsTile(
                  icon: Icons.language_rounded,
                  iconColor: const Color(0xFF8C64D8),
                  title: tr('Язык и перевод', 'Language and Translation'),
                  value: MsSettings.instance.language == 'en' ? 'English' : 'Русский',
                  onTap: () => go(const LanguageScreen()),
                ),
                MsTile(icon: Icons.headset_mic_rounded, iconColor: const Color(0xFF21A5A8), title: tr('Звук и камера', 'Speakers and Camera'), onTap: () => go(const SpeakersScreen())),
                MsTile(icon: Icons.battery_charging_full_rounded, iconColor: _orange, title: tr('Батарея и анимация', 'Battery and Animations'), onTap: () => go(const BatteryScreen())),
                MsTile(
                  icon: Icons.person_rounded,
                  iconColor: const Color(0xFFE53935),
                  title: tr('Мой аккаунт', 'My Account'),
                  subtitle: tr('Имя, фото, рамка, цвет, виджеты', 'Name, photo, frame, color, widgets'),
                  onTap: () => go(const ProfileEditScreen()),
                ),
              ],
            ),
            MsSection(
              children: [
                MsTile(icon: Icons.help_rounded, iconColor: _orange, title: tr('Возможности REMsg', 'REMsg Features'), onTap: () => go(const FeaturesScreen())),
                MsTile(key: const ValueKey('settings-about'), icon: Icons.info_rounded, iconColor: _blue, title: tr('О REMsg', 'About REMsg'), value: tr('Версия ${AppConfig.version}', 'Version ${AppConfig.version}'), onTap: () => _about(context)),
              ],
            ),
            MsSection(
              children: [
                MsTile(
                  key: const ValueKey('remsg-sign-out'),
                  icon: Icons.logout_rounded,
                  iconColor: const Color(0xFFFF3B30),
                  title: tr('Выйти из аккаунта', 'Sign out'),
                  onTap: () => confirmSignOut(context),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text('REMsg ${AppConfig.version} · Liquid Glass', textAlign: TextAlign.center, style: TextStyle(color: p.muted, fontSize: 13)),
            ),
          ],
        ),
      ),
    );
  }

  static Future<void> _changePhoto(BuildContext context) async {
    final ms = context.msRead;
    final me = ms.me;
    if (me == null) return;
    final jpeg = await pickAvatar(context);
    if (jpeg == null) return;
    try {
      final url = await ms.uploadImage(jpeg);
      await ms.updateProfile(me.copyWith(avatarUrl: url, source: 'custom'));
      if (context.mounted) context.msToast(tr('Фото профиля обновлено', 'Profile photo updated'), icon: Icons.check_circle_rounded);
    } catch (e) {
      if (context.mounted) context.msToast(errorText(e));
    }
  }

  static void _about(BuildContext context) {
    final p = context.pal;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (s) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            SlideFadeIn(
              child: Container(
                width: 84,
                height: 84,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(24),
                  gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color.lerp(p.accent, Colors.white, .25)!, p.accent]),
                  boxShadow: [BoxShadow(color: p.accent.withValues(alpha: .4), blurRadius: 20, offset: const Offset(0, 8))],
                ),
                child: Icon(Icons.chat_bubble_rounded, color: p.onAccent, size: 40),
              ),
            ),
            const SizedBox(height: 14),
            Text('REMsg', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: p.ink)),
            Text(tr('Версия ${AppConfig.version}', 'Version ${AppConfig.version}'), style: TextStyle(color: p.muted, fontSize: 15)),
            const SizedBox(height: 10),
            Text(AppConfig.tagline, textAlign: TextAlign.center, style: TextStyle(color: p.ink, fontSize: 15)),
            const SizedBox(height: 4),
            Text(tr('Новый дизайн Liquid Glass: стеклянные панели, обои и плавные анимации.', 'New Liquid Glass design: glass bars, wallpapers and smooth animations.'), textAlign: TextAlign.center, style: TextStyle(color: p.muted, fontSize: 13.5)),
          ]),
        ),
      ),
    );
  }

  static void _search(BuildContext context) {
    showModalBottomSheet<void>(context: context, showDragHandle: true, isScrollControlled: true, builder: (_) => const _SettingsSearch());
  }
}

class _SettingsSearch extends StatefulWidget {
  const _SettingsSearch();
  @override
  State<_SettingsSearch> createState() => _SettingsSearchState();
}

class _SettingsSearchState extends State<_SettingsSearch> {
  final _q = TextEditingController();
  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final q = _q.text.trim().toLowerCase();
    final list = SettingsTab.entries().where((e) => q.isEmpty || e.$3.toLowerCase().contains(q)).toList();
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * .7,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
            child: GlassSearchField(controller: _q, hint: tr('Поиск настроек', 'Search settings'), onChanged: (_) => setState(() {})),
          ),
          Expanded(
            child: ListView(children: [
              MsSection(children: [
                for (final e in list)
                  MsTile(
                    icon: e.$1,
                    iconColor: e.$2,
                    title: e.$3,
                    onTap: () {
                      Navigator.pop(context);
                      Navigator.of(context).push(msRoute(e.$4()));
                    },
                  ),
              ]),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// Шапка профиля в настройках: баннер цвета профиля с узором, большой аватар, стеклянные кнопки.
/// Стекло поверх цветного баннера: полупрозрачное белое, белые иконки.
const _bannerGlass = Color(0x33FFFFFF);

class _ProfileHero extends StatelessWidget {
  const _ProfileHero({required this.me, required this.onEdit, required this.onOpen, required this.onSearch});
  final MsUser me;
  final VoidCallback onEdit, onOpen, onSearch;
  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return TweenAnimationBuilder<Color?>(
      tween: ColorTween(end: hexColor(me.accent)),
      duration: const Duration(milliseconds: 450),
      curve: Curves.easeOutCubic,
      builder: (context, col, _) => ProfileCover(
        accent: col ?? hexColor(me.accent),
        style: 'pattern',
        height: top + 268,
        child: Stack(children: [
          Positioned(
            top: top + 6,
            left: 12,
            right: 12,
            child: Row(children: [
              GlassIconButton(
                key: const ValueKey('settings-share'),
                icon: Icons.qr_code_2_rounded,
                tooltip: tr('Поделиться профилем', 'Share profile'),
                color: Colors.white,
                glassFill: _bannerGlass,
                onTap: () {
                  Clipboard.setData(ClipboardData(text: '@${me.username}'));
                  context.msToast(tr('@${me.username} скопирован — отправьте его друзьям', '@${me.username} copied — share it with friends'), icon: Icons.ios_share_rounded);
                },
              ),
              const Spacer(),
              GlassIconButton(key: const ValueKey('settings-search'), icon: Icons.search_rounded, tooltip: tr('Поиск', 'Search'), color: Colors.white, glassFill: _bannerGlass, onTap: onSearch),
              const SizedBox(width: 8),
              GlassPillButton(key: const ValueKey('settings-edit'), label: tr('Изм.', 'Edit'), color: Colors.white, glassFill: _bannerGlass, onTap: onEdit),
            ]),
          ),
          Positioned(
            left: 16,
            right: 16,
            bottom: 22,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Hero(
                tag: 'me-avatar',
                child: PressScale(
                  onTap: onOpen,
                  child: Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: .22), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .25), blurRadius: 18, offset: const Offset(0, 6))]),
                    child: MsAvatar.user(me, size: 96, showFrame: true),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              NameLine(name: me.name, verified: me.verified, emoji: me.emojiStatus, emojiUrl: me.statusEmojiUrl, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: Colors.white)),
              const SizedBox(height: 2),
              Text('@${me.username}', style: TextStyle(color: Colors.white.withValues(alpha: .85), fontSize: 15.5, fontWeight: FontWeight.w600)),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// Строка «быстрого действия»: контурная иконка и текст цвета акцента.
class _QuickAction extends StatelessWidget {
  const _QuickAction({super.key, required this.icon, required this.title, required this.color, required this.onTap});
  final IconData icon;
  final String title;
  final Color color;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 50),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(children: [
              SizedBox(width: 30, child: Icon(icon, color: color, size: 24)),
              const SizedBox(width: 14),
              Expanded(child: Text(title, style: TextStyle(color: color, fontSize: 16, fontWeight: FontWeight.w600))),
            ]),
          ),
        ),
      );
}

/// Базовый каркас экрана настроек.
class _Page extends StatelessWidget {
  const _Page({required this.title, required this.children});
  final String title;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: MsSettings.instance,
    builder: (context, _) => Scaffold(
      backgroundColor: context.pal.groupedBg,
      extendBodyBehindAppBar: true,
      appBar: GlassAppBar(title: title),
      body: Builder(
        builder: (context) => ListView(padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top, bottom: 40), children: children),
      ),
    ),
  );
}

MsSettings get _s => MsSettings.instance;

class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({super.key});
  @override
  Widget build(BuildContext context) => _Page(
    title: tr('Уведомления и звуки', 'Notifications and Sounds'),
    children: [
      MsSection(
        title: tr('Уведомления из чатов', 'Message notifications'),
        children: [
          MsSwitchTile(
            icon: Icons.person_rounded,
            iconColor: tgBlue,
            title: tr('Личные чаты', 'Private chats'),
            value: _s.notifyPrivate,
            onChanged: (v) => _s.update((s) => s.notifyPrivate = v),
          ),
          MsSwitchTile(
            icon: Icons.group_rounded,
            iconColor: const Color(0xFF4FAE4E),
            title: tr('Группы', 'Groups'),
            value: _s.notifyGroups,
            onChanged: (v) => _s.update((s) => s.notifyGroups = v),
          ),
          MsSwitchTile(
            icon: Icons.campaign_rounded,
            iconColor: const Color(0xFFF08A3C),
            title: tr('Каналы', 'Channels'),
            value: _s.notifyChannels,
            onChanged: (v) => _s.update((s) => s.notifyChannels = v),
          ),
        ],
      ),
      MsSection(
        title: tr('Вид уведомлений', 'Appearance'),
        children: [
          MsSwitchTile(title: tr('Показывать текст', 'Message preview'), value: _s.notifyPreview, onChanged: (v) => _s.update((s) => s.notifyPreview = v)),
          MsSwitchTile(title: tr('Звук', 'Sound'), value: _s.notifySound, onChanged: (v) => _s.update((s) => s.notifySound = v)),
          MsTile(
            title: tr('Мелодия', 'Tone'),
            value: _soundName(_s.sound),
            onTap: () async {
              final v = await pickOption(context, tr('Мелодия', 'Tone'), [
                ('note', _soundName('note')),
                ('chime', _soundName('chime')),
                ('pop', _soundName('pop')),
                ('system', _soundName('system')),
              ], _s.sound);
              if (v != null) _s.update((s) => s.sound = v);
            },
          ),
          MsSwitchTile(title: tr('Вибрация', 'Vibrate'), value: _s.notifyVibrate, onChanged: (v) => _s.update((s) => s.notifyVibrate = v)),
          MsSwitchTile(title: tr('Счётчик на иконке', 'Badge counter'), value: _s.badgeCounter, onChanged: (v) => _s.update((s) => s.badgeCounter = v)),
        ],
      ),
      MsSection(
        title: tr('В приложении', 'In-app'),
        footer: tr(
          'Пока REMsg открыт, новые сообщения показываются баннером сверху. Когда приложение свёрнуто — системным уведомлением (пока система не остановила приложение).',
          'While REMsg is open new messages show as a banner. In the background they arrive as system notifications while the OS keeps the app alive.',
        ),
        children: [
          MsSwitchTile(title: tr('Баннеры в приложении', 'In-app banners'), value: _s.inAppBanner, onChanged: (v) => _s.update((s) => s.inAppBanner = v)),
          MsSwitchTile(title: tr('Звук в приложении', 'In-app sounds'), value: _s.inAppSound, onChanged: (v) => _s.update((s) => s.inAppSound = v)),
        ],
      ),
    ],
  );

  static String _soundName(String id) => switch (id) {
    'chime' => tr('Колокольчик', 'Chime'),
    'pop' => tr('Поп', 'Pop'),
    'system' => tr('Системная', 'System default'),
    _ => tr('Нота', 'Note'),
  };
}

class PrivacyScreen extends StatelessWidget {
  const PrivacyScreen({super.key});

  static String label(String v) => switch (v) {
    'contacts' => tr('Мои контакты', 'My contacts'),
    'nobody' => tr('Никто', 'Nobody'),
    _ => tr('Все', 'Everybody'),
  };

  @override
  Widget build(BuildContext context) {
    final ms = context.ms;
    final me = ms.me;
    if (me == null) return const SizedBox.shrink();
    final pr = me.privacy;
    Future<void> pick(String title, String cur, Privacy Function(String v) apply, {bool allowNobody = true}) async {
      final v = await pickOption(context, title, [
        ('everyone', label('everyone')),
        ('contacts', label('contacts')),
        if (allowNobody) ('nobody', label('nobody')),
      ], cur);
      if (v == null) return;
      try {
        await ms.updateProfile(me.copyWith(privacy: apply(v)));
      } catch (e) {
        if (context.mounted) context.msToast(errorText(e));
      }
    }

    return _Page(
      title: tr('Конфиденциальность', 'Privacy and Security'),
      children: [
        MsSection(
          title: tr('Конфиденциальность', 'Privacy'),
          footer: tr(
            'Правила проверяет сервер: скрытое время захода и фото не передаются другим людям.',
            'Rules are enforced by the server: hidden last seen and photos are never sent to others.',
          ),
          children: [
            MsTile(
              title: tr('Время захода', 'Last seen & online'),
              value: label(pr.lastSeen),
              onTap: () => pick(tr('Кто видит время захода', 'Who can see my last seen'), pr.lastSeen, (v) => pr.copyWith(lastSeen: v)),
            ),
            MsTile(
              title: tr('Фотография профиля', 'Profile photo'),
              value: label(pr.avatar),
              onTap: () => pick(tr('Кто видит фото', 'Who can see my photo'), pr.avatar, (v) => pr.copyWith(avatar: v)),
            ),
            MsTile(
              title: tr('Кто может писать', 'Who can message me'),
              value: label(pr.messages),
              onTap: () => pick(tr('Кто может мне писать', 'Who can message me'), pr.messages, (v) => pr.copyWith(messages: v), allowNobody: false),
            ),
            MsTile(
              title: tr('Приглашения в группы', 'Groups & channels'),
              value: label(pr.groups),
              onTap: () => pick(tr('Кто может добавлять меня', 'Who can add me'), pr.groups, (v) => pr.copyWith(groups: v)),
            ),
          ],
        ),
        MsSection(
          title: tr('Безопасность', 'Security'),
          footer: tr(
            'Сквозное шифрование в бета-версии отсутствует.',
            'The beta has no end-to-end encryption.',
          ),
          children: [
            MsTile(
              icon: Icons.devices_rounded,
              iconColor: tgBlue,
              title: tr('Активные сеансы', 'Active sessions'),
              onTap: () => Navigator.of(context).push(msRoute(const SessionsScreen())),
            ),
            MsTile(
              key: const ValueKey('privacy-security-question'),
              icon: Icons.quiz_rounded,
              iconColor: const Color(0xFFFF9500),
              title: tr('Контрольный вопрос', 'Security question'),
              subtitle: tr('Вход без кода, если нет других устройств', 'Sign in without a code if no other devices'),
              onTap: () => Navigator.of(context).push(msRoute(const SecurityQuestionScreen())),
            ),
            MsTile(
              icon: Icons.block_rounded,
              iconColor: const Color(0xFFE53935),
              title: tr('Чёрный список', 'Blocked users'),
              value: '0',
              onTap: () => context.msToast(tr('Блокировка появится в следующей версии', 'Blocking is coming in the next version')),
            ),
          ],
        ),
      ],
    );
  }
}

/// «Оформление»: тема, цвет акцента, цвет профиля, обои, размер текста — с живым превью.
class ChatSettingsScreen extends StatelessWidget {
  const ChatSettingsScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final s = _s;
    final ms = context.ms;
    final me = ms.me;
    return _Page(
      title: tr('Оформление', 'Appearance'),
      children: [
        // живое превью: обои + пузыри + стеклянный композер
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
          child: ClipRRect(
            key: const ValueKey('appearance-preview'),
            borderRadius: BorderRadius.circular(26),
            child: SizedBox(
              height: 250,
              child: ChatWallpaper(
                spec: s.wallpaper,
                dim: s.wallpaperDim,
                scrim: true,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
                  child: Column(
                    children: [
                      _PreviewBubble(text: tr('Доброе утро! 👋', 'Good morning! 👋'), out: false),
                      _PreviewBubble(text: tr('Привет! Как тебе новое стекло? 😍', 'Hey! How do you like the new glass? 😍'), out: true),
                      _PreviewBubble(text: tr('Огонь 🔥', 'Fire 🔥'), out: false),
                      const Spacer(),
                      Row(children: [
                        const GlassIconButton(icon: Icons.attach_file_rounded, size: 38),
                        const SizedBox(width: 6),
                        Expanded(
                          child: GlassBox(
                            radius: 19,
                            height: 38,
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            child: Align(alignment: Alignment.centerLeft, child: Text(tr('Сообщение', 'Message'), style: TextStyle(color: p.muted, fontSize: 15))),
                          ),
                        ),
                        const SizedBox(width: 6),
                        GlassIconButton(icon: Icons.arrow_upward_rounded, size: 38, filled: p.accent),
                      ]),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        MsSection(
          title: tr('Тема', 'Theme'),
          children: [
            Padding(
              padding: const EdgeInsets.all(10),
              child: Row(
                children: [
                  for (final (id, label, icon) in [
                    ('light', tr('Светлая', 'Day'), Icons.light_mode_rounded),
                    ('dark', tr('Тёмная', 'Night'), Icons.dark_mode_rounded),
                    ('system', tr('Авто', 'Auto'), Icons.brightness_auto_rounded),
                  ])
                    Expanded(
                      child: PressScale(
                        key: ValueKey('theme-$id'),
                        scale: .94,
                        onTap: () => s.update((x) => x.theme = id),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 280),
                          curve: Curves.easeOutCubic,
                          margin: const EdgeInsets.symmetric(horizontal: 4),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          decoration: BoxDecoration(
                            color: s.theme == id ? p.accent.withValues(alpha: .16) : p.raised,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: s.theme == id ? p.accent : Colors.transparent, width: 2),
                          ),
                          child: Column(
                            children: [
                              Icon(icon, color: s.theme == id ? p.accent : p.muted),
                              const SizedBox(height: 4),
                              Text(label, textAlign: TextAlign.center, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: p.ink)),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
        MsSection(
          title: tr('Цвет акцента', 'Accent color'),
          footer: tr('Цвет исходящих сообщений, кнопок и активных вкладок.', 'Used for outgoing bubbles, buttons and active tabs.'),
          children: [
            SizedBox(
              height: 96,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                children: [
                  for (final c in accentPresets)
                    PressScale(
                      key: ValueKey('accent-$c'),
                      onTap: () => s.update((x) => x.accent = c),
                      child: SizedBox(
                        width: 66,
                        child: Column(children: [
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 280),
                            curve: Curves.easeOutBack,
                            width: c == s.accent ? 46 : 40,
                            height: c == s.accent ? 46 : 40,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color.lerp(hexColor(c), Colors.white, .2)!, hexColor(c)]),
                              border: Border.all(color: c == s.accent ? p.ink : Colors.transparent, width: 2.5),
                              boxShadow: c == s.accent ? [BoxShadow(color: hexColor(c).withValues(alpha: .45), blurRadius: 12, offset: const Offset(0, 4))] : null,
                            ),
                            child: c == s.accent ? Icon(Icons.check_rounded, color: hexColor(c).computeLuminance() > .3 ? const Color(0xFF1B1416) : Colors.white, size: 22) : null,
                          ),
                          const Spacer(),
                          Text(accentName(c), maxLines: 1, style: TextStyle(fontSize: 11.5, fontWeight: c == s.accent ? FontWeight.w800 : FontWeight.w600, color: c == s.accent ? p.ink : p.muted)),
                        ]),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
        if (me != null)
          MsSection(
            title: tr('Профиль', 'Profile'),
            children: [
              MsTile(
                key: const ValueKey('appearance-profile-color'),
                icon: Icons.palette_rounded,
                iconColor: hexColor(me.accent),
                title: tr('Цвет профиля', 'Profile color'),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  ColorSwatches(colors: [hexColor(me.accent), for (final c in profileColorPresets.where((c) => c.toUpperCase() != me.accent.toUpperCase()).take(2)) hexColor(c)]),
                  Icon(Icons.chevron_right_rounded, color: p.muted.withValues(alpha: .55), size: 22),
                ]),
                onTap: () async {
                  final c = await showProfileColorPicker(context, user: me);
                  if (c == null || !context.mounted) return;
                  try {
                    await context.msRead.updateProfile(me.copyWith(accent: c, avatarColor: me.avatarUrl == null ? c : null));
                  } catch (e) {
                    if (context.mounted) context.msToast(errorText(e));
                  }
                },
              ),
            ],
          ),
        MsSection(
          title: tr('Обои', 'Wallpaper'),
          children: [
            SizedBox(
              height: 150,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.all(12),
                children: [
                  for (final w in wallpaperPresets.take(8))
                    PressScale(
                      key: ValueKey('wall-${w.id}'),
                      onTap: () => s.update((x) => x.wallpaper = w.id),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 250),
                        width: 76,
                        margin: const EdgeInsets.only(right: 8),
                        decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: s.wallpaper == w.id ? p.accent : Colors.transparent, width: 3)),
                        clipBehavior: Clip.antiAlias,
                        child: Stack(fit: StackFit.expand, children: [
                          ChatWallpaper(spec: w.id),
                          Align(
                            alignment: Alignment.bottomCenter,
                            child: Container(
                              width: double.infinity,
                              color: Colors.black26,
                              padding: const EdgeInsets.all(3),
                              child: Text(w.title, textAlign: TextAlign.center, maxLines: 1, style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700)),
                            ),
                          ),
                        ]),
                      ),
                    ),
                ],
              ),
            ),
            MsTile(
              icon: Icons.wallpaper_rounded,
              iconColor: const Color(0xFF30B0C7),
              title: tr('Все обои и свои фото', 'All wallpapers and photos'),
              onTap: () => Navigator.of(context).push(msRoute(const WallpaperScreen())),
            ),
          ],
        ),
        MsSection(
          title: tr('Размер текста', 'Text size'),
          children: [
            Row(
              children: [
                Padding(padding: const EdgeInsets.only(left: 16), child: Text('A', style: TextStyle(fontSize: 13, color: p.muted))),
                Expanded(
                  child: Slider(min: 12, max: 24, divisions: 12, value: s.textSize, label: s.textSize.round().toString(), onChanged: (v) => s.update((x) => x.textSize = v)),
                ),
                Padding(padding: const EdgeInsets.only(right: 16), child: Text('A', style: TextStyle(fontSize: 22, color: p.muted))),
              ],
            ),
          ],
        ),
        MsSection(
          title: tr('Углы пузырей', 'Message corners'),
          children: [Slider(min: 6, max: 24, divisions: 9, value: s.bubbleRadius.clamp(6, 24), onChanged: (v) => s.update((x) => x.bubbleRadius = v))],
        ),
        MsSection(
          children: [
            MsSwitchTile(icon: Icons.emoji_emotions_rounded, iconColor: const Color(0xFFFF9500), title: tr('Большие эмодзи', 'Large emoji'), value: s.largeEmoji, onChanged: (v) => s.update((x) => x.largeEmoji = v)),
            MsSwitchTile(icon: Icons.keyboard_return_rounded, iconColor: const Color(0xFF8E8E93), title: tr('Отправка по Enter', 'Send with Enter'), value: s.sendByEnter, onChanged: (v) => s.update((x) => x.sendByEnter = v)),
            MsSwitchTile(icon: Icons.animation_rounded, iconColor: const Color(0xFFAF52DE), title: tr('Анимации интерфейса', 'Interface animations'), value: s.animations, onChanged: (v) => s.update((x) => x.animations = v)),
          ],
        ),
      ],
    );
  }
}

class _PreviewBubble extends StatelessWidget {
  const _PreviewBubble({required this.text, required this.out});
  final String text;
  final bool out;
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final r = Radius.circular(_s.bubbleRadius);
    return Align(
      alignment: out ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 3),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: out ? p.bubbleOut : p.bubbleIn,
          border: !out && p.dark ? Border.all(color: Colors.white.withValues(alpha: .07)) : null,
          borderRadius: BorderRadius.only(topLeft: r, topRight: r, bottomLeft: out ? r : const Radius.circular(5), bottomRight: out ? const Radius.circular(5) : r),
          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .12), blurRadius: 6, offset: const Offset(0, 2))],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(child: Text(text, style: TextStyle(fontSize: _s.textSize, color: out ? p.outInk : p.inInk))),
            const SizedBox(width: 8),
            Text('12:30', style: TextStyle(fontSize: 12, color: out ? p.outMeta : p.inMeta)),
            if (out) ...[const SizedBox(width: 3), Icon(Icons.done_all_rounded, size: 16, color: p.outMeta)],
          ],
        ),
      ),
    );
  }
}

class WallpaperScreen extends StatelessWidget {
  const WallpaperScreen({super.key, this.chatId});

  /// null — обои по умолчанию для всех чатов; иначе — только для этого чата.
  final String? chatId;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final s = _s;
    final current = s.wallpaperFor(chatId);
    void set(String v) => s.update((x) => chatId == null ? x.wallpaper = v : x.chatWallpapers[chatId!] = v);
    const solids = ['#C7E3B5', '#BFD9F2', '#E8D3F5', '#F6D7C3', '#2B3A4A', '#1E2433'];
    const gradients = ['#A18CD1,#FBC2EB', '#84FAB0,#8FD3F4', '#FCCB90,#D57EEB', '#5EE7DF,#B490CA', '#F6D365,#FDA085', '#30CFD0,#330867'];
    Widget tile(String spec, {String? label}) => GestureDetector(
      onTap: () => set(spec),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: current == spec ? p.accent : Colors.transparent, width: 3),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ChatWallpaper(spec: spec),
            if (label != null)
              Align(
                alignment: Alignment.bottomCenter,
                child: Container(
                  width: double.infinity,
                  color: Colors.black26,
                  padding: const EdgeInsets.all(3),
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            if (current == spec)
              Align(
                alignment: Alignment.topRight,
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: CircleAvatar(
                    radius: 11,
                    backgroundColor: p.accent,
                    child: const Icon(Icons.check_rounded, size: 15, color: Colors.white),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
    return _Page(
      title: chatId == null ? tr('Обои для чатов', 'Chat wallpaper') : tr('Обои этого чата', 'Wallpaper for this chat'),
      children: [
        MsSection(
          children: [
            MsTile(
              icon: Icons.photo_rounded,
              iconColor: tgBlue,
              title: tr('Выбрать из галереи', 'Choose from gallery'),
              onTap: () async {
                final path = await pickWallpaperFile(context);
                if (path != null) set('image:$path');
              },
            ),
            if (chatId != null && s.chatWallpapers.containsKey(chatId))
              MsTile(
                icon: Icons.restart_alt_rounded,
                iconColor: p.badgeMuted,
                title: tr('Как во всех чатах', 'Use default'),
                onTap: () => s.update((x) => x.chatWallpapers.remove(chatId)),
              ),
          ],
        ),
        _grid(context, tr('Узоры', 'Patterns'), [for (final w in wallpaperPresets) tile(w.id, label: w.title)]),
        _grid(context, tr('Градиенты', 'Gradients'), [for (final g in gradients) tile('gradient:$g')]),
        _grid(context, tr('Цвета', 'Colors'), [for (final c in solids) tile('solid:$c')]),
        MsSection(
          title: tr('Затемнение', 'Dimming'),
          children: [Slider(min: 0, max: .6, value: s.wallpaperDim, onChanged: (v) => s.update((x) => x.wallpaperDim = v))],
        ),
      ],
    );
  }

  Widget _grid(BuildContext context, String title, List<Widget> tiles) => MsSection(
    title: title,
    children: [
      GridView.count(
        crossAxisCount: 3,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.all(10),
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        childAspectRatio: .62,
        children: tiles,
      ),
    ],
  );
}

class FoldersScreen extends StatelessWidget {
  const FoldersScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final ms = context.ms;
    final p = context.pal;
    String kinds(MsFolder f) => [
      if (f.kinds.contains('direct')) tr('личные', 'private'),
      if (f.kinds.contains('group')) tr('группы', 'groups'),
      if (f.kinds.contains('channel')) tr('каналы', 'channels'),
      if (f.kinds.contains('unread')) tr('непрочитанные', 'unread'),
      if (f.chatIds.isNotEmpty) tr('${f.chatIds.length} чатов', '${f.chatIds.length} chats'),
    ].join(', ');
    return _Page(
      title: tr('Папки с чатами', 'Chat Folders'),
      children: [
        Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              Icon(Icons.folder_copy_rounded, size: 64, color: p.accent),
              const SizedBox(height: 10),
              Text(
                tr(
                  'Создавайте папки для разных групп чатов и быстро переключайтесь между ними.',
                  'Create folders for different groups of chats and quickly switch between them.',
                ),
                textAlign: TextAlign.center,
                style: TextStyle(color: p.muted),
              ),
            ],
          ),
        ),
        MsSection(
          title: tr('Мои папки', 'My folders'),
          children: [
            MsTile(
              icon: Icons.add_rounded,
              title: tr('Создать новую папку', 'Create new folder'),
              onTap: () => Navigator.of(context).push(msRoute(const FolderEditScreen())),
            ),
            for (final f in ms.folders)
              MsTile(
                icon: Icons.folder_rounded,
                iconColor: tgBlue,
                title: f.title,
                subtitle: kinds(f),
                onTap: () => Navigator.of(context).push(msRoute(FolderEditScreen(folder: f))),
              ),
          ],
        ),
        if (ms.folders.isEmpty)
          MsSection(
            title: tr('Рекомендуемые', 'Suggested'),
            children: [
              for (final (t, k) in [(tr('Личные', 'Personal'), 'direct'), (tr('Непрочитанные', 'Unread'), 'unread'), (tr('Каналы', 'Channels'), 'channel')])
                MsTile(
                  title: t,
                  trailing: TextButton(
                    onPressed: () => ms.saveFolder(MsFolder(id: newId(), title: t, kinds: {k})),
                    child: Text(tr('Добавить', 'Add')),
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

class FolderEditScreen extends StatefulWidget {
  const FolderEditScreen({super.key, this.folder});
  final MsFolder? folder;
  @override
  State<FolderEditScreen> createState() => _FolderEditScreenState();
}

class _FolderEditScreenState extends State<FolderEditScreen> {
  late final _title = TextEditingController(text: widget.folder?.title ?? '');
  late final _kinds = {...?widget.folder?.kinds};
  late final _chats = {...?widget.folder?.chatIds};

  Future<void> _save() async {
    if (_title.text.trim().isEmpty) return context.msToast(tr('Введите название папки', 'Enter folder name'));
    final nav = Navigator.of(context);
    final f = MsFolder(
      id: widget.folder?.id ?? newId(),
      title: _title.text.trim().characters.take(24).toString(),
      kinds: _kinds,
      chatIds: _chats,
      position: widget.folder?.position,
    );
    try {
      await context.msRead.saveFolder(f);
      nav.pop();
    } catch (e) {
      if (mounted) context.msToast(errorText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final ms = context.ms;
    final p = context.pal;
    Widget kind(String k, String t, IconData i, Color c) => MsTile(
      icon: i,
      iconColor: c,
      title: t,
      trailing: Checkbox(value: _kinds.contains(k), onChanged: (v) => setState(() => v == true ? _kinds.add(k) : _kinds.remove(k))),
      onTap: () => setState(() => _kinds.contains(k) ? _kinds.remove(k) : _kinds.add(k)),
    );
    return Scaffold(
      backgroundColor: p.groupedBg,
      appBar: GlassAppBar(
        title: widget.folder == null ? tr('Новая папка', 'New folder') : tr('Папка', 'Folder'),
        actions: [GlassIconButton(key: const ValueKey('folder-save'), icon: Icons.check_rounded, filled: p.accent, tooltip: tr('Готово', 'Done'), onTap: _save)],
      ),
      body: ListView(
        children: [
          MsSection(
            title: tr('Название', 'Folder name'),
            children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: TextField(
                  controller: _title,
                  maxLength: 24,
                  decoration: const InputDecoration(counterText: ''),
                ),
              ),
            ],
          ),
          MsSection(
            title: tr('Типы чатов', 'Chat types'),
            children: [
              kind('direct', tr('Личные чаты', 'Private chats'), Icons.person_rounded, tgBlue),
              kind('group', tr('Группы', 'Groups'), Icons.group_rounded, const Color(0xFF4FAE4E)),
              kind('channel', tr('Каналы', 'Channels'), Icons.campaign_rounded, const Color(0xFFF08A3C)),
              kind('unread', tr('Непрочитанные', 'Unread'), Icons.mark_chat_unread_rounded, const Color(0xFFE53935)),
            ],
          ),
          MsSection(
            title: tr('Отдельные чаты', 'Included chats'),
            children: [
              for (final c in ms.sortedChats)
                CheckboxListTile(
                  value: _chats.contains(c.id),
                  onChanged: (v) => setState(() => v == true ? _chats.add(c.id) : _chats.remove(c.id)),
                  secondary: ChatAvatar(c, size: 38, showOnline: false),
                  title: Text(
                    ms.titleOf(c),
                    style: TextStyle(color: p.ink, fontWeight: FontWeight.w600),
                  ),
                ),
            ],
          ),
          if (widget.folder != null)
            MsSection(
              children: [
                MsTile(
                  title: tr('Удалить папку', 'Delete folder'),
                  danger: true,
                  onTap: () async {
                    final nav = Navigator.of(context);
                    await ms.deleteFolder(widget.folder!.id);
                    nav.pop();
                  },
                ),
              ],
            ),
          const SizedBox(height: 30),
        ],
      ),
    );
  }
}

class AdvancedScreen extends StatelessWidget {
  const AdvancedScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final ms = context.ms;
    return _Page(
      title: tr('Продвинутые настройки', 'Advanced'),
      children: [
        MsSection(
          title: tr('Автозагрузка медиа', 'Automatic media download'),
          children: [
            MsSwitchTile(title: tr('Фотографии', 'Photos'), value: _s.autoDownloadPhotos, onChanged: (v) => _s.update((s) => s.autoDownloadPhotos = v)),
          ],
        ),
        MsSection(
          title: tr('Данные', 'Data'),
          children: [
            MsTile(title: tr('Сообщения в очереди', 'Queued messages'), value: '${ms.pendingCount}', onTap: ms.flushOutbox),
            MsTile(title: tr('Соединение с сервером', 'Realtime connection'), value: ms.realtimeConnected ? tr('есть', 'connected') : tr('нет', 'offline')),
            MsTile(
              title: tr('Очистить кеш картинок', 'Clear image cache'),
              onTap: () {
                PaintingBinding.instance.imageCache.clear();
                context.msToast(tr('Кеш очищен', 'Cache cleared'));
              },
            ),
            MsTile(title: tr('Обновить чаты', 'Reload chats'), onTap: ms.refreshChats),
          ],
        ),
        MsSection(
          title: tr('Экспериментальное', 'Experimental'),
          children: [MsTile(title: tr('Сбросить настройки REMsg', 'Reset REMsg settings'), danger: true, onTap: () => _s.update((s) => s.resetForTest()))],
        ),
      ],
    );
  }
}

class SpeakersScreen extends StatelessWidget {
  const SpeakersScreen({super.key});
  @override
  Widget build(BuildContext context) => _Page(
    title: tr('Звук и камера', 'Speakers and Camera'),
    children: [
      MsSection(
        footer: tr(
          'Звонки и голосовые сообщения появятся в следующих версиях — здесь будут настройки микрофона, динамика и камеры.',
          'Calls and voice messages are coming — microphone, speaker and camera settings will live here.',
        ),
        children: [
          MsTile(title: tr('Динамик', 'Speaker'), value: tr('по умолчанию', 'default')),
          MsTile(title: tr('Микрофон', 'Microphone'), value: tr('по умолчанию', 'default')),
          MsTile(title: tr('Камера', 'Camera'), value: tr('фронтальная', 'front')),
        ],
      ),
    ],
  );
}

class BatteryScreen extends StatelessWidget {
  const BatteryScreen({super.key});
  @override
  Widget build(BuildContext context) => _Page(
    title: tr('Батарея и анимация', 'Battery and Animations'),
    children: [
      MsSection(
        footer: tr('Режим энергосбережения отключает анимации и автовоспроизведение.', 'Power saving turns off animations and autoplay.'),
        children: [
          MsSwitchTile(
            icon: Icons.battery_saver_rounded,
            iconColor: const Color(0xFF4FAE4E),
            title: tr('Энергосбережение', 'Power saving'),
            value: _s.batterySaver,
            onChanged: (v) => _s.update((s) => s.batterySaver = v),
          ),
          MsSwitchTile(title: tr('Анимации интерфейса', 'Interface animations'), value: _s.animations, onChanged: (v) => _s.update((s) => s.animations = v)),
          MsSwitchTile(
            title: tr('Автовоспроизведение медиа', 'Autoplay media'),
            value: _s.autoplayMedia,
            onChanged: (v) => _s.update((s) => s.autoplayMedia = v),
          ),
        ],
      ),
    ],
  );
}

class LanguageScreen extends StatelessWidget {
  const LanguageScreen({super.key});
  static const _skipLangs = [
    ('ru', 'Русский'),
    ('en', 'English'),
    ('uk', 'Українська'),
    ('de', 'Deutsch'),
    ('fr', 'Français'),
    ('es', 'Español'),
    ('zh', '中文'),
    ('tr', 'Türkçe'),
  ];
  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _s,
      builder: (context, _) => _Page(
        title: tr('Язык и перевод', 'Language and Translation'),
        children: [
          MsSection(
            title: tr('Язык приложения', 'App language'),
            children: [
              for (final (id, name, native) in [('ru', 'Русский', 'Russian'), ('en', 'English', 'Английский')])
                MsTile(
                  title: name,
                  subtitle: native,
                  trailing: _s.language == id ? Icon(Icons.check_rounded, color: context.pal.accent) : null,
                  onTap: () => _s.update((s) => s.language = id),
                ),
            ],
          ),
          MsSection(
            title: tr('Перевод сообщений', 'Message translation'),
            footer: tr(
              'Перевод идёт через MyMemory, при сбое — через Google. Ключи не нужны. Лимит MyMemory: 5 000 символов в день (до 50 000, если позже указать почту).',
              'Translation uses MyMemory, with Google as a fallback. No keys. MyMemory limit: 5,000 characters a day (50,000 if you later add an email).',
            ),
            children: [
              MsSwitchTile(
                title: tr('Кнопка «Перевести»', 'Show Translate button'),
                value: _s.showTranslateButton,
                onChanged: (v) => _s.update((s) => s.showTranslateButton = v),
              ),
              MsSwitchTile(
                title: tr('Переводить весь чат', 'Translate entire chats'),
                subtitle: tr(
                  'Полоска перевода появится во всех чатах. Её можно закрыть в конкретном чате.',
                  'A translation bar appears in every chat. You can close it in a specific chat.',
                ),
                value: _s.translateAllChats,
                onChanged: (v) => _s.update((s) => s.translateAllChats = v),
              ),
            ],
          ),
          MsSection(
            title: tr('Не переводить', 'Do not translate'),
            footer: tr('Сообщения на этих языках останутся как есть.', 'Messages in these languages stay as they are.'),
            children: [
              for (final (id, name) in _skipLangs)
                MsSwitchTile(
                  title: name,
                  value: _s.doNotTranslate.contains(id),
                  onChanged: (v) => _s.update((s) {
                    final l = List<String>.of(s.doNotTranslate);
                    if (v) {
                      if (!l.contains(id)) l.add(id);
                    } else {
                      l.remove(id);
                    }
                    s.doNotTranslate = l;
                  }),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class FeaturesScreen extends StatelessWidget {
  const FeaturesScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final items = [
      (
        Icons.forum_rounded,
        tr('Личные чаты, группы и каналы', 'Private chats, groups and channels'),
        tr('Роли владельца и админов, комментарии к постам, реакции.', 'Owner/admin roles, post comments, reactions.'),
      ),
      (
        Icons.verified_rounded,
        tr('Галочки', 'Verified badges'),
        tr('Галочка означает, что аккаунт подтверждён командой REMsg.', 'The badge means the account is verified by the REMsg team.'),
      ),
      (
        Icons.palette_rounded,
        tr('Кастомизация', 'Customization'),
        tr('Цвет профиля, рамки, виджеты, эмодзи-статус.', 'Profile color, frames, widgets, emoji status.'),
      ),
      (
        Icons.wallpaper_rounded,
        tr('Обои и темы', 'Wallpapers & themes'),
        tr('Узоры, градиенты, своё фото; светлая и тёмная темы.', 'Patterns, gradients, own photo; day and night.'),
      ),
      (
        Icons.wifi_off_rounded,
        tr('Без интернета', 'Offline'),
        tr('Сообщения ждут в очереди и уйдут, когда появится связь.', 'Messages wait in a queue and go out once online.'),
      ),
    ];
    return _Page(
      title: tr('Возможности REMsg', 'REMsg Features'),
      children: [
        for (final (i, t, d) in items)
          MsSection(
            children: [MsTile(icon: i, title: t, subtitle: d)],
          ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            tr(
              'Push-уведомления при закрытом приложении потребуют Firebase/APNs — в бета-версии их нет.',
              'Push notifications with the app closed need Firebase/APNs — not in this beta.',
            ),
            textAlign: TextAlign.center,
            style: TextStyle(color: p.muted, fontSize: 13),
          ),
        ),
      ],
    );
  }
}
