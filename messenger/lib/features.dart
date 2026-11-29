import 'package:flutter/material.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _accent = Color(0xffe3183f);
const _card = Color(0xff17171a);
final _db = Supabase.instance.client;

class ChatFolderStrip extends StatelessWidget {
  const ChatFolderStrip({super.key, required this.selectedId, required this.onSelected});
  final String? selectedId;
  final void Function(String? id, List<String>? conversationIds) onSelected;

  @override
  Widget build(BuildContext context) => FutureBuilder<List<Map<String, dynamic>>>(
        future: _db.from('messenger_folders').select('id,name,conversation_ids').eq('owner_id', _db.auth.currentUser!.id).order('created_at'),
        builder: (context, snapshot) {
          final folders = snapshot.data ?? const <Map<String, dynamic>>[];
          return SizedBox(
            height: 54,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(label: const Text('Все'), selected: selectedId == null, onSelected: (_) => onSelected(null, null)),
                ),
                ...folders.map((folder) {
                  final ids = (folder['conversation_ids'] as List? ?? const []).map((id) => id.toString()).toList();
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(folder['name'].toString()),
                      selected: selectedId == folder['id'],
                      onSelected: (_) => onSelected(folder['id'].toString(), ids),
                    ),
                  );
                }),
              ],
            ),
          );
        },
      );
}

class FolderSheet extends StatefulWidget {
  const FolderSheet({super.key, this.conversationId});
  final String? conversationId;
  @override
  State<FolderSheet> createState() => _FolderSheetState();
}

class _FolderSheetState extends State<FolderSheet> {
  final name = TextEditingController();
  late Future<List<Map<String, dynamic>>> folders;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    folders = _db.from('messenger_folders').select('id,name,conversation_ids').eq('owner_id', _db.auth.currentUser!.id).order('created_at');
  }

  Future<void> _toggle(Map<String, dynamic> folder) async {
    final id = widget.conversationId;
    if (id == null) return;
    final ids = (folder['conversation_ids'] as List? ?? const []).map((x) => x.toString()).toSet();
    if (!ids.add(id)) ids.remove(id);
    await _db.from('messenger_folders').update({'conversation_ids': ids.toList()}).eq('id', folder['id']);
    if (mounted) setState(_load);
  }

  Future<void> _create() async {
    final text = name.text.trim();
    if (text.isEmpty) return;
    final id = _db.auth.currentUser!.id;
    final conversationIds = widget.conversationId == null ? <String>[] : [widget.conversationId!];
    await _db.from('messenger_folders').insert({'owner_id': id, 'name': text, 'conversation_ids': conversationIds});
    name.clear();
    if (mounted) setState(_load);
  }

  @override
  Widget build(BuildContext context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(widget.conversationId == null ? 'Папки чатов' : 'Добавить чат в папку', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
              const SizedBox(height: 10),
              FutureBuilder<List<Map<String, dynamic>>>(
                future: folders,
                builder: (context, snapshot) {
                  if (!snapshot.hasData) return const Padding(padding: EdgeInsets.all(12), child: Center(child: CircularProgressIndicator(color: _accent)));
                  if (snapshot.data!.isEmpty) return const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Text('Папок пока нет'));
                  return Flexible(
                    child: ListView(
                      shrinkWrap: true,
                      children: snapshot.data!.map((folder) {
                        final ids = (folder['conversation_ids'] as List? ?? const []).map((x) => x.toString());
                        final contains = widget.conversationId != null && ids.contains(widget.conversationId);
                        return ListTile(
                          leading: Icon(contains ? Icons.folder : Icons.folder_outlined, color: _accent),
                          title: Text(folder['name'].toString()),
                          trailing: widget.conversationId == null ? const Icon(Icons.chevron_right) : Checkbox(value: contains, onChanged: (_) => _toggle(folder)),
                          onTap: widget.conversationId == null ? null : () => _toggle(folder),
                        );
                      }).toList(),
                    ),
                  );
                },
              ),
              const SizedBox(height: 8),
              TextField(controller: name, decoration: const InputDecoration(labelText: 'Название новой папки')),
              const SizedBox(height: 8),
              FilledButton(onPressed: _create, child: const Text('Создать папку')),
            ],
          ),
        ),
      );
}

class MessagePackSheet extends StatelessWidget {
  const MessagePackSheet({super.key, required this.onEmoji, required this.onSticker});
  final ValueChanged<String> onEmoji;
  final void Function(String path, String label) onSticker;

  static const standardEmoji = ['😀','😁','😂','🥰','😍','😘','😊','😉','😭','😎','🤔','😴','🥳','😡','👍','👎','👏','🙏','❤️','💔','🔥','✨','🎉','🌹','🐱','🐶','☀️','🌙','✅','⭐'];

