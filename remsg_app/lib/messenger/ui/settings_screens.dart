// Настройки REMsg: аккаунт, уведомления, конфиденциальность, чаты, папки, продвинутые, батарея, язык.
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show Supabase;

import '../../models.dart' show newId;
import '../../theme.dart' show hexColor;
import '../messenger.dart' show msRoute;
import '../models.dart';
import '../settings.dart';
import '../theme.dart';
import 'common.dart';
import 'media.dart';
import 'profile.dart';
import 'shell.dart' show TabHeader;

class SettingsTab extends StatelessWidget {
  const SettingsTab({super.key});
  @override
  Widget build(BuildContext context) {
    final ms = context.ms;
    final p = context.pal;
    final me = ms.me;
    void go(Widget w) => Navigator.of(context).push(msRoute(w));
    return ListenableBuilder(
      listenable: MsSettings.instance,
      builder: (context, _) => Scaffold(
        backgroundColor: p.groupedBg,
        appBar: TabHeader(
          title: tr('Настройки', 'Settings'),
          actions: [
            TextButton(
              onPressed: () => go(const ProfileEditScreen()),
              child: Text(
                tr('Изм.', 'Edit'),
                style: TextStyle(color: p.accent, fontWeight: FontWeight.w800, fontSize: 16),
              ),
            ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.only(bottom: 110),
          children: [
            if (me != null)
              InkWell(
                onTap: () => go(UserProfileScreen(userId: me.id)),
                child: Container(
                  color: p.card,
                  padding: const EdgeInsets.fromLTRB(16, 18, 16, 18),
                  child: Column(
                    children: [
                      MsAvatar.user(me, size: 96, showFrame: true),
                      const SizedBox(height: 10),
                      NameLine(
                        name: me.name,
                        verified: me.verified,
                        emoji: me.emojiStatus,
                        style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: p.ink),
                      ),
                      const SizedBox(height: 3),
                      Text('@${me.username}', style: TextStyle(color: p.muted, fontSize: 15)),
                    ],
                  ),
                ),
              ),
            MsSection(
              children: [
                MsTile(
                  icon: Icons.person_rounded,
                  iconColor: const Color(0xFFE53935),
                  title: tr('Мой аккаунт', 'My Account'),
                  subtitle: tr('Имя, фото, рамка, цвет, виджеты', 'Name, photo, frame, color, widgets'),
                  onTap: () => go(const ProfileEditScreen()),
                ),
                MsTile(
                  icon: Icons.bookmark_rounded,
                  iconColor: tgBlue,
                  title: tr('Избранное', 'Saved Messages'),
                  onTap: () async {
                    final id = await ms.openDirect(ms.uid!);
                    if (context.mounted) openChat(context, id);
                  },
                ),
              ],
            ),
            MsSection(
              children: [
                MsTile(
                  icon: Icons.notifications_rounded,
                  iconColor: const Color(0xFFE53935),
                  title: tr('Уведомления и звуки', 'Notifications and Sounds'),
                  onTap: () => go(const NotificationsScreen()),
                ),
                MsTile(
                  icon: Icons.lock_rounded,
                  iconColor: const Color(0xFF8E8E93),
                  title: tr('Конфиденциальность', 'Privacy and Security'),
                  onTap: () => go(const PrivacyScreen()),
                ),
                MsTile(
                  icon: Icons.chat_bubble_rounded,
                  iconColor: const Color(0xFF4FAE4E),
                  title: tr('Настройки чатов', 'Chat Settings'),
                  onTap: () => go(const ChatSettingsScreen()),
                ),
                MsTile(
                  icon: Icons.folder_rounded,
                  iconColor: tgBlue,
                  title: tr('Папки с чатами', 'Chat Folders'),
                  value: '${ms.folders.length}',
                  onTap: () => go(const FoldersScreen()),
                ),
                MsTile(
                  icon: Icons.tune_rounded,
                  iconColor: const Color(0xFF8C64D8),
                  title: tr('Продвинутые настройки', 'Advanced'),
                  onTap: () => go(const AdvancedScreen()),
                ),
                MsTile(
                  icon: Icons.headset_mic_rounded,
                  iconColor: const Color(0xFF21A5A8),
                  title: tr('Звук и камера', 'Speakers and Camera'),
                  onTap: () => go(const SpeakersScreen()),
                ),
                MsTile(
                  icon: Icons.battery_charging_full_rounded,
                  iconColor: const Color(0xFFF08A3C),
                  title: tr('Батарея и анимация', 'Battery and Animations'),
                  onTap: () => go(const BatteryScreen()),
                ),
                MsTile(
                  icon: Icons.language_rounded,
                  iconColor: const Color(0xFF8C64D8),
                  title: tr('Язык и перевод', 'Language and Translation'),
                  value: MsSettings.instance.language == 'en' ? 'English' : 'Русский',
                  onTap: () => go(const LanguageScreen()),
                ),
              ],
            ),
            MsSection(
              children: [
                MsTile(
                  icon: Icons.help_rounded,
                  iconColor: const Color(0xFFF08A3C),
                  title: tr('Возможности REMsg', 'REMsg Features'),
                  onTap: () => go(const FeaturesScreen()),
                ),
              ],
            ),
            MsSection(
              children: [
                MsTile(
                  key: const ValueKey('remsg-sign-out'),
                  icon: Icons.logout_rounded,
                  iconColor: const Color(0xFFE53935),
                  title: tr('Выйти из аккаунта', 'Sign out'),
                  onTap: () async {
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (c) => AlertDialog(
                        title: Text(tr('Выйти из REMsg?', 'Sign out of REMsg?')),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('Отмена', 'Cancel'))),
                          TextButton(onPressed: () => Navigator.pop(c, true), child: Text(tr('Выйти', 'Sign out'))),
                        ],
                      ),
                    );
                    if (ok == true) await Supabase.instance.client.auth.signOut();
                  },
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                'REMsg 1.0 beta',
                textAlign: TextAlign.center,
                style: TextStyle(color: p.muted, fontSize: 13),
              ),
            ),
          ],
        ),
      ),
    );
  }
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
      appBar: AppBar(title: Text(title)),
      body: ListView(padding: const EdgeInsets.only(bottom: 40), children: children),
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
              value: tr('этот', 'this one'),
              onTap: () => context.msToast(tr('Сейчас активен только этот сеанс', 'Only this session is active')),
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

