// Демо-сервер REMsg в памяти: режим демо, скриншоты и тесты (без сети).
import 'dart:async';
import 'dart:typed_data';

import '../models.dart' show newId;
import 'backend.dart';
import 'models.dart';

class DemoBackend implements MsBackend {
  DemoBackend({this.onboarded = true, this.seed = true}) {
    if (seed) _seed();
  }
  final bool onboarded;
  final bool seed;
  MsRealtimeHandler? _h;
  final Map<String, void Function(String)> _typingWatchers = {};

  final users = <String, MsUser>{};
  final chats = <String, MsChat>{};
  final msgs = <String, List<MsMessage>>{};
  final memberMap = <String, Map<String, MemberInfo>>{};
  final folderList = <MsFolder>[];
  MsUser? myProfile;
  bool schema = true;
  int sendDelayMs = 0;
  bool failSends = false;

  @override
  String? get uid => 'me';

  DateTime _ago({int d = 0, int h = 0, int m = 0}) => DateTime.now().subtract(Duration(days: d, hours: h, minutes: m));

  void _seed() {
    MsUser u(String id, String nick, String name, String color, {bool verified = false, String bio = '', int seenMin = 30, String accent = '#3390EC', String frame = 'none', String? emoji}) =>
        MsUser(id: id, username: nick, name: name, avatarColor: color, verified: verified, bio: bio, lastSeen: _ago(m: seenMin), accent: accent, frame: frame, emojiStatus: emoji, isContact: true);
    users['me'] = u('me', 'mih', 'Миша', '#5B6CF0', verified: true, seenMin: 0);
    users['anya'] = u('anya', 'anya', 'Аня', '#E25C8F', bio: 'Дизайн, кофе и кошки ☕️', seenMin: 1, accent: '#E25C8F', frame: 'rainbow', emoji: '🌸');
    users['dima'] = u('dima', 'dima_k', 'Дима', '#21A5A8', seenMin: 12);
    users['katya'] = u('katya', 'katya', 'Катя', '#8C64D8', seenMin: 240);
    users['mama'] = u('mama', 'mama', 'Мама', '#F08A3C', seenMin: 50);
    users['den'] = u('den', 'Den', 'Денис', '#4FAE4E', verified: true, seenMin: 5);
    users['lena'] = u('lena', 'lena_m', 'Лена', '#E0533F', seenMin: 600);
    if (onboarded) {
      myProfile = users['me']!.copyWith(
        bio: 'Делаю REMsg ⚡ Быстро, просто, по делу.',
        accent: '#5B6CF0',
        frame: 'gradient',
        cover: 'aurora',
        emojiStatus: '🦊',
        statusText: 'Пилю мессенджер',
        birthday: DateTime(2000, 6, 14),
        links: const [ProfileLink('Telegram-канал', 't.me/karmin')],
        widgets: const [
          ProfileWidget('music', {'title': 'Blinding Lights', 'artist': 'The Weeknd'}),
          ProfileWidget('bio'),
          ProfileWidget('links'),
          ProfileWidget('birthday'),
          ProfileWidget('pinned', {'text': 'Пишите в любое время — отвечу, как только увижу 🙌'}),
        ],
      );
      users['me'] = myProfile!;
    }

    void chat(MsChat c, Map<String, MemberRole> mem, List<(String, String, int)> lines, {DateTime? readUpTo}) {
      chats[c.id] = c;
      memberMap[c.id] = {for (final e in mem.entries) e.key: MemberInfo(e.key, e.value, readUpTo ?? DateTime.now())};
      final list = <MsMessage>[];
      for (final (sender, body, minAgo) in lines) {
        list.add(MsMessage(id: newId(), chatId: c.id, senderId: sender, body: body, createdAt: _ago(m: minAgo)));
      }
      msgs[c.id] = list;
      if (list.isNotEmpty) {
        c.lastMessageAt = list.last.createdAt;
        c.lastPreview = list.last.preview();
        c.lastSenderId = list.last.senderId;
        c.lastMessageId = list.last.id;
      }
      c.membersCount = mem.length;
    }

    // Канал с постами, реакциями, просмотрами и комментариями
    final news = MsChat(id: 'news', kind: ChatKind.channel, title: 'REMsg Новости', description: 'Официальный канал REMsg — обновления, советы и закулисье.', avatarColor: '#5B6CF0', ownerId: 'den', isPublic: true, publicUsername: 'remsg_news', role: MemberRole.subscriber, isVerified: true, createdAt: _ago(d: 30));
    chat(news, {'den': MemberRole.owner, 'me': MemberRole.subscriber, 'anya': MemberRole.subscriber, 'dima': MemberRole.subscriber}, [
      ('den', 'Канал создан', 60 * 24 * 30),
      ('den', '🎉 REMsg 1.0 beta уже доступен\n\nОтдельное приложение для Android и iOS: чаты, группы, каналы и быстрый поиск.', 60 * 26),
      ('den', '', 60 * 3),
      ('den', 'Встречайте REMsg — быстрый мессенджер без лишнего 💬\n\nЧаты, группы и каналы, реакции, обои, папки и полностью настраиваемый профиль. Пишите в комментариях, что добавить дальше 👇', 47),
    ]);
    final nm = msgs['news']!;
    nm[0] = MsMessage(id: nm[0].id, chatId: 'news', senderId: 'den', kind: 'system', body: 'Канал создан', createdAt: nm[0].createdAt);
    nm[2] = MsMessage(id: newId(), chatId: 'news', senderId: 'den', kind: 'image', mediaUrl: 'asset:assets/images/remsg_post_demo.jpg', body: 'Так выглядит новый дизайн чатов — светлая и тёмная темы 🌗', createdAt: _ago(h: 3), mediaMeta: const {'w': 960, 'h': 600});
    nm[1]
      ..views = 1834
      ..commentsCount = 46
      ..reactions.addAll({'🔥': {'anya', 'dima', for (var i = 0; i < 212; i++) 'x$i'}, '👍': {for (var i = 0; i < 97; i++) 'y$i'}, '❤️': {for (var i = 0; i < 41; i++) 'z$i'}});
    nm[2]
      ..views = 1290
      ..commentsCount = 18
      ..reactions.addAll({'😍': {for (var i = 0; i < 154; i++) 'a$i'}, '🔥': {'me', for (var i = 0; i < 63; i++) 'b$i'}});
    nm[3]
      ..views = 962
      ..commentsCount = 73
      ..reactions.addAll({'❤️': {'me', 'anya', for (var i = 0; i < 318; i++) 'c$i'}, '🎉': {for (var i = 0; i < 120; i++) 'd$i'}, '👏': {for (var i = 0; i < 58; i++) 'e$i'}, '🤩': {for (var i = 0; i < 21; i++) 'f$i'}});
    news.lastPreview = nm.last.preview();
    news.unread = 1;
    news.membersCount = 2483;
    msgs['thread:${nm[3].id}'] = [
      MsMessage(id: newId(), chatId: 'news', senderId: 'anya', threadRootId: nm[3].id, body: 'Наконец-то! Обои просто 😍', createdAt: _ago(m: 40)),
      MsMessage(id: newId(), chatId: 'news', senderId: 'dima', threadRootId: nm[3].id, body: 'Добавьте голосовые, пожалуйста 🙏', createdAt: _ago(m: 33)),
      MsMessage(id: newId(), chatId: 'news', senderId: 'den', threadRootId: nm[3].id, body: 'Уже в планах 😉', createdAt: _ago(m: 30)),
    ];

    final anya = MsChat(id: 'd-anya', kind: ChatKind.direct, ownerId: 'me', peerId: 'anya', pinnedAt: _ago(d: 2), createdAt: _ago(d: 40));
    chat(anya, {'me': MemberRole.member, 'anya': MemberRole.member}, [
      ('anya', 'Привет! Ты уже видел новые обои в REMsg?', 58),
      ('me', 'Да! Поставил себе «Лаванду» 💜', 56),
      ('anya', 'А я сделала свой градиент 🌅', 55),
      ('anya', 'Кстати, купишь молоко по дороге? Я добавила в общий список «Покупки»', 20),
      ('me', 'Конечно, уже вижу задачу ✅', 18),
      ('me', 'Буду через 20 минут', 17),
      ('anya', 'Супер, жду ❤️', 3),
    ]);
    anya.peerLastReadAt = DateTime.now();
    final am = msgs['d-anya']!;
    am[1].reactions['❤️'] = {'anya'};
    am[4].reactions['👍'] = {'anya'};

    final family = MsChat(id: 'g-family', kind: ChatKind.group, title: 'Семья 👨‍👩‍👧', avatarColor: '#F08A3C', ownerId: 'mama', pinnedAt: _ago(d: 1), createdAt: _ago(d: 90), role: MemberRole.member);
    chat(family, {'mama': MemberRole.owner, 'me': MemberRole.member, 'anya': MemberRole.member, 'dima': MemberRole.admin}, [
      ('mama', 'Дети, в субботу едем на дачу 🏡', 180),
      ('dima', 'Я за! Возьму мангал', 170),
      ('me', 'Я привезу продукты, список скинул в чат', 160),
      ('anya', 'Можно я возьму кота? 🐱', 15),
      ('mama', 'Конечно можно 😄', 9),
      ('dima', 'Тогда я беру удочки 🎣', 6),
    ]);
    family.unread = 3;
    family.lastReadAt = _ago(m: 16);

    final dima = MsChat(id: 'd-dima', kind: ChatKind.direct, ownerId: 'dima', peerId: 'dima', createdAt: _ago(d: 12));
    chat(dima, {'me': MemberRole.member, 'dima': MemberRole.member}, [
      ('dima', 'Го вечером в кино?', 90),
      ('dima', 'Там новый Дюна 🍿', 89),
    ]);
    dima.unread = 2;

    final saved = MsChat(id: 'saved', kind: ChatKind.direct, ownerId: 'me', createdAt: _ago(d: 100));
    chat(saved, {'me': MemberRole.member}, [('me', 'Идея: виджет «Мой день» на главный экран 💡', 60 * 20)]);

    final design = MsChat(id: 'c-karmin', kind: ChatKind.channel, title: 'KARMIN — дизайн каждый день', avatarColor: '#E0533F', ownerId: 'me', role: MemberRole.owner, isPublic: true, publicUsername: 'karminapp', createdAt: _ago(d: 50));
    chat(design, {'me': MemberRole.owner, 'anya': MemberRole.subscriber, 'den': MemberRole.subscriber}, [
      ('me', 'Эффект Пуркинье: почему вечером первым «гаснет» красный 🔴', 60 * 5),
    ]);
    design.membersCount = 1312;
    msgs['c-karmin']!.last
      ..views = 742
      ..reactions['🔥'] = {for (var i = 0; i < 88; i++) 'k$i'};

    final trip = MsChat(id: 'g-altai', kind: ChatKind.group, title: 'Поход на Алтай 🏔', avatarColor: '#4FAE4E', ownerId: 'katya', mutedUntil: DateTime(2100), createdAt: _ago(d: 8));
    chat(trip, {'katya': MemberRole.owner, 'me': MemberRole.member, 'lena': MemberRole.member, 'dima': MemberRole.member}, [
      ('katya', 'Билеты взяли, вылет 14-го ✈️', 60 * 7),
      ('lena', 'Палатку беру я ⛺️', 60 * 6),
    ]);
    trip.unread = 14;
    trip.lastReadAt = _ago(d: 1);

    final katya = MsChat(id: 'd-katya', kind: ChatKind.direct, ownerId: 'katya', peerId: 'katya', createdAt: _ago(d: 20));
    chat(katya, {'me': MemberRole.member, 'katya': MemberRole.member}, [
      ('katya', 'Спасибо за помощь со списком! 🙏', 60 * 24 + 30),
      ('me', 'Всегда пожалуйста 😊', 60 * 24 + 20),
    ]);
    katya.peerLastReadAt = _ago(d: 1);

    final den = MsChat(id: 'd-den', kind: ChatKind.direct, ownerId: 'den', peerId: 'den', createdAt: _ago(d: 5));
    chat(den, {'me': MemberRole.member, 'den': MemberRole.member}, [
      ('den', 'Скинул макеты профиля, глянь', 60 * 24 * 2),
      ('me', 'Огонь! Рамки аватара — 🔥', 60 * 24 * 2 - 10),
    ]);
    den.peerLastReadAt = _ago(d: 2, m: -5);

    folderList.addAll([
      MsFolder(id: 'f1', title: 'Личные', kinds: {'direct'}, position: 1),
      MsFolder(id: 'f2', title: 'Группы', kinds: {'group'}, position: 2),
      MsFolder(id: 'f3', title: 'Каналы', kinds: {'channel'}, position: 3),
      MsFolder(id: 'f4', title: 'Непрочитанные', kinds: {'unread'}, position: 4),
    ]);
  }

