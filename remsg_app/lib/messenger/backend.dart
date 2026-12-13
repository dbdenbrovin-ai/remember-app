// Доступ к серверу REMsg: интерфейс + реализация на Supabase.
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'models.dart';

/// Базовые данные профиля аккаунта (таблица profiles; для первого запуска).
class AccountBasics {
  const AccountBasics({required this.id, required this.nickname, required this.displayName, this.avatarUrl, this.avatarColor = '#5B6CF0', this.verified = false});
  final String id, nickname, displayName, avatarColor;
  final String? avatarUrl;
  final bool verified;
}

class MemberInfo {
  const MemberInfo(this.userId, this.role, this.lastReadAt);
  final String userId;
  final MemberRole role;
  final DateTime lastReadAt;
}

class PublicChat {
  const PublicChat({required this.id, required this.kind, required this.title, this.description = '', this.username, this.avatarUrl, this.avatarColor = '#3390EC', this.members = 0, this.isVerified = false, this.botHandle});
  final String id, title, description, avatarColor;
  /// Официальный бот (@remsg / @stickers): открывать через openBotChat.
  final String? botHandle;
  final bool isVerified;
  final ChatKind kind;
  final String? username, avatarUrl;
  final int members;
}

/// Колбэки реалтайма (Supabase Realtime уже фильтрует строки по RLS).
class MsRealtimeHandler {
  const MsRealtimeHandler({
    required this.onMessage,
    required this.onMember,
    required this.onReaction,
    required this.onConversation,
    required this.onStatus,
  });
  final void Function(Map<String, dynamic> row, bool isUpdate) onMessage;
  final void Function(Map<String, dynamic> row, String event) onMember;
  final void Function(Map<String, dynamic> row, bool added) onReaction;
  final void Function(Map<String, dynamic> row) onConversation;
  final void Function(bool connected) onStatus;
}

/// Ответ сервера при входе с устройства (remsg_begin_device_login и проверки).
class DeviceLoginResult {
  const DeviceLoginResult({this.status = 'trusted', this.ok = true, this.error, this.hasSecurityQuestion = false, this.securityQuestion, this.attemptsLeft});
  /// trusted | setup_security_question | code_required | question_required (нет других устройств) | unsupported (миграция 1.2.0 ещё не применена)
  final String status;
  final bool ok;
  final String? error;
  final bool hasSecurityQuestion;
  final String? securityQuestion;
  final int? attemptsLeft;
  bool get trusted => status == 'trusted' || status == 'unsupported';
  factory DeviceLoginResult.fromJson(Map<String, dynamic> j) => DeviceLoginResult(
        status: j['status']?.toString() ?? (j['ok'] == true ? 'trusted' : 'error'),
        ok: j['ok'] != false,
        error: j['error']?.toString(),
        hasSecurityQuestion: j['has_security_question'] == true,
        securityQuestion: (j['security_question'] as String?)?.trim().isNotEmpty == true ? j['security_question'] as String : null,
        attemptsLeft: (j['attempts_left'] as num?)?.toInt(),
      );
}

class DeviceSessionInfo {
  const DeviceSessionInfo({required this.deviceId, this.name = '', this.platform = '', this.verified = false, this.lastSeen});
  final String deviceId, name, platform;
  final bool verified;
  final DateTime? lastSeen;
}

class BackendError implements Exception {
  BackendError(this.code, [this.details]);
  final String code;
  final String? details;
  @override
  String toString() => details == null ? code : '$code: $details';
}

