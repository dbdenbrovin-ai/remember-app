import 'package:material_ui/material_ui.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'list_screen.dart';

Future<bool> confirm(BuildContext context, String title, String body, String action) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
      content: Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Отмена')),
        FilledButton(
            style: FilledButton.styleFrom(backgroundColor: RC.danger),
            onPressed: () => Navigator.pop(c, true),
            child: Text(action)),
      ],
    ),
  );
  return r == true;
}

Widget sheetHandle(BuildContext context) => Center(
      child: Container(
        width: 42,
        height: 5,
        margin: const EdgeInsets.only(top: 10, bottom: 14),
        decoration: BoxDecoration(color: context.line, borderRadius: BorderRadius.circular(4)),
      ),
    );

Future<DateTime?> pickDate(BuildContext context, DateTime? initial) async {
  final now = today();
  final choice = await showModalBottomSheet<Object>(
    context: context,
    builder: (c) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        sheetHandle(c),
        _opt(c, Icons.today_rounded, 'Сегодня', humanDateShort(now), now),
        _opt(c, Icons.event_rounded, 'Завтра', humanDateShort(now.add(const Duration(days: 1))), now.add(const Duration(days: 1))),
        _opt(c, Icons.date_range_rounded, 'Через неделю', humanDateShort(now.add(const Duration(days: 7))), now.add(const Duration(days: 7))),
        _opt(c, Icons.calendar_month_rounded, 'Выбрать дату', '', 'pick'),
        if (initial != null) _opt(c, Icons.delete_outline_rounded, 'Убрать срок', '', 'clear', danger: true),
        const SizedBox(height: 8),
      ]),
    ),
  );
  if (choice == null) return initial;
  if (choice == 'clear') return null;
  if (choice is DateTime) return choice;
  if (!context.mounted) return initial;
  final d = await showDatePicker(
    context: context,
    initialDate: initial ?? now,
    firstDate: DateTime(now.year - 1),
    lastDate: DateTime(now.year + 5),
  );
  return d ?? initial;
}

Future<DateTime?> pickReminder(BuildContext context, DateTime? initial) async {
  final n = DateTime.now();
  final later = n.add(const Duration(hours: 3));
  final tomorrow = DateTime(n.year, n.month, n.day + 1, 9);
  final choice = await showModalBottomSheet<Object>(
    context: context,
    builder: (c) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        sheetHandle(c),
        _opt(c, Icons.schedule_rounded, 'Через 3 часа', _hm(later), DateTime(later.year, later.month, later.day, later.hour, 0)),
        _opt(c, Icons.wb_twilight_rounded, 'Завтра утром', '${humanDateShort(tomorrow)}, 09:00', tomorrow),
        _opt(c, Icons.edit_calendar_rounded, 'Выбрать дату и время', '', 'pick'),
        if (initial != null) _opt(c, Icons.notifications_off_outlined, 'Убрать напоминание', '', 'clear', danger: true),
        const SizedBox(height: 8),
      ]),
    ),
  );
  if (choice == null) return initial;
  if (choice == 'clear') return null;
  if (choice is DateTime) return choice;
  if (!context.mounted) return initial;
  final d = await showDatePicker(
      context: context, initialDate: initial ?? n, firstDate: today(), lastDate: DateTime(n.year + 5));
  if (d == null || !context.mounted) return initial;
  final t = await showTimePicker(
      context: context, initialTime: TimeOfDay.fromDateTime(initial ?? n.add(const Duration(hours: 1))));
  if (t == null) return initial;
  return DateTime(d.year, d.month, d.day, t.hour, t.minute);
}

String _hm(DateTime d) => '${d.hour.toString().padLeft(2, '0')}:00';
String humanDateShort(DateTime d) {
  const wd = ['пн', 'вт', 'ср', 'чт', 'пт', 'сб', 'вс'];
  return '${wd[d.weekday - 1]}, ${d.day}.${d.month.toString().padLeft(2, '0')}';
}

Widget _opt(BuildContext c, IconData i, String t, String trailing, Object value, {bool danger = false}) => ListTile(
      leading: Icon(i, color: danger ? RC.danger : RC.primary),
      title: Text(t, style: TextStyle(fontWeight: FontWeight.w700, color: danger ? RC.danger : c.ink)),
      trailing: Text(trailing, style: TextStyle(color: c.muted, fontWeight: FontWeight.w600)),
      onTap: () => Navigator.pop(c, value),
    );