  @override
  Future<bool> schemaReady() async => schema;

  @override
  Future<AccountBasics?> accountProfile() async =>
      AccountBasics(id: 'me', nickname: demoNickname, displayName: 'Миша', avatarColor: '#5B6CF0', verified: true);

  @override
  Future<MsUser?> loadMyProfile() async => myProfile;

  @override
  Future<void> saveMyProfile(MsUser u) async {
    myProfile = u;
    users[u.id] = u;
  }

  @override
  Future<List<MsUser>> profiles(List<String> ids) async => [for (final id in ids) ?users[id]];

  @override
  Future<List<String>> searchUsers(String q) async {
    final s = q.toLowerCase().replaceFirst('@', '');
    return [for (final u in users.values) if (u.id != 'me' && (u.username.toLowerCase().startsWith(s) || u.name.toLowerCase().contains(s))) u.id];
  }

  @override
  Future<List<PublicChat>> findPublic(String q) async => [
        for (final b in const [('remsg', 'REMsg', 'Официальный бот REMsg: коды входа и безопасность', '#3390EC'), ('stickers', 'Stickers', 'Свои стикерпаки и эмодзи-паки', '#FF9500')])
          if (q.trim().replaceFirst('@', '').length >= 2 && (b.$1.startsWith(q.trim().replaceFirst('@', '').toLowerCase()) || b.$2.toLowerCase().startsWith(q.trim().replaceFirst('@', '').toLowerCase())))
            PublicChat(id: _botChatId(b.$1) ?? 'bot-placeholder-${b.$1}', kind: ChatKind.bot, title: b.$2, description: b.$3, username: b.$1, avatarColor: b.$4, isVerified: true, botHandle: b.$1),
        for (final c in chats.values)
          if (c.isPublic && c.title.toLowerCase().contains(q.toLowerCase()))
            PublicChat(id: c.id, kind: c.kind, title: c.title, description: c.description, username: c.publicUsername, avatarUrl: c.avatarUrl, avatarColor: c.avatarColor, members: c.membersCount, isVerified: c.isVerified)
      ];

