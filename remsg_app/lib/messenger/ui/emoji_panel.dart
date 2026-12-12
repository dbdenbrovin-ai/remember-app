// Встроенная панель эмодзи для поля ввода (как в Telegram): вкладки категорий,
// прокручиваемая сетка, кнопка «стереть».
import 'package:material_ui/material_ui.dart';

import 'common.dart';

class EmojiCategory {
  const EmojiCategory(this.icon, this.titleRu, this.titleEn, this.emojis);
  final IconData icon;
  final String titleRu, titleEn;
  final List<String> emojis;
}

List<String> _split(String s) => s.split(' ').where((e) => e.isNotEmpty).toList();

final kEmojiCategories = <EmojiCategory>[
  EmojiCategory(Icons.emoji_emotions_outlined, 'Смайлики', 'Smileys', _split(
      '😀 😃 😄 😁 😆 😅 😂 🤣 🥲 😊 😇 🙂 🙃 😉 😌 😍 🥰 😘 😗 😙 😚 😋 😛 😝 😜 🤪 🤨 🧐 🤓 😎 🥸 🤩 🥳 😏 😒 😞 😔 😟 😕 🙁 ☹️ 😣 😖 😫 😩 🥺 😢 😭 😤 😠 😡 🤬 🤯 😳 🥵 🥶 😱 😨 😰 😥 😓 🤗 🤔 🫡 🤭 🫢 🤫 🤥 😶 😐 😑 😬 🙄 😯 😦 😧 😮 😲 🥱 😴 🤤 😪 😵 🤐 🥴 🤢 🤮 🤧 😷 🤒 🤕 🤑 🤠 😈 👿 👹 👺 🤡 💩 👻 💀 👽 🤖 🎃 😺 😸 😹 😻 😼 😽 🙀 😿 😾')),
  EmojiCategory(Icons.waving_hand_outlined, 'Жесты и люди', 'People', _split(
      '👋 🤚 🖐️ ✋ 🖖 👌 🤌 🤏 ✌️ 🤞 🫰 🤟 🤘 🤙 👈 👉 👆 🖕 👇 ☝️ 👍 👎 ✊ 👊 🤛 🤜 👏 🙌 🫶 👐 🤲 🤝 🙏 ✍️ 💅 🤳 💪 🦾 🧠 👀 👁️ 👅 👄 💋 👶 🧒 👦 👧 🧑 👱 👨 🧔 👩 🧓 👴 👵 🙍 🙎 🙅 🙆 💁 🙋 🧏 🙇 🤦 🤷 👮 🕵️ 💂 👷 🤴 👸 🧑‍💻 👨‍💻 👩‍💻 🧑‍🎨 🧑‍🚀 🦸 🦹 🧙 🧚 🧛 🧜 🧝 💃 🕺 👯 🧘 🏃 🚶 👫 👬 👭 💏 💑 👪')),
  EmojiCategory(Icons.favorite_border_rounded, 'Сердца и символы', 'Hearts & symbols', _split(
      '❤️ 🧡 💛 💚 💙 💜 🖤 🤍 🤎 💔 ❤️‍🔥 ❤️‍🩹 ❣️ 💕 💞 💓 💗 💖 💘 💝 💟 ☮️ ✝️ ☯️ ♈ ♉ ♊ ♋ ♌ ♍ ♎ ♏ ♐ ♑ ♒ ♓ 🆗 🆕 🆒 🆓 🆙 ✅ ☑️ ✔️ ❌ ❎ ➕ ➖ ➗ ✖️ ♾️ ‼️ ⁉️ ❓ ❔ ❕ ❗ 〰️ 💯 🔥 ✨ ⭐ 🌟 💫 ⚡ 💥 💢 💦 💨 🕳️ 💬 💭 🗯️ 💤 🔔 🔕 🎵 🎶 ⚠️ 🚫 ⛔ 📛 🔞 ♻️ 🔱 ⚜️ 🔰 🌀 🔴 🟠 🟡 🟢 🔵 🟣 ⚫ ⚪ 🟤')),
  EmojiCategory(Icons.pets_outlined, 'Природа', 'Nature', _split(
      '🐶 🐱 🐭 🐹 🐰 🦊 🐻 🐼 🐻‍❄️ 🐨 🐯 🦁 🐮 🐷 🐸 🐵 🙈 🙉 🙊 🐒 🐔 🐧 🐦 🐤 🦆 🦅 🦉 🦇 🐺 🐗 🐴 🦄 🐝 🪱 🐛 🦋 🐌 🐞 🐜 🪲 🕷️ 🦂 🐢 🐍 🦎 🐙 🦑 🦐 🦀 🐡 🐠 🐟 🐬 🐳 🐋 🦈 🐊 🐅 🐆 🦓 🦍 🐘 🦛 🦏 🐪 🦒 🦘 🐃 🐂 🐄 🐎 🐖 🐏 🐑 🦙 🐐 🦌 🐕 🐩 🐈 🐓 🦃 🦚 🦜 🦢 🕊️ 🐇 🦝 🦨 🦡 🦦 🦥 🐁 🐀 🐿️ 🦔 🌵 🎄 🌲 🌳 🌴 🌱 🌿 ☘️ 🍀 🍁 🍂 🍃 🍄 🌾 💐 🌷 🌹 🥀 🌺 🌸 🌼 🌻 🌞 🌝 🌚 🌙 🌎 🪐 ⭐ ☀️ ⛅ ☁️ 🌧️ ⛈️ 🌩️ ❄️ ☃️ ⛄ 🌈 🌊')),
  EmojiCategory(Icons.fastfood_outlined, 'Еда', 'Food', _split(
      '🍏 🍎 🍐 🍊 🍋 🍌 🍉 🍇 🍓 🫐 🍈 🍒 🍑 🥭 🍍 🥥 🥝 🍅 🍆 🥑 🥦 🥬 🥒 🌶️ 🫑 🌽 🥕 🧄 🧅 🥔 🍠 🥐 🥯 🍞 🥖 🥨 🧀 🥚 🍳 🧈 🥞 🧇 🥓 🥩 🍗 🍖 🌭 🍔 🍟 🍕 🥪 🥙 🧆 🌮 🌯 🥗 🥘 🍝 🍜 🍲 🍛 🍣 🍱 🥟 🍤 🍙 🍚 🍘 🍥 🥠 🍢 🍡 🍧 🍨 🍦 🥧 🧁 🍰 🎂 🍮 🍭 🍬 🍫 🍿 🍩 🍪 🌰 🥜 🍯 🥛 ☕ 🫖 🍵 🧃 🥤 🧋 🍶 🍺 🍻 🥂 🍷 🥃 🍸 🍹 🧉 🍾 🧊')),
  EmojiCategory(Icons.sports_soccer_outlined, 'Активности', 'Activity', _split(
      '⚽ 🏀 🏈 ⚾ 🥎 🎾 🏐 🏉 🥏 🎱 🪀 🏓 🏸 🏒 🏑 🥍 🏏 🥅 ⛳ 🪁 🏹 🎣 🤿 🥊 🥋 🎽 🛹 🛼 🛷 ⛸️ 🥌 🎿 ⛷️ 🏂 🏋️ 🤼 🤸 ⛹️ 🤺 🤾 🏌️ 🏇 🧘 🏄 🏊 🤽 🚣 🧗 🚵 🚴 🏆 🥇 🥈 🥉 🏅 🎖️ 🏵️ 🎗️ 🎫 🎟️ 🎪 🤹 🎭 🩰 🎨 🎬 🎤 🎧 🎼 🎹 🥁 🎷 🎺 🎸 🪕 🎻 🎲 ♟️ 🎯 🎳 🎮 🎰 🧩 🎉 🎊 🎈 🎁 🎀')),
  EmojiCategory(Icons.directions_car_outlined, 'Путешествия', 'Travel', _split(
      '🚗 🚕 🚙 🚌 🚎 🏎️ 🚓 🚑 🚒 🚐 🛻 🚚 🚛 🚜 🛵 🏍️ 🛺 🚲 🛴 🚨 🚔 🚍 🚘 🚖 🚡 🚠 🚟 🚃 🚋 🚞 🚝 🚄 🚅 🚈 🚂 🚆 🚇 🚊 🚉 ✈️ 🛫 🛬 🛩️ 💺 🛰️ 🚀 🛸 🚁 🛶 ⛵ 🚤 🛥️ 🛳️ ⛴️ 🚢 ⚓ ⛽ 🚧 🚦 🚥 🗺️ 🗿 🗽 🗼 🏰 🏯 🏟️ 🎡 🎢 🎠 ⛲ ⛱️ 🏖️ 🏝️ 🏜️ 🌋 ⛰️ 🏔️ 🗻 🏕️ ⛺ 🏠 🏡 🏘️ 🏚️ 🏗️ 🏭 🏢 🏬 🏣 🏤 🏥 🏦 🏨 🏪 🏫 🏩 💒 🏛️ ⛪ 🕌 🕍 🛕 🕋 ⛩️ 🌅 🌄 🌠 🎇 🎆 🌇 🌆 🏙️ 🌃 🌌 🌉 🌁')),
  EmojiCategory(Icons.lightbulb_outline_rounded, 'Предметы', 'Objects', _split(
      '⌚ 📱 📲 💻 ⌨️ 🖥️ 🖨️ 🖱️ 🕹️ 💽 💾 💿 📀 📷 📸 📹 🎥 📞 ☎️ 📺 📻 🎙️ ⏰ ⏳ ⌛ 📡 🔋 🔌 💡 🔦 🕯️ 🧯 💸 💵 💴 💶 💷 💰 💳 💎 ⚖️ 🧰 🔧 🔨 ⚒️ 🛠️ ⛏️ 🔩 ⚙️ 🧱 ⛓️ 🧲 🔫 💣 🧨 🔪 🗡️ ⚔️ 🛡️ 🚬 ⚰️ 🔮 📿 🧿 💈 ⚗️ 🔭 🔬 💊 💉 🩸 🧬 🦠 🧪 🌡️ 🧹 🧺 🧻 🚽 🚿 🛁 🧼 🪥 🧽 🔑 🗝️ 🚪 🪑 🛋️ 🛏️ 🧸 🖼️ 🛍️ 🛒 🎁 🎈 🧧 ✉️ 📩 📨 📧 💌 📦 📫 📮 📜 📃 📄 📑 📊 📈 📉 🗒️ 📆 📅 🗑️ 📇 🗃️ 🗳️ 🗄️ 📋 📁 📂 🗂️ 🗞️ 📰 📓 📔 📒 📕 📗 📘 📙 📚 📖 🔖 🔗 📎 🖇️ 📐 📏 📌 📍 ✂️ 🖊️ 🖋️ ✒️ 🖌️ 🖍️ 📝 ✏️ 🔍 🔎 🔏 🔐 🔒 🔓')),
  EmojiCategory(Icons.flag_outlined, 'Флаги', 'Flags', _split(
      '🏳️ 🏴 🏁 🚩 🏳️‍🌈 🇷🇺 🇺🇦 🇧🇾 🇰🇿 🇺🇿 🇰🇬 🇹🇯 🇦🇲 🇦🇿 🇬🇪 🇲🇩 🇺🇸 🇬🇧 🇩🇪 🇫🇷 🇮🇹 🇪🇸 🇵🇹 🇳🇱 🇧🇪 🇨🇭 🇦🇹 🇵🇱 🇨🇿 🇸🇪 🇳🇴 🇫🇮 🇩🇰 🇪🇪 🇱🇻 🇱🇹 🇹🇷 🇬🇷 🇮🇱 🇦🇪 🇸🇦 🇪🇬 🇮🇳 🇨🇳 🇯🇵 🇰🇷 🇹🇭 🇻🇳 🇮🇩 🇦🇺 🇳🇿 🇨🇦 🇲🇽 🇧🇷 🇦🇷 🇨🇱 🇿🇦')),
];

