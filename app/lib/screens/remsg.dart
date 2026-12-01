import 'dart:math' as math;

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
  String _filter = 'Все';

  Future<List<_ChatSummary>> _loadChats() async {
    final uid = _db.auth.currentUser!.id;
    final memberships = await _db.from('remsg_members').select('conversation_id').eq('user_id', uid);
    final ids = memberships.map((e) => e['conversation_id'].toString()).toList();
    if (ids.isEmpty) return [];
    final conversations = await _db.from('remsg_conversations')
        .select('id,title,kind,updated_at').inFilter('id', ids).order('updated_at', ascending: false);
    final memberRows = await _db.from('remsg_members')
        .select('conversation_id,user_id').inFilter('conversation_id', ids);
    final peerIds = memberRows.map((m) => m['user_id'].toString()).where((id) => id != uid).toSet().toList();
    final profileRows = peerIds.isEmpty ? <dynamic>[] : await _db.from('profiles').select('*').inFilter('id', peerIds);
    final profilesById = {for (final row in profileRows) row['id'].toString(): Profile.fromJson(Map<String, dynamic>.from(row))};
    final latestRows = await _db.from('remsg_messages').select('id,conversation_id,body,created_at,sender_id')
        .inFilter('conversation_id', ids).order('created_at', ascending: false).limit(ids.length * 2);
    final latestByChat = <String, Map<String, dynamic>>{};
    for (final row in latestRows) { latestByChat.putIfAbsent(row['conversation_id'].toString(), () => Map<String, dynamic>.from(row)); }
    final friends = context.store.friends;
    return conversations.map((raw) {
      final id = raw['id'].toString();
      final otherId = memberRows
          .where((m) => m['conversation_id'] == id && m['user_id'] != uid)
          .map((m) => m['user_id'].toString()).firstOrNull;
      final member = memberRows.where((m) => m['conversation_id'] == id && m['user_id'] != uid).firstOrNull;
      final peer = profilesById[otherId] ?? friends.where((f) => f.id == otherId).firstOrNull;
      final title = (raw['title'] as String?)?.trim() ?? '';
      final latest = latestByChat[id];
      final latestAt = DateTime.tryParse(latest?['created_at']?.toString() ?? '');
      final updated = latestAt ?? DateTime.tryParse(raw['updated_at']?.toString() ?? '') ?? DateTime.now();
      return _ChatSummary(
        id: id,
        title: title.isNotEmpty ? title : (peer?.displayName ?? 'Личный чат'),
        subtitle: latest?['body']?.toString() ?? (peer == null ? 'Личный чат' : '@' + peer.nickname),
        avatar: peer?.initials ?? 'R',
        avatarUrl: peer?.avatarUrl,
        kind: raw['kind']?.toString() ?? 'direct',
        updatedAt: updated,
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
      builder: (_) => _RemsgChatPage(conversationId: id, title: friend?.displayName ?? 'Чат', avatarUrl: friend?.avatarUrl),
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
                    leading: _RemsgAvatar(label: friend.initials, imageUrl: friend.avatarUrl, size: 48),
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
          Expanded(child: Row(children: [
            IconButton(onPressed: () => _showMessengerSettings(context), padding: EdgeInsets.zero, constraints: const BoxConstraints(minWidth: 30, minHeight: 36), icon: const Icon(Icons.menu_rounded, color: Color(0xFF2878F0), size: 25)),
            const SizedBox(width: 14),
            Text('REMsg', style: TextStyle(fontSize: 25, letterSpacing: -.7, fontWeight: FontWeight.w900, color: context.ink)),
          ])),
          IconButton.filled(onPressed: _showFriends, style: IconButton.styleFrom(backgroundColor: const Color(0xFF2878F0), foregroundColor: Colors.white), icon: const Icon(Icons.add_rounded)),
        ]),
      ),
      Padding(padding: const EdgeInsets.fromLTRB(18, 8, 18, 10), child: TextField(
        controller: _searchController,
        onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
        decoration: InputDecoration(hintText: 'Поиск', prefixIcon: const Icon(Icons.search_rounded), filled: true,
          fillColor: context.card, contentPadding: const EdgeInsets.symmetric(vertical: 0),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide.none),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide.none)),
      )),
      SizedBox(height: 40, child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 18), children: [
        for (final item in ['Все', 'Личные', 'Группы'])
          Padding(padding: const EdgeInsets.only(right: 8), child: ChoiceChip(
            label: Text(item), selected: _filter == item,
            onSelected: (_) => setState(() => _filter = item),
            selectedColor: const Color(0xFF0878F9), backgroundColor: context.card,
            side: BorderSide.none, shape: const StadiumBorder(),
            labelStyle: TextStyle(color: _filter == item ? Colors.white : context.muted, fontWeight: FontWeight.w700),
          )),
      ])),
      const SizedBox(height: 5),
      Expanded(child: RefreshIndicator(
      onRefresh: () async => setState(() => _chats = _loadChats()),
      child: FutureBuilder<List<_ChatSummary>>(
        future: _chats,
        builder: (context, snapshot) {
          if (snapshot.hasError) return ListView(children: [
            Padding(padding: const EdgeInsets.all(24), child: Text('Не удалось загрузить чаты: ' + snapshot.error.toString())),
          ]);
          if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
          final visibleChats = snapshot.data!.where((chat) {
            final searchMatch = _query.isEmpty || chat.title.toLowerCase().contains(_query) || chat.subtitle.toLowerCase().contains(_query);
            final typeMatch = _filter == 'Все' || (_filter == 'Личные' && chat.kind == 'direct') || (_filter == 'Группы' && chat.kind != 'direct');
            return searchMatch && typeMatch;
          }).toList();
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
                  _RemsgAvatar(label: chat.avatar, imageUrl: chat.avatarUrl, size: 56),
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
      Container(
        decoration: BoxDecoration(color: context.card, border: Border(top: BorderSide(color: context.line.withValues(alpha: .6)))),
        padding: const EdgeInsets.fromLTRB(8, 7, 8, 4),
        child: SafeArea(top: false, child: Row(children: [
          _ReMsgTab(icon: Icons.chat_bubble_rounded, label: 'Чаты', selected: true, onTap: () {}),
          _ReMsgTab(icon: Icons.people_alt_outlined, label: 'Контакты', onTap: _showFriends),
          _ReMsgTab(icon: Icons.settings_outlined, label: 'Настройки', onTap: () => _showMessengerSettings(context)),
        ])),
      ),
    ])),
  );
}

