// Перевод сообщений: MyMemory (основной, без ключа) и неофициальный Google clients5 (запасной).
// Никаких секретов в приложении. Кэш — на устройстве.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'emoji.dart';
import 'models.dart';
import 'settings.dart';

const kMyMemoryMaxBytes = 500;
const _ua = 'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36';

typedef TranslateGet = Future<({int status, String body})> Function(Uri uri, {Duration timeout});

class Translation {
  const Translation({required this.text, required this.sourceLang, required this.targetLang, required this.provider});
  final String text;
  final String sourceLang;
  final String targetLang;
  final String provider; // mymemory | google
}

class TranslateException implements Exception {
  const TranslateException(this.code, [this.detail]);
  final String code; // offline, quota, empty, network, parse
  final String? detail;
  String get message => switch (code) {
    'offline' => 'Нет сети. Перевод будет доступен, когда появится интернет.',
    'quota' => 'Дневной лимит перевода исчерпан. Попробуйте позже.',
    'empty' => 'Нечего переводить.',
    _ => 'Не удалось перевести сообщение. Попробуйте ещё раз.',
  };
  @override
  String toString() => 'TranslateException($code)';
}

enum TrStatus { idle, loading, ready, error }

class TrEntry {
  const TrEntry({this.status = TrStatus.idle, this.result, this.error, this.showOriginal = false});
  final TrStatus status;
  final Translation? result;
  final String? error;
  final bool showOriginal;
  TrEntry copyWith({TrStatus? status, Translation? result, String? error, bool clearError = false, bool? showOriginal}) => TrEntry(
    status: status ?? this.status,
    result: result ?? this.result,
    error: clearError ? null : (error ?? this.error),
    showOriginal: showOriginal ?? this.showOriginal,
  );
}

/// Стоит ли предлагать перевод (не пустое и не одни эмодзи).
bool shouldOfferTranslate(String text) {
  final t = text.trim();
  if (t.isEmpty) return false;
  if (isJumboEmoji(t)) return false;
  for (final r in t.runes) {
    final letter =
        (r >= 0x41 && r <= 0x5A) ||
        (r >= 0x61 && r <= 0x7A) ||
        (r >= 0x400 && r <= 0x52F) ||
        (r >= 0x370 && r <= 0x3FF) ||
        (r >= 0xC0 && r <= 0x24F) ||
        (r >= 0x1E00 && r <= 0x1EFF) ||
        (r >= 0x4E00 && r <= 0x9FFF) ||
        (r >= 0x30 && r <= 0x39);
    if (letter) return true;
  }
  return false;
}

/// Нарезать текст так, чтобы каждый кусок был не длиннее [maxBytes] в UTF-8 (лимит MyMemory).
List<String> splitForMyMemory(String text, {int maxBytes = kMyMemoryMaxBytes}) {
  if (utf8.encode(text).length <= maxBytes) return [text];
  final out = <String>[];
  // сначала по абзацам и предложениям
  final parts = <String>[];
  final sentences = RegExp(r'(?<=[.!?…\n])\s+');
  for (final para in text.split('\n')) {
    parts.addAll(para.split(sentences).where((s) => s.isNotEmpty));
    if (para.endsWith('\n') || text.contains('\n')) {
      /* keep newlines by joining later with space if needed */
    }
  }
  if (parts.isEmpty) parts.add(text);

  var buf = StringBuffer();
  var bufBytes = 0;
  void flush() {
    final s = buf.toString();
    if (s.isNotEmpty) out.add(s);
    buf = StringBuffer();
    bufBytes = 0;
  }

  void appendChunk(String s) {
    final b = utf8.encode(s).length;
    if (b > maxBytes) {
      flush();
      // режем по графемам
      var acc = StringBuffer();
      var accB = 0;
      for (final g in s.charactersOrUnits) {
        final gb = utf8.encode(g).length;
        if (accB + gb > maxBytes && accB > 0) {
          out.add(acc.toString());
          acc = StringBuffer();
          accB = 0;
        }
        acc.write(g);
        accB += gb;
      }
      if (accB > 0) out.add(acc.toString());
      return;
    }
    if (bufBytes > 0 && bufBytes + 1 + b > maxBytes) flush();
    if (bufBytes > 0) {
      buf.write(' ');
      bufBytes += 1;
    }
    buf.write(s);
    bufBytes += b;
  }

  for (final p in parts) {
    appendChunk(p);
  }
  flush();
  return out.isEmpty ? [text] : out;
}

