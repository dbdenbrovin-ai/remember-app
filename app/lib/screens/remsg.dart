import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models.dart';
import '../theme.dart';
import '../widgets/common.dart';

const _remsgAccent = Color(0xFFE3183F);
const _remsgTermsVersion = 'remsg-beta-1';

class RemsgScreen extends StatefulWidget {
  const RemsgScreen({super.key});
  @override
  State<RemsgScreen> createState() => _RemsgScreenState();
}

class _RemsgScreenState extends State<RemsgScreen> {
  final _db = Supabase.instance.client;
  late Future<bool> _accepted = _checkAcceptance();

  Future<bool> _checkAcceptance() async {
    final uid = _db.auth.currentUser?.id;
    if (uid == null) return false;
    final row = await _db.from('remsg_terms_acceptances')
        .select('terms_version').eq('user_id', uid).maybeSingle();
    return row?['terms_version'] == _remsgTermsVersion;
  }

  Future<void> _acceptTerms() async {
    final uid = _db.auth.currentUser?.id;
    if (uid == null) return;
    await _db.from('remsg_terms_acceptances').upsert({
      'user_id': uid,
      'terms_version': _remsgTermsVersion,
    }, onConflict: 'user_id');
    if (mounted) setState(() => _accepted = Future.value(true));
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<bool>(
    future: _accepted,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return Scaffold(
          appBar: AppBar(title: const Text('REMsg')),
          body: Center(child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Text('Не удалось проверить согласие с условиями.'),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: () => setState(() => _accepted = _checkAcceptance()),
                child: const Text('Повторить'),
              ),
            ]),
          )),
        );
      }
      if (!snapshot.hasData) return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
      return snapshot.data!
          ? const _RemsgChatsPage()
          : _RemsgTermsPage(onAccept: _acceptTerms);
    },
  );
}

class _RemsgTermsPage extends StatefulWidget {
  const _RemsgTermsPage({required this.onAccept});
  final Future<void> Function() onAccept;
  @override
  State<_RemsgTermsPage> createState() => _RemsgTermsPageState();
}

class _RemsgTermsPageState extends State<_RemsgTermsPage> {
  bool _checked = false;
  bool _busy = false;
  String? _error;

  Future<void> _continue() async {
    if (!_checked || _busy) return;
    setState(() { _busy = true; _error = null; });
    try {
      await widget.onAccept();
    } catch (_) {
      if (mounted) setState(() => _error = 'Не удалось сохранить согласие. Проверьте подключение и повторите.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('REMsg · условия')),
    body: SafeArea(child: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Icon(Icons.forum_rounded, color: _remsgAccent, size: 54),
        const SizedBox(height: 12),
        Text('Перед началом', style: TextStyle(fontSize: 25, fontWeight: FontWeight.w800, color: context.ink)),
        const SizedBox(height: 8),
        Text('REMsg — тестовая функция обмена сообщениями внутри Remember!.', style: TextStyle(color: context.muted)),
        const SizedBox(height: 18),
        const _TermsSection(title: '1. Общение', body: 'Вы отвечаете за сообщения и материалы, которые отправляете. Запрещены угрозы, травля, незаконный контент, спам и нарушение прав других людей.'),
        const _TermsSection(title: '2. Данные и приватность', body: 'Сообщения и сведения о чатах обрабатываются сервером Remember! на базе Supabase и доступны участникам соответствующего чата. Не отправляйте пароли, платёжные данные и другую информацию, которую не хотите раскрывать собеседникам.'),
        const _TermsSection(title: '3. Защита сообщений', body: 'Передача данных защищается средствами соединения. В этой тестовой версии сквозное шифрование (E2EE) не реализовано: не считайте переписку секретным хранилищем.'),
        const _TermsSection(title: '4. Тестовый режим', body: 'Функция предоставляется для тестирования. Возможны ошибки, перерывы в работе и изменение функциональности. Не используйте её как единственное место хранения важных сведений.'),
        const _TermsSection(title: '5. Удаление и поддержка', body: 'Не отправляйте контент, который не имеете права распространять. При обнаружении проблемы прекратите использование функции и сообщите разработчику Remember!.'),
        const SizedBox(height: 10),
        CheckboxListTile(
          value: _checked,
          onChanged: (v) => setState(() => _checked = v == true),
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          title: const Text('Я прочитал(а) и принимаю условия использования REMsg и уведомление о данных.'),
        ),
        if (_error != null) Text(_error!, style: const TextStyle(color: Colors.red)),
        const SizedBox(height: 8),
        FilledButton(
          onPressed: _checked && !_busy ? _continue : null,
          child: _busy
              ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
              : const Text('Принять и продолжить'),
        ),
        const SizedBox(height: 12),
        Text('Условия тестовой версии. Перед публичным запуском требуется юридическая и privacy-проверка.', style: TextStyle(fontSize: 12, color: context.muted)),
      ],
    )),
  );
}