  @override
  Future<List<MsChat>> chatList() async => chats.values.where((c) => memberMap[c.id]?.containsKey('me') ?? false).toList();

  @override
  Future<List<MsMessage>> messages(String chatId, {DateTime? before, String? threadRoot, int limit = 50}) async {
    final all = msgs[threadRoot == null ? chatId : 'thread:$threadRoot'] ?? const <MsMessage>[];
    final list = before == null ? all : all.where((m) => m.createdAt.isBefore(before)).toList();
    return list.length <= limit ? List.of(list) : list.sublist(list.length - limit);
  }

  @override
  Future<MsMessage?> messageById(String id) async {
    for (final l in msgs.values) {
      for (final m in l) {
        if (m.id == id) return m;
      }
    }
    return null;
  }

  @override
  Future<Map<String, Map<String, Set<String>>>> reactions(List<String> messageIds) async {
    final out = <String, Map<String, Set<String>>>{};
    for (final l in msgs.values) {
      for (final m in l) {
        if (messageIds.contains(m.id) && m.reactions.isNotEmpty) out[m.id] = {for (final e in m.reactions.entries) e.key: Set.of(e.value)};
      }
    }
    return out;
  }

  @override
  Future<MsMessage> send(MsMessage d) async {
    if (sendDelayMs > 0) await Future<void>.delayed(Duration(milliseconds: sendDelayMs));
    if (failSends) throw BackendError('network');
    final key = d.threadRootId == null ? d.chatId : 'thread:${d.threadRootId}';
    final list = msgs.putIfAbsent(key, () => []);
    final dup = list.where((m) => m.clientId == d.clientId && d.clientId != null).firstOrNull;
    if (dup != null) return dup;
    final saved = MsMessage(id: newId(), chatId: d.chatId, senderId: d.senderId, body: d.body, kind: d.kind, mediaUrl: d.mediaUrl, mediaMeta: d.mediaMeta, replyToId: d.replyToId, threadRootId: d.threadRootId, clientId: d.clientId, createdAt: DateTime.now());
    list.add(saved);
    final c = chats[d.chatId];
    if (c != null && d.threadRootId == null) {
      c.lastMessageAt = saved.createdAt;
      c.lastPreview = saved.preview();
      c.lastSenderId = saved.senderId;
      c.lastMessageId = saved.id;
    }
    return saved;
  }

