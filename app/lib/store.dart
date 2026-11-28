import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'models.dart';
import 'notifications.dart';

/// Всё состояние приложения + синхронизация с Supabase (Realtime).
class AppStore extends ChangeNotifier {
  AppStore({this.demo = false});
  final bool demo;

  SupabaseClient get sb => Supabase.instance.client;

  String? _demoUid;
  String? get uid => demo ? _demoUid : sb.auth.currentUser?.id;
  String get email => demo ? _demoEmail : (sb.auth.currentUser?.email ?? '');
  String _demoEmail = '';

  Profile? me;
  List<TodoList> lists = [];
  Map<String, List<Member>> members = {};
  List<Task> tasks = [];
  List<TaskStep> steps = [];
  List<Profile> friends = [];
  List<FriendRequest> incoming = [];
  List<FriendRequest> outgoing = [];
  bool loaded = false;

  final _messages = StreamController<String>.broadcast();
  Stream<String> get messages => _messages.stream;

  RealtimeChannel? _channel;
  Timer? _debounce;
  bool _refreshing = false;
  bool _again = false;

  // ---------------------------------------------------------------- life
  Future<void> start() async {
    if (demo) return;
    await refresh();
    _subscribe();
  }

  Future<void> stop() async {
    _debounce?.cancel();
    if (_channel != null) await sb.removeChannel(_channel!);
    _channel = null;
    me = null;
    lists = [];
    members = {};
    tasks = [];
    steps = [];
    friends = [];
    incoming = [];
    outgoing = [];
    loaded = false;
    notifyListeners();
  }

  void _subscribe() {
    _channel?.unsubscribe();
    final ch = sb.channel('remember-sync-${uid ?? ''}');
    for (final t in ['tasks', 'task_steps', 'lists', 'list_members', 'friend_requests', 'friendships', 'profiles']) {
      ch.onPostgresChanges(event: PostgresChangeEvent.all, schema: 'public', table: t, callback: (_) => _schedule());
    }
    ch.subscribe((status, err) {
      if (status == RealtimeSubscribeStatus.subscribed) _schedule();
    });
    _channel = ch;
  }

