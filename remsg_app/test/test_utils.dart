import 'dart:io';

import 'package:flutter/services.dart';

Future<void> _font(String family, List<String> files) async {
  final l = FontLoader(family);
  for (final f in files) {
    final file = File(f);
    if (!file.existsSync()) continue;
    l.addFont(Future.value(ByteData.view(file.readAsBytesSync().buffer)));
  }
  await l.load();
}

Future<void> loadFonts() async {
  await _font('Nunito', ['assets/fonts/Nunito-400.ttf', 'assets/fonts/Nunito-600.ttf', 'assets/fonts/Nunito-700.ttf', 'assets/fonts/Nunito-800.ttf']);
  final sdk = Platform.environment['FLUTTER_ROOT'] ?? '/workspace/sdk/flutter';
  await _font('MaterialIcons', ['$sdk/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf']);
  await _font('Noto Color Emoji', ['/usr/share/fonts/truetype/noto/NotoColorEmoji.ttf']);
}
