import 'dart:ui' show Color;

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import 'models.dart';

/// Локальные напоминания о задачах.
class Reminders {
  Reminders._();
  static final instance = Reminders._();
  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;
  bool enabled = true;

  /// Нажатие на уведомление (payload вида `remsg:<chatId>`).
  void Function(String? payload)? onTap;
  String? launchPayload;

  Future<void> init() async {
    try {
      tzdata.initializeTimeZones();
      try {
        final info = await FlutterTimezone.getLocalTimezone();
        tz.setLocalLocation(tz.getLocation(info.identifier));
      } catch (_) {}
      const android = AndroidInitializationSettings('@mipmap/ic_launcher');
      const ios = DarwinInitializationSettings(
          requestAlertPermission: false, requestBadgePermission: false, requestSoundPermission: false);
      await _plugin.initialize(
        settings: const InitializationSettings(android: android, iOS: ios),
        onDidReceiveNotificationResponse: (r) => onTap?.call(r.payload),
      );
      final launch = await _plugin.getNotificationAppLaunchDetails();
      if (launch?.didNotificationLaunchApp == true) launchPayload = launch!.notificationResponse?.payload;
      final p = await SharedPreferences.getInstance();
      enabled = p.getBool('reminders') ?? true;
      _ready = true;
    } catch (e) {
      debugPrint('notifications init: $e');
    }
  }

  Future<void> requestPermission() async {
    if (!_ready) return;
    await _plugin
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();
    await _plugin
        .resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>()
        ?.requestPermissions(alert: true, badge: true, sound: true);
  }

  Future<void> setEnabled(bool v) async {
    enabled = v;
    final p = await SharedPreferences.getInstance();
    await p.setBool('reminders', v);
    if (!v && _ready) await _plugin.cancelAll();
  }

  int _nid(String id) => id.hashCode & 0x7fffffff;

  Future<void> sync(List<Task> tasks, List<TodoList> lists) async {
    if (!_ready) return;
    try {
      await _plugin.cancelAll();
      if (!enabled) return;
      final now = DateTime.now();
      final upcoming = tasks.where((t) => !t.done && t.reminderAt != null && t.reminderAt!.isAfter(now)).toList()
        ..sort((a, b) => a.reminderAt!.compareTo(b.reminderAt!));
      for (final t in upcoming.take(60)) {
        final list = lists.where((l) => l.id == t.listId).firstOrNull;
        await _plugin.zonedSchedule(
          id: _nid(t.id),
          title: t.title,
          body: list == null ? 'Напоминание' : '${list.emoji ?? '📋'} ${list.name}',
          scheduledDate: tz.TZDateTime.from(t.reminderAt!, tz.local),
          notificationDetails: const NotificationDetails(
            android: AndroidNotificationDetails('reminders', 'Напоминания',
                channelDescription: 'Напоминания о задачах', importance: Importance.high, priority: Priority.high),
            iOS: DarwinNotificationDetails(),
          ),
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        );
      }
    } catch (e) {
      debugPrint('reminders sync: $e');
    }
  }

  /// Тихое всплывающее уведомление о событии в Remember!.
  Future<void> showActivityNotification({
    required String id,
    required String title,
    required String body,
    required int badge,
  }) async {
    if (!_ready) return;
    try {
      await _plugin.show(
        id: _nid(id),
        title: title,
        body: body,
        notificationDetails: NotificationDetails(
          android: const AndroidNotificationDetails(
            'activity_silent',
            'Уведомления Remember!',
            channelDescription: 'Новые сообщения, друзья, списки и задачи',
            importance: Importance.high,
            priority: Priority.high,
            playSound: false,
            enableVibration: false,
          ),
          iOS: DarwinNotificationDetails(
            presentAlert: true,
            presentBadge: true,
            presentSound: false,
            badgeNumber: badge,
          ),
        ),
      );
    } catch (e) {
      debugPrint('activity notification: $e');
    }
  }

  /// Уведомление о новом сообщении REMsg (группируется по чату).
  Future<void> showMessage({
    required String chatId,
    required String title,
    required String body,
    required int badge,
    required bool sound,
    required bool vibrate,
  }) async {
    if (!_ready) return;
    try {
      await _plugin.show(
        id: _nid('remsg:$chatId'),
        title: title,
        body: body,
        payload: 'remsg:$chatId',
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            sound ? 'remsg_messages' : 'remsg_messages_silent',
            sound ? 'Сообщения REMsg' : 'Сообщения REMsg (без звука)',
            channelDescription: 'Новые сообщения в чатах, группах и каналах',
            importance: Importance.high,
            priority: Priority.high,
            playSound: sound,
            enableVibration: vibrate,
            groupKey: 'remsg',
            category: AndroidNotificationCategory.message,
            styleInformation: BigTextStyleInformation(body, contentTitle: title),
            color: const Color(0xFF3390EC),
          ),
          iOS: DarwinNotificationDetails(
            presentAlert: true,
            presentBadge: badge > 0,
            presentSound: sound,
            badgeNumber: badge > 0 ? badge : null,
            threadIdentifier: 'remsg:$chatId',
          ),
        ),
      );
    } catch (e) {
      debugPrint('remsg notification: $e');
    }
  }
}
