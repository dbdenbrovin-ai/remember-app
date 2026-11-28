// Нижняя навигация на «трудных» устройствах (realme 13: жесты, edge-to-edge,
// крупный шрифт). Скриншоты + проверка, что нажатия по всей ячейке работают.
// Запуск: flutter test test/nav_bar_test.dart --update-goldens
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:remember/main.dart';
import 'package:remember/screens/home.dart';
import 'package:remember/store.dart';
import 'package:remember/widgets/common.dart';
import 'screens_test.dart' as st;

void main() {
  setUpAll(st.loadFonts);

  Future<void> pumpHome(WidgetTester t, {required double scale, required double bottom, int tab = 0}) async {
    const dpr = 2.75;
    t.view.physicalSize = const Size(1080, 2400);
    t.view.devicePixelRatio = dpr;
    t.view.padding = FakeViewPadding(top: 32 * dpr, bottom: bottom * dpr);
    t.view.viewPadding = FakeViewPadding(top: 32 * dpr, bottom: bottom * dpr);
    t.view.systemGestureInsets = FakeViewPadding(bottom: bottom * dpr);
    t.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    await st.saveThemeModeForTest(ThemeMode.light);
    final store = AppStore(demo: true)..loadDemo();
    await t.runAsync(() async {
      await t.pumpWidget(RememberApp(store: store, home: HomeShell(initialTab: tab)));
      for (final el in find.byType(Image).evaluate()) {
        await precacheImage((el.widget as Image).image, el);
      }
    });
    await t.pump();
    await t.pump(const Duration(seconds: 1));
  }

  for (final scale in [1.0, 1.3, 1.5]) {
    for (final bottom in [0.0, 24.0, 48.0]) {
      final tag = 's${scale.toStringAsFixed(1)}_b${bottom.toInt()}';
      testWidgets('nav $tag: подписи по центру, нажатия по всей ячейке', (t) async {
        await pumpHome(t, scale: scale, bottom: bottom);
        final screen = t.view.physicalSize / t.view.devicePixelRatio;
        final labels = ['Списки', 'Поиск', 'Уведомления', 'Профиль'];
        for (var i = 0; i < 4; i++) {
          final cell = t.getRect(find.byKey(ValueKey('nav-$i')));
          // бар целиком выше системной зоны жестов
          expect(cell.bottom, lessThanOrEqualTo(screen.height - bottom + 0.5), reason: 'ячейка $i заходит в зону жестов');
          // ячейка не меньше 48dp
          expect(cell.height, greaterThanOrEqualTo(48));
          // иконка+подпись по центру ячейки (не «съехали вверх»)
          final icon = t.getRect(find.descendant(of: find.byKey(ValueKey('nav-$i')), matching: find.byType(Icon)).first);
          final label = t.getRect(find.text(labels[i]));
          expect(label.bottom, lessThanOrEqualTo(cell.bottom), reason: 'подпись обрезана снизу');
          final mid = (icon.top + label.bottom) / 2;
          expect((mid - cell.center.dy).abs(), lessThan(3), reason: 'содержимое ячейки $i не по центру');
        }
        // нажатия у самого края ячеек (низ, верх, бок) переключают вкладки
        final state = t.state<HomeShellState>(find.byType(HomeShell));
        for (final i in [3, 1, 2, 0]) {
          final cell = t.getRect(find.byKey(ValueKey('nav-$i')));
          for (final p in [
            Offset(cell.center.dx, cell.bottom - 3),
            Offset(cell.center.dx, cell.top + 3),
            Offset(cell.left + 4, cell.center.dy),
          ]) {
            state.go(-1 == i ? 0 : (i + 1) % 4); // уйти с вкладки
            await t.pump();
            await t.tapAt(p);
            await t.pump(const Duration(milliseconds: 400));
            expect(state.tab, i, reason: 'нажатие в $p не попало во вкладку $i');
          }
        }
        state.go(0);
        await t.pump(const Duration(seconds: 1));
        await t.runAsync(() async {
          for (final el in find.byType(Image).evaluate()) {
            await precacheImage((el.widget as Image).image, el);
          }
        });
        await t.pump(const Duration(seconds: 2));
        await expectLater(find.byType(MaterialApp), matchesGoldenFile('../../screenshots/nav/nav_$tag.png'));
      });
    }
  }

  testWidgets('главная: «Мой день» под «Избранным»', (t) async {
    await pumpHome(t, scale: 1.0, bottom: 24);
    final fav = t.getRect(find.text('Избранное'));
    final day = t.getRect(find.text('Мой день'));
    expect(day.top, greaterThan(fav.bottom));
    expect(day.top - fav.bottom, lessThan(90));
    // и в выдвижном меню «Мой день» остался
    t.state<ScaffoldState>(find.byType(Scaffold).first).openDrawer();
    await t.pump(const Duration(seconds: 1));
    expect(find.descendant(of: find.byType(Drawer), matching: find.text('Мой день')), findsOneWidget);
    expect(AppScope.read(t.element(find.byType(HomeShell))).demo, true);
  });
}