class ChatSettingsScreen extends StatelessWidget {
  const ChatSettingsScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final s = _s;
    return _Page(
      title: tr('Настройки чатов', 'Chat Settings'),
      children: [
        // живое превью
        SizedBox(
          height: 210,
          child: ChatWallpaper(
            spec: s.wallpaper,
            dim: s.wallpaperDim,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _PreviewBubble(text: tr('Доброе утро! 👋', 'Good morning! 👋'), out: false),
                  _PreviewBubble(text: tr('Привет! Как тебе новые обои? 😍', 'Hey! How do you like the new wallpaper? 😍'), out: true),
                  _PreviewBubble(text: tr('Огонь 🔥', 'Fire 🔥'), out: false),
                ],
              ),
            ),
          ),
        ),
        MsSection(
          title: tr('Размер текста', 'Text size'),
          children: [
            Row(
              children: [
                Padding(
                  padding: const EdgeInsets.only(left: 16),
                  child: Text('A', style: TextStyle(fontSize: 13, color: p.muted)),
                ),
                Expanded(
                  child: Slider(
                    min: 12,
                    max: 24,
                    divisions: 12,
                    value: s.textSize,
                    label: s.textSize.round().toString(),
                    onChanged: (v) => s.update((x) => x.textSize = v),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(right: 16),
                  child: Text('A', style: TextStyle(fontSize: 22, color: p.muted)),
                ),
              ],
            ),
          ],
        ),
        MsSection(
          title: tr('Углы пузырей', 'Message corners'),
          children: [Slider(min: 4, max: 22, divisions: 9, value: s.bubbleRadius, onChanged: (v) => s.update((x) => x.bubbleRadius = v))],
        ),
        MsSection(
          title: tr('Тема', 'Theme'),
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  for (final (id, label, icon) in [
                    ('light', tr('Светлая', 'Day'), Icons.light_mode_rounded),
                    ('dark', tr('Тёмная', 'Night'), Icons.dark_mode_rounded),
                    ('system', tr('Системная', 'System'), Icons.brightness_auto_rounded),
                  ])
                    Expanded(
                      child: GestureDetector(
                        onTap: () => s.update((x) => x.theme = id),
                        child: Container(
                          margin: const EdgeInsets.symmetric(horizontal: 4),
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          decoration: BoxDecoration(
                            color: s.theme == id ? p.accent.withValues(alpha: .13) : p.raised,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: s.theme == id ? p.accent : Colors.transparent, width: 2),
                          ),
                          child: Column(
                            children: [
                              Icon(icon, color: s.theme == id ? p.accent : p.muted),
                              const SizedBox(height: 4),
                              Text(
                                label,
                                textAlign: TextAlign.center,
                                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: p.ink),
                              ),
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
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final c in accentPresets)
                    GestureDetector(
                      onTap: () => s.update((x) => x.accent = c),
                      child: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: hexColor(c),
                          shape: BoxShape.circle,
                          border: Border.all(color: c == s.accent ? p.ink : Colors.transparent, width: 2.5),
                        ),
                        child: c == s.accent ? const Icon(Icons.check_rounded, color: Colors.white) : null,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
        MsSection(
          children: [
            MsTile(
              icon: Icons.wallpaper_rounded,
              iconColor: const Color(0xFF21A5A8),
              title: tr('Обои для чатов', 'Chat wallpaper'),
              onTap: () => Navigator.of(context).push(msRoute(const WallpaperScreen())),
            ),
            MsSwitchTile(title: tr('Большие эмодзи', 'Large emoji'), value: s.largeEmoji, onChanged: (v) => s.update((x) => x.largeEmoji = v)),
            MsSwitchTile(title: tr('Отправка по Enter', 'Send with Enter'), value: s.sendByEnter, onChanged: (v) => s.update((x) => x.sendByEnter = v)),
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
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
        decoration: BoxDecoration(
          color: out ? p.bubbleOut : p.bubbleIn,
          borderRadius: BorderRadius.only(
            topLeft: r,
            topRight: r,
            bottomLeft: out ? r : Radius.circular(_s.bubbleRadius * .3),
            bottomRight: out ? Radius.circular(_s.bubbleRadius * .3) : r,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              text,
              style: TextStyle(fontSize: _s.textSize, color: out ? p.outInk : p.inInk),
            ),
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
          borderRadius: BorderRadius.circular(12),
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
      appBar: AppBar(
        title: Text(widget.folder == null ? tr('Новая папка', 'New folder') : tr('Папка', 'Folder')),
        actions: [
          TextButton(
            onPressed: _save,
            child: Text(
              tr('Готово', 'Done'),
              style: TextStyle(color: p.accent, fontWeight: FontWeight.w800),
            ),
          ),
        ],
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
