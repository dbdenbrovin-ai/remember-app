// REMsg 1.2.0: контакты как в Telegram — своё имя/фамилия для человека, добавление по @username,
// эмодзи-статус из кастомных эмодзи-паков.
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../controller.dart';
import '../models.dart';
import 'common.dart';

/// «Добавить в контакты» / «Изменить контакт» (+ «Удалить из контактов»).
Future<bool?> showContactSheet(BuildContext context, String userId) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: context.pal.panel,
    builder: (_) => _ContactSheet(userId: userId),
  );
}

class _ContactSheet extends StatefulWidget {
  const _ContactSheet({required this.userId});
  final String userId;
  @override
  State<_ContactSheet> createState() => _ContactSheetState();
}

class _ContactSheetState extends State<_ContactSheet> {
  late final MsController _ms = context.msRead;
  late final MsContact? _existing = _ms.contactOf(widget.userId);
  late final _first = TextEditingController(text: _existing?.firstName ?? _guessFirst());
  late final _last = TextEditingController(text: _existing?.lastName ?? _guessLast());
  bool _busy = false;

  String _guessFirst() {
    final n = _ms.originalName(widget.userId).trim();
    final i = n.indexOf(' ');
    return i < 0 ? n : n.substring(0, i);
  }

  String _guessLast() {
    final n = _ms.originalName(widget.userId).trim();
    final i = n.indexOf(' ');
    return i < 0 ? '' : n.substring(i + 1).trim();
  }

  @override
  void initState() {
    super.initState();
    _first.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _first.dispose();
    _last.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_first.text.trim().isEmpty || _busy) return;
    setState(() => _busy = true);
    try {
      await _ms.saveContact(widget.userId, _first.text, _last.text);
      if (!mounted) return;
      HapticFeedback.lightImpact();
      context.msToast(_existing == null ? tr('Добавлено в контакты', 'Added to contacts') : tr('Контакт изменён', 'Contact updated'), icon: Icons.person_add_alt_1_rounded);
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        context.msToast(errorText(e));
      }
    }
  }

  Future<void> _delete() async {
    setState(() => _busy = true);
    try {
      await _ms.deleteContact(widget.userId);
      if (!mounted) return;
      context.msToast(tr('Удалено из контактов', 'Removed from contacts'), icon: Icons.person_remove_rounded);
      Navigator.pop(context, false);
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        context.msToast(errorText(e));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final u = _ms.user(widget.userId);
    final preview = '${_first.text.trim()} ${_last.text.trim()}'.trim();
    InputDecoration deco(String label) => InputDecoration(
          labelText: label,
          filled: true,
          fillColor: p.card,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: p.accent, width: 1.4)),
        );
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 14),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(_existing == null ? tr('Добавить в контакты', 'Add to contacts') : tr('Изменить контакт', 'Edit contact'), style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900, color: p.ink)),
            const SizedBox(height: 14),
            Row(children: [
              MsAvatar.user(u, size: 58),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 180),
                    child: Text(preview.isEmpty ? tr('Имя контакта', 'Contact name') : preview, key: ValueKey(preview), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: preview.isEmpty ? p.muted : p.ink)),
                  ),
                  if (u != null && u.username.isNotEmpty) Text('@${u.username}', style: TextStyle(color: p.muted)),
                ]),
              ),
            ]),
            const SizedBox(height: 16),
            TextField(key: const ValueKey('contact-first'), controller: _first, autofocus: true, textCapitalization: TextCapitalization.words, textInputAction: TextInputAction.next, decoration: deco(tr('Имя (обязательно)', 'First name (required)'))),
            const SizedBox(height: 10),
            TextField(key: const ValueKey('contact-last'), controller: _last, textCapitalization: TextCapitalization.words, onSubmitted: (_) => _save(), decoration: deco(tr('Фамилия (необязательно)', 'Last name (optional)'))),
            const SizedBox(height: 8),
            Text(tr('Это имя увидите только вы — в чатах, поиске и контактах.', 'Only you will see this name — in chats, search and contacts.'), textAlign: TextAlign.center, style: TextStyle(fontSize: 12.5, color: p.muted)),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: FilledButton(
                key: const ValueKey('contact-save'),
                style: FilledButton.styleFrom(backgroundColor: p.accent, foregroundColor: p.onAccent, shape: const StadiumBorder()),
                onPressed: _first.text.trim().isEmpty || _busy ? null : _save,
                child: _busy ? SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: p.onAccent)) : Text(_existing == null ? tr('Добавить в контакты', 'Add to contacts') : tr('Сохранить', 'Save'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              ),
            ),
            if (_existing != null) ...[
              const SizedBox(height: 6),
              TextButton(
                key: const ValueKey('contact-delete'),
                onPressed: _busy ? null : _delete,
                child: Text(tr('Удалить из контактов', 'Remove from contacts'), style: TextStyle(color: p.danger, fontWeight: FontWeight.w700)),
              ),
            ],
          ]),
        ),
      ),
    );
  }
}

