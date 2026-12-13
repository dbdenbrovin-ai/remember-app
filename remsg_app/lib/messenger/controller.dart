// Состояние REMsg: чаты, сообщения, очередь отправки, реалтайм и уведомления.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../device_identity.dart';
import '../models.dart' show newId;
import 'backend.dart';
import 'models.dart';
import 'settings.dart';

enum MsStatus { idle, loading, needsMigration, needsOnboarding, ready, error }

/// Событие для красивого баннера внутри приложения.
class MsBannerEvent {
  const MsBannerEvent({required this.chat, required this.sender, required this.text});
  final MsChat chat;
  final MsUser? sender;
  final String text;
}

/// Системное уведомление (реализация подставляется снаружи — см. messenger.dart).
typedef MsSystemNotifier = Future<void> Function({required String chatId, required String title, required String body, required int badge, required bool sound, required bool vibrate});

class MsController extends ChangeNotifier with WidgetsBindingObserver {
  MsController(this.backend, {this.systemNotifier});
  MsBackend backend;
  MsSystemNotifier? systemNotifier;

  static MsController? _instance;
  static MsController get instance => _instance!;
  static bool get hasInstance => _instance != null;
  static void install(MsController c) => _instance = c;

  MsStatus status = MsStatus.idle;
  String? error;
  MsUser? me;
  AccountBasics? account;
  final chats = <String, MsChat>{};
  final users = <String, MsUser>{};
  final _messages = <String, List<MsMessage>>{};
  final _hasMore = <String, bool>{};
  final _loadingKeys = <String>{};
  List<MsFolder> folders = [];
  final typing = <String, Map<String, DateTime>>{};
  final groupReads = <String, DateTime>{}; // чат → максимум last_read_at других участников
  /// Сохранённые контакты: userId → своё имя/фамилия (перекрывает имя везде).
  final contacts = <String, MsContact>{};
  final _rawUsers = <String, MsUser>{};
  /// Общедоступные стикерпаки и эмодзи-паки (+ свои черновики).
  List<MsPack> packs = [];
  bool packsLoaded = false;
  bool realtimeConnected = false;
  bool foreground = true;
  String? openChatKey;
  final _banners = StreamController<MsBannerEvent>.broadcast();
  Stream<MsBannerEvent> get banners => _banners.stream;
  final _outbox = <MsMessage>[];
  Timer? _flushTimer, _presenceTimer, _chatsDebounce, _typingSweep;
  final _readDebounce = <String, Timer>{};
  DateTime _lastTypingSent = DateTime(2000);
  bool _started = false;
  bool _observing = false;

  String? get uid => backend.uid;
  int get totalUnread => chats.values.where((c) => !c.muted && !c.archived).fold(0, (a, c) => a + c.unread);
  int get pendingCount => _outbox.length;

  List<MsChat> get sortedChats {
    final l = chats.values.where((c) => !c.archived).toList();
    l.sort((a, b) {
      if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
      if (a.pinned && b.pinned) return b.pinnedAt!.compareTo(a.pinnedAt!);
      return b.sortAt.compareTo(a.sortAt);
    });
    return l;
  }

  List<MsChat> get archivedChats => chats.values.where((c) => c.archived).toList()..sort((a, b) => b.sortAt.compareTo(a.sortAt));

  String keyFor(String chatId, [String? threadRoot]) => threadRoot == null ? chatId : 'thread:$threadRoot';
  List<MsMessage> messagesFor(String chatId, [String? threadRoot]) => _messages[keyFor(chatId, threadRoot)] ?? const [];
  bool hasMore(String chatId, [String? threadRoot]) => _hasMore[keyFor(chatId, threadRoot)] ?? true;
  bool isLoaded(String chatId, [String? threadRoot]) => _messages.containsKey(keyFor(chatId, threadRoot));

  MsUser? user(String? id) => id == null ? null : (id == uid && me != null ? me : users[id]);

  MsUser? peerOf(MsChat c) => c.kind == ChatKind.direct ? user(c.peerId ?? uid) : null;

  /// Своё ли сообщение: сообщения ботов хранятся с sender_id = мы, но это входящие.
  bool isOutgoing(MsMessage m) => m.senderId == uid && m.senderBot == null;

  String titleOf(MsChat c) {
    if (c.kind == ChatKind.bot) return c.title.isNotEmpty ? c.title : (c.botHandle == 'stickers' ? 'Stickers' : 'REMsg');
    if (c.kind != ChatKind.direct) return c.title;
    if (c.isSaved) return MsSettings.instance.language == 'en' ? 'Saved Messages' : 'Избранное';
    return peerOf(c)?.name ?? '…';
  }

  // ------------------------------------------------------------------ lifecycle
  Future<void> start() async {
    if (_started && status != MsStatus.error) return;
    _started = true;
    if (!_observing) {
      WidgetsBinding.instance.addObserver(this);
      _observing = true;
    }
    status = MsStatus.loading;
    error = null;
    notifyListeners();
    try {
      if (!await backend.schemaReady()) {
        status = MsStatus.needsMigration;
        notifyListeners();
        return;
      }
      account = await backend.accountProfile();
      me = await backend.loadMyProfile();
      if (me == null) {
        status = MsStatus.needsOnboarding;
        notifyListeners();
        return;
      }
      await _enter();
    } catch (e) {
      status = MsStatus.error;
      error = e.toString();
      _started = false;
      notifyListeners();
    }
  }