abstract class MsBackend {
  String? get uid;
  Future<bool> schemaReady();
  Future<AccountBasics?> accountProfile();
  Future<MsUser?> loadMyProfile();
  Future<void> saveMyProfile(MsUser u);
  Future<List<MsUser>> profiles(List<String> ids);
  Future<List<String>> searchUsers(String q);
  Future<List<PublicChat>> findPublic(String q);
  Future<List<MsChat>> chatList();
  Future<List<MsMessage>> messages(String chatId, {DateTime? before, String? threadRoot, int limit = 50});
  Future<MsMessage?> messageById(String id);
  Future<Map<String, Map<String, Set<String>>>> reactions(List<String> messageIds);
  Future<MsMessage> send(MsMessage draft);
  Future<String> uploadMedia(String path, Uint8List bytes, {String contentType = 'image/jpeg'});
  Future<void> react(MsMessage m, String emoji, bool add);
  Future<void> editMessage(String id, String body);
  Future<void> deleteMessage(String id);
  Future<String> openDirect(String peerId);
  Future<String> createChat({required ChatKind kind, required String title, String description = '', List<String> members = const [], bool isPublic = false, String? publicUsername, String avatarColor = '#3390EC', String? avatarUrl});
  Future<void> updateChat(MsChat c);
  /// Выдать/снять галочку каналу. Сервер разрешает только @mih.
  Future<bool> setChatVerified(String chatId, bool verified);
  Future<int> addMembers(String chatId, List<String> userIds);
  Future<void> setRole(String chatId, String userId, MemberRole role);
  Future<void> removeMember(String chatId, String userId);
  Future<void> joinPublic(String chatId);
  Future<List<MemberInfo>> members(String chatId);
  Future<void> markRead(String chatId);
  Future<void> setMemberState(String chatId, {DateTime? mutedUntil, bool clearMute = false, DateTime? pinnedAt, bool clearPin = false, bool? archived});
  Future<List<MsFolder>> folders();
  Future<void> saveFolder(MsFolder f);
  Future<void> deleteFolder(String id);
  Future<void> touchPresence();
  void subscribe(MsRealtimeHandler h);
  void unsubscribe();
  /// Индикатор «печатает…»: подписка на канал чата.
  void watchTyping(String chatId, void Function(String userId) onTyping);
  void unwatchTyping(String chatId);
  void sendTyping(String chatId);

  // ---------------------------------------------------------------- REMsg 1.2.0
  /// Версия схемы сервера (remsg_schema_version): 4 = контакты, боты, стикеры.
  int get schemaVersion;
  Future<List<MsContact>> contacts();
  Future<MsContact> upsertContact(String userId, String firstName, String lastName);
  Future<void> deleteContact(String userId);
  /// Сменить @username. Ошибки: username_invalid | username_reserved | username_taken.
  Future<String> updateUsername(String username);
  Future<String> openBotChat(String handle);
  /// Создать чаты официальных ботов при первом запуске 1.2.0 (сервер), демо — ничего.
  Future<void> ensureOfficialBots();
  Future<void> botReply(String handle, String body, {Map<String, dynamic> meta = const {}});
  Future<DeviceLoginResult> beginDeviceLogin(String deviceId, String deviceName, String platform);
  Future<DeviceLoginResult> verifyLoginCode(String deviceId, String code, String deviceName, String platform);
  Future<DeviceLoginResult> verifySecurityQuestion(String deviceId, String answer, String deviceName, String platform);
  Future<DeviceLoginResult> setSecurityQuestion(String question, String answer, String deviceId);
  Future<String?> mySecurityQuestion();
  Future<void> touchDeviceSession(String deviceId, String deviceName, String platform);
  Future<void> revokeDeviceSession(String deviceId);
  Future<List<DeviceSessionInfo>> deviceSessions();
  Future<List<MsPack>> packs();
  Future<MsPack> createPack(String kind, String title, String shortName, {bool isPublic = false});
  Future<MsPackItem> addPackItem(String packId, String imageUrl, String emojiTag);
  Future<void> setPackPublic(String packId, bool isPublic);
  Future<void> deletePack(String packId);
  /// Эмодзи-статус: картинка из эмодзи-пака (url) или обычный эмодзи (text). Сервер не даёт поставить стикер.
  Future<void> setStatusEmoji({String? url, String? text});
}

class SupabaseBackend implements MsBackend {
  SupabaseBackend(this.sb);
  final SupabaseClient sb;
  RealtimeChannel? _rt;
  final Map<String, RealtimeChannel> _typing = {};

