import 'dart:convert';
import 'dart:io';

import '../data/codec.dart';
import '../data/store.dart';
import '../domain/dates.dart';
import '../domain/enums.dart';

/// Turns confirmed (and corrected) records into gold examples for the owner's private eval.
class LabelService {
  LabelService(this._store);
  final Store _store;

  /// False unless the record exists and the owner confirmed it. Labelling again replaces the gold.
  Future<bool> labelTxn(int id) => _store.atomic((r) async {
    final t = await r.txns.get(id);
    if (t == null || t.status != Status.confirmed) {
      return false;
    }
    final cp = t.counterpartyId == null
        ? null
        : await r.counterparties.get(t.counterpartyId!);
    await r.labels.upsert(id, {
      'source_type': t.sourceType.key,
      'amount_paisa': ?t.amountPaisa,
      'currency': t.currency,
      'local_date': t.localDate,
      'direction': t.direction.key,
      'payment_status': t.paymentStatus.key,
      'txn_ref': ?t.txnRef,
      'counterparty_name': ?cp?.displayName,
      'category_key': await r.categories.keyById(t.categoryId),
      'is_refund': t.isRefund,
    }, _store.clock());
    return true;
  });

  /// `rasid-labels-YYYYMMDD-PERSONAL-UNENCRYPTED.json` in [dir]: a list with one `{ocr_latin, ocr_devanagari, lines,
  /// lines_devanagari, gold, owner}` per label (what `tool/eval.dart --labels` reads). `owner`
  /// is the profile the app matched against, so the tool judges direction the way the app did. Null when no
  /// label can be exported. The file holds the owner's names and phone numbers and every bill's
  /// text, and is not encrypted.
  Future<File?> exportLabels(Directory dir) async {
    final r = _store.repos;
    final records = <Map<String, Object?>>[];
    final owner = await r.owner.load();
    for (final label in await r.labels.all()) {
      final imageId = (await r.txns.get(label.transactionId))?.imageId;
      final runs = imageId == null ? null : await r.images.runsFor(imageId);
      if (runs == null) {
        continue;
      }
      final deva = runs.devanagari;
      records.add({
        'ocr_latin': textOf(runs.latin),
        'ocr_devanagari': deva == null ? '' : textOf(deva),
        'lines': linesToMaps(runs.latin.lines),
        'lines_devanagari': linesToMaps(deva?.lines ?? const []),
        'gold': label.gold,
        'owner': {
          'names': owner.names.toList()..sort(),
          'phones': owner.phones.toList()..sort(),
          'wallet_ids': owner.walletIds.toList()..sort(),
          'account_tails': owner.accountTails.toList()..sort(),
        },
      });
    }
    if (records.isEmpty) {
      return null;
    }
    await dir.create(recursive: true);
    final d = NptDate.localDateOf(_store.clock()).replaceAll('-', '');
    return File('${dir.path}/rasid-labels-$d-PERSONAL-UNENCRYPTED.json')
        .writeAsString(jsonEncode(records));
  }
}