  @override
  Future<String> uploadMedia(String path, Uint8List bytes, {String contentType = 'image/jpeg'}) async => 'memory:$path';

  @override
  Future<void> react(MsMessage m, String emoji, bool add) async {}

  @override
  Future<void> editMessage(String id, String body) async {}

  @override
  Future<void> deleteMessage(String id) async {}

  @override
  Future<String> openDirect(String peerId) async {
    if (peerId == 'me') return 'saved';
    for (final c in chats.values) {
      if (c.kind == ChatKind.direct && c.peerId == peerId) return c.id;
    }
    final c = MsChat(id: 'd-$peerId', kind: ChatKind.direct, ownerId: 'me', peerId: peerId);
    chats[c.id] = c;
    memberMap[c.id] = {'me': MemberInfo('me', MemberRole.member, DateTime.now()), peerId: MemberInfo(peerId, MemberRole.member, DateTime.now())};
    msgs[c.id] = [];
    return c.id;
  }

  @override
  Future<String> createChat({required ChatKind kind, required String title, String description = '', List<String> members = const [], bool isPublic = false, String? publicUsername, String avatarColor = '#3390EC', String? avatarUrl}) async {
    final id = newId();
    chats[id] = MsChat(id: id, kind: kind, title: title, description: description, ownerId: 'me', role: MemberRole.owner, isPublic: isPublic, publicUsername: publicUsername, avatarColor: avatarColor, avatarUrl: avatarUrl, membersCount: members.length + 1);
    memberMap[id] = {
      'me': MemberInfo('me', MemberRole.owner, DateTime.now()),
      for (final u in members) u: MemberInfo(u, kind == ChatKind.channel ? MemberRole.subscriber : MemberRole.member, DateTime.now()),
    };
    msgs[id] = [MsMessage(id: newId(), chatId: id, senderId: 'me', kind: 'system', body: kind == ChatKind.channel ? 'Канал создан' : 'Группа создана', createdAt: DateTime.now())];
    return id;
  }