/// Последние выбранные эмодзи (в рамках запуска приложения).
final List<String> recentEmojis = <String>[];

void rememberEmoji(String e) {
  recentEmojis.remove(e);
  recentEmojis.insert(0, e);
  if (recentEmojis.length > 32) recentEmojis.removeLast();
}

/// Вставка в позицию курсора / вместо выделения.
TextEditingValue insertAtCursor(TextEditingValue v, String insert) {
  final sel = v.selection;
  final start = sel.isValid ? sel.start.clamp(0, v.text.length) : v.text.length;
  final end = sel.isValid ? sel.end.clamp(0, v.text.length) : v.text.length;
  final t = v.text.replaceRange(start, end, insert);
  return TextEditingValue(text: t, selection: TextSelection.collapsed(offset: start + insert.length));
}

/// Стирает выделение или один символ (графему) перед курсором — эмодзи удаляется целиком.
TextEditingValue backspaceAtCursor(TextEditingValue v) {
  final sel = v.selection;
  final start = sel.isValid ? sel.start.clamp(0, v.text.length) : v.text.length;
  final end = sel.isValid ? sel.end.clamp(0, v.text.length) : v.text.length;
  if (start != end) {
    return TextEditingValue(text: v.text.replaceRange(start, end, ''), selection: TextSelection.collapsed(offset: start));
  }
  if (start == 0) return v;
  final before = v.text.substring(0, start);
  final cut = before.characters.skipLast(1).toString();
  return TextEditingValue(text: cut + v.text.substring(start), selection: TextSelection.collapsed(offset: cut.length));
}

