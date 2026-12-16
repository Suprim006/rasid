import 'package:flutter/material.dart';

import '../design/cards.dart';
import '../design/tokens.dart';
import '../privacy.dart';

/// The privacy statement in full: one line up top, then one fact per section.
class PrivacyScreen extends StatelessWidget {
  const PrivacyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Privacy statement')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(pagePadding, s2, pagePadding, s8),
        children: [
          Text(privacyHeadline, style: theme.textTheme.headlineMedium),
          const SizedBox(height: s5),
          RasidCard(
            child: Column(
              children: [
                for (final (i, (icon, title, text))
                    in privacySections.indexed) ...[
                  if (i > 0) const SizedBox(height: s5),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: theme.colorScheme.primaryContainer,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          icon,
                          size: 22,
                          color: theme.colorScheme.onPrimaryContainer,
                        ),
                      ),
                      const SizedBox(width: s4),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(title, style: theme.textTheme.titleSmall),
                            const SizedBox(height: s1),
                            Text(text, style: theme.textTheme.bodyLarge),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
