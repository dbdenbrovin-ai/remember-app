// Экран чата: пузыри как в Telegram, посты канала с реакциями и комментариями, обои, композер.
import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../controller.dart';
import '../emoji.dart';
import '../messenger.dart' show msRoute;
import '../models.dart';
import '../settings.dart';
import '../theme.dart';
import '../translate.dart';
import 'common.dart';
import 'contact_sheet.dart';
import 'emoji_panel.dart';
import 'stickers_bot.dart';
import 'stickers_ui.dart';
import 'media.dart';
import 'profile.dart';
import 'settings_screens.dart' show WallpaperScreen;

const quickReactions = ['❤️', '👍', '🔥', '😂', '😮', '😢', '🎉', '🙏'];

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key, required this.chatId, this.threadRoot});
  final String chatId;

  /// Если задан — это экран комментариев к посту канала.
  final MsMessage? threadRoot;
  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _text = CustomEmojiController();
  final _focus = FocusNode();
  final _scroll = ScrollController();
  MsMessage? _replyTo;
  MsMessage? _editing;
  bool _showDown = false;
  bool _emojiOpen = false;
  late final MsController _ms;
  DateTime? _unreadFrom;

  String? get _root => widget.threadRoot?.id;

  @override
  void initState() {
    super.initState();
    _ms = context.msRead;
    final c = _ms.chats[widget.chatId];
    if (c != null && c.unread > 0 && _root == null) _unreadFrom = c.lastReadAt;
    _ms.openChat(widget.chatId, threadRoot: _root);
    _scroll.addListener(_onScroll);
    _text.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _ms.closeChat(widget.chatId, threadRoot: _root);
    _text.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    final down = _scroll.offset > 400;
    if (down != _showDown) setState(() => _showDown = down);
    if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 300) {
      _ms.loadMore(widget.chatId, threadRoot: _root);
    }
  }

  Future<void> _send() async {
    final t = _text.encodedText;
    if (t.trim().isEmpty) return;
    final editing = _editing;
    final reply = _replyTo;
    _text.clear();
    setState(() {
      _replyTo = null;
      _editing = null;
    });
    if (editing != null) {
      try {
        await _ms.edit(editing, t);
      } catch (e) {
        if (mounted) context.msToast(errorText(e));
      }
      return;
    }
    if (MsSettings.instance.animations) HapticFeedback.selectionClick();
    await _ms.send(widget.chatId, t, replyToId: reply?.id, threadRoot: _root);
    if (_scroll.hasClients) _scroll.animateTo(0, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
    await _botAnswer(t);
  }

  /// Чат с официальным ботом: @Stickers разбирает команды, @remsg отвечает справкой.
  Future<void> _botAnswer(String text) async {
    final c = _ms.chats[widget.chatId];
    if (c == null || !c.isBot) return;
    try {
      if (c.botHandle == 'stickers') {
        await StickersBot.instance.onText(_ms, text);
      } else {
        await _ms.botReply(c.botHandle ?? 'remsg', '');
      }
    } catch (e) {
      if (mounted) context.msToast(errorText(e));
    }
  }

  Future<void> _botCommand(String cmd) async {
    await _ms.send(widget.chatId, cmd);
    await _botAnswer(cmd);
  }

  void _insertCustomEmoji(MsPackItem it) {
    _text.value = insertAtCursor(_text.value, CustomEmojiController.charFor(it.imageUrl));
    _ms.userTyping(widget.chatId);
  }

  Future<void> _sendSticker(MsPackItem it) async {
    if (MsSettings.instance.animations) HapticFeedback.selectionClick();
    await _ms.sendSticker(widget.chatId, it, threadRoot: _root);
    if (_scroll.hasClients) _scroll.animateTo(0, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
  }

  Future<void> _attach() async {
    final bot = _ms.chats[widget.chatId];
    if (bot != null && bot.botHandle == 'stickers') {
      final raw = await StickersBot.pickRaw();
      if (raw == null || !mounted) return;
      try {
        await StickersBot.instance.onImage(_ms, raw);
      } catch (e) {
        if (mounted) context.msToast(errorText(e));
      }
      return;
    }
    final r = await pickPhoto(context);
    if (r == null) return;
    final caption = _text.text;
    _text.clear();
    await _ms.sendImage(widget.chatId, r.$1, caption: caption, w: r.$2, h: r.$3, threadRoot: _root);
  }

  /// Кнопка 😊 в композере: открывает встроенную панель эмодзи вместо клавиатуры
  /// (раньше это была просто иконка без обработчика — тап только открывал клавиатуру).
  void _toggleEmoji() {
    if (_emojiOpen) {
      setState(() => _emojiOpen = false);
      _focus.requestFocus();
      SystemChannels.textInput.invokeMethod<void>('TextInput.show');
    } else {
      final sel = _text.selection;
      _focus.unfocus();
      SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
      // unfocus не должен сбрасывать позицию курсора — вставляем туда, где он был
      if (sel.isValid) _text.selection = sel;
      setState(() => _emojiOpen = true);
    }
  }

  void _insertEmoji(String e) {
    _text.value = insertAtCursor(_text.value, e);
    _ms.userTyping(widget.chatId);
  }

  void _emojiBackspace() => _text.value = backspaceAtCursor(_text.value);

  void _openInfo(MsChat c) {
    if (c.isBot) {
      _botInfo(c);
      return;
    }
    if (c.kind == ChatKind.direct) {
      Navigator.of(context).push(msRoute(c.isSaved ? UserProfileScreen(userId: _ms.uid!) : UserProfileScreen(userId: c.peerId!, fromChat: true)));
    } else {
      Navigator.of(context).push(msRoute(ChatInfoScreen(chatId: c.id)));
    }
  }

  void _botInfo(MsChat c) {
    final p = context.pal;
    final stickers = c.botHandle == 'stickers';
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: p.panel,
      builder: (s) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            BotAvatar(handle: c.botHandle ?? 'remsg', size: 84),
            const SizedBox(height: 12),
            NameLine(name: _ms.titleOf(c), verified: true, bot: true, style: TextStyle(fontSize: 21, fontWeight: FontWeight.w900, color: p.ink)),
            Text('@${stickers ? 'Stickers' : 'remsg'}', style: TextStyle(color: p.accent, fontWeight: FontWeight.w700)),
            const SizedBox(height: 12),
            Text(
              stickers
                  ? tr('Создаёт стикерпаки и паки кастомных эмодзи. Стикеры отправляются в чат, эмодзи — в текст и в эмодзи-статус. Все опубликованные паки видят все.', 'Creates sticker and custom emoji packs.')
                  : tr('Официальный бот REMsg. Присылает коды для входа на новых устройствах и уведомления безопасности. Никому не сообщайте коды.', 'Official REMsg bot: login codes and security alerts.'),
              textAlign: TextAlign.center,
              style: TextStyle(color: p.muted, height: 1.35),
            ),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ms = context.ms;
    final p = context.pal;
    final s = MsSettings.instance;
    final c = ms.chats[widget.chatId];
    if (c == null) {
      return Scaffold(
        appBar: const GlassAppBar(),
        body: Center(
          child: Text(tr('Чат недоступен', 'Chat unavailable'), style: TextStyle(color: p.muted)),
        ),
      );
    }
    final msgs = ms.messagesFor(widget.chatId, _root);
    final loaded = ms.isLoaded(widget.chatId, _root);
    final isThread = _root != null;
    final canWrite = isThread ? c.commentsEnabled : c.canPost;
    final items = _buildItems(msgs, c);
    final trOn = MsTranslate.instance.isChatOn(c.id) && _root == null;
    if (trOn && loaded) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) MsTranslate.instance.ensureMany(msgs);
      });
    }

    final top = MediaQuery.paddingOf(context).top;
    final pinned = _root == null ? s.pinnedFor(c.id) : null;
    final headerH = top + GlassTopBar.height + (pinned != null ? 56 : 0) + (trOn ? 44 : 0);
    final keyIndex = <Key, int>{};
    for (var i = 0; i < items.length; i++) {
      final k = items[i].key;
      if (k != null) keyIndex[k] = items.length - 1 - i;
    }

    return ListenableBuilder(
      listenable: Listenable.merge([MsTranslate.instance, MsSettings.instance]),
      builder: (context, _) => PopScope(
        canPop: !_emojiOpen,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && _emojiOpen) setState(() => _emojiOpen = false);
        },
        child: Scaffold(
          backgroundColor: p.bg,
          body: ChatWallpaper(
            spec: s.wallpaperFor(widget.chatId),
            dim: s.wallpaperDim,
            scrim: true,
            child: Column(
              children: [
                Expanded(
                  child: Stack(
                    children: [
                      if (!loaded)
                        Center(child: CircularProgressIndicator(color: p.accent))
                      else if (msgs.isEmpty && !isThread)
                        Padding(padding: EdgeInsets.only(top: headerH), child: _EmptyChat(chat: c))
                      else
                        // сообщения прокручиваются ПОД матовой стеклянной шапкой
                        BackdropGroup(
                          child: ListView.builder(
                            controller: _scroll,
                            reverse: true,
                            padding: EdgeInsets.fromLTRB(0, headerH + 4, 0, 8),
                            itemCount: items.length + (isThread ? 1 : 0),
                            findChildIndexCallback: (k) => keyIndex[k],
                            itemBuilder: (context, i) {
                              if (isThread && i == items.length) return _ThreadRootCard(root: widget.threadRoot!, chat: c);
                              return items[items.length - 1 - i];
                            },
                          ),
                        ),
                      Positioned(
                        top: 0,
                        left: 0,
                        right: 0,
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                          _glassHeader(c, ms, p),
                          if (pinned != null) _PinnedBar(pin: pinned, onTap: () => _jumpTo(pinned['id']!), onClose: () => _unpin(c.id)),
                          if (trOn) Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 0), child: ClipRRect(borderRadius: BorderRadius.circular(18), child: _TranslateBar(chatId: c.id))),
                        ]),
                      ),
                      Positioned(
                        right: 14,
                        bottom: 12,
                        child: AnimatedScale(
                          scale: _showDown ? 1 : 0,
                          duration: const Duration(milliseconds: 280),
                          curve: _showDown ? Curves.easeOutBack : Curves.easeIn,
                          child: GlassIconButton(
                            icon: Icons.keyboard_arrow_down_rounded,
                            tooltip: tr('Вниз', 'Down'),
                            onTap: () => _scroll.animateTo(0, duration: const Duration(milliseconds: 380), curve: Curves.easeOutCubic),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (canWrite) _composer(c, p) else _ChannelBar(chat: c),
              ],
            ),
          ),
        ),
      ),
    );
  }

  final _pinKey = GlobalKey();
  String? _flashId;

  void _unpin(String chatId) => MsSettings.instance.update((x) => x.pinnedMessages.remove(chatId));

  void _pin(MsMessage m) {
    final author = _ms.isOutgoing(m) ? tr('Вы', 'You') : (_ms.user(m.senderId)?.name ?? '');
    MsSettings.instance.update((x) => x.pinnedMessages[widget.chatId] = {'id': m.id, 'text': m.preview(), 'author': author});
    context.msToast(tr('Сообщение закреплено', 'Message pinned'), icon: Icons.push_pin_rounded);
  }

  /// Тап по закрепу: прокрутить к сообщению и подсветить его.
  Future<void> _jumpTo(String id) async {
    final msgs = _ms.messagesFor(widget.chatId, _root);
    final idx = msgs.indexWhere((m) => m.id == id);
    if (idx < 0 || !_scroll.hasClients) {
      context.msToast(tr('Сообщение не загружено', 'Message is not loaded'), icon: Icons.push_pin_outlined);
      return;
    }
    setState(() => _flashId = id);
    final ctx = _pinKey.currentContext;
    if (ctx == null) {
      final guess = (msgs.length - 1 - idx) * 64.0;
      await _scroll.animateTo(guess.clamp(0, _scroll.position.maxScrollExtent), duration: const Duration(milliseconds: 420), curve: Curves.easeOutCubic);
    }
    await Future<void>.delayed(const Duration(milliseconds: 30));
    final ctx2 = _pinKey.currentContext;
    if (ctx2 != null && ctx2.mounted) await Scrollable.ensureVisible(ctx2, alignment: .5, duration: const Duration(milliseconds: 380), curve: Curves.easeOutCubic);
    await Future<void>.delayed(const Duration(milliseconds: 1200));
    if (mounted) setState(() => _flashId = null);
  }

  /// Плавающая стеклянная шапка: ‹ назад, капсула с именем и статусом, аватар (меню).
  Widget _glassHeader(MsChat c, MsController ms, MsPalette p) {
    final peer = ms.peerOf(c);
    final typing = ms.typingIn(c.id);
    String sub;
    var accentSub = false;
    if (_root != null) {
      final n = ms.messagesFor(c.id, _root).length;
      sub = tr('$n ${plural(n, 'комментарий', 'комментария', 'комментариев')}', '$n comments');
    } else if (typing.isNotEmpty) {
      sub = c.kind == ChatKind.direct ? tr('печатает…', 'typing…') : tr('${typing.first.name} печатает…', '${typing.first.name} is typing…');
      accentSub = true;
    } else if (c.isSaved) {
      sub = tr('сообщения для себя', 'notes to self');
    } else if (c.isBot) {
      sub = tr('бот', 'bot');
    } else if (c.kind == ChatKind.direct) {
      sub = presence(peer);
      accentSub = peer?.online ?? false;
    } else if (c.kind == ChatKind.channel) {
      sub = '${tr('канал', 'channel')} · ${membersLabel(c)}';
    } else {
      sub = membersLabel(c);
    }
    final title = _root != null ? tr('Комментарии', 'Comments') : ms.titleOf(c);
    final menuItems = <PopupMenuEntry<String>>[
      PopupMenuItem(value: 'info', child: _MenuRow(Icons.info_outline_rounded, c.kind == ChatKind.direct ? tr('Профиль', 'Profile') : tr('Информация', 'Info'))),
      if (c.kind == ChatKind.direct && !c.isSaved) PopupMenuItem(value: 'call', child: _MenuRow(Icons.call_outlined, tr('Позвонить', 'Call'))),
      if (c.kind == ChatKind.direct && !c.isSaved && c.peerId != null)
        PopupMenuItem(
          value: 'contact',
          child: _MenuRow(ms.contactOf(c.peerId) == null ? Icons.person_add_alt_1_outlined : Icons.edit_outlined, ms.contactOf(c.peerId) == null ? tr('Добавить в контакты', 'Add to contacts') : tr('Изменить контакт', 'Edit contact')),
        ),
      PopupMenuItem(value: 'mute', child: _MenuRow(c.muted ? Icons.volume_up_outlined : Icons.volume_off_outlined, c.muted ? tr('Включить звук', 'Unmute') : tr('Без звука', 'Mute'))),
      PopupMenuItem(value: 'pin', child: _MenuRow(Icons.push_pin_outlined, c.pinned ? tr('Открепить чат', 'Unpin chat') : tr('Закрепить чат', 'Pin chat'))),
      PopupMenuItem(value: 'tr', child: _MenuRow(Icons.translate_rounded, MsTranslate.instance.isChatOn(c.id) ? tr('Отменить перевод чата', 'Stop translating') : tr('Переводить чат', 'Translate chat'))),
      PopupMenuItem(value: 'wall', child: _MenuRow(Icons.wallpaper_rounded, tr('Обои чата', 'Chat wallpaper'))),
    ];
    Future<void> onMenu(String v) async {
      switch (v) {
        case 'mute':
          await ms.setMuted(c, !c.muted);
        case 'wall':
          if (mounted) Navigator.of(context).push(msRoute(WallpaperScreen(chatId: c.id)));
        case 'info':
          _openInfo(c);
        case 'contact':
          if (c.peerId != null) await showContactSheet(context, c.peerId!);
        case 'call':
          context.msToast(tr('Звонки появятся в следующих версиях', 'Calls are coming soon'), icon: Icons.call_rounded);
        case 'pin':
          await ms.setPinned(c, !c.pinned);
        case 'tr':
          await MsTranslate.instance.setChatOn(c.id, !MsTranslate.instance.isChatOn(c.id));
      }
    }

    return GlassTopBar(
      leading: GlassIconButton(
        key: const ValueKey('chat-back'),
        icon: Icons.arrow_back_ios_new_rounded,
        tooltip: tr('Назад', 'Back'),
        onTap: () => Navigator.maybePop(context),
      ),
      center: PressScale(
        scale: .95,
        onTap: _root == null ? () => _openInfo(c) : null,
        child: GlassBox(
          radius: 22,
          height: 46,
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              NameLine(
                name: title,
                verified: _root == null && (((peer?.verified ?? false) && !c.isSaved) || c.isVerified),
                emoji: _root == null ? peer?.emojiStatus : null,
                emojiUrl: _root == null && !c.isSaved ? peer?.statusEmojiUrl : null,
                bot: _root == null && c.isBot,
                muted: c.muted,
                style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: p.ink, height: 1.15),
              ),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                child: Text(
                  sub,
                  key: ValueKey(sub),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, height: 1.15, color: accentSub ? p.online : p.muted),
                ),
              ),
            ],
          ),
        ),
      ),
      trailing: [
        if (_root == null)
          PopupMenuButton<String>(
            tooltip: tr('Меню', 'Menu'),
            offset: const Offset(0, 54),
            onSelected: onMenu,
            itemBuilder: (_) => menuItems,
            child: GlassBox(circle: true, width: 46, height: 46, padding: const EdgeInsets.all(2), child: ChatAvatar(c, size: 40, showOnline: false, hero: true)),
          )
        else
          const SizedBox(width: 46),
      ],
    );
  }

  List<Widget> _buildItems(List<MsMessage> msgs, MsChat c) {
    final out = <Widget>[];
    DateTime? day;
    var unreadShown = false;
    for (var i = 0; i < msgs.length; i++) {
      final m = msgs[i];
      final d = DateTime(m.createdAt.year, m.createdAt.month, m.createdAt.day);
      if (day != d) {
        day = d;
        out.add(_ServiceChip(dayChip(m.createdAt)));
      }
      final uf = _unreadFrom;
      if (!unreadShown && uf != null && m.createdAt.isAfter(uf) && !_ms.isOutgoing(m)) {
        unreadShown = true;
        out.add(const _UnreadDivider());
      }
      if (m.isSystem) {
        out.add(_ServiceChip(m.body));
        continue;
      }
      final prev = i > 0 ? msgs[i - 1] : null;
      final next = i < msgs.length - 1 ? msgs[i + 1] : null;
      bool same(MsMessage? o) =>
          o != null &&
          !o.isSystem &&
          o.senderId == m.senderId &&
          o.senderBot == m.senderBot &&
          !o.isSticker &&
          !m.isSticker &&
          o.createdAt.difference(m.createdAt).inMinutes.abs() < 5 &&
          DateTime(o.createdAt.year, o.createdAt.month, o.createdAt.day) == d;
      out.add(
        MsSafeItem(
          key: ValueKey(m.clientId ?? m.id),
          child: _wrapFresh(m, MessageBubble(
            message: m,
            chat: c,
            firstInGroup: !same(prev),
            lastInGroup: !same(next),
            inThread: _root != null,
            highlight: _flashId == m.id,
            onPin: _root == null ? () => _pin(m) : null,
            onReply: () {
              setState(() {
                _replyTo = m;
                _editing = null;
              });
              _focus.requestFocus();
            },
            onEdit: () {
              setState(() {
                _editing = m;
                _replyTo = null;
                _text.setEncoded(m.body);
              });
              _focus.requestFocus();
            },
          )),
        ),
      );
    }
    return out;
  }

  final DateTime _openedAt = DateTime.now();

  /// Новые сообщения въезжают с пружиной; закреплённое получает ключ для прокрутки.
  Widget _wrapFresh(MsMessage m, Widget child) {
    final out = _ms.isOutgoing(m);
    final pin = _root == null ? MsSettings.instance.pinnedFor(widget.chatId) : null;
    final pinId = pin?['id'];
    var w = child;
    if (pinId != null && pinId == m.id) w = KeyedSubtree(key: _pinKey, child: w);
    final fresh = m.createdAt.isAfter(_openedAt) || m.state == SendState.pending;
    return SlideFadeIn(
      enabled: fresh,
      offset: Offset(out ? .12 : -.12, .5),
      scaleFrom: .88,
      alignment: out ? Alignment.bottomRight : Alignment.bottomLeft,
      child: w,
    );
  }

  /// Плавающий стеклянный композер: скрепка · капсула ввода с кнопкой эмодзи · микрофон ⇄ отправка.
  Widget _composer(MsChat c, MsPalette p) {
    final s = MsSettings.instance;
    final hasText = _text.text.trim().isNotEmpty;
    final banner = _editing ?? _replyTo;
    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedSize(
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOutCubic,
            child: banner == null
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 2),
                    child: GlassBox(
                      radius: 22,
                      padding: const EdgeInsets.fromLTRB(14, 6, 2, 6),
                      child: Row(
                        children: [
                          Icon(_editing != null ? Icons.edit_rounded : Icons.reply_rounded, color: p.accent, size: 22),
                          const SizedBox(width: 10),
                          Container(width: 3, height: 34, decoration: BoxDecoration(color: p.accent, borderRadius: BorderRadius.circular(2))),
                          const SizedBox(width: 9),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _editing != null ? tr('Редактирование', 'Editing') : (_ms.user(banner.senderId)?.name ?? ''),
                                  style: TextStyle(color: p.accent, fontWeight: FontWeight.w800, fontSize: 14),
                                ),
                                Text(banner.preview(), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: p.ink, fontSize: 14)),
                              ],
                            ),
                          ),
                          IconButton(
                            icon: Icon(Icons.close_rounded, color: p.muted),
                            onPressed: () => setState(() {
                              if (_editing != null) _text.clear();
                              _editing = null;
                              _replyTo = null;
                            }),
                          ),
                        ],
                      ),
                    ),
                  ),
          ),
          if (c.botHandle == 'stickers' && banner == null && !hasText) StickersBotBar(onCommand: _botCommand),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 6, 10, 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                GlassIconButton(key: const ValueKey('attach'), icon: Icons.attach_file_rounded, size: 46, tooltip: tr('Фото', 'Photo'), onTap: _attach),
                const SizedBox(width: 8),
                Expanded(
                  child: GlassBox(
                    radius: 23,
                    padding: const EdgeInsets.only(left: 16, right: 2),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 46),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _text,
                              focusNode: _focus,
                              onTap: () {
                                if (_emojiOpen) setState(() => _emojiOpen = false);
                              },
                              minLines: 1,
                              maxLines: 6,
                              textCapitalization: TextCapitalization.sentences,
                              textInputAction: s.sendByEnter ? TextInputAction.send : TextInputAction.newline,
                              onSubmitted: s.sendByEnter ? (_) => _send() : null,
                              onChanged: (_) => _ms.userTyping(c.id),
                              style: TextStyle(fontSize: s.textSize, color: p.ink),
                              decoration: InputDecoration(
                                filled: false,
                                isDense: true,
                                hintText: _root != null
                                    ? tr('Комментарий', 'Comment')
                                    : (c.kind == ChatKind.channel ? tr('Публикация', 'Broadcast') : tr('Сообщение', 'Message')),
                                hintStyle: TextStyle(color: p.muted, fontSize: s.textSize),
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                contentPadding: const EdgeInsets.fromLTRB(0, 13, 4, 13),
                              ),
                            ),
                          ),
                          IconButton(
                            key: const ValueKey('emoji-toggle'),
                            tooltip: _emojiOpen ? tr('Клавиатура', 'Keyboard') : tr('Эмодзи', 'Emoji'),
                            visualDensity: VisualDensity.compact,
                            icon: Icon(_emojiOpen ? Icons.keyboard_alt_outlined : Icons.emoji_emotions_outlined, color: _emojiOpen ? p.accent : p.muted),
                            onPressed: _toggleEmoji,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 280),
                  switchInCurve: Curves.easeOutBack,
                  switchOutCurve: Curves.easeIn,
                  transitionBuilder: (w, a) => RotationTransition(
                    turns: Tween<double>(begin: -.2, end: 0).animate(a),
                    child: ScaleTransition(scale: a, child: w),
                  ),
                  child: hasText
                      ? GlassIconButton(
                          key: const ValueKey('send'),
                          size: 46,
                          filled: p.accent,
                          tooltip: tr('Отправить', 'Send'),
                          icon: _editing != null ? Icons.check_rounded : Icons.arrow_upward_rounded,
                          onTap: _send,
                        )
                      : GlassIconButton(
                          key: const ValueKey('mic'),
                          size: 46,
                          icon: Icons.mic_none_rounded,
                          tooltip: tr('Голосовое', 'Voice'),
                          onTap: () => context.msToast(tr('Голосовые сообщения скоро появятся', 'Voice messages are coming soon'), icon: Icons.mic_rounded),
                        ),
                ),
              ],
            ),
          ),
          if (_emojiOpen)
            ClipRRect(
              borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
              child: EmojiStickerPanel(onEmoji: _insertEmoji, onBackspace: _emojiBackspace, onCustomEmoji: _insertCustomEmoji, onSticker: _sendSticker),
            ),
        ],
      ),
    );
  }
}

