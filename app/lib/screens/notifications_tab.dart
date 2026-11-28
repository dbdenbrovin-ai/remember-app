import 'package:material_ui/material_ui.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'home.dart';

String ago(DateTime d) {
  final diff = DateTime.now().difference(d);
  if (diff.inMinutes < 1) return 'только что';
  if (diff.inMinutes < 60) return '${diff.inMinutes} мин назад';
  if (diff.inHours < 24) return '${diff.inHours} ч назад';
  return humanDate(d);
}

class RequestCard extends StatelessWidget {
  const RequestCard({super.key, required this.r});
  final FriendRequest r;
  @override
  Widget build(BuildContext context) {
    final s = context.storeRead;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: SoftCard(
        child: Column(children: [
          Row(children: [
            Avatar(r.from, size: 48),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text.rich(TextSpan(children: [
                  TextSpan(text: r.from.displayName, style: const TextStyle(fontWeight: FontWeight.w800)),
                  const TextSpan(text: ' хочет добавить вас в друзья'),
                ]), style: TextStyle(fontSize: 15, color: context.ink)),
                const SizedBox(height: 2),
                Text('@${r.from.nickname} · ${ago(r.createdAt)}', style: TextStyle(color: context.muted, fontSize: 12.5)),
              ]),
            ),
          ]),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(44),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    side: BorderSide(color: context.line),
                    foregroundColor: context.muted),
                onPressed: () => s.respond(r, false),
                child: const Text('Отклонить', style: TextStyle(fontWeight: FontWeight.w800)),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton(
                style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(44),
                    backgroundColor: RC.primary,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                onPressed: () {
                  s.respond(r, true);
                  context.toast('${r.from.displayName} теперь у вас в друзьях 🎉');
                },
                child: const Text('Принять', style: TextStyle(fontWeight: FontWeight.w800)),
              ),
            ),
          ]),
        ]),
      ),
    );
  }
}

class NotificationsTab extends StatelessWidget {
  const NotificationsTab({super.key});
  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final invited = <(TodoList, Member)>[];
    for (final l in s.lists) {
      if (l.ownerId == s.uid) continue;
      final me = s.membersOf(l.id).where((m) => m.profile.id == s.uid).firstOrNull;
      if (me != null) invited.add((l, me));
    }
    invited.sort((a, b) => b.$2.addedAt.compareTo(a.$2.addedAt));
    final assigned = s.smart(SmartList.assigned);
    final empty = s.incoming.isEmpty && s.outgoing.isEmpty && invited.isEmpty && assigned.isEmpty;
    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        onRefresh: s.refresh,
        child: ListView(padding: const EdgeInsets.fromLTRB(18, 12, 18, 120), children: [
          Text('Уведомления', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: context.ink)),
          const SizedBox(height: 16),
          if (empty)
            Padding(
              padding: const EdgeInsets.only(top: 70),
              child: Column(children: [
                const Text('🔔', style: TextStyle(fontSize: 56)),
                const SizedBox(height: 12),
                Text('Пока тихо', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: context.ink)),
                const SizedBox(height: 4),
                Text('Здесь появятся заявки в друзья и приглашения в списки',
                    textAlign: TextAlign.center, style: TextStyle(color: context.muted, fontWeight: FontWeight.w600)),
              ]),
            ),
          if (s.incoming.isNotEmpty) ...[
            _h(context, 'Заявки в друзья · ${s.incoming.length}'),
            for (final r in s.incoming) RequestCard(r: r),
            const SizedBox(height: 8),
          ],
          if (assigned.isNotEmpty) ...[
            _h(context, 'Поручено вам'),
            SoftCard(
              onTap: () => openSmart(context, SmartList.assigned),
              child: Row(children: [
                const SmartIcon(Icons.person_pin_outlined, Color(0xFF4BA8F2)),
                const SizedBox(width: 12),
                Expanded(
                  child: Text('${assigned.length} ${plural(assigned.length, 'задача', 'задачи', 'задач')} назначено вам',
                      style: TextStyle(fontWeight: FontWeight.w800, color: context.ink)),
                ),
                Icon(Icons.chevron_right_rounded, color: context.muted),
              ]),
            ),
            const SizedBox(height: 16),
          ],
          if (invited.isNotEmpty) ...[
            _h(context, 'Вас добавили в списки'),
            SoftCard(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(children: [
                for (final (l, m) in invited)
                  ListTile(
                    onTap: () => openList(context, l),
                    leading: ListIcon(emoji: l.emoji, color: hexColor(l.color), size: 40),
                    title: Text(l.name, style: const TextStyle(fontWeight: FontWeight.w800)),
                    subtitle: Text('${s.profileById(l.ownerId)?.displayName ?? 'Друг'} · ${ago(m.addedAt)}'),
                    trailing: Icon(Icons.chevron_right_rounded, color: context.muted),
                  ),
              ]),
            ),
            const SizedBox(height: 16),
          ],
          if (s.outgoing.isNotEmpty) ...[
            _h(context, 'Отправленные заявки'),
            SoftCard(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(children: [
                for (final r in s.outgoing)
                  ListTile(
                    leading: Avatar(r.to, size: 40),
                    title: Text(r.to.displayName, style: const TextStyle(fontWeight: FontWeight.w800)),
                    subtitle: Text('@${r.to.nickname} · ждём ответа'),
                    trailing: TextButton(onPressed: () => s.cancelRequest(r), child: const Text('Отменить')),
                  ),
              ]),
            ),
          ],
        ]),
      ),
    );
  }

  Widget _h(BuildContext c, String t) => Padding(
        padding: const EdgeInsets.only(left: 4, bottom: 8),
        child: Text(t, style: TextStyle(fontWeight: FontWeight.w800, color: c.muted)),
      );
}
