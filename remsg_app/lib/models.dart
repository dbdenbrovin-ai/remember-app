import 'dart:math';

String newId() {
  final r = Random.secure();
  final b = List<int>.generate(16, (_) => r.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  String h(int i) => b[i].toRadixString(16).padLeft(2, '0');
  final s = List.generate(16, h).join();
  return '${s.substring(0, 8)}-${s.substring(8, 12)}-${s.substring(12, 16)}-${s.substring(16, 20)}-${s.substring(20)}';
}

/// Публичный профиль аккаунта (таблица profiles в Supabase).
class Profile {
  final String id;
  final String nickname;
  final String displayName;
  final String avatarColor;
  final String? avatarUrl;
  final bool verified;
  const Profile({required this.id, required this.nickname, required this.displayName,
      this.avatarColor = '#3390EC', this.avatarUrl, this.verified = false});
  factory Profile.fromJson(Map<String, dynamic> j) => Profile(
        id: j['id'] as String,
        nickname: (j['nickname'] as String?) ?? '',
        displayName: (j['display_name'] as String?)?.isNotEmpty == true ? j['display_name'] as String : ((j['nickname'] as String?) ?? ''),
        avatarColor: (j['avatar_color'] as String?) ?? '#3390EC',
        avatarUrl: (j['avatar_url'] as String?)?.isNotEmpty == true ? j['avatar_url'] as String : null,
        verified: j['verified'] == true,
      );
}