  @override
  String? get uid => sb.auth.currentUser?.id;

  int _schema = 0;
  @override
  int get schemaVersion => _schema;

  static List<Map<String, dynamic>> _rows(dynamic v) => [for (final e in (v as List)) Map<String, dynamic>.from(e as Map)];

  Never _wrap(Object e) {
    if (e is PostgrestException) {
      final m = e.message;
      for (final code in ['privacy_restricted', 'forbidden', 'user_not_found', 'not_public', 'title_required', 'username_reserved', 'not_custom_emoji', 'first_name_required', 'bot_not_found']) {
        if (m.contains(code)) throw BackendError(code);
      }
      if (m.contains('Only @mih')) throw BackendError('forbidden', m);
      if (m.contains('remsg_conversations_public_username')) throw BackendError('username_taken');
      throw BackendError('server', m);
    }
    if (e is BackendError) throw e;
    throw BackendError('network', e.toString());
  }

  Future<T> _guard<T>(Future<T> Function() f) async {
    try {
      return await f();
    } catch (e) {
      _wrap(e);
    }
  }

  @override
  Future<bool> schemaReady() async {
    try {
      final v = await sb.rpc('remsg_schema_version');
      _schema = (v as num).toInt();
      return _schema >= 2;
    } on PostgrestException catch (e) {
      // функция не найдена → миграция REMsg 2.0 ещё не выполнена
      if (e.code == 'PGRST202' || e.message.contains('remsg_schema_version')) return false;
      rethrow;
    }
  }

  @override
  Future<AccountBasics?> accountProfile() => _guard(() async {
        final id = uid;
        if (id == null) return null;
        final r = await sb.from('profiles').select('id,nickname,display_name,avatar_url,avatar_color,verified').eq('id', id).maybeSingle();
        if (r == null) return null;
        return AccountBasics(
          id: id,
          nickname: r['nickname']?.toString() ?? '',
          displayName: (r['display_name'] as String?)?.isNotEmpty == true ? r['display_name'] as String : (r['nickname']?.toString() ?? ''),
          avatarUrl: (r['avatar_url'] as String?)?.isNotEmpty == true ? r['avatar_url'] as String : null,
          avatarColor: r['avatar_color']?.toString() ?? '#5B6CF0',
          verified: r['verified'] == true,
        );
      });

  @override
  Future<MsUser?> loadMyProfile() => _guard(() async {
        final id = uid;
        if (id == null) return null;
        final own = await sb.from('remsg_profiles').select('user_id,source,privacy').eq('user_id', id).maybeSingle();
        if (own == null) return null;
        final pub = await profiles([id]);
        if (pub.isEmpty) return null;
        return pub.first.copyWith(source: own['source']?.toString(), privacy: Privacy.fromJson(Map<String, dynamic>.from(own['privacy'] as Map? ?? const {})));
      });

  @override
  Future<void> saveMyProfile(MsUser u) => _guard(() async {
        await sb.from('remsg_profiles').upsert({...u.toProfileRow(), 'updated_at': DateTime.now().toUtc().toIso8601String()}, onConflict: 'user_id');
      });

  @override
  Future<List<MsUser>> profiles(List<String> ids) => _guard(() async {
        if (ids.isEmpty) return <MsUser>[];
        final rows = _rows(await sb.rpc('remsg_get_profiles', params: {'p_ids': ids}));
        return [for (final r in rows) MsUser.fromRpc(r)];
      });

  @override
  Future<List<String>> searchUsers(String q) => _guard(() async {
        final v = await sb.rpc('remsg_search_users', params: {'p_query': q});
        return [for (final e in (v as List)) e is Map ? e.values.first.toString() : e.toString()];
      });

