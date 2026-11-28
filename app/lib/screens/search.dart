import 'package:material_ui/material_ui.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'home.dart';
import 'list_screen.dart';

class SearchTab extends StatefulWidget {
  const SearchTab({super.key});
  @override
  State<SearchTab> createState() => _SearchTabState();
}

class _SearchTabState extends State<SearchTab> {
  final _q = TextEditingController();

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final q = _q.text.trim().toLowerCase();
    final lists = q.isEmpty ? [] : s.lists.where((l) => l.name.toLowerCase().contains(q)).toList();
    final stepTaskIds = q.isEmpty ? <String>{} : s.steps.where((x) => x.title.toLowerCase().contains(q)).map((x) => x.taskId).toSet();
    final tasks = q.isEmpty
        ? []
        : s.tasks
            .where((t) => t.title.toLowerCase().contains(q) || t.notes.toLowerCase().contains(q) || stepTaskIds.contains(t.id))
            .toList()
          ..sort((a, b) => (a.done ? 1 : 0) - (b.done ? 1 : 0));
    return SafeArea(
      bottom: false,
      child: ListView(padding: EdgeInsets.fromLTRB(18, 12, 18, MediaQuery.paddingOf(context).bottom + 24), children: [
        Text('Поиск', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: context.ink)),
        const SizedBox(height: 14),
        TextField(
          controller: _q,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            hintText: 'Задачи, заметки, шаги и списки',
            prefixIcon: const Icon(Icons.search_rounded),
            suffixIcon: q.isEmpty
                ? null
                : IconButton(onPressed: () => setState(_q.clear), icon: const Icon(Icons.close_rounded)),
          ),
        ),
        const SizedBox(height: 18),
        if (q.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 60),
            child: Column(children: [
              const Text('🔎', style: TextStyle(fontSize: 56)),
              const SizedBox(height: 12),
              Text('Что ищем?', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: context.ink)),
              const SizedBox(height: 4),
              Text('Поиск идёт по всем вашим и общим спискам', style: TextStyle(color: context.muted, fontWeight: FontWeight.w600)),
            ]),
          )
        else if (lists.isEmpty && tasks.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 60),
            child: Center(child: Text('Ничего не найдено', style: TextStyle(color: context.muted, fontWeight: FontWeight.w700))),
          )
        else ...[
          if (lists.isNotEmpty) ...[
            _h(context, 'Списки'),
            SoftCard(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(children: [for (final l in lists) ListRow(list: l)])),
            const SizedBox(height: 16),
          ],
          if (tasks.isNotEmpty) ...[
            _h(context, 'Задачи · ${tasks.length}'),
            for (final t in tasks)
              TaskTile(task: t, color: hexColor(s.listById(t.listId)?.color ?? '#5B6CF0'), showList: true),
          ],
        ],
      ]),
    );
  }

  Widget _h(BuildContext c, String t) => Padding(
        padding: const EdgeInsets.only(left: 4, bottom: 8),
        child: Text(t, style: TextStyle(fontWeight: FontWeight.w800, color: c.muted)),
      );
}
