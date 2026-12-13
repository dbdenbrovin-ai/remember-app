// REMsg 1.2.0: контакты, смена @username, вход по коду / контрольному вопросу, боты, стикеры и эмодзи.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:remsg/contacts.dart';
import 'package:remsg/device_identity.dart';
import 'package:remsg/main.dart';
import 'package:remsg/messenger/controller.dart';
import 'package:remsg/messenger/demo_backend.dart';
import 'package:remsg/messenger/messenger.dart';
import 'package:remsg/messenger/models.dart';
import 'package:remsg/messenger/settings.dart';
import 'package:remsg/messenger/ui/chat_screen.dart';
import 'package:remsg/messenger/ui/device_gate.dart';
import 'package:remsg/messenger/ui/profile.dart';
import 'package:remsg/messenger/ui/stickers_bot.dart';
import 'package:remsg/messenger/ui/stickers_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'test_utils.dart' show loadFonts;

Future<(MsController, DemoBackend)> _pump(WidgetTester t, Widget Function() page, {void Function(DemoBackend)? setup, bool start = true}) async {
  t.view.physicalSize = const Size(1080, 2340);
  t.view.devicePixelRatio = 2.75;
  addTearDown(t.view.reset);
  SharedPreferences.setMockInitialValues({});
  DeviceIdentity.resetForTest();
  MsSettings.instance.resetForTest();
  StickersBot.instance.reset();
  final be = DemoBackend()..demoNickname = 'mih';
  setup?.call(be);
  final ms = MsController(be);
  MsController.install(ms);
  final store = ContactsStore(demo: true)..loadDemo();
  await t.runAsync(() async {
    if (start) await ms.start();
    await t.pumpWidget(RemsgApp(store: store, home: MsThemed(child: page())));
  });
  await _settle(t);
  return (ms, be);
}

Future<void> _settle(WidgetTester t, [int n = 6]) async {
  for (var i = 0; i < n; i++) {
    await t.pump(const Duration(milliseconds: 250));
  }
}

Future<void> _run(WidgetTester t, Future<void> Function() f) async {
  await t.runAsync(f);
  await _settle(t);
}

Future<MsPack> _seedPack(MsController ms, {required bool emoji}) async {
  final p = await ms.createPack(emoji: emoji, title: emoji ? 'Мои эмодзи' : 'Котики', shortName: emoji ? 'my_emoji' : 'cats');
  final be = ms.backend;
  final it = await be.addPackItem(p.id, 'memory:${emoji ? 'e' : 's'}1', '😺');
  await ms.setPackPublic(p, true);
  await ms.loadPacks();
  expect(ms.packs.where((x) => x.id == p.id).first.items.map((i) => i.id), contains(it.id));
  return ms.packs.firstWhere((x) => x.id == p.id);
}

