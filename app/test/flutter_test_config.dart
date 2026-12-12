import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

/// Скриншоты демо-экранов содержат относительное время («5 мин. назад», «17:49»),
/// поэтому сравниваем с небольшим допуском, а не пиксель в пиксель.
class _TolerantComparator extends LocalFileComparator {
  _TolerantComparator(super.testFile);
  static const tolerance = 0.02; // 2 %

  @override
  Future<bool> compare(Uint8List imageBytes, Uri golden) async {
    final result = await GoldenFileComparator.compareLists(imageBytes, await getGoldenBytes(golden));
    if (result.passed || result.diffPercent <= tolerance) {
      result.dispose();
      return true;
    }
    final error = await generateFailureOutput(result, golden, basedir);
    result.dispose();
    throw FlutterError(error);
  }
}

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  if (goldenFileComparator is LocalFileComparator) {
    final base = (goldenFileComparator as LocalFileComparator).basedir;
    goldenFileComparator = _TolerantComparator(base.resolve('flutter_test_config.dart'));
  }
  await testMain();
}