  @override
  Future<void> updateChat(MsChat c) async => chats[c.id] = c;

  /// Как на сервере: галочку выдаёт только @mih и только каналам.
  String demoNickname = 'mih';

  @override
  Future<bool> setChatVerified(String chatId, bool verified) async {
    if (demoNickname.toLowerCase() != 'mih') throw BackendError('forbidden', 'Only @mih can verify channels');
    final c = chats[chatId];
    if (c == null || c.kind != ChatKind.channel) throw BackendError('server', 'Only channels can be verified');
    c.isVerified = verified;
    return verified;
  }

  @override
  Future<int> addMembers(String chatId, List<String> userIds) async {
    final k = chats[chatId]!.kind;
    for (final u in userIds) {
      memberMap[chatId]![u] = MemberInfo(u, k == ChatKind.channel ? MemberRole.subscriber : MemberRole.member, DateTime.now());
    }
    return userIds.length;
  }

  @override
  Future<void> setRole(String chatId, String userId, MemberRole role) async {
    final m = memberMap[chatId]![userId]!;
    memberMap[chatId]![userId] = MemberInfo(userId, role, m.lastReadAt);
  }

  @override
  Future<void> removeMember(String chatId, String userId) async {
    memberMap[chatId]?.remove(userId);
    if (userId == 'me') chats.remove(chatId);
  }

