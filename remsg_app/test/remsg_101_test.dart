// REMsg 1.0.1: панель эмодзи в композере, галочка канала (только @mih), фото канала.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:remsg/contacts.dart';
import 'package:remsg/main.dart';
import 'package:remsg/messenger/controller.dart';
import 'package:remsg/messenger/demo_backend.dart';
import 'package:remsg/messenger/messenger.dart';
import 'package:remsg/messenger/settings.dart';
import 'package:remsg/messenger/ui/chat_screen.dart';
import 'package:remsg/messenger/ui/emoji_panel.dart';
import 'package:remsg/messenger/ui/profile.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<(MsController, DemoBackend)> _pump(WidgetTester t, Widget page, {String nickname = 'mih'}) async {
  t.view.physicalSize = const Size(1080, 2340);
  t.view.devicePixelRatio = 2.75;
  addTearDown(t.view.reset);
  SharedPreferences.setMockInitialValues({});
  MsSettings.instance.resetForTest();
  final be = DemoBackend()..demoNickname = nickname;
  final ms = MsController(be);
  MsController.install(ms);
  final store = ContactsStore(demo: true)..loadDemo();
  await t.runAsync(() async {
    await ms.start();
    await t.pumpWidget(RemsgApp(store: store, home: MsThemed(child: page)));
  });
  for (var i = 0; i < 5; i++) {
    await t.pump(const Duration(milliseconds: 300));
  }
  return (ms, be);
}

String _composerText(WidgetTester t) => t.widget<TextField>(find.byType(TextField).last).controller!.text;

void main() {
  test('insertAtCursor / backspaceAtCursor работают с курсором и целыми эмодзи', () {
    var v = const TextEditingValue(text: 'ab', selection: TextSelection.collapsed(offset: 1));
    v = insertAtCursor(v, '😀');
    expect(v.text, 'a😀b');
    expect(v.selection.baseOffset, 1 + '😀'.length);
    v = insertAtCursor(v, '👨‍👩‍👧');
    expect(v.text, 'a😀👨‍👩‍👧b');
    v = backspaceAtCursor(v);
    expect(v.text, 'a😀b');
    v = backspaceAtCursor(v);
    expect(v.text, 'ab');
    v = const TextEditingValue(text: 'hello', selection: TextSelection(baseOffset: 1, extentOffset: 4));
    expect(insertAtCursor(v, '🔥').text, 'h🔥o');
    expect(backspaceAtCursor(v).text, 'ho');
  });

  testWidgets('кнопка эмодзи открывает панель, тап по эмодзи вставляет его в поле', (t) async {
    final (ms, _) = await _pump(t, const ChatScreen(chatId: 'd-anya'));
    expect(find.byKey(const ValueKey('emoji-panel')), findsNothing);
    await t.tap(find.byKey(const ValueKey('emoji-toggle')));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const ValueKey('emoji-panel')), findsOneWidget);
    expect(find.byIcon(Icons.keyboard_alt_outlined), findsOneWidget);

    await t.tap(find.byKey(const ValueKey('emoji-tab-1')));
    await t.pump(const Duration(milliseconds: 200));
    await t.tap(find.byKey(const ValueKey('emoji-😀')));
    await t.pump(const Duration(milliseconds: 200));
    expect(_composerText(t), '😀');
    await t.tap(find.byKey(const ValueKey('emoji-😂')));
    await t.pump(const Duration(milliseconds: 200));
    expect(_composerText(t), '😀😂');
    // кнопка отправки появляется, т.к. в поле есть текст
    expect(find.byIcon(Icons.arrow_upward_rounded), findsOneWidget);

    await t.tap(find.byKey(const ValueKey('emoji-backspace')));
    await t.pump(const Duration(milliseconds: 200));
    expect(_composerText(t), '😀');

    // повторный тап — обратно к клавиатуре, панель скрывается
    await t.tap(find.byKey(const ValueKey('emoji-toggle')));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const ValueKey('emoji-panel')), findsNothing);
    expect(find.byIcon(Icons.emoji_emotions_outlined), findsOneWidget);
    await t.runAsync(() => ms.stop());
  });

  testWidgets('@mih видит переключатель галочки канала и может её выдать', (t) async {
    final (ms, _) = await _pump(t, const ChatInfoScreen(chatId: 'c-karmin'));
    expect(ms.chats['c-karmin']!.isVerified, isFalse);
    final sw = find.byKey(const ValueKey('verify-switch'));
    await t.scrollUntilVisible(sw, 200, scrollable: find.byType(Scrollable).first);
    expect(sw, findsOneWidget);
    await t.tap(sw);
    await t.pump(const Duration(milliseconds: 400));
    expect(ms.chats['c-karmin']!.isVerified, isTrue);
    await t.runAsync(() => ms.stop());
  });

  testWidgets('другие пользователи не видят переключатель галочки, сервер им отказывает', (t) async {
    final (ms, be) = await _pump(t, const ChatInfoScreen(chatId: 'c-karmin'), nickname: 'anya');
    expect(find.byKey(const ValueKey('verify-switch')), findsNothing);
    expect(ms.isMih, isFalse);
    await t.runAsync(() async {
      await expectLater(be.setChatVerified('c-karmin', true), throwsA(anything));
    });
    // владелец канала (не @mih) может менять фото
    expect(find.byKey(const ValueKey('chat-avatar')), findsOneWidget);
    expect(find.byIcon(Icons.photo_camera_rounded), findsOneWidget);
    await t.runAsync(() => ms.stop());
  });

  testWidgets('верифицированный канал показывает галочку в шапке чата', (t) async {
    final (ms, _) = await _pump(t, const ChatScreen(chatId: 'news'));
    expect(ms.chats['news']!.isVerified, isTrue);
    expect(find.byIcon(Icons.verified_rounded), findsWidgets);
    await t.runAsync(() => ms.stop());
  });
}
