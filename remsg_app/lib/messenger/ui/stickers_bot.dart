// REMsg 1.2.0: бот @Stickers — создание стикерпаков и эмодзи-паков командами, как в Telegram.
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../controller.dart';
import '../models.dart';
import 'common.dart';

/// Команды для подсказок над полем ввода.
const stickersBotCommands = <(String, String)>[
  ('/newpack', 'Новый стикерпак'),
  ('/newemojipack', 'Новый эмодзи-пак'),
  ('/addsticker', 'Добавить в пак'),
  ('/mypacks', 'Мои паки'),
  ('/publish', 'Опубликовать'),
  ('/delpack', 'Удалить пак'),
];

enum _Step { idle, title, shortName, image, emoji }

/// Диалог с ботом: состояние хранится на клиенте, ответы бот пишет в чат через remsg_bot_reply.
class StickersBot {
  StickersBot._();
  static final instance = StickersBot._();

  _Step _step = _Step.idle;
  bool _emojiKind = false;
  String _title = '';
  String? _packId;
  Uint8List? _pending;

  @visibleForTesting
  void reset() {
    _step = _Step.idle;
    _packId = null;
    _pending = null;
  }

  bool get waitsImage => _step == _Step.image;

  MsPack? _pack(MsController ms) => ms.packs.where((p) => p.id == _packId).firstOrNull;

  Future<void> _say(MsController ms, String text) => ms.botReply('stickers', text);

  static const help = 'Я помогу создать свои стикеры и эмодзи 🎨\n\n'
      '/newpack — новый стикерпак\n'
      '/newemojipack — новый пак кастомных эмодзи\n'
      '/addsticker — добавить картинку в пак\n'
      '/mypacks — мои паки\n'
      '/publish — сделать пак общедоступным\n'
      '/delpack — удалить пак\n'
      '/cancel — отменить\n\n'
      'Стикеры отправляются в чат, а эмодзи можно вставлять в текст и ставить в эмодзи-статус.';

  /// Текст пользователя в чате @Stickers.
  Future<void> onText(MsController ms, String raw) async {
    final text = raw.trim();
    if (text.isEmpty) return;
    final parts = text.split(RegExp(r'\s+'));
    final cmd = parts.first.toLowerCase().split('@').first;
    final arg = parts.length > 1 ? parts.sublist(1).join(' ').trim() : '';
    try {
      if (cmd.startsWith('/')) {
        await _command(ms, cmd, arg);
      } else {
        await _input(ms, text);
      }
    } catch (e) {
      await _say(ms, '⚠️ ${errorText(e)}');
    }
  }

  Future<void> _command(MsController ms, String cmd, String arg) async {
    switch (cmd) {
      case '/start' || '/help':
        reset();
        await _say(ms, help);
      case '/cancel':
        reset();
        await _say(ms, 'Отменено. /help — список команд.');
      case '/newpack' || '/newemojipack':
        reset();
        _emojiKind = cmd == '/newemojipack';
        _step = _Step.title;
        await _say(ms, _emojiKind ? 'Создаём пак эмодзи ✨ Как он будет называться?' : 'Создаём стикерпак 🎨 Как он будет называться?');
      case '/addsticker':
        final mine = ms.myPacks;
        if (mine.isEmpty) {
          await _say(ms, 'У вас ещё нет паков. Создайте: /newpack или /newemojipack');
          return;
        }
        final pick = arg.isEmpty ? (mine.length == 1 ? mine.first : null) : mine.where((p) => p.shortName.toLowerCase() == arg.toLowerCase()).firstOrNull;
        if (pick == null) {
          await _say(ms, 'В какой пак добавить? Напишите:\n${mine.map((p) => '/addsticker ${p.shortName} — ${p.title}').join('\n')}');
          return;
        }
        _packId = pick.id;
        _emojiKind = pick.isEmoji;
        _step = _Step.image;
        await _say(ms, 'Пак «${pick.title}». Пришлите картинку кнопкой 📎 (лучше PNG с прозрачным фоном).');
      case '/mypacks':
        await ms.loadPacks();
        final mine = ms.myPacks;
        await _say(
          ms,
          mine.isEmpty
              ? 'У вас пока нет паков. /newpack — создать стикерпак, /newemojipack — эмодзи.'
              : 'Ваши паки:\n${mine.map((p) => '${p.isEmoji ? '✨' : '🎨'} ${p.title} (@${p.shortName}) — ${p.items.length} шт. · ${p.isPublic ? 'опубликован' : 'черновик'}').join('\n')}',
        );
      case '/publish':
        final p = arg.isEmpty ? _pack(ms) : ms.myPacks.where((x) => x.shortName.toLowerCase() == arg.toLowerCase()).firstOrNull;
        if (p == null) {
          final drafts = ms.myPacks.where((x) => !x.isPublic).toList();
          await _say(ms, drafts.isEmpty ? 'Нет черновиков для публикации.' : 'Какой пак опубликовать?\n${drafts.map((x) => '/publish ${x.shortName}').join('\n')}');
          return;
        }
        await ms.setPackPublic(p, true);
        reset();
        await _say(ms, '🎉 Пак «${p.title}» опубликован! Его видят все в панели ${p.isEmoji ? 'эмодзи' : 'стикеров'}.');
      case '/delpack':
        final p = ms.myPacks.where((x) => x.shortName.toLowerCase() == arg.toLowerCase()).firstOrNull;
        if (p == null) {
          final mine = ms.myPacks;
          await _say(ms, mine.isEmpty ? 'У вас нет паков.' : 'Какой пак удалить?\n${mine.map((x) => '/delpack ${x.shortName}').join('\n')}');
          return;
        }
        await ms.deletePack(p);
        if (_packId == p.id) reset();
        await _say(ms, '🗑 Пак «${p.title}» удалён.');
      default:
        await _say(ms, 'Не знаю такой команды 🤔\n\n$help');
    }
  }

