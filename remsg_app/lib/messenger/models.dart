// REMsg 2.0 — модели мессенджера.
import 'package:material_ui/material_ui.dart';

enum ChatKind { direct, group, channel, bot }

ChatKind chatKindOf(String? s) => switch (s) {
      'group' => ChatKind.group,
      'channel' => ChatKind.channel,
      'bot' => ChatKind.bot,
      _ => ChatKind.direct,
    };

enum MemberRole { owner, admin, member, subscriber }

MemberRole roleOf(String? s) => switch (s) {
      'owner' => MemberRole.owner,
      'admin' => MemberRole.admin,
      'subscriber' => MemberRole.subscriber,
      _ => MemberRole.member,
    };

extension MemberRoleX on MemberRole {
  bool get canManage => this == MemberRole.owner || this == MemberRole.admin;
}

/// Состояние отправки: часики → одна галочка → две галочки.
enum SendState { pending, failed, sent, read }

DateTime? parseTs(dynamic v) => v == null ? null : DateTime.tryParse(v.toString())?.toLocal();

/// Виджет профиля (как в Telegram: блоки, которые человек сам включает и упорядочивает).
class ProfileWidget {
  const ProfileWidget(this.type, [this.data = const {}]);
  final String type; // bio | links | birthday | music | status | pinned | location | channel
  final Map<String, dynamic> data;
  Map<String, dynamic> toJson() => {'type': type, 'data': data};
  factory ProfileWidget.fromJson(Map<String, dynamic> j) =>
      ProfileWidget(j['type']?.toString() ?? 'bio', Map<String, dynamic>.from(j['data'] as Map? ?? const {}));
  ProfileWidget copyWith(Map<String, dynamic> data) => ProfileWidget(type, data);
}

class ProfileLink {
  const ProfileLink(this.title, this.url);
  final String title, url;
  Map<String, dynamic> toJson() => {'title': title, 'url': url};
  factory ProfileLink.fromJson(Map<String, dynamic> j) => ProfileLink(j['title']?.toString() ?? '', j['url']?.toString() ?? '');
}

class Privacy {
  const Privacy({this.lastSeen = 'everyone', this.avatar = 'everyone', this.messages = 'everyone', this.groups = 'everyone'});
  final String lastSeen, avatar, messages, groups; // everyone | contacts | nobody
  Map<String, dynamic> toJson() => {'last_seen': lastSeen, 'avatar': avatar, 'messages': messages, 'groups': groups};
  factory Privacy.fromJson(Map<String, dynamic>? j) => Privacy(
        lastSeen: j?['last_seen']?.toString() ?? 'everyone',
        avatar: j?['avatar']?.toString() ?? 'everyone',
        messages: j?['messages']?.toString() ?? 'everyone',
        groups: j?['groups']?.toString() ?? 'everyone',
      );
  Privacy copyWith({String? lastSeen, String? avatar, String? messages, String? groups}) => Privacy(
      lastSeen: lastSeen ?? this.lastSeen,
      avatar: avatar ?? this.avatar,
      messages: messages ?? this.messages,
      groups: groups ?? this.groups);
}

/// Профиль в мессенджере. username — ник (profiles.nickname), с 1.2.0 его можно сменить.
class MsUser {
  const MsUser({
    required this.id,
    required this.username,
    required this.name,
    this.verified = false,
    this.avatarUrl,
    this.avatarColor = '#3390EC',
    this.bio = '',
    this.accent = '#3390EC',
    this.frame = 'none',
    this.cover = 'gradient',
    this.emojiStatus,
    this.statusText = '',
    this.birthday,
    this.links = const [],
    this.widgets = const [],
    this.lastSeen,
    this.lastSeenHidden = false,
    this.hasMessenger = true,
    this.isContact = false,
    this.source = 'remember',
    this.privacy = const Privacy(),
    this.statusEmojiUrl,
  });
  final String id, username, name;
  final bool verified;
  final String? avatarUrl;
  final String avatarColor, bio, accent, frame, cover, statusText, source;
  final String? emojiStatus;
  final DateTime? birthday;
  final List<ProfileLink> links;
  final List<ProfileWidget> widgets;
  final DateTime? lastSeen;
  final bool lastSeenHidden, hasMessenger, isContact;
  final Privacy privacy;

  /// Эмодзи-статус из кастомного эмодзи-пака (картинка). Только эмодзи, не стикеры.
  final String? statusEmojiUrl;

