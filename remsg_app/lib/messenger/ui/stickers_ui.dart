// REMsg 1.2.0: кастомные эмодзи в тексте, панель «Эмодзи | Стикеры», стикеры в чате.
import 'package:material_ui/material_ui.dart';

import '../models.dart';
import 'common.dart';
import 'emoji_panel.dart';

/// Поле ввода, которое показывает кастомные эмодзи картинками прямо в тексте.
/// Внутри каждый эмодзи — один символ из Private Use Area (длина текста не ломается),
/// при отправке он превращается в токен [ce:<url>].
class CustomEmojiController extends TextEditingController {
  CustomEmojiController({super.text});

  static final _puaToUrl = <int, String>{};
  static final _urlToPua = <String, int>{};
  static int _next = 0xE000; // Private Use Area (BMP): один UTF-16 символ = один WidgetSpan

  static String charFor(String url) {
    final cp = _urlToPua.putIfAbsent(url, () {
      final c = _next++;
      _puaToUrl[c] = url;
      return c;
    });
    return String.fromCharCode(cp);
  }

  static String? urlOf(int rune) => _puaToUrl[rune];

  bool get hasCustom => text.runes.any(_puaToUrl.containsKey);

  /// Текст для отправки: PUA-символы → [ce:url].
  String get encodedText {
    if (!hasCustom) return text;
    final b = StringBuffer();
    for (final r in text.runes) {
      final u = _puaToUrl[r];
      b.write(u != null ? customEmojiToken(u) : String.fromCharCode(r));
    }
    return b.toString();
  }

  /// Загрузить текст с токенами (например, при редактировании).
  void setEncoded(String body) {
    final t = body.replaceAllMapped(customEmojiRe, (m) => charFor(m.group(1)!));
    value = TextEditingValue(text: t, selection: TextSelection.collapsed(offset: t.length));
  }

  @override
  TextSpan buildTextSpan({required BuildContext context, TextStyle? style, required bool withComposing}) {
    if (!hasCustom) return super.buildTextSpan(context: context, style: style, withComposing: withComposing);
    final size = (style?.fontSize ?? 16) * 1.3;
    final children = <InlineSpan>[];
    final buf = StringBuffer();
    void flush() {
      if (buf.isNotEmpty) {
        children.add(TextSpan(text: buf.toString()));
        buf.clear();
      }
    }

    for (final r in text.runes) {
      final u = _puaToUrl[r];
      if (u == null) {
        buf.write(String.fromCharCode(r));
      } else {
        flush();
        // WidgetSpan занимает ровно один символ — как и PUA-символ, курсор не съезжает.
        children.add(WidgetSpan(alignment: PlaceholderAlignment.middle, child: CustomEmojiImage(u, size: size)));
      }
    }
    flush();
    return TextSpan(style: style, children: children);
  }
}

/// Текст сообщения с токенами [ce:url] → картинки 22 px в строке.
List<InlineSpan> customEmojiSpans(String body, {double size = 22}) {
  final out = <InlineSpan>[];
  var last = 0;
  for (final m in customEmojiRe.allMatches(body)) {
    if (m.start > last) out.add(TextSpan(text: body.substring(last, m.start)));
    out.add(WidgetSpan(alignment: PlaceholderAlignment.middle, child: Padding(padding: const EdgeInsets.symmetric(horizontal: 1), child: CustomEmojiImage(m.group(1)!, size: size))));
    last = m.end;
  }
  if (last < body.length) out.add(TextSpan(text: body.substring(last)));
  return out;
}

/// Только кастомные эмодзи (1–3) — показываем крупно без пузыря.
class JumboCustomEmoji extends StatelessWidget {
  const JumboCustomEmoji(this.body, {super.key});
  final String body;
  @override
  Widget build(BuildContext context) {
    final urls = [for (final m in customEmojiRe.allMatches(body)) m.group(1)!];
    final size = urls.length == 1 ? 96.0 : (urls.length == 2 ? 72.0 : 60.0);
    return Wrap(spacing: 4, children: [for (final u in urls) CustomEmojiImage(u, size: size, radius: 10)]);
  }
}

/// Нижняя панель композера: «Эмодзи | Стикеры», как в Telegram.
class EmojiStickerPanel extends StatefulWidget {
  const EmojiStickerPanel({super.key, required this.onEmoji, required this.onBackspace, required this.onCustomEmoji, required this.onSticker, this.initialStickers = false});
  final ValueChanged<String> onEmoji;
  final VoidCallback onBackspace;
  final ValueChanged<MsPackItem> onCustomEmoji, onSticker;
  final bool initialStickers;
  @override
  State<EmojiStickerPanel> createState() => _EmojiStickerPanelState();
}

class _EmojiStickerPanelState extends State<EmojiStickerPanel> {
  late bool _stickers = widget.initialStickers;

  @override
  void initState() {
    super.initState();
    final ms = context.msRead;
    if (!ms.packsLoaded) ms.loadPacks();
  }