/// Плавающая стеклянная капсула закреплённого сообщения.
class _PinnedBar extends StatelessWidget {
  const _PinnedBar({required this.pin, required this.onTap, required this.onClose});
  final Map<String, String> pin;
  final VoidCallback onTap, onClose;
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      child: SlideFadeIn(
        offset: const Offset(0, -.3),
        child: PressScale(
          scale: .97,
          onTap: onTap,
          child: GlassBox(
            key: const ValueKey('pinned-bar'),
            radius: 22,
            height: 48,
            padding: const EdgeInsets.only(left: 12, right: 2),
            child: Row(children: [
              Container(width: 3, height: 30, decoration: BoxDecoration(color: p.accent, borderRadius: BorderRadius.circular(2))),
              const SizedBox(width: 10),
              Expanded(
                child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(tr('Закреплённое сообщение', 'Pinned message'), style: TextStyle(color: p.accent, fontWeight: FontWeight.w800, fontSize: 13, height: 1.2)),
                  Text(pin['text'] ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: p.ink, fontSize: 14, height: 1.25)),
                ]),
              ),
              IconButton(icon: Icon(Icons.close_rounded, color: p.muted, size: 20), tooltip: tr('Открепить', 'Unpin'), onPressed: onClose),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Хвостик пузыря у последнего сообщения в группе.
class _TailPainter extends CustomPainter {
  _TailPainter(this.color, this.out);
  final Color color;
  final bool out;
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    if (out) {
      canvas.translate(w, 0);
      canvas.scale(-1, 1);
    }
    final path = Path()
      ..moveTo(w, 0)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..quadraticBezierTo(w * .8, h * .78, w, h * .2)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _TailPainter old) => old.color != color || old.out != out;
}

class _MenuRow extends StatelessWidget {
  const _MenuRow(this.icon, this.text);
  final IconData icon;
  final String text;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(icon, size: 21, color: context.pal.muted),
      const SizedBox(width: 12),
      Text(text, style: TextStyle(color: context.pal.ink)),
    ],
  );
}