extension on String {
  Iterable<String> get charactersOrUnits {
    // без прямой зависимости здесь: режем по рунам (суррогатные пары — одна руна)
    return [for (final r in runes) String.fromCharCode(r)];
  }
}

class MsTranslate extends ChangeNotifier {
  // ignore: prefer_initializing_formals
  MsTranslate({TranslateGet? httpGet, SharedPreferences? prefs}) : _httpGet = httpGet ?? _defaultGet, _prefs = prefs;

  static MsTranslate? _instance;
  static MsTranslate get instance => _instance ??= MsTranslate();
  static void install(MsTranslate t) => _instance = t;
  static bool get hasInstance => _instance != null;

  @visibleForTesting
  static void resetForTest({TranslateGet? httpGet}) {
    _instance = MsTranslate(httpGet: httpGet);
  }

  final TranslateGet _httpGet;
  SharedPreferences? _prefs;
  final _mem = <String, Translation>{};
  final _entries = <String, TrEntry>{};
  final _inflight = <String, Future<Translation>>{};
  bool _cacheLoaded = false;

  static const _cacheKey = 'remsg_tr_v1';
  static const _maxCache = 300;

  String get target => MsSettings.instance.language == 'en' ? 'en' : 'ru';

  bool isChatOn(String chatId) {
    final s = MsSettings.instance;
    if (s.translateChatOff.contains(chatId)) return false;
    return s.translateAllChats || s.translateChatOn.contains(chatId);
  }

  Future<void> setChatOn(String chatId, bool on) async {
    final s = MsSettings.instance;
    await s.update((x) {
      final onSet = List<String>.of(x.translateChatOn);
      final offSet = List<String>.of(x.translateChatOff);
      if (on) {
        offSet.remove(chatId);
        if (!x.translateAllChats && !onSet.contains(chatId)) onSet.add(chatId);
      } else {
        onSet.remove(chatId);
        if (x.translateAllChats && !offSet.contains(chatId)) offSet.add(chatId);
      }
      x.translateChatOn = onSet;
      x.translateChatOff = offSet;
    });
    notifyListeners();
  }

  TrEntry entry(String messageId) => _entries[_ek(messageId)] ?? const TrEntry();

  String _ek(String messageId) => '$messageId|$target';

  String _ck(String text) => '$target:${_fnv(text)}:${text.length}';

  int _fnv(String s) {
    var h = 2166136261;
    for (final u in s.codeUnits) {
      h ^= u;
      h = (h * 16777619) & 0xFFFFFFFF;
    }
    return h;
  }

  Future<void> _ensureCache() async {
    if (_cacheLoaded) return;
    _cacheLoaded = true;
    try {
      _prefs ??= await SharedPreferences.getInstance();
      final raw = _prefs!.getString(_cacheKey);
      if (raw == null) return;
      final map = jsonDecode(raw);
      if (map is Map) {
        for (final e in map.entries) {
          final v = e.value;
          if (v is Map) {
            _mem[e.key.toString()] = Translation(
              text: v['t']?.toString() ?? '',
              sourceLang: v['s']?.toString() ?? '',
              targetLang: v['d']?.toString() ?? target,
              provider: v['p']?.toString() ?? 'mymemory',
            );
          }
        }
      }
    } catch (e) {
      debugPrint('remsg translate cache: $e');
    }
  }

  Future<void> _persist() async {
    try {
      _prefs ??= await SharedPreferences.getInstance();
      final keys = _mem.keys.toList();
      final keep = keys.length <= _maxCache ? keys : keys.sublist(keys.length - _maxCache);
      final j = {
        for (final k in keep) k: {'t': _mem[k]!.text, 's': _mem[k]!.sourceLang, 'd': _mem[k]!.targetLang, 'p': _mem[k]!.provider},
      };
      await _prefs!.setString(_cacheKey, jsonEncode(j));
    } catch (e) {
      debugPrint('remsg translate persist: $e');
    }
  }

  /// Показать/скрыть оригинал у уже переведённого сообщения.
  void toggleOriginal(String messageId) {
    final k = _ek(messageId);
    final e = _entries[k] ?? const TrEntry();
    if (e.result == null) return;
    _entries[k] = e.copyWith(showOriginal: !e.showOriginal);
    notifyListeners();
  }