  @override
  Future<List<PublicChat>> findPublic(String q) => _guard(() async {
        final rows = _rows(await sb.rpc('remsg_find_public', params: {'p_query': q}));
        return [
          for (final r in rows)
            PublicChat(
              id: r['id'].toString(),
              kind: chatKindOf(r['kind']?.toString()),
              title: r['title']?.toString() ?? '',
              description: r['description']?.toString() ?? '',
              username: r['public_username'] as String?,
              avatarUrl: r['avatar_url'] as String?,
              avatarColor: r['avatar_color']?.toString() ?? '#3390EC',
              members: (r['members_count'] as num?)?.toInt() ?? 0,
              isVerified: r['is_verified'] == true,
              botHandle: r['bot_handle'] as String?,
            )
        ];
      });

  @override
  Future<List<MsChat>> chatList() => _guard(() async {
        final rows = _rows(await sb.rpc('remsg_chat_list'));
        final me = uid;
        return [
          for (final r in rows)
            MsChat.fromRpc({...r, if (r['peer_id'] == null && r['kind'] == 'direct') 'peer_id': null})
        ].where((c) => me != null).toList();
      });

  static const _msgCols0 =
      'id,conversation_id,sender_id,body,kind,media_url,media_meta,reply_to_id,thread_root_id,client_id,created_at,edited_at,deleted_at,views,comments_count';
  // sender_bot появился в миграции 1.2.0 (schema 4) — до неё не запрашиваем, иначе сообщения не загрузятся
  String get _msgCols => _schema >= 4 ? '$_msgCols0,sender_bot' : _msgCols0;

  @override
  Future<List<MsMessage>> messages(String chatId, {DateTime? before, String? threadRoot, int limit = 50}) => _guard(() async {
        var q = sb.from('remsg_messages').select(_msgCols).eq('conversation_id', chatId);
        q = threadRoot == null ? q.isFilter('thread_root_id', null) : q.eq('thread_root_id', threadRoot);
        if (before != null) q = q.lt('created_at', before.toUtc().toIso8601String());
        final rows = _rows(await q.order('created_at', ascending: false).limit(limit));
        return [for (final r in rows.reversed) MsMessage.fromRow(r)];
      });

  @override
  Future<MsMessage?> messageById(String id) => _guard(() async {
        final r = await sb.from('remsg_messages').select(_msgCols).eq('id', id).maybeSingle();
        return r == null ? null : MsMessage.fromRow(r);
      });

  @override
  Future<Map<String, Map<String, Set<String>>>> reactions(List<String> messageIds) => _guard(() async {
        final out = <String, Map<String, Set<String>>>{};
        if (messageIds.isEmpty) return out;
        final rows = _rows(await sb.from('remsg_reactions').select('message_id,user_id,emoji').inFilter('message_id', messageIds));
        for (final r in rows) {
          out.putIfAbsent(r['message_id'].toString(), () => {}).putIfAbsent(r['emoji'].toString(), () => <String>{}).add(r['user_id'].toString());
        }
        return out;
      });

  @override
  Future<MsMessage> send(MsMessage d) => _guard(() async {
        final row = {
          'conversation_id': d.chatId,
          'sender_id': d.senderId,
          'body': d.body,
          'kind': d.kind,
          'media_url': d.mediaUrl,
          'media_meta': d.mediaMeta,
          'reply_to_id': d.replyToId,
          'thread_root_id': d.threadRootId,
          'client_id': d.clientId,
        };
        // идемпотентно: повтор после обрыва связи не создаст дубль
        await sb.from('remsg_messages').upsert(row, onConflict: 'sender_id,client_id', ignoreDuplicates: true);
        final saved = await sb.from('remsg_messages').select(_msgCols).eq('sender_id', d.senderId).eq('client_id', d.clientId!).single();
        return MsMessage.fromRow(saved);
      });

  @override
  Future<String> uploadMedia(String path, Uint8List bytes, {String contentType = 'image/jpeg'}) => _guard(() async {
        await sb.storage.from('remsg-media').uploadBinary(path, bytes,
            fileOptions: FileOptions(upsert: true, contentType: contentType, cacheControl: '31536000'));
        return sb.storage.from('remsg-media').getPublicUrl(path);
      });