class _ServiceChip extends StatelessWidget {
  const _ServiceChip(this.text);
  final String text;
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Center(
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: p.dark ? .38 : .22),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.white.withValues(alpha: .1)),
        ),
        child: Text(
          text,
          style: const TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}

class _UnreadDivider extends StatelessWidget {
  const _UnreadDivider();
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8, horizontal: 40),
      padding: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(color: p.panel.withValues(alpha: .8), borderRadius: BorderRadius.circular(16), border: Border.all(color: Colors.white.withValues(alpha: p.dark ? .08 : .6))),
      alignment: Alignment.center,
      child: Text(
        tr('Непрочитанные сообщения', 'Unread messages'),
        style: TextStyle(color: p.muted, fontWeight: FontWeight.w700, fontSize: 13.5),
      ),
    );
  }
}

class _EmptyChat extends StatelessWidget {
  const _EmptyChat({required this.chat});
  final MsChat chat;
  @override
  Widget build(BuildContext context) {
    final ms = context.ms;
    return Center(
      child: GestureDetector(
        onTap: () => ms.send(chat.id, '👋'),
        child: Container(
          margin: const EdgeInsets.all(32),
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(color: Colors.black.withValues(alpha: .28), borderRadius: BorderRadius.circular(28), border: Border.all(color: Colors.white.withValues(alpha: .14))),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                tr('Здесь пока ничего нет…', 'No messages here yet…'),
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16),
              ),
              const SizedBox(height: 6),
              Text(
                tr('Отправьте сообщение или нажмите на приветствие.', 'Send a message or tap the greeting below.'),
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white, fontSize: 14),
              ),
              const SizedBox(height: 10),
              const Text('👋', style: TextStyle(fontSize: 64)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Нижняя панель канала для подписчиков (как в Telegram: «Без звука»).
class _ChannelBar extends StatelessWidget {
  const _ChannelBar({required this.chat});
  final MsChat chat;
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final ms = context.ms;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
        child: PressScale(
          scale: .96,
          onTap: () => ms.setMuted(chat, !chat.muted),
          child: GlassBox(
            radius: 24,
            height: 48,
            child: Center(
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(chat.muted ? Icons.volume_up_rounded : Icons.volume_off_rounded, color: p.accent, size: 20),
                const SizedBox(width: 8),
                Text(
                  chat.muted ? tr('Включить звук', 'Unmute') : tr('Без звука', 'Mute'),
                  style: TextStyle(color: p.accent, fontSize: 16, fontWeight: FontWeight.w800),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Пост, к которому открыты комментарии.
class _ThreadRootCard extends StatelessWidget {
  const _ThreadRootCard({required this.root, required this.chat});
  final MsMessage root;
  final MsChat chat;
  @override
  Widget build(BuildContext context) => Column(
    children: [
      MessageBubble(message: root, chat: chat, firstInGroup: true, lastInGroup: true, onReply: () {}, onEdit: () {}, inThread: true, isRootPreview: true),
      _ServiceChip(tr('Начало обсуждения', 'Discussion started')),
    ],
  );
}

class MessageBubble extends StatefulWidget {
  const MessageBubble({
    super.key,
    required this.message,
    required this.chat,
    required this.firstInGroup,
    required this.lastInGroup,
    required this.onReply,
    required this.onEdit,
    this.inThread = false,
    this.isRootPreview = false,
    this.highlight = false,
    this.onPin,
  });
  final MsMessage message;
  final MsChat chat;
  final bool firstInGroup, lastInGroup, inThread, isRootPreview, highlight;
  final VoidCallback onReply, onEdit;
  final VoidCallback? onPin;
  @override
  State<MessageBubble> createState() => _MessageBubbleState();
}

class _MessageBubbleState extends State<MessageBubble> {
  double _dx = 0;

  @override
  Widget build(BuildContext context) {
    final ms = context.ms;
    final p = context.pal;
    final s = MsSettings.instance;
    final m = widget.message;
    final c = widget.chat;
    final post = c.kind == ChatKind.channel && m.threadRootId == null;
    final out = ms.isOutgoing(m) && !post;
    final showName = (c.kind == ChatKind.group || (widget.inThread && !widget.isRootPreview) || post) && !out && widget.firstInGroup;
    final showAvatar = c.kind == ChatKind.group && !out || (widget.inThread && !out && !widget.isRootPreview);
    final sender = ms.user(m.senderId);
    final width = MediaQuery.sizeOf(context).width;
    final maxW = post ? width * .88 : width * .78;
    final r = Radius.circular(s.bubbleRadius);
    final small = Radius.circular(s.bubbleRadius * .3);
    final bg = out ? p.bubbleOut : p.bubbleIn;
    final ink = out ? p.outInk : p.inInk;
    final meta = out ? p.outMeta : p.inMeta;
    final hasCe = m.kind == 'text' && !m.isDeleted && m.body.contains('[ce:');
    final big = s.largeEmoji && m.kind == 'text' && !m.isDeleted && (isJumboEmoji(m.body) || (hasCe && isJumboCustomEmoji(m.body)));
    final state = ms.stateOf(m);

    Widget timeRowOf(Color meta) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (post && m.views > 0) ...[
          Icon(Icons.visibility_outlined, size: 14, color: meta),
          const SizedBox(width: 3),
          Text(compactCount(m.views), style: TextStyle(fontSize: 12, color: meta)),
          const SizedBox(width: 6),
        ],
        if (m.editedAt != null && !m.isDeleted) Text('${tr('изм.', 'edited')} ', style: TextStyle(fontSize: 12, color: meta)),
        Text(hm(m.createdAt), style: TextStyle(fontSize: 12, color: meta)),
        if (out) ...[const SizedBox(width: 3), SendTicks(state, color: meta, size: 16)],
      ],
    );
    final timeRow = timeRowOf(meta);

    Widget content;
    if (m.isDeleted) {
      content = Text(
        tr('Сообщение удалено', 'Message deleted'),
        style: TextStyle(fontStyle: FontStyle.italic, color: meta, fontSize: s.textSize - 1),
      );
    } else if (big && hasCe) {
      content = Padding(padding: const EdgeInsets.only(bottom: 22), child: JumboCustomEmoji(m.body));
    } else if (big) {
      content = Text(m.body, style: TextStyle(fontSize: emojiCount(m.body) <= 3 ? 56 : 40));
    } else if (hasCe) {
      content = Text.rich(
        TextSpan(children: [
          ...customEmojiSpans(m.body, size: (s.textSize * 1.35).clamp(20.0, 26.0)),
          WidgetSpan(child: SizedBox(width: out ? 64 : (post && m.views > 0 ? 100 : 44), height: 10)),
        ]),
        style: TextStyle(fontSize: s.textSize, color: ink, height: 1.3),
      );
    } else {
      content = Text.rich(
        TextSpan(
          children: [
            TextSpan(text: m.body),
            // место под время справа внизу, как в Telegram
            WidgetSpan(child: SizedBox(width: out ? 64 : (post && m.views > 0 ? 100 : 44), height: 10)),
          ],
        ),
        style: TextStyle(fontSize: s.textSize, color: ink, height: 1.3),
      );
    }

    final reply = m.replyToId == null ? null : ms.messagesFor(m.chatId, m.threadRootId).where((x) => x.id == m.replyToId).firstOrNull;
    final hasImage = m.isImage && !m.isDeleted;

    final imageOnly = hasImage && m.body.isEmpty;
    final tail = widget.lastInGroup && !big && !post && !imageOnly;
    final radius = BorderRadius.only(
      topLeft: out || widget.firstInGroup ? r : small,
      bottomLeft: out ? r : (tail ? Radius.zero : small),
      topRight: !out || widget.firstInGroup ? r : small,
      bottomRight: out ? (tail ? Radius.zero : small) : r,
    );
    // входящие в тёмной теме — матовое стекло поверх обоев
    final glassIn = !out && p.dark && !big && !Glass.cheap;
    final fill = widget.highlight ? Color.alphaBlend(p.accent.withValues(alpha: .38), bg) : bg;
    final padded = !imageOnly || showName || reply != null || m.reactionList.isNotEmpty;

    Widget bubble = AnimatedContainer(
      duration: const Duration(milliseconds: 380),
      constraints: BoxConstraints(maxWidth: maxW),
      decoration: big
          ? null
          : BoxDecoration(
              color: fill,
              borderRadius: radius,
              border: !out && p.dark ? Border.all(color: Colors.white.withValues(alpha: .07), width: .8) : null,
              boxShadow: glassIn
                  ? null
                  : [BoxShadow(color: Colors.black.withValues(alpha: p.dark ? .22 : .07), blurRadius: 6, offset: const Offset(0, 2))],
            ),
      // Clip.antiAlias при decoration == null в релизе даёт ErrorWidget (серый ящик на весь список).
      clipBehavior: big ? Clip.none : Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (hasImage)
            imageOnly
                ? Stack(
                    children: [
                      _BubbleImage(m, maxW: maxW),
                      // плавающая тёмная капсула со временем в углу фото
                      Positioned(
                        right: 8,
                        bottom: 8,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(color: Colors.black.withValues(alpha: .45), borderRadius: BorderRadius.circular(12)),
                          child: timeRowOf(Colors.white),
                        ),
                      ),
                    ],
                  )
                : _BubbleImage(m, maxW: maxW),
          if (padded)
            Padding(
              padding: big ? EdgeInsets.zero : const EdgeInsets.fromLTRB(12, 7, 10, 7),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (showName)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 2),
                      child: NameLine(
                        name: post ? c.title : (sender?.name ?? '…'),
                        verified: !post && (sender?.verified ?? false),
                        style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: post ? p.accent : peerColor(m.senderId)),
                      ),
                    ),
                  if (reply != null) _ReplyQuote(reply, out: out),
                  if (!imageOnly)
                    Stack(
                      children: [
                        content,
                        Positioned(
                          right: 0,
                          bottom: 0,
                          child: big
                              ? Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(color: Colors.black.withValues(alpha: .35), borderRadius: BorderRadius.circular(12)),
                                  child: timeRowOf(Colors.white),
                                )
                              : timeRow,
                        ),
                      ],
                    ),
                  if (!imageOnly) _TranslationFoot(message: m, ink: ink, meta: meta, size: s.textSize),
                  if (m.fromBot && m.loginCode != null && !m.isDeleted) _CopyCodeButton(code: m.loginCode!, color: p.accent),
                  if (m.reactionList.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 6, bottom: 2),
                      child: _Reactions(m, out: out),
                    ),
                ],
              ),
            ),
          if (post && !widget.inThread && c.commentsEnabled) _CommentsBar(m, chat: c),
        ],
      ),
    );

    if (m.isSticker && !m.isDeleted && m.mediaUrl != null) {
      bubble = Column(
        crossAxisAlignment: out ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (reply != null) ConstrainedBox(constraints: BoxConstraints(maxWidth: maxW * .7), child: _ReplyQuote(reply, out: false)),
          StickerView(key: ValueKey('sticker-msg-${m.id}'), url: m.mediaUrl!, time: timeRowOf(Colors.white)),
          if (m.reactionList.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: _Reactions(m, out: out)),
        ],
      );
    } else if (glassIn) {
      bubble = ClipRRect(
        borderRadius: radius,
        child: BackdropFilter.grouped(filter: ui.ImageFilter.blur(sigmaX: 14, sigmaY: 14), child: bubble),
      );
    }
    if (tail && !m.isSticker) {
      bubble = Stack(
        clipBehavior: Clip.none,
        children: [
          bubble,
          Positioned(
            bottom: 0,
            left: out ? null : -7,
            right: out ? -7 : null,
            child: CustomPaint(size: const Size(7, 14), painter: _TailPainter(fill, out)),
          ),
        ],
      );
    }

    if (m.state == SendState.failed) {
      bubble = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            icon: Icon(Icons.error_rounded, color: p.danger),
            tooltip: tr('Повторить', 'Retry'),
            onPressed: () => ms.retry(m),
          ),
          Flexible(child: bubble),
        ],
      );
    }

    final row = Row(
      mainAxisAlignment: out ? MainAxisAlignment.end : MainAxisAlignment.start,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        if (showAvatar)
          Padding(
            padding: const EdgeInsets.only(right: 9),
            child: widget.lastInGroup
                ? GestureDetector(
                    onTap: () => Navigator.of(context).push(msRoute(UserProfileScreen(userId: m.senderId))),
                    child: MsAvatar.user(sender, size: 36),
                  )
                : const SizedBox(width: 36),
          ),
        Flexible(child: bubble),
      ],
    );

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onLongPress: widget.isRootPreview ? null : () => _actions(context),
      onDoubleTap: m.isDeleted || widget.isRootPreview ? null : () => ms.toggleReaction(m, '❤️'),
      onHorizontalDragUpdate: m.isDeleted || widget.isRootPreview ? null : (d) => setState(() => _dx = (_dx + d.delta.dx).clamp(-70, 0)),
      onHorizontalDragEnd: (_) {
        if (_dx < -50) widget.onReply();
        setState(() => _dx = 0);
      },
      child: Padding(
        padding: EdgeInsets.fromLTRB(8, widget.firstInGroup ? 4 : 1.5, 8, widget.lastInGroup ? 4 : 1.5),
        child: Stack(
          alignment: Alignment.centerRight,
          children: [
            if (_dx < -10)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: CircleAvatar(
                  radius: 15,
                  backgroundColor: Colors.black26,
                  child: Icon(Icons.reply_rounded, size: 18, color: Colors.white.withValues(alpha: (-_dx / 50).clamp(0, 1))),
                ),
              ),
            AnimatedContainer(
              duration: Duration(milliseconds: _dx == 0 ? 180 : 0),
              transform: Matrix4.translationValues(_dx, 0, 0),
              child: row,
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _actions(BuildContext context) async {
    final ms = context.msRead;
    final m = widget.message;
    final p = context.pal;
    final mine = ms.isOutgoing(m);
    final canDelete = mine || widget.chat.role.canManage;
    HapticFeedback.mediumImpact();
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      elevation: 0,
      builder: (s) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!m.isDeleted)
                GlassBox(
                  radius: 30,
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final e in quickReactions)
                        InkResponse(
                          onTap: () => Navigator.pop(s, 'react:$e'),
                          child: Padding(
                            padding: const EdgeInsets.all(6),
                            child: Text(e, style: TextStyle(fontSize: m.reactions[e]?.contains(ms.uid) == true ? 30 : 26)),
                          ),
                        ),
                    ],
                  ),
                ),
              const SizedBox(height: 10),
              Material(
                color: p.card,
                borderRadius: BorderRadius.circular(22),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (!m.isDeleted && m.state != SendState.failed)
                      ListTile(leading: const Icon(Icons.reply_rounded), title: Text(tr('Ответить', 'Reply')), onTap: () => Navigator.pop(s, 'reply')),
                    if (!m.isDeleted && m.body.isNotEmpty)
                      ListTile(leading: const Icon(Icons.copy_rounded), title: Text(tr('Копировать', 'Copy')), onTap: () => Navigator.pop(s, 'copy')),
                    if (widget.onPin != null && !m.isDeleted && m.state != SendState.pending && m.state != SendState.failed)
                      ListTile(
                        leading: const Icon(Icons.push_pin_outlined),
                        title: Text(MsSettings.instance.pinnedFor(widget.chat.id)?['id'] == m.id ? tr('Открепить', 'Unpin') : tr('Закрепить', 'Pin')),
                        onTap: () => Navigator.pop(s, 'pin'),
                      ),
                    if (!m.isDeleted && MsSettings.instance.showTranslateButton && shouldOfferTranslate(m.body))
                      ListTile(
                        leading: const Icon(Icons.translate_rounded),
                        title: Text(tr('Перевести', 'Translate')),
                        onTap: () => Navigator.pop(s, 'translate'),
                      ),
                    if (mine && !m.isDeleted && m.kind == 'text' && m.state != SendState.pending)
                      ListTile(leading: const Icon(Icons.edit_outlined), title: Text(tr('Изменить', 'Edit')), onTap: () => Navigator.pop(s, 'edit')),
                    if (m.state == SendState.failed)
                      ListTile(
                        leading: const Icon(Icons.refresh_rounded),
                        title: Text(tr('Отправить снова', 'Resend')),
                        onTap: () => Navigator.pop(s, 'retry'),
                      ),
                    if (canDelete && !m.isDeleted)
                      ListTile(
                        leading: Icon(Icons.delete_outline_rounded, color: p.danger),
                        title: Text(tr('Удалить', 'Delete'), style: TextStyle(color: p.danger)),
                        onTap: () => Navigator.pop(s, 'delete'),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (choice == null || !context.mounted) return;
    try {
      if (choice.startsWith('react:')) {
        await ms.toggleReaction(m, choice.substring(6));
      } else if (choice == 'reply') {
        widget.onReply();
      } else if (choice == 'copy') {
        await Clipboard.setData(ClipboardData(text: m.body));
        if (context.mounted) context.msToast(tr('Скопировано', 'Copied'), icon: Icons.copy_rounded);
      } else if (choice == 'translate') {
        await MsTranslate.instance.translateMessage(m);
      } else if (choice == 'pin') {
        if (MsSettings.instance.pinnedFor(widget.chat.id)?['id'] == m.id) {
          await MsSettings.instance.update((x) => x.pinnedMessages.remove(widget.chat.id));
        } else {
          widget.onPin?.call();
        }
      } else if (choice == 'edit') {
        widget.onEdit();
      } else if (choice == 'retry') {
        await ms.retry(m);
      } else if (choice == 'delete') {
        await ms.delete(m);
      }
    } catch (e) {
      if (context.mounted) context.msToast(errorText(e));
    }
  }
}

