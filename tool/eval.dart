// Prints the EVAL_DESIGN table. It reports and never gates: results never change the exit code.
// A mistyped or unknown argument prints the usage and exits with 2, so a typo can never pass for
// the owner's own result.
//
//   dart run tool/eval.dart                         synthetic fixtures (a pipeline check)
//   dart run tool/eval.dart --labels private/labels  the owner's exported labels
//   dart run tool/eval.dart --labels <dir> --calibrate
import 'dart:io';

import 'eval_core.dart';

const _minLabelsForRates = 50;
const _calibrationMinAuto = 30;
const _calibrationMaxWrongRate = 0.02;

const _usage = '''Usage:
  dart run tool/eval.dart                           synthetic fixtures (a pipeline check)
  dart run tool/eval.dart --labels <dir>            the labels exported from the app
  dart run tool/eval.dart --labels <dir> --calibrate''';

const _labelNotes = [
  'Bias: these are the bills you chose to label, mostly from Check. The rates describe that set, not all your bills.',
  'cpty and cat are shown but do not count toward wrong_conf: a renamed or merged shop and a category you chose are your edits, and the shop rules you taught are not in the file. A bill that prints no date counts as a wrong date.',
];

Future<void> main(List<String> args) async {
  exitCode = await runEval(args, stdout);
}

/// Runs the tool for [args], writing to [out]. Returns the exit code: 0, or 2 for a usage error.
Future<int> runEval(List<String> args, StringSink out) async {
  var calibrate = false;
  String? labelsDir;
  for (var i = 0; i < args.length; i++) {
    switch (args[i]) {
      case '--calibrate':
        calibrate = true;
      case '--labels':
        if (i + 1 >= args.length || args[i + 1].startsWith('--')) {
          out.writeln('--labels needs a folder, for example private/labels.');
          out.writeln(_usage);
          return 2;
        }
        labelsDir = args[++i];
      default:
        out.writeln('Unknown argument ${args[i]}.');
        out.writeln(_usage);
        return 2;
    }
  }
  if (labelsDir == null) {
    if (calibrate) {
      out.writeln('--calibrate needs --labels <dir>.');
      out.writeln(_usage);
      return 2;
    }
    out.writeln(renderEvalTable(await runSyntheticEval()));
    return 0;
  }
  final dir = Directory(labelsDir);
  if (!dir.existsSync()) {
    out.writeln('No folder ${dir.path}.');
    return 0;
  }
  final labels = loadLabels(dir);
  for (final name in labels.skippedFiles) {
    out.writeln('Skipped $name: not a Rasid labels file.');
  }
  if (labels.fixtures.isEmpty) {
    out.writeln('No labelled examples found in ${dir.path}.');
    return 0;
  }
  final results = await evaluate(
    labels.fixtures,
    owner: labels.owner,
    informational: labelInformationalFields,
  );
  out.writeln(
    renderEvalTable(
      results,
      header: 'OWNER LABELS (n=${results.length}, private)',
      notes: [
        if (results.length < _minLabelsForRates)
          'Fewer than $_minLabelsForRates labels: read every rate as a guess.',
        ..._labelNotes,
      ],
    ),
  );
  if (calibrate) {
    await _calibrate(labels, out);
  }
  return 0;
}

String _percent(double x) => '${(100 * x).toStringAsFixed(1)}%';

/// Auto-accept and wrong-when-confident rate (with its upper bound) at each threshold. A
/// threshold is suggested only from [_minLabelsForRates] labels, and then only as the lowest
/// score actually seen among the accepted labelled bills: no bill scored lower, so nothing
/// supports a lower one.
Future<void> _calibrate(LabelSet labels, StringSink out) async {
  out.writeln('');
  out.writeln(
    'threshold  auto  auto_rate  wrong_conf  wwc_rate (95% upper bound)',
  );
  double? pick;
  double lowestSeen = 0;
  double upper = 1;
  for (var i = 50; i <= 99; i++) {
    final t = i / 100;
    final rs = await evaluate(
      labels.fixtures,
      owner: labels.owner,
      threshold: t,
      informational: labelInformationalFields,
    );
    final accepted = rs.where((r) => r.auto).toList();
    final auto = accepted.length;
    final wrong = rs.where((r) => r.wrongConfident).length;
    final wrongRate = auto == 0 ? 0.0 : wrong / auto;
    if (pick == null &&
        auto >= _calibrationMinAuto &&
        wrongRate <= _calibrationMaxWrongRate) {
      pick = t;
      upper = wilsonUpper(wrong, auto);
      lowestSeen = accepted
          .map((r) => r.decision.confidence)
          .reduce((a, b) => a < b ? a : b);
    }
    out.writeln(
      '${t.toStringAsFixed(2).padLeft(9)}  ${'$auto'.padLeft(4)}  '
      '${_percent(auto / rs.length).padLeft(9)}  '
      '${'$wrong'.padLeft(10)}  ${_percent(wrongRate)} (upper ${_percent(wilsonUpper(wrong, auto))})',
    );
  }
  final n = labels.fixtures.length;
  if (n < _minLabelsForRates) {
    out.writeln(
      'Suggested threshold: not enough labels (you have $n, at least $_minLabelsForRates are needed). The rows above are a guide only.',
    );
  } else if (pick == null) {
    out.writeln(
      'Suggested threshold: not enough labels (no threshold has at least $_calibrationMinAuto accepted bills with at most 2% wrong).',
    );
  } else {
    final suggested = (lowestSeen * 100).floor() / 100;
    out.writeln(
      'Suggested threshold: ${suggested.toStringAsFixed(2)} (the lowest score among your accepted labelled bills; at most 2% wrong seen among at least $_calibrationMinAuto, but the 95% upper bound is ${_percent(upper)}). You decide.',
    );
  }
}
