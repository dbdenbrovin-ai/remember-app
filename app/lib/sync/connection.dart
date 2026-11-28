/// Состояние связи: отличаем «нет интернета» от «сервер не отвечает».
/// Чистая логика без Flutter — покрыта unit-тестами.
library;

enum NetState {
  /// Сервер Supabase отвечает
  online,

  /// У телефона нет интернета (нет сети или ничего не открывается)
  noInternet,

  /// Интернет есть, но сервер недоступен / 5xx / таймаут
  serverDown,
}

/// Результат проверки сервера (auth/v1/health)
enum ServerProbe { ok, http5xx, timeout, error }

/// Перевод HTTP-статуса проверки сервера в результат
ServerProbe probeFromStatus(int status) => status >= 500 ? ServerProbe.http5xx : ServerProbe.ok;

/// [deviceHasNetwork] — connectivity_plus видит Wi‑Fi/мобильную/Ethernet;
/// [internetReachable] — открылся ли общий адрес (generate_204 и т.п.).
NetState classifyConnection({
  required ServerProbe server,
  required bool deviceHasNetwork,
  required bool internetReachable,
}) {
  if (server == ServerProbe.ok) return NetState.online;
  if (!deviceHasNetwork) return NetState.noInternet;
  return internetReachable ? NetState.serverDown : NetState.noInternet;
}

/// Повторные проверки: при «сервер не отвечает» — с нарастающей паузой
/// 5 → 10 → 20 → 40 → 60 с (дальше каждые 60 с), при «нет интернета» — каждые 15 с
/// (плюс мгновенно при смене сети).
class Backoff {
  Backoff({this.base = const Duration(seconds: 5), this.max = const Duration(seconds: 60)});
  final Duration base;
  final Duration max;
  int _attempt = 0;
  int get attempt => _attempt;

  void reset() => _attempt = 0;

  Duration next(NetState state) {
    if (state == NetState.online) {
      reset();
      return Duration.zero;
    }
    if (state == NetState.noInternet) {
      _attempt = 0;
      return const Duration(seconds: 15);
    }
    final ms = base.inMilliseconds * (1 << (_attempt.clamp(0, 10)));
    _attempt++;
    return Duration(milliseconds: ms > max.inMilliseconds ? max.inMilliseconds : ms);
  }
}
