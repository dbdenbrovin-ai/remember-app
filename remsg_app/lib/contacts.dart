import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'models.dart';

/// Контакты аккаунта REMsg: собственный профиль и взаимные контакты (таблица friendships).
class ContactsStore extends ChangeNotifier {
  ContactsStore({SupabaseClient? client, this.demo = false}) : _client = client; // ignore: prefer_initializing_formals
  final SupabaseClient? _client;
  final bool demo;

  Profile? me;
  List<Profile> friends = [];
  bool loaded = false;

  SupabaseClient get _sb => _client ?? Supabase.instance.client;

  Future<void> load() async {
    if (demo) return;
    final uid = _sb.auth.currentUser?.id;
    if (uid == null) return;
    try {
      final res = await Future.wait<dynamic>([
        _sb.from('profiles').select().eq('id', uid).maybeSingle(),
        _sb.from('friendships').select('friend_id,profile:profiles!friendships_friend_id_fkey(*)').eq('user_id', uid),
      ]);
      final m = res[0] as Map<String, dynamic>?;
      me = m == null ? null : Profile.fromJson(m);
      friends = [
        for (final r in (res[1] as List))
          if ((r as Map)['profile'] is Map) Profile.fromJson(Map<String, dynamic>.from(r['profile'] as Map)),
      ];
      loaded = true;
      notifyListeners();
    } catch (e) {
      debugPrint('contacts load: $e');
    }
  }

  void clear() {
    me = null;
    friends = [];
    loaded = false;
    notifyListeners();
  }

  /// Демо-данные для тестов и скриншотов.
  void loadDemo() {
    me = const Profile(id: 'me', nickname: 'mih', displayName: 'Миша', avatarColor: '#3390EC', verified: true);
    friends = const [
      Profile(id: 'anya', nickname: 'anya', displayName: 'Аня', avatarColor: '#F06C9B', verified: true),
      Profile(id: 'dima', nickname: 'dima_k', displayName: 'Дима', avatarColor: '#3EBFA6'),
      Profile(id: 'katya', nickname: 'katya', displayName: 'Катя', avatarColor: '#9B6CF0'),
      Profile(id: 'mama', nickname: 'mama', displayName: 'Мама', avatarColor: '#F2B84B'),
    ];
    loaded = true;
    notifyListeners();
  }
}