class EmojiPanel extends StatefulWidget {
  const EmojiPanel({super.key, required this.onEmoji, required this.onBackspace, this.height = 290});
  final ValueChanged<String> onEmoji;
  final VoidCallback onBackspace;
  final double height;
  @override
  State<EmojiPanel> createState() => _EmojiPanelState();
}

class _EmojiPanelState extends State<EmojiPanel> {
  int _tab = 0;
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  List<String> get _items {
    if (_tab == 0) return recentEmojis.isEmpty ? kEmojiCategories.first.emojis.take(24).toList() : recentEmojis;
    return kEmojiCategories[_tab - 1].emojis;
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final items = _items;
    final icons = <IconData>[Icons.access_time_rounded, for (final c in kEmojiCategories) c.icon];
    return Container(
      key: const ValueKey('emoji-panel'),
      height: widget.height,
      color: p.panel,
      child: Column(children: [
        Divider(height: 1, color: p.separator),
        Expanded(
          child: GridView.builder(
            controller: _scroll,
            padding: const EdgeInsets.fromLTRB(6, 6, 6, 6),
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 46, mainAxisSpacing: 2, crossAxisSpacing: 2),
            itemCount: items.length,
            itemBuilder: (context, i) {
              final e = items[i];
              return InkWell(
                key: ValueKey('emoji-$e'),
                borderRadius: BorderRadius.circular(10),
                onTap: () {
                  rememberEmoji(e);
                  widget.onEmoji(e);
                },
                child: Center(child: Text(e, style: const TextStyle(fontSize: 27))),
              );
            },
          ),
        ),
        Divider(height: 1, color: p.separator),
        SizedBox(
          height: 44,
          child: Row(children: [
            Expanded(
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                itemCount: icons.length,
                itemBuilder: (context, i) => IconButton(
                  key: ValueKey('emoji-tab-$i'),
                  tooltip: i == 0 ? tr('Недавние', 'Recent') : tr(kEmojiCategories[i - 1].titleRu, kEmojiCategories[i - 1].titleEn),
                  icon: Icon(icons[i], size: 22, color: i == _tab ? p.accent : p.muted),
                  onPressed: () {
                    setState(() => _tab = i);
                    if (_scroll.hasClients) _scroll.jumpTo(0);
                  },
                ),
              ),
            ),
            IconButton(
              key: const ValueKey('emoji-backspace'),
              tooltip: tr('Стереть', 'Backspace'),
              icon: Icon(Icons.backspace_outlined, color: p.muted, size: 22),
              onPressed: widget.onBackspace,
            ),
          ]),
        ),
      ]),
    );
  }
}
