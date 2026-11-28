import 'package:material_ui/material_ui.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'create_list.dart';
import 'home.dart';
import 'sheets.dart';
import 'task_detail.dart';

enum SortMode { manual, important, due, alpha, created }

enum PlanFilter { all, overdue, today, tomorrow, week, later }

class ListScreen extends StatefulWidget {
  const ListScreen({super.key, this.listId, this.smart});
  final String? listId;
  final SmartList? smart;
  @override
  State<ListScreen> createState() => _ListScreenState();
}

class _ListScreenState extends State<ListScreen> {
  final _add = TextEditingController();
  final _addFocus = FocusNode();
  final _search = TextEditingController();
  bool _searching = false;
  bool _showDone = true;
  SortMode _sort = SortMode.manual;
  PlanFilter _plan = PlanFilter.all;

  @override
  void dispose() {
    _add.dispose();
    _addFocus.dispose();
    _search.dispose();
    super.dispose();
  }

  String? _targetListId() {
    final s = context.storeRead;
    if (widget.listId != null) return widget.listId;
    final own = s.lists.where((l) => l.ownerId == s.uid).toList();
    return (own.isNotEmpty ? own.first : s.lists.firstOrNull)?.id;
  }

  Future<void> _quickAdd() async {
    final text = _add.text.trim();
    if (text.isEmpty) return;
    final target = _targetListId();
    if (target == null) return;
    _add.clear();
    await context.storeRead.addTask(target, text,
        important: widget.smart == SmartList.important,
        myDay: widget.smart == SmartList.myDay,
        due: widget.smart == SmartList.planned ? today() : null);
    _addFocus.requestFocus();
  }

  List<Task> _sorted(List<Task> l) {
    switch (_sort) {
      case SortMode.manual:
        l.sort((a, b) => b.position.compareTo(a.position));
      case SortMode.important:
        l.sort((a, b) => (b.important ? 1 : 0) - (a.important ? 1 : 0));
      case SortMode.due:
        l.sort((a, b) => (a.dueDate ?? DateTime(9999)).compareTo(b.dueDate ?? DateTime(9999)));
      case SortMode.alpha:
        l.sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
      case SortMode.created:
        l.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    }
    return l;
  }

