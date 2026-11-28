// Рендер скриншотов ключевых экранов (демо-данные, без сервера).
// Запуск: flutter test test/screens_test.dart --update-goldens
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:remember/main.dart';
import 'package:remember/models.dart';
import 'package:remember/screens/create_list.dart';
import 'package:remember/screens/home.dart';
import 'package:remember/screens/list_screen.dart';
import 'package:remember/screens/profile.dart';
import 'package:remember/screens/task_detail.dart';
import 'package:remember/screens/welcome.dart';
import 'package:remember/screens/auth.dart';
import 'package:remember/store.dart';
import 'package:remember/widgets/common.dart';

Future<void> _font(String family, List<String> files) async {
  final l = FontLoader(family);
  for (final f in files) {
    l.addFont(Future.value(ByteData.view(File(f).readAsBytesSync().buffer)));
  }
  await l.load();
}

Future<void> loadFonts() async {
  await _font('Nunito', ['assets/fonts/Nunito-400.ttf', 'assets/fonts/Nunito-600.ttf', 'assets/fonts/Nunito-700.ttf', 'assets/fonts/Nunito-800.ttf']);
  final sdk = Platform.environment['FLUTTER_ROOT'] ?? '/workspace/sdk/flutter';
  await _font('MaterialIcons', ['$sdk/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf']);
  await _font('Noto Color Emoji', ['/usr/share/fonts/truetype/noto/NotoColorEmoji.ttf']);
}

void main() {
  setUpAll(loadFonts);

  Future<void> shot(WidgetTester tester, String name, Widget home,
      {bool dark = false, Future<void> Function(WidgetTester)? act}) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.75;
    tester.view.padding = const FakeViewPadding(top: 26 * 2.75, bottom: 12 * 2.75);
    addTearDown(tester.view.reset);
    await saveThemeModeForTest(dark ? ThemeMode.dark : ThemeMode.light);
    final store = AppStore(demo: true)..loadDemo();
    await tester.runAsync(() async {
      await tester.pumpWidget(RememberApp(store: store, home: home));
      for (final el in find.byType(Image).evaluate()) {
        await precacheImage((el.widget as Image).image, el);
      }
    });
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    if (act != null) await act(tester);
    await tester.runAsync(() async {
      for (final el in find.byType(Image).evaluate()) {
        await precacheImage((el.widget as Image).image, el);
      }
    });
    await tester.pump(const Duration(seconds: 2));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('../../screenshots/$name.png'));
  }

  testWidgets('01 welcome', (t) => shot(t, '01_welcome', const WelcomeScreen()));
  testWidgets('02 register', (t) => shot(t, '02_register', const AuthScreen(register: true)));
  testWidgets('03 home', (t) => shot(t, '03_my_lists', const HomeShell()));
  testWidgets('04 drawer', (t) => shot(t, '04_drawer_smart_lists', const HomeShell(), act: (t) async {
        t.state<ScaffoldState>(find.byType(Scaffold).first).openDrawer();
        await t.pump(const Duration(seconds: 1));
      }));
  testWidgets('05 list', (t) => shot(t, '05_list_pokupki', const ListScreen(listId: 'l2')));
  testWidgets('06 create', (t) => shot(t, '06_create_list', const CreateListScreen(startShared: true)));
  testWidgets('07 task', (t) => shot(t, '07_task_detail', const TaskDetailScreen(taskId: 't0')));
  testWidgets('08 myday', (t) => shot(t, '08_my_day', const ListScreen(smart: SmartList.myDay)));
  testWidgets('09 planned', (t) => shot(t, '09_planned', const ListScreen(smart: SmartList.planned)));
  testWidgets('10 notifications', (t) => shot(t, '10_notifications_requests', const HomeShell(initialTab: 2)));
  testWidgets('11 profile', (t) => shot(t, '11_profile', const HomeShell(initialTab: 3)));
  testWidgets('12 friends', (t) => shot(t, '12_friends', const FriendsScreen()));
  testWidgets('13 bold theme', (t) => shot(t, '13_list_bold_theme', const ListScreen(listId: 'l1'), act: (t) async {
        final s = AppScope.read(t.element(find.byType(ListScreen)));
        s.lists.firstWhere((l) => l.id == 'l1').theme = 'bold';
        s.notifyListeners();
        await t.pump(const Duration(milliseconds: 600));
      }));
  testWidgets('14 dark home', (t) => shot(t, '14_dark_my_lists', const HomeShell(), dark: true));
  testWidgets('15 dark list', (t) => shot(t, '15_dark_list', const ListScreen(listId: 'l6'), dark: true));
}

Future<void> saveThemeModeForTest(ThemeMode m) async => themeMode.value = m;
// ignore: unused_element
ui.Image? _unused;
