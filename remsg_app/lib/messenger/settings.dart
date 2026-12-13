// Настройки REMsg (хранятся локально; приватность и папки — на сервере).
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class MsSettings extends ChangeNotifier {
  MsSettings._();
  static final instance = MsSettings._();
  static const _key = 'remsg_settings_v2';

  // оформление
  String theme = 'system'; // system | light | dark
  String accent = '#E497A3';
  double textSize = 16;
  double bubbleRadius = 18;
  String wallpaper = 'sakura';
  /// Закреплённые сообщения (локально на устройстве): chatId → {id, text, author}.
  Map<String, Map<String, String>> pinnedMessages = {};
  Map<String, String> chatWallpapers = {};
  double wallpaperDim = 0.0;
  bool wallpaperMotion = false;
  // уведомления
  bool notifyPrivate = true;
  bool notifyGroups = true;
  bool notifyChannels = true;
  bool notifyPreview = true;
  bool notifySound = true;
  bool notifyVibrate = true;
  bool inAppBanner = true;
  bool inAppSound = true;
  bool badgeCounter = true;
  String sound = 'note';
  // анимации и батарея
  bool animations = true;
  bool autoplayMedia = true;
  bool batterySaver = false;
  // прочее
  String language = 'ru';
  bool sendByEnter = false;
  bool autoDownloadPhotos = true;
  bool largeEmoji = true;
  // перевод
  bool showTranslateButton = true;
  bool translateAllChats = false;
  List<String> translateChatOn = [];
  List<String> translateChatOff = [];
  List<String> doNotTranslate = ['ru'];
  String translateEmail = ''; // опционально для квоты MyMemory; по умолчанию пусто
  bool loaded = false;

  bool get reduceMotion => !animations || batterySaver;

  String wallpaperFor(String? chatId) => (chatId != null ? chatWallpapers[chatId] : null) ?? wallpaper;

  ThemeMode resolveMode(ThemeMode app) => switch (theme) {
    'system' => ThemeMode.system,
    'light' => ThemeMode.light,
    'dark' => ThemeMode.dark,
    _ => app,
  };

  /// Версия оформления: 2 — Liquid Glass (REMsg 1.1.0).
  static const designVersion = 2;

  Map<String, String>? pinnedFor(String chatId) => pinnedMessages[chatId];

  Map<String, dynamic> toJson() => {
    'design': designVersion,
    'pinnedMessages': pinnedMessages,
    'theme': theme,
    'accent': accent,
    'textSize': textSize,
    'bubbleRadius': bubbleRadius,
    'wallpaper': wallpaper,
    'chatWallpapers': chatWallpapers,
    'wallpaperDim': wallpaperDim,
    'wallpaperMotion': wallpaperMotion,
    'notifyPrivate': notifyPrivate,
    'notifyGroups': notifyGroups,
    'notifyChannels': notifyChannels,
    'notifyPreview': notifyPreview,
    'notifySound': notifySound,
    'notifyVibrate': notifyVibrate,
    'inAppBanner': inAppBanner,
    'inAppSound': inAppSound,
    'badgeCounter': badgeCounter,
    'sound': sound,
    'animations': animations,
    'autoplayMedia': autoplayMedia,
    'batterySaver': batterySaver,
    'language': language,
    'sendByEnter': sendByEnter,
    'autoDownloadPhotos': autoDownloadPhotos,
    'largeEmoji': largeEmoji,
    'showTranslateButton': showTranslateButton,
    'translateAllChats': translateAllChats,
    'translateChatOn': translateChatOn,
    'translateChatOff': translateChatOff,
    'doNotTranslate': doNotTranslate,
    'translateEmail': translateEmail,
  };

  void _apply(Map<String, dynamic> j) {
    T v<T>(String k, T d) => j[k] is T ? j[k] as T : d;
    theme = v('theme', theme);
    if (theme == 'app') theme = 'system';
    accent = v('accent', accent);
    textSize = (j['textSize'] as num?)?.toDouble() ?? textSize;
    bubbleRadius = (j['bubbleRadius'] as num?)?.toDouble() ?? bubbleRadius;
    wallpaper = v('wallpaper', wallpaper);
    chatWallpapers = {for (final e in (j['chatWallpapers'] as Map? ?? const {}).entries) e.key.toString(): e.value.toString()};
    wallpaperDim = (j['wallpaperDim'] as num?)?.toDouble() ?? wallpaperDim;
    wallpaperMotion = v('wallpaperMotion', wallpaperMotion);
    notifyPrivate = v('notifyPrivate', notifyPrivate);
    notifyGroups = v('notifyGroups', notifyGroups);
    notifyChannels = v('notifyChannels', notifyChannels);
    notifyPreview = v('notifyPreview', notifyPreview);
    notifySound = v('notifySound', notifySound);
    notifyVibrate = v('notifyVibrate', notifyVibrate);
    inAppBanner = v('inAppBanner', inAppBanner);
    inAppSound = v('inAppSound', inAppSound);
    badgeCounter = v('badgeCounter', badgeCounter);
    sound = v('sound', sound);
    animations = v('animations', animations);
    autoplayMedia = v('autoplayMedia', autoplayMedia);
    batterySaver = v('batterySaver', batterySaver);
    language = v('language', language);
    sendByEnter = v('sendByEnter', sendByEnter);
    autoDownloadPhotos = v('autoDownloadPhotos', autoDownloadPhotos);
    largeEmoji = v('largeEmoji', largeEmoji);
    showTranslateButton = v('showTranslateButton', showTranslateButton);
    translateAllChats = v('translateAllChats', translateAllChats);
    List<String> sl(String k, List<String> d) {
      final x = j[k];
      if (x is List) return [for (final e in x) e.toString()];
      return d;
    }

    translateChatOn = sl('translateChatOn', translateChatOn);
    translateChatOff = sl('translateChatOff', translateChatOff);
    doNotTranslate = sl('doNotTranslate', [language]);
    translateEmail = v('translateEmail', translateEmail);
    pinnedMessages = {
      for (final e in (j['pinnedMessages'] as Map? ?? const {}).entries)
        if (e.value is Map) e.key.toString(): {for (final x in (e.value as Map).entries) x.key.toString(): x.value.toString()},
    };
    // Первый запуск 1.1.0: включаем новое оформление Liquid Glass (роза + сакура).
    final design = (j['design'] as num?)?.toInt() ?? 1;
    if (design < designVersion && j.isNotEmpty) {
      accent = '#E497A3';
      if (wallpaper == 'tg') wallpaper = 'sakura';
      if (bubbleRadius < 18) bubbleRadius = 18;
    }
  }

  Future<void> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getString(_key);
      if (raw != null) _apply(Map<String, dynamic>.from(jsonDecode(raw) as Map));
    } catch (e) {
      debugPrint('remsg settings load: $e');
    }
    loaded = true;
    notifyListeners();
  }

  /// Изменить и сохранить: `MsSettings.instance.update((s) => s.textSize = 18)`.
  Future<void> update(void Function(MsSettings s) f) async {
    f(this);
    notifyListeners();
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_key, jsonEncode(toJson()));
    } catch (e) {
      debugPrint('remsg settings save: $e');
    }
  }

  /// Для тестов и скриншотов.
  void resetForTest() {
    _apply(MsSettings._().toJson());
    chatWallpapers = {};
    pinnedMessages = {};
    translateChatOn = [];
    translateChatOff = [];
    doNotTranslate = [language];
    translateEmail = '';
    loaded = true;
  }
}
