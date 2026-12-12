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
  const PublicChat({required this.id, required this.kind, required this.title, this.description = '', this.username, this.avatarUrl, this.avatarColor = '#3390EC', this.members = 0, this.isVerified = false});
  final String id, title, description, avatarColor;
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
  Future<String> uploadMedia(String path, Uint8List bytes);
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
}

class SupabaseBackend implements MsBackend {
  SupabaseBackend(this.sb);
  final SupabaseClient sb;
  RealtimeChannel? _rt;
  final Map<String, RealtimeChannel> _typing = {};

  @override
  String? get uid => sb.auth.currentUser?.id;

  static List<Map<String, dynamic>> _rows(dynamic v) => [for (final e in (v as List)) Map<String, dynamic>.from(e as Map)];

  Never _wrap(Object e) {
    if (e is PostgrestException) {
      final m = e.message;
      for (final code in ['privacy_restricted', 'forbidden', 'user_not_found', 'not_public', 'title_required']) {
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
      return (v as num) >= 2;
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

  static const _msgCols =
      'id,conversation_id,sender_id,body,kind,media_url,media_meta,reply_to_id,thread_root_id,client_id,created_at,edited_at,deleted_at,views,comments_count';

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
  Future<String> uploadMedia(String path, Uint8List bytes) => _guard(() async {
        await sb.storage.from('remsg-media').uploadBinary(path, bytes,
            fileOptions: const FileOptions(upsert: true, contentType: 'image/jpeg', cacheControl: '31536000'));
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
}
