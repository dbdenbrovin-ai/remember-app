// Стабильный идентификатор установки REMsg (для сеансов устройств и кодов входа).
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart' show newId;

class DeviceIdentity {
  const DeviceIdentity(this.id, this.name, this.platform);
  final String id, name, platform;

  static const _key = 'remsg_device_id';
  static DeviceIdentity? _cached;

  /// Один id на установку: хранится в SharedPreferences, создаётся при первом запуске.
  static Future<DeviceIdentity> load() async {
    final c = _cached;
    if (c != null) return c;
    final p = await SharedPreferences.getInstance();
    var id = p.getString(_key);
    if (id == null || id.length < 8) {
      id = newId();
      await p.setString(_key, id);
    }
    return _cached = DeviceIdentity(id, deviceName(), platformName());
  }

  @visibleForTesting
  static void resetForTest() => _cached = null;

  static String platformName() {
    if (kIsWeb) return 'web';
    try {
      if (Platform.isAndroid) return 'android';
      if (Platform.isIOS) return 'ios';
      if (Platform.isWindows) return 'windows';
      if (Platform.isMacOS) return 'macos';
      if (Platform.isLinux) return 'linux';
    } catch (_) {}
    return 'unknown';
  }

  static String deviceName() => switch (platformName()) {
        'android' => 'REMsg на Android',
        'ios' => 'REMsg на iPhone',
        'windows' => 'REMsg Desktop (Windows)',
        'macos' => 'REMsg на Mac',
        'linux' => 'REMsg на Linux',
        _ => 'REMsg',
      };
}
