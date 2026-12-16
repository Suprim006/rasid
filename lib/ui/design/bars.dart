import 'package:flutter/material.dart';

import 'tokens.dart';

/// A few plain bars with a label under each: the last one in full colour, the rest faded.
/// Plain widgets rather than a chart, so labels stay sharp at large text sizes.
class MiniBars extends StatelessWidget {
  const MiniBars({
    super.key,
    required this.values,
    this.labels,
    this.valueLabels,
    this.height = 96,
    this.barWidth = 22,
  });

  final List<int> values;

  /// Under each bar; an empty string hides that one. Null shows no labels at all.
  final List<String>? labels;

  /// Over each bar (compact amounts); null shows none.
  final List<String>? valueLabels;
  final double height, barWidth;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final top = values.fold<int>(1, (m, v) => v > m ? v : m);
    final muted = theme.textTheme.labelSmall?.copyWith(
      color: scheme.onSurfaceVariant,
    );
    return ExcludeSemantics(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < values.length; i++)
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (valueLabels != null)
                    Text(
                      valueLabels![i],
                      maxLines: 1,
                      overflow: TextOverflow.clip,
                      style: muted,
                    ),
                  const SizedBox(height: s1),
                  Container(
                    width: barWidth,
                    height: values[i] == 0
                        ? 2
                        : (height * values[i] / top).clamp(4, height),
                    decoration: BoxDecoration(
                      color: values[i] == 0
                          ? scheme.outlineVariant
                          : i == values.length - 1
                          ? scheme.primary
                          : scheme.primary.withValues(alpha: 0.35),
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(barRadius),
                      ),
                    ),
                  ),
                  if (labels != null) ...[
                    const SizedBox(height: s1),
                    Text(labels![i], maxLines: 1, style: muted),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}
