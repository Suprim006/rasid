import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:rasid/data/codec.dart';
import 'package:rasid/domain/categoriser.dart';
import 'package:rasid/domain/counterparty.dart';
import 'package:rasid/domain/dates.dart';
import 'package:rasid/domain/decision.dart';
import 'package:rasid/domain/duplicates.dart';
import 'package:rasid/domain/enums.dart';
import 'package:rasid/domain/models.dart';
import 'package:rasid/domain/ocr_types.dart';
import 'package:rasid/domain/owner_match.dart';
import 'package:rasid/domain/reasons.dart';
import 'package:rasid/parse/bank_parser.dart';
import 'package:rasid/parse/parser.dart';
import 'package:rasid/parse/normalise.dart';
import 'package:rasid/parse/pipeline.dart';
import 'package:rasid/parse/rows.dart';
import 'package:rasid/parse/retail_parser.dart';
import 'package:rasid/parse/utility_parser.dart';
import 'package:rasid/parse/wallet_parser.dart';

import 'fixture_loader.dart';
import 'in_memory_lookup.dart';

/// The invented owner every synthetic fixture is written against.
final syntheticOwner = OwnerProfile.fromRaw(
  names: ['Kamal Demo Shrestha'],
  phones: ['9801234567'],
  walletIds: ['9801234567'],
  accountTails: ['4421'],
);

const evalThreshold = 0.85;

/// Columns scored per field; a fixture's expected.json omits the fields it does not score.
/// `dir` is scored for wallet and bank receipts only: retail and utility bills are always `out`.
const fieldColumns = [
  'amount',
  'date',
  'dir',
  'status',
  'ref',
  'cpty',
  'cat',
  'currency',
  'refund',
];

/// Fields of an owner label that record the owner's own choice (a renamed or merged shop, a
/// category picked by hand or by a rule the file does not carry). They are shown as columns
/// but never make a bill wrong-when-confident.
const labelInformationalFields = {'cpty', 'cat'};

/// Upper end of the Wilson score interval for [wrong] of [n] (z = 1.96, about 95%).
double wilsonUpper(int wrong, int n) {
  if (n == 0) return 1;
  const z = 1.96;
  final p = wrong / n;
  final centre = p + z * z / (2 * n);
  final margin = z * sqrt(p * (1 - p) / n + z * z / (4 * n * n));
  return (centre + margin) / (1 + z * z / n);
}

String _norm(String s) =>
    s.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();

class EvalResult {
  EvalResult(
    this.fixture,
    this.record,
    this.decision,
    this.counterpartyName,
    this.categoryKey,
    this.fields, {
    this.informational = const {},
  });
  final SyntheticFixture fixture;
  final ParsedRecord record;
  final Decision decision;
  final String? counterpartyName;
  final String categoryKey;

  /// scored field -> matches the expected.json
  final Map<String, bool> fields;

  /// Fields that are shown but do not count toward wrong-when-confident.
  final Set<String> informational;

  List<String> get mismatches => [
    for (final e in fields.entries)
      if (!e.value) e.key,
  ];
  List<String> get countedMismatches => [
    for (final m in mismatches)
      if (!informational.contains(m)) m,
  ];
  bool get auto => decision.status == Status.autoAccepted;
  bool get review => decision.status == Status.needsReview;
  bool get wrongConfident => auto && countedMismatches.isNotEmpty;
  bool get correct => auto && countedMismatches.isEmpty;
  bool get reviewWouldHaveBeenRight => review && countedMismatches.isEmpty;
  bool get flaggedPossibleDuplicate =>
      decision.reasons.contains(Reason.possibleDuplicate);
  bool get statusMatchesGold =>
      decision.status.key == fixture.expected['expect_status'];
}

/// Runs every synthetic fixture through the pipeline, counterparty, duplicate checks and categoriser, in id order.
Future<List<EvalResult>> runSyntheticEval({String? only}) =>
    evaluate(loadFixtures(only));

/// The owner's exported labels: one fixture per record (its gold is the expected record) and
/// the owner profile the app used when it read them.
class LabelSet {
  const LabelSet(this.fixtures, this.owner, this.skippedFiles);
  final List<SyntheticFixture> fixtures;
  final OwnerProfile owner;
  final List<String> skippedFiles;
}