class _ChatSummary {
  const _ChatSummary({required this.id, required this.title, required this.subtitle, required this.avatar, this.avatarUrl, this.kind = 'direct', required this.updatedAt});
  final String id, title, subtitle, avatar, kind;
  final String? avatarUrl;
  final DateTime updatedAt;
}

class _RemsgChatPage extends StatefulWidget {
  const _RemsgChatPage({required this.conversationId, required this.title, this.avatarUrl});
  final String conversationId;
  final String title;
  final String? avatarUrl;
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
  Profile? _peer;

  @override
  void initState() {
    super.initState();
    _loadPeer();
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

  Future<void> _loadPeer() async {
    try {
      final uid = _db.auth.currentUser?.id;
      final rows = await _db.from('remsg_members').select('user_id').eq('conversation_id', widget.conversationId);
      final otherId = rows.where((r) => r['user_id'] != uid).map((r) => r['user_id'].toString()).firstOrNull;
      if (otherId == null) return;
      final raw = await _db.from('profiles').select('*').eq('id', otherId).maybeSingle();
      if (mounted && raw != null) setState(() => _peer = Profile.fromJson(Map<String, dynamic>.from(raw)));
    } catch (_) { /* Keep the fallback identity if profile lookup is unavailable. */ }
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
        toolbarHeight: 72,
        backgroundColor: context.card, elevation: 0, surfaceTintColor: Colors.transparent,
        leading: IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Color(0xFF2878F0), size: 19)),
        titleSpacing: 0,
        title: Row(children: [
          _RemsgAvatar(label: _peer?.initials ?? widget.title, imageUrl: _peer?.avatarUrl ?? widget.avatarUrl, size: 43),
          const SizedBox(width: 10),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(_peer?.displayName ?? widget.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            Text(_peer == null ? 'Профиль собеседника' : '@${_peer!.nickname}', style: const TextStyle(fontSize: 11, color: Color(0xFF2878F0))),
          ])),
        ]),
        actions: [IconButton(onPressed: () {}, icon: const Icon(Icons.call_outlined, color: Color(0xFF2878F0))), IconButton(onPressed: () {}, icon: const Icon(Icons.more_horiz_rounded, color: Color(0xFF2878F0)))],
      ),
      body: Column(children: [
        Expanded(
          child: CustomPaint(
            painter: _ChatWallpaperPainter(dark: context.isDark),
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
                            return TweenAnimationBuilder<double>(
                              key: ValueKey(message['id']), tween: Tween(begin: .94, end: 1), duration: const Duration(milliseconds: 220),
                              curve: Curves.easeOutCubic,
                              builder: (context, scale, child) => Transform.scale(scale: scale, alignment: mine ? Alignment.centerRight : Alignment.centerLeft, child: child),
                              child: Align(
                              alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
                              child: Container(
                                constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * .80),
                                margin: const EdgeInsets.only(bottom: 7),
                                padding: const EdgeInsets.fromLTRB(14, 10, 11, 7),
                                decoration: BoxDecoration(
                                  gradient: mine ? const LinearGradient(colors: [Color(0xFF4095FF), Color(0xFF2878F0)]) : null,
                                  color: mine ? null : context.card,
                                  borderRadius: BorderRadius.only(topLeft: const Radius.circular(19), topRight: const Radius.circular(19), bottomLeft: Radius.circular(mine ? 19 : 6), bottomRight: Radius.circular(mine ? 6 : 19)),
                                  boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .045), blurRadius: 9, offset: const Offset(0, 3))],
                                ),
                                child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                                  Align(alignment: Alignment.centerLeft, child: Text(message['body'].toString(), style: TextStyle(color: mine ? Colors.white : context.ink, fontSize: 15, height: 1.32))),
                                  const SizedBox(height: 4),
                                  Row(mainAxisSize: MainAxisSize.min, children: [
                                    Text(_clock(DateTime.tryParse(message['created_at'].toString())?.toLocal() ?? DateTime.now()), style: TextStyle(fontSize: 10, color: mine ? Colors.white70 : context.muted)),
                                    if (mine) ...[const SizedBox(width: 3), const Icon(Icons.done_all_rounded, size: 14, color: Color(0xFFDCEEFF))],
                                  ]),
                                ]),
                              ),
                            ));
                          },
                        ),
        ),
        ),
        AnimatedPadding(
          duration: const Duration(milliseconds: 180), curve: Curves.easeOut,
          padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
          child: Container(color: context.card, child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(9, 8, 9, 8),
              child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                IconButton(onPressed: () => ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Вложения появятся в следующем обновлении.'))), icon: Icon(Icons.attach_file_rounded, color: context.muted, size: 25)),
                Expanded(child: Container(
                  decoration: BoxDecoration(color: context.isDark ? const Color(0xFF202A3A) : const Color(0xFFF1F4F9), borderRadius: BorderRadius.circular(25)),
                  child: TextField(controller: _controller, minLines: 1, maxLines: 5, textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(hintText: 'Сообщение…', border: InputBorder.none, contentPadding: EdgeInsets.symmetric(horizontal: 17, vertical: 12)),
                    onSubmitted: (_) => _send()),
                )),
                const SizedBox(width: 7),
                IconButton.filled(onPressed: _sending ? null : _send,
                  style: IconButton.styleFrom(backgroundColor: const Color(0xFF0878F9), foregroundColor: Colors.white, fixedSize: const Size(42, 42)),
                  icon: _sending ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Icon(Icons.arrow_upward_rounded, size: 23)),
              ]),
            ),
          )),
        ),
      ]),
    );
  }
}