  bool get online => lastSeen != null && DateTime.now().difference(lastSeen!).inSeconds < 150;

  String get initials {
    final p = name.trim().split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
    String first(String s) => String.fromCharCodes(s.runes.take(1));
    if (p.isEmpty) return username.isEmpty ? '?' : first(username).toUpperCase();
    if (p.length == 1) return first(p[0]).toUpperCase();
    return (first(p[0]) + first(p[1])).toUpperCase();
  }

  factory MsUser.fromRpc(Map<String, dynamic> j) => MsUser(
        id: j['user_id'].toString(),
        username: j['nickname']?.toString() ?? '',
        name: j['display_name']?.toString() ?? j['nickname']?.toString() ?? '',
        verified: j['verified'] == true,
        avatarUrl: (j['avatar_url'] as String?)?.isNotEmpty == true ? j['avatar_url'] as String : null,
        avatarColor: j['avatar_color']?.toString() ?? '#3390EC',
        bio: j['bio']?.toString() ?? '',
        accent: j['accent']?.toString() ?? '#3390EC',
        frame: j['frame']?.toString() ?? 'none',
        cover: j['cover']?.toString() ?? 'gradient',
        emojiStatus: j['emoji_status'] as String?,
        statusText: j['status_text']?.toString() ?? '',
        birthday: j['birthday'] == null ? null : DateTime.tryParse(j['birthday'].toString()),
        links: [for (final l in (j['links'] as List? ?? const [])) ProfileLink.fromJson(Map<String, dynamic>.from(l as Map))],
        widgets: [for (final w in (j['widgets'] as List? ?? const [])) ProfileWidget.fromJson(Map<String, dynamic>.from(w as Map))],
        lastSeen: parseTs(j['last_seen_at']),
        lastSeenHidden: j['last_seen_hidden'] == true,
        hasMessenger: j['has_messenger'] != false,
        isContact: j['is_contact'] == true,
        statusEmojiUrl: (j['status_emoji_url'] as String?)?.isNotEmpty == true ? j['status_emoji_url'] as String : null,
      );

  /// Строка для записи своей анкеты в remsg_profiles.
  Map<String, dynamic> toProfileRow() => {
        'user_id': id,
        'source': source,
        'display_name': name,
        'avatar_url': avatarUrl,
        'avatar_color': avatarColor,
        'bio': bio,
        'accent': accent,
        'frame': frame,
        'cover': cover,
        'emoji_status': emojiStatus,
        'status_text': statusText,
        'birthday': birthday == null
            ? null
            : '${birthday!.year.toString().padLeft(4, '0')}-${birthday!.month.toString().padLeft(2, '0')}-${birthday!.day.toString().padLeft(2, '0')}',
        'links': [for (final l in links) l.toJson()],
        'widgets': [for (final w in widgets) w.toJson()],
        'privacy': privacy.toJson(),
      };

  MsUser copyWith({
    String? name,
    String? avatarUrl,
    bool clearAvatar = false,
    String? avatarColor,
    String? bio,
    String? accent,
    String? frame,
    String? cover,
    String? emojiStatus,
    bool clearEmojiStatus = false,
    String? statusText,
    DateTime? birthday,
    bool clearBirthday = false,
    List<ProfileLink>? links,
    List<ProfileWidget>? widgets,
    DateTime? lastSeen,
    String? source,
    Privacy? privacy,
    bool? verified,
    String? username,
    String? statusEmojiUrl,
    bool clearStatusEmojiUrl = false,
  }) =>
      MsUser(
        id: id,
        username: username ?? this.username,
        name: name ?? this.name,
        verified: verified ?? this.verified,
        avatarUrl: clearAvatar ? null : (avatarUrl ?? this.avatarUrl),
        avatarColor: avatarColor ?? this.avatarColor,
        bio: bio ?? this.bio,
        accent: accent ?? this.accent,
        frame: frame ?? this.frame,
        cover: cover ?? this.cover,
        emojiStatus: clearEmojiStatus ? null : (emojiStatus ?? this.emojiStatus),
        statusText: statusText ?? this.statusText,
        birthday: clearBirthday ? null : (birthday ?? this.birthday),
        links: links ?? this.links,
        widgets: widgets ?? this.widgets,
        lastSeen: lastSeen ?? this.lastSeen,
        lastSeenHidden: lastSeenHidden,
        hasMessenger: hasMessenger,
        isContact: isContact,
        source: source ?? this.source,
        privacy: privacy ?? this.privacy,
        statusEmojiUrl: clearStatusEmojiUrl ? null : (statusEmojiUrl ?? this.statusEmojiUrl),
      );
}

