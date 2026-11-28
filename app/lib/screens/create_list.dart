import 'package:material_ui/material_ui.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'sheets.dart';

class CreateListScreen extends StatefulWidget {
  const CreateListScreen({super.key, this.edit, this.startShared = false});
  final TodoList? edit;
  final bool startShared;
  @override
  State<CreateListScreen> createState() => _CreateListScreenState();
}

class _CreateListScreenState extends State<CreateListScreen> {
  late final _name = TextEditingController(text: widget.edit?.name ?? '');
  late String color = widget.edit?.color ?? RC.listColors[0];
  late String emoji = widget.edit?.emoji ?? '📝';
  late bool shared = widget.edit?.isShared ?? widget.startShared;
  final Set<String> invite = {};
  bool busy = false;

  bool get editing => widget.edit != null;

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty) {
      context.toast('Введите название списка');
      return;
    }
    setState(() => busy = true);
    final s = context.storeRead;
    if (editing) {
      await s.updateList(widget.edit!, name: name, emoji: emoji, color: color, shared: shared || invite.isNotEmpty);
      for (final f in s.friends.where((f) => invite.contains(f.id))) {
        await s.addMember(widget.edit!, f);
      }
    } else {
      await s.createList(name: name, emoji: emoji, color: color, shared: shared, invite: shared ? invite.toList() : const []);
    }
    if (mounted) Navigator.pop(context);
  }

  Future<void> _pickEmoji() async {
    final r = await showModalBottomSheet<String>(
      context: context,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            sheetHandle(c),
            Text('Иконка списка', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: c.ink)),
            const SizedBox(height: 12),
            GridView.count(
              crossAxisCount: 6,
              shrinkWrap: true,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              children: [
                for (final e in RC.listEmojis)
                  InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => Navigator.pop(c, e),
                    child: Container(
                      decoration: BoxDecoration(
                        color: e == emoji ? RC.primary.withValues(alpha: 0.14) : c.line.withValues(alpha: 0.5),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      alignment: Alignment.center,
                      child: Text(e, style: const TextStyle(fontSize: 26)),
                    ),
                  ),
              ],
            ),
          ]),
        ),
      ),
    );
    if (r != null) setState(() => emoji = r);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final c = hexColor(color);
    final existing = editing ? s.membersOf(widget.edit!.id).map((m) => m.profile.id).toSet() : <String>{};
    final invitable = s.friends.where((f) => !existing.contains(f.id)).toList();
    return Scaffold(
      body: GradientScaffoldBody(
        gradient: Bg.forList(context, c),
        child: SafeArea(
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 4, 6, 0),
              child: Row(children: [
                IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close_rounded)),
                Expanded(
                  child: Text(editing ? 'Изменить список' : 'Создать список', textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: context.ink)),
                ),
                const SizedBox(width: 48),
              ]),
            ),
            Expanded(
              child: ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 24), children: [
                Center(
                  child: GestureDetector(
                    onTap: _pickEmoji,
                    child: Stack(clipBehavior: Clip.none, children: [
                      TweenAnimationBuilder<Color?>(
                        tween: ColorTween(end: c),
                        duration: const Duration(milliseconds: 300),
                        builder: (_, v, __) => Hero(
                            tag: editing ? 'icon-${widget.edit!.id}' : 'new-list',
                            child: ListIcon(emoji: emoji, color: v ?? c, size: 96)),
                      ),
                      Positioned(
                        right: -6,
                        bottom: -6,
                        child: Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(color: context.card, shape: BoxShape.circle,
                              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.08), blurRadius: 8)]),
                          child: const Icon(Icons.edit_rounded, size: 16, color: RC.primary),
                        ),
                      ),
                    ]),
                  ),
                ),
                const SizedBox(height: 22),
                _label('Название списка'),
                TextField(
                  controller: _name,
                  autofocus: !editing,
                  textCapitalization: TextCapitalization.sentences,
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                  decoration: const InputDecoration(hintText: 'Например, Покупки'),
                ),
                const SizedBox(height: 20),
                _label('Выберите цвет'),
                SoftCard(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    runSpacing: 12,
                    spacing: 10,
                    children: [
                      for (final h in RC.listColors)
                        GestureDetector(
                          onTap: () => setState(() => color = h),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            width: 44,
                            height: 44,
                            padding: const EdgeInsets.all(3),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(color: h == color ? hexColor(h) : Colors.transparent, width: 2.5),
                            ),
                            child: Container(
                              decoration: BoxDecoration(shape: BoxShape.circle, color: Color.lerp(Colors.white, hexColor(h), 0.72)),
                              child: h == color ? const Icon(Icons.check_rounded, color: Colors.white, size: 20) : null,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                SoftCard(
                  padding: const EdgeInsets.fromLTRB(16, 10, 10, 10),
                  child: Column(children: [
                    Row(children: [
                      const SmartIcon(Icons.people_alt_rounded, RC.primary, size: 40),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('Сделать общим списком', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5, color: context.ink)),
                          Text('Все участники смогут редактировать список',
                              style: TextStyle(color: context.muted, fontSize: 12.5, fontWeight: FontWeight.w600)),
                        ]),
                      ),
                      Switch(value: shared, onChanged: (v) => setState(() => shared = v)),
                    ]),
                    AnimatedSize(
                      duration: const Duration(milliseconds: 280),
                      curve: Curves.easeOutCubic,
                      child: !shared
                          ? const SizedBox(width: double.infinity)
                          : Column(children: [
                              Divider(height: 22, color: context.line),
                              InkWell(
                                borderRadius: BorderRadius.circular(12),
                                onTap: () => _inviteSheet(invitable),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 6),
                                  child: Row(children: [
                                    const SmartIcon(Icons.person_add_alt_1_rounded, RC.violet, size: 40),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Text(
                                          invite.isEmpty ? 'Пригласить друзей' : 'Приглашено: ${invite.length}',
                                          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5, color: context.ink)),
                                    ),
                                    AvatarStack(s.friends.where((f) => invite.contains(f.id)).toList(), size: 26),
                                    Icon(Icons.chevron_right_rounded, color: context.muted),
                                  ]),
                                ),
                              ),
                            ]),
                    ),
                  ]),
                ),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
              child: GradientButton(label: editing ? 'Сохранить' : 'Создать', loading: busy, onPressed: _save),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _label(String t) => Padding(
        padding: const EdgeInsets.only(left: 4, bottom: 8),
        child: Text(t, style: TextStyle(fontWeight: FontWeight.w800, color: context.ink, fontSize: 15)),
      );

  Future<void> _inviteSheet(List<Profile> friends) async {
    await showModalBottomSheet(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => SafeArea(
          child: ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(12, 0, 12, 16), children: [
            sheetHandle(c),
            Padding(
              padding: const EdgeInsets.only(left: 8, bottom: 6),
              child: Text('Пригласить друзей', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: c.ink)),
            ),
            if (friends.isEmpty)
              Padding(
                padding: const EdgeInsets.all(12),
                child: Text('У вас пока нет друзей в Remember!. Добавьте их по никнейму в «Профиль → Мои друзья».',
                    style: TextStyle(color: c.muted)),
              ),
            for (final f in friends)
              CheckboxListTile(
                value: invite.contains(f.id),
                onChanged: (v) {
                  set(() => v == true ? invite.add(f.id) : invite.remove(f.id));
                  setState(() {});
                },
                secondary: Avatar(f, size: 40),
                title: Text(f.displayName, style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text('@${f.nickname}'),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
          ]),
        ),
      ),
    );
  }
}