Future<SortMode?> showSortSheet(BuildContext context, SortMode current) => showModalBottomSheet<SortMode>(
      context: context,
      builder: (c) {
        Widget o(SortMode m, IconData i, String t) => ListTile(
              leading: Icon(i, color: RC.primary),
              title: Text(t, style: const TextStyle(fontWeight: FontWeight.w700)),
              trailing: current == m ? const Icon(Icons.check_rounded, color: RC.primary) : null,
              onTap: () => Navigator.pop(c, m),
            );
        return SafeArea(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            sheetHandle(c),
            Text('Сортировка', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: c.ink)),
            const SizedBox(height: 6),
            o(SortMode.manual, Icons.swap_vert_rounded, 'По умолчанию'),
            o(SortMode.important, Icons.star_outline_rounded, 'По важности'),
            o(SortMode.due, Icons.event_rounded, 'По дате выполнения'),
            o(SortMode.alpha, Icons.sort_by_alpha_rounded, 'По алфавиту'),
            o(SortMode.created, Icons.history_rounded, 'По дате создания'),
            const SizedBox(height: 8),
          ]),
        );
      },
    );

// ------------------------------------------------------------ add task
Future<void> showAddTaskSheet(BuildContext context,
    {required String listId, bool important = false, bool myDay = false, DateTime? due}) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    builder: (c) => _AddTaskSheet(listId: listId, important: important, myDay: myDay, due: due),
  );
}

Future<void> showQuickAdd(BuildContext context) {
  final s = context.storeRead;
  final own = s.lists.where((l) => l.ownerId == s.uid).toList();
  final first = own.isNotEmpty ? own.first : s.lists.firstOrNull;
  if (first == null) return Future.value();
  return showAddTaskSheet(context, listId: first.id);
}

class _AddTaskSheet extends StatefulWidget {
  const _AddTaskSheet({required this.listId, required this.important, required this.myDay, this.due});
  final String listId;
  final bool important, myDay;
  final DateTime? due;
  @override
  State<_AddTaskSheet> createState() => _AddTaskSheetState();
}

class _AddTaskSheetState extends State<_AddTaskSheet> {
  final _c = TextEditingController();
  late String listId = widget.listId;
  late bool important = widget.important;
  late bool myDay = widget.myDay;
  late DateTime? due = widget.due;
  DateTime? reminder;

  Future<void> _save() async {
    if (_c.text.trim().isEmpty) return;
    final s = context.storeRead;
    await s.addTask(listId, _c.text, important: important, due: due, reminder: reminder, myDay: myDay);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final list = s.listById(listId);
    Widget pill(IconData i, String label, bool active, VoidCallback onTap) => Padding(
          padding: const EdgeInsets.only(right: 8),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: onTap,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: active ? RC.primary.withValues(alpha: 0.12) : Colors.transparent,
                border: Border.all(color: active ? RC.primary : context.line),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(i, size: 18, color: active ? RC.primary : context.muted),
                const SizedBox(width: 6),
                Text(label, style: TextStyle(fontWeight: FontWeight.w700, color: active ? RC.primary : context.muted)),
              ]),
            ),
          ),
        );
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            sheetHandle(context),
            Row(children: [
              Expanded(
                child: TextField(
                  controller: _c,
                  autofocus: true,
                  textCapitalization: TextCapitalization.sentences,
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                  decoration: const InputDecoration(hintText: 'Новая задача', filled: false,
                      border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none),
                  onSubmitted: (_) => _save(),
                ),
              ),
              ValueListenableBuilder(
                valueListenable: _c,
                builder: (_, v, __) => AnimatedScale(
                  scale: v.text.trim().isEmpty ? 0.8 : 1,
                  duration: const Duration(milliseconds: 200),
                  child: IconButton.filled(
                    style: IconButton.styleFrom(backgroundColor: v.text.trim().isEmpty ? context.line : RC.primary),
                    onPressed: _save,
                    icon: const Icon(Icons.arrow_upward_rounded, color: Colors.white),
                  ),
                ),
              ),
            ]),
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                pill(Icons.list_alt_rounded, '${list?.emoji ?? ''} ${list?.name ?? ''}'.trim(), false, () async {
                  final r = await showModalBottomSheet<String>(
                    context: context,
                    builder: (c) => SafeArea(
                      child: ListView(shrinkWrap: true, children: [
                        sheetHandle(c),
                        for (final l in s.lists)
                          ListTile(
                            leading: ListIcon(emoji: l.emoji, color: hexColor(l.color), size: 34),
                            title: Text(l.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                            trailing: l.id == listId ? const Icon(Icons.check_rounded, color: RC.primary) : null,
                            onTap: () => Navigator.pop(c, l.id),
                          ),
                      ]),
                    ),
                  );
                  if (r != null) setState(() => listId = r);
                }),
                pill(Icons.wb_sunny_outlined, 'Мой день', myDay, () => setState(() => myDay = !myDay)),
                pill(Icons.event_rounded, due == null ? 'Срок' : humanDate(due!), due != null, () async {
                  final d = await pickDate(context, due);
                  setState(() => due = d);
                }),
                pill(Icons.notifications_none_rounded, reminder == null ? 'Напомнить' : humanDateTime(reminder!), reminder != null,
                    () async {
                  final d = await pickReminder(context, reminder);
                  setState(() => reminder = d);
                }),
                pill(important ? Icons.star_rounded : Icons.star_outline_rounded, 'Избранное', important,
                    () => setState(() => important = !important)),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------ members
Future<void> showMembersSheet(BuildContext context, TodoList list) => showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (c) => _MembersSheet(list: list),
    );