  Future<void> _input(MsController ms, String text) async {
    switch (_step) {
      case _Step.title:
        if (text.length > 64) {
          await _say(ms, 'Слишком длинно — до 64 символов.');
          return;
        }
        _title = text;
        _step = _Step.shortName;
        await _say(ms, 'Отлично! Теперь короткая ссылка для пака: латиница, цифры и _, 3–32 символа. Например: my_cats');
      case _Step.shortName:
        final sn = text.replaceFirst('@', '').toLowerCase();
        if (!RegExp(r'^[a-z0-9_]{3,32}$').hasMatch(sn)) {
          await _say(ms, 'Ссылка: только латиница, цифры и _, от 3 до 32 символов. Попробуйте ещё раз.');
          return;
        }
        final p = await ms.createPack(emoji: _emojiKind, title: _title, shortName: sn);
        _packId = p.id;
        _step = _Step.image;
        await _say(ms, '✅ Пак «${p.title}» создан.\nТеперь пришлите картинку кнопкой 📎 — ${_emojiKind ? 'она станет эмодзи 100×100' : 'она станет стикером 512×512'}.\nКогда закончите — /publish');
      case _Step.emoji:
        await _finishItem(ms, text);
      case _Step.image:
        await _say(ms, 'Жду картинку — нажмите 📎. Или /publish, чтобы опубликовать пак.');
      case _Step.idle:
        await _say(ms, help);
    }
  }

  /// Скрепка в чате @Stickers: картинка для текущего пака.
  Future<void> onImage(MsController ms, Uint8List raw) async {
    if (_step != _Step.image && _step != _Step.emoji) {
      await _say(ms, 'Сначала выберите пак: /addsticker или создайте новый /newpack');
      return;
    }
    final png = await compute(preparePackImage, (raw, _emojiKind ? 128 : 512));
    if (png == null) {
      await _say(ms, 'Не получилось прочитать картинку 😕 Попробуйте PNG или JPG.');
      return;
    }
    _pending = png;
    _step = _Step.emoji;
    await _say(ms, 'Картинка получена 👌 Какой обычный эмодзи ей соответствует? Пришлите один эмодзи, например 😀');
  }

  Future<void> _finishItem(MsController ms, String text) async {
    final pack = _pack(ms);
    final bytes = _pending;
    if (pack == null || bytes == null) {
      reset();
      await _say(ms, 'Что-то пошло не так — начните заново: /addsticker');
      return;
    }
    final tag = text.characters.take(2).toString();
    await ms.addPackImage(pack, bytes, tag);
    _pending = null;
    _step = _Step.image;
    final n = (_pack(ms)?.items.length ?? pack.items.length + 1);
    await _say(ms, '✅ Добавлено в «${pack.title}» ($n шт.). Пришлите ещё картинку или /publish${pack.isPublic ? '' : ' — чтобы пак увидели все'}.');
  }

  /// Выбор картинки без пережатия в JPEG (нужна прозрачность).
  static Future<Uint8List?> pickRaw() async {
    final x = await ImagePicker().pickImage(source: ImageSource.gallery);
    return x == null ? null : await x.readAsBytes();
  }
}

/// Подгонка картинки под стикер (512) или эмодзи (128): по большей стороне, PNG с прозрачностью.
Uint8List? preparePackImage((Uint8List, int) a) {
  final src = img.decodeImage(a.$1);
  if (src == null) return null;
  final side = a.$2;
  final scale = side / (src.width > src.height ? src.width : src.height);
  final out = scale < 1 || src.width < side ~/ 2
      ? img.copyResize(src, width: (src.width * scale).round().clamp(1, side), height: (src.height * scale).round().clamp(1, side), interpolation: img.Interpolation.cubic)
      : src;
  return Uint8List.fromList(img.encodePng(out, level: 6));
}

/// Кнопки-команды над полем ввода в чате @Stickers.
class StickersBotBar extends StatelessWidget {
  const StickersBotBar({super.key, required this.onCommand});
  final ValueChanged<String> onCommand;
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return SizedBox(
      height: 42,
      child: ListView(
        key: const ValueKey('stickers-bot-bar'),
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        children: [
          for (final c in stickersBotCommands)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: PressScale(
                scale: .93,
                onTap: () => onCommand(c.$1),
                child: GlassBox(
                  radius: 17,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Center(child: Text(tr(c.$2, c.$1), style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: p.accent))),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
