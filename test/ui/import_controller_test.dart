import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rasid/domain/enums.dart';
import 'package:rasid/domain/errors.dart';
import 'package:rasid/platform/share_intake.dart';
import 'package:rasid/services/import_service.dart';
import 'package:rasid/ui/import_controller.dart';

import '../support/harness.dart';

/// Records the batches it was given and lets the test finish each one by hand.
class _Runs {
  final started = <List<String>>[];
  final gates = <Completer<List<ImportProgress>>>[];
  var running = 0, maxRunning = 0;

  Stream<ImportProgress> call(List<String> paths, ImageSource source) async* {
    started.add(paths);
    running++;
    if (running > maxRunning) maxRunning = running;
    final gate = Completer<List<ImportProgress>>();
    gates.add(gate);
    final events = await gate.future;
    running--;
    for (final e in events) {
      yield e;
    }
  }
}

class _FakeChannelIntake implements ShareIntake {
  _FakeChannelIntake(this.initial, {this.launch});
  final List<String> initial;
  final String? launch;
  final incoming = StreamController<List<String>>.broadcast();
  final add = StreamController<void>.broadcast();
  var reported = 0;

  @override
  Future<String?> launchAction() async => launch;

  @override
  Future<void> reportUsed() async => reported++;

  @override
  Stream<void> get openAdd => add.stream;

  @override
  Future<List<String>> initialImages() async => initial;

  @override
  Stream<List<String>> get stream => incoming.stream;
}

