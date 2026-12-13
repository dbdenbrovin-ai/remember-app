// REMsg 1.1.0 — Liquid Glass: стеклянные примитивы, палитра, нижняя панель, композер, закреп.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:remsg/contacts.dart';
import 'package:remsg/main.dart';
import 'package:remsg/messenger/controller.dart';
import 'package:remsg/messenger/demo_backend.dart';
import 'package:remsg/messenger/messenger.dart';
import 'package:remsg/messenger/settings.dart';
import 'package:remsg/messenger/theme.dart';
import 'package:remsg/messenger/ui/chat_screen.dart';
import 'package:remsg/messenger/ui/glass.dart';
import 'package:remsg/messenger/ui/shell.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<MsController> boot(WidgetTester t, Widget page, {void Function(MsSettings)? settings}) async {
    t.view.physicalSize = const Size(1080, 2340);
    t.view.devicePixelRatio = 2.75;
    addTearDown(t.view.reset);
    SharedPreferences.setMockInitialValues({});
    MsSettings.instance.resetForTest();
    settings?.call(MsSettings.instance);
    final ms = MsController(DemoBackend());
    MsController.install(ms);
    await t.runAsync(() async {
      await ms.start();
      await t.pumpWidget(RemsgApp(store: ContactsStore(demo: true)..loadDemo(), home: MsThemed(child: page)));
    });
    for (var i = 0; i < 5; i++) {
      await t.pump(const Duration(milliseconds: 200));
    }
    t.takeException();
    return ms;
  }

  test('палитра Liquid Glass: тёплый тёмный фон, акцентные исходящие, читаемый текст', () {
    MsSettings.instance.resetForTest();
    expect(MsSettings.instance.accent, '#E497A3');
    expect(MsSettings.instance.wallpaper, 'sakura');
    final d = MsPalette.forDark(true);
    expect(d.bg, const Color(0xFF111011));
    expect(d.card, const Color(0xFF1E1B1C));
    expect(d.raised, const Color(0xFF242022));
    expect(d.bubbleOut, d.accent);
    expect(d.outInk.computeLuminance(), lessThan(.1), reason: 'на розовом пузыре текст тёмный');
    MsSettings.instance.accent = '#3390EC';
    expect(MsPalette.forDark(true).outInk, Colors.white, reason: 'на синем — белый');
    MsSettings.instance.resetForTest();
    expect(accentPresets.first, '#E497A3');
    expect(wallpaperPresets.map((w) => w.id), containsAll(['sakura', 'midnight', 'starry', 'ocean', 'aurora', 'velvet']));
  });

  test('первый запуск 1.1.0 включает новое оформление, дальше выбор пользователя сохраняется', () async {
    SharedPreferences.setMockInitialValues({'remsg_settings_v2': jsonEncode({'accent': '#3390EC', 'wallpaper': 'tg', 'bubbleRadius': 17})});
    MsSettings.instance.resetForTest();
    await MsSettings.instance.load();
    expect(MsSettings.instance.accent, '#E497A3');
    expect(MsSettings.instance.wallpaper, 'sakura');
    expect(MsSettings.instance.bubbleRadius, 18);

    SharedPreferences.setMockInitialValues({'remsg_settings_v2': jsonEncode({'design': 2, 'accent': '#3DBE8B', 'wallpaper': 'ocean'})});
    MsSettings.instance.resetForTest();
    await MsSettings.instance.load();
    expect(MsSettings.instance.accent, '#3DBE8B');
    expect(MsSettings.instance.wallpaper, 'ocean');
    MsSettings.instance.resetForTest();
  });

  testWidgets('GlassBox: размытие 20 и бликовая рамка 1px', (t) async {
    MsSettings.instance.resetForTest();
    await t.pumpWidget(MaterialApp(
      theme: ThemeData(brightness: Brightness.dark),
      home: const Scaffold(body: Center(child: GlassBox(radius: 30, width: 200, height: 60, child: Text('стекло')))),
    ));
    expect(find.text('стекло'), findsOneWidget);
    expect(find.byType(BackdropFilter), findsOneWidget);
    expect(find.byType(ClipRRect), findsWidgets);
    final box = t.widget<Container>(find.ancestor(of: find.text('стекло'), matching: find.byType(Container)).first);
    final deco = box.decoration! as BoxDecoration;
    final border = deco.border! as Border;
    expect(border.top.width, 1);
    expect(border.top.color.a, closeTo(.14, .01));
    expect(deco.borderRadius, BorderRadius.circular(30));
  });

  testWidgets('PressScale пружинно сжимается при нажатии и вызывает onTap', (t) async {
    var taps = 0;
    await t.pumpWidget(MaterialApp(home: Center(child: PressScale(onTap: () => taps++, child: const SizedBox(width: 80, height: 80, child: Text('btn'))))));
    final g = await t.startGesture(t.getCenter(find.text('btn')));
    await t.pump(const Duration(milliseconds: 120));
    expect(t.widget<AnimatedScale>(find.byType(AnimatedScale)).scale, lessThan(1));
    await g.up();
    await t.pumpAndSettle();
    expect(taps, 1);
    expect(t.widget<AnimatedScale>(find.byType(AnimatedScale)).scale, 1);
  });

  testWidgets('плавающая стеклянная нижняя панель: вкладки, «линза», бейдж, мини-аватар', (t) async {
    await boot(t, const MessengerShell());
    expect(find.byType(LiquidNavBar), findsOneWidget);
    double left() => t.widget<AnimatedPositioned>(find.ancestor(of: find.byKey(const ValueKey('liquid-nav-indicator')), matching: find.byType(AnimatedPositioned))).left!;
    final before = left();
    await t.tap(find.byKey(const ValueKey('nav-tab-3')));
    await t.pumpAndSettle();
    expect(left(), greaterThan(before));
    expect(find.text('Изменить цвет профиля'), findsOneWidget);
    expect(find.text('Оформление и обои'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('nav-tab-2')));
    await t.pumpAndSettle();
    expect(find.text('Все'), findsWidgets);
    expect(find.byKey(const ValueKey('chats-edit')), findsOneWidget);
  });

  testWidgets('композер: микрофон превращается в кнопку отправки', (t) async {
    await boot(t, const ChatScreen(chatId: 'd-anya'));
    expect(find.byKey(const ValueKey('mic')), findsOneWidget);
    expect(find.byKey(const ValueKey('send')), findsNothing);
    await t.enterText(find.byType(TextField).last, 'Привет!');
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('send')), findsOneWidget);
    expect(find.byKey(const ValueKey('mic')), findsNothing);
    expect(find.byKey(const ValueKey('emoji-toggle')), findsOneWidget);
    expect(find.byKey(const ValueKey('attach')), findsOneWidget);
    expect(find.byKey(const ValueKey('chat-back')), findsOneWidget);
  });

  testWidgets('закреплённое сообщение показывается стеклянной капсулой и открепляется', (t) async {
    final ms = await boot(t, const ChatScreen(chatId: 'd-anya'), settings: (s) {
      s.pinnedMessages['d-anya'] = {'id': 'nope', 'text': 'Встречаемся в 19:00', 'author': 'Аня'};
    });
    expect(ms.chats.containsKey('d-anya'), isTrue);
    expect(find.byKey(const ValueKey('pinned-bar')), findsOneWidget);
    expect(find.text('Закреплённое сообщение'), findsOneWidget);
    expect(find.text('Встречаемся в 19:00'), findsOneWidget);
    await t.tap(find.byTooltip('Открепить'));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('pinned-bar')), findsNothing);
    expect(MsSettings.instance.pinnedFor('d-anya'), isNull);
  });
}