  @override
  Widget build(BuildContext context) => SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * .62,
          child: FutureBuilder<List<Map<String, dynamic>>>(
            future: _db.from('messenger_packs').select('id,title,kind,items').order('created_at', ascending: false),
            builder: (context, snapshot) {
              final packs = snapshot.data ?? const <Map<String, dynamic>>[];
              final emojiPacks = packs.where((pack) => pack['kind'] == 'emoji');
              final stickerPacks = packs.where((pack) => pack['kind'] == 'sticker');
              return DefaultTabController(
                length: 3,
                child: Column(
                  children: [
                    const TabBar(tabs: [Tab(text: 'Эмодзи'), Tab(text: 'Мои эмодзи'), Tab(text: 'Стикеры')]),
                    Expanded(
                      child: TabBarView(
                        children: [
                          GridView.count(
                            padding: const EdgeInsets.all(14),
                            crossAxisCount: 7,
                            children: standardEmoji.map((emoji) => InkWell(onTap: () => onEmoji(emoji), child: Center(child: Text(emoji, style: const TextStyle(fontSize: 26))))).toList(),
                          ),
                          snapshot.hasError
                              ? const Center(child: Text('Не удалось загрузить наборы'))
                              : ListView(children: emojiPacks.expand((pack) {
                                  final items = pack['items'] as List? ?? const [];
                                  return [
                                    ListTile(title: Text(pack['title'].toString()), subtitle: const Text('Набор Premium')),
                                    Padding(
                                      padding: const EdgeInsets.symmetric(horizontal: 12),
                                      child: Wrap(spacing: 8, children: items.map((item) => ActionChip(label: Text(item.toString(), style: const TextStyle(fontSize: 22)), onPressed: () => onEmoji(item.toString()))).toList()),
                                    ),
                                  ];
                                }).toList()),
                          snapshot.hasError
                              ? const Center(child: Text('Не удалось загрузить стикеры'))
                              : ListView(children: stickerPacks.expand((pack) {
                                  final items = pack['items'] as List? ?? const [];
                                  return [
                                    ListTile(title: Text(pack['title'].toString()), subtitle: const Text('Стикеры Premium')),
                                    Padding(
                                      padding: const EdgeInsets.symmetric(horizontal: 12),
                                      child: Wrap(
                                        spacing: 8,
                                        children: items.whereType<Map>().map((item) => ActionChip(
                                          avatar: const Icon(Icons.sticky_note_2_outlined, size: 18),
                                          label: Text(item['name']?.toString() ?? 'Стикер'),
                                          onPressed: () => onSticker(item['path'].toString(), item['name']?.toString() ?? 'Стикер'),
                                        )).toList(),
                                      ),
                                    ),
                                  ];
                                }).toList()),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      );
}

class PackCreator {
  static Future<void> open(BuildContext context, {required String ownerId, required bool stickers}) async {
    final title = TextEditingController();
    final emojiText = TextEditingController();
    final stickerItems = <Map<String, String>>[];
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: Text(stickers ? 'Набор стикеров Premium' : 'Набор эмодзи Premium'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: title, decoration: const InputDecoration(labelText: 'Название набора')),
              if (!stickers)
                TextField(controller: emojiText, decoration: const InputDecoration(labelText: 'Эмодзи через пробел'), maxLines: 3)
              else ...[
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  icon: const Icon(Icons.add_photo_alternate_outlined),
                  label: const Text('Добавить стикеры'),
                  onPressed: () async {
                    final images = await ImagePicker().pickMultiImage(imageQuality: 90);
                    for (final image in images) {
                      final cropped = await ImageCropper().cropImage(
                        sourcePath: image.path,
                        uiSettings: [AndroidUiSettings(toolbarTitle: 'Стикер', toolbarColor: _accent, toolbarWidgetColor: Colors.white), IOSUiSettings(title: 'Стикер')],
                      );
                      if (cropped == null) continue;
                      final bytes = await cropped.readAsBytes();
                      if (bytes.length > 3 * 1024 * 1024) continue;
                      final path = '$ownerId/packs/${DateTime.now().microsecondsSinceEpoch}_${image.name}.jpg';
                      await _db.storage.from('messenger-media').uploadBinary(path, bytes, fileOptions: const FileOptions(contentType: 'image/jpeg'));
                      stickerItems.add({'name': image.name, 'path': path});
                      setState(() {});
                    }
                  },
                ),
                ...stickerItems.map((item) => ListTile(leading: const Icon(Icons.sticky_note_2_outlined), title: Text(item['name']!), dense: true)),
                const Text('Каждый стикер до 3 МБ. Стикеры доступны только в сообщениях.'),
              ],
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Отмена')),
            FilledButton(
              onPressed: () async {
                final items = stickers ? stickerItems : emojiText.text.trim().split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
                if (title.text.trim().isEmpty || items.isEmpty) return;
                try {
                  await _db.from('messenger_packs').insert({'owner_id': ownerId, 'title': title.text.trim(), 'kind': stickers ? 'sticker' : 'emoji', 'items': items});
                  if (dialogContext.mounted) Navigator.pop(dialogContext);
                } catch (error) {
                  if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$error')));
                }
              },
              child: const Text('Сохранить'),
            ),
          ],
        ),
      ),
    );
  }
}