  bool _planMatch(Task t) {
    if (t.dueDate == null) return false;
    final d = t.dueDate!;
    final now = today();
    final diff = DateTime(d.year, d.month, d.day).difference(now).inDays;
    switch (_plan) {
      case PlanFilter.all:
        return true;
      case PlanFilter.overdue:
        return diff < 0;
      case PlanFilter.today:
        return diff == 0;
      case PlanFilter.tomorrow:
        return diff == 1;
      case PlanFilter.week:
        return diff >= 0 && diff < 7;
      case PlanFilter.later:
        return diff >= 7;
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final list = widget.listId == null ? null : s.listById(widget.listId!);
    if (widget.listId != null && list == null) {
      return Scaffold(body: GradientScaffoldBody(child: Center(child: Text('Список удалён', style: TextStyle(color: context.muted)))));
    }
    final meta = widget.smart == null ? null : SmartMeta.of(widget.smart!);
    final color = list != null ? hexColor(list.color) : meta!.color;
    final bold = list?.theme == 'bold';
    final title = list?.name ?? meta!.title;
    final fg = bold ? Colors.white : context.ink;

    var all = list != null ? s.tasksOf(list.id) : s.smart(widget.smart!);
    final q = _search.text.trim().toLowerCase();
    if (q.isNotEmpty) all = all.where((t) => t.title.toLowerCase().contains(q) || t.notes.toLowerCase().contains(q)).toList();
    if (widget.smart == SmartList.planned) all = all.where(_planMatch).toList();
    final open = widget.smart == SmartList.planned && _sort == SortMode.manual
        ? (all.where((t) => !t.done).toList()..sort((a, b) => a.dueDate!.compareTo(b.dueDate!)))
        : _sorted(all.where((t) => !t.done).toList());
    final done = widget.smart == SmartList.completed
        ? all
        : (all.where((t) => t.done).toList()
          ..sort((a, b) => (b.doneAt ?? b.updatedAt).compareTo(a.doneAt ?? a.updatedAt)));
    final members = list == null ? <Member>[] : s.membersOf(list.id);
    final showListName = list == null;

    final bg = bold
        ? LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight,
            colors: [Color.lerp(color, Colors.white, 0.08)!, Color.lerp(color, RC.violet, 0.35)!])
        : Bg.forList(context, color);

    return Scaffold(
      floatingActionButton: widget.smart == SmartList.completed
          ? null
          : GradientFab(onPressed: () {
              final t = _targetListId();
              if (t != null) {
                showAddTaskSheet(context, listId: t,
                    important: widget.smart == SmartList.important,
                    myDay: widget.smart == SmartList.myDay,
                    due: widget.smart == SmartList.planned ? today() : null);
              }
            }),
      body: GradientScaffoldBody(
        gradient: bg,
        child: SafeArea(
          bottom: false,
          child: CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(6, 4, 6, 0),
                  child: Row(children: [
                    IconButton(onPressed: () => Navigator.pop(context), icon: Icon(Icons.arrow_back_rounded, color: fg)),
                    const Spacer(),
                    IconButton(
                        onPressed: () => setState(() {
                              _searching = !_searching;
                              if (!_searching) _search.clear();
                            }),
                        icon: Icon(_searching ? Icons.close_rounded : Icons.search_rounded, color: fg)),
                    _menu(context, list, fg),
                  ]),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 2, 20, 0),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(title, style: TextStyle(fontSize: 32, fontWeight: FontWeight.w800, color: fg, height: 1.15)),
                    if (widget.smart == SmartList.myDay)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(humanDate(DateTime.now()) == 'Сегодня' ? _longToday() : '',
                            style: TextStyle(color: bold ? Colors.white70 : context.muted, fontWeight: FontWeight.w600)),
                      ),
                    const SizedBox(height: 12),
                    Row(children: [
                      if (list != null)
                        Hero(tag: 'icon-${list.id}', child: ListIcon(emoji: list.emoji, color: color, size: 40))
                      else
                        SmartIcon(meta!.icon, meta.color, size: 40),
                      const SizedBox(width: 12),
                      if (members.length > 1)
                        GestureDetector(
                          onTap: () => showMembersSheet(context, list!),
                          child: Container(
                            padding: const EdgeInsets.fromLTRB(4, 4, 12, 4),
                            decoration: BoxDecoration(
                                color: (bold ? Colors.white : context.card).withValues(alpha: bold ? 0.2 : 0.9),
                                borderRadius: BorderRadius.circular(30)),
                            child: Row(mainAxisSize: MainAxisSize.min, children: [
                              AvatarStack(members.map((m) => m.profile).toList(), size: 28, max: 3),
                              const SizedBox(width: 6),
                              Icon(Icons.people_alt_rounded, size: 16, color: bold ? Colors.white : RC.primary),
                              const SizedBox(width: 4),
                              Text('${members.length}',
                                  style: TextStyle(fontWeight: FontWeight.w800, color: bold ? Colors.white : RC.primary)),
                            ]),
                          ),
                        )
                      else if (list != null && list.ownerId == s.uid)
                        TextButton.icon(
                          onPressed: () => showMembersSheet(context, list),
                          style: TextButton.styleFrom(foregroundColor: bold ? Colors.white : RC.primary),
                          icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
                          label: const Text('Поделиться', style: TextStyle(fontWeight: FontWeight.w800)),
                        ),
                      const Spacer(),
                      if (open.isNotEmpty)
                        Text('${open.length} ${plural(open.length, 'задача', 'задачи', 'задач')}',
                            style: TextStyle(color: bold ? Colors.white70 : context.muted, fontWeight: FontWeight.w700)),
                    ]),
                    AnimatedSize(
                      duration: const Duration(milliseconds: 250),
                      child: _searching
                          ? Padding(
                              padding: const EdgeInsets.only(top: 12),
                              child: TextField(
                                controller: _search,
                                autofocus: true,
                                onChanged: (_) => setState(() {}),
                                decoration: const InputDecoration(hintText: 'Поиск в списке', prefixIcon: Icon(Icons.search_rounded)),
                              ),
                            )
                          : const SizedBox(width: double.infinity),
                    ),
                    if (widget.smart == SmartList.planned) _planChips(),
                    if (widget.smart != SmartList.completed) ...[
                      const SizedBox(height: 14),
                      _AddField(controller: _add, focus: _addFocus, onSubmit: _quickAdd, color: color),
                    ],
                    const SizedBox(height: 10),
                  ]),
                ),
              ),
              if (open.isEmpty && (done.isEmpty || widget.smart != null))
                SliverToBoxAdapter(child: _Empty(smart: widget.smart, bold: bold, hasDone: done.isNotEmpty)),
              if (widget.smart != SmartList.completed)
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  sliver: SliverList.builder(
                    itemCount: open.length,
                    itemBuilder: (c, i) => TaskTile(key: ValueKey(open[i].id), task: open[i], color: color, showList: showListName),
                  ),
                ),
              if (done.isNotEmpty && (widget.smart == null || widget.smart == SmartList.myDay))
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => setState(() => _showDone = !_showDone),
                        child: Container(
                          padding: const EdgeInsets.fromLTRB(8, 6, 14, 6),
                          decoration: BoxDecoration(
                              color: (bold ? Colors.white : context.card).withValues(alpha: bold ? 0.2 : 0.75),
                              borderRadius: BorderRadius.circular(12)),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            AnimatedRotation(
                              turns: _showDone ? 0.25 : 0,
                              duration: const Duration(milliseconds: 250),
                              child: Icon(Icons.chevron_right_rounded, color: bold ? Colors.white : context.ink),
                            ),
                            Text('Завершенные  ${done.length}',
                                style: TextStyle(fontWeight: FontWeight.w800, color: bold ? Colors.white : context.ink)),
                          ]),
                        ),
                      ),
                    ),
                  ),
                ),
              if ((_showDone && (widget.smart == null || widget.smart == SmartList.myDay)) || widget.smart == SmartList.completed)
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  sliver: SliverList.builder(
                    itemCount: done.length,
                    itemBuilder: (c, i) => TaskTile(key: ValueKey(done[i].id), task: done[i], color: color, showList: showListName),
                  ),
                ),
              const SliverToBoxAdapter(child: SizedBox(height: 110)),
            ],
          ),
        ),
      ),
    );
  }

  String _longToday() {
    const wd = ['понедельник', 'вторник', 'среда', 'четверг', 'пятница', 'суббота', 'воскресенье'];
    const m = ['января', 'февраля', 'марта', 'апреля', 'мая', 'июня', 'июля', 'августа', 'сентября', 'октября', 'ноября', 'декабря'];
    final d = DateTime.now();
    return '${wd[d.weekday - 1][0].toUpperCase()}${wd[d.weekday - 1].substring(1)}, ${d.day} ${m[d.month - 1]}';
  }

  Widget _planChips() {
    const labels = {
      PlanFilter.all: 'Все',
      PlanFilter.overdue: 'Просрочено',
      PlanFilter.today: 'Сегодня',
      PlanFilter.tomorrow: 'Завтра',
      PlanFilter.week: 'На этой неделе',
      PlanFilter.later: 'Позже',
    };
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(children: [
          for (final e in labels.entries)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                label: Text(e.value),
                selected: _plan == e.key,
                showCheckmark: false,
                onSelected: (_) => setState(() => _plan = e.key),
                labelStyle: TextStyle(fontWeight: FontWeight.w700, color: _plan == e.key ? Colors.white : context.ink),
                selectedColor: RC.primary,
                backgroundColor: context.card,
                side: BorderSide(color: context.line),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              ),
            ),
        ]),
      ),
    );
  }

  Widget _menu(BuildContext context, TodoList? list, Color fg) {
    final s = context.storeRead;
    final isOwner = list != null && list.ownerId == s.uid;
    return PopupMenuButton<String>(
      icon: Icon(Icons.more_vert_rounded, color: fg),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      onSelected: (v) async {
        switch (v) {
          case 'edit':
            Navigator.of(context).push(softRoute(CreateListScreen(edit: list)));
          case 'members':
            showMembersSheet(context, list!);
          case 'theme':
            s.updateList(list!, theme: list.theme == 'bold' ? 'soft' : 'bold');
          case 'sort':
            final r = await showSortSheet(context, _sort);
            if (r != null) setState(() => _sort = r);
          case 'hideDone':
            setState(() => _showDone = !_showDone);
          case 'delete':
            final ok = await confirm(context, 'Удалить список «${list!.name}»?',
                'Все задачи в нём будут удалены${s.isShared(list) ? ' у всех участников' : ''}.', 'Удалить');
            if (ok && context.mounted) {
              Navigator.pop(context);
              s.deleteList(list);
            }
          case 'leave':
            final ok = await confirm(context, 'Выйти из списка «${list!.name}»?', 'Он пропадёт из ваших списков.', 'Выйти');
            if (ok && context.mounted) {
              Navigator.pop(context);
              s.leaveList(list);
            }
        }
      },
      itemBuilder: (_) => [
        if (list != null) const PopupMenuItem(value: 'edit', child: _MI(Icons.edit_outlined, 'Изменить список')),
        if (list != null) const PopupMenuItem(value: 'members', child: _MI(Icons.group_outlined, 'Участники')),
        if (list != null)
          PopupMenuItem(value: 'theme', child: _MI(Icons.palette_outlined, list.theme == 'bold' ? 'Мягкая тема' : 'Яркая тема')),
        const PopupMenuItem(value: 'sort', child: _MI(Icons.sort_rounded, 'Сортировка')),
        if (widget.smart == null)
          PopupMenuItem(value: 'hideDone', child: _MI(Icons.visibility_outlined, _showDone ? 'Скрыть завершённые' : 'Показать завершённые')),
        if (isOwner) const PopupMenuItem(value: 'delete', child: _MI(Icons.delete_outline_rounded, 'Удалить список', danger: true)),
        if (list != null && !isOwner) const PopupMenuItem(value: 'leave', child: _MI(Icons.logout_rounded, 'Выйти из списка', danger: true)),
      ],
    );
  }
}

