// Выход из мессенджера обратно в Remember!: кнопка «‹ Remember!» на каждой корневой вкладке
// и системная «Назад» на корне REMsg (не закрывает приложение).
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:remember/main.dart';
import 'package:remember/messenger/controller.dart';
import 'package:remember/messenger/demo_backend.dart';
import 'package:remember/messenger/messenger.dart';
import 'package:remember/messenger/settings.dart';
import 'package:remember/messenger/ui/shell.dart';
import 'package:remember/screens/home.dart';
import 'package:remember/store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final back = find.byKey(const ValueKey('remsg-back-to-remember'));

  Future<MsController> boot(WidgetTester t, Widget home) async {
    t.view.physicalSize = const Size(1080, 2340);
    t.view.devicePixelRatio = 2.75;
    addTearDown(t.view.reset);
    SharedPreferences.setMockInitialValues({});
    MsSettings.instance.resetForTest();
    final ms = MsController(DemoBackend());
    MsController.install(ms);
    await t.runAsync(() async {
      await ms.start();
      await t.pumpWidget(RememberApp(store: AppStore(demo: true)..loadDemo(), home: home));
    });
    await t.pump(const Duration(seconds: 1));
    return ms;
  }

  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 6; i++) {
      await t.pump(const Duration(milliseconds: 300));
    }
  }

  for (final tab in [0, 1, 2, 3]) {
    testWidgets('вкладка $tab: «‹ Remember!» видна и возвращает на главный', (t) async {
      final ms = await boot(t, const HomeShell());
      final nav = rootNavigatorKey.currentState!;
      nav.push(msRoute(MessengerShell(initialTab: tab)));
      await settle(t);
      expect(find.byType(MessengerShell), findsOneWidget);
      expect(back.hitTestable(), findsOneWidget);
      expect(find.text('Remember!').hitTestable(), findsWidgets);
      await t.tap(back.hitTestable());
      await settle(t);
      expect(find.byType(MessengerShell), findsNothing);
      expect(find.byType(HomeShell), findsOneWidget);
      await t.runAsync(() => ms.stop());
    });
  }

  testWidgets('из глубины (чат открыт поверх) кнопка закрывает весь мессенджер', (t) async {
    final ms = await boot(t, const HomeShell());
    final nav = rootNavigatorKey.currentState!;
    nav.push(msRoute(const MessengerEntry()));
    nav.push(msRoute(const MessengerShell(initialTab: 3)));
    await settle(t);
    await t.tap(back.hitTestable());
    await settle(t);
    expect(find.byType(MessengerShell), findsNothing);
    expect(find.byType(MessengerEntry), findsNothing);
    expect(find.byType(HomeShell), findsOneWidget);
    await t.runAsync(() => ms.stop());
  });

  testWidgets('системная «Назад» в мессенджере ведёт в Remember!', (t) async {
    final ms = await boot(t, const HomeShell());
    rootNavigatorKey.currentState!.push(msRoute(const MessengerEntry()));
    await settle(t);
    expect(find.byType(MessengerShell), findsOneWidget);
    final handled = await t.binding.handlePopRoute();
    await settle(t);
    expect(handled, isTrue);
    expect(find.byType(MessengerShell), findsNothing);
    expect(find.byType(HomeShell), findsOneWidget);
    await t.runAsync(() => ms.stop());
  });

  testWidgets('мессенджер открыт корнем (из уведомления): кнопка и системная «Назад» открывают Remember!', (t) async {
    final ms = await boot(t, const MsThemed(child: MessengerShell()));
    expect(find.byType(HomeShell), findsNothing);
    // системная «Назад» не закрывает приложение, а открывает главный экран
    final handled = await t.binding.handlePopRoute();
    await settle(t);
    expect(handled, isTrue);
    expect(find.byType(HomeShell), findsOneWidget);
    expect(find.byType(MessengerShell), findsNothing);
    await t.runAsync(() => ms.stop());
  });

  testWidgets('корень: кнопка «‹ Remember!» заменяет мессенджер главным экраном', (t) async {
    final ms = await boot(t, const MsThemed(child: MessengerShell()));
    await t.tap(back.hitTestable());
    await settle(t);
    expect(find.byType(HomeShell), findsOneWidget);
    expect(find.byType(MessengerShell), findsNothing);
    await t.runAsync(() => ms.stop());
  });
}
