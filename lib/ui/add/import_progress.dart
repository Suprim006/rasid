import 'package:flutter/material.dart';

import '../design/cards.dart';
import '../design/format.dart';
import '../design/tokens.dart';
import '../import_controller.dart';

/// "Reading bill 2 of 5" while the queue runs; what happened once it is empty.
class ImportProgressRow extends StatelessWidget {
  const ImportProgressRow({
    super.key,
    required this.importer,
    required this.onCheck,
  });

  final ImportController importer;
  final VoidCallback onCheck;

  @override
  Widget build(BuildContext context) {
    if (importer.total == 0) {
      return const SizedBox.shrink();
    }
    final i = importer;
    final theme = Theme.of(context);
    final notes = [
      if (i.alreadyAdded > 0)
        '${plural(i.alreadyAdded, 'bill')} already added.',
      ...i.problems,
    ];
    return RasidCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (i.busy) ...[
            Text(
              'Reading bill ${(i.finished + 1).clamp(1, i.total)} of ${i.total}',
              style: theme.textTheme.titleSmall,
            ),
            const SizedBox(height: s3),
            ClipRRect(
              borderRadius: BorderRadius.circular(trackRadius),
              child: LinearProgressIndicator(
                minHeight: 8,
                value: i.finished / i.total,
              ),
            ),
          ] else ...[
            Text(
              '${plural(i.added, 'bill')} added.',
              style: theme.textTheme.titleSmall,
            ),
            if (i.toCheck > 0) ...[
              const SizedBox(height: s1),
              Text(
                '${i.toCheck} ${i.toCheck == 1 ? 'needs' : 'need'} a quick check.',
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: s3),
              FilledButton(
                onPressed: onCheck,
                child: Text(i.toCheck == 1 ? 'Check it' : 'Check them'),
              ),
            ],
          ],
          for (final n in notes) ...[
            const SizedBox(height: s1),
            Text(
              n,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