class _MI extends StatelessWidget {
  const _MI(this.icon, this.text, {this.danger = false});
  final IconData icon;
  final String text;
  final bool danger;
  @override
  Widget build(BuildContext context) => Row(children: [
        Icon(icon, size: 20, color: danger ? RC.danger : context.ink),
        const SizedBox(width: 12),
        Text(text, style: TextStyle(fontWeight: FontWeight.w600, color: danger ? RC.danger : context.ink)),
      ]);
}

class _AddField extends StatelessWidget {
  const _AddField({required this.controller, required this.focus, required this.onSubmit, required this.color});
  final TextEditingController controller;
  final FocusNode focus;
  final VoidCallback onSubmit;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
          color: context.card,
          borderRadius: BorderRadius.circular(18),
          boxShadow: context.isDark ? null : [BoxShadow(color: color.withValues(alpha: 0.10), blurRadius: 16, offset: const Offset(0, 6))],
        ),
        child: TextField(
          controller: controller,
          focusNode: focus,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => onSubmit(),
          decoration: InputDecoration(
            hintText: 'Добавить задачу...',
            filled: false,
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            prefixIcon: Padding(
              padding: const EdgeInsets.only(left: 10, right: 4),
              child: Icon(Icons.add_rounded, color: color, size: 26),
            ),
            suffixIcon: ValueListenableBuilder(
              valueListenable: controller,
              builder: (_, v, __) => AnimatedOpacity(
                duration: const Duration(milliseconds: 150),
                opacity: v.text.trim().isEmpty ? 0 : 1,
                child: IconButton(onPressed: onSubmit, icon: Icon(Icons.arrow_upward_rounded, color: color)),
              ),
            ),
          ),
        ),
      );
}