  Future<void> _enter() async {
    users[me!.id] = me!;
    await _loadOutbox();
    status = MsStatus.ready;
    notifyListeners();
    backend.subscribe(MsRealtimeHandler(
      onMessage: _onMessageRow,
      onMember: _onMemberRow,
      onReaction: _onReactionRow,
      onConversation: _onConversationRow,
      onStatus: _onRealtimeStatus,
    ));
    await Future.wait([refreshChats(), _loadFolders(), loadContacts()]);
    unawaited(loadPacks());
    unawaited(_touchDevice());
    unawaited(_ensureBots());
    unawaited(backend.touchPresence());
    _presenceTimer?.cancel();
    _presenceTimer = Timer.periodic(const Duration(seconds: 60), (_) {
      if (foreground) backend.touchPresence();
    });
    _typingSweep?.cancel();
    _typingSweep = Timer.periodic(const Duration(seconds: 2), (_) => _sweepTyping());
    unawaited(flushOutbox());
  }

  Future<void> stop() async {
    backend.unsubscribe();
    for (final t in [_flushTimer, _presenceTimer, _chatsDebounce, _typingSweep, ..._readDebounce.values]) {
      t?.cancel();
    }
    _readDebounce.clear();
    if (_observing) {
      WidgetsBinding.instance.removeObserver(this);
      _observing = false;
    }
    _started = false;
    status = MsStatus.idle;
    me = null;
    chats.clear();
    users.clear();
    contacts.clear();
    _rawUsers.clear();
    packs = [];
    packsLoaded = false;
    _messages.clear();
    _hasMore.clear();
    folders = [];
    _outbox.clear();
    notifyListeners();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    foreground = state == AppLifecycleState.resumed;
    if (foreground && status == MsStatus.ready) {
      unawaited(refreshChats());
      unawaited(flushOutbox());
      unawaited(backend.touchPresence());
      unawaited(_touchDevice());
      final open = openChatKey;
      if (open != null && !open.startsWith('thread:')) markRead(open);
    }
  }

  /// Вызывается, когда приложение снова видит интернет/сервер.
  void onConnectivityRestored() {
    if (status == MsStatus.error || status == MsStatus.idle) {
      unawaited(start());
      return;
    }
    if (status != MsStatus.ready) return;
    unawaited(flushOutbox());
    unawaited(refreshChats());
  }

  // ------------------------------------------------------------------ onboarding / profile
  /// Первый запуск: данные аккаунта (аватар + имя) или уникальный профиль.
  Future<void> completeOnboarding({required bool fromAccount, String? name, String? avatarUrl, String avatarColor = '#3390EC', String bio = '', String accent = '#3390EC'}) async {
    final r = account ?? await backend.accountProfile();
    if (r == null) throw BackendError('not_authenticated');
    final profile = MsUser(
      id: r.id,
      username: r.nickname, // ник из регистрации — не меняется
      name: fromAccount ? r.displayName : (name?.trim().isNotEmpty == true ? name!.trim() : r.displayName),
      verified: r.verified,
      avatarUrl: fromAccount ? r.avatarUrl : avatarUrl,
      avatarColor: fromAccount ? r.avatarColor : avatarColor,
      bio: bio,
      accent: accent,
      source: fromAccount ? 'remember' : 'custom',
      widgets: const [ProfileWidget('bio'), ProfileWidget('links'), ProfileWidget('birthday')],
    );
    await backend.saveMyProfile(profile);
    me = profile;
    if (folders.isEmpty) {
      final defaults = [
        MsFolder(id: newId(), title: 'Личные', kinds: {'direct'}, position: 1),
        MsFolder(id: newId(), title: 'Группы', kinds: {'group'}, position: 2),
        MsFolder(id: newId(), title: 'Каналы', kinds: {'channel'}, position: 3),
      ];
      for (final f in defaults) {
        try {
          await backend.saveFolder(f);
        } catch (_) {}
      }
    }
    await _enter();
  }

  Future<void> updateProfile(MsUser u) async {
    final prev = me;
    me = u;
    users[u.id] = u;
    notifyListeners();
    try {
      await backend.saveMyProfile(u);
    } catch (e) {
      me = prev;
      if (prev != null) users[prev.id] = prev;
      notifyListeners();
      rethrow;
    }
  }

  Future<String> uploadImage(Uint8List jpeg, {String? chatId}) {
    final path = chatId == null ? 'u/$uid/${newId()}.jpg' : 'c/$chatId/${newId()}.jpg';
    return backend.uploadMedia(path, jpeg);
  }

