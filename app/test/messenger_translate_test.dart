// Перевод сообщений: MyMemory → Google, нарезка, кэш, без кнопки на одних эмодзи.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:remember/main.dart';
import 'package:remember/messenger/controller.dart';
import 'package:remember/messenger/demo_backend.dart';
import 'package:remember/messenger/messenger.dart';
import 'package:remember/messenger/models.dart';
import 'package:remember/messenger/settings.dart';
import 'package:remember/messenger/translate.dart';
import 'package:remember/messenger/ui/chat_screen.dart';
import 'package:remember/store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<String> hosts;
  late TranslateGet http;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    MsSettings.instance.resetForTest();
    MsSettings.instance.language = 'ru';
    hosts = [];
  });

  TranslateGet mock({
    int mmStatus = 200,
    String mmText = 'Hi! Are you coming soon? We are already at the cinema. 🍿😊',
    String? mmDetected = 'ru',
    bool mmQuota = false,
    int gStatus = 200,
    String gBody = '[["Hello! Are you coming soon? We are already at the cinema 🍿😊","ru"]]',
    Object? mmThrow,
    Object? gThrow,
  }) {
    return (Uri uri, {Duration timeout = const Duration(seconds: 8)}) async {
      hosts.add(uri.host);
      if (uri.host.contains('mymemory')) {
        if (mmThrow != null) throw mmThrow;
        if (mmQuota) {
          return (status: 200, body: '{"responseData":{"translatedText":"x"},"quotaFinished":true,"responseStatus":429}');
        }
        return (
          status: mmStatus,
          body: '{"responseData":{"translatedText":${_json(mmText)},"detectedLanguage":${_json(mmDetected ?? "")}},"quotaFinished":false,"responseStatus":200}',
        );
      }
      if (gThrow != null) throw gThrow;
      return (status: gStatus, body: gBody);
    };
  }

  test('shouldOfferTranslate: текст да, одни эмодзи нет', () {
    expect(shouldOfferTranslate('Привет!'), isTrue);
    expect(shouldOfferTranslate('Hello 😊'), isTrue);
    expect(shouldOfferTranslate('😊'), isFalse);
    expect(shouldOfferTranslate('👨‍👩‍👧'), isFalse);
    expect(shouldOfferTranslate('  🎉🎉  '), isFalse);
    expect(shouldOfferTranslate(''), isFalse);
  });

  test('splitForMyMemory режет по 500 байт и не рвёт UTF-8', () {
    expect(splitForMyMemory('коротко'), ['коротко']);
    final long = 'Привет! ' * 80; // много кириллицы
    expect(utf8Bytes(long), greaterThan(500));
    final parts = splitForMyMemory(long);
    expect(parts.length, greaterThan(1));
    expect(parts.every((p) => utf8Bytes(p) <= 500), isTrue);
    expect(parts.join(' ').replaceAll('  ', ' ').trim().isNotEmpty, isTrue);
  });

  test('MyMemory успех и кэш, Google не вызывается', () async {
    http = mock();
    MsTranslate.resetForTest(httpGet: http);
    final a = await MsTranslate.instance.translateText('Привет! Ты скоро? Мы уже у кинотеатра 🍿😊');
    expect(a.provider, 'mymemory');
    expect(a.sourceLang, 'ru');
    expect(a.text, contains('cinema'));
    expect(hosts, ['api.mymemory.translated.net']);
    hosts.clear();
    final b = await MsTranslate.instance.translateText('Привет! Ты скоро? Мы уже у кинотеатра 🍿😊');
    expect(b.text, a.text);
    expect(hosts, isEmpty);
  });

  test('квота MyMemory → запасной Google', () async {
    http = mock(mmQuota: true);
    MsTranslate.resetForTest(httpGet: http);
    final a = await MsTranslate.instance.translateText('Привет, как дела?');
    expect(a.provider, 'google');
    expect(a.text, contains('cinema'));
    expect(hosts, ['api.mymemory.translated.net', 'clients5.google.com']);
  });

  test('ошибка сети MyMemory → Google', () async {
    http = mock(mmStatus: 500);
    MsTranslate.resetForTest(httpGet: http);
    final a = await MsTranslate.instance.translateText('Good morning');
    expect(a.provider, 'google');
  });

  test('офлайн на обоих — понятная ошибка', () async {
    http = (Uri uri, {Duration timeout = const Duration(seconds: 8)}) async => (status: 0, body: '');
    MsTranslate.resetForTest(httpGet: http);
    expect(() => MsTranslate.instance.translateText('Hello there'), throwsA(isA<TranslateException>().having((e) => e.code, 'code', 'offline')));
  });

  test('квота на обоих', () async {
    http = mock(mmQuota: true, gStatus: 429, gBody: 'Sorry');
    MsTranslate.resetForTest(httpGet: http);
    expect(() => MsTranslate.instance.translateText('Hello there friends'), throwsA(isA<TranslateException>().having((e) => e.code, 'code', 'quota')));
  });

  test('длинный текст идёт кусками в MyMemory', () async {
    final long = 'Это достаточно длинное предложение для проверки нарезки. ' * 20;
    expect(utf8Bytes(long), greaterThan(500));
    http = mock(mmText: 'chunk');
    MsTranslate.resetForTest(httpGet: http);
    final a = await MsTranslate.instance.translateText(long);
    expect(a.provider, 'mymemory');
    expect(hosts.where((h) => h.contains('mymemory')).length, greaterThan(1));
  });

  test('язык из doNotTranslate пропускается после детекта', () async {
    MsSettings.instance.doNotTranslate = ['ru'];
    http = mock(mmText: 'Привет', mmDetected: 'ru');
    MsTranslate.resetForTest(httpGet: http);
    final m = MsMessage(id: 'm1', chatId: 'd-anya', senderId: 'anya', body: 'Привет, это проверка', createdAt: DateTime.now());
    await MsTranslate.instance.translateMessage(m);
    expect(MsTranslate.instance.entry('m1').status, TrStatus.idle);
  });

  test('toggleOriginal переключает показ оригинала', () async {
    http = mock(mmText: 'Привет', mmDetected: 'en');
    MsTranslate.resetForTest(httpGet: http);
    final m = MsMessage(id: 'm-tog', chatId: 'd-anya', senderId: 'anya', body: 'Hello there friends', createdAt: DateTime.now());
    await MsTranslate.instance.translateMessage(m);
    expect(MsTranslate.instance.entry('m-tog').status, TrStatus.ready);
    expect(MsTranslate.instance.entry('m-tog').showOriginal, isFalse);
    MsTranslate.instance.toggleOriginal('m-tog');
    expect(MsTranslate.instance.entry('m-tog').showOriginal, isTrue);
    MsTranslate.instance.toggleOriginal('m-tog');
    expect(MsTranslate.instance.entry('m-tog').showOriginal, isFalse);
  });

  testWidgets('меню «Перевести» появляется на тексте и нет на одних эмодзи', (t) async {
    t.view.physicalSize = const Size(1080, 2340);
    t.view.devicePixelRatio = 2.75;
    addTearDown(t.view.reset);
    SharedPreferences.setMockInitialValues({});
    MsSettings.instance.resetForTest();
    MsSettings.instance.doNotTranslate = [];
    http = mock(mmText: 'Увидимся в кино', mmDetected: 'en');
    MsTranslate.resetForTest(httpGet: http);
    final be = DemoBackend();
    final ms = MsController(be);
    MsController.install(ms);
    await t.runAsync(() async {
      await ms.start();
      await t.pumpWidget(
        RememberApp(
          store: AppStore(demo: true)..loadDemo(),
          home: const MsThemed(child: ChatScreen(chatId: 'd-anya')),
        ),
      );
    });
    for (var i = 0; i < 4; i++) {
      await t.pump(const Duration(milliseconds: 200));
    }
    t.takeException(); // openChat() notify во время первого кадра
    await ms.send('d-anya', 'See you at the cinema');
    await t.pump();
    await t.pump(const Duration(milliseconds: 50));
    expect(find.textContaining('See you at the cinema'), findsOneWidget);
    await t.longPress(find.textContaining('See you at the cinema'));
    await t.pumpAndSettle();
    expect(find.text('Перевести'), findsOneWidget);
    await t.tap(find.text('Перевести'));
    await t.pump();
    await t.runAsync(() async {});
    await t.pumpAndSettle();
    expect(find.text('Показать оригинал'), findsOneWidget);
    final mid = ms.messagesFor('d-anya').last.id;
    expect(MsTranslate.instance.entry(mid).status, TrStatus.ready);
    MsTranslate.instance.toggleOriginal(mid);
    await t.pump();
    expect(find.text('Показать перевод'), findsOneWidget);
    expect(find.text('Показать оригинал'), findsNothing);
    await t.tapAt(Offset.zero);
    await t.pumpAndSettle();
    await ms.send('d-anya', '😊');
    await t.pump();
    await t.pump(const Duration(milliseconds: 50));
    await t.longPress(find.text('😊'));
    await t.pumpAndSettle();
    expect(find.text('Перевести'), findsNothing);
    await t.runAsync(() => ms.stop());
  });
}

int utf8Bytes(String s) => utf8.encode(s).length;

String _json(String s) => '"${s.replaceAll(r'\', r'\\').replaceAll('"', r'\"')}"';