  /// Перевести одно сообщение (меню «Перевести»).
  Future<void> translateMessage(MsMessage m) async {
    if (m.isDeleted || !shouldOfferTranslate(m.body)) return;
    await _run(m.id, m.body);
  }

  /// Автоперевод видимых сообщений, если в чате включена полоска.
  Future<void> ensureMany(Iterable<MsMessage> msgs) async {
    final list = [
      for (final m in msgs)
        if (!m.isDeleted && m.kind == 'text' && shouldOfferTranslate(m.body)) m,
    ];
    for (final m in list) {
      final e = entry(m.id);
      if (e.status == TrStatus.ready || e.status == TrStatus.loading) continue;
      unawaited(_run(m.id, m.body));
    }
  }

  Future<void> _run(String id, String body) async {
    final k = _ek(id);
    if (_entries[k]?.status == TrStatus.loading) return;
    await _ensureCache();
    final cached = _mem[_ck(body)];
    if (cached != null && cached.text.isNotEmpty) {
      _entries[k] = TrEntry(status: TrStatus.ready, result: cached);
      notifyListeners();
      return;
    }
    _entries[k] = const TrEntry(status: TrStatus.loading);
    notifyListeners();
    try {
      final tr = await translateText(body);
      if (_shouldSkip(tr.sourceLang)) {
        _entries[k] = const TrEntry(status: TrStatus.idle);
        notifyListeners();
        return;
      }
      _mem[_ck(body)] = tr;
      unawaited(_persist());
      _entries[k] = TrEntry(status: TrStatus.ready, result: tr);
      notifyListeners();
    } catch (e) {
      final msg = e is TranslateException ? e.message : const TranslateException('network').message;
      _entries[k] = TrEntry(status: TrStatus.error, error: msg);
      notifyListeners();
    }
  }

  bool _shouldSkip(String source) {
    if (source.isEmpty) return false;
    final s = source.toLowerCase();
    final lang = s.length >= 2 ? s.substring(0, 2) : s;
    if (lang == target) return true;
    return MsSettings.instance.doNotTranslate.contains(lang);
  }

  /// Публичный перевод произвольного текста (для тестов и UI).
  Future<Translation> translateText(String text) async {
    final trimmed = text.trim();
    if (!shouldOfferTranslate(trimmed)) throw const TranslateException('empty');
    final tgt = target;
    await _ensureCache();
    final cached = _mem[_ck(trimmed)];
    if (cached != null) return cached;

    final existing = _inflight[trimmed];
    if (existing != null) return existing;
    final fut = _translateFresh(trimmed, tgt);
    _inflight[trimmed] = fut;
    try {
      final tr = await fut;
      if (tr.text.isNotEmpty) {
        _mem[_ck(trimmed)] = tr;
        unawaited(_persist());
      }
      return tr;
    } finally {
      _inflight.remove(trimmed);
    }
  }

  Future<Translation> _translateFresh(String text, String tgt) async {
    try {
      return await _myMemory(text, tgt);
    } on TranslateException catch (e) {
      if (e.code == 'empty') rethrow;
      try {
        return await _google(text, tgt);
      } on TranslateException catch (g) {
        // если MyMemory упёрся в квоту, а Google тоже не смог — показываем квоту, иначе сеть
        if (e.code == 'quota' && g.code != 'offline') throw e;
        rethrow;
      }
    } catch (e) {
      try {
        return await _google(text, tgt);
      } catch (g) {
        if (e is TranslateException) throw e;
        if (g is TranslateException) rethrow;
        throw TranslateException(_isOffline(e) ? 'offline' : 'network', e.toString());
      }
    }
  }

  bool _isOffline(Object e) =>
      e is SocketException ||
      e is TimeoutException ||
      (e is OSError) ||
      e.toString().contains('Failed host lookup') ||
      e.toString().contains('Network is unreachable') ||
      e.toString().contains('Connection refused');

