// Логика мессенджера REMsg 2.0 на демо-сервере: отправка, офлайн-очередь, непрочитанные,
// реакции, уведомления, онбординг.

import 'package:flutter_test/flutter_test.dart';
import 'package:remember/messenger/controller.dart';
import 'package:remember/messenger/demo_backend.dart';
import 'package:remember/messenger/models.dart';
import 'package:remember/messenger/settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late DemoBackend be;
  late MsController ms;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    MsSettings.instance.resetForTest();
    be = DemoBackend();
    ms = MsController(be);
    await ms.start();
  });
  tearDown(() => ms.stop());

  test('стартует, грузит чаты, закреплённые сверху', () async {
    expect(ms.status, MsStatus.ready);
    expect(ms.chats, isNotEmpty);
    final sorted = ms.sortedChats;
    final firstUnpinned = sorted.indexWhere((c) => c.pinnedAt == null);
    expect(sorted.skip(firstUnpinned).every((c) => c.pinnedAt == null), isTrue);
    expect(ms.totalUnread, greaterThan(0));
  });

  test('отправка: sending → sent, без дублей', () async {
    await ms.openChat('d-anya');
    final before = ms.messagesFor('d-anya').length;
    await ms.send('d-anya', 'Привет!');
    final list = ms.messagesFor('d-anya');
    expect(list.length, before + 1);
    expect(list.where((m) => m.body == 'Привет!').length, 1);
    expect(ms.stateOf(list.firstWhere((m) => m.body == 'Привет!')), isNot(SendState.failed));
    expect(ms.pendingCount, 0);
  });

  test('офлайн: сообщение остаётся в очереди и уходит один раз', () async {
    await ms.openChat('d-dima');
    be.failSends = true;
    await ms.send('d-dima', 'офлайн');
    expect(ms.pendingCount, 1);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('remsg_outbox_me'), contains('офлайн'));
    be.failSends = false;
    await ms.flushOutbox();
    await ms.flushOutbox(); // повтор не должен дублировать
    expect(ms.pendingCount, 0);
    expect(be.msgs['d-dima']!.where((m) => m.body == 'офлайн').length, 1);
    expect(ms.messagesFor('d-dima').where((m) => m.body == 'офлайн').length, 1);
  });

  test('входящее: непрочитанное и баннер в приложении', () async {
    final banners = <MsBannerEvent>[];
    final sub = ms.banners.listen(banners.add);
    final before = ms.chats['d-katya']!.unread;
    be.simulateIncoming('d-katya', 'katya', 'Ты где?');
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(ms.chats['d-katya']!.unread, before + 1);
    expect(ms.chats['d-katya']!.lastPreview, 'Ты где?');
    expect(banners.single.text, 'Ты где?');
    await sub.cancel();
  });

  test('в фоне — системное уведомление, в заглушённом чате — тишина', () async {
    final calls = <String>[];
    ms.systemNotifier = ({required chatId, required title, required body, required badge, required sound, required vibrate}) async =>
        calls.add('$chatId|$title|$body');
    ms.foreground = false;
    be.simulateIncoming('d-katya', 'katya', 'Ау');
    be.simulateIncoming('g-altai', 'dima', 'В заглушённом');
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(calls.length, 1);
    expect(calls.single, startsWith('d-katya|'));
    expect(calls.single, endsWith('Ау'));
  });

  test('открытый чат: прочтение сбрасывает счётчик, нет баннера', () async {
    final banners = <MsBannerEvent>[];
    final sub = ms.banners.listen(banners.add);
    await ms.openChat('g-family');
    ms.markRead('g-family');
    await Future<void>.delayed(const Duration(milliseconds: 900));
    expect(ms.chats['g-family']!.unread, 0);
    be.simulateIncoming('g-family', 'mama', 'Ужин готов');
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(banners, isEmpty);
    await sub.cancel();
  });

  test('реакции: одна на пользователя, повторное нажатие снимает', () async {
    await ms.openChat('news');
    final post = ms.messagesFor('news').last;
    MsMessage cur() => ms.messagesFor('news').firstWhere((m) => m.id == post.id);
    String? mine() => cur().reactions.entries.where((e) => e.value.contains('me')).map((e) => e.key).singleOrNull;
    await ms.toggleReaction(post, '🔥');
    expect(mine(), '🔥');
    await ms.toggleReaction(cur(), '👍');
    expect(mine(), '👍');
    await ms.toggleReaction(cur(), '👍');
    expect(mine(), isNull);
  });

  test('подписчик канала не может писать', () async {
    final news = ms.chats['news']!;
    expect(news.kind, ChatKind.channel);
    expect(news.canPost, isFalse);
    expect(ms.chats['c-karmin']!.canPost, isTrue);
  });

  test('личный чат открывается без дублей', () async {
    final a = await ms.openDirect('lena');
    final b = await ms.openDirect('lena');
    expect(a, b);
    expect(ms.chats.values.where((c) => c.peerId == 'lena').length, 1);
  });

  test('онбординг: импорт из Remember, @username неизменен', () async {
    final b2 = DemoBackend(onboarded: false);
    final m2 = MsController(b2);
    await m2.start();
    expect(m2.status, MsStatus.needsOnboarding);
    await m2.completeOnboarding(fromRemember: true);
    expect(m2.status, MsStatus.ready);
    expect(m2.me!.username, m2.remember!.nickname);
    expect(m2.me!.name, m2.remember!.displayName);
    expect(m2.folders, isNotEmpty);
    await m2.stop();

    final b3 = DemoBackend(onboarded: false);
    final m3 = MsController(b3);
    await m3.start();
    await m3.completeOnboarding(fromRemember: false, name: 'Ночной Миша', bio: 'код и чай');
    expect(m3.me!.name, 'Ночной Миша');
    expect(m3.me!.username, m3.remember!.nickname);
    await m3.stop();
  });

  test('модель: превью и группировка', () {
    final m = MsMessage.fromRow({
      'id': '1', 'conversation_id': 'c', 'sender_id': 'u', 'body': '', 'kind': 'image',
      'created_at': '2026-12-03T10:00:00Z',
    });
    expect(m.preview(), isNotEmpty);
  });
}
