import '../data/image_repo.dart';
import '../data/store.dart';
import '../data/txn_repo.dart';
import '../domain/categoriser.dart';
import '../domain/counterparty.dart';
import '../domain/dates.dart';
import '../domain/decision.dart';
import '../domain/duplicates.dart';
import '../domain/enums.dart';
import '../domain/models.dart';
import '../domain/owner_match.dart';
import '../domain/reasons.dart';
import '../parse/bank_parser.dart';
import '../parse/parser.dart';
import '../parse/pipeline.dart';
import '../parse/retail_parser.dart';
import '../parse/utility_parser.dart';
import '../parse/wallet_parser.dart';

/// OCR text -> a transaction ready to store: the one place that wires the parse pipeline to
/// the owner profile, counterparties, duplicate checks and categoriser (import and re-parse share it).
class RecordProcessor {
  RecordProcessor(this.seed);

  /// Keyword -> category key (assets/merchant_seed.json).
  final Map<String, String> seed;

  /// [existingId] is set when re-parsing: duplicate checks then look only at earlier rows.
  /// [fixedCounterpartyId] skips counterparty resolution (the user named the merchant).
  Future<StoredTxn> process(
    Repos repos, {
    required int? imageId,
    required StoredRuns runs,
    required ParseContext ctx,
    required DateTime now,
    int? existingId,
    int? fixedCounterpartyId,
  }) async {
    final owner = await repos.owner.load();
    final threshold = (await repos.settings.get()).reviewThreshold;
    final run = ParsePipeline(
      parsers: <BillParser>[
        UtilityParser(),
        WalletParser(),
        BankParser(),
        RetailParser(seed.keys.toSet()),
      ],
      owner: OwnerMatcher(owner),
      threshold: threshold,
    ).run(runs.latin, runs.devanagari, ctx);
    final record = run.record;
    var decision = run.decision;

    final cpId =
        fixedCounterpartyId ??
        (await CounterpartyResolver(
          repos.counterparties,
        ).resolve(record, decision.direction))?.id;

    int? duplicateOf;
    final ref = record.txnRef?.value;
    final sameRef = ref == null
        ? const <Txn>[]
        : await repos.txns.findByRef(
            record.sourceType,
            ref,
            beforeId: existingId,
          );
    final exact = DuplicateCheck.exactRef(record, sameRef);
    if (exact != null) {
      decision = Decision(
        Status.duplicate,
        decision.confidence,
        decision.reasons,
        decision.direction,
      );
      duplicateOf = exact.id;
    } else {
      final amount = record.amountPaisa?.value;
      final near = amount == null || cpId == null
          ? null
          : DuplicateCheck.possible(
              record,
              cpId,
              await repos.txns.findNear(amount, cpId, beforeId: existingId),
            );
      if (near != null) {
        decision = decide(
          record,
          direction: decision.direction,
          threshold: threshold,
          possibleDuplicate: true,
        );
        duplicateOf = near.id;
      }
    }

    final cpName = cpId == null
        ? null
        : (await repos.counterparties.get(cpId))?.displayName;
    final pick = Categoriser(rules: await repos.rules.all(), seed: seed)
        .categorise(
          record,
          decision.direction,
          counterpartyId: cpId,
          counterpartyName: cpName,
        );
    if (pick.ambiguous &&
        (decision.status == Status.autoAccepted ||
            decision.status == Status.needsReview)) {
      decision = Decision(Status.needsReview, decision.confidence, [
        ...decision.reasons,
        Reason.categoryUncertain,
      ], decision.direction);
    }
    final occurredAt = record.occurredAt?.value;
    return StoredTxn(
      imageId: imageId,
      sourceType: record.sourceType,
      parserId: record.parserId,
      parserVersion: record.parserVersion,
      status: decision.status,
      direction: decision.direction,
      amountPaisa: record.amountPaisa?.value,
      currency: record.currency,
      occurredAt: occurredAt,
      localDate: NptDate.localDateOf(occurredAt ?? ctx.importedAtUtc),
      dateSource: record.dateSource,
      bsDateText: record.bsDateText,
      txnRef: ref,
      counterpartyId: cpId,
      categoryId: (await repos.categories.idByKey(pick.categoryKey))!,
      vatPaisa: record.vatPaisa,
      subtotalPaisa: record.subtotalPaisa,
      feePaisa: record.feePaisa,
      // A printed receipt is proof of payment; other sources must say so or the user confirms.
      paymentStatus:
          record.paymentStatus?.value ??
          (record.sourceType == SourceType.retailReceipt
              ? PaymentStatus.success
              : PaymentStatus.unknown),
      isRefund: record.isRefund,
      confidence: decision.confidence,
      reasons: decision.reasons,
      duplicateOf: duplicateOf,
      note: record.note,
      createdAt: ctx.importedAtUtc,
      updatedAt: now,
      lineItems: record.lineItems,
    );
  }
}