void main() {
  test('batches run one after another, never overlapping', () async {
    final runs = _Runs();
    final c = ImportController(runs.call);
    c.enqueue(['a.jpg'], ImageSource.gallery);
    c.enqueue(['b.jpg', 'c.jpg'], ImageSource.share);
    await pumpEventQueue();
    expect(runs.started, [
      ['a.jpg'],
    ]);
    expect(c.busy, isTrue);
    expect(c.total, 3);

    runs.gates[0].complete([
      const Queued(1),
      const Done(1, Status.autoAccepted),
    ]);
    await pumpEventQueue();
    expect(runs.started.length, 2);
    runs.gates[1].complete([
      const Queued(2),
      const Done(2, Status.needsReview),
      const Done(3, Status.autoAccepted),
    ]);
    await c.idle;
    expect(runs.maxRunning, 1);
    expect(c.busy, isFalse);
    expect(c.finished, 3);
  });

  test('summary counts added, to check, already added and problems', () async {
    final runs = _Runs();
    final c = ImportController(runs.call);
    c.enqueue(['1', '2', '3', '4', '5'], ImageSource.gallery);
    await pumpEventQueue();
    runs.gates.single.complete([
      const Queued(5),
      const Done(1, Status.autoAccepted),
      const Done(2, Status.needsReview),
      const SkippedDuplicateImage('abc', 1),
      const Failed('4', OcrFailed('4', 'x')),
      const Failed('5', ImageUnreadable('5')),
    ]);
    await c.idle;
    expect(c.added, 2);
    expect(c.toCheck, 1);
    expect(c.alreadyAdded, 1);
    expect(c.problems, [
      const OcrFailed('4', 'x').sentence,
      const ImageUnreadable('5').sentence,
    ]);
  });

  test(
    'a new batch after the last one finished starts a fresh summary',
    () async {
      final runs = _Runs();
      final c = ImportController(runs.call);
      c.enqueue(['1'], ImageSource.camera);
      await pumpEventQueue();
      runs.gates[0].complete([
        const Queued(1),
        const Done(1, Status.autoAccepted),
      ]);
      await c.idle;
      c.enqueue(['2'], ImageSource.camera);
      expect(c.total, 1);
      expect(c.finished, 0);
      expect(c.added, 0);
    },
  );

  test(
    'the cache copies are removed after the import, failed or not',
    () async {
      final dir = Directory.systemTemp.createTempSync('rasid_ctl');
      addTearDown(() => dir.deleteSync(recursive: true));
      final ok = File('${dir.path}/ok.jpg')..writeAsStringSync('x');
      final bad = File('${dir.path}/bad.jpg')..writeAsStringSync('y');
      final runs = _Runs();
      final c = ImportController(runs.call);
      c.enqueue([ok.path, bad.path], ImageSource.share);
      await pumpEventQueue();
      runs.gates.single.complete([
        const Queued(2),
        const Done(1, Status.autoAccepted),
        Failed(bad.path, ImageUnreadable(bad.path)),
      ]);
      await c.idle;
      expect(ok.existsSync(), isFalse);
      expect(bad.existsSync(), isFalse);
    },
  );

  test('cold-start and warm shares are queued as share imports', () async {
    final seen = <(List<String>, ImageSource)>[];
    Stream<ImportProgress> run(List<String> p, ImageSource s) {
      seen.add((p, s));
      return Stream.fromIterable([
        const Queued(1),
        const Done(1, Status.autoAccepted),
      ]);
    }

    final intake = _FakeChannelIntake(['cold.jpg']);
    final c = ImportController(run);
    await c.attachShare(intake);
    await c.idle;
    intake.incoming.add(['warm.jpg']);
    await pumpEventQueue();
    await c.idle;
    expect(seen.map((s) => s.$1.single), ['cold.jpg', 'warm.jpg']);
    expect(seen.every((s) => s.$2 == ImageSource.share), isTrue);

    final empty = ImportController(run);
    await empty.attachShare(_FakeChannelIntake(const []));
    expect(empty.total, 0);
  });

  test(
    'reportUsed once per share batch that saved a bill, never otherwise',
    () async {
      Stream<ImportProgress> ok(List<String> p, ImageSource s) =>
          Stream.fromIterable([
            const Queued(3),
            const Done(1, Status.autoAccepted),
            const Done(2, Status.needsReview),
            const Done(3, Status.autoAccepted),
          ]);
      Stream<ImportProgress> none(List<String> p, ImageSource s) =>
          Stream.fromIterable([
            const Queued(1),
            Failed('x', ImageUnreadable('x')),
          ]);

      final intake = _FakeChannelIntake(['a.jpg', 'b.jpg', 'c.jpg']);
      final shared = ImportController(ok);
      await shared.attachShare(intake);
      await shared.idle;
      expect(intake.reported, 1);

      final camera = ImportController(ok);
      await camera.attachShare(intake);
      camera.enqueue(['1'], ImageSource.camera);
      camera.enqueue(['2'], ImageSource.gallery);
      await camera.idle;
      expect(
        intake.reported,
        2,
        reason: 'only the cold share of this controller',
      );

      final failed = _FakeChannelIntake(['bad.jpg']);
      final c = ImportController(none);
      await c.attachShare(failed);
      await c.idle;
      expect(failed.reported, 0);
    },
  );

  test(
    'the Add bill shortcut sets launchedToAdd and emits addRequests',
    () async {
      final intake = _FakeChannelIntake(const [], launch: 'add');
      final c = ImportController((p, s) => const Stream.empty());
      await c.attachShare(intake);
      expect(c.launchedToAdd, isTrue);
      var asked = 0;
      c.addRequests.listen((_) => asked++);
      intake.add.add(null);
      await pumpEventQueue();
      expect(asked, 1);

      final plain = ImportController((p, s) => const Stream.empty());
      await plain.attachShare(_FakeChannelIntake(const []));
      expect(plain.launchedToAdd, isFalse);
    },
  );

  test(
    'two overlapping imports through the real service both finish',
    () async {
      final h = await Harness.create();
      addTearDown(h.dispose);
      final c = ImportController(h.importer.importImages);
      c.enqueue([h.write(walletBill(ref: 'AAA111'))], ImageSource.gallery);
      c.enqueue([
        h.write(walletBill(ref: 'BBB222', day: 11)),
      ], ImageSource.share);
      await c.idle;
      expect(c.finished, 2);
      expect(c.problems, isEmpty);
      expect((await h.store.repos.txns.idsWithImage()).length, 2);
    },
  );
}
