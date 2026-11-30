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
            Avatar(r.from, size: 48, zoomable: true),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                UserName(r.from, style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: context.ink)),
                Text('хочет добавить вас в друзья', style: TextStyle(fontSize: 14, color: context.ink)),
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
    final activity = s.activityNotifications;
    final empty = activity.isEmpty && s.incoming.isEmpty && s.outgoing.isEmpty && invited.isEmpty && assigned.isEmpty;
    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        onRefresh: s.refresh,
        child: ListView(padding: EdgeInsets.fromLTRB(18, 12, 18, MediaQuery.paddingOf(context).bottom + 24), children: [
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
          if (activity.isNotEmpty) ...[
            Row(children: [
              Expanded(child: _h(context, 'Последние события')),
              if (s.unreadActivityCount > 0)
                TextButton(onPressed: s.markAllActivityNotificationsRead, child: const Text('Прочитать всё')),
            ]),
            SoftCard(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(children: [
                for (final n in activity)
                  ListTile(
                    dense: true,
                    leading: CircleAvatar(
                      backgroundColor: RC.primary.withValues(alpha: .10),
                      child: Icon(_activityIcon(n['type']?.toString()), color: RC.primary, size: 20),
                    ),
                    title: Text(n['title']?.toString() ?? 'Уведомление',
                      style: TextStyle(fontWeight: n['read_at'] == null ? FontWeight.w800 : FontWeight.w600)),
                    subtitle: Text([
                      if ((n['body']?.toString() ?? '').isNotEmpty) n['body'].toString(),
                      if (n['created_at'] != null) ago(DateTime.tryParse(n['created_at'].toString())?.toLocal() ?? DateTime.now()),
                    ].join(' · ')),
                    trailing: n['read_at'] == null
                        ? const Icon(Icons.circle, size: 9, color: RC.primary)
                        : null,
                    onTap: () => s.markActivityNotificationRead(n['id'].toString()),
                  ),
              ]),
            ),
            const SizedBox(height: 16),
          ],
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
                    leading: Avatar(r.to, size: 40, zoomable: true),
                    title: UserName(r.to, style: const TextStyle(fontWeight: FontWeight.w800)),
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

  IconData _activityIcon(String? type) => switch (type) {
    'friend_request' => Icons.person_add_alt_1_rounded,
    'list_added' => Icons.playlist_add_rounded,
    'task_added' => Icons.add_task_rounded,
    'remsg_message' => Icons.chat_bubble_outline_rounded,
    _ => Icons.notifications_rounded,
  };

  Widget _h(BuildContext c, String t) => Padding(
        padding: const EdgeInsets.only(left: 4, bottom: 8),
        child: Text(t, style: TextStyle(fontWeight: FontWeight.w800, color: c.muted)),
      );
}
