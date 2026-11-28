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

DateTime? _dt(dynamic v) => v == null ? null : DateTime.parse(v as String).toLocal();
String dateOnly(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
DateTime today() {
  final n = DateTime.now();
  return DateTime(n.year, n.month, n.day);
}

class Profile {
  final String id;
  final String nickname;
  final String displayName;
  final String avatarColor;
  final String? avatarEmoji;
  final String? avatarUrl;
  final bool verified;
  Profile({required this.id, required this.nickname, required this.displayName,
      this.avatarColor = '#5B6CF0', this.avatarEmoji, this.avatarUrl, this.verified = false});
  factory Profile.fromJson(Map<String, dynamic> j) => Profile(
        id: j['id'],
        nickname: j['nickname'] ?? '',
        displayName: (j['display_name'] as String?)?.isNotEmpty == true ? j['display_name'] : (j['nickname'] ?? ''),
        avatarColor: j['avatar_color'] ?? '#5B6CF0',
        avatarEmoji: j['avatar_emoji'],
        avatarUrl: (j['avatar_url'] as String?)?.isNotEmpty == true ? j['avatar_url'] : null,
        verified: j['verified'] == true,
      );
  String get initials {
    final p = displayName.trim().split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
    if (p.isEmpty) return '?';
    if (p.length == 1) return p[0].characters1.toUpperCase();
    return (p[0].characters1 + p[1].characters1).toUpperCase();
  }
}

extension _FirstChar on String {
  String get characters1 => isEmpty ? '' : String.fromCharCodes(runes.take(1));
}

class Member {
  final String listId;
  final String role;
  final DateTime addedAt;
  final Profile profile;
  Member({required this.listId, required this.role, required this.addedAt, required this.profile});
  factory Member.fromJson(Map<String, dynamic> j) => Member(
        listId: j['list_id'],
        role: j['role'] ?? 'member',
        addedAt: _dt(j['added_at']) ?? DateTime.now(),
        profile: Profile.fromJson(j['profile']),
      );
}

class TodoList {
  final String id;
  final String ownerId;
  String name;
  String? emoji;
  String color;
  String theme; // soft | bold
  bool isShared;
  double position;
  final DateTime createdAt;
  TodoList({required this.id, required this.ownerId, required this.name, this.emoji,
      this.color = '#5B6CF0', this.theme = 'soft', this.isShared = false, double? position, DateTime? createdAt})
      : position = position ?? DateTime.now().millisecondsSinceEpoch / 1000,
        createdAt = createdAt ?? DateTime.now();
  factory TodoList.fromJson(Map<String, dynamic> j) => TodoList(
        id: j['id'],
        ownerId: j['owner_id'],
        name: j['name'],
        emoji: j['emoji'],
        color: j['color'] ?? '#5B6CF0',
        theme: j['theme'] ?? 'soft',
        isShared: j['is_shared'] ?? false,
        position: (j['position'] as num?)?.toDouble(),
        createdAt: _dt(j['created_at']),
      );
  Map<String, dynamic> toInsert() => {
        'id': id, 'owner_id': ownerId, 'name': name, 'emoji': emoji, 'color': color,
        'theme': theme, 'is_shared': isShared, 'position': position,
      };
}

class Task {
  final String id;
  String listId;
  final String? createdBy;
  String title;
  String notes;
  bool done;
  DateTime? doneAt;
  bool important;
  DateTime? dueDate;
  DateTime? reminderAt;
  DateTime? myDay;
  String? assignedTo;
  double position;
  final DateTime createdAt;
  DateTime updatedAt;
  Task({required this.id, required this.listId, this.createdBy, required this.title, this.notes = '',
      this.done = false, this.doneAt, this.important = false, this.dueDate, this.reminderAt, this.myDay,
      this.assignedTo, double? position, DateTime? createdAt, DateTime? updatedAt})
      : position = position ?? DateTime.now().millisecondsSinceEpoch / 1000,
        createdAt = createdAt ?? DateTime.now(),
        updatedAt = updatedAt ?? DateTime.now();
  factory Task.fromJson(Map<String, dynamic> j) => Task(
        id: j['id'],
        listId: j['list_id'],
        createdBy: j['created_by'],
        title: j['title'],
        notes: j['notes'] ?? '',
        done: j['done'] ?? false,
        doneAt: _dt(j['done_at']),
        important: j['important'] ?? false,
        dueDate: j['due_date'] == null ? null : DateTime.parse(j['due_date']),
        reminderAt: _dt(j['reminder_at']),
        myDay: j['my_day'] == null ? null : DateTime.parse(j['my_day']),
        assignedTo: j['assigned_to'],
        position: (j['position'] as num?)?.toDouble(),
        createdAt: _dt(j['created_at']),
        updatedAt: _dt(j['updated_at']),
      );
  Map<String, dynamic> toInsert() => {
        'id': id, 'list_id': listId, 'title': title, 'notes': notes, 'done': done,
        'important': important,
        'due_date': dueDate == null ? null : dateOnly(dueDate!),
        'reminder_at': reminderAt?.toUtc().toIso8601String(),
        'my_day': myDay == null ? null : dateOnly(myDay!),
        'assigned_to': assignedTo, 'position': position,
      };
  /// Полная строка для локальной БД/вставки (updated_at/created_at ставит ядро синхронизации)
  Map<String, dynamic> toRow() => {
        ...toInsert(),
        'created_by': createdBy,
        'done_at': doneAt?.toUtc().toIso8601String(),
      };
  bool get inMyDay => myDay != null && dateOnly(myDay!) == dateOnly(DateTime.now());
  bool get overdue => !done && dueDate != null && dueDate!.isBefore(today());
}

class TaskStep {
  final String id;
  final String taskId;
  final String? listId;
  String title;
  bool done;
  double position;
  TaskStep({required this.id, required this.taskId, this.listId, required this.title, this.done = false, double? position})
      : position = position ?? DateTime.now().millisecondsSinceEpoch / 1000;
  factory TaskStep.fromJson(Map<String, dynamic> j) => TaskStep(
      id: j['id'], taskId: j['task_id'], listId: j['list_id'], title: j['title'], done: j['done'] ?? false,
      position: (j['position'] as num?)?.toDouble());
  Map<String, dynamic> toRow() =>
      {'id': id, 'task_id': taskId, 'list_id': listId, 'title': title, 'done': done, 'position': position};
}

class FriendRequest {
  final String id;
  final Profile from;
  final Profile to;
  final DateTime createdAt;
  FriendRequest({required this.id, required this.from, required this.to, required this.createdAt});
  factory FriendRequest.fromJson(Map<String, dynamic> j) => FriendRequest(
      id: j['id'], from: Profile.fromJson(j['from']), to: Profile.fromJson(j['to']),
      createdAt: _dt(j['created_at']) ?? DateTime.now());
}

/// Умные списки (как в Microsoft To Do)
enum SmartList { myDay, important, planned, all, completed, assigned }