class _ReplyQuote extends StatelessWidget {
  const _ReplyQuote(this.m, {required this.out});
  final MsMessage m;
  final bool out;
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final color = out ? p.outInk : peerColor(m.senderId);
    return Container(
      margin: const EdgeInsets.only(bottom: 5),
      padding: const EdgeInsets.fromLTRB(9, 5, 10, 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: out ? .13 : .14),
        borderRadius: BorderRadius.circular(10),
        border: Border(left: BorderSide(color: color.withValues(alpha: out ? .75 : 1), width: 3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            context.ms.user(m.senderId)?.name ?? '',
            style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 13.5),
          ),
          Text(
            m.preview(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 14, color: out ? p.outInk : p.inInk),
          ),
        ],
      ),
    );
  }
}

class _Reactions extends StatelessWidget {
  const _Reactions(this.m, {required this.out});
  final MsMessage m;
  final bool out;
  @override
  Widget build(BuildContext context) {
    final ms = context.ms;
    final p = context.pal;
    return Wrap(
      spacing: 5,
      runSpacing: 5,
      children: [
        for (final r in m.reactionList)
          GestureDetector(
            onTap: () => ms.toggleReaction(m, r.emoji),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: r.userIds.contains(ms.uid) ? (out ? p.outMeta : p.accent) : (out ? p.outMeta : p.accent).withValues(alpha: .14),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(r.emoji, style: const TextStyle(fontSize: 15)),
                  const SizedBox(width: 4),
                  Text(
                    compactCount(r.count),
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: r.userIds.contains(ms.uid) ? Colors.white : (out ? p.outMeta : p.accent),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _CommentsBar extends StatelessWidget {
  const _CommentsBar(this.m, {required this.chat});
  final MsMessage m;
  final MsChat chat;
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final n = m.commentsCount;
    final comments = context.ms.messagesFor(chat.id, m.id);
    final faces = {for (final c in comments) c.senderId}.take(3).toList();
    return InkWell(
      onTap: () => Navigator.of(context).push(msRoute(ChatScreen(chatId: chat.id, threadRoot: m))),
      child: Container(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: p.separator, width: .6)),
        ),
        padding: const EdgeInsets.fromLTRB(10, 9, 8, 9),
        child: Row(
          children: [
            if (faces.isEmpty)
              Icon(Icons.forum_outlined, size: 20, color: p.accent)
            else
              SizedBox(
                width: 18.0 * faces.length + 8,
                height: 24,
                child: Stack(
                  children: [
                    for (var i = 0; i < faces.length; i++)
                      Positioned(
                        left: i * 18.0,
                        child: Container(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: p.bubbleIn, width: 2),
                          ),
                          child: MsAvatar.user(context.ms.user(faces[i]), size: 22),
                        ),
                      ),
                  ],
                ),
              ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                n == 0 ? tr('Прокомментировать', 'Leave a comment') : tr('$n ${plural(n, 'комментарий', 'комментария', 'комментариев')}', '$n comments'),
                style: TextStyle(color: p.accent, fontWeight: FontWeight.w700, fontSize: 15),
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: p.accent),
          ],
        ),
      ),
    );
  }
}

