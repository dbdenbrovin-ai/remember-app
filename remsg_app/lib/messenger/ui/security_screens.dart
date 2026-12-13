// REMsg 1.2.0: контрольный вопрос, активные сеансы, стикеры и эмодзи.
import 'package:material_ui/material_ui.dart';

import '../../device_identity.dart';
import '../backend.dart' show DeviceSessionInfo;
import '../messenger.dart' show msRoute;
import '../models.dart';
import 'chat_screen.dart';
import 'common.dart';

/// Подсказки для контрольного вопроса.
const securityQuestionSuggestions = [
  'Девичья фамилия мамы?',
  'Кличка первого питомца?',
  'Город, где вы родились?',
  'Имя лучшего школьного друга?',
  'Любимое блюдо в детстве?',
];

class SecurityQuestionScreen extends StatefulWidget {
  const SecurityQuestionScreen({super.key});
  @override
  State<SecurityQuestionScreen> createState() => _SecurityQuestionScreenState();
}

class _SecurityQuestionScreenState extends State<SecurityQuestionScreen> {
  String? _current;
  bool _loading = true, _editing = false, _busy = false;
  final _q = TextEditingController();
  final _a = TextEditingController();
  final _a2 = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
    for (final c in [_q, _a, _a2]) {
      c.addListener(() => setState(() {}));
    }
  }

  @override
  void dispose() {
    _q.dispose();
    _a.dispose();
    _a2.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final q = await context.msRead.backend.mySecurityQuestion();
      if (mounted) {
        setState(() {
          _current = q;
          _loading = false;
          _editing = q == null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _loading = false);
    }
  }

  bool get _valid => _q.text.trim().length >= 3 && _a.text.trim().length >= 2 && _a.text.trim().toLowerCase() == _a2.text.trim().toLowerCase();

  Future<void> _save() async {
    if (!_valid || _busy) return;
    setState(() => _busy = true);
    try {
      final d = await DeviceIdentity.load();
      if (!mounted) return;
      final r = await context.msRead.backend.setSecurityQuestion(_q.text.trim(), _a.text.trim(), d.id);
      if (!mounted) return;
      if (!r.ok) {
        context.msToast(r.error == 'device_not_verified' ? tr('Сначала подтвердите это устройство кодом', 'Verify this device first') : errorText(r.error ?? 'error'));
        setState(() => _busy = false);
        return;
      }
      context.msToast(tr('Контрольный вопрос сохранён', 'Security question saved'), icon: Icons.verified_user_rounded);
      setState(() {
        _current = _q.text.trim();
        _editing = false;
        _busy = false;
        _a.clear();
        _a2.clear();
      });
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        context.msToast(errorText(e));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    InputDecoration deco(String l) => InputDecoration(labelText: l, filled: false, border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none, contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12));
    return Scaffold(
      backgroundColor: p.groupedBg,
      extendBodyBehindAppBar: true,
      appBar: GlassAppBar(title: tr('Контрольный вопрос', 'Security question')),
      body: _loading
          ? Center(child: CircularProgressIndicator(color: p.accent))
          : ListView(padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top + 64, bottom: 40), children: [
              Center(child: SlideFadeIn(child: GlassBox(circle: true, width: 96, height: 96, child: Icon(Icons.quiz_rounded, size: 44, color: p.accent)))),
              const SizedBox(height: 14),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 28),
                child: Text(
                  tr('Если рядом не будет других ваших устройств, войти можно будет без кода — ответив на этот вопрос.', 'If you have no other devices, you can sign in by answering this question.'),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: p.muted, height: 1.35),
                ),
              ),
              const SizedBox(height: 12),
              if (!_editing && _current != null) ...[
                MsSection(title: tr('Ваш вопрос', 'Your question'), children: [
                  MsTile(key: const ValueKey('sq-current'), icon: Icons.help_outline_rounded, iconColor: p.accent, title: _current!),
                ]),
                MsSection(children: [
                  MsTile(key: const ValueKey('sq-change'), icon: Icons.edit_rounded, iconColor: p.accent, title: tr('Изменить вопрос и ответ', 'Change question and answer'), onTap: () => setState(() {
                        _editing = true;
                        _q.text = _current ?? '';
                      })),
                ]),
              ] else ...[
                MsSection(
                  title: tr('Вопрос', 'Question'),
                  children: [TextField(key: const ValueKey('sq-question'), controller: _q, maxLength: 120, decoration: deco(tr('Например: кличка первого питомца?', 'e.g. first pet name?')).copyWith(counterText: ''))],
                ),
                SizedBox(
                  height: 44,
                  child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 16), children: [
                    for (final s in securityQuestionSuggestions)
                      Padding(
                        padding: const EdgeInsets.only(right: 6, bottom: 6),
                        child: ActionChip(label: Text(s), onPressed: () => _q.text = s, shape: const StadiumBorder()),
                      ),
                  ]),
                ),
                MsSection(
                  title: tr('Ответ', 'Answer'),
                  footer: tr('Регистр букв и лишние пробелы не важны. Ответ хранится только в виде хеша.', 'Case and spaces are ignored. The answer is stored hashed.'),
                  children: [
                    TextField(key: const ValueKey('sq-answer'), controller: _a, obscureText: true, decoration: deco(tr('Ответ', 'Answer'))),
                    TextField(key: const ValueKey('sq-answer2'), controller: _a2, obscureText: true, decoration: deco(tr('Повторите ответ', 'Repeat answer'))),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                  child: SizedBox(
                    height: 50,
                    child: FilledButton(
                      key: const ValueKey('sq-save'),
                      style: FilledButton.styleFrom(backgroundColor: p.accent, foregroundColor: p.onAccent, shape: const StadiumBorder()),
                      onPressed: _valid && !_busy ? _save : null,
                      child: _busy ? SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: p.onAccent)) : Text(tr('Сохранить', 'Save'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                    ),
                  ),
                ),
              ],
            ]),
    );
  }
}

