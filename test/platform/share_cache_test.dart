import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rasid/platform/share_intake.dart';

void main() {
  late Directory dir;
  final now = DateTime.utc(2026, 12, 14, 6);

  setUp(() => dir = Directory.systemTemp.createTempSync('rasid_share'));
  tearDown(() => dir.deleteSync(recursive: true));

  File made(String name, Duration age) => File('${dir.path}/$name')
    ..writeAsStringSync('x')
    ..setLastModifiedSync(now.subtract(age));

  test('copies older than a day are removed, newer ones stay', () async {
    final old = made('old.jpg', const Duration(days: 2));
    final edge = made('edge.jpg', const Duration(days: 1, minutes: 1));
    final fresh = made('fresh.jpg', const Duration(hours: 3));
    expect(await sweepSharedCache(dir, now: now), 2);
    expect(
      [old.existsSync(), edge.existsSync(), fresh.existsSync()],
      [false, false, true],
    );
  });

  test('a missing folder is nothing to do', () async {
    expect(await sweepSharedCache(Directory('${dir.path}/none'), now: now), 0);
  });
}