  void _schedule() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), refresh);
  }

  Future<void> refresh() async {
    if (demo || uid == null) return;
    if (_refreshing) {
      _again = true;
      return;
    }
    _refreshing = true;
    try {
      final id = uid!;
      final res = await Future.wait([
        sb.from('profiles').select().eq('id', id).maybeSingle(),
        sb.from('lists').select().order('position'),
        sb.from('list_members').select('list_id,user_id,role,added_at,profile:profiles(*)'),
        sb.from('tasks').select().order('position'),
        sb.from('task_steps').select().order('position'),
        sb.from('friendships').select('friend_id,profile:profiles!friendships_friend_id_fkey(*)').eq('user_id', id),
        sb.from('friend_requests')
            .select('*,from:profiles!friend_requests_from_id_fkey(*),to:profiles!friend_requests_to_id_fkey(*)')
            .eq('status', 'pending')
            .order('created_at', ascending: false),
      ]);
      me = res[0] == null ? null : Profile.fromJson(res[0] as Map<String, dynamic>);
      lists = (res[1] as List).map((e) => TodoList.fromJson(e)).toList();
      final mem = <String, List<Member>>{};
      for (final e in res[2] as List) {
        final m = Member.fromJson(e);
        (mem[m.listId] ??= []).add(m);
      }
      for (final l in mem.values) {
        l.sort((a, b) => a.role == 'owner' ? -1 : (b.role == 'owner' ? 1 : a.addedAt.compareTo(b.addedAt)));
      }
      members = mem;
      tasks = (res[3] as List).map((e) => Task.fromJson(e)).toList();
      steps = (res[4] as List).map((e) => TaskStep.fromJson(e)).toList();
      friends = (res[5] as List).map((e) => Profile.fromJson(e['profile'])).toList()
        ..sort((a, b) => a.displayName.toLowerCase().compareTo(b.displayName.toLowerCase()));
      final reqs = (res[6] as List).map((e) => FriendRequest.fromJson(e)).toList();
      incoming = reqs.where((r) => r.to.id == id).toList();
      outgoing = reqs.where((r) => r.from.id == id).toList();
      if (!loaded && lists.where((l) => l.ownerId == id).isEmpty) {
        loaded = true;
        await createList(name: 'Задачи', emoji: '✅', color: '#5B6CF0', silent: true);
      }
      loaded = true;
      notifyListeners();
      Reminders.instance.sync(tasks.where((t) => t.assignedTo == null || t.assignedTo == id).toList(), lists);
    } catch (e) {
      debugPrint('refresh error: $e');
      _messages.add('Нет связи с сервером. Проверьте интернет.');
    } finally {
      _refreshing = false;
      if (_again) {
        _again = false;
        _schedule();
      }
    }
  }

  Future<T?> _guard<T>(Future<T> Function() f, {String? fail}) async {
    if (demo) return null;
    try {
      return await f();
    } on PostgrestException catch (e) {
      _messages.add(fail ?? humanError(e.message));
      _schedule();
    } catch (e) {
      _messages.add(fail ?? humanError(e.toString()));
      _schedule();
    }
    return null;
  }

  static String humanError(String m) {
    if (m.contains('user_not_found')) return 'Пользователь с таким ником не найден';
    if (m.contains('cannot_add_self')) return 'Нельзя добавить себя в друзья 🙂';
    if (m.contains('not_friends')) return 'Пригласить можно только друга';
    if (m.contains('forbidden')) return 'Недостаточно прав';
    if (m.contains('owner_cannot_leave')) return 'Владелец не может выйти из своего списка — удалите его';
    if (m.contains('assignee_not_member')) return 'Назначить можно только участника списка';
    if (m.contains('duplicate key') && m.contains('nickname')) return 'Этот ник уже занят';
    if (m.contains('nickname_check')) return 'Ник: 3–24 символа, латиница, цифры, _ и .';
    if (m.contains('SocketException') || m.contains('Failed host lookup')) return 'Нет интернета';
    return 'Ошибка: $m';
  }

  // ---------------------------------------------------------------- helpers
  TodoList? listById(String id) => lists.where((l) => l.id == id).firstOrNull;
  Task? taskById(String id) => tasks.where((t) => t.id == id).firstOrNull;
  List<Member> membersOf(String listId) => members[listId] ?? const [];
  Profile? profileById(String? id) {
    if (id == null) return null;
    if (me?.id == id) return me;
    for (final l in members.values) {
      for (final m in l) {
        if (m.profile.id == id) return m.profile;
      }
    }
    return friends.where((f) => f.id == id).firstOrNull;
  }

  List<TodoList> get personalLists => lists.where((l) => !isShared(l)).toList();
  List<TodoList> get sharedLists => lists.where(isShared).toList();
  bool isShared(TodoList l) => l.isShared || membersOf(l.id).length > 1;

  List<Task> tasksOf(String listId) => tasks.where((t) => t.listId == listId).toList();
  int openCount(String listId) => tasks.where((t) => t.listId == listId && !t.done).length;
  List<TaskStep> stepsOf(String taskId) => steps.where((s) => s.taskId == taskId).toList()
    ..sort((a, b) => a.position.compareTo(b.position));

  List<Task> smart(SmartList s) {
    switch (s) {
      case SmartList.myDay:
        return tasks.where((t) => t.inMyDay).toList();
      case SmartList.important:
        return tasks.where((t) => t.important && !t.done).toList();
      case SmartList.planned:
        return tasks.where((t) => t.dueDate != null && !t.done).toList()
          ..sort((a, b) => a.dueDate!.compareTo(b.dueDate!));
      case SmartList.all:
        return tasks.where((t) => !t.done).toList();
      case SmartList.completed:
        return tasks.where((t) => t.done).toList()
          ..sort((a, b) => (b.doneAt ?? b.updatedAt).compareTo(a.doneAt ?? a.updatedAt));
      case SmartList.assigned:
        return tasks.where((t) => t.assignedTo == uid && !t.done).toList();
    }
  }

  int smartCount(SmartList s) => s == SmartList.completed
      ? smart(s).length
      : smart(s).where((t) => !t.done).length;

  // ---------------------------------------------------------------- lists
  Future<TodoList?> createList({required String name, String? emoji, String color = '#5B6CF0',
      bool shared = false, List<String> invite = const [], bool silent = false}) async {
    final l = TodoList(id: newId(), ownerId: uid!, name: name, emoji: emoji, color: color,
        isShared: shared || invite.isNotEmpty);
    lists.add(l);
    if (me != null) {
      members[l.id] = [Member(listId: l.id, role: 'owner', addedAt: DateTime.now(), profile: me!)];
    }
    notifyListeners();
    final ok = await _guard(() async {
      await sb.from('lists').insert(l.toInsert());
      for (final f in invite) {
        await sb.rpc('add_list_member', params: {'p_list': l.id, 'p_user': f});
      }
      return true;
    });
    if (ok == true && !silent) _schedule();
    return l;
  }

  Future<void> updateList(TodoList l, {String? name, String? emoji, String? color, String? theme, bool? shared}) async {
    if (name != null) l.name = name;
    if (emoji != null) l.emoji = emoji;
    if (color != null) l.color = color;
    if (theme != null) l.theme = theme;
    if (shared != null) l.isShared = shared;
    notifyListeners();
    await _guard(() => sb.from('lists').update({
          'name': l.name, 'emoji': l.emoji, 'color': l.color, 'theme': l.theme, 'is_shared': l.isShared,
        }).eq('id', l.id));
  }

  Future<void> deleteList(TodoList l) async {
    lists.remove(l);
    tasks.removeWhere((t) => t.listId == l.id);
    notifyListeners();
    await _guard(() => sb.from('lists').delete().eq('id', l.id));
  }

  Future<void> leaveList(TodoList l) async {
    lists.remove(l);
    tasks.removeWhere((t) => t.listId == l.id);
    notifyListeners();
    await _guard(() => sb.rpc('remove_list_member', params: {'p_list': l.id, 'p_user': uid}));
  }

  Future<void> addMember(TodoList l, Profile p) async {
    final list = members[l.id] ??= [];
    if (list.every((m) => m.profile.id != p.id)) {
      list.add(Member(listId: l.id, role: 'member', addedAt: DateTime.now(), profile: p));
    }
    l.isShared = true;
    notifyListeners();
    await _guard(() => sb.rpc('add_list_member', params: {'p_list': l.id, 'p_user': p.id}));
  }

  Future<void> removeMember(TodoList l, Profile p) async {
    members[l.id]?.removeWhere((m) => m.profile.id == p.id);
    notifyListeners();
    await _guard(() => sb.rpc('remove_list_member', params: {'p_list': l.id, 'p_user': p.id}));
  }

  // ---------------------------------------------------------------- tasks
  Future<Task> addTask(String listId, String title,
      {bool important = false, DateTime? due, DateTime? reminder, bool myDay = false}) async {
    final t = Task(id: newId(), listId: listId, createdBy: uid, title: title.trim(), important: important,
        dueDate: due, reminderAt: reminder, myDay: myDay ? today() : null);
    tasks.add(t);
    notifyListeners();
    await _guard(() => sb.from('tasks').insert(t.toInsert()));
    _syncReminders();
    return t;
  }

  Future<void> updateTask(Task t, Map<String, dynamic> patch) async {
    t.updatedAt = DateTime.now();
    notifyListeners();
    await _guard(() => sb.from('tasks').update(patch).eq('id', t.id));
    if (patch.containsKey('reminder_at') || patch.containsKey('done')) _syncReminders();
  }

  Future<void> toggleDone(Task t) {
    t.done = !t.done;
    t.doneAt = t.done ? DateTime.now() : null;
    return updateTask(t, {'done': t.done, 'done_at': t.doneAt?.toUtc().toIso8601String()});
  }

  Future<void> toggleImportant(Task t) {
    t.important = !t.important;
    return updateTask(t, {'important': t.important});
  }

  Future<void> setMyDay(Task t, bool v) {
    t.myDay = v ? today() : null;
    return updateTask(t, {'my_day': v ? dateOnly(today()) : null});
  }

  Future<void> setDue(Task t, DateTime? d) {
    t.dueDate = d;
    return updateTask(t, {'due_date': d == null ? null : dateOnly(d)});
  }

  Future<void> setReminder(Task t, DateTime? d) {
    t.reminderAt = d;
    return updateTask(t, {'reminder_at': d?.toUtc().toIso8601String()});
  }

  Future<void> assign(Task t, String? userId) {
    t.assignedTo = userId;
    return updateTask(t, {'assigned_to': userId});
  }

  Future<void> rename(Task t, String title) {
    t.title = title;
    return updateTask(t, {'title': title});
  }

  Future<void> setNotes(Task t, String notes) {
    t.notes = notes;
    return updateTask(t, {'notes': notes});
  }

  Future<void> deleteTask(Task t) async {
    tasks.remove(t);
    steps.removeWhere((s) => s.taskId == t.id);
    notifyListeners();
    await _guard(() => sb.from('tasks').delete().eq('id', t.id));
    _syncReminders();
  }

  Future<void> restoreTask(Task t) async {
    tasks.add(t);
    notifyListeners();
    await _guard(() => sb.from('tasks').insert(t.toInsert()));
  }

  // ---------------------------------------------------------------- steps
  Future<void> addStep(Task t, String title) async {
    final s = TaskStep(id: newId(), taskId: t.id, title: title.trim());
    steps.add(s);
    notifyListeners();
    await _guard(() => sb.from('task_steps').insert({
          'id': s.id, 'task_id': t.id, 'list_id': t.listId, 'title': s.title, 'position': s.position,
        }));
  }

  Future<void> toggleStep(TaskStep s) async {
    s.done = !s.done;
    notifyListeners();
    await _guard(() => sb.from('task_steps').update({'done': s.done}).eq('id', s.id));
  }

  Future<void> deleteStep(TaskStep s) async {
    steps.remove(s);
    notifyListeners();
    await _guard(() => sb.from('task_steps').delete().eq('id', s.id));
  }

  // ---------------------------------------------------------------- friends
  /// Возвращает текст результата для пользователя
  Future<String> sendFriendRequest(String nickname) async {
    final nick = nickname.trim().replaceFirst('@', '');
    if (nick.isEmpty) return 'Введите никнейм';
    if (demo) return 'Заявка отправлена @$nick';
    try {
      final r = await sb.rpc('send_friend_request', params: {'p_nickname': nick});
      _schedule();
      switch (r as String) {
        case 'sent':
          return 'Заявка отправлена @$nick ✉️';
        case 'accepted':
          return 'Вы теперь друзья с @$nick 🎉';
        case 'already_friends':
          return 'Вы уже друзья с @$nick';
        case 'already_sent':
          return 'Заявка уже отправлена, ждём ответа';
      }
      return r;
    } on PostgrestException catch (e) {
      return humanError(e.message);
    } catch (e) {
      return humanError(e.toString());
    }
  }

  Future<void> respond(FriendRequest r, bool accept) async {
    incoming.remove(r);
    if (accept) friends.add(r.from);
    notifyListeners();
    await _guard(() => sb.rpc('respond_friend_request', params: {'p_request': r.id, 'p_accept': accept}));
    _schedule();
  }

  Future<void> cancelRequest(FriendRequest r) async {
    outgoing.remove(r);
    notifyListeners();
    await _guard(() => sb.rpc('cancel_friend_request', params: {'p_request': r.id}));
  }

  Future<void> removeFriend(Profile p) async {
    friends.removeWhere((f) => f.id == p.id);
    notifyListeners();
    await _guard(() => sb.rpc('remove_friend', params: {'p_friend': p.id}));
  }

  // ---------------------------------------------------------------- profile
  Future<String?> updateProfile({String? displayName, String? nickname, String? color, String? emoji}) async {
    final patch = <String, dynamic>{};
    if (displayName != null) patch['display_name'] = displayName;
    if (nickname != null) patch['nickname'] = nickname;
    if (color != null) patch['avatar_color'] = color;
    if (emoji != null) patch['avatar_emoji'] = emoji.isEmpty ? null : emoji;
    if (demo || me == null) return null;
    try {
      await sb.from('profiles').update(patch).eq('id', uid!);
      await refresh();
      return null;
    } on PostgrestException catch (e) {
      return humanError(e.message);
    }
  }

  /// Загрузить фото-аватар (JPEG, уже обрезанный до квадрата 512px)
  Future<String?> uploadAvatar(Uint8List jpeg) async {
    if (demo || uid == null) return null;
    try {
      final path = '$uid/avatar.jpg';
      await sb.storage.from('avatars').uploadBinary(path, jpeg,
          fileOptions: const FileOptions(upsert: true, contentType: 'image/jpeg', cacheControl: '3600'));
      final url = '${sb.storage.from('avatars').getPublicUrl(path)}?v=${DateTime.now().millisecondsSinceEpoch}';
      await sb.from('profiles').update({'avatar_url': url}).eq('id', uid!);
      await refresh();
      return null;
    } on StorageException catch (e) {
      return e.message.contains('Bucket not found')
          ? 'Хранилище аватарок не настроено — выполните обновлённый SQL в Supabase'
          : 'Не удалось загрузить фото: ${e.message}';
    } on PostgrestException catch (e) {
      return humanError(e.message);
    } catch (e) {
      return humanError(e.toString());
    }
  }

  Future<String?> removeAvatar() async {
    if (demo || uid == null) return null;
    try {
      await sb.from('profiles').update({'avatar_url': null}).eq('id', uid!);
      try {
        await sb.storage.from('avatars').remove(['$uid/avatar.jpg']);
      } catch (_) {}
      await refresh();
      return null;
    } on PostgrestException catch (e) {
      return humanError(e.message);
    }
  }

  /// Поиск людей по нику (для добавления в друзья)
  Future<List<Profile>> searchPeople(String q) async {
    final nick = q.trim().replaceFirst('@', '');
    if (nick.length < 2) return [];
    if (demo) {
      return [...friends, ...incoming.map((r) => r.from)]
          .where((p) => p.nickname.toLowerCase().startsWith(nick.toLowerCase()))
          .toList();
    }
    try {
      final esc = nick.replaceAll(r'\', r'\\').replaceAll('%', r'\%').replaceAll('_', r'\_');
      final rows = await sb.from('profiles').select().ilike('nickname', '$esc%').neq('id', uid!).order('nickname').limit(12);
      return (rows as List).map((e) => Profile.fromJson(e)).toList();
    } catch (_) {
      return [];
    }
  }

  void _syncReminders() {
    if (demo) return;
    Reminders.instance.sync(tasks.where((t) => t.assignedTo == null || t.assignedTo == uid).toList(), lists);
  }

  // ---------------------------------------------------------------- demo
  /// Демо-данные (для скриншотов/офлайн-превью)
  void loadDemo() {
    _demoUid = 'me';
    _demoEmail = 'mih@remember.app';
    me = Profile(id: 'me', nickname: 'mih', displayName: 'Миша', avatarColor: '#5B6CF0', avatarEmoji: '🦊', verified: true);
    final anya = Profile(id: 'anya', nickname: 'anya', displayName: 'Аня', avatarColor: '#F06C9B',
        avatarUrl: const String.fromEnvironment('DEMO_AVATAR').isEmpty ? null : 'file:${const String.fromEnvironment('DEMO_AVATAR')}');
    final mama = Profile(id: 'mama', nickname: 'mama', displayName: 'Мама', avatarColor: '#F2B84B');
    final dima = Profile(id: 'dima', nickname: 'dima_k', displayName: 'Дима', avatarColor: '#3EBFA6');
    final katya = Profile(id: 'katya', nickname: 'katya', displayName: 'Катя', avatarColor: '#9B6CF0');
    friends = [anya, dima, katya, mama];
    TodoList L(String id, String n, String e, String c, {bool sh = false}) =>
        TodoList(id: id, ownerId: 'me', name: n, emoji: e, color: c, isShared: sh);
    lists = [
      L('l1', 'Задачи', '✅', '#5B6CF0'),
      L('l2', 'Покупки', '🛒', '#3EBFA6', sh: true),
      L('l3', 'Дом', '🏡', '#F28C6C'),
      L('l4', 'Работа', '💼', '#4BA8F2'),
      L('l5', 'Спорт', '🏃', '#7BC86C'),
      L('l6', 'Семейные дела', '👨‍👩‍👧', '#F06C9B', sh: true),
      L('l7', 'Путешествие', '✈️', '#9B6CF0', sh: true),
    ];
    final now = DateTime.now();
    Member M(String l, Profile p, [String r = 'member']) => Member(listId: l, role: r, addedAt: now, profile: p);
    members = {
      for (final l in lists) l.id: [M(l.id, me!, 'owner')],
    };
    members['l2']!.add(M('l2', anya));
    members['l6']!.addAll([M('l6', mama), M('l6', anya), M('l6', dima)]);
    members['l7']!.addAll([M('l7', katya), M('l7', dima)]);
    var i = 0;
    Task T(String l, String title, {bool done = false, bool imp = false, int? due, bool day = false, String? who, String notes = ''}) =>
        Task(id: 't${i++}', listId: l, title: title, done: done, important: imp, notes: notes,
            dueDate: due == null ? null : today().add(Duration(days: due)), myDay: day ? today() : null,
            assignedTo: who, position: (i).toDouble(), createdBy: 'me');
    tasks = [
      T('l1', 'Позвонить в банк', imp: true, day: true, due: 0),
      T('l1', 'Записаться к стоматологу', due: 2),
      T('l1', 'Оплатить интернет', imp: true, due: 1, day: true),
      T('l1', 'Сдать проект по физике', due: 4),
      T('l1', 'Прочитать 20 страниц книги', day: true),
      T('l1', 'Разобрать фото с телефона'),
      T('l1', 'Подготовить презентацию', due: 6),
      T('l1', 'Купить подарок Ане', done: true),
      T('l2', 'Молоко', who: 'anya'),
      T('l2', 'Хлеб'),
      T('l2', 'Яйца', imp: true),
      T('l2', 'Авокадо', who: 'me'),
      T('l2', 'Сыр'),
      T('l2', 'Кофе в зёрнах', done: true),
      T('l2', 'Бананы', done: true),
      T('l2', 'Йогурт'),
      T('l3', 'Полить цветы', day: true),
      T('l3', 'Заменить лампочку', done: true),
      T('l4', 'Созвон с командой в 15:00', imp: true, due: 0, day: true),
      T('l4', 'Отправить отчёт', due: 1),
      T('l4', 'Обновить резюме'),
      T('l4', 'Ответить на письма'),
      T('l5', 'Пробежка 5 км', due: 1),
      T('l6', 'Забрать посылку', who: 'me', due: 2),
      T('l6', 'Ужин у бабушки в воскресенье', due: 3),
      T('l7', 'Купить билеты в Казань', imp: true, due: 5),
      T('l7', 'Забронировать отель', who: 'katya'),
    ];
    steps = [
      TaskStep(id: 's1', taskId: 't0', title: 'Найти номер договора', done: true),
      TaskStep(id: 's2', taskId: 't0', title: 'Уточнить про кэшбэк'),
    ];
    tasks[0].notes = 'Спросить про лимит по карте и закрыть старый счёт.';
    tasks[0].reminderAt = DateTime(now.year, now.month, now.day, 18, 0);
    incoming = [
      FriendRequest(id: 'r1', from: Profile(id: 'lena', nickname: 'lena_v', displayName: 'Лена', avatarColor: '#E86C6C'),
          to: me!, createdAt: now.subtract(const Duration(minutes: 12))),
      FriendRequest(id: 'r2', from: Profile(id: 'oleg', nickname: 'oleg', displayName: 'Олег', avatarColor: '#4BA8F2'),
          to: me!, createdAt: now.subtract(const Duration(hours: 3))),
    ];
    outgoing = [];
    loaded = true;
    notifyListeners();
  }

  @override
  void dispose() {
    _messages.close();
    super.dispose();
  }
}