class _TermsSection extends StatelessWidget {
  const _TermsSection({required this.title, required this.body});
  final String title;
  final String body;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: SoftCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(title, style: TextStyle(fontWeight: FontWeight.w800, color: context.ink)),
      const SizedBox(height: 6),
      Text(body, style: TextStyle(height: 1.4, color: context.muted)),
    ])),
  );
}

class _RemsgChatsPage extends StatefulWidget {
  const _RemsgChatsPage();
  @override
  State<_RemsgChatsPage> createState() => _RemsgChatsPageState();
}

class _RemsgChatsPageState extends State<_RemsgChatsPage> {
  final _db = Supabase.instance.client;
  late Future<List<_ChatSummary>> _chats = _loadChats();
  final _searchController = TextEditingController();
  String _query = '';

  Future<List<_ChatSummary>> _loadChats() async {
    final uid = _db.auth.currentUser!.id;
    final memberships = await _db.from('remsg_members').select('conversation_id').eq('user_id', uid);
    final ids = memberships.map((e) => e['conversation_id'].toString()).toList();
    if (ids.isEmpty) return [];
    final conversations = await _db.from('remsg_conversations')
        .select('id,title,updated_at').inFilter('id', ids).order('updated_at', ascending: false);
    final memberRows = await _db.from('remsg_members')
        .select('conversation_id,user_id').inFilter('conversation_id', ids);
    final friends = context.store.friends;
    return conversations.map((raw) {
      final id = raw['id'].toString();
      final otherId = memberRows
          .where((m) => m['conversation_id'] == id && m['user_id'] != uid)
          .map((m) => m['user_id'].toString()).firstOrNull;
      final friend = friends.where((f) => f.id == otherId).firstOrNull;
      final title = (raw['title'] as String?)?.trim() ?? '';
      return _ChatSummary(
        id: id,
        title: title.isNotEmpty ? title : (friend?.displayName ?? 'Личный чат'),
        subtitle: friend == null ? 'Чат REMsg' : '@' + friend.nickname,
        avatar: friend?.initials ?? 'R',
        updatedAt: DateTime.tryParse(raw['updated_at']?.toString() ?? '') ?? DateTime.now(),
      );
    }).toList();
  }

  Future<void> _startChat(Profile friend) async {
    final uid = _db.auth.currentUser!.id;
    try {
      final mine = await _db.from('remsg_members').select('conversation_id').eq('user_id', uid);
      final ids = mine.map((e) => e['conversation_id'].toString()).toList();
      if (ids.isNotEmpty) {
        final theirs = await _db.from('remsg_members').select('conversation_id')
            .eq('user_id', friend.id).inFilter('conversation_id', ids);
        if (theirs.isNotEmpty) {
          final existingId = theirs.first['conversation_id'].toString();
          final existing = await _db.from('remsg_conversations')
              .select('id,kind').eq('id', existingId).maybeSingle();
          if (existing?['kind'] == 'direct') {
            if (mounted) Navigator.pop(context);
            _openChat(existingId, friend);
            return;
          }
        }
      }
      final created = await _db.from('remsg_conversations').insert({
        'kind': 'direct', 'title': '', 'owner_id': uid,
      }).select('id').single();
      final conversationId = created['id'].toString();
      await _db.from('remsg_members').insert([
        {'conversation_id': conversationId, 'user_id': uid},
        {'conversation_id': conversationId, 'user_id': friend.id},
      ]);
      if (mounted) {
        Navigator.pop(context);
        _openChat(conversationId, friend);
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось открыть чат: ' + e.toString())),
      );
    }
  }