class _BubbleImage extends StatelessWidget {
  const _BubbleImage(this.m, {required this.maxW});
  final MsMessage m;
  final double maxW;
  @override
  Widget build(BuildContext context) {
    final w = (m.mediaMeta['w'] as num?)?.toDouble() ?? 4;
    final h = (m.mediaMeta['h'] as num?)?.toDouble() ?? 3;
    final ratio = (w / h).clamp(.6, 2.0);
    Widget img;
    final url = m.mediaUrl ?? '';
    if (m.localBytes != null) {
      img = Image.memory(Uint8List.fromList(m.localBytes!), fit: BoxFit.cover);
    } else if (url.startsWith('asset:')) {
      img = Image.asset(url.substring(6), fit: BoxFit.cover);
    } else if (url.startsWith('http')) {
      img = Image.network(
        url,
        fit: BoxFit.cover,
        loadingBuilder: (c, child, prog) => prog == null
            ? child
            : ColoredBox(
                color: Colors.black12,
                child: Center(child: CircularProgressIndicator(color: context.pal.accent)),
              ),
      );
    } else {
      img = const ColoredBox(color: Colors.black12);
    }
    return GestureDetector(
      onTap: () => Navigator.of(context).push(
        PageRouteBuilder<void>(
          opaque: false,
          barrierColor: Colors.black,
          pageBuilder: (c, a, _) => FadeTransition(
            opacity: a,
            child: GestureDetector(
              onTap: () => Navigator.pop(c),
              child: InteractiveViewer(maxScale: 5, child: Center(child: img)),
            ),
          ),
        ),
      ),
      child: SizedBox(
        width: maxW,
        height: maxW / ratio,
        child: Stack(
          fit: StackFit.expand,
          children: [
            img,
            if (m.state == SendState.pending)
              Container(
                color: Colors.black26,
                child: const Center(child: CircularProgressIndicator(color: Colors.white)),
              ),
          ],
        ),
      ),
    );
  }
}

