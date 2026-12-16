import '../data/store.dart';
import '../domain/counterparty.dart';
import '../domain/dates.dart';
import '../domain/enums.dart';
import '../domain/models.dart';

/// "Always do this?" offered after a category or merchant fix. Nothing beyond the fixed record
/// changes until [CorrectionService.acceptRule].
class RuleProposal {
  const RuleProposal({
    required this.field,
    required this.txnId,
    required this.counterpartyId,
    required this.counterpartyName,
    required this.correctionId,
    required this.affected,
    this.categoryKey,
    this.targetCounterpartyId,
  });

  /// [CorrectionField.category] or [CorrectionField.merchant].
  final CorrectionField field;
  final int txnId, counterpartyId, correctionId;

  /// The counterparty the fixed record belonged to before a merchant fix, else its own.
  final String counterpartyName;

  /// How many other records the rule would change right now.
  final int affected;
  final String? categoryKey;
  final int? targetCounterpartyId;
}

/// User fixes. Each one is a `corrections` row (so a re-parse keeps it, and the eval can learn
/// from it) plus the change itself, in one database transaction.
class CorrectionService {
  CorrectionService(this._store);
  final Store _store;

  Future<void> fixAmount(int id, int paisa) => _store.atomic((r) async {
    final t = (await r.txns.get(id))!;
    final now = _store.clock();
    await r.corrections.add(
      id,
      CorrectionField.amount,
      t.amountPaisa?.toString(),
      '$paisa',
      now,
    );
    await r.txns.setAmount(id, paisa, now);
  });

  Future<void> fixDate(int id, DateTime at) => _store.atomic((r) async {
    final t = (await r.txns.get(id))!;
    final now = _store.clock();
    await r.corrections.add(
      id,
      CorrectionField.date,
      t.occurredAt?.toIso8601String(),
      at.toUtc().toIso8601String(),
      now,
    );
    await r.txns.setDate(id, at.toUtc(), NptDate.localDateOf(at), now);
  });

  Future<void> fixDirection(int id, Direction d) => _store.atomic((r) async {
    final t = (await r.txns.get(id))!;
    final now = _store.clock();
    await r.corrections.add(
      id,
      CorrectionField.direction,
      t.direction.key,
      d.key,
      now,
    );
    await r.txns.setDirection(id, d, now);
  });

  Future<void> confirm(int id) => _setStatus(id, Status.confirmed);

  /// "Not a payment".
  Future<void> reject(int id) => _setStatus(id, Status.rejected);

  Future<void> _setStatus(int id, Status s) => _store.atomic((r) async {
    final t = (await r.txns.get(id))!;
    final now = _store.clock();
    await r.corrections.add(
      id,
      CorrectionField.status,
      t.status.key,
      s.key,
      now,
    );
    await r.txns.setStatus(id, s, now);
  });

  /// Null when the record already has this category.
  Future<RuleProposal?> fixCategory(int id, String categoryKey) =>
      _store.atomic((r) async {
        final t = (await r.txns.get(id))!;
        final categoryId = (await r.categories.idByKey(categoryKey))!;
        if (t.categoryId == categoryId) {
          return null;
        }
        final now = _store.clock();
        final correction = await r.corrections.add(
          id,
          CorrectionField.category,
          await r.categories.keyById(t.categoryId),
          categoryKey,
          now,
        );
        await r.txns.setCategory([id], categoryId, now);
        final cp = t.counterpartyId;
        if (cp == null) {
          return null;
        }
        final others = await r.txns.idsOnCounterparty(
          cp,
          except: id,
          uncorrected: CorrectionField.category,
          notInCategory: categoryId,
        );
        return RuleProposal(
          field: CorrectionField.category,
          txnId: id,
          counterpartyId: cp,
          counterpartyName: (await r.counterparties.get(cp))!.displayName,
          correctionId: correction,
          affected: others.length,
          categoryKey: categoryKey,
        );
      });

  /// Points the record at the counterparty called [name] (created when new). Null when it
  /// already is that one or the record had no counterparty before.
  Future<RuleProposal?> fixMerchant(int id, String name) => _store.atomic((
    r,
  ) async {
    final t = (await r.txns.get(id))!;
    final clean = name.trim();
    final alias = normaliseMerchant(clean);
    var target = await r.counterparties.findByAlias(
      AliasKind.merchantName,
      alias,
    );
    if (target == null) {
      target = await r.counterparties.create(CounterpartyKind.merchant, clean);
      await r.counterparties.addAlias(target, AliasKind.merchantName, alias);
    }
    final old = t.counterpartyId;
    if (old == target) {
      return null;
    }
    final now = _store.clock();
    final oldName = old == null
        ? null
        : (await r.counterparties.get(old))!.displayName;
    final correction = await r.corrections.add(
      id,
      CorrectionField.merchant,
      oldName,
      clean,
      now,
    );
    await r.txns.setCounterparty([id], target, now);
    if (old == null) {
      return null;
    }
    final others = await r.txns.idsOnCounterparty(
      old,
      except: id,
      uncorrected: CorrectionField.merchant,
    );
    return RuleProposal(
      field: CorrectionField.merchant,
      txnId: id,
      counterpartyId: old,
      counterpartyName: oldName!,
      correctionId: correction,
      affected: others.length,
      targetCounterpartyId: target,
    );
  });

  /// Applies [p] to every other record it covers now, and keeps it for future imports.
  Future<void> acceptRule(RuleProposal p) => _store.atomic((r) async {
    final now = _store.clock();
    if (p.field == CorrectionField.category) {
      final categoryId = (await r.categories.idByKey(p.categoryKey!))!;
      await r.rules.upsert(
        RuleKind.counterparty,
        '${p.counterpartyId}',
        categoryId,
        p.correctionId,
      );
      await r.txns.setCategory(
        await r.txns.idsOnCounterparty(
          p.counterpartyId,
          except: p.txnId,
          uncorrected: CorrectionField.category,
          notInCategory: categoryId,
        ),
        categoryId,
        now,
      );
    } else {
      final target = p.targetCounterpartyId!;
      await r.txns.setCounterparty(
        await r.txns.idsOnCounterparty(
          p.counterpartyId,
          except: p.txnId,
          uncorrected: CorrectionField.merchant,
        ),
        target,
        now,
      );
      await r.counterparties.moveMerchantAliases(p.counterpartyId, target);
    }
  });
}
