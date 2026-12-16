import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rasid/domain/enums.dart';

import '../../tool/eval.dart';
import '../../tool/eval_core.dart';
import '../support/harness.dart';

void main() {
  late Harness h;
  setUp(() async => h = await Harness.create());
  tearDown(() => h.dispose());

  Future<Directory> exported(int n) async {
    for (var i = 0; i < n; i++) {
      final id = await h.add(
        walletBill(
          merchant: 'Demo Shop $i',
          ref: '0VDEMO${100 + i}',
          day: 1 + i % 28,
          amount: '${100 + i}.00',
        ),
      );
      await h.corrections.confirm(id);
      await h.labels.labelTxn(id);
    }
    final out = Directory('${h.dir.path}/labels');
    await h.labels.exportLabels(out);
    return out;
  }

  Future<(int, String)> run(List<String> args) async {
    final out = StringBuffer();
    final code = await runEval(args, out);
    return (code, out.toString());
  }

  group('R2-01 --calibrate', () {
    test('under 50 labels it says so and suggests nothing', () async {
      final dir = await exported(5);
      final (code, text) = await run(['--labels', dir.path, '--calibrate']);
      expect(code, 0);
      expect(
        text,
        contains(
          'Suggested threshold: not enough labels (you have 5, at least 50 are needed)',
        ),
      );
      expect(text, isNot(contains('Suggested threshold: 0.')));
      expect(text, contains('upper'));
    });

    test(
      'from 50 labels it suggests the lowest score seen, with the interval',
      () async {
        final dir = await exported(52);
        final (_, text) = await run(['--labels', dir.path, '--calibrate']);
        expect(text, contains('Suggested threshold: 0.95'));
        expect(text, contains('95% upper bound'));
        expect(text, isNot(contains('Suggested threshold: 0.50')));
      },
    );

    test('the Wilson upper bound of 0 wrong in 31 is about 11%, not 0', () {
      expect(wilsonUpper(0, 31), closeTo(0.110, 0.003));
      expect(wilsonUpper(3, 31), greaterThan(3 / 31));
      expect(wilsonUpper(0, 0), 1);
    });
  });

  group("R2-02 the owner's own edits are not parser errors", () {
    Future<(Directory, File)> labelFile() async {
      final dir = await exported(2);
      return (dir, dir.listSync().whereType<File>().single);
    }

    Future<List<EvalResult>> scored(Directory dir) {
      final labels = loadLabels(dir);
      return evaluate(
        labels.fixtures,
        owner: labels.owner,
        informational: labelInformationalFields,
      );
    }

    test('a renamed shop stays out of wrong_conf', () async {
      final (dir, file) = await labelFile();
      file.writeAsStringSync(
        file.readAsStringSync().replaceFirst(
          '"counterparty_name":"Demo Shop 0"',
          '"counterparty_name":"My Usual Cafe"',
        ),
      );
      final rs = await scored(dir);
      expect(rs.first.mismatches, ['cpty']);
      expect(rs.first.wrongConfident, isFalse);
      expect(rs.first.correct, isTrue);
    });

    test('a category the owner chose stays out of wrong_conf', () async {
      final (dir, file) = await labelFile();
      file.writeAsStringSync(
        file.readAsStringSync().replaceFirst(
          '"category_key":"uncategorised"',
          '"category_key":"fuel"',
        ),
      );
      final rs = await scored(dir);
      expect(rs.first.mismatches, ['cat']);
      expect(rs.first.wrongConfident, isFalse);
    });

    test('a wrong amount is still wrong-when-confident', () async {
      final (dir, file) = await labelFile();
      file.writeAsStringSync(
        file.readAsStringSync().replaceFirst(
          '"amount_paisa":10000',
          '"amount_paisa":10001',
        ),
      );
      final rs = await scored(dir);
      expect(rs.first.mismatches, ['amount']);
      expect(rs.first.wrongConfident, isTrue);
    });

    test(
      'the tool prints the rename as a cpty miss but 0 wrong_conf',
      () async {
        final (dir, file) = await labelFile();
        file.writeAsStringSync(
          file.readAsStringSync().replaceFirst(
            '"counterparty_name":"Demo Shop 0"',
            '"counterparty_name":"My Usual Cafe"',
          ),
        );
        final (_, text) = await run(['--labels', dir.path]);
        final all = text.split('\n').firstWhere((l) => l.startsWith('ALL'));
        expect(all, contains('0/2 (0.0%'));
        expect(all, contains('1/2'));
      },
    );
  });

  group('R2-04 unknown arguments', () {
    test(
      'a typo prints the usage and fails, never the synthetic table',
      () async {
        for (final args in [
          ['--label', 'private/labels'],
          ['--help'],
          ['--calibrate'],
          ['--labels'],
        ]) {
          final (code, text) = await run(args);
          expect(code, 2, reason: '$args');
          expect(text, contains('Usage:'), reason: '$args');
          expect(text, isNot(contains('SYNTHETIC')), reason: '$args');
        }
      },
    );

    test('no argument still prints the synthetic table', () async {
      final (code, text) = await run([]);
      expect(code, 0);
      expect(text, startsWith('SYNTHETIC PIPELINE CHECK - NOT ACCURACY'));
    });
  });

  group('R2-05 columns', () {
    test('dir is scored on wallet and bank receipts only; currency, refund and wrong_status are columns', () async {
      final rs = await runSyntheticEval();
      for (final r in rs) {
        final payment =
            r.record.sourceType == SourceType.walletPayment ||
            r.record.sourceType == SourceType.bankTransfer;
        expect(r.fields.containsKey('dir'), payment, reason: r.fixture.id);
      }
      final table = renderEvalTable(rs);
      for (final c in ['wrong_status', 'currency', 'refund']) {
        expect(table, contains(c));
      }
      final all = table.split('\n').firstWhere((l) => l.startsWith('ALL'));
      expect(all, contains('0/${rs.length}'));
    });
  });
}
