import 'package:flutter_test/flutter_test.dart';
import 'package:rasid/domain/enums.dart';
import 'package:rasid/domain/models.dart';
import 'package:rasid/domain/reasons.dart';

import '../support/harness.dart';

void main() {
  late Harness h;
  setUp(() async => h = await Harness.create());
  tearDown(() => h.dispose());

  Future<String> categoryOf(int id) async {
    final t = (await h.store.repos.txns.get(id))!;
    return (await h.store.repos.categories.keyById(t.categoryId))!;
  }

  String bill(String merchant, String remarks, String ref) => walletBill(
    merchant: merchant,
    ref: ref,
  ).replaceFirst('Remarks : thanks', 'Remarks : $remarks');

  Future<void> markUnclassified(int id) async {
    final r = h.store.repos;
    final t = (await r.txns.get(id))!;
    await r.txns.replace(
      t.copyWith(categoryId: (await r.categories.idByKey('uncategorised'))!),
    );
  }

  test('Re-read all re-categorises unclassified bills and keeps the owner\'s own choice', () async {
    final stale = await h.add(bill('Demo Bakery House', 'bakery', 'RE1'));
    final corrected = await h.add(bill('Demo Bakery House', 'bakery', 'RE2'));
    await h.corrections.fixCategory(corrected, 'fuel');
    await markUnclassified(stale);
    expect(await categoryOf(stale), 'uncategorised');

    expect(await h.reparse.reparseAll(), 2);

    expect(await categoryOf(stale), 'dining');
    expect(await categoryOf(corrected), 'fuel');
  });

  test('an owner rule saved after the import still beats the keyword layer on re-read', () async {
    final id = await h.add(bill('Demo Bakery House', 'bakery', 'RE3'));
    final r = h.store.repos;
    await r.rules.upsert(
      RuleKind.keyword,
      'bakery',
      (await r.categories.idByKey('gifts_festivals'))!,
      null,
    );
    await h.reparse.reparseAll();
    expect(await categoryOf(id), 'gifts_festivals');
  });

  test(
    'a bill imported with a remark such as khaja lands in dining on its own',
    () async {
      final id = await h.add(bill('Ram Shrestha', 'khaja', 'RE4'));
      expect(await categoryOf(id), 'dining');
    },
  );

  test(
    'an ambiguous keyword suggests a category but sends the bill to review',
    () async {
      final id = await h.add(bill('Ram Shrestha', 'micro', 'RE5'));
      final t = (await h.store.repos.txns.get(id))!;
      expect(await categoryOf(id), 'transport');
      expect(t.status, Status.needsReview);
      expect(t.reasons, contains(Reason.categoryUncertain));
    },
  );
}