class _Empty extends StatelessWidget {
  const _Empty({required this.smart, required this.bold, required this.hasDone});
  final SmartList? smart;
  final bool bold;
  final bool hasDone;
  @override
  Widget build(BuildContext context) {
    final (emoji, title, sub) = switch (smart) {
      SmartList.myDay => ('☀️', 'Сосредоточьтесь на сегодняшнем дне', 'Добавьте задачи, которые хотите сделать сегодня'),
      SmartList.important => ('⭐', 'Здесь будут избранные задачи', 'Отметьте задачу звёздочкой — и она появится тут'),
      SmartList.planned => ('📅', 'Задачи со сроком появятся здесь', 'Укажите дату выполнения у задачи'),
      SmartList.assigned => ('🙋', 'Вам пока ничего не поручили', 'В общих списках друзья могут назначать задачи вам'),
      SmartList.completed => ('🏆', 'Пока ничего не завершено', 'Выполненные задачи будут собраны здесь'),
      SmartList.all => ('🌿', 'Все задачи выполнены!', 'Можно отдохнуть или добавить новые'),
      null => (hasDone ? '🎉' : '📝', hasDone ? 'Всё сделано!' : 'Список пока пуст', hasDone ? 'Отличная работа' : 'Добавьте первую задачу'),
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(30, 30, 30, 10),
      child: Column(children: [
        TweenAnimationBuilder<double>(
          tween: Tween(begin: 0.6, end: 1),
          duration: const Duration(milliseconds: 600),
          curve: Curves.elasticOut,
          builder: (_, v, ch) => Transform.scale(scale: v, child: ch),
          child: Container(
            width: 120,
            height: 120,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: bold ? Colors.white.withValues(alpha: 0.18) : context.card.withValues(alpha: 0.85),
              boxShadow: bold || context.isDark ? null : [BoxShadow(color: RC.primary.withValues(alpha: 0.10), blurRadius: 30)],
            ),
            alignment: Alignment.center,
            child: Text(emoji, style: const TextStyle(fontSize: 54)),
          ),
        ),
        const SizedBox(height: 18),
        Text(title, textAlign: TextAlign.center,
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: bold ? Colors.white : context.ink)),
        const SizedBox(height: 6),
        Text(sub, textAlign: TextAlign.center, style: TextStyle(color: bold ? Colors.white70 : context.muted, fontWeight: FontWeight.w600)),
      ]),
    );
  }
}

