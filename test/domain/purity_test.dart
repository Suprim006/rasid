import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('lib/domain and lib/parse import no Flutter and no dart:ui', () {
    final offenders = <String>[];
    for (final dir in ['lib/domain', 'lib/parse']) {
      for (final f
          in Directory(dir)
              .listSync(recursive: true)
              .whereType<File>()
              .where((f) => f.path.endsWith('.dart'))) {
        final text = f.readAsStringSync();
        if (RegExp(r"import\s+'(package:flutter|dart:ui)").hasMatch(text)) {
          offenders.add(f.path);
        }
      }
    }
    expect(offenders, isEmpty);
  });
}