  @override
  Future<void> react(MsMessage m, String emoji, bool add) => _guard(() async {
        if (add) {
          await sb.from('remsg_reactions').upsert({'message_id': m.id, 'conversation_id': m.chatId, 'user_id': uid, 'emoji': emoji},
              onConflict: 'message_id,user_id,emoji', ignoreDuplicates: true);
        } else {
          await sb.from('remsg_reactions').delete().eq('message_id', m.id).eq('user_id', uid!).eq('emoji', emoji);
        }
      });

  @override
  Future<void> editMessage(String id, String body) => _guard(() async {
        await sb.from('remsg_messages').update({'body': body, 'edited_at': DateTime.now().toUtc().toIso8601String()}).eq('id', id);
      });

  @override
  Future<void> deleteMessage(String id) => _guard(() async {
        await sb.rpc('remsg_delete_message', params: {'p_message': id});
      });

  @override
  Future<String> openDirect(String peerId) => _guard(() async => (await sb.rpc('remsg_open_direct', params: {'p_peer': peerId})).toString());

  @override
  Future<String> createChat({required ChatKind kind, required String title, String description = '', List<String> members = const [], bool isPublic = false, String? publicUsername, String avatarColor = '#3390EC', String? avatarUrl}) =>
      _guard(() async {
        final params = <String, dynamic>{
          'p_kind': kind.name,
          'p_title': title,
          'p_description': description,
          'p_members': members,
          'p_is_public': isPublic,
          'p_public_username': publicUsername,
          'p_avatar_color': avatarColor,
        };
        if (avatarUrl == null) return (await sb.rpc('remsg_create_chat', params: params)).toString();
        try {
          return (await sb.rpc('remsg_create_chat', params: {...params, 'p_avatar_url': avatarUrl})).toString();
        } on PostgrestException catch (e) {
          // миграция 1.0.1 ещё не применена: создаём без фото и ставим его отдельным вызовом
          if (e.code != 'PGRST202' && !e.message.contains('p_avatar_url')) rethrow;
          final id = (await sb.rpc('remsg_create_chat', params: params)).toString();
          await sb.rpc('remsg_update_chat', params: {
            'p_chat': id, 'p_title': title, 'p_description': description, 'p_avatar_url': avatarUrl, 'p_avatar_color': avatarColor,
            'p_is_public': isPublic, 'p_public_username': publicUsername, 'p_comments_enabled': true,
          });
          return id;
        }
      });

  @override
  Future<bool> setChatVerified(String chatId, bool verified) => _guard(() async {
        final v = await sb.rpc('remsg_set_chat_verified', params: {'p_chat_id': chatId, 'p_verified': verified});
        return v == true;
      });

  @override
  Future<void> updateChat(MsChat c) => _guard(() async {
        await sb.rpc('remsg_update_chat', params: {
          'p_chat': c.id,
          'p_title': c.title,
          'p_description': c.description,
          'p_avatar_url': c.avatarUrl,
          'p_avatar_color': c.avatarColor,
          'p_is_public': c.isPublic,
          'p_public_username': c.publicUsername,
          'p_comments_enabled': c.commentsEnabled,
        });
      });

  @override
  Future<int> addMembers(String chatId, List<String> userIds) =>
      _guard(() async => ((await sb.rpc('remsg_add_members', params: {'p_chat': chatId, 'p_members': userIds})) as num).toInt());

  @override
  Future<void> setRole(String chatId, String userId, MemberRole role) =>
      _guard(() async => sb.rpc('remsg_set_role', params: {'p_chat': chatId, 'p_user': userId, 'p_role': role.name}));

  @override
  Future<void> removeMember(String chatId, String userId) =>
      _guard(() async => sb.rpc('remsg_remove_member', params: {'p_chat': chatId, 'p_user': userId}));

  @override
  Future<void> joinPublic(String chatId) => _guard(() async => sb.rpc('remsg_join_public', params: {'p_chat': chatId}));

