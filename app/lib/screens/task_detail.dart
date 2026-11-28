import 'package:material_ui/material_ui.dart';
import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'sheets.dart';

class TaskDetailScreen extends StatefulWidget {
  const TaskDetailScreen({super.key, required this.taskId});
  final String taskId;
  @override
  State<TaskDetailScreen> createState() => _TaskDetailScreenState();
}

class _TaskDetailScreenState extends State<TaskDetailScreen> {
  final _title = TextEditingController();
  final _notes = TextEditingController();
  final _step = TextEditingController();
  final _titleFocus = FocusNode();
  final _notesFocus = FocusNode();
  bool _init = false;
  AppStore? _store;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _store = context.storeRead;
  }

  @override
  void dispose() {
    _saveText();
    _title.dispose();
    _notes.dispose();
    _step.dispose();
    _titleFocus.dispose();
    _notesFocus.dispose();
    super.dispose();
  }

  void _saveText() {
    final s = _store;
    if (s == null) return;
    final t = s.taskById(widget.taskId);
    if (t == null) return;
    final title = _title.text.trim();
    if (title.isNotEmpty && title != t.title) s.rename(t, title);
    if (_notes.text != t.notes) s.setNotes(t, _notes.text);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final t = s.taskById(widget.taskId);
    if (t == null) {
      return Scaffold(body: GradientScaffoldBody(child: Center(child: Text('Задача удалена', style: TextStyle(color: context.muted)))));
    }
    if (!_init) {
      _title.text = t.title;
      _notes.text = t.notes;
      _init = true;
    } else {
      // синхронизация с изменениями от других участников
      if (!_titleFocus.hasFocus && _title.text != t.title) _title.text = t.title;
      if (!_notesFocus.hasFocus && _notes.text != t.notes) _notes.text = t.notes;
    }
    final list = s.listById(t.listId);
    final color = hexColor(list?.color ?? '#5B6CF0');
    final steps = s.stepsOf(t.id);
    final members = s.membersOf(t.listId);
    final assignee = s.profileById(t.assignedTo);
    final creator = s.profileById(t.createdBy);

    Widget row(IconData icon, String text, {bool active = false, VoidCallback? onTap, VoidCallback? onClear, Widget? lead, Color? c}) =>
        InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(children: [
              lead ?? Icon(icon, color: active ? (c ?? RC.primary) : context.muted),
              const SizedBox(width: 14),
              Expanded(
                  child: Text(text,
                      style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: active ? (c ?? RC.primary) : context.ink))),
              if (onClear != null)
                InkWell(onTap: onClear, child: Icon(Icons.close_rounded, size: 20, color: context.muted)),
            ]),
          ),
        );

    return Scaffold(
      body: GradientScaffoldBody(
        gradient: Bg.forList(context, color),
        child: SafeArea(
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 4, 6, 0),
              child: Row(children: [
                IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.arrow_back_rounded)),
                Expanded(
                  child: Text('${list?.emoji ?? ''} ${list?.name ?? ''}'.trim(),
                      style: TextStyle(fontWeight: FontWeight.w800, color: context.muted, fontSize: 15)),
                ),
                IconButton(
                  onPressed: () async {
                    final ok = await confirm(context, 'Удалить задачу?', '«${t.title}» будет удалена без возможности восстановления.', 'Удалить');
                    if (ok && context.mounted) {
                      Navigator.pop(context);
                      s.deleteTask(t);
                    }
                  },
                  icon: const Icon(Icons.delete_outline_rounded),
                ),
              ]),
            ),
            Expanded(
              child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 30), children: [
                SoftCard(
                  padding: const EdgeInsets.fromLTRB(6, 6, 6, 6),
                  child: Column(children: [
                    Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Padding(padding: const EdgeInsets.only(top: 6),
                          child: RoundCheck(value: t.done, color: color, size: 28, onTap: () => s.toggleDone(t))),
                      Expanded(
                        child: TextField(
                          controller: _title,
                          focusNode: _titleFocus,
                          maxLines: null,
                          textCapitalization: TextCapitalization.sentences,
                          style: TextStyle(
                              fontSize: 21,
                              fontWeight: FontWeight.w800,
                              decoration: t.done ? TextDecoration.lineThrough : null,
                              color: t.done ? context.muted : context.ink),
                          decoration: const InputDecoration(filled: false, border: InputBorder.none,
                              enabledBorder: InputBorder.none, focusedBorder: InputBorder.none),
                          onSubmitted: (_) => _saveText(),
                          onTapOutside: (_) {
                            _titleFocus.unfocus();
                            _saveText();
                          },
                        ),
                      ),
                      IconButton(
                        onPressed: () => s.toggleImportant(t),
                        icon: Icon(t.important ? Icons.star_rounded : Icons.star_outline_rounded,
                            color: t.important ? RC.gold : context.muted, size: 28),
                      ),
                    ]),
                    for (final st in steps)
                      Row(children: [
                        const SizedBox(width: 6),
                        RoundCheck(value: st.done, color: color, size: 20, onTap: () => s.toggleStep(st)),
                        Expanded(
                          child: Text(st.title,
                              style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  color: st.done ? context.muted : context.ink,
                                  decoration: st.done ? TextDecoration.lineThrough : null)),
                        ),
                        IconButton(onPressed: () => s.deleteStep(st), icon: Icon(Icons.close_rounded, size: 18, color: context.muted)),
                      ]),
                    Padding(
                      padding: const EdgeInsets.only(left: 12, right: 8),
                      child: TextField(
                        controller: _step,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: InputDecoration(
                          hintText: steps.isEmpty ? 'Добавить шаг' : 'Следующий шаг',
                          filled: false,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          prefixIcon: const Icon(Icons.add_rounded, color: RC.primary),
                          hintStyle: const TextStyle(color: RC.primary, fontWeight: FontWeight.w700),
                        ),
                        onSubmitted: (v) {
                          if (v.trim().isEmpty) return;
                          s.addStep(t, v);
                          _step.clear();
                        },
                      ),
                    ),
                  ]),
                ),
                const SizedBox(height: 12),
                SoftCard(
                  padding: EdgeInsets.zero,
                  child: row(Icons.wb_sunny_outlined, t.inMyDay ? 'Добавлено в «Мой день»' : 'Добавить в «Мой день»',
                      active: t.inMyDay, c: const Color(0xFFF2A33A),
                      onTap: () => s.setMyDay(t, !t.inMyDay), onClear: t.inMyDay ? () => s.setMyDay(t, false) : null),
                ),
                const SizedBox(height: 12),
                SoftCard(
                  padding: EdgeInsets.zero,
                  child: Column(children: [
                    row(Icons.notifications_none_rounded,
                        t.reminderAt == null ? 'Напомнить' : 'Напомнить: ${humanDateTime(t.reminderAt!)}',
                        active: t.reminderAt != null,
                        onTap: () async => s.setReminder(t, await pickReminder(context, t.reminderAt)),
                        onClear: t.reminderAt == null ? null : () => s.setReminder(t, null)),
                    Divider(height: 1, indent: 54, color: context.line),
                    row(Icons.event_rounded, t.dueDate == null ? 'Добавить дату выполнения' : 'Срок: ${humanDate(t.dueDate!)}',
                        active: t.dueDate != null, c: t.overdue ? RC.danger : null,
                        onTap: () async => s.setDue(t, await pickDate(context, t.dueDate)),
                        onClear: t.dueDate == null ? null : () => s.setDue(t, null)),
                    if (members.length > 1) ...[
                      Divider(height: 1, indent: 54, color: context.line),
                      row(Icons.person_add_alt_outlined,
                          assignee == null ? 'Назначить' : 'Назначено: ${assignee.id == s.uid ? 'вам' : assignee.displayName}',
                          active: assignee != null,
                          lead: assignee == null ? null : Avatar(assignee, size: 24),
                          onTap: () => _assign(context, t, members),
                          onClear: assignee == null ? null : () => s.assign(t, null)),
                    ],
                  ]),
                ),
                const SizedBox(height: 12),
                SoftCard(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
                  child: TextField(
                    controller: _notes,
                    focusNode: _notesFocus,
                    maxLines: null,
                    minLines: 3,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(hintText: 'Добавить заметку', filled: false,
                        border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none),
                    onTapOutside: (_) {
                      _notesFocus.unfocus();
                      _saveText();
                    },
                  ),
                ),
                const SizedBox(height: 18),
                Center(
                  child: Text(
                    [
                      if (creator != null) 'Создал(а) ${creator.id == s.uid ? 'вы' : creator.displayName}',
                      humanDate(t.createdAt).toLowerCase(),
                      if (t.done && t.doneAt != null) 'выполнено ${humanDate(t.doneAt!).toLowerCase()}',
                    ].join(' · '),
                    style: TextStyle(color: context.muted, fontSize: 12.5, fontWeight: FontWeight.w600),
                  ),
                ),
              ]),
            ),
          ]),
        ),
      ),
    );
  }

  Future<void> _assign(BuildContext context, Task t, List<Member> members) async {
    final s = context.storeRead;
    final r = await showModalBottomSheet<String>(
      context: context,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          sheetHandle(c),
          Text('Кому поручить?', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: c.ink)),
          const SizedBox(height: 6),
          for (final m in members)
            ListTile(
              leading: Avatar(m.profile, size: 38),
              title: m.profile.id == s.uid ? const Text('Мне', style: TextStyle(fontWeight: FontWeight.w700)) : UserName(m.profile, style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text('@${m.profile.nickname}'),
              trailing: t.assignedTo == m.profile.id ? const Icon(Icons.check_rounded, color: RC.primary) : null,
              onTap: () => Navigator.pop(c, m.profile.id),
            ),
          const SizedBox(height: 8),
        ]),
      ),
    );
    if (r != null) s.assign(t, r);
  }
}