// ======================================================================
class TaskTile extends StatelessWidget {
  const TaskTile({super.key, required this.task, required this.color, this.showList = false});
  final Task task;
  final Color color;
  final bool showList;

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final t = task;
    final list = s.listById(t.listId);
    final stepsAll = s.stepsOf(t.id);
    final stepsDone = stepsAll.where((x) => x.done).length;
    final assignee = s.profileById(t.assignedTo);
    final muted = context.muted;
    final chips = <Widget>[];
    void chip(IconData? i, String text, {Color? c}) {
      chips.add(Row(mainAxisSize: MainAxisSize.min, children: [
        if (i != null) ...[Icon(i, size: 13, color: c ?? muted), const SizedBox(width: 3)],
        Text(text, style: TextStyle(fontSize: 12.5, color: c ?? muted, fontWeight: FontWeight.w600)),
      ]));
    }

    if (t.inMyDay && showList) chip(Icons.wb_sunny_outlined, 'Мой день');
    if (showList && list != null) chip(null, '${list.emoji ?? ''} ${list.name}'.trim());
    if (stepsAll.isNotEmpty) chip(Icons.checklist_rounded, '$stepsDone из ${stepsAll.length}');
    if (t.dueDate != null) {
      chip(Icons.event_rounded, humanDate(t.dueDate!), c: t.overdue ? RC.danger : (humanDate(t.dueDate!) == 'Сегодня' ? RC.primary : null));
    }
    if (t.reminderAt != null && !t.done) chip(Icons.notifications_none_rounded, humanDate(t.reminderAt!));
    if (t.notes.trim().isNotEmpty) chip(Icons.sticky_note_2_outlined, 'Заметка');
    if (s.taskPending(t.id)) chip(Icons.cloud_upload_outlined, 'не синхронизировано', c: RC.primary);

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Dismissible(
        key: ValueKey('d-${t.id}'),
        direction: DismissDirection.endToStart,
        background: Container(
          alignment: Alignment.centerRight,
          padding: const EdgeInsets.only(right: 24),
          decoration: BoxDecoration(color: RC.danger, borderRadius: BorderRadius.circular(18)),
          child: const Icon(Icons.delete_outline_rounded, color: Colors.white),
        ),
        onDismissed: (_) {
          final store = context.storeRead;
          store.deleteTask(t);
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(SnackBar(
              content: Text('Задача «${t.title}» удалена'),
              action: SnackBarAction(label: 'Вернуть', onPressed: () => store.restoreTask(t)),
            ));
        },
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 300),
          opacity: t.done ? 0.72 : 1,
          child: SoftCard(
            radius: 18,
            padding: const EdgeInsets.fromLTRB(6, 6, 4, 6),
            onTap: () => Navigator.of(context).push(softRoute(TaskDetailScreen(taskId: t.id))),
            child: Row(children: [
              RoundCheck(value: t.done, color: color, onTap: () => context.storeRead.toggleDone(t)),
              const SizedBox(width: 4),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    AnimatedDefaultTextStyle(
                      duration: const Duration(milliseconds: 250),
                      style: TextStyle(
                        fontFamily: 'Nunito',
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: t.done ? muted : context.ink,
                        decoration: t.done ? TextDecoration.lineThrough : TextDecoration.none,
                        decorationColor: muted,
                      ),
                      child: Text(t.title),
                    ),
                    if (chips.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Wrap(spacing: 10, runSpacing: 2, children: chips),
                    ],
                  ]),
                ),
              ),
              if (assignee != null) Padding(padding: const EdgeInsets.only(left: 6), child: Avatar(assignee, size: 26)),
              IconButton(
                onPressed: () => context.storeRead.toggleImportant(t),
                icon: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 250),
                  transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
                  child: Icon(t.important ? Icons.star_rounded : Icons.star_outline_rounded,
                      key: ValueKey(t.important), color: t.important ? RC.gold : muted.withValues(alpha: 0.7), size: 26),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