  @override
  Future<List<MemberInfo>> members(String chatId) => _guard(() async {
        final rows = _rows(await sb.from('remsg_members').select('user_id,role,last_read_at').eq('conversation_id', chatId).limit(1000));
        return [for (final r in rows) MemberInfo(r['user_id'].toString(), roleOf(r['role']?.toString()), parseTs(r['last_read_at']) ?? DateTime(2000))];
      });

  @override
  Future<void> markRead(String chatId) => _guard(() async => sb.rpc('remsg_mark_read', params: {'p_chat': chatId}));

  @override
  Future<void> setMemberState(String chatId, {DateTime? mutedUntil, bool clearMute = false, DateTime? pinnedAt, bool clearPin = false, bool? archived}) => _guard(() async {
        final patch = <String, dynamic>{
          if (mutedUntil != null || clearMute) 'muted_until': mutedUntil?.toUtc().toIso8601String(),
          if (pinnedAt != null || clearPin) 'pinned_at': pinnedAt?.toUtc().toIso8601String(),
          'archived': ?archived,
        };
        if (patch.isEmpty) return;
        await sb.from('remsg_members').update(patch).eq('conversation_id', chatId).eq('user_id', uid!);
      });

  @override
  Future<List<MsFolder>> folders() => _guard(() async {
        final rows = _rows(await sb.from('remsg_folders').select().eq('user_id', uid!).order('position'));
        return [for (final r in rows) MsFolder.fromRow(r)];
      });

  @override
  Future<void> saveFolder(MsFolder f) => _guard(() async => sb.from('remsg_folders').upsert(f.toRow(uid!)));

  @override
  Future<void> deleteFolder(String id) => _guard(() async => sb.from('remsg_folders').delete().eq('id', id));

  @override
  Future<void> touchPresence() async {
    try {
      await sb.rpc('remsg_touch_presence');
    } catch (e) {
      debugPrint('remsg presence: $e');
    }
  }

  @override
  void subscribe(MsRealtimeHandler h) {
    unsubscribe();
    final ch = sb.channel('remsg-v2-${uid ?? ''}-${DateTime.now().millisecondsSinceEpoch}');
    ch
      ..onPostgresChanges(event: PostgresChangeEvent.insert, schema: 'public', table: 'remsg_messages', callback: (p) => h.onMessage(p.newRecord, false))
      ..onPostgresChanges(event: PostgresChangeEvent.update, schema: 'public', table: 'remsg_messages', callback: (p) => h.onMessage(p.newRecord, true))
      ..onPostgresChanges(event: PostgresChangeEvent.insert, schema: 'public', table: 'remsg_members', callback: (p) => h.onMember(p.newRecord, 'insert'))
      ..onPostgresChanges(event: PostgresChangeEvent.update, schema: 'public', table: 'remsg_members', callback: (p) => h.onMember(p.newRecord, 'update'))
      ..onPostgresChanges(event: PostgresChangeEvent.delete, schema: 'public', table: 'remsg_members', callback: (p) => h.onMember(p.oldRecord, 'delete'))
      ..onPostgresChanges(event: PostgresChangeEvent.insert, schema: 'public', table: 'remsg_reactions', callback: (p) => h.onReaction(p.newRecord, true))
      ..onPostgresChanges(event: PostgresChangeEvent.delete, schema: 'public', table: 'remsg_reactions', callback: (p) => h.onReaction(p.oldRecord, false))
      ..onPostgresChanges(event: PostgresChangeEvent.update, schema: 'public', table: 'remsg_conversations', callback: (p) => h.onConversation(p.newRecord))
      ..subscribe((status, err) {
        if (status == RealtimeSubscribeStatus.subscribed) h.onStatus(true);
        if (status == RealtimeSubscribeStatus.channelError || status == RealtimeSubscribeStatus.timedOut || status == RealtimeSubscribeStatus.closed) {
          h.onStatus(false);
        }
      });
    _rt = ch;
  }