class _MembersSheet extends StatelessWidget {
  const _MembersSheet({required this.list});
  final TodoList list;
  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final members = s.membersOf(list.id);
    final isOwner = list.ownerId == s.uid;
    final candidates = s.friends.where((f) => members.every((m) => m.profile.id != f.id)).toList();
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.6,
      maxChildSize: 0.92,
      builder: (c, sc) => ListView(controller: sc, padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
        sheetHandle(context),
        Text('Участники списка', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: context.ink)),
        const SizedBox(height: 4),
        Text('Все участники видят и редактируют задачи в реальном времени',
            style: TextStyle(color: context.muted, fontWeight: FontWeight.w600)),
        const SizedBox(height: 14),
        for (final m in members)
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 4),
            leading: Avatar(m.profile, size: 42),
            title: Text(m.profile.id == s.uid ? '${m.profile.displayName} (вы)' : m.profile.displayName,
                style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text('@${m.profile.nickname}${m.role == 'owner' ? ' · владелец' : ''}'),
            trailing: isOwner && m.role != 'owner'
                ? IconButton(
                    icon: const Icon(Icons.person_remove_outlined, color: RC.danger),
                    onPressed: () => s.removeMember(list, m.profile))
                : null,
          ),
        if (isOwner) ...[
          const SizedBox(height: 12),
          Text('Пригласить друзей', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: context.ink)),
          const SizedBox(height: 6),
          if (s.friends.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text('Сначала добавьте друзей во вкладке «Профиль → Мои друзья»',
                  style: TextStyle(color: context.muted)),
            )
          else if (candidates.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text('Все ваши друзья уже в этом списке 🎉', style: TextStyle(color: context.muted)),
            )
          else
            for (final f in candidates)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                leading: Avatar(f, size: 42),
                title: Text(f.displayName, style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text('@${f.nickname}'),
                trailing: FilledButton.tonal(onPressed: () => s.addMember(list, f), child: const Text('Добавить')),
              ),
        ] else ...[
          const SizedBox(height: 12),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(foregroundColor: RC.danger, minimumSize: const Size.fromHeight(48)),
            onPressed: () async {
              final ok = await confirm(context, 'Выйти из списка?', 'Список пропадёт у вас, но останется у других.', 'Выйти');
              if (ok && context.mounted) {
                Navigator.of(context)
                  ..pop()
                  ..pop();
                s.leaveList(list);
              }
            },
            icon: const Icon(Icons.logout_rounded),
            label: const Text('Выйти из списка'),
          ),
        ],
      ]),
    );
  }
}
