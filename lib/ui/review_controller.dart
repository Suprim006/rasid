import 'dart:io';

import 'package:flutter/foundation.dart' show ChangeNotifier;
import 'package:path/path.dart' as p;

import '../data/image_repo.dart';
import '../data/store.dart';
import '../data/txn_repo.dart';
import '../domain/enums.dart';
import '../domain/models.dart';
import '../services/correction_service.dart';
import '../services/label_service.dart';
import '../services/photo_service.dart';

/// Everything the review card shows about one record.
class ReviewDetail {
  const ReviewDetail({
    required this.txn,
    required this.counterpartyName,
    required this.categoryKey,
    required this.categoryName,
    required this.photo,
    required this.text,
    required this.labelled,
    this.original,
  });

  final StoredTxn txn;
  final String? counterpartyName;
  final String categoryKey, categoryName;

  /// Null when the photo was deleted (the OCR text stays).
  final File? photo;
  final ReadText? text;
  final bool labelled;

  /// The earlier record this one may repeat.
  final ReviewDetail? original;
}

/// The review queue (records that need a quick check) and the actions on one record.
class ReviewController extends ChangeNotifier {
  ReviewController({
    required this._store,
    required this._corrections,
    required this._labels,
    required this._photos,
    required this._imagesDir,
  });

  final Store _store;
  final CorrectionService _corrections;
  final LabelService _labels;
  final PhotoService _photos;
  final Directory _imagesDir;

  List<TxnListItem> queue = const [];
  bool loaded = false;

  /// True while no owner name, phone or wallet id is stored: direction is then a guess.
  bool profileMissing = false;

  Future<void> load() async {
    final r = _store.repos;
    queue = await r.txns.list(statuses: {Status.needsReview});
    profileMissing = (await r.owner.load()).isEmpty;
    loaded = true;
    notifyListeners();
  }

  Future<List<Category>> categories() => _store.repos.categories.all();

  Future<ReviewDetail?> detail(int id) => _detail(id, withOriginal: true);

  Future<ReviewDetail?> _detail(int id, {required bool withOriginal}) async {
    final r = _store.repos;
    final txn = await r.txns.get(id);
    if (txn == null) {
      return null;
    }
    final cp = txn.counterpartyId == null
        ? null
        : await r.counterparties.get(txn.counterpartyId!);
    final image = txn.imageId == null
        ? null
        : await r.images.byId(txn.imageId!);
    final file = image == null || image.deletedAt != null
        ? null
        : File(p.join(_imagesDir.path, image.relPath));
    final earlier = txn.duplicateOf;
    final categoryKey = await r.categories.keyById(txn.categoryId);
    return ReviewDetail(
      txn: txn,
      counterpartyName: cp?.userLabel ?? cp?.displayName,
      categoryKey: categoryKey!,
      categoryName: (await r.categories.all())
          .firstWhere((c) => c.key == categoryKey)
          .name,
      photo: file != null && file.existsSync() ? file : null,
      text: await r.images.textFor(id),
      labelled: await r.labels.forTxn(id) != null,
      original: withOriginal && earlier != null
          ? await _detail(earlier, withOriginal: false)
          : null,
    );
  }

  Future<T> _then<T>(Future<T> change) async {
    final result = await change;
    await load();
    return result;
  }

  /// Counts the record in reports; with [label] it also becomes a labelled example.
  Future<void> confirm(int id, {bool label = false}) => _then(() async {
    await _corrections.confirm(id);
    if (label) {
      await _labels.labelTxn(id);
    }
  }());

  Future<bool> label(int id) => _then(_labels.labelTxn(id));

  /// "Delete photo, keep the record".
  Future<bool> deletePhoto(int id) => _photos.deleteForTxn(id);

  /// "Not a payment".
  Future<void> reject(int id) => _then(_corrections.reject(id));

  Future<void> fixAmount(int id, int paisa) =>
      _then(_corrections.fixAmount(id, paisa));

  Future<void> fixDate(int id, DateTime at) =>
      _then(_corrections.fixDate(id, at));

  Future<void> fixDirection(int id, Direction d) =>
      _then(_corrections.fixDirection(id, d));

  Future<RuleProposal?> fixCategory(int id, String categoryKey) =>
      _then(_corrections.fixCategory(id, categoryKey));

  Future<RuleProposal?> fixMerchant(int id, String name) =>
      _then(_corrections.fixMerchant(id, name));

  Future<void> acceptRule(RuleProposal proposal) =>
      _then(_corrections.acceptRule(proposal));
}
