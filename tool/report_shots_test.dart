// Report screenshots without a device: renders the real ReportScreen over a seeded in-memory
// database with the bundled fonts and writes tall PNGs.
//
//   flutter test tool/report_shots_test.dart --dart-define=ROUND=r1
//
// Not part of the test suite (it lives in tool/). Output: docs/screens/redesign/r2/.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rasid/ui/app_scope.dart';
import 'package:rasid/ui/report/report_screen.dart';
import 'package:rasid/ui/theme.dart';

import '../test/support/seed.dart';
import '../test/support/ui_rig.dart';

const _round = String.fromEnvironment('ROUND', defaultValue: 'r1');
const _out = 'docs/screens/redesign/r2';

Future<void> _loadFonts() async {
  for (final (family, file) in [
    ('Manrope', 'assets/fonts/Manrope.ttf'),
    ('NotoSansDevanagari', 'assets/fonts/NotoSansDevanagari.ttf'),
  ]) {
    final bytes = await File(file).readAsBytes();
    await (FontLoader(
      family,
    )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
  }
  // flutter_test draws icons as boxes unless the Material icon font is loaded too.
  final icons = File(
    '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  );
  await (FontLoader('MaterialIcons')
        ..addFont(Future.value(ByteData.sublistView(icons.readAsBytesSync()))))
      .load();
}

/// One shot: [width] dp wide and [height] dp tall at 2x, [kind] tapped first (null = Month).
Future<void> _shot(
  WidgetTester tester,
  String name, {
  double width = 411,
  double height = 5600,
  Brightness brightness = Brightness.light,
  double textScale = 1,
  String? tap,
  bool back = false,
  bool empty = false,
}) async {
  final rig = await UiRig.create(tester);
  tester.view.physicalSize = Size(width * 2, height * 2);
  tester.view.devicePixelRatio = 2;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  if (!empty) {
    await tester.runAsync(() => seedBills(rig.h.store, richYear()));
  }
  await tester.runAsync(rig.review.load);
  final key = GlobalKey();
  await tester.pumpWidget(
    RepaintBoundary(
      key: key,
      child: AppScope(
        services: rig.services,
        child: MaterialApp(
          theme: rasidTheme(brightness),
          home: ReportScreen(onCheck: () {}, onAdd: () {}),
        ),
      ),
    ),
  );
  await settle(tester);
  if (tap != null) {
    await tester.tap(find.text(tap));
    await settle(tester);
  }
  if (back) {
    await tester.tap(find.byTooltip('Previous'));
    await settle(tester);
  }
  await tester.pump(const Duration(seconds: 2));
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 2);
    await _write('$_out/${name}_$_round.png', image);
    // The same picture in 1000 dp slices: a reviewer (or a vision model) reads them one by one.
    const slice = 2000.0;
    final cut = (image.height / slice).ceil();
    for (var i = 0; i < cut && cut > 1; i++) {
      final h = (image.height - i * slice).clamp(0, slice).toDouble();
      final rec = ui.PictureRecorder();
      ui.Canvas(rec).drawImageRect(
        image,
        Rect.fromLTWH(0, i * slice, image.width.toDouble(), h),
        Rect.fromLTWH(0, 0, image.width.toDouble(), h),
        ui.Paint(),
      );
      final part = await rec.endRecording().toImage(image.width, h.toInt());
      await _write('$_out/${name}_${_round}_p${i + 1}.png', part);
    }
  });
}

Future<void> _write(String path, ui.Image image) async {
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  File(path).writeAsBytesSync(bytes!.buffer.asUint8List());
}

void main() {
  setUpAll(_loadFonts);

  testWidgets('month light', (t) => _shot(t, 'report_month_light'));
  testWidgets(
    'month dark',
    (t) => _shot(t, 'report_month_dark', brightness: Brightness.dark),
  );
  testWidgets(
    'week light',
    (t) => _shot(t, 'report_week_light', tap: 'Week', back: true),
  );
  testWidgets(
    'week dark',
    (t) => _shot(
      t,
      'report_week_dark',
      brightness: Brightness.dark,
      tap: 'Week',
      back: true,
    ),
  );
  testWidgets(
    '3 months light',
    (t) => _shot(t, 'report_3months_light', tap: '3 months'),
  );
  testWidgets(
    '3 months dark',
    (t) => _shot(
      t,
      'report_3months_dark',
      brightness: Brightness.dark,
      tap: '3 months',
    ),
  );
  testWidgets(
    'empty light',
    (t) => _shot(t, 'report_empty_light', height: 900, empty: true),
  );
  testWidgets(
    'empty dark',
    (t) => _shot(
      t,
      'report_empty_dark',
      height: 900,
      empty: true,
      brightness: Brightness.dark,
    ),
  );
  testWidgets(
    '360 wide',
    (t) => _shot(t, 'report_360_light', width: 360, height: 6200),
  );
  testWidgets(
    '360 wide, text 1.3',
    (t) => _shot(
      t,
      'report_360_scale13_light',
      width: 360,
      height: 8400,
      textScale: 1.3,
    ),
  );
}