class _RemsgAvatar extends StatelessWidget {
  const _RemsgAvatar({required this.label, this.imageUrl, this.size = 46});
  final String label;
  final String? imageUrl;
  final double size;
  @override
  Widget build(BuildContext context) => Container(
    width: size, height: size,
    decoration: BoxDecoration(shape: BoxShape.circle, gradient: const LinearGradient(colors: [Color(0xFF73B7FF), Color(0xFF2878F0)]),
      boxShadow: [BoxShadow(color: const Color(0xFF2878F0).withValues(alpha: .14), blurRadius: 9, offset: const Offset(0, 3))]),
    clipBehavior: Clip.antiAlias,
    child: imageUrl != null && imageUrl!.isNotEmpty
      ? Image.network(imageUrl!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => _initial())
      : _initial(),
  );
  Widget _initial() => Center(child: Text(label.isEmpty ? 'R' : String.fromCharCode(label.runes.first).toUpperCase(), style: TextStyle(color: Colors.white, fontSize: size * .38, fontWeight: FontWeight.w800)));
}

class _ReMsgTab extends StatelessWidget {
  const _ReMsgTab({required this.icon, required this.label, required this.onTap, this.selected = false});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool selected;
  @override
  Widget build(BuildContext context) => Expanded(child: InkWell(
    onTap: onTap, borderRadius: BorderRadius.circular(14),
    child: Padding(padding: const EdgeInsets.symmetric(vertical: 5), child: Column(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, size: 22, color: selected ? const Color(0xFF0878F9) : context.muted),
      const SizedBox(height: 3),
      Text(label, style: TextStyle(fontSize: 10.5, fontWeight: selected ? FontWeight.w800 : FontWeight.w600, color: selected ? const Color(0xFF0878F9) : context.muted)),
    ])),
  ));
}