  Future<Translation> _myMemory(String text, String tgt) async {
    final chunks = splitForMyMemory(text);
    final pieces = <String>[];
    var detected = '';
    for (final c in chunks) {
      final uri = Uri.https('api.mymemory.translated.net', '/get', {
        'q': c,
        'langpair': 'Autodetect|$tgt',
        if (MsSettings.instance.translateEmail.trim().isNotEmpty) 'de': MsSettings.instance.translateEmail.trim(),
      });
      final res = await _get(uri, const Duration(seconds: 8));
      if (res.status == 429 || res.status == 403) throw const TranslateException('quota');
      if (res.status == 0) throw const TranslateException('offline');
      if (res.status != 200) throw TranslateException('network', 'HTTP ${res.status}');
      late final Map<String, dynamic> j;
      try {
        j = jsonDecode(res.body) as Map<String, dynamic>;
      } catch (_) {
        throw const TranslateException('parse');
      }
      final status = j['responseStatus'];
      final finished = j['quotaFinished'] == true;
      final details = (j['responseDetails'] ?? '').toString().toLowerCase();
      if (finished || details.contains('quota') || (status is num && status == 429)) {
        throw const TranslateException('quota');
      }
      if (status is num && status != 200) {
        throw TranslateException('network', details);
      }
      final data = j['responseData'];
      if (data is! Map) throw const TranslateException('parse');
      final out = (data['translatedText'] ?? '').toString();
      if (out.isEmpty) throw const TranslateException('parse');
      // MyMemory sometimes returns "QUERY LENGTH LIMIT EXCEEDED..." as the text
      if (out.toUpperCase().contains('QUERY LENGTH LIMIT') || out.toUpperCase().contains('QUOTA')) {
        throw const TranslateException('quota');
      }
      final det = (data['detectedLanguage'] ?? '').toString();
      if (det.isNotEmpty) detected = det;
      pieces.add(out);
    }
    return Translation(text: pieces.join(' '), sourceLang: detected, targetLang: tgt, provider: 'mymemory');
  }

  Future<Translation> _google(String text, String tgt) async {
    final uri = Uri.https('clients5.google.com', '/translate_a/t', {'client': 'dict-chrome-ex', 'sl': 'auto', 'tl': tgt, 'q': text});
    final res = await _get(uri, const Duration(seconds: 6), ua: true);
    if (res.status == 429 || res.status == 403) throw const TranslateException('quota');
    if (res.status == 0) throw const TranslateException('offline');
    if (res.status != 200) throw TranslateException('network', 'HTTP ${res.status}');
    try {
      final j = jsonDecode(res.body);
      // [["Hello…","ru"]]  or  ["Hello…"]  or  [[["Hello…","ru",...]]]
      String out = '';
      String detected = '';
      void take(dynamic v) {
        if (out.isNotEmpty) return;
        if (v is String && v.isNotEmpty) out = v;
      }

      if (j is List && j.isNotEmpty) {
        final first = j.first;
        if (first is List) {
          take(first.isNotEmpty ? first.first : null);
          if (first.length > 1 && first[1] is String) detected = first[1] as String;
        } else {
          take(first);
        }
        if (j.length > 1 && j[1] is String) detected = j[1] as String;
      } else if (j is String) {
        out = j;
      }
      if (out.isEmpty) throw const TranslateException('parse');
      return Translation(text: out, sourceLang: detected, targetLang: tgt, provider: 'google');
    } catch (e) {
      if (e is TranslateException) rethrow;
      throw const TranslateException('parse');
    }
  }

  Future<({int status, String body})> _get(Uri uri, Duration timeout, {bool ua = false}) async {
    try {
      return await _httpGet(uri, timeout: timeout);
    } catch (e) {
      if (_isOffline(e)) throw const TranslateException('offline');
      throw TranslateException('network', e.toString());
    }
  }
}

Future<({int status, String body})> _defaultGet(Uri uri, {Duration timeout = const Duration(seconds: 8)}) async {
  final c = HttpClient()
    ..connectionTimeout = timeout
    ..userAgent = _ua;
  try {
    final req = await c.getUrl(uri).timeout(timeout);
    req.headers.set(HttpHeaders.userAgentHeader, _ua);
    req.headers.set(HttpHeaders.acceptHeader, 'application/json,text/plain,*/*');
    final res = await req.close().timeout(timeout);
    final body = await res.transform(utf8.decoder).join().timeout(timeout);
    return (status: res.statusCode, body: body);
  } on SocketException {
    return (status: 0, body: '');
  } on TimeoutException {
    return (status: 0, body: '');
  } finally {
    c.close(force: true);
  }
}