/// Reads every `rasid-labels-*.json` in [dir] (each a list of `{ocr_latin, ocr_devanagari,
/// lines, lines_devanagari, gold, owner}`) and rebuilds the rows the current rules would see.
LabelSet loadLabels(Directory dir) {
  final files = [
    for (final f in dir.listSync())
      if (f is File &&
          f.uri.pathSegments.last.startsWith('rasid-labels-') &&
          f.path.endsWith('.json'))
        f,
  ]..sort((a, b) => a.path.compareTo(b.path));
  final fixtures = <SyntheticFixture>[];
  final skipped = <String>[];
  final names = <String>{}, phones = <String>{}, wallets = <String>{};
  final tails = <String>{};
  for (final f in files) {
    final found = <SyntheticFixture>[];
    try {
      for (final r in jsonDecode(f.readAsStringSync()) as List) {
        OcrResult lines(String key) =>
            linesFromJson(jsonEncode(r[key]), 'label');
        final owner = r['owner'] as Map<String, dynamic>;
        names.addAll((owner['names'] as List).cast<String>());
        phones.addAll((owner['phones'] as List).cast<String>());
        wallets.addAll((owner['wallet_ids'] as List).cast<String>());
        tails.addAll((owner['account_tails'] as List).cast<String>());
        final gold = r['gold'] as Map<String, dynamic>;
        found.add(
          SyntheticFixture(
            'label-${fixtures.length + found.length + 1}',
            gold['source_type'] as String,
            '',
            Normaliser.rows(
              RowBuilder.build(
                ParsePipeline.mergeScripts(
                  lines('lines'),
                  lines('lines_devanagari'),
                ),
              ),
            ),
            gold,
          ),
        );
      }
      fixtures.addAll(found);
    } on Object {
      skipped.add(f.uri.pathSegments.last);
    }
  }
  return LabelSet(
    fixtures,
    OwnerProfile(
      names: names,
      phones: phones,
      walletIds: wallets,
      accountTails: tails,
    ),
    skipped,
  );
}

/// Runs [inputs] through the pipeline, counterparty, duplicate checks and categoriser.
Future<List<EvalResult>> evaluate(
  List<SyntheticFixture> inputs, {
  OwnerProfile? owner,
  double threshold = evalThreshold,
  Set<String> informational = const {},
}) async {
  final seed = parseSeed(File('assets/merchant_seed.json').readAsStringSync());
  final pipeline = ParsePipeline(
    parsers: <BillParser>[
      UtilityParser(),
      WalletParser(),
      BankParser(),
      RetailParser(seed.keys.toSet()),
    ],
    owner: OwnerMatcher(owner ?? syntheticOwner),
    threshold: threshold,
  );
  final resolver = CounterpartyResolver(InMemoryCounterpartyLookup());
  final categoriser = Categoriser(rules: const [], seed: seed);
  final ctx = ParseContext(importedAtUtc: DateTime.utc(2026, 12, 13, 6));
  final existing = <Txn>[];
  final out = <EvalResult>[];
  for (final f in inputs) {
    final run = pipeline.runRows(f.rows, ctx);
    final record = run.record;
    var decision = run.decision;
    final cp = await resolver.resolve(record, decision.direction);
    final exact = DuplicateCheck.exactRef(record, existing);
    if (exact != null) {
      decision = Decision(
        Status.duplicate,
        decision.confidence,
        decision.reasons,
        decision.direction,
      );
    } else if (DuplicateCheck.possible(record, cp?.id, existing) != null) {
      decision = decide(
        record,
        direction: decision.direction,
        threshold: threshold,
        possibleDuplicate: true,
      );
    }
    final cat = categoriser.categorise(
      record,
      decision.direction,
      counterpartyId: cp?.id,
      counterpartyName: cp?.displayName,
    );
    if (cat.ambiguous &&
        (decision.status == Status.autoAccepted ||
            decision.status == Status.needsReview)) {
      decision = Decision(Status.needsReview, decision.confidence, [
        ...decision.reasons,
        Reason.categoryUncertain,
      ], decision.direction);
    }
    if (decision.status != Status.duplicate) {
      existing.add(
        Txn(
          id: existing.length + 1,
          sourceType: record.sourceType,
          status: decision.status,
          txnRef: record.txnRef?.value,
          amountPaisa: record.amountPaisa?.value,
          counterpartyId: cp?.id,
          occurredAt: record.occurredAt?.value,
        ),
      );
    }
    final e = f.expected;
    final fields = <String, bool>{
      if (e.containsKey('amount_paisa'))
        'amount': record.amountPaisa?.value == e['amount_paisa'],
      if (e.containsKey('local_date'))
        'date':
            record.occurredAt != null &&
            NptDate.localDateOf(record.occurredAt!.value) == e['local_date'],
      if (e.containsKey('direction') &&
          (record.sourceType == SourceType.walletPayment ||
              record.sourceType == SourceType.bankTransfer))
        'dir': decision.direction.key == e['direction'],
      if (e.containsKey('payment_status'))
        'status': record.paymentStatus?.value.key == e['payment_status'],
      if (e.containsKey('txn_ref')) 'ref': record.txnRef?.value == e['txn_ref'],
      if (e.containsKey('counterparty_name'))
        'cpty':
            _norm(cp?.displayName ?? '') ==
            _norm(e['counterparty_name'] as String),
      if (e.containsKey('category_key'))
        'cat': cat.categoryKey == e['category_key'],
      if (e.containsKey('currency'))
        'currency': record.currency == e['currency'],
      if (e.containsKey('is_refund'))
        'refund': record.isRefund == e['is_refund'],
    };
    out.add(
      EvalResult(
        f,
        record,
        decision,
        cp?.displayName,
        cat.categoryKey,
        fields,
        informational: informational,
      ),
    );
  }
  return out;
}