class MsChat {
  MsChat({
    required this.id,
    required this.kind,
    this.title = '',
    this.description = '',
    this.avatarUrl,
    this.avatarColor = '#3390EC',
    this.isPublic = false,
    this.publicUsername,
    required this.ownerId,
    this.commentsEnabled = true,
    DateTime? createdAt,
    this.lastMessageId,
    this.lastMessageAt,
    this.lastPreview = '',
    this.lastSenderId,
    this.role = MemberRole.member,
    DateTime? lastReadAt,
    this.mutedUntil,
    this.pinnedAt,
    this.archived = false,
    this.unread = 0,
    this.membersCount = 1,
    this.peerId,
    this.peerLastReadAt,
    this.isVerified = false,
    this.botHandle,
  })  : createdAt = createdAt ?? DateTime.now(),
        lastReadAt = lastReadAt ?? DateTime.now();

  final String id;
  final ChatKind kind;
  String title, description;
  String? avatarUrl;
  String avatarColor;
  bool isPublic;
  String? publicUsername;
  final String ownerId;
  bool commentsEnabled;
  final DateTime createdAt;
  String? lastMessageId;
  DateTime? lastMessageAt;
  String lastPreview;
  String? lastSenderId;
  MemberRole role;
  DateTime lastReadAt;
  DateTime? mutedUntil;
  DateTime? pinnedAt;
  bool archived;
  int unread;
  int membersCount;
  final String? peerId;
  DateTime? peerLastReadAt;

  /// Галочка канала (выдаёт только @mih, хранится в remsg_conversations.is_verified).
  bool isVerified;

  /// Официальный бот: 'remsg' (коды входа) или 'stickers' (стикерпаки).
  final String? botHandle;
  bool get isBot => kind == ChatKind.bot;

  bool get muted => mutedUntil != null && mutedUntil!.isAfter(DateTime.now());
  bool get pinned => pinnedAt != null;
  bool get isSaved => kind == ChatKind.direct && peerId == null;
  DateTime get sortAt => lastMessageAt ?? createdAt;
  bool get canPost => kind != ChatKind.channel || role.canManage;

  factory MsChat.fromRpc(Map<String, dynamic> j) => MsChat(
        id: j['id'].toString(),
        kind: chatKindOf(j['kind']?.toString()),
        title: j['title']?.toString() ?? '',
        description: j['description']?.toString() ?? '',
        avatarUrl: (j['avatar_url'] as String?)?.isNotEmpty == true ? j['avatar_url'] as String : null,
        avatarColor: j['avatar_color']?.toString() ?? '#3390EC',
        isPublic: j['is_public'] == true,
        publicUsername: j['public_username'] as String?,
        ownerId: j['owner_id']?.toString() ?? '',
        commentsEnabled: j['comments_enabled'] != false,
        createdAt: parseTs(j['created_at']),
        lastMessageId: j['last_message_id']?.toString(),
        lastMessageAt: parseTs(j['last_message_at']),
        lastPreview: j['last_message_preview']?.toString() ?? '',
        lastSenderId: j['last_sender_id']?.toString(),
        role: roleOf(j['role']?.toString()),
        lastReadAt: parseTs(j['last_read_at']),
        mutedUntil: parseTs(j['muted_until']),
        pinnedAt: parseTs(j['pinned_at']),
        archived: j['archived'] == true,
        unread: (j['unread'] as num?)?.toInt() ?? 0,
        membersCount: (j['members_count'] as num?)?.toInt() ?? 1,
        peerId: j['peer_id']?.toString(),
        peerLastReadAt: parseTs(j['peer_last_read_at']),
        isVerified: j['is_verified'] == true,
        botHandle: j['bot_handle'] as String?,
      );
}

class MsReaction {
  const MsReaction(this.emoji, this.userIds);
  final String emoji;
  final Set<String> userIds;
  int get count => userIds.length;
}

class MsMessage {
  MsMessage({
    required this.id,
    required this.chatId,
    required this.senderId,
    this.body = '',
    this.kind = 'text',
    this.mediaUrl,
    this.mediaMeta = const {},
    this.replyToId,
    this.threadRootId,
    this.clientId,
    required this.createdAt,
    this.editedAt,
    this.deletedAt,
    this.views = 0,
    this.commentsCount = 0,
    this.state = SendState.sent,
    Map<String, Set<String>>? reactions,
    this.localBytes,
    this.senderBot,
  }) : reactions = reactions ?? {};