class SessionsScreen extends StatefulWidget {
  const SessionsScreen({super.key});
  @override
  State<SessionsScreen> createState() => _SessionsScreenState();
}

class _SessionsScreenState extends State<SessionsScreen> {
  List<DeviceSessionInfo>? _list;
  String? _mine;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final ms = context.msRead;
    final d = await DeviceIdentity.load();
    try {
      final l = await ms.backend.deviceSessions();
      if (mounted) {
        setState(() {
          _list = l;
          _mine = d.id;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _list = const [];
          _mine = d.id;
        });
      }
    }
  }

  IconData _icon(String platform) => switch (platform) {
        'android' => Icons.phone_android_rounded,
        'ios' => Icons.phone_iphone_rounded,
        'windows' || 'linux' || 'macos' => Icons.computer_rounded,
        _ => Icons.devices_other_rounded,
      };

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final l = _list;
    final mine = l?.where((s) => s.deviceId == _mine).toList() ?? const [];
    final others = l?.where((s) => s.deviceId != _mine).toList() ?? const [];
    Widget tile(DeviceSessionInfo s, {bool current = false}) => MsTile(
          icon: _icon(s.platform),
          iconColor: current ? p.green : p.accent,
          title: s.name.isEmpty ? 'REMsg' : s.name,
          subtitle: current ? tr('это устройство', 'this device') : (s.lastSeen == null ? null : '${tr('был(а) активен', 'last active')} ${listTime(s.lastSeen!)}'),
          trailing: s.verified ? Icon(Icons.verified_user_rounded, size: 18, color: p.green) : Icon(Icons.hourglass_top_rounded, size: 18, color: p.muted),
        );
    return Scaffold(
      backgroundColor: p.groupedBg,
      extendBodyBehindAppBar: true,
      appBar: GlassAppBar(title: tr('Активные сеансы', 'Active sessions')),
      body: l == null
          ? Center(child: CircularProgressIndicator(color: p.accent))
          : ListView(padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top + 64, bottom: 40), children: [
              MsSection(title: tr('Это устройство', 'This device'), children: [
                if (mine.isEmpty) tile(DeviceSessionInfo(deviceId: _mine ?? '', name: DeviceIdentity.deviceName(), platform: DeviceIdentity.platformName(), verified: true), current: true) else tile(mine.first, current: true),
              ]),
              MsSection(
                title: tr('Другие устройства', 'Other devices'),
                footer: tr('На новом устройстве вход подтверждается кодом от официального бота @remsg.', 'New devices are confirmed with a code from the official @remsg bot.'),
                children: [
                  if (others.isEmpty) MsTile(title: tr('Других активных сеансов нет', 'No other sessions')) else for (final s in others) tile(s),
                ],
              ),
            ]),
    );
  }
}

