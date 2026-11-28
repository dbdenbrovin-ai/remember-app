import 'package:flutter_test/flutter_test.dart';
import 'package:remember/sync/connection.dart';

void main() {
  test('сервер отвечает — online при любой сети', () {
    for (final dev in [true, false]) {
      for (final inet in [true, false]) {
        expect(classifyConnection(server: ServerProbe.ok, deviceHasNetwork: dev, internetReachable: inet), NetState.online);
      }
    }
  });

  test('нет сети на телефоне — «нет интернета»', () {
    for (final p in [ServerProbe.timeout, ServerProbe.error, ServerProbe.http5xx]) {
      expect(classifyConnection(server: p, deviceHasNetwork: false, internetReachable: false), NetState.noInternet);
    }
  });

  test('сеть есть, но интернет не открывается — «нет интернета»', () {
    expect(classifyConnection(server: ServerProbe.timeout, deviceHasNetwork: true, internetReachable: false), NetState.noInternet);
  });

  test('интернет есть, сервер 5xx / таймаут / ошибка — «нет подключения к серверу»', () {
    for (final p in [ServerProbe.timeout, ServerProbe.error, ServerProbe.http5xx]) {
      expect(classifyConnection(server: p, deviceHasNetwork: true, internetReachable: true), NetState.serverDown);
    }
  });

  test('статусы проверки сервера', () {
    expect(probeFromStatus(200), ServerProbe.ok);
    expect(probeFromStatus(401), ServerProbe.ok); // сервер жив, просто не пустил
    expect(probeFromStatus(503), ServerProbe.http5xx);
    expect(probeFromStatus(522), ServerProbe.http5xx);
  });

  test('повторы с нарастающей паузой и сброс', () {
    final b = Backoff();
    final seq = [for (var i = 0; i < 7; i++) b.next(NetState.serverDown).inSeconds];
    expect(seq, [5, 10, 20, 40, 60, 60, 60]);
    expect(b.next(NetState.noInternet).inSeconds, 15);
    expect(b.next(NetState.serverDown).inSeconds, 5); // после смены состояния — заново
    b.next(NetState.serverDown);
    expect(b.next(NetState.online), Duration.zero);
    expect(b.next(NetState.serverDown).inSeconds, 5);
  });
}