({
  int refCaught,
  int refTotal,
  int nearCaught,
  int nearTotal,
  int falseDuplicates,
})
duplicateTally(List<EvalResult> rs) {
  int total(String kind) =>
      rs.where((r) => r.fixture.expected['duplicate_kind'] == kind).length;
  return (
    refCaught: rs
        .where(
          (r) =>
              r.fixture.expected['duplicate_kind'] == 'ref' &&
              r.decision.status == Status.duplicate,
        )
        .length,
    refTotal: total('ref'),
    nearCaught: rs
        .where(
          (r) =>
              r.fixture.expected['duplicate_kind'] == 'near' &&
              r.flaggedPossibleDuplicate,
        )
        .length,
    nearTotal: total('near'),
    falseDuplicates: rs
        .where(
          (r) =>
              !r.fixture.expected.containsKey('duplicate_kind') &&
              (r.decision.status == Status.duplicate ||
                  r.flaggedPossibleDuplicate),
        )
        .length,
  );
}

const syntheticNotes = [
  'Fixtures are written from the rules they test: this checks plumbing, not reading ability. No OCR runs here.',
  'Accuracy on real bills: not measured yet.',
];

/// The EVAL_DESIGN (c) table. The header says what it is not.
String renderEvalTable(
  List<EvalResult> rs, {
  String? header,
  List<String> notes = syntheticNotes,
}) {
  const cols = [
    'source',
    'n',
    'auto',
    'correct',
    'wrong_conf',
    'review',
    'rv_right',
    'wwc_rate',
    'wrong_status',
    ...fieldColumns,
  ];
  final sources = [for (final s in SourceType.values) s.key]
    ..removeWhere((s) => !rs.any((r) => r.fixture.source == s));
  final rows = <List<String>>[];
  for (final s in [...sources, 'ALL']) {
    final g = s == 'ALL' ? rs : rs.where((r) => r.fixture.source == s).toList();
    final auto = g.where((r) => r.auto).length;
    final wrong = g.where((r) => r.wrongConfident).length;
    String wrongStatus(List<EvalResult> g) {
      final gold = g.where(
        (r) => r.fixture.expected.containsKey('expect_status'),
      );
      return gold.isEmpty
          ? 'n/a'
          : '${gold.where((r) => !r.statusMatchesGold).length}/${gold.length}';
    }

    String field(String c) {
      final scored = g.where((r) => r.fields.containsKey(c)).toList();
      final ok = scored.where((r) => r.fields[c]!).length;
      return '$ok/${scored.length}';
    }

    rows.add([
      s,
      '${g.length}',
      '$auto',
      '${g.where((r) => r.correct).length}',
      '$wrong',
      '${g.where((r) => r.review).length}',
      '${g.where((r) => r.reviewWouldHaveBeenRight).length}',
      auto == 0
          ? 'n/a'
          : '$wrong/$auto (${(100 * wrong / auto).toStringAsFixed(1)}%, 95% upper ${(100 * wilsonUpper(wrong, auto)).toStringAsFixed(1)}%)',
      wrongStatus(g),
      for (final c in fieldColumns) field(c),
    ]);
  }
  final widths = [
    for (var i = 0; i < cols.length; i++)
      [
        cols[i],
        ...rows.map((r) => r[i]),
      ].map((x) => x.length).reduce((a, b) => a > b ? a : b),
  ];
  String fmt(List<String> r) => [
    for (var i = 0; i < r.length; i++)
      i == 0 ? r[i].padRight(widths[i]) : r[i].padLeft(widths[i]),
  ].join('  ');
  final d = duplicateTally(rs);
  return [
    header ??
        'SYNTHETIC PIPELINE CHECK - NOT ACCURACY   (n=${rs.length}, parser set v1)',
    fmt(cols),
    ...rows.map(fmt),
    'duplicates: exact n/a (same-file check is import-level)  ref ${d.refCaught}/${d.refTotal}  near ${d.nearCaught}/${d.nearTotal}  false ${d.falseDuplicates}',
    'rv_right = sent to review although every scored field was right; wwc_rate = wrong-when-confident = wrong_conf / auto, with the 95% Wilson upper bound.',
    'wrong_status = bills whose decision differs from the expected status (synthetic only). dir is scored on wallet and bank receipts only.',
    ...notes,
  ].join('\n');
}