class _TranslateBar extends StatelessWidget {
  const _TranslateBar({required this.chatId});
  final String chatId;
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final lang = MsSettings.instance.language == 'en' ? 'English' : 'русский';
    return Material(
      color: p.panel,
      child: Container(
        height: 42,
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: p.separator, width: .6)),
        ),
        padding: const EdgeInsets.only(left: 16, right: 4),
        child: Row(
          children: [
            Icon(Icons.translate_rounded, size: 18, color: p.accent),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                tr('Перевод на $lang', 'Translating to $lang'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: p.ink),
              ),
            ),
            IconButton(
              tooltip: tr('Закрыть', 'Close'),
              icon: Icon(Icons.close_rounded, color: p.muted, size: 20),
              onPressed: () => MsTranslate.instance.setChatOn(chatId, false),
            ),
          ],
        ),
      ),
    );
  }
}

class _TranslationFoot extends StatelessWidget {
  const _TranslationFoot({required this.message, required this.ink, required this.meta, required this.size});
  final MsMessage message;
  final Color ink, meta;
  final double size;
  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: MsTranslate.instance,
      builder: (context, _) {
        final e = MsTranslate.instance.entry(message.id);
        if (e.status == TrStatus.idle) return const SizedBox.shrink();
        if (e.status == TrStatus.loading) {
          return Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              tr('Перевод…', 'Translating…'),
              style: TextStyle(fontSize: size - 2, color: meta, fontStyle: FontStyle.italic),
            ),
          );
        }
        if (e.status == TrStatus.error) {
          return Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  e.error ?? tr('Не удалось перевести', 'Translation failed'),
                  style: TextStyle(fontSize: size - 2, color: meta),
                ),
                GestureDetector(
                  onTap: () => MsTranslate.instance.translateMessage(message),
                  child: Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      tr('Повторить', 'Retry'),
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: context.pal.accent),
                    ),
                  ),
                ),
              ],
            ),
          );
        }
        if (e.result == null || e.showOriginal) {
          if (e.result != null && e.showOriginal) {
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => MsTranslate.instance.toggleOriginal(message.id),
              child: Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  tr('Показать перевод', 'Show translation'),
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: context.pal.accent),
                ),
              ),
            );
          }
          return const SizedBox.shrink();
        }
        return Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(height: 1, color: meta.withValues(alpha: .35), margin: const EdgeInsets.only(bottom: 6)),
              Text(
                e.result!.text,
                style: TextStyle(fontSize: size, color: ink, height: 1.3),
              ),
              const SizedBox(height: 4),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => MsTranslate.instance.toggleOriginal(message.id),
                child: Text(
                  tr('Показать оригинал', 'Show original'),
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: context.pal.accent),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}


/// Кнопка «Скопировать код» под сообщением с кодом входа от @remsg.
class _CopyCodeButton extends StatelessWidget {
  const _CopyCodeButton({required this.code, required this.color});
  final String code;
  final Color color;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 2),
        child: PressScale(
          key: const ValueKey('copy-login-code'),
          scale: .95,
          onTap: () async {
            await Clipboard.setData(ClipboardData(text: code));
            HapticFeedback.lightImpact();
            if (context.mounted) context.msToast(tr('Код скопирован', 'Code copied'), icon: Icons.copy_rounded);
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            decoration: BoxDecoration(color: color.withValues(alpha: .14), borderRadius: BorderRadius.circular(14)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.copy_rounded, size: 17, color: color),
              const SizedBox(width: 8),
              Text(tr('Скопировать код', 'Copy code'), style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 14)),
              const SizedBox(width: 8),
              Text(code, style: TextStyle(color: color, fontWeight: FontWeight.w900, fontSize: 15, letterSpacing: 2, fontFeatures: const [FontFeature.tabularFigures()])),
            ]),
          ),
        ),
      );
}
