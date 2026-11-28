import 'package:flutter_test/flutter_test.dart';
import 'package:remember/updater.dart';

void main() {
  test('сравнение версий', () {
    expect(Updater.compare('v1.2.0', '1.1.9'), greaterThan(0));
    expect(Updater.compare('1.2.0', '1.2.0'), 0);
    expect(Updater.compare('v1.10.0', '1.9.3'), greaterThan(0));
    expect(Updater.compare('1.2', '1.2.0'), 0);
    expect(Updater.compare('1.2.1', 'v1.3.0'), lessThan(0));
    expect(Updater.compare('2.0.0-beta', '1.9.9'), greaterThan(0));
    expect(Updater.compare('1.2.0+5', '1.2.0'), 0);
  });

  test('разбор ответа GitHub', () {
    final r = ReleaseInfo.fromJson({
      'tag_name': 'v1.3.0',
      'body': 'notes',
      'html_url': 'https://github.com/x/y/releases/tag/v1.3.0',
      'assets': [
        {'name': 'other.txt', 'browser_download_url': 'https://a/other.txt', 'size': 1},
        {'name': 'Remember.apk', 'browser_download_url': 'https://a/Remember.apk', 'size': 64000000},
      ],
    });
    expect(r.version, '1.3.0');
    expect(r.apkUrl, 'https://a/Remember.apk');
    expect(r.apkSize, 64000000);
  });
}