/// Кнопка «+» во вкладке контактов: найти человека по @username и записать.
Future<void> showAddContactByUsername(BuildContext context) async {
  final ms = context.msRead;
  final p = context.pal;
  final ctl = TextEditingController();
  String? error;
  var busy = false;
  final found = await showModalBottomSheet<MsUser>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: p.panel,
    builder: (s) => StatefulBuilder(builder: (s, set) {
      Future<void> go() async {
        final q = ctl.text.trim().replaceFirst('@', '').toLowerCase();
        if (q.length < 3) {
          set(() => error = tr('Введите username целиком', 'Enter the full username'));
          return;
        }
        set(() {
          busy = true;
          error = null;
        });
        try {
          final list = await ms.searchUsers(q);
          final u = list.where((x) => x.username.toLowerCase() == q && x.id != ms.uid).firstOrNull;
          if (!s.mounted) return;
          if (u == null) {
            set(() {
              busy = false;
              error = tr('Пользователь @$q не найден', 'User @$q not found');
            });
          } else {
            Navigator.pop(s, u);
          }
        } catch (e) {
          set(() {
            busy = false;
            error = errorText(e);
          });
        }
      }

      return Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(s).bottom),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 16),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(tr('Новый контакт', 'New contact'), style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900, color: p.ink)),
              const SizedBox(height: 14),
              TextField(
                key: const ValueKey('add-contact-username'),
                controller: ctl,
                autofocus: true,
                autocorrect: false,
                onSubmitted: (_) => go(),
                decoration: InputDecoration(
                  prefixText: '@',
                  hintText: 'username',
                  errorText: error,
                  filled: true,
                  fillColor: p.card,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
                ),
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                height: 50,
                child: FilledButton(
                  key: const ValueKey('add-contact-find'),
                  style: FilledButton.styleFrom(backgroundColor: p.accent, foregroundColor: p.onAccent, shape: const StadiumBorder()),
                  onPressed: busy ? null : go,
                  child: busy ? SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: p.onAccent)) : Text(tr('Найти', 'Find'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                ),
              ),
            ]),
          ),
        ),
      );
    }),
  );
  ctl.dispose();
  if (found == null || !context.mounted) return;
  await ms.ensureUsers([found.id]);
  if (context.mounted) await showContactSheet(context, found.id);
}

/// «Изменить эмодзи-статус»: только кастомные эмодзи из эмодзи-паков (стикеры нельзя).
Future<void> showStatusEmojiPicker(BuildContext context) async {
  final ms = context.msRead;
  if (!ms.packsLoaded) await ms.loadPacks();
  if (!context.mounted) return;
  final p = context.pal;
  final r = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    backgroundColor: p.panel,
    builder: (s) {
      final packs = ms.emojiPacks;
      return SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(s).height * .6,
          child: Column(children: [
            Text(tr('Эмодзи-статус', 'Emoji status'), style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900, color: p.ink)),
            const SizedBox(height: 4),
            Text(tr('Будет рядом с вашим именем — в чатах, профиле и настройках', 'Shown next to your name everywhere'), textAlign: TextAlign.center, style: TextStyle(color: p.muted, fontSize: 13)),
            const SizedBox(height: 10),
            Expanded(
              child: packs.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(tr('Пока нет эмодзи-паков. Создайте свой в боте @Stickers: /newemojipack', 'No emoji packs yet. Create one in @Stickers: /newemojipack'), textAlign: TextAlign.center, style: TextStyle(color: p.muted)),
                      ),
                    )
                  : ListView(padding: const EdgeInsets.symmetric(horizontal: 12), children: [
                      for (final pack in packs) ...[
                        Padding(padding: const EdgeInsets.fromLTRB(6, 10, 6, 6), child: Text(pack.title, style: TextStyle(fontWeight: FontWeight.w800, color: p.muted))),
                        Wrap(spacing: 6, runSpacing: 6, children: [
                          for (final it in pack.items)
                            PressScale(
                              key: ValueKey('status-emoji-${it.id}'),
                              scale: .88,
                              onTap: () => Navigator.pop(s, it.imageUrl),
                              child: Container(
                                width: 52,
                                height: 52,
                                decoration: BoxDecoration(
                                  color: ms.me?.statusEmojiUrl == it.imageUrl ? p.accent.withValues(alpha: .18) : p.card,
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                alignment: Alignment.center,
                                child: CustomEmojiImage(it.imageUrl, size: 34),
                              ),
                            ),
                        ]),
                      ],
                    ]),
            ),
            if (ms.me?.statusEmojiUrl != null || (ms.me?.emojiStatus ?? '').isNotEmpty)
              TextButton(
                key: const ValueKey('status-emoji-clear'),
                onPressed: () => Navigator.pop(s, ''),
                child: Text(tr('Убрать статус', 'Remove status'), style: TextStyle(color: p.danger, fontWeight: FontWeight.w700)),
              ),
          ]),
        ),
      );
    },
  );
  if (r == null || !context.mounted) return;
  try {
    await ms.setStatusEmoji(url: r.isEmpty ? null : r);
    if (context.mounted) context.msToast(r.isEmpty ? tr('Статус убран', 'Status removed') : tr('Эмодзи-статус установлен', 'Emoji status set'), icon: Icons.auto_awesome_rounded);
  } catch (e) {
    if (context.mounted) context.msToast(errorText(e));
  }
}
