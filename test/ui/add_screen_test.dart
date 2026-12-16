import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rasid/domain/enums.dart';
import 'package:rasid/domain/errors.dart';
import 'package:rasid/services/import_service.dart';
import 'package:rasid/ui/add/add_screen.dart';

import '../support/fakes.dart';
import '../support/ui_rig.dart';

class _Rig {
  final calls = <(List<String>, ImageSource)>[];
  final gate = Completer<void>();
  var checked = 0;
  late UiRig rig;

  Stream<ImportProgress> run(List<String> paths, ImageSource source) async* {
    calls.add((paths, source));
    await gate.future;
    yield Queued(paths.length);
    yield const Done(1, Status.needsReview);
    yield const SkippedDuplicateImage('x', 1);
    yield Failed('p', const OcrFailed('p', 'x'));
  }

  Future<Widget> app(WidgetTester tester) async {
    rig = await UiRig.create(tester, importRun: run);
    return rig.app(AddScreen(onCheck: () => checked++));
  }

  FakePicker get picker => rig.picker;
}

void main() {
  testWidgets('shows the two ways in, the share tip and no progress yet', (
    tester,
  ) async {
    final rig = _Rig();
    await tester.pumpWidget(await rig.app(tester));
    expect(find.byKey(const Key('add.camera')), findsOneWidget);
    expect(find.byKey(const Key('add.gallery')), findsOneWidget);
    expect(find.text('Take a photo'), findsOneWidget);
    expect(find.text('Choose screenshots'), findsOneWidget);
    expect(
      find.textContaining('Tap Share on the payment screen, then Rasid'),
      findsOneWidget,
    );
    expect(
      find.text('Read on this phone. Nothing is uploaded.'),
      findsOneWidget,
    );
    expect(find.textContaining('Reading bill'), findsNothing);
  });

  testWidgets(
    'gallery picks several images and the progress row follows the import',
    (tester) async {
      final rig = _Rig();
      await tester.pumpWidget(await rig.app(tester));
      rig.picker.gallery = ['a.jpg', 'b.jpg', 'c.jpg'];
      await tester.tap(find.byKey(const Key('add.gallery')));
      for (var i = 0; i < 5; i++) {
        await tester.pump();
      }

      expect(rig.calls.single.$1, ['a.jpg', 'b.jpg', 'c.jpg']);
      expect(rig.calls.single.$2, ImageSource.gallery);
      expect(find.text('Reading bill 1 of 3'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);

      rig.gate.complete();
      await tester.pumpAndSettle();
      expect(find.text('1 bill added.'), findsOneWidget);
      expect(
        find.text('1 needs a quick check.'),
        findsOneWidget,
        reason: 'one bill: "needs", not "need"',
      );
      expect(find.text('1 bill already added.'), findsOneWidget);
      expect(find.text(const OcrFailed('p', 'x').sentence), findsOneWidget);

      await tester.tap(find.text('Check it'));
      expect(rig.checked, 1);
    },
  );

  testWidgets('camera imports one image; backing out imports nothing', (
    tester,
  ) async {
    final rig = _Rig();
    await tester.pumpWidget(await rig.app(tester));
    rig.picker.camera = 'shot.jpg';
    await tester.tap(find.byKey(const Key('add.camera')));
    await tester.pump();
    expect(rig.calls.single.$1, ['shot.jpg']);
    expect(rig.calls.single.$2, ImageSource.camera);

    rig.gate.complete();
    await tester.pumpAndSettle();
    rig.picker.camera = null;
    await tester.tap(find.byKey(const Key('add.camera')));
    await tester.pump();
    expect(rig.calls.length, 1);
  });

  testWidgets(
    '"Got it" on the share tutorial sets the flag and the Add tip card goes',
    (tester) async {
      final rig = _Rig();
      await tester.pumpWidget(await rig.app(tester));
      expect(find.byKey(const Key('add.shareTip')), findsOneWidget);
      expect(rig.rig.settings.shareTipSeen, isFalse);

      await tester.tap(find.text('Put Rasid first in the share list'));
      await tester.pumpAndSettle();
      expect(find.text('Put Rasid first when you share'), findsOneWidget);
      expect(find.textContaining('Press and hold it'), findsOneWidget);
      await tester.tap(find.text('Got it'));
      await settle(tester);
      await tester.pumpAndSettle();

      expect(rig.rig.settings.shareTipSeen, isTrue);
      expect(
        await tester.runAsync(
          () => rig.rig.h.store.repos.settings.shareTipSeen(),
        ),
        isTrue,
        reason: 'it is stored, not only remembered',
      );
      expect(find.byKey(const Key('add.shareTip')), findsNothing);
      expect(find.byKey(const Key('add.camera')), findsOneWidget);
    },
  );

  testWidgets('"Show me again later" leaves the tip card where it is', (
    tester,
  ) async {
    final rig = _Rig();
    await tester.pumpWidget(await rig.app(tester));
    await tester.tap(find.text('Put Rasid first in the share list'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Show me again later'));
    await settle(tester);
    await tester.pumpAndSettle();
    expect(rig.rig.settings.shareTipSeen, isFalse);
    expect(find.byKey(const Key('add.shareTip')), findsOneWidget);
  });
}
