// Регресс серого ящика в ленте после отправки смайликов (jumbo-пузырь + ErrorWidget).
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:remember/main.dart';
import 'package:remember/messenger/controller.dart';
import 'package:remember/messenger/demo_backend.dart';
import 'package:remember/messenger/emoji.dart';
import 'package:remember/messenger/messenger.dart';
import 'package:remember/messenger/settings.dart';
import 'package:remember/messenger/ui/chat_screen.dart';
import 'package:remember/messenger/ui/common.dart';
import 'package:remember/messenger/ui/shell.dart';
import 'package:remember/store.dart';
import 'package:shared_preferences/shared_preferences.dart';

const samples = <String>[
  '😊',
  '😀😂',
  '👨‍👩‍👧',
  '🇺🇸',
  '👍🏽',
  '1️⃣',
  '❤️',
  '🏴󠁧󠁢󠁳󠁣󠁴󠁿',
  '👨‍💻',
  '  😊  ',
  'привет 😊',
  '😊 привет',
  '😊\n😊',
  '🎉🎉🎉',
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('isJumboEmoji: только эмодзи, без нарезки UTF-16', () {
    expect(isJumboEmoji('😊'), isTrue);
    expect(isJumboEmoji('😀😂'), isTrue);
    expect(isJumboEmoji('👨‍👩‍👧'), isTrue);
    expect(isJumboEmoji('🇺🇸'), isTrue);
    expect(isJumboEmoji('👍🏽'), isTrue);
    expect(isJumboEmoji('1️⃣'), isTrue);
    expect(isJumboEmoji('❤️'), isTrue);
    expect(isJumboEmoji('  😊  '), isTrue);
    expect(isJumboEmoji('🎉🎉🎉'), isTrue);
    expect(isJumboEmoji('👨‍💻'), isTrue);
    expect(isJumboEmoji('привет 😊'), isFalse);
    expect(isJumboEmoji('😊 привет'), isFalse);
    expect(isJumboEmoji('😊\n😊'), isTrue);
    expect(isJumboEmoji(''), isFalse);
    expect(isJumboEmoji('   '), isFalse);
    expect(isJumboEmoji('hello'), isFalse);
    expect(emojiCount('👨‍👩‍👧'), 1);
    expect(emojiCount('🇺🇸'), 1);
    expect(emojiCount('👍🏽'), 1);
  });

  Future<(MsController, DemoBackend)> boot(WidgetTester t, Widget page, {bool dark = false}) async {
    t.view.physicalSize = const Size(1080, 2340);
    t.view.devicePixelRatio = 2.75;
    addTearDown(t.view.reset);
    SharedPreferences.setMockInitialValues({});
    MsSettings.instance.resetForTest();
    MsSettings.instance.largeEmoji = true;
    final be = DemoBackend();
    final ms = MsController(be);
    MsController.install(ms);
    await t.runAsync(() async {
      await ms.start();
      await t.pumpWidget(
        RememberApp(
          store: AppStore(demo: true)..loadDemo(),
          home: MsThemed(child: page),
        ),
      );
    });
    for (var i = 0; i < 4; i++) {
      await t.pump(const Duration(milliseconds: 200));
    }
    return (ms, be);
  }

  void expectNoGrey(WidgetTester t) {
    expect(t.takeException(), isNull);
    expect(find.byType(ErrorWidget), findsNothing);
    expect(find.byType(MsErrorFallback), findsNothing);
    expect(find.byType(ListView), findsWidgets);
  }

  for (final dark in [false, true]) {
    testWidgets('прямой чат: все варианты эмодзи${dark ? ' (тёмная тема)' : ''}', (t) async {
      final (ms, be) = await boot(t, const ChatScreen(chatId: 'd-anya'), dark: dark);
      for (final s in samples) {
        await ms.send('d-anya', s);
        be.simulateIncoming('d-anya', 'anya', s);
        await t.pump();
        await t.pump(const Duration(milliseconds: 50));
        expectNoGrey(t);
      }
      await t.runAsync(() => ms.stop());
    });
  }

  testWidgets('группа и канал: эмодзи в пузыре и в превью списка', (t) async {
    final (ms, be) = await boot(t, const ChatScreen(chatId: 'g-family'));
    await ms.send('g-family', '👨‍👩‍👧');
    await t.pump();
    expectNoGrey(t);
    await t.pumpWidget(
      RememberApp(
        store: AppStore(demo: true)..loadDemo(),
        home: const MsThemed(child: MessengerShell(initialTab: 2)),
      ),
    );
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    expectNoGrey(t);
    expect(find.textContaining('👨‍👩‍👧'), findsWidgets);

    await t.pumpWidget(
      RememberApp(
        store: AppStore(demo: true)..loadDemo(),
        home: const MsThemed(child: ChatScreen(chatId: 'news')),
      ),
    );
    await t.pump();
    be.simulateIncoming('news', 'mih', '🔥');
    await t.pump();
    expectNoGrey(t);
    await t.runAsync(() => ms.stop());
  });

  testWidgets('баннер уведомления с эмодзи не падает', (t) async {
    final (ms, be) = await boot(t, const MessengerShell(initialTab: 2));
    be.simulateIncoming('d-katya', 'katya', 'Ты скоро? 🍿😊');
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    expectNoGrey(t);
    expect(find.textContaining('🍿'), findsWidgets);
    await t.runAsync(() => ms.stop());
  });

  testWidgets('один сломанный пузырь не закрашивает весь список', (t) async {
    installMessengerErrorWidget();
    addTearDown(restoreMessengerErrorWidget);
    await t.pumpWidget(
      MaterialApp(
        home: MsScope(
          controller: MsController(DemoBackend()),
          child: Scaffold(
            body: ListView(
              children: const [
                Text('раньше'),
                MsSafeItem(child: _Boom()),
                Text('позже'),
              ],
            ),
          ),
        ),
      ),
    );
    await t.pump();
    // исключение поймано и заменено fallback-ом
    final err = t.takeException();
    expect(err, isNotNull);
    expect(find.text('раньше'), findsOneWidget);
    expect(find.text('позже'), findsOneWidget);
    expect(find.byType(MsErrorFallback), findsOneWidget);
    final box = t.getSize(find.byType(MsErrorFallback));
    expect(box.height, lessThan(80));
  });
}

class _Boom extends StatelessWidget {
  const _Boom();
  @override
  Widget build(BuildContext context) => throw StateError('synthetic bubble failure');
}