  void _openChat(String id, Profile? friend) {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => _RemsgChatPage(conversationId: id, title: friend?.displayName ?? 'REMsg'),
    )).then((_) {
      if (mounted) setState(() => _chats = _loadChats());
    });
  }

  void _showFriends() {
    final friends = context.store.friends;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (_) => SafeArea(
        child: friends.isEmpty
            ? const Padding(padding: EdgeInsets.all(28), child: Text('Сначала добавьте друзей в Remember! — здесь появятся люди, с которыми можно начать чат.'))
            : ListView(shrinkWrap: true, children: [
                const ListTile(title: Text('Новый чат')),
                for (final friend in friends)
                  ListTile(
                    leading: CircleAvatar(child: Text(friend.initials)),
                    title: Text(friend.displayName),
                    subtitle: Text('@' + friend.nickname),
                    onTap: () => _startChat(friend),
                  ),
              ]),
      ),
    );
  }

  @override
  void dispose() { _searchController.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.isDark ? const Color(0xFF101522) : const Color(0xFFF4F7FC),
    body: SafeArea(child: Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 16, 8),
        child: Row(children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('REMsg', style: TextStyle(fontSize: 30, letterSpacing: -.8, fontWeight: FontWeight.w900, color: context.ink)),
            Text('Ваши разговоры', style: TextStyle(fontSize: 13, color: context.muted)),
          ])),
          IconButton.filled(onPressed: _showFriends, style: IconButton.styleFrom(backgroundColor: const Color(0xFF2878F0), foregroundColor: Colors.white), icon: const Icon(Icons.edit_rounded)),
        ]),
      ),
      Padding(padding: const EdgeInsets.fromLTRB(18, 8, 18, 12), child: TextField(
        controller: _searchController,
        onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
        decoration: InputDecoration(hintText: 'Поиск', prefixIcon: const Icon(Icons.search_rounded), filled: true,
          fillColor: context.card, contentPadding: const EdgeInsets.symmetric(vertical: 0),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide.none),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide.none)),
      )),
      Expanded(child: RefreshIndicator(
      onRefresh: () async => setState(() => _chats = _loadChats()),
      child: FutureBuilder<List<_ChatSummary>>(
        future: _chats,
        builder: (context, snapshot) {
          if (snapshot.hasError) return ListView(children: [
            Padding(padding: const EdgeInsets.all(24), child: Text('Не удалось загрузить чаты: ' + snapshot.error.toString())),
          ]);
          if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
          final visibleChats = snapshot.data!.where((chat) => _query.isEmpty || chat.title.toLowerCase().contains(_query) || chat.subtitle.toLowerCase().contains(_query)).toList();
          if (visibleChats.isEmpty) return ListView(children: [
            const SizedBox(height: 90),
            Icon(Icons.forum_outlined, size: 62, color: context.muted),
            const SizedBox(height: 14),
            Center(child: Text('Пока нет сообщений', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: context.ink))),
            const SizedBox(height: 6),
            Center(child: Text('Начните переписку с другом из Remember!', style: TextStyle(color: context.muted))),
            const SizedBox(height: 16),
            Center(child: FilledButton.icon(onPressed: _showFriends, icon: const Icon(Icons.add), label: const Text('Новый чат'))),
          ]);
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 90),
            itemCount: visibleChats.length,
            separatorBuilder: (_, __) => Divider(height: 1, indent: 78, color: context.line.withValues(alpha: .55)),
            itemBuilder: (context, index) {
              final chat = visibleChats[index];
              return Material(color: Colors.transparent, child: InkWell(
                borderRadius: BorderRadius.circular(18), onTap: () => _openChat(chat.id, null),
                child: Padding(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 11), child: Row(children: [
                  Container(width: 56, height: 56, decoration: BoxDecoration(shape: BoxShape.circle,
                    gradient: const LinearGradient(colors: [Color(0xFF73B7FF), Color(0xFF2878F0)]),
                    boxShadow: [BoxShadow(color: const Color(0xFF2878F0).withValues(alpha: .18), blurRadius: 12, offset: const Offset(0, 4))]),
                    alignment: Alignment.center, child: Text(chat.avatar.isEmpty ? 'R' : chat.avatar[0].toUpperCase(), style: const TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800))),
                  const SizedBox(width: 13),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [Expanded(child: Text(chat.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: context.ink))),
                      Text(_clock(chat.updatedAt), style: TextStyle(fontSize: 11, color: context.muted))]),
                    const SizedBox(height: 5), Text(chat.subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: context.muted)),
                  ])),
                ])),
              ));
            },
          );
        },
      ),
      ),
      ),
    ])),
    floatingActionButton: FloatingActionButton(
      backgroundColor: const Color(0xFF2878F0), foregroundColor: Colors.white,
      onPressed: _showFriends, child: const Icon(Icons.chat_rounded),
    ),
  );
}

class _ChatSummary {
  const _ChatSummary({required this.id, required this.title, required this.subtitle, required this.avatar, required this.updatedAt});
  final String id, title, subtitle, avatar;
  final DateTime updatedAt;
}

class _RemsgChatPage extends StatefulWidget {
  const _RemsgChatPage({required this.conversationId, required this.title});
  final String conversationId;
  final String title;
  @override
  State<_RemsgChatPage> createState() => _RemsgChatPageState();
}