  // ------------------------------------------------------------------ users
  Future<void> ensureUsers(Iterable<String?> ids, {bool force = false}) async {
    final need = {for (final id in ids) if (id != null && (force || !users.containsKey(id))) id}.toList();
    if (need.isEmpty) return;
    try {
      final list = await backend.profiles(need);
      for (final u in list) {
        if (u.id == uid && me != null) {
          users[u.id] = me!.copyWith(verified: u.verified);
        } else {
          _rawUsers[u.id] = u;
          users[u.id] = _withContact(u);
        }
      }
      notifyListeners();
    } catch (e) {
      debugPrint('remsg profiles: $e');
    }
  }

  Future<List<MsUser>> searchUsers(String q) async {
    final ids = await backend.searchUsers(q);
    await ensureUsers(ids, force: true);
    return [for (final id in ids) ?users[id]];
  }

  Future<List<PublicChat>> findPublic(String q) => backend.findPublic(q);

  // ------------------------------------------------------------------ chats
  Future<void> refreshChats() async {
    try {
      final list = await backend.chatList();
      final open = openChatKey;
      final seen = <String>{};
      for (final c in list) {
        seen.add(c.id);
        if (c.id == open && foreground) c.unread = 0;
        final old = chats[c.id];
        if (old != null && c.peerLastReadAt == null) c.peerLastReadAt = old.peerLastReadAt;
        chats[c.id] = c;
      }
      chats.removeWhere((k, _) => !seen.contains(k));
      await ensureUsers([for (final c in list) ...[c.peerId, c.lastSenderId]]);
      notifyListeners();
    } catch (e) {
      debugPrint('remsg chats: $e');
    }
  }

  void _scheduleChats() {
    _chatsDebounce?.cancel();
    _chatsDebounce = Timer(const Duration(milliseconds: 600), refreshChats);
  }

  Future<String> openDirect(String peerId) async {
    final id = await backend.openDirect(peerId);
    if (!chats.containsKey(id)) await refreshChats();
    return id;
  }

  Future<String> createChat({required ChatKind kind, required String title, String description = '', List<String> members = const [], bool isPublic = false, String? publicUsername, String avatarColor = '#3390EC', String? avatarUrl}) async {
    final id = await backend.createChat(kind: kind, title: title, description: description, members: members, isPublic: isPublic, publicUsername: publicUsername, avatarColor: avatarColor, avatarUrl: avatarUrl);
    await refreshChats();
    return id;
  }

  Future<void> updateChat(MsChat c) async {
    await backend.updateChat(c);
    chats[c.id] = c;
    notifyListeners();
  }

  /// Текущий пользователь — @mih (только ему показываем кнопку галочки; сервер проверяет сам).
  bool get isMih => (account?.nickname ?? me?.username ?? '').trim().replaceFirst('@', '').toLowerCase() == 'mih';

  Future<void> setChatVerified(MsChat c, bool verified) async {
    final prev = c.isVerified;
    c.isVerified = verified;
    notifyListeners();
    try {
      c.isVerified = await backend.setChatVerified(c.id, verified);
    } catch (_) {
      c.isVerified = prev;
      notifyListeners();
      rethrow;
    }
    notifyListeners();
  }

  Future<void> joinPublic(String chatId) async {
    await backend.joinPublic(chatId);
    await refreshChats();
  }

  Future<void> leave(String chatId) async {
    await backend.removeMember(chatId, uid!);
    chats.remove(chatId);
    _messages.remove(chatId);
    notifyListeners();
  }

  Future<List<MemberInfo>> members(String chatId) async {
    final list = await backend.members(chatId);
    await ensureUsers(list.map((m) => m.userId));
    final others = list.where((m) => m.userId != uid).map((m) => m.lastReadAt).toList();
    if (others.isNotEmpty) {
      groupReads[chatId] = others.reduce((a, b) => a.isAfter(b) ? a : b);
      notifyListeners();
    }
    return list;
  }

  Future<void> setMuted(MsChat c, bool muted) async {
    c.mutedUntil = muted ? DateTime(2100) : null;
    notifyListeners();
    await backend.setMemberState(c.id, mutedUntil: c.mutedUntil, clearMute: !muted);
  }

  Future<void> setPinned(MsChat c, bool pinned) async {
    c.pinnedAt = pinned ? DateTime.now() : null;
    notifyListeners();
    await backend.setMemberState(c.id, pinnedAt: c.pinnedAt, clearPin: !pinned);
  }

  Future<void> setArchived(MsChat c, bool archived) async {
    c.archived = archived;
    notifyListeners();
    await backend.setMemberState(c.id, archived: archived);
  }

  // ------------------------------------------------------------------ folders
  Future<void> _loadFolders() async {
    try {
      folders = await backend.folders()
        ..sort((a, b) => a.position.compareTo(b.position));
      notifyListeners();
    } catch (e) {
      debugPrint('remsg folders: $e');
    }
  }

  Future<void> saveFolder(MsFolder f) async {
    folders.removeWhere((e) => e.id == f.id);
    folders.add(f);
    folders.sort((a, b) => a.position.compareTo(b.position));
    notifyListeners();
    await backend.saveFolder(f);
  }

