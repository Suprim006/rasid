import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rasid/domain/enums.dart';
import 'package:rasid/services/photo_service.dart';

import '../support/harness.dart';

void main() {
  late Harness h;
  late PhotoService photos;
  setUp(() async {
    h = await Harness.create();
    photos = PhotoService(h.store, h.importer.imagesDir);
  });
  tearDown(() => h.dispose());

  final w01 = fixture('wallet_payment/w01_esewa_fonepay_merchant');

  Future<File> imageOf(int txnId) async {
    final t = (await h.store.repos.txns.get(txnId))!;
    final img = (await h.store.repos.images.byId(t.imageId!))!;
    return File('${h.importer.imagesDir.path}/${img.relPath}');
  }

  test('deleting a photo removes the file but keeps the record, its text and re-reading', () async {
    final id = await h.add(w01);
    final file = await imageOf(id);
    expect(file.existsSync(), isTrue);

    expect(await photos.deleteForTxn(id), isTrue);
    expect(file.existsSync(), isFalse);
    final t = (await h.store.repos.txns.get(id))!;
    expect(
      (await h.store.repos.images.byId(t.imageId!))!.deletedAt,
      importedAt,
    );
    expect(t.amountPaisa, 100000);
    expect(
      (await h.store.repos.images.textFor(id))!.latin,
      contains('Fonepay'),
    );
    expect(
      await h.reparse.reparse(id),
      isTrue,
      reason: 're-read works from stored text',
    );
    expect(
      await photos.deleteForTxn(id),
      isFalse,
      reason: 'nothing left to delete',
    );
  });

  test(
    'photos older than 90 days go, newer ones stay, and records stay',
    () async {
      final recent = await h.add(w01);
      final oldFile = File('${h.importer.imagesDir.path}/old.jpg')
        ..writeAsStringSync('old');
      final oldImage = await h.store.repos.images.insert(
        sha256: 'e' * 64,
        relPath: 'old.jpg',
        source: ImageSource.gallery,
        importedAt: importedAt.subtract(const Duration(days: 91)),
      );
      final justInside = File('${h.importer.imagesDir.path}/inside.jpg')
        ..writeAsStringSync('in');
      await h.store.repos.images.insert(
        sha256: 'f' * 64,
        relPath: 'inside.jpg',
        source: ImageSource.gallery,
        importedAt: importedAt.subtract(const Duration(days: 89)),
      );

      expect(await photos.deleteOlderThan(const Duration(days: 90)), 1);
      expect(oldFile.existsSync(), isFalse);
      expect(justInside.existsSync(), isTrue);
      expect((await imageOf(recent)).existsSync(), isTrue);
      expect((await h.store.repos.images.byId(oldImage))!.deletedAt, isNotNull);
      expect(await photos.deleteOlderThan(const Duration(days: 90)), 0);
    },
  );

  test('a photo whose file is already gone is still marked deleted', () async {
    final id = await h.add(w01);
    (await imageOf(id)).deleteSync();
    expect(await photos.deleteForTxn(id), isTrue);
  });
}
