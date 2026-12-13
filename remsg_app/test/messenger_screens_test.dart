// Скриншоты REMsg 2.0 (демо-сервер). Запуск: flutter test test/messenger_screens_test.dart --update-goldens
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:remsg/main.dart';
import 'package:remsg/messenger/controller.dart';
import 'package:remsg/messenger/demo_backend.dart';
import 'package:remsg/messenger/messenger.dart';
import 'package:remsg/messenger/settings.dart';
import 'package:remsg/messenger/ui/chat_screen.dart';
import 'package:remsg/messenger/ui/profile.dart';
import 'package:remsg/messenger/ui/settings_screens.dart';
import 'package:remsg/messenger/ui/shell.dart';
import 'package:remsg/contacts.dart';
import 'package:remsg/widgets/common.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'test_utils.dart' show loadFonts;

void main() {
  setUpAll(loadFonts);

  Future<void> shot(WidgetTester tester, String name, Widget page,
      {bool dark = false, bool onboarded = true, Future<void> Function(WidgetTester, DemoBackend)? act, void Function(MsSettings)? settings}) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.75;
    tester.view.padding = const FakeViewPadding(top: 26 * 2.75, bottom: 12 * 2.75);
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    themeMode.value = dark ? ThemeMode.dark : ThemeMode.light;
    MsSettings.instance.resetForTest();
    if (dark) MsSettings.instance.theme = 'dark';
    settings?.call(MsSettings.instance);
    final be = DemoBackend(onboarded: onboarded);
    final ms = MsController(be);
    MsController.install(ms);
    final store = ContactsStore(demo: true)..loadDemo();
    await tester.runAsync(() async {
      await ms.start();
      await tester.pumpWidget(RemsgApp(store: store, home: MsThemed(child: page)));
    });
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 400));
    }
    if (act != null) await act(tester, be);
    await tester.runAsync(() async {
      for (final el in find.byType(Image).evaluate()) {
        await precacheImage((el.widget as Image).image, el);
      }
    });
    await tester.pump(const Duration(seconds: 2));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('../screenshots/$name.png'));
    await tester.runAsync(() => ms.stop());
  }

  testWidgets('m01 onboarding', (t) => shot(t, 'm01_onboarding', const MessengerEntry(), onboarded: false));
  testWidgets('m02 onboarding custom', (t) => shot(t, 'm02_onboarding_custom', const MessengerEntry(), onboarded: false, act: (t, _) async {
        await t.tap(find.text('Создать уникальный профиль'));
        await t.pump(const Duration(milliseconds: 500));
        await t.tap(find.text('Продолжить'));
        await t.pump(const Duration(seconds: 1));
      }));
  testWidgets('m03 chats', (t) => shot(t, 'm03_chat_list', const MessengerEntry()));
  testWidgets('m04 chats dark', (t) => shot(t, 'm04_chat_list_dark', const MessengerEntry(), dark: true));
  testWidgets('m05 direct', (t) => shot(t, 'm05_chat_direct', const ChatScreen(chatId: 'd-anya')));
  testWidgets('m06 channel', (t) => shot(t, 'm06_channel_posts', const ChatScreen(chatId: 'news')));
  testWidgets('m07 group', (t) => shot(t, 'm07_group_chat', const ChatScreen(chatId: 'g-family')));
  testWidgets('m08 group dark', (t) => shot(t, 'm08_group_dark', const ChatScreen(chatId: 'g-family'), dark: true));
  testWidgets('m09 comments', (t) async {
    await shot(t, 'm09_channel_comments', const _Thread());
  });
  testWidgets('m10 my profile', (t) => shot(t, 'm10_my_profile', const UserProfileScreen(userId: 'me')));
  testWidgets('m11 friend profile', (t) => shot(t, 'm11_verified_profile', const UserProfileScreen(userId: 'den')));
  testWidgets('m12 profile edit', (t) => shot(t, 'm12_profile_customize', const ProfileEditScreen()));
  testWidgets('m13 profile edit 2', (t) => shot(t, 'm13_profile_widgets', const ProfileEditScreen(), act: (t, _) async {
        await t.drag(find.byType(Scrollable).first, const Offset(0, -1300));
        await t.pump(const Duration(seconds: 1));
      }));
  testWidgets('m14 settings', (t) => shot(t, 'm14_settings', const MessengerShell(initialTab: 3)));
  testWidgets('m15 chat settings', (t) => shot(t, 'm15_chat_settings', const ChatSettingsScreen()));
  testWidgets('m16 wallpapers', (t) => shot(t, 'm16_wallpapers', const WallpaperScreen()));
  testWidgets('m17 notifications', (t) => shot(t, 'm17_notifications_settings', const NotificationsScreen()));
  testWidgets('m18 privacy', (t) => shot(t, 'm18_privacy', const PrivacyScreen()));
  testWidgets('m19 banner', (t) => shot(t, 'm19_inapp_banner', const MessengerEntry(), act: (t, be) async {
        be.simulateIncoming('d-katya', 'katya', 'Ты скоро? Мы уже у кинотеатра 🍿');
        await t.pump(const Duration(milliseconds: 100));
        await t.pump(const Duration(milliseconds: 600));
      }));
  testWidgets('m20 contacts', (t) => shot(t, 'm20_contacts', const MessengerShell(initialTab: 0)));
  testWidgets('m21 info', (t) => shot(t, 'm21_group_info', const ChatInfoScreen(chatId: 'g-family')));
  testWidgets('m22 lavender', (t) => shot(t, 'm22_lavender_theme_chat', const ChatScreen(chatId: 'd-dima'),
      settings: (s) {
        s.accent = '#8C64D8';
        s.wallpaper = 'lavender';
      }));
  testWidgets('m24 emoji panel', (t) => shot(t, 'm24_emoji_panel', const ChatScreen(chatId: 'd-anya'), act: (t, _) async {
        await t.tap(find.byKey(const ValueKey('emoji-toggle')));
        await t.pump(const Duration(milliseconds: 400));
        await t.tap(find.byKey(const ValueKey('emoji-tab-1')));
        await t.pump(const Duration(milliseconds: 300));
        await t.tap(find.byKey(const ValueKey('emoji-😍')));
        await t.pump(const Duration(milliseconds: 300));
      }));
  testWidgets('m25 channel info (@mih)', (t) => shot(t, 'm25_channel_info_verify', const ChatInfoScreen(chatId: 'news')));
  // REMsg 1.1.0 — Liquid Glass в тёмной теме
  testWidgets('m26 settings dark', (t) => shot(t, 'm26_settings_dark', const MessengerShell(initialTab: 3), dark: true));
  testWidgets('m27 direct dark', (t) => shot(t, 'm27_chat_direct_dark', const ChatScreen(chatId: 'd-anya'), dark: true));
  testWidgets('m28 appearance dark', (t) => shot(t, 'm28_appearance_dark', const ChatSettingsScreen(), dark: true));
  testWidgets('m29 profile edit dark', (t) => shot(t, 'm29_profile_edit_dark', const ProfileEditScreen(), dark: true));
  testWidgets('m30 pinned message dark', (t) => shot(t, 'm30_pinned_dark', const ChatScreen(chatId: 'd-anya'), dark: true, settings: (s) {
        s.wallpaper = 'midnight';
        s.pinnedMessages['d-anya'] = {'id': 'x', 'text': 'Встречаемся в 19:00 у кинотеатра 🍿', 'author': 'Аня'};
      }));
  testWidgets('m23 ios chats', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    try {
      await shot(t, 'm23_ios_chat_list', const MessengerEntry());
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}

class _Thread extends StatelessWidget {
  const _Thread();
  @override
  Widget build(BuildContext context) {
    final be = MsController.instance.backend as DemoBackend;
    final id = be.msgs.keys.firstWhere((k) => k.startsWith('thread:')).substring(7);
    return ChatScreen(chatId: 'news', threadRoot: be.msgs['news']!.firstWhere((m) => m.id == id));
  }
}
