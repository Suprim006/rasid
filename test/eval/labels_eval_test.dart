import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/eval_core.dart';
import '../../tool/fixture_loader.dart';
import '../support/harness.dart';

void main() {
  late Harness h;
  setUp(() async => h = await Harness.create());
  tearDown(() => h.dispose());

  Future<Directory> exported(List<String> bills) async {
    for (final b in bills) {
      final id = await h.add(b);
      await h.corrections.confirm(id);
      await h.labels.labelTxn(id);
    }
    final out = Directory('${h.dir.path}/labels');
    await h.labels.exportLabels(out);
    return out;
  }

  test('what the app exports is what the tool reads: the bill is re-read and scored against the gold', () async {
    final out = await exported([
      walletBill(),
      walletBill(ref: '0VDEMO2', day: 11),
    ]);

    final labels = loadLabels(out);
    expect(labels.skippedFiles, isEmpty);
    expect(labels.fixtures.map((f) => f.source), [
      'wallet_payment',
      'wallet_payment',
    ]);
    expect(labels.owner.phones, syntheticOwner.phones);

    final rs = await evaluate(labels.fixtures, owner: labels.owner);
    expect(rs, hasLength(2));
    expect(
      rs.every((r) => r.mismatches.isEmpty),
      isTrue,
      reason: '${[for (final r in rs) r.mismatches]}',
    );
    final table = renderEvalTable(
      rs,
      header: 'OWNER LABELS (n=${rs.length}, private)',
    );
    expect(table, startsWith('OWNER LABELS (n=2, private)'));
    expect(table, isNot(contains('SYNTHETIC')));
  });

  test('a wrong gold shows up as wrong-when-confident, never hidden', () async {
    final out = await exported([walletBill()]);
    final file = out.listSync().whereType<File>().single;
    file.writeAsStringSync(
      file.readAsStringSync().replaceFirst(
        '"amount_paisa":100000',
        '"amount_paisa":100001',
      ),
    );
    final rs = await evaluate(loadLabels(out).fixtures);
    expect(rs.single.mismatches, ['amount']);
    expect(rs.single.wrongConfident, isTrue);
  });

  test(
    'a file that is not a labels file is reported and the rest still count',
    () async {
      final out = await exported([walletBill()]);
      File('${out.path}/rasid-labels-99999999.json')
          .writeAsStringSync('{"not": "a list"}');
      File('${out.path}/notes.json').writeAsStringSync('ignored');
      final labels = loadLabels(out);
      expect(labels.skippedFiles, ['rasid-labels-99999999.json']);
      expect(labels.fixtures, hasLength(1));
    },
  );

  test(
    'a bill that prints no date is scored as a wrong date, not a crash',
    () async {
      final out = await exported([walletBill()]);
      final labels = loadLabels(out);
      final f = labels.fixtures.single;
      final noDate = f.rows.where((r) => !r.text.startsWith('Date')).toList();
      final rs = await evaluate([
        SyntheticFixture(f.id, f.source, f.header, noDate, f.expected),
      ]);
      expect(rs.single.fields['date'], isFalse);
    },
  );
}
