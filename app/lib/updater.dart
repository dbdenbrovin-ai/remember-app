import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'theme.dart';
import 'widgets/common.dart';

/// Автообновление Android-версии через GitHub Releases.
/// Источник: последний релиз репозитория, файл Remember.apk.
class Updater {
  static const repo = 'dbdenbrovin-ai/remember-app';
  static const assetName = 'Remember.apk';
  static const _checkEvery = Duration(hours: 6);
  static const _ch = MethodChannel('app.remember/updater');
  static bool _dialogOpen = false;

  static bool get supported => debugForceSupported || Platform.isAndroid;
  @visibleForTesting
  static bool debugForceSupported = false;

  /// Текущая версия приложения (из сборки, не из кода).
  static Future<PackageInfo> info() => PackageInfo.fromPlatform();

  /// Сравнение версий вида 1.2.3 (буква v и суффиксы -beta/+build игнорируются).
  static int compare(String a, String b) {
    List<int> parse(String v) {
      final core = v.trim().replaceFirst(RegExp(r'^[vV]'), '').split(RegExp(r'[-+ ]')).first;
      final parts = core.split('.').map((e) => int.tryParse(e) ?? 0).toList();
      while (parts.length < 3) {
        parts.add(0);
      }
      return parts;
    }

    final x = parse(a), y = parse(b);
    for (var i = 0; i < 3; i++) {
      if (x[i] != y[i]) return x[i].compareTo(y[i]);
    }
    return 0;
  }

  static Future<ReleaseInfo?> fetchLatest() async {
    final c = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      final req = await c.getUrl(Uri.parse('https://api.github.com/repos/$repo/releases/latest'));
      req.headers
        ..set('Accept', 'application/vnd.github+json')
        ..set('User-Agent', 'Remember-App-Updater')
        ..set('X-GitHub-Api-Version', '2022-11-28');
      final resp = await req.close().timeout(const Duration(seconds: 15));
      final body = await resp.transform(utf8.decoder).join();
      if (resp.statusCode != 200) return null;
      return ReleaseInfo.fromJson(jsonDecode(body) as Map<String, dynamic>);
    } finally {
      c.close(force: true);
    }
  }

  /// Проверка при запуске/появлении интернета — не чаще раза в 6 часов.
  /// [force] — кнопка «Проверить обновления»: всегда проверяет и сообщает результат.
  static Future<void> check(BuildContext context, {bool force = false}) async {
    if (!supported || _dialogOpen) return;
    final prefs = await SharedPreferences.getInstance();
    final last = DateTime.fromMillisecondsSinceEpoch(prefs.getInt('upd_last_check') ?? 0);
    if (!force && DateTime.now().difference(last) < _checkEvery) return;
    ReleaseInfo? rel;
    try {
      rel = await fetchLatest();
    } catch (_) {
      if (force && context.mounted) context.toast('Не удалось проверить обновления — нет интернета?');
      return;
    }
    await prefs.setInt('upd_last_check', DateTime.now().millisecondsSinceEpoch);
    final pi = await info();
    if (!context.mounted) return;
    if (rel == null || rel.apkUrl == null) {
      if (force) context.toast('Релизы пока не опубликованы');
      return;
    }
    if (compare(rel.version, pi.version) <= 0) {
      if (force) context.toast('У вас последняя версия ${pi.version} ✨');
      return;
    }
    _dialogOpen = true;
    try {
      await showUpdateDialog(context, rel, pi.version);
    } finally {
      _dialogOpen = false;
    }
  }

  static Future<String> _cacheDir() async => (await _ch.invokeMethod<String>('cacheDir'))!;
  static Future<void> _install(String path) => _ch.invokeMethod('install', {'path': path});
}

class ReleaseInfo {
  ReleaseInfo({required this.tag, required this.notes, required this.apkUrl, required this.apkSize, required this.page});
  final String tag;
  final String notes;
  final String? apkUrl;
  final int apkSize;
  final String? page;
  String get version => tag.replaceFirst(RegExp(r'^[vV]'), '');
  factory ReleaseInfo.fromJson(Map<String, dynamic> j) {
    final assets = (j['assets'] as List? ?? const []).cast<Map<String, dynamic>>();
    final apk = assets.where((a) => a['name'] == Updater.assetName).firstOrNull ??
        assets.where((a) => (a['name'] as String? ?? '').endsWith('.apk')).firstOrNull;
    return ReleaseInfo(
      tag: j['tag_name'] as String? ?? '0.0.0',
      notes: (j['body'] as String? ?? '').trim(),
      apkUrl: apk?['browser_download_url'] as String?,
      apkSize: (apk?['size'] as num?)?.toInt() ?? 0,
      page: j['html_url'] as String?,
    );
  }
}

String _plainNotes(String md) => md
    .split('\n')
    .map((l) => l.replaceFirst(RegExp(r'^\s*#+\s*'), '').replaceFirst(RegExp(r'^\s*[-*]\s+'), '•  ').replaceAll('**', ''))
    .join('\n')
    .trim();

Future<void> showUpdateDialog(BuildContext context, ReleaseInfo rel, String current) {
  return showDialog(
    context: context,
    barrierDismissible: false,
    builder: (c) => _UpdateDialog(rel: rel, current: current),
  );
}

