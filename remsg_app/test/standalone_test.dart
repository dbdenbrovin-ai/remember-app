// REMsg — самостоятельное приложение: нет кнопок «Назад в Remember!», нет упоминаний Remember!,
// системная «Назад» на корне не уводит в другое приложение, экран входа — собственный.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:remsg/auth.dart';
import 'package:remsg/contacts.dart';
import 'package:remsg/main.dart';
import 'package:remsg/messenger/controller.dart';
import 'package:remsg/messenger/demo_backend.dart';
import 'package:remsg/messenger/messenger.dart';
import 'package:remsg/messenger/settings.dart';
import 'package:remsg/messenger/ui/shell.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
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
      await t.pumpWidget(RemsgApp(store: ContactsStore(demo: true)..loadDemo(), home: home));
    });
    await t.pump(const Duration(seconds: 1));
    return ms;
  }

  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 6; i++) {
      await t.pump(const Duration(milliseconds: 300));
    }
  }

  Finder rememberText() => find.byWidgetPredicate((w) => w is Text && ((w.data ?? w.textSpan?.toPlainText() ?? '').contains('Remember')));

  for (final tab in [0, 1, 2, 3]) {
    testWidgets('вкладка $tab: нет кнопки и текста «Remember!»', (t) async {
      final ms = await boot(t, MessengerShell(initialTab: tab));
      await settle(t);
      expect(find.byType(MessengerShell), findsOneWidget);
      expect(find.byKey(const ValueKey('remsg-back-to-remember')), findsNothing);
      expect(rememberText(), findsNothing);
      expect(find.byType(BackButton), findsNothing);
      await t.runAsync(() => ms.stop());
    });
  }

  testWidgets('корень мессенджера: системная «Назад» не открывает другой экран', (t) async {
    final ms = await boot(t, const MessengerEntry());
    await settle(t);
    expect(find.byType(MessengerShell), findsOneWidget);
    final handled = await t.binding.handlePopRoute();
    await settle(t);
    // Навигатору некуда возвращаться — система сама сворачивает приложение.
    expect(handled, isFalse);
    expect(find.byType(MessengerShell), findsOneWidget);
    await t.runAsync(() => ms.stop());
  });

  testWidgets('экран приветствия REMsg ведёт на регистрацию и вход', (t) async {
    final ms = await boot(t, const WelcomeScreen());
    expect(find.text('REMsg'), findsOneWidget);
    expect(rememberText(), findsNothing);
    await t.tap(find.byKey(const ValueKey('welcome-start')));
    await settle(t);
    expect(find.byType(AuthScreen), findsOneWidget);
    expect(find.byKey(const ValueKey('auth-nick')), findsOneWidget);
    expect(rememberText(), findsNothing);
    await t.tap(find.byKey(const ValueKey('auth-submit')));
    await settle(t);
    expect(find.text('Как вас зовут?'), findsOneWidget);
    await t.runAsync(() => ms.stop());
  });
}