  Future<void> deleteFolder(String id) async {
    folders.removeWhere((e) => e.id == id);
    notifyListeners();
    await backend.deleteFolder(id);
  }

  // ------------------------------------------------------------------ messages
  /// Открыть чат: загрузить последние сообщения, отметить прочитанным, следить за «печатает».
  Future<void> openChat(String chatId, {String? threadRoot}) async {
    openChatKey = keyFor(chatId, threadRoot);
    if (threadRoot == null) {
      backend.watchTyping(chatId, (u) {
        typing.putIfAbsent(chatId, () => {})[u] = DateTime.now();
        notifyListeners();
      });
    }
    final c = chats[chatId];
    if (c != null && c.kind != ChatKind.direct) unawaited(members(chatId));
    if (!isLoaded(chatId, threadRoot)) {
      await loadMore(chatId, threadRoot: threadRoot);
    } else {
      unawaited(_catchUp(chatId, threadRoot));
    }
    if (threadRoot == null) markRead(chatId);
  }

  void closeChat(String chatId, {String? threadRoot}) {
    if (openChatKey == keyFor(chatId, threadRoot)) openChatKey = null;
    if (threadRoot == null) {
      backend.unwatchTyping(chatId);
      typing.remove(chatId);
    }
  }

  Future<void> loadMore(String chatId, {String? threadRoot}) async {
    final key = keyFor(chatId, threadRoot);
    if (_loadingKeys.contains(key) || !(hasMore(chatId, threadRoot))) return;
    _loadingKeys.add(key);
    try {
      final existing = _messages[key] ?? [];
      final firstServer = existing.where((m) => m.state == SendState.sent || m.state == SendState.read).firstOrNull;
      final page = await backend.messages(chatId, before: existing.isEmpty ? null : firstServer?.createdAt, threadRoot: threadRoot);
      await _attachReactions(page);
      await ensureUsers(page.map((m) => m.senderId));
      final ids = existing.map((m) => m.id).toSet();
      final merged = [...page.where((m) => !ids.contains(m.id)), ...existing];
      // ожидающие отправки из очереди показываем в конце
      for (final p in _outbox) {
        if (keyFor(p.chatId, p.threadRootId) == key && !merged.any((m) => m.clientId == p.clientId)) merged.add(p);
      }
      _messages[key] = merged;
      _hasMore[key] = page.length >= 50;
      notifyListeners();
    } catch (e) {
      debugPrint('remsg load: $e');
      _messages.putIfAbsent(key, () => []);
      notifyListeners();
    } finally {
      _loadingKeys.remove(key);
    }
  }

  /// После переподключения: дотянуть пропущенное.
  Future<void> _catchUp(String chatId, String? threadRoot) async {
    try {
      final key = keyFor(chatId, threadRoot);
      final fresh = await backend.messages(chatId, threadRoot: threadRoot, limit: 30);
      await _attachReactions(fresh);
      await ensureUsers(fresh.map((m) => m.senderId));
      final list = _messages[key] ?? [];
      for (final m in fresh) {
        _upsert(key, m, list);
      }
      _messages[key] = list;
      notifyListeners();
    } catch (_) {}
  }

  Future<void> _attachReactions(List<MsMessage> page) async {
    if (page.isEmpty) return;
    try {
      final r = await backend.reactions([for (final m in page) m.id]);
      for (final m in page) {
        final x = r[m.id];
        if (x != null) {
          m.reactions
            ..clear()
            ..addAll(x);
        }
      }
    } catch (_) {}
  }

  void _upsert(String key, MsMessage m, List<MsMessage> list) {
    final i = list.indexWhere((e) => e.id == m.id || (m.clientId != null && e.clientId == m.clientId));
    if (i >= 0) {
      final keep = list[i].reactions;
      list[i].mergeFrom(m);
      if (m.reactions.isNotEmpty) {
        keep
          ..clear()
          ..addAll(m.reactions);
      }
    } else {
      list.add(m);
      list.sort((a, b) => a.createdAt.compareTo(b.createdAt));
    }
  }

  Future<void> send(String chatId, String text, {String? replyToId, String? threadRoot}) async {
    final body = text.trim();
    if (body.isEmpty) return;
    final m = MsMessage(
      id: 'local-${newId()}',
      chatId: chatId,
      senderId: uid!,
      body: body,
      replyToId: replyToId,
      threadRootId: threadRoot,
      clientId: newId(),
      createdAt: DateTime.now(),
      state: SendState.pending,
    );
    _addLocal(m);
    await _persistOutbox();
    await _deliver(m);
  }

  Future<void> sendImage(String chatId, Uint8List jpeg, {String caption = '', int? w, int? h, String? threadRoot}) async {
    final m = MsMessage(
      id: 'local-${newId()}',
      chatId: chatId,
      senderId: uid!,
      body: caption.trim(),
      kind: 'image',
      threadRootId: threadRoot,
      clientId: newId(),
      createdAt: DateTime.now(),
      state: SendState.pending,
      mediaMeta: {'w': ?w, 'h': ?h},
      localBytes: jpeg,
    );
    _addLocal(m, persist: false);
    try {
      m.mediaUrl = await uploadImage(jpeg, chatId: chatId);
    } catch (e) {
      m.state = SendState.failed;
      notifyListeners();
      return;
    }
    _outbox.add(m);
    await _persistOutbox();
    await _deliver(m);
  }