  @override
  Future<void> joinPublic(String chatId) async {
    memberMap[chatId]?['me'] = MemberInfo('me', MemberRole.subscriber, DateTime.now());
  }

  @override
  Future<List<MemberInfo>> members(String chatId) async => (memberMap[chatId] ?? const {}).values.toList();

  @override
  Future<void> markRead(String chatId) async {
    chats[chatId]?.unread = 0;
  }

  @override
  Future<void> setMemberState(String chatId, {DateTime? mutedUntil, bool clearMute = false, DateTime? pinnedAt, bool clearPin = false, bool? archived}) async {}

  @override
  Future<List<MsFolder>> folders() async => List.of(folderList);

  @override
  Future<void> saveFolder(MsFolder f) async {
    folderList.removeWhere((e) => e.id == f.id);
    folderList.add(f);
  }

  @override
  Future<void> deleteFolder(String id) async => folderList.removeWhere((e) => e.id == id);

  @override
  Future<void> touchPresence() async {}

  @override
  void subscribe(MsRealtimeHandler h) {
    _h = h;
    scheduleMicrotask(() => h.onStatus(true));
  }

  @override
  void unsubscribe() => _h = null;

  /// Имитация входящего сообщения от собеседника (для тестов уведомлений).
  void simulateIncoming(String chatId, String senderId, String body) {
    final m = {
      'id': newId(),
      'conversation_id': chatId,
      'sender_id': senderId,
      'body': body,
      'kind': 'text',
      'created_at': DateTime.now().toUtc().toIso8601String(),
    };
    msgs.putIfAbsent(chatId, () => []).add(MsMessage.fromRow(m));
    _h?.onMessage(m, false);
  }

  void simulateTyping(String chatId, String userId) => _typingWatchers[chatId]?.call(userId);

  @override
  void watchTyping(String chatId, void Function(String userId) onTyping) => _typingWatchers[chatId] = onTyping;

  @override
  void unwatchTyping(String chatId) => _typingWatchers.remove(chatId);

  @override
  void sendTyping(String chatId) {}

  // ---------------------------------------------------------------- REMsg 1.2.0
  @override
  int schemaVersion = 4;

  final contactMap = <String, MsContact>{};
  final packList = <MsPack>[];
  final botReplies = <String>[];

  /// Ответ на вход с устройства: trusted | setup_security_question | code_required.
  String deviceStatus = 'trusted';
  String demoLoginCode = '12345';
  String? securityQuestion;
  String? _securityAnswer;
  bool seedBots = false;
  final revokedDevices = <String>[];
  final touchedDevices = <String>[];

  @override
  Future<List<MsContact>> contacts() async => contactMap.values.toList();

  @override
  Future<MsContact> upsertContact(String userId, String firstName, String lastName) async {
    if (firstName.trim().isEmpty) throw BackendError('first_name_required');
    if (userId == uid) throw BackendError('bad_contact');
    final c = MsContact(userId: userId, firstName: firstName.trim(), lastName: lastName.trim(), username: users[userId]?.username);
    contactMap[userId] = c;
    return c;
  }

  @override
  Future<void> deleteContact(String userId) async => contactMap.remove(userId);

  @override
  Future<String> updateUsername(String username) async {
    final u = username.trim().replaceFirst('@', '').toLowerCase();
    final err = usernameError(u);
    if (err == 'reserved' || u == 'mih' && demoNickname != 'mih') throw BackendError('username_reserved');
    if (err != null) throw BackendError('username_invalid');
    if (users.values.any((x) => x.id != uid && x.username.toLowerCase() == u)) throw BackendError('username_taken');
    demoNickname = u;
    final me = users['me'];
    if (me != null) users['me'] = me.copyWith(username: u);
    if (myProfile != null) myProfile = myProfile!.copyWith(username: u);
    return u;
  }