class _RemsgChatPageState extends State<_RemsgChatPage> {
  final _db = Supabase.instance.client;
  final _controller = TextEditingController();
  final _scroll = ScrollController();
  List<Map<String, dynamic>> _messages = [];
  RealtimeChannel? _channel;
  bool _loading = true;
  bool _sending = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
    _channel = _db.channel('remsg-' + widget.conversationId)
      ..onPostgresChanges(
        event: PostgresChangeEvent.insert,
        schema: 'public',
        table: 'remsg_messages',
        filter: PostgresChangeFilter(
          type: PostgresChangeFilterType.eq,
          column: 'conversation_id',
          value: widget.conversationId,
        ),
        callback: (_) => _load(),
      )
      ..subscribe();
  }

  Future<void> _load() async {
    try {
      final rows = await _db.from('remsg_messages')
          .select('id,sender_id,body,created_at')
          .eq('conversation_id', widget.conversationId).order('created_at', ascending: false);
      if (!mounted) return;
      setState(() {
        _messages = rows.map((e) => Map<String, dynamic>.from(e)).toList();
        _loading = false;
        _error = null;
      });
      // In a reversed chat list, offset zero is the bottom (latest message).
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) _scroll.jumpTo(0);
      });
    } catch (_) {
      if (mounted) setState(() { _loading = false; _error = 'Не удалось загрузить сообщения.'; });
    }
  }

  Future<void> _send() async {
    final body = _controller.text.trim();
    if (body.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      await _db.from('remsg_messages').insert({
        'conversation_id': widget.conversationId,
        'sender_id': _db.auth.currentUser!.id,
        'body': body,
      });
      _controller.clear();
      await _load();
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Не удалось отправить сообщение.')),
      );
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _scroll.dispose();
    final channel = _channel;
    if (channel != null) _db.removeChannel(channel);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final uid = _db.auth.currentUser?.id;
    return Scaffold(
      backgroundColor: context.isDark ? const Color(0xFF101522) : const Color(0xFFEAF3FF),
      appBar: AppBar(
        backgroundColor: context.card, elevation: 1, surfaceTintColor: Colors.transparent,
        leading: IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Color(0xFF2878F0), size: 19)),
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(widget.title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          const Text('REMsg', style: TextStyle(fontSize: 11, color: Color(0xFF2878F0))),
        ]),
        actions: [IconButton(onPressed: () {}, icon: const Icon(Icons.call_outlined, color: Color(0xFF2878F0))), IconButton(onPressed: () {}, icon: const Icon(Icons.more_horiz_rounded, color: Color(0xFF2878F0)))],
      ),
      body: Column(children: [
        Expanded(
          child: Container(
            decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter,
              colors: context.isDark ? [const Color(0xFF18283F), const Color(0xFF101522)] : [const Color(0xFFDCEEFF), const Color(0xFFF1F6FF)])),
            child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
                  ? Center(child: Text(_error!))
                  : _messages.isEmpty
                      ? Center(child: Text('Напишите первое сообщение', style: TextStyle(color: context.muted)))
                      : ListView.builder(
                          reverse: true,
                          controller: _scroll,
                          padding: const EdgeInsets.all(14),
                          itemCount: _messages.length,
                          itemBuilder: (context, index) {
                            final message = _messages[index];
                            final mine = message['sender_id'] == uid;
                            return Align(
                              alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
                              child: Container(
                                constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * .78),
                                margin: const EdgeInsets.only(bottom: 8),
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                decoration: BoxDecoration(
                                  gradient: mine ? const LinearGradient(colors: [Color(0xFF4095FF), Color(0xFF2878F0)]) : null,
                                  color: mine ? null : context.card,
                                  borderRadius: BorderRadius.only(topLeft: const Radius.circular(19), topRight: const Radius.circular(19), bottomLeft: Radius.circular(mine ? 19 : 6), bottomRight: Radius.circular(mine ? 6 : 19)),
                                  boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .045), blurRadius: 9, offset: const Offset(0, 3))],
                                ),
                                child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                                  Align(alignment: Alignment.centerLeft, child: Text(message['body'].toString(), style: TextStyle(color: mine ? Colors.white : context.ink, fontSize: 15, height: 1.32))),
                                  const SizedBox(height: 4),
                                  Text(_clock(DateTime.tryParse(message['created_at'].toString())?.toLocal() ?? DateTime.now()), style: TextStyle(fontSize: 10, color: mine ? Colors.white70 : context.muted)),
                                ]),
                              ),
                            );
                          },
                        ),
        ),
        ),
        Container(color: context.card, child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 9),
            child: Row(children: [
              Expanded(child: TextField(
                controller: _controller,
                minLines: 1,
                maxLines: 5,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  hintText: 'Сообщение…',
                  filled: true,
                  fillColor: context.isDark ? const Color(0xFF202A3A) : const Color(0xFFF1F4F9),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                ),
                onSubmitted: (_) => _send(),
              )),
              const SizedBox(width: 8),
              IconButton.filled(
                onPressed: _sending ? null : _send,
                style: IconButton.styleFrom(backgroundColor: const Color(0xFF2878F0), foregroundColor: Colors.white),
                icon: _sending
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.send_rounded),
              ),
            ]),
          ),
        )),
      ]),
    );
  }
}

String _clock(DateTime date) =>
    date.hour.toString().padLeft(2, '0') + ':' + date.minute.toString().padLeft(2, '0');