  void _addLocal(MsMessage m, {bool persist = true}) {
    final key = keyFor(m.chatId, m.threadRootId);
    (_messages[key] ??= []).add(m);
    if (persist) _outbox.add(m);
    final c = chats[m.chatId];
    if (c != null && m.threadRootId == null) {
      c.lastMessageAt = m.createdAt;
      c.lastPreview = m.preview();
      c.lastSenderId = m.senderId;
    }
    notifyListeners();
  }

  Future<void> _deliver(MsMessage m) async {
    try {
      final saved = await backend.send(m);
      _outbox.removeWhere((e) => e.clientId == m.clientId);
      await _persistOutbox();
      final key = keyFor(m.chatId, m.threadRootId);
      final list = _messages[key] ??= [];
      _upsert(key, saved, list);
      m.localBytes = null;
      notifyListeners();
    } on BackendError catch (e) {
      // сеть пропала — сообщение ждёт в очереди; ошибка сервера — показываем «!»
      m.state = e.code == 'network' ? SendState.pending : SendState.failed;
      if (e.code != 'network') _outbox.removeWhere((x) => x.clientId == m.clientId);
      await _persistOutbox();
      notifyListeners();
      _armFlush();
    }
  }

  Future<void> retry(MsMessage m) async {
    m.state = SendState.pending;
    if (!_outbox.any((e) => e.clientId == m.clientId)) _outbox.add(m);
    notifyListeners();
    await _deliver(m);
  }

  void discard(MsMessage m) {
    _outbox.removeWhere((e) => e.clientId == m.clientId);
    _messages[keyFor(m.chatId, m.threadRootId)]?.removeWhere((e) => e.clientId == m.clientId);
    _persistOutbox();
    notifyListeners();
  }

  bool _flushing = false;
  Future<void> flushOutbox() async {
    if (_flushing || _outbox.isEmpty || status != MsStatus.ready) return;
    _flushing = true;
    try {
      for (final m in List.of(_outbox)) {
        await _deliver(m);
        if (m.state == SendState.pending) break; // всё ещё нет сети
      }
    } finally {
      _flushing = false;
    }
  }

  void _armFlush() {
    _flushTimer?.cancel();
    if (_outbox.isEmpty) return;
    _flushTimer = Timer(const Duration(seconds: 8), flushOutbox);
  }

  String get _outboxKey => 'remsg_outbox_${uid ?? ''}';