void _showMessengerSettings(BuildContext context) {
  showModalBottomSheet<void>(context: context, showDragHandle: true, backgroundColor: context.card,
    builder: (_) => SafeArea(child: Padding(padding: const EdgeInsets.fromLTRB(20, 8, 20, 28), child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('Настройки REMsg', style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800)),
      const SizedBox(height: 12),
      const ListTile(leading: Icon(Icons.notifications_none_rounded), title: Text('Уведомления')),
      const ListTile(leading: Icon(Icons.lock_outline_rounded), title: Text('Конфиденциальность')),
      const ListTile(leading: Icon(Icons.palette_outlined), title: Text('Оформление')),
    ]))));
}

class _ChatWallpaperPainter extends CustomPainter {
  const _ChatWallpaperPainter({required this.dark});
  final bool dark;
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final bg = Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter,
      colors: dark ? const [Color(0xFF18283F), Color(0xFF101522)] : const [Color(0xFFDCEEFF), Color(0xFFF1F6FF)]).createShader(rect);
    canvas.drawRect(rect, bg);
    final line = Paint()..color = (dark ? Colors.white : const Color(0xFF438DD8)).withValues(alpha: dark ? .045 : .075)
      ..style = PaintingStyle.stroke..strokeWidth = 1.15;
    for (double y = 18; y < size.height + 35; y += 86) {
      for (double x = 14 + ((y ~/ 86).isEven ? 0 : 42); x < size.width + 30; x += 84) {
        final cx = x + 17 * math.sin(y / 53), cy = y + 13 * math.cos(x / 47);
        canvas.drawCircle(Offset(cx, cy), 7, line);
        final heart = Path()..moveTo(cx + 18, cy + 5)..cubicTo(cx + 4, cy - 8, cx + 7, cy - 18, cx + 18, cy - 10)..cubicTo(cx + 29, cy - 18, cx + 32, cy - 8, cx + 18, cy + 5);
        canvas.drawPath(heart, line);
        canvas.drawArc(Rect.fromCenter(center: Offset(cx + 46, cy + 19), width: 15, height: 15), .2, 4.7, false, line);
      }
    }
  }
  @override
  bool shouldRepaint(covariant _ChatWallpaperPainter oldDelegate) => oldDelegate.dark != dark;
}

String _clock(DateTime date) =>
    date.hour.toString().padLeft(2, '0') + ':' + date.minute.toString().padLeft(2, '0');