class _UpdateDialog extends StatefulWidget {
  const _UpdateDialog({required this.rel, required this.current});
  final ReleaseInfo rel;
  final String current;
  @override
  State<_UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<_UpdateDialog> {
  double? _progress; // null — ещё не качаем
  int _got = 0, _total = 0;
  String? _error;
  String? _file;
  HttpClient? _client;
  bool _cancelled = false;

  Future<void> _download() async {
    setState(() {
      _progress = 0;
      _error = null;
      _cancelled = false;
    });
    try {
      final dir = Directory('${await Updater._cacheDir()}/updates');
      await dir.create(recursive: true);
      for (final f in dir.listSync()) {
        try {
          f.deleteSync();
        } catch (_) {}
      }
      final file = File('${dir.path}/Remember-${widget.rel.version}.apk');
      final c = _client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
      final req = await c.getUrl(Uri.parse(widget.rel.apkUrl!));
      req.headers.set('User-Agent', 'Remember-App-Updater');
      req.headers.set('Accept', 'application/octet-stream');
      final resp = await req.close();
      if (resp.statusCode != 200) throw 'HTTP ${resp.statusCode}';
      _total = resp.contentLength > 0 ? resp.contentLength : widget.rel.apkSize;
      final sink = file.openWrite();
      _got = 0;
      var lastUi = DateTime.now();
      await for (final chunk in resp) {
        if (_cancelled) break;
        sink.add(chunk);
        _got += chunk.length;
        if (DateTime.now().difference(lastUi).inMilliseconds > 120 && mounted) {
          lastUi = DateTime.now();
          setState(() => _progress = _total > 0 ? _got / _total : null);
        }
      }
      await sink.close();
      c.close(force: true);
      if (_cancelled) {
        if (await file.exists()) await file.delete();
        if (mounted) setState(() => _progress = null);
        return;
      }
      if (_total > 0 && _got < _total) throw 'Файл скачан не полностью';
      _file = file.path;
      if (mounted) setState(() => _progress = 1);
      await _installNow();
    } catch (e) {
      if (mounted && !_cancelled) setState(() => _error = 'Не удалось скачать обновление: $e');
    }
  }

  Future<void> _installNow() async {
    try {
      await Updater._install(_file!);
    } on PlatformException catch (e) {
      if (mounted) setState(() => _error = e.message ?? 'Не удалось открыть установщик');
    }
  }

  @override
  void dispose() {
    _cancelled = true;
    _client?.close(force: true);
    super.dispose();
  }

  String _mb(int b) => (b / 1024 / 1024).toStringAsFixed(1);

  @override
  Widget build(BuildContext context) {
    final notes = _plainNotes(widget.rel.notes);
    final downloading = _progress != null && _file == null && _error == null;
    final ready = _file != null;
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      clipBehavior: Clip.antiAlias,
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          padding: const EdgeInsets.fromLTRB(22, 22, 22, 18),
          decoration: const BoxDecoration(gradient: RC.gradient),
          child: Row(children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.22), borderRadius: BorderRadius.circular(16)),
              child: const Icon(Icons.system_update_rounded, color: Colors.white, size: 30),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Доступно обновление v${widget.rel.version}',
                    style: const TextStyle(color: Colors.white, fontSize: 18.5, fontWeight: FontWeight.w800)),
                const SizedBox(height: 2),
                Text('У вас v${widget.current}${widget.rel.apkSize > 0 ? ' · ${_mb(widget.rel.apkSize)} МБ' : ''}',
                    style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontWeight: FontWeight.w600)),
              ]),
            ),
          ]),
        ),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(22, 16, 22, 4),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Что нового', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5, color: context.ink)),
              const SizedBox(height: 6),
              Text(notes.isEmpty ? 'Исправления и улучшения.' : notes,
                  style: TextStyle(color: context.muted, fontWeight: FontWeight.w600, height: 1.35)),
            ]),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 12, 22, 0),
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            child: downloading
                ? Column(key: const ValueKey('p'), crossAxisAlignment: CrossAxisAlignment.start, children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: LinearProgressIndicator(
                        value: _progress,
                        minHeight: 10,
                        backgroundColor: RC.primary.withValues(alpha: 0.12),
                        color: RC.primary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                        _total > 0
                            ? 'Скачано ${_mb(_got)} из ${_mb(_total)} МБ · ${((_progress ?? 0) * 100).round()}%'
                            : 'Скачиваем…',
                        style: TextStyle(color: context.muted, fontWeight: FontWeight.w700, fontSize: 13)),
                  ])
                : _error != null
                    ? Text(_error!, key: const ValueKey('e'), style: const TextStyle(color: RC.danger, fontWeight: FontWeight.w700))
                    : ready
                        ? Text('Файл скачан. Если установщик не открылся — нажмите «Установить» и разрешите установку из этого источника.',
                            key: const ValueKey('r'), style: TextStyle(color: context.muted, fontWeight: FontWeight.w600))
                        : const SizedBox(key: ValueKey('n')),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
          child: Row(children: [
            Expanded(
              child: TextButton(
                onPressed: () {
                  _cancelled = true;
                  _client?.close(force: true);
                  Navigator.pop(context);
                },
                child: Text(downloading ? 'Отмена' : 'Позже',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5, color: context.muted)),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 2,
              child: GradientButton(
                label: ready ? 'Установить' : (_error != null ? 'Повторить' : 'Обновить'),
                icon: ready ? Icons.install_mobile_rounded : Icons.download_rounded,
                loading: downloading,
                onPressed: downloading ? null : (ready ? _installNow : _download),
              ),
            ),
          ]),
        ),
      ]),
    );
  }
}