/// «Стикеры и эмодзи»: свои и общедоступные паки, вход в бота @Stickers.
class StickerSettingsScreen extends StatefulWidget {
  const StickerSettingsScreen({super.key});
  @override
  State<StickerSettingsScreen> createState() => _StickerSettingsScreenState();
}

class _StickerSettingsScreenState extends State<StickerSettingsScreen> {
  @override
  void initState() {
    super.initState();
    context.msRead.loadPacks();
  }

  @override
  Widget build(BuildContext context) {
    final ms = context.ms;
    final p = context.pal;
    Widget packTile(MsPack pk) => MsTile(
          key: ValueKey('pack-${pk.id}'),
          title: pk.title,
          subtitle: '${pk.isEmoji ? tr('эмодзи', 'emoji') : tr('стикеры', 'stickers')} · ${pk.items.length}${pk.creatorId == ms.uid && !pk.isPublic ? ' · ${tr('черновик', 'draft')}' : ''}',
          trailing: pk.items.isEmpty ? null : CustomEmojiImage(pk.items.first.imageUrl, size: 34, radius: 8),
        );
    return Scaffold(
      backgroundColor: p.groupedBg,
      extendBodyBehindAppBar: true,
      appBar: GlassAppBar(title: tr('Стикеры и эмодзи', 'Stickers and emoji')),
      body: ListView(padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top + 64, bottom: 40), children: [
        MsSection(
          footer: tr('Создавайте свои паки в боте @Stickers. Опубликованные паки видят все — в панели эмодзи и стикеров.', 'Create packs in @Stickers. Published packs are visible to everyone.'),
          children: [
            MsTile(
              key: const ValueKey('open-stickers-bot'),
              icon: Icons.brush_rounded,
              iconColor: const Color(0xFFFF5E8A),
              title: tr('Создать пак в @Stickers', 'Create a pack in @Stickers'),
              onTap: () async {
                try {
                  final id = await ms.openBotChat('stickers');
                  if (context.mounted) Navigator.of(context).push(msRoute(ChatScreen(chatId: id)));
                } catch (e) {
                  if (context.mounted) context.msToast(errorText(e));
                }
              },
            ),
          ],
        ),
        if (ms.myPacks.isNotEmpty) MsSection(title: tr('Мои паки', 'My packs'), children: [for (final pk in ms.myPacks) packTile(pk)]),
        MsSection(title: tr('Эмодзи-паки', 'Emoji packs'), children: [
          if (ms.emojiPacks.isEmpty) MsTile(title: tr('Пока нет', 'None yet')) else for (final pk in ms.emojiPacks) packTile(pk),
        ]),
        MsSection(title: tr('Стикерпаки', 'Sticker packs'), children: [
          if (ms.stickerPacks.isEmpty) MsTile(title: tr('Пока нет', 'None yet')) else for (final pk in ms.stickerPacks) packTile(pk),
        ]),
      ]),
    );
  }
}