  String? _botChatId(String handle) {
    for (final c in chats.values) {
      if (c.botHandle == handle) return c.id;
    }
    return null;
  }

  @override
  Future<String> openBotChat(String handle) async {
    final h = handle.replaceFirst('@', '').toLowerCase();
    if (h != 'remsg' && h != 'stickers') throw BackendError('bot_not_found');
    final existing = _botChatId(h);
    if (existing != null) return existing;
    final id = 'bot-$h';
    final c = MsChat(id: id, kind: ChatKind.bot, title: h == 'remsg' ? 'REMsg' : 'Stickers', ownerId: 'me', isVerified: true, botHandle: h, avatarColor: h == 'remsg' ? '#3390EC' : '#FF9500');
    chats[id] = c;
    memberMap[id] = {'me': MemberInfo('me', MemberRole.member, DateTime.now())};
    final welcome = h == 'remsg'
        ? 'Привет! Я официальный бот REMsg. Сюда приходят коды для входа с новых устройств.'
        : 'Привет! Я помогу создать свои стикеры и эмодзи.\n\n/newpack — новый стикерпак\n/newemojipack — новый эмодзи-пак\n/addsticker — добавить картинку\n/mypacks — мои паки\n/publish — опубликовать\n/delpack — удалить пак';
    msgs[id] = [MsMessage(id: newId(), chatId: id, senderId: 'me', senderBot: h, body: welcome, createdAt: DateTime.now())];
    c.lastPreview = welcome;
    c.lastMessageAt = DateTime.now();
    c.unread = 1;
    return id;
  }

  @override
  Future<void> ensureOfficialBots() async {
    if (seedBots) await openBotChat('remsg');
  }

  /// Сообщение от бота (как будто сервер вставил строку с sender_bot) + реалтайм.
  void botSay(String handle, String body, {Map<String, dynamic> meta = const {}}) {
    final id = _botChatId(handle);
    if (id == null) return;
    final row = {
      'id': newId(),
      'conversation_id': id,
      'sender_id': 'me',
      'sender_bot': handle,
      'body': body,
      'kind': 'text',
      'media_meta': meta,
      'created_at': DateTime.now().toUtc().toIso8601String(),
    };
    msgs.putIfAbsent(id, () => []).add(MsMessage.fromRow(row));
    _h?.onMessage(row, false);
  }

  @override
  Future<void> botReply(String handle, String body, {Map<String, dynamic> meta = const {}}) async {
    await openBotChat(handle);
    final text = handle == 'remsg' ? 'Я присылаю только коды входа и уведомления безопасности 🔐' : body;
    botReplies.add(text);
    botSay(handle, text, meta: handle == 'remsg' ? const {} : (Map.of(meta)..remove('login_code')));
  }

  @override
  Future<DeviceLoginResult> beginDeviceLogin(String deviceId, String deviceName, String platform) async {
    if (deviceStatus == 'code_required') {
      await openBotChat('remsg');
      botSay('remsg', 'Код для входа в REMsg: $demoLoginCode', meta: {'login_code': demoLoginCode, 'device_name': deviceName});
    }
    return DeviceLoginResult(status: deviceStatus, hasSecurityQuestion: securityQuestion != null, securityQuestion: deviceStatus == 'code_required' || deviceStatus == 'question_required' ? securityQuestion : null);
  }

  @override
  Future<DeviceLoginResult> verifyLoginCode(String deviceId, String code, String deviceName, String platform) async {
    if (code.replaceAll(RegExp(r'\D'), '') != demoLoginCode) return const DeviceLoginResult(ok: false, status: 'error', error: 'invalid_code', attemptsLeft: 4);
    deviceStatus = 'trusted';
    return DeviceLoginResult(hasSecurityQuestion: securityQuestion != null);
  }