void main() {
  setUpAll(loadFonts);

  group('username', () {
    test('живая проверка: латиница, цифры, _, 3–24 символа', () {
      expect(usernameError('ab'), 'short');
      expect(usernameError('a' * 25), 'long');
      expect(usernameError('миша'), 'chars');
      expect(usernameError('mi-sha'), 'chars');
      expect(usernameError('remsg'), 'reserved');
      expect(usernameError('Stickers'), 'reserved');
      expect(usernameError('misha_2026'), isNull);
    });

    testWidgets('смена @username в «Изменить профиль» сохраняется', (t) async {
      final (ms, _) = await _pump(t, () => const ProfileEditScreen());
      final f = find.byKey(const ValueKey('profile-username'));
      expect(f, findsOneWidget);
      await t.enterText(f, 'ab');
      await t.pump();
      expect(find.text('Минимум 3 символа'), findsOneWidget);
      await t.enterText(f, 'new_misha');
      await t.pump();
      expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('profile-save')));
      await _run(t, () async => Future<void>.delayed(const Duration(milliseconds: 50)));
      expect(ms.me!.username, 'new_misha');
    });
  });

  group('контакты', () {
    testWidgets('своё имя контакта заменяет имя везде, удаление возвращает исходное', (t) async {
      final (ms, _) = await _pump(t, () => const UserProfileScreen(userId: 'anya'));
      final original = ms.user('anya')!.name;
      await t.tap(find.byKey(const ValueKey('profile-add-contact')));
      await _settle(t);
      await t.enterText(find.byKey(const ValueKey('contact-first')), 'Анечка');
      await t.enterText(find.byKey(const ValueKey('contact-last')), 'Соседка');
      await t.pump();
      await t.tap(find.byKey(const ValueKey('contact-save')));
      await _run(t, () async => Future<void>.delayed(const Duration(milliseconds: 50)));
      expect(ms.user('anya')!.name, 'Анечка Соседка');
      expect(ms.titleOf(ms.chats['d-anya']!), 'Анечка Соседка');
      expect(ms.contactOf('anya'), isNotNull);
      expect(find.byKey(const ValueKey('profile-edit-contact')), findsOneWidget);
      await _run(t, () => ms.deleteContact('anya'));
      expect(ms.user('anya')!.name, original);
      expect(find.byKey(const ValueKey('profile-add-contact')), findsOneWidget);
    });
  });

  group('вход на новом устройстве', () {
    testWidgets('код из @remsg: неверный → ошибка, верный → вход', (t) async {
      final (_, be) = await _pump(t, () => DeviceGate(userId: 'me', backend: MsController.instance.backend, onSignOut: () async {}, child: const Text('INSIDE')), setup: (b) => b.deviceStatus = 'code_required');
      expect(find.byKey(const ValueKey('gate-code')), findsOneWidget);
      // код ушёл в чат с ботом @remsg, как входящее сообщение с кнопкой копирования
      final bot = MsController.instance.botChat('remsg');
      expect(bot, isNotNull);
      final codeMsg = MsController.instance.messagesFor(bot!.id).lastWhere((m) => m.loginCode != null, orElse: () => MsMessage(id: '', chatId: '', senderId: '', createdAt: DateTime.now()));
      if (codeMsg.id.isNotEmpty) expect(MsController.instance.isOutgoing(codeMsg), isFalse);
      expect(find.byKey(const ValueKey('gate-use-question')), findsNothing); // вопроса нет
      await t.enterText(find.byKey(const ValueKey('gate-code-field')), '00000');
      await _run(t, () async => Future<void>.delayed(const Duration(milliseconds: 30)));
      expect(find.byKey(const ValueKey('gate-error')), findsOneWidget);
      await t.enterText(find.byKey(const ValueKey('gate-code-field')), be.demoLoginCode);
      await _run(t, () async => Future<void>.delayed(const Duration(milliseconds: 30)));
      expect(find.text('INSIDE'), findsOneWidget);
      expect(DeviceGate.trusted.value, isTrue);
    });

    testWidgets('«Нет доступа к устройствам?» → контрольный вопрос на экране', (t) async {
      await _pump(t, () => DeviceGate(userId: 'me', backend: MsController.instance.backend, onSignOut: () async {}, child: const Text('INSIDE')), setup: (b) {
        b.deviceStatus = 'code_required';
        b.setDemoQuestion('Кличка первого питомца?', 'Барсик');
      });
      await t.tap(find.byKey(const ValueKey('gate-use-question')));
      await _settle(t);
      expect(find.text('Кличка первого питомца?'), findsOneWidget);
      await t.enterText(find.byKey(const ValueKey('gate-answer')), 'мурзик');
      await t.pump();
      await t.tap(find.byKey(const ValueKey('gate-answer-submit')));
      await _run(t, () async => Future<void>.delayed(const Duration(milliseconds: 30)));
      expect(find.byKey(const ValueKey('gate-error')), findsOneWidget);
      await t.enterText(find.byKey(const ValueKey('gate-answer')), '  БАРСИК ');
      await t.pump();
      await t.tap(find.byKey(const ValueKey('gate-answer-submit')));
      await _run(t, () async => Future<void>.delayed(const Duration(milliseconds: 30)));
      expect(find.text('INSIDE'), findsOneWidget);
    });

    testWidgets('нет других устройств, вопрос задан → сразу вопрос на экране (без кода)', (t) async {
      await _pump(t, () => DeviceGate(userId: 'me', backend: MsController.instance.backend, onSignOut: () async {}, child: const Text('INSIDE')), setup: (b) {
        b.deviceStatus = 'question_required';
        b.setDemoQuestion('Любимое блюдо?', 'пельмени');
      });
      expect(find.byKey(const ValueKey('gate-question')), findsOneWidget);
      expect(find.byKey(const ValueKey('gate-back-to-code')), findsNothing);
      await t.enterText(find.byKey(const ValueKey('gate-answer')), 'Пельмени');
      await t.pump();
      await t.tap(find.byKey(const ValueKey('gate-answer-submit')));
      await _run(t, () async => Future<void>.delayed(const Duration(milliseconds: 30)));
      expect(find.text('INSIDE'), findsOneWidget);
    });

    testWidgets('нет других устройств → задать контрольный вопрос', (t) async {
      final (_, be) = await _pump(t, () => DeviceGate(userId: 'me', backend: MsController.instance.backend, onSignOut: () async {}, child: const Text('INSIDE')), setup: (b) => b.deviceStatus = 'setup_security_question');
      expect(find.byKey(const ValueKey('gate-setup')), findsOneWidget);
      expect(find.textContaining('У вас нет других активных устройств'), findsOneWidget);
      await t.enterText(find.byKey(const ValueKey('gate-setup-question')), 'Город, где вы родились?');
      await t.enterText(find.byKey(const ValueKey('gate-setup-answer')), 'Тюмень');
      await t.enterText(find.byKey(const ValueKey('gate-setup-answer2')), 'тюмень');
      await t.pump();
      await t.ensureVisible(find.byKey(const ValueKey('gate-setup-save')));
      await t.tap(find.byKey(const ValueKey('gate-setup-save')));
      await _run(t, () async => Future<void>.delayed(const Duration(milliseconds: 30)));
      expect(find.text('INSIDE'), findsOneWidget);
      expect(be.securityQuestion, 'Город, где вы родились?');
    });
  });

  group('стикеры и эмодзи', () {
    testWidgets('панель: переключатель «Эмодзи | Стикеры», стикер отправляется в чат', (t) async {
      final (ms, _) = await _pump(t, () => const ChatScreen(chatId: 'd-anya'));
      late MsPack stickers;
      await _run(t, () async {
        stickers = await _seedPack(ms, emoji: false);
        await _seedPack(ms, emoji: true);
      });
      await t.tap(find.byKey(const ValueKey('emoji-toggle')));
      await _settle(t);
      expect(find.byKey(const ValueKey('panel-mode-emoji')), findsOneWidget);
      expect(find.byKey(const ValueKey('emoji-panel')), findsOneWidget);
      // кастомные эмодзи — отдельная вкладка в панели эмодзи
      final tabs = find.descendant(of: find.byKey(const ValueKey('emoji-tabs')), matching: find.byType(Scrollable)).first;
      await t.scrollUntilVisible(find.byKey(const ValueKey('emoji-pack-tab-0')), 120, scrollable: tabs);
      await t.tap(find.byKey(const ValueKey('emoji-pack-tab-0')));
      await _settle(t, 2);
      final ce = ms.emojiPacks.first.items.first;
      await t.tap(find.byKey(ValueKey('custom-emoji-${ce.id}')));
      await _settle(t, 3);
      final ctl = t.widget<TextField>(find.byType(TextField).last).controller! as CustomEmojiController;
      expect(ctl.encodedText, customEmojiToken(ce.imageUrl));
      await t.tap(find.byKey(const ValueKey('send')));
      await _run(t, () async => Future<void>.delayed(const Duration(milliseconds: 50)));
      expect(ms.messagesFor('d-anya').last.body, customEmojiToken(ce.imageUrl));
      // стикеры
      await t.tap(find.byKey(const ValueKey('panel-mode-stickers')));
      await _settle(t);
      expect(find.byKey(const ValueKey('sticker-panel')), findsOneWidget);
      final it = stickers.items.first;
      await t.tap(find.byKey(ValueKey('sticker-${it.id}')));
      await _run(t, () async => Future<void>.delayed(const Duration(milliseconds: 50)));
      final last = ms.messagesFor('d-anya').last;
      expect(last.isSticker, isTrue);
      expect(last.mediaUrl, it.imageUrl);
      expect(find.byType(StickerView), findsWidgets);
    });

    test('токены кастомных эмодзи', () {
      const u = 'https://x/remsg-media/u/1/a.png';
      final b = '${customEmojiToken(u)}${customEmojiToken(u)}';
      expect(isJumboCustomEmoji(b), isTrue);
      expect(isJumboCustomEmoji('hi ${customEmojiToken(u)}'), isFalse);
      expect(plainCustomEmoji('hi ${customEmojiToken(u)}'), 'hi ✨');
    });

    testWidgets('бот @Stickers: /newpack → название → ссылка → пак создан; эмодзи-статус', (t) async {
      final (ms, be) = await _pump(t, () => const SizedBox());
      await _run(t, () async {
        await StickersBot.instance.onText(ms, '/newemojipack');
        await StickersBot.instance.onText(ms, 'Мои котики');
        await StickersBot.instance.onText(ms, 'bad link!');
        await StickersBot.instance.onText(ms, 'my_cats');
      });
      final p = ms.myPacks.firstWhere((x) => x.shortName == 'my_cats');
      expect(p.isEmoji, isTrue);
      expect(StickersBot.instance.waitsImage, isTrue);
      expect(be.botReplies.any((r) => r.contains('создан')), isTrue);
      final chat = ms.botChat('stickers');
      expect(chat, isNotNull);
      expect(ms.messagesFor(chat!.id).where((m) => m.fromBot).every((m) => !ms.isOutgoing(m)), isTrue);
      await _run(t, () async {
        final it = await be.addPackItem(p.id, 'memory:cat', '🐱');
        await ms.setStatusEmoji(url: it.imageUrl);
      });
      expect(ms.me!.statusEmojiUrl, 'memory:cat');
    });
  });

  group('скриншоты 1.2.0', () {
    testWidgets('m31 код входа (Liquid Glass)', (t) async {
      await _pump(t, () => DeviceGate(userId: 'me', backend: MsController.instance.backend, onSignOut: () async {}, child: const Text('INSIDE')), setup: (b) {
        b.deviceStatus = 'code_required';
        b.setDemoQuestion('Кличка первого питомца?', 'Барсик');
      });
      await t.enterText(find.byKey(const ValueKey('gate-code-field')), '123');
      await _settle(t, 3);
      await expectLater(find.byType(DeviceGate), matchesGoldenFile('../screenshots/m31_device_code.png'));
    });

    testWidgets('m32 стикеры и кастомные эмодзи в чате', (t) async {
      final (ms, _) = await _pump(t, () => const ChatScreen(chatId: 'd-anya'));
      await _run(t, () async {
        final st = await _seedPack(ms, emoji: false);
        final em = await _seedPack(ms, emoji: true);
        await ms.send('d-anya', 'Смотри, мой эмодзи ${customEmojiToken(em.items.first.imageUrl)} работает!');
        await ms.sendSticker('d-anya', st.items.first);
      });
      await t.tap(find.byKey(const ValueKey('emoji-toggle')));
      await _settle(t);
      await t.tap(find.byKey(const ValueKey('panel-mode-stickers')));
      await _settle(t);
      await expectLater(find.byType(ChatScreen), matchesGoldenFile('../screenshots/m32_stickers.png'));
    });
  });
}
