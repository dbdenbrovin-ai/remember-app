// Определение «только эмодзи» (крупный пузырь как в Telegram) без опасных
// регэкспов и без нарезки UTF-16 по индексам.
import 'package:characters/characters.dart';

const kMaxJumboEmoji = 8;

/// Сообщение можно показать крупным эмодзи (без цветного пузыря).
bool isJumboEmoji(String s) {
  final t = s.characters.where((g) => !_isSpace(g)).join();
  if (t.isEmpty) return false;
  final chars = t.characters;
  if (chars.length > kMaxJumboEmoji) return false;
  for (final g in chars) {
    if (!_graphemeIsEmoji(g)) return false;
  }
  return true;
}

int emojiCount(String s) => s.characters.where((g) => !_isSpace(g)).length;

bool _isSpace(String g) {
  if (g.isEmpty) return true;
  final r = g.runes.first;
  return r == 0x20 ||
      r == 0x09 ||
      r == 0x0A ||
      r == 0x0D ||
      r == 0x0C ||
      r == 0x00A0 ||
      r == 0x1680 ||
      (r >= 0x2000 && r <= 0x200A) ||
      r == 0x2028 ||
      r == 0x2029 ||
      r == 0x202F ||
      r == 0x205F ||
      r == 0x3000 ||
      r == 0xFEFF;
}

bool _graphemeIsEmoji(String g) {
  if (g.isEmpty) return false;
  for (final r in g.runes) {
    if (!_emojiCodePoint(r)) return false;
  }
  return true;
}

bool _emojiCodePoint(int r) {
  // ZWJ, вариативные селекторы, теги флагов, тон кожи и pictographic-диапазоны.
  if (r == 0x200D || r == 0x20E3 || r == 0x00A9 || r == 0x00AE || r == 0x203C || r == 0x2049) return true;
  if (r == 0x2122 || r == 0x2139 || r == 0x24C2 || r == 0x3030 || r == 0x303D || r == 0x3297 || r == 0x3299) return true;
  if (r >= 0xFE00 && r <= 0xFE0F) return true;
  if (r >= 0xE0020 && r <= 0xE007F) return true;
  if (r >= 0x2190 && r <= 0x21FF) return true;
  if (r >= 0x2300 && r <= 0x23FF) return true;
  if (r >= 0x2460 && r <= 0x24FF) return true;
  if (r >= 0x25A0 && r <= 0x25FF) return true;
  if (r >= 0x2600 && r <= 0x27BF) return true;
  if (r >= 0x2934 && r <= 0x2935) return true;
  if (r >= 0x2B00 && r <= 0x2BFF) return true;
  if (r >= 0x1F000 && r <= 0x1FFFF) return true;
  // цифры / # / * в составе клавиш «1️⃣»
  if (r == 0x23 || r == 0x2A || (r >= 0x30 && r <= 0x39)) return true;
  return false;
}