  @override
  Widget build(BuildContext context) {
    final ms = context.ms;
    final p = context.pal;
    return Container(
      key: const ValueKey('emoji-sticker-panel'),
      color: p.panel,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 220),
          switchInCurve: Curves.easeOutCubic,
          transitionBuilder: (w, a) => FadeTransition(opacity: a, child: SlideTransition(position: Tween(begin: const Offset(0, .04), end: Offset.zero).animate(a), child: w)),
          child: _stickers
              ? StickerPanel(key: const ValueKey('sticker-panel'), packs: ms.stickerPacks, onSticker: widget.onSticker)
              : EmojiPanel(onEmoji: widget.onEmoji, onBackspace: widget.onBackspace, packs: ms.emojiPacks, onCustomEmoji: widget.onCustomEmoji),
        ),
        Container(
          height: 50,
          decoration: BoxDecoration(border: Border(top: BorderSide(color: p.separator, width: .5))),
          alignment: Alignment.center,
          child: _ModeSwitch(stickers: _stickers, onChanged: (v) => setState(() => _stickers = v)),
        ),
      ]),
    );
  }
}

class _ModeSwitch extends StatelessWidget {
  const _ModeSwitch({required this.stickers, required this.onChanged});
  final bool stickers;
  final ValueChanged<bool> onChanged;
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    Widget seg(String key, String label, bool on, VoidCallback tap) => GestureDetector(
          key: ValueKey(key),
          behavior: HitTestBehavior.opaque,
          onTap: tap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 7),
            decoration: BoxDecoration(color: on ? p.accent.withValues(alpha: .16) : Colors.transparent, borderRadius: BorderRadius.circular(18)),
            child: Text(label, style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: on ? p.accent : p.muted)),
          ),
        );
    return GlassBox(
      radius: 22,
      padding: const EdgeInsets.all(3),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        seg('panel-mode-emoji', tr('Эмодзи', 'Emoji'), !stickers, () => onChanged(false)),
        seg('panel-mode-stickers', tr('Стикеры', 'Stickers'), stickers, () => onChanged(true)),
      ]),
    );
  }
}

/// Сетка стикеров: вкладки общедоступных стикерпаков снизу.
class StickerPanel extends StatefulWidget {
  const StickerPanel({super.key, required this.packs, required this.onSticker, this.height = 290});
  final List<MsPack> packs;
  final ValueChanged<MsPackItem> onSticker;
  final double height;
  @override
  State<StickerPanel> createState() => _StickerPanelState();
}

class _StickerPanelState extends State<StickerPanel> {
  int _tab = 0;
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final packs = widget.packs;
    if (_tab >= packs.length) _tab = 0;
    if (packs.isEmpty) {
      return SizedBox(
        height: widget.height,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Text('🎨', style: TextStyle(fontSize: 44)),
              const SizedBox(height: 8),
              Text(tr('Стикерпаков пока нет', 'No sticker packs yet'), style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: p.ink)),
              const SizedBox(height: 4),
              Text(tr('Создайте свой в боте @Stickers — /newpack', 'Create one with @Stickers — /newpack'), textAlign: TextAlign.center, style: TextStyle(color: p.muted)),
            ]),
          ),
        ),
      );
    }
    final pack = packs[_tab];
    return SizedBox(
      height: widget.height,
      child: Column(children: [
        Divider(height: 1, color: p.separator),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
          child: Row(children: [
            Expanded(child: Text(pack.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: p.muted))),
            Text('${pack.items.length}', style: TextStyle(fontSize: 12, color: p.muted)),
          ]),
        ),
        Expanded(
          child: GridView.builder(
            key: ValueKey('sticker-grid-${pack.id}'),
            padding: const EdgeInsets.all(8),
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 84, mainAxisSpacing: 6, crossAxisSpacing: 6),
            itemCount: pack.items.length,
            itemBuilder: (context, i) {
              final it = pack.items[i];
              return PressScale(
                key: ValueKey('sticker-${it.id}'),
                scale: .9,
                onTap: () => widget.onSticker(it),
                child: CustomEmojiImage(it.imageUrl, size: 76, radius: 12),
              );
            },
          ),
        ),
        Divider(height: 1, color: p.separator),
        SizedBox(
          height: 44,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            itemCount: packs.length,
            itemBuilder: (context, i) => Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 5),
              child: InkWell(
                key: ValueKey('sticker-tab-$i'),
                borderRadius: BorderRadius.circular(10),
                onTap: () => setState(() => _tab = i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: 40,
                  decoration: BoxDecoration(color: i == _tab ? p.accent.withValues(alpha: .16) : Colors.transparent, borderRadius: BorderRadius.circular(10)),
                  alignment: Alignment.center,
                  child: packs[i].items.isEmpty ? Icon(Icons.image_outlined, color: p.muted, size: 22) : CustomEmojiImage(packs[i].items.first.imageUrl, size: 28),
                ),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

/// Стикер в чате: без пузыря, скруглённый, ~160 px, время — тёмная капсула.
class StickerView extends StatelessWidget {
  const StickerView({super.key, required this.url, required this.time, this.size = 160});
  final String url;
  final Widget time;
  final double size;
  @override
  Widget build(BuildContext context) => Stack(
        clipBehavior: Clip.none,
        children: [
          Padding(padding: const EdgeInsets.only(bottom: 4), child: CustomEmojiImage(url, size: size, radius: 18)),
          Positioned(
            right: 4,
            bottom: 8,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(color: Colors.black.withValues(alpha: .45), borderRadius: BorderRadius.circular(12)),
              child: time,
            ),
          ),
        ],
      );
}
