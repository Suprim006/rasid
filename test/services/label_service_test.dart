import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/eval_core.dart' show syntheticOwner;
import '../support/harness.dart';

void main() {
  late Harness h;
  setUp(() async => h = await Harness.create());
  tearDown(() => h.dispose());

  test('a confirmed, corrected record becomes a gold label', () async {
    final id = await h.add(walletBill());
    await h.corrections.fixAmount(id, 4200);
    await h.corrections.fixCategory(id, 'fuel');
    await h.corrections.confirm(id);

    expect(await h.labels.labelTxn(id), isTrue);
    final gold = (await h.store.repos.labels.forTxn(id))!.gold;
    expect(gold, {
      'source_type': 'wallet_payment',
      'amount_paisa': 4200,
      'currency': 'NPR',
      'local_date': '2026-12-10',
      'direction': 'out',
      'payment_status': 'success',
      'txn_ref': '0VDEMO1',
      'counterparty_name': 'Demo Shop Pokhara',
      'category_key': 'fuel',
      'is_refund': false,
    });

    await h.corrections.fixAmount(id, 5000);
    expect(await h.labels.labelTxn(id), isTrue);
    expect(
      (await h.store.repos.labels.all()).single.gold['amount_paisa'],
      5000,
    );
  });

  test('a record nobody confirmed is not a label', () async {
    final id = await h.add(walletBill());
    await h.corrections.reject(id);
    expect(await h.labels.labelTxn(id), isFalse);
    expect(await h.labels.labelTxn(999), isFalse);
    expect(await h.store.repos.labels.all(), isEmpty);
  });

  test('exported labels carry the stored OCR text next to the gold', () async {
    final id = await h.add(walletBill());
    await h.corrections.confirm(id);
    await h.labels.labelTxn(id);
    final out = Directory('${h.dir.path}/labels')..createSync();

    final file = await h.labels.exportLabels(out);
    expect(
      file!.path,
      matches(RegExp(r'rasid-labels-\d{8}-PERSONAL-UNENCRYPTED\.json$')),
    );
    final j =
        (jsonDecode(file.readAsStringSync()) as List).single
            as Map<String, dynamic>;
    expect(j['ocr_latin'], contains('Reference Code : 0VDEMO1'));
    expect(j['ocr_devanagari'], '');
    expect((j['lines'] as List).first['text'], 'Fonepay Payment');
    expect(j['lines_devanagari'], isEmpty);
    expect(j['gold']['amount_paisa'], 100000);
    expect(j['owner']['phones'], syntheticOwner.phones.toList());
    expect(j['owner']['names'], syntheticOwner.names.toList());
  });

  test('with no labels there is nothing to export', () async {
    final out = Directory('${h.dir.path}/labels');
    expect(await h.labels.exportLabels(out), isNull);
    expect(out.existsSync(), isFalse);
  });
}