  @override
  Future<DeviceLoginResult> verifySecurityQuestion(String deviceId, String answer, String deviceName, String platform) async {
    String norm(String s) => s.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ').replaceAll('ё', 'е');
    if (securityQuestion == null) return const DeviceLoginResult(ok: false, status: 'error', error: 'no_security_question');
    if (norm(answer) != _securityAnswer) return const DeviceLoginResult(ok: false, status: 'error', error: 'wrong_answer', attemptsLeft: 4);
    deviceStatus = 'trusted';
    return const DeviceLoginResult(hasSecurityQuestion: true);
  }

  @override
  Future<DeviceLoginResult> setSecurityQuestion(String question, String answer, String deviceId) async {
    if (deviceStatus == 'code_required') return const DeviceLoginResult(ok: false, status: 'error', error: 'device_not_verified');
    if (question.trim().length < 3) return const DeviceLoginResult(ok: false, status: 'error', error: 'question_too_short');
    if (answer.trim().length < 2) return const DeviceLoginResult(ok: false, status: 'error', error: 'answer_too_short');
    securityQuestion = question.trim();
    _securityAnswer = answer.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ').replaceAll('ё', 'е');
    deviceStatus = 'trusted';
    return const DeviceLoginResult(hasSecurityQuestion: true);
  }

  /// Для тестов: задать контрольный вопрос напрямую.
  void setDemoQuestion(String q, String a) {
    securityQuestion = q;
    _securityAnswer = a.trim().toLowerCase();
  }

  @override
  Future<String?> mySecurityQuestion() async => securityQuestion;

  @override
  Future<void> touchDeviceSession(String deviceId, String deviceName, String platform) async => touchedDevices.add(deviceId);

  @override
  Future<void> revokeDeviceSession(String deviceId) async => revokedDevices.add(deviceId);

  @override
  Future<List<DeviceSessionInfo>> deviceSessions() async => [
        DeviceSessionInfo(deviceId: 'this', name: 'REMsg на Android', platform: 'android', verified: true, lastSeen: DateTime.now()),
        DeviceSessionInfo(deviceId: 'pc', name: 'REMsg Desktop', platform: 'windows', verified: true, lastSeen: DateTime.now().subtract(const Duration(hours: 3))),
      ];

  @override
  Future<List<MsPack>> packs() async => List.of(packList);

  @override
  Future<MsPack> createPack(String kind, String title, String shortName, {bool isPublic = false}) async {
    final s = shortName.trim().toLowerCase();
    if (!RegExp(r'^[a-z0-9_]{3,32}$').hasMatch(s)) throw BackendError('short_name_invalid');
    if (packList.any((p) => p.shortName == s)) throw BackendError('short_name_taken');
    final p = MsPack(id: newId(), kind: kind, title: title.trim(), shortName: s, creatorId: 'me', isPublic: isPublic);
    packList.add(p);
    return p;
  }

  @override
  Future<MsPackItem> addPackItem(String packId, String imageUrl, String emojiTag) async {
    final i = packList.indexWhere((p) => p.id == packId);
    if (i < 0) throw BackendError('forbidden');
    final item = MsPackItem(id: newId(), imageUrl: imageUrl, emojiTag: emojiTag, packId: packId);
    packList[i] = packList[i].copyWith(items: [...packList[i].items, item]);
    return item;
  }

  @override
  Future<void> setPackPublic(String packId, bool isPublic) async {
    final i = packList.indexWhere((p) => p.id == packId);
    if (i < 0) throw BackendError('forbidden');
    if (isPublic && packList[i].items.isEmpty) throw BackendError('pack_empty');
    packList[i] = packList[i].copyWith(isPublic: isPublic);
  }

  @override
  Future<void> deletePack(String packId) async => packList.removeWhere((p) => p.id == packId);

  @override
  Future<void> setStatusEmoji({String? url, String? text}) async {
    if (url != null && !packList.any((p) => p.isEmoji && p.items.any((i) => i.imageUrl == url))) throw BackendError('not_custom_emoji');
    final m = myProfile;
    if (m == null) return;
    myProfile = url != null ? m.copyWith(statusEmojiUrl: url, clearEmojiStatus: true) : m.copyWith(emojiStatus: text, clearEmojiStatus: text == null, clearStatusEmojiUrl: true);
    users['me'] = myProfile!;
  }
}