  String id;
  final String chatId, senderId;
  String body;
  final String kind;
  String? mediaUrl;
  Map<String, dynamic> mediaMeta;
  final String? replyToId, threadRootId, clientId;
  DateTime createdAt;
  DateTime? editedAt, deletedAt;
  int views, commentsCount;
  SendState state;
  final Map<String, Set<String>> reactions;
  /// Фото, которое ещё загружается (показываем сразу, до ответа сервера).
  List<int>? localBytes;

  /// Сообщение от официального бота ('remsg' | 'stickers'): sender_id — сам пользователь.
  final String? senderBot;
  bool get fromBot => senderBot != null;
  bool get isSticker => kind == 'sticker';
  String? get loginCode => mediaMeta['login_code']?.toString();

  bool get isSystem => kind == 'system';
  bool get isDeleted => deletedAt != null;
  bool get isImage => kind == 'image';
  List<MsReaction> get reactionList =>
      [for (final e in reactions.entries) if (e.value.isNotEmpty) MsReaction(e.key, e.value)]
        ..sort((a, b) => b.count.compareTo(a.count));

  factory MsMessage.fromRow(Map<String, dynamic> j) => MsMessage(
        id: j['id'].toString(),
        chatId: j['conversation_id'].toString(),
        senderId: j['sender_id'].toString(),
        body: j['body']?.toString() ?? '',
        kind: j['kind']?.toString() ?? 'text',
        mediaUrl: j['media_url'] as String?,
        mediaMeta: Map<String, dynamic>.from(j['media_meta'] as Map? ?? const {}),
        replyToId: j['reply_to_id']?.toString(),
        threadRootId: j['thread_root_id']?.toString(),
        clientId: j['client_id']?.toString(),
        createdAt: parseTs(j['created_at']) ?? DateTime.now(),
        editedAt: parseTs(j['edited_at']),
        deletedAt: parseTs(j['deleted_at']),
        views: (j['views'] as num?)?.toInt() ?? 0,
        commentsCount: (j['comments_count'] as num?)?.toInt() ?? 0,
        senderBot: j['sender_bot'] as String?,
      );

  void mergeFrom(MsMessage o) {
    id = o.id;
    body = o.body;
    mediaUrl = o.mediaUrl ?? mediaUrl;
    mediaMeta = o.mediaMeta;
    createdAt = o.createdAt;
    editedAt = o.editedAt;
    deletedAt = o.deletedAt;
    views = o.views;
    commentsCount = o.commentsCount;
    if (state == SendState.pending || state == SendState.failed) state = SendState.sent;
  }

  String preview() {
    if (isDeleted) return 'Сообщение удалено';
    if (isImage) return body.isEmpty ? '🖼 Фото' : '🖼 ${plainCustomEmoji(body)}';
    if (isSticker) return '${mediaMeta['emoji'] ?? ''} Стикер'.trim();
    return plainCustomEmoji(body);
  }
}

/// Папка чатов (вкладки над списком, как в Telegram).
class MsFolder {
  MsFolder({required this.id, required this.title, this.emoji, this.kinds = const {}, this.chatIds = const {}, double? position})
      : position = position ?? DateTime.now().millisecondsSinceEpoch / 1000;
  final String id;
  String title;
  String? emoji;
  Set<String> kinds; // direct | group | channel | unread
  Set<String> chatIds;
  double position;

  bool contains(MsChat c) {
    if (chatIds.contains(c.id)) return true;
    if (kinds.contains('unread') && c.unread > 0) return true;
    return kinds.contains(c.kind.name);
  }

  Map<String, dynamic> toRow(String uid) =>
      {'id': id, 'user_id': uid, 'title': title, 'emoji': emoji, 'kinds': kinds.toList(), 'chat_ids': chatIds.toList(), 'position': position};
  factory MsFolder.fromRow(Map<String, dynamic> j) => MsFolder(
        id: j['id'].toString(),
        title: j['title']?.toString() ?? '',
        emoji: j['emoji'] as String?,
        kinds: {for (final k in (j['kinds'] as List? ?? const [])) k.toString()},
        chatIds: {for (final k in (j['chat_ids'] as List? ?? const [])) k.toString()},
        position: (j['position'] as num?)?.toDouble(),
      );
}