  @override
  void unsubscribe() {
    final c = _rt;
    _rt = null;
    if (c != null) sb.removeChannel(c);
    for (final t in _typing.values) {
      sb.removeChannel(t);
    }
    _typing.clear();
  }

  @override
  void watchTyping(String chatId, void Function(String userId) onTyping) {
    unwatchTyping(chatId);
    final ch = sb.channel('remsg-typing-$chatId');
    ch
      ..onBroadcast(event: 'typing', callback: (p) {
        final u = p['user_id']?.toString();
        if (u != null && u != uid) onTyping(u);
      })
      ..subscribe();
    _typing[chatId] = ch;
  }

  @override
  void unwatchTyping(String chatId) {
    final c = _typing.remove(chatId);
    if (c != null) sb.removeChannel(c);
  }

  @override
  void sendTyping(String chatId) {
    _typing[chatId]?.sendBroadcastMessage(event: 'typing', payload: {'user_id': uid});
  }

  // ---------------------------------------------------------------- REMsg 1.2.0
  static Map<String, dynamic> _obj(dynamic v) => v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};

  /// RPC вернул {ok:false, error} — превращаем в BackendError с кодом ошибки.
  static Map<String, dynamic> _okOrThrow(dynamic v) {
    final m = _obj(v);
    if (m['ok'] == false) throw BackendError(m['error']?.toString() ?? 'server');
    return m;
  }

  static bool _missing(PostgrestException e) => e.code == 'PGRST202' || e.code == '42883' || e.message.contains('Could not find the function');

  @override
  Future<List<MsContact>> contacts() async {
    if (_schema < 4) return const [];
    return _guard(() async => [for (final r in _rows(await sb.rpc('remsg_list_contacts'))) MsContact.fromRow(r)]);
  }

  @override
  Future<MsContact> upsertContact(String userId, String firstName, String lastName) => _guard(() async {
        final m = _okOrThrow(await sb.rpc('remsg_upsert_contact', params: {'p_contact_user_id': userId, 'p_first_name': firstName, 'p_last_name': lastName}));
        return MsContact(userId: userId, firstName: m['first_name']?.toString() ?? firstName.trim(), lastName: m['last_name']?.toString() ?? lastName.trim());
      });

  @override
  Future<void> deleteContact(String userId) => _guard(() async => sb.rpc('remsg_delete_contact', params: {'p_contact_user_id': userId}));

  @override
  Future<String> updateUsername(String username) => _guard(() async {
        final m = _okOrThrow(await sb.rpc('remsg_update_username', params: {'p_username': username}));
        return m['username']?.toString() ?? username;
      });

  @override
  Future<String> openBotChat(String handle) => _guard(() async => (await sb.rpc('remsg_open_bot_chat', params: {'p_bot_handle': handle})).toString());

  @override
  Future<void> ensureOfficialBots() async {
    if (_schema < 4) return;
    try {
      await sb.rpc('remsg_open_bot_chat', params: {'p_bot_handle': 'remsg'});
    } catch (e) {
      debugPrint('remsg bots: $e');
    }
  }

  @override
  Future<void> botReply(String handle, String body, {Map<String, dynamic> meta = const {}}) =>
      _guard(() async => sb.rpc('remsg_bot_reply', params: {'p_bot_handle': handle, 'p_body': body, 'p_meta': meta}));

  Future<DeviceLoginResult> _device(String fn, Map<String, dynamic> params) async {
    try {
      return DeviceLoginResult.fromJson(_obj(await sb.rpc(fn, params: params)));
    } on PostgrestException catch (e) {
      // сервер ещё без миграции 1.2.0 — входим как раньше, без кода
      if (_missing(e)) return const DeviceLoginResult(status: 'unsupported');
      _wrap(e);
    } catch (e) {
      _wrap(e);
    }
  }

  @override
  Future<DeviceLoginResult> beginDeviceLogin(String deviceId, String deviceName, String platform) =>
      _device('remsg_begin_device_login', {'p_device_id': deviceId, 'p_device_name': deviceName, 'p_platform': platform});

  @override
  Future<DeviceLoginResult> verifyLoginCode(String deviceId, String code, String deviceName, String platform) =>
      _device('remsg_verify_login_code', {'p_device_id': deviceId, 'p_code': code, 'p_device_name': deviceName, 'p_platform': platform});

  @override
  Future<DeviceLoginResult> verifySecurityQuestion(String deviceId, String answer, String deviceName, String platform) =>
      _device('remsg_verify_security_question', {'p_device_id': deviceId, 'p_answer': answer, 'p_device_name': deviceName, 'p_platform': platform});

  @override
  Future<DeviceLoginResult> setSecurityQuestion(String question, String answer, String deviceId) =>
      _device('remsg_set_security_question', {'p_question': question, 'p_answer': answer, 'p_device_id': deviceId});

  @override
  Future<String?> mySecurityQuestion() => _guard(() async {
        final m = _obj(await sb.rpc('remsg_my_security_question'));
        return m['has_security_question'] == true ? m['question']?.toString() : null;
      });

  @override
  Future<void> touchDeviceSession(String deviceId, String deviceName, String platform) async {
    if (_schema < 4) return;
    try {
      await sb.rpc('remsg_touch_device_session', params: {'p_device_id': deviceId, 'p_device_name': deviceName, 'p_platform': platform});
    } catch (e) {
      debugPrint('remsg device touch: $e');
    }
  }

  @override
  Future<void> revokeDeviceSession(String deviceId) async {
    try {
      await sb.rpc('remsg_revoke_device_session', params: {'p_device_id': deviceId});
    } catch (e) {
      debugPrint('remsg device revoke: $e');
    }
  }

  @override
  Future<List<DeviceSessionInfo>> deviceSessions() => _guard(() async => [
        for (final r in _rows(await sb.rpc('remsg_list_device_sessions')))
          DeviceSessionInfo(
            deviceId: r['device_id'].toString(),
            name: r['device_name']?.toString() ?? '',
            platform: r['platform']?.toString() ?? '',
            verified: r['verified'] == true,
            lastSeen: parseTs(r['last_seen_at']),
          )
      ]);

  @override
  Future<List<MsPack>> packs() async {
    if (_schema < 4) return const [];
    return _guard(() async {
      final v = await sb.rpc('remsg_list_public_packs');
      return [for (final e in (v as List? ?? const [])) MsPack.fromJson(Map<String, dynamic>.from(e as Map))];
    });
  }

  @override
  Future<MsPack> createPack(String kind, String title, String shortName, {bool isPublic = false}) => _guard(() async {
        final m = _okOrThrow(await sb.rpc('remsg_create_pack', params: {'p_kind': kind, 'p_title': title, 'p_short_name': shortName, 'p_is_public': isPublic}));
        return MsPack(id: m['id'].toString(), kind: m['kind']?.toString() ?? kind, title: m['title']?.toString() ?? title, shortName: m['short_name']?.toString() ?? shortName, creatorId: uid ?? '', isPublic: m['is_public'] == true);
      });

  @override
  Future<MsPackItem> addPackItem(String packId, String imageUrl, String emojiTag) => _guard(() async {
        final m = _okOrThrow(await sb.rpc('remsg_add_pack_item', params: {'p_pack_id': packId, 'p_image_url': imageUrl, 'p_emoji_tag': emojiTag}));
        return MsPackItem.fromJson(m, packId);
      });

  @override
  Future<void> setPackPublic(String packId, bool isPublic) => _guard(() async {
        _okOrThrow(await sb.rpc('remsg_set_pack_public', params: {'p_pack_id': packId, 'p_public': isPublic}));
      });

  @override
  Future<void> deletePack(String packId) => _guard(() async => sb.rpc('remsg_delete_pack', params: {'p_pack_id': packId}));

  @override
  Future<void> setStatusEmoji({String? url, String? text}) => _guard(() async {
        _okOrThrow(await sb.rpc('remsg_set_status_emoji', params: {'p_emoji_url': url, 'p_emoji_text': text}));
      });
}