  Future<void> _persistOutbox() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_outboxKey, jsonEncode([
        for (final m in _outbox)
          {
            'client_id': m.clientId, 'chat_id': m.chatId, 'body': m.body, 'kind': m.kind, 'media_url': m.mediaUrl,
            'media_meta': m.mediaMeta, 'reply_to_id': m.replyToId, 'thread_root_id': m.threadRootId,
            'created_at': m.createdAt.toIso8601String(),
          }
      ]));
    } catch (_) {}
  }

  Future<void> _loadOutbox() async {
    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getString(_outboxKey);
      if (raw == null) return;
      for (final e in (jsonDecode(raw) as List).cast<Map>()) {
        if (_outbox.any((m) => m.clientId == e['client_id'])) continue;
        _outbox.add(MsMessage(
          id: 'local-${e['client_id']}',
          chatId: e['chat_id'].toString(),
          senderId: uid!,
          body: e['body']?.toString() ?? '',
          kind: e['kind']?.toString() ?? 'text',
          mediaUrl: e['media_url'] as String?,
          mediaMeta: Map<String, dynamic>.from(e['media_meta'] as Map? ?? const {}),
          replyToId: e['reply_to_id'] as String?,
          threadRootId: e['thread_root_id'] as String?,
          clientId: e['client_id'].toString(),
          createdAt: DateTime.tryParse(e['created_at'].toString()) ?? DateTime.now(),
          state: SendState.pending,
        ));
      }
    } catch (_) {}
  }

  Future<void> toggleReaction(MsMessage m, String emoji) async {
    final me = uid!;
    final set = m.reactions.putIfAbsent(emoji, () => <String>{});
    final add = !set.contains(me);
    if (add) {
      // как в Telegram: одна реакция от человека (кроме премиума)
      for (final s in m.reactions.values) {
        s.remove(me);
      }
      m.reactions.putIfAbsent(emoji, () => <String>{}).add(me);
    } else {
      set.remove(me);
    }
    notifyListeners();
    try {
      if (add) {
        for (final e in m.reactions.keys.where((k) => k != emoji)) {
          await backend.react(m, e, false);
        }
      }
      await backend.react(m, emoji, add);
    } catch (e) {
      debugPrint('remsg react: $e');
    }
  }

  Future<void> edit(MsMessage m, String body) async {
    final old = m.body;
    m.body = body.trim();
    m.editedAt = DateTime.now();
    notifyListeners();
    try {
      await backend.editMessage(m.id, m.body);
    } catch (e) {
      m.body = old;
      notifyListeners();
      rethrow;
    }
  }

  Future<void> delete(MsMessage m) async {
    if (m.state == SendState.pending || m.state == SendState.failed) return discard(m);
    m.deletedAt = DateTime.now();
    m.body = '';
    notifyListeners();
    await backend.deleteMessage(m.id);
  }

  void markRead(String chatId) {
    final c = chats[chatId];
    if (c != null) {
      c.unread = 0;
      c.lastReadAt = DateTime.now();
      notifyListeners();
    }
    _readDebounce[chatId]?.cancel();
    _readDebounce[chatId] = Timer(const Duration(milliseconds: 400), () => backend.markRead(chatId).catchError((_) {}));
  }

  void userTyping(String chatId) {
    final now = DateTime.now();
    if (now.difference(_lastTypingSent).inSeconds < 3) return;
    _lastTypingSent = now;
    backend.sendTyping(chatId);
  }

  List<MsUser> typingIn(String chatId) {
    final t = typing[chatId];
    if (t == null) return const [];
    return [for (final id in t.keys) ?user(id)];
  }

  void _sweepTyping() {
    var changed = false;
    for (final t in typing.values) {
      final before = t.length;
      t.removeWhere((_, at) => DateTime.now().difference(at).inSeconds > 5);
      changed |= before != t.length;
    }
    if (changed) notifyListeners();
  }

  SendState stateOf(MsMessage m) {
    if (!isOutgoing(m)) return SendState.sent;
    if (m.state == SendState.pending || m.state == SendState.failed) return m.state;
    final c = chats[m.chatId];
    if (c == null) return SendState.sent;
    if (c.isSaved) return SendState.read;
    final readAt = c.kind == ChatKind.direct ? c.peerLastReadAt : groupReads[c.id];
    return readAt != null && !readAt.isBefore(m.createdAt) ? SendState.read : SendState.sent;
  }

  // ------------------------------------------------------------------ realtime
  void _onRealtimeStatus(bool connected) {
    final was = realtimeConnected;
    realtimeConnected = connected;
    if (connected && !was) {
      unawaited(refreshChats());
      unawaited(flushOutbox());
      final open = openChatKey;
      if (open != null) {
        final threadRoot = open.startsWith('thread:') ? open.substring(7) : null;
        final chatId = threadRoot == null ? open : messagesFor('', threadRoot).firstOrNull?.chatId;
        if (chatId != null) unawaited(_catchUp(chatId, threadRoot));
      }
    }
    notifyListeners();
  }

  void _onMessageRow(Map<String, dynamic> row, bool isUpdate) {
    if (row['id'] == null) return;
    final m = MsMessage.fromRow(row);
    final key = keyFor(m.chatId, m.threadRootId);
    final list = _messages[key];
    if (list != null) _upsert(key, m, list);
    typing[m.chatId]?.remove(m.senderId);
    if (isUpdate) {
      notifyListeners();
      return;
    }
    final c = chats[m.chatId];
    if (c == null) {
      // новый чат (нас добавили) — подтянем список
      _scheduleChats();
      return;
    }
    if (m.threadRootId != null) {
      final root = messagesFor(m.chatId).where((x) => x.id == m.threadRootId).firstOrNull;
      if (root != null && list == null) root.commentsCount++;
      notifyListeners();
      return;
    }
    c.lastMessageAt = m.createdAt;
    c.lastPreview = m.preview();
    c.lastSenderId = m.fromBot ? null : m.senderId;
    c.lastMessageId = m.id;
    if (!isOutgoing(m) && !m.isSystem) {
      final viewing = openChatKey == m.chatId && foreground;
      if (viewing) {
        markRead(m.chatId);
      } else {
        c.unread++;
        unawaited(_notify(c, m));
      }
    }
    if (m.senderId != uid) unawaited(ensureUsers([m.senderId]));
    notifyListeners();
  }

  Future<void> _notify(MsChat c, MsMessage m) async {
    final s = MsSettings.instance;
    if (c.muted) return;
    final enabled = switch (c.kind) { ChatKind.direct || ChatKind.bot => s.notifyPrivate, ChatKind.group => s.notifyGroups, ChatKind.channel => s.notifyChannels };
    if (!enabled) return;
    if (!m.fromBot) await ensureUsers([m.senderId]);
    final sender = m.fromBot ? null : user(m.senderId);
    final text = s.notifyPreview ? m.preview() : (s.language == 'en' ? 'New message' : 'Новое сообщение');
    if (foreground) {
      if (s.inAppBanner) _banners.add(MsBannerEvent(chat: c, sender: sender, text: text));
      return;
    }
    final title = c.kind == ChatKind.direct ? (sender?.name ?? titleOf(c)) : titleOf(c);
    final body = c.kind == ChatKind.group && s.notifyPreview ? '${sender?.name ?? ''}: $text' : text;
    await systemNotifier?.call(chatId: c.id, title: title, body: body, badge: s.badgeCounter ? totalUnread : 0, sound: s.notifySound, vibrate: s.notifyVibrate);
  }

  void _onMemberRow(Map<String, dynamic> row, String event) {
    final chatId = row['conversation_id']?.toString();
    final userId = row['user_id']?.toString();
    if (chatId == null) {
      _scheduleChats();
      return;
    }
    if (userId == uid) {
      if (event == 'delete') {
        chats.remove(chatId);
        notifyListeners();
      } else if (event == 'insert' || !chats.containsKey(chatId)) {
        _scheduleChats();
      }
      return;
    }
    final c = chats[chatId];
    if (c == null) return;
    final read = parseTs(row['last_read_at']);
    if (read != null && event == 'update') {
      if (c.kind == ChatKind.direct) {
        c.peerLastReadAt = read;
      } else {
        final cur = groupReads[chatId];
        if (cur == null || read.isAfter(cur)) groupReads[chatId] = read;
      }
      notifyListeners();
    } else {
      _scheduleChats();
    }
  }

  void _onReactionRow(Map<String, dynamic> row, bool added) {
    final mid = row['message_id']?.toString();
    final u = row['user_id']?.toString();
    final e = row['emoji']?.toString();
    if (mid == null || u == null || e == null || u == uid) return;
    for (final list in _messages.values) {
      for (final m in list) {
        if (m.id == mid) {
          final s = m.reactions.putIfAbsent(e, () => <String>{});
          added ? s.add(u) : s.remove(u);
          notifyListeners();
          return;
        }
      }
    }
  }

  void _onConversationRow(Map<String, dynamic> row) {
    final id = row['id']?.toString();
    final c = id == null ? null : chats[id];
    if (c == null) return;
    c.title = row['title']?.toString() ?? c.title;
    c.description = row['description']?.toString() ?? c.description;
    c.avatarUrl = row['avatar_url'] as String?;
    c.avatarColor = row['avatar_color']?.toString() ?? c.avatarColor;
    c.isPublic = row['is_public'] == true;
    c.publicUsername = row['public_username'] as String?;
    c.commentsEnabled = row['comments_enabled'] != false;
    if (row.containsKey('is_verified')) c.isVerified = row['is_verified'] == true;
    notifyListeners();
  }


  // ------------------------------------------------------------------ REMsg 1.2.0: контакты
  MsUser _withContact(MsUser u) {
    final c = contacts[u.id];
    return c == null || c.fullName.isEmpty ? u : u.copyWith(name: c.fullName);
  }

  /// Имя, которое человек указал сам (без нашего имени контакта).
  String originalName(String userId) => _rawUsers[userId]?.name ?? users[userId]?.name ?? '';

  MsContact? contactOf(String? userId) => userId == null ? null : contacts[userId];

  void _reapplyContact(String userId) {
    final raw = _rawUsers[userId] ?? users[userId];
    if (raw == null || userId == uid) return;
    _rawUsers[userId] = raw;
    users[userId] = _withContact(raw);
  }

  Future<void> loadContacts() async {
    try {
      final list = await backend.contacts();
      contacts
        ..clear()
        ..addEntries(list.map((c) => MapEntry(c.userId, c)));
      for (final id in [...users.keys]) {
        _reapplyContact(id);
      }
      await ensureUsers(list.map((c) => c.userId));
      notifyListeners();
    } catch (e) {
      debugPrint('remsg contacts: $e');
    }
  }

  /// Добавить/изменить контакт: своё «Имя Фамилия» сразу видно в списке чатов, шапке и контактах.
  Future<void> saveContact(String userId, String firstName, [String lastName = '']) async {
    final c = await backend.upsertContact(userId, firstName.trim(), lastName.trim());
    contacts[userId] = c;
    _reapplyContact(userId);
    if (!users.containsKey(userId)) await ensureUsers([userId]);
    notifyListeners();
  }

  Future<void> deleteContact(String userId) async {
    final prev = contacts.remove(userId);
    _reapplyContact(userId);
    notifyListeners();
    try {
      await backend.deleteContact(userId);
    } catch (e) {
      if (prev != null) contacts[userId] = prev;
      _reapplyContact(userId);
      notifyListeners();
      rethrow;
    }
  }

  /// Контакты по алфавиту (своё имя).
  List<MsUser> get contactUsers {
    final l = [for (final id in contacts.keys) ?users[id]]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return l;
  }

  // ------------------------------------------------------------------ REMsg 1.2.0: @username
  Future<String> updateUsername(String username) async {
    final u = await backend.updateUsername(username.trim().replaceFirst('@', '').toLowerCase());
    final m = me;
    if (m != null) {
      me = m.copyWith(username: u);
      users[m.id] = me!;
    }
    final a = account;
    if (a != null) account = AccountBasics(id: a.id, nickname: u, displayName: a.displayName, avatarUrl: a.avatarUrl, avatarColor: a.avatarColor, verified: a.verified);
    notifyListeners();
    return u;
  }

  // ------------------------------------------------------------------ REMsg 1.2.0: боты
  MsChat? botChat(String handle) => chats.values.where((c) => c.botHandle == handle).firstOrNull;

  Future<String> openBotChat(String handle) async {
    final id = await backend.openBotChat(handle);
    if (!chats.containsKey(id)) await refreshChats();
    return id;
  }

  Future<void> botReply(String handle, String body, {Map<String, dynamic> meta = const {}}) async {
    if (botChat(handle) == null) await openBotChat(handle);
    await backend.botReply(handle, body, meta: meta);
  }

  Future<void> _ensureBots() async {
    try {
      final p = await SharedPreferences.getInstance();
      final key = 'remsg_bots_v1_${uid ?? ''}';
      if (p.getBool(key) == true) return;
      await backend.ensureOfficialBots();
      if (backend.schemaVersion >= 4) await p.setBool(key, true);
      await refreshChats();
    } catch (e) {
      debugPrint('remsg bots: $e');
    }
  }

  Future<void> _touchDevice() async {
    try {
      final d = await DeviceIdentity.load();
      await backend.touchDeviceSession(d.id, d.name, d.platform);
    } catch (_) {}
  }

  // ------------------------------------------------------------------ REMsg 1.2.0: стикеры и эмодзи
  List<MsPack> get stickerPacks => [for (final p in packs) if (p.isSticker && p.items.isNotEmpty) p];
  List<MsPack> get emojiPacks => [for (final p in packs) if (p.isEmoji && p.items.isNotEmpty) p];
  List<MsPack> get myPacks => [for (final p in packs) if (p.creatorId == uid) p];

  Future<void> loadPacks() async {
    try {
      packs = await backend.packs();
      packsLoaded = true;
      notifyListeners();
    } catch (e) {
      debugPrint('remsg packs: $e');
    }
  }

  void _putPack(MsPack p) {
    final i = packs.indexWhere((x) => x.id == p.id);
    if (i < 0) {
      packs = [...packs, p];
    } else {
      packs = [...packs]..[i] = p;
    }
    notifyListeners();
  }

  Future<MsPack> createPack({required bool emoji, required String title, required String shortName}) async {
    final p = await backend.createPack(emoji ? 'emoji' : 'sticker', title, shortName);
    _putPack(p);
    return p;
  }

  /// Загрузить картинку (PNG с прозрачностью) и добавить в пак.
  Future<MsPackItem> addPackImage(MsPack pack, Uint8List png, String emojiTag) async {
    final url = await backend.uploadMedia('u/$uid/packs/${pack.id}/${newId()}.png', png, contentType: 'image/png');
    final item = await backend.addPackItem(pack.id, url, emojiTag);
    final cur = packs.where((p) => p.id == pack.id).firstOrNull ?? pack;
    _putPack(cur.copyWith(items: [...cur.items, item]));
    return item;
  }

  Future<void> setPackPublic(MsPack pack, bool value) async {
    await backend.setPackPublic(pack.id, value);
    final cur = packs.where((p) => p.id == pack.id).firstOrNull ?? pack;
    _putPack(cur.copyWith(isPublic: value));
  }

  Future<void> deletePack(MsPack pack) async {
    await backend.deletePack(pack.id);
    packs = [for (final p in packs) if (p.id != pack.id) p];
    final m = me;
    if (m?.statusEmojiUrl != null && pack.items.any((i) => i.imageUrl == m!.statusEmojiUrl)) {
      me = m!.copyWith(clearStatusEmojiUrl: true);
      users[m.id] = me!;
    }
    notifyListeners();
  }

  /// Отправить стикер: большая картинка без пузыря.
  Future<void> sendSticker(String chatId, MsPackItem item, {String? threadRoot}) async {
    final m = MsMessage(
      id: 'local-${newId()}',
      chatId: chatId,
      senderId: uid!,
      kind: 'sticker',
      mediaUrl: item.imageUrl,
      mediaMeta: {'emoji': item.emojiTag, 'pack_id': item.packId, 'item_id': item.id},
      threadRootId: threadRoot,
      clientId: newId(),
      createdAt: DateTime.now(),
      state: SendState.pending,
    );
    _addLocal(m);
    await _persistOutbox();
    await _deliver(m);
  }

  /// Эмодзи-статус: только кастомные ЭМОДЗИ (не стикеры) или обычный эмодзи.
  Future<void> setStatusEmoji({String? url, String? text}) async {
    final m = me;
    if (m == null) return;
    await backend.setStatusEmoji(url: url, text: text);
    me = url != null ? m.copyWith(statusEmojiUrl: url, clearEmojiStatus: true) : m.copyWith(emojiStatus: text, clearEmojiStatus: text == null, clearStatusEmojiUrl: true);
    users[m.id] = me!;
    notifyListeners();
  }

  /// Для тестов: загрузить всё синхронно из демо-сервера.
  @visibleForTesting
  Future<void> debugLoadAll() async {
    await start();
    for (final c in chats.values) {
      await loadMore(c.id);
    }
  }
}