/// Цвета имён в группах (как в Telegram — по id отправителя).
const peerNameColors = [
  Color(0xFFE17076), Color(0xFFFAA774), Color(0xFFA695E7), Color(0xFF7BC862),
  Color(0xFF6EC9CB), Color(0xFF65AADD), Color(0xFFEE7AAE),
];
Color peerColor(String id) => peerNameColors[id.hashCode.abs() % peerNameColors.length];

// ------------------------------------------------------------------ REMsg 1.2.0

/// Сохранённый контакт (как в Telegram): своё имя и фамилия для человека.
class MsContact {
  const MsContact({required this.userId, required this.firstName, this.lastName = '', this.username});
  final String userId, firstName, lastName;
  final String? username;
  String get fullName => '$firstName $lastName'.trim();
  factory MsContact.fromRow(Map<String, dynamic> j) => MsContact(
        userId: j['contact_user_id'].toString(),
        firstName: j['first_name']?.toString() ?? '',
        lastName: j['last_name']?.toString() ?? '',
        username: j['nickname']?.toString(),
      );
}

/// Картинка из стикерпака или эмодзи-пака.
class MsPackItem {
  const MsPackItem({required this.id, required this.imageUrl, this.emojiTag = '', this.packId = ''});
  final String id, imageUrl, emojiTag, packId;
  factory MsPackItem.fromJson(Map<String, dynamic> j, [String packId = '']) => MsPackItem(
        id: j['id'].toString(),
        imageUrl: j['image_url']?.toString() ?? '',
        emojiTag: j['emoji_tag']?.toString() ?? '',
        packId: j['pack_id']?.toString() ?? packId,
      );
}

/// Общедоступный стикерпак (kind = sticker) или пак кастомных эмодзи (kind = emoji).
class MsPack {
  const MsPack({required this.id, required this.kind, required this.title, required this.shortName, required this.creatorId, this.isPublic = true, this.items = const []});
  final String id, kind, title, shortName, creatorId;
  final bool isPublic;
  final List<MsPackItem> items;
  bool get isEmoji => kind == 'emoji';
  bool get isSticker => kind == 'sticker';
  factory MsPack.fromJson(Map<String, dynamic> j) {
    final id = j['id'].toString();
    return MsPack(
      id: id,
      kind: j['kind']?.toString() ?? 'sticker',
      title: j['title']?.toString() ?? '',
      shortName: j['short_name']?.toString() ?? '',
      creatorId: j['creator_id']?.toString() ?? '',
      isPublic: j['is_public'] != false,
      items: [for (final i in (j['items'] as List? ?? const [])) MsPackItem.fromJson(Map<String, dynamic>.from(i as Map), id)],
    );
  }
  MsPack copyWith({bool? isPublic, List<MsPackItem>? items, String? title}) =>
      MsPack(id: id, kind: kind, title: title ?? this.title, shortName: shortName, creatorId: creatorId, isPublic: isPublic ?? this.isPublic, items: items ?? this.items);
}

/// Кастомный эмодзи внутри текста: [ce:<url>].
final customEmojiRe = RegExp(r'\[ce:([^\]\s]+)\]');
String customEmojiToken(String url) => '[ce:$url]';

/// Текст без картинок-эмодзи (для превью и уведомлений).
String plainCustomEmoji(String s) => s.contains('[ce:') ? s.replaceAll(customEmojiRe, '✨') : s;

/// Сообщение только из 1–3 кастомных эмодзи — показываем крупно, без пузыря.
bool isJumboCustomEmoji(String s) {
  final t = s.trim();
  if (!t.startsWith('[ce:')) return false;
  final n = customEmojiRe.allMatches(t).length;
  return n >= 1 && n <= 3 && t.replaceAll(customEmojiRe, '').trim().isEmpty;
}

/// Проверка нового @username так же, как на сервере: null — всё хорошо.
String? usernameError(String raw) {
  final u = raw.trim().replaceFirst('@', '').toLowerCase();
  if (u.length < 3) return 'short';
  if (u.length > 24) return 'long';
  if (!RegExp(r'^[a-z0-9_]+$').hasMatch(u)) return 'chars';
  if (reservedUsernames.contains(u)) return 'reserved';
  return null;
}

const reservedUsernames = {'remsg', 'stickers', 'admin', 'support', 'system', 'bot'};
