import '../data/store.dart';
import '../domain/enums.dart';
import '../parse/parser.dart';
import 'record_processor.dart';

/// Re-reads stored OCR text with the current parsers, rules and owner profile. Fields the user
/// corrected keep their corrected value (BUILD_SPEC section 3.3).
class ReparseService {
  ReparseService(this._store, this._processor);
  final Store _store;
  final RecordProcessor _processor;

  /// Number of transactions re-read.
  Future<int> reparseAll() async {
    var n = 0;
    for (final id in await _store.repos.txns.idsWithImage()) {
      if (await reparse(id)) {
        n++;
      }
    }
    return n;
  }

  /// False when [id] has no stored OCR to read again.
  Future<bool> reparse(int id) => _store.atomic((r) async {
    final old = await r.txns.get(id);
    final imageId = old?.imageId;
    final runs = imageId == null ? null : await r.images.runsFor(imageId);
    if (old == null || imageId == null || runs == null) {
      return false;
    }
    final fixed = (await r.corrections.latestByField(id)).keys.toSet();
    final fresh = await _processor.process(
      r,
      imageId: imageId,
      runs: runs,
      ctx: ParseContext(
        importedAtUtc: old.createdAt,
        fileModifiedUtc: await r.images.fileModifiedAt(imageId),
      ),
      now: _store.clock(),
      existingId: id,
      fixedCounterpartyId: fixed.contains(CorrectionField.merchant)
          ? old.counterpartyId
          : null,
    );
    // The owner confirmed a confirmed record as shown: a new parser or profile may not move
    // its amount, date, direction or refund flag.
    final confirmed = old.status == Status.confirmed;
    bool keep(CorrectionField f) => confirmed || fixed.contains(f);
    await r.txns.replace(
      fresh.copyWith(
        id: id,
        amountPaisa: keep(CorrectionField.amount) ? old.amountPaisa : null,
        categoryId: fixed.contains(CorrectionField.category)
            ? old.categoryId
            : null,
        direction: keep(CorrectionField.direction) ? old.direction : null,
        status: keep(CorrectionField.status) ? old.status : null,
        occurredAt: keep(CorrectionField.date) ? old.occurredAt : null,
        localDate: keep(CorrectionField.date) ? old.localDate : null,
        dateSource: keep(CorrectionField.date) ? old.dateSource : null,
        isRefund: confirmed ? old.isRefund : null,
      ),
    );
    return true;
  });
}
