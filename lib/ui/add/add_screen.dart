import 'package:flutter/material.dart';

import '../../domain/enums.dart';
import '../app_scope.dart';
import '../design/cards.dart';
import '../design/tokens.dart';
import '../share/share_tutorial.dart';
import 'import_progress.dart';

/// Capture: camera, gallery (several at once) and a reminder of the Share sheet.
class AddScreen extends StatelessWidget {
  const AddScreen({super.key, required this.onCheck});

  /// Opens the review queue ("Check it" / "Check them").
  final VoidCallback onCheck;

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    final importer = services.importer;
    final theme = Theme.of(context);
    return Scaffold(
      body: CustomScrollView(
        slivers: [
          const SliverAppBar.medium(title: Text('Add a bill'), pinned: true),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(
              pagePadding,
              s1,
              pagePadding,
              s8,
            ),
            sliver: SliverList.list(
              children: [
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: _Tile(
                          key: const Key('add.camera'),
                          icon: Icons.photo_camera_rounded,
                          label: 'Take a photo',
                          onTap: () async {
                            final path = await services.picker.pickCamera();
                            if (path != null) {
                              importer.enqueue([path], ImageSource.camera);
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: cardGap),
                      Expanded(
                        child: _Tile(
                          key: const Key('add.gallery'),
                          icon: Icons.photo_library_rounded,
                          label: 'Choose screenshots',
                          onTap: () async {
                            importer.enqueue(
                              await services.picker.pickGallery(),
                              ImageSource.gallery,
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
                ListenableBuilder(
                  listenable: importer,
                  builder: (context, _) => importer.total == 0
                      ? const SizedBox.shrink()
                      : Padding(
                          padding: const EdgeInsets.only(top: cardGap),
                          child: ImportProgressRow(
                            importer: importer,
                            onCheck: onCheck,
                          ),
                        ),
                ),
                ListenableBuilder(
                  listenable: services.settings,
                  builder: (context, _) => services.settings.shareTipSeen
                      ? const SizedBox.shrink()
                      : const Padding(
                          padding: EdgeInsets.only(top: cardGap),
                          child: _ShareTip(),
                        ),
                ),
                const SizedBox(height: sectionGap),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.lock_rounded,
                      size: 18,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: s2),
                    Flexible(
                      child: Text(
                        'Read on this phone. Nothing is uploaded.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// One of the two equal ways in: a big icon over a short label.
class _Tile extends StatelessWidget {
  const _Tile({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(cardRadius),
      child: InkWell(
        borderRadius: BorderRadius.circular(cardRadius),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 140),
          child: Padding(
            padding: const EdgeInsets.all(s4),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primaryContainer,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    icon,
                    size: 28,
                    color: theme.colorScheme.onPrimaryContainer,
                  ),
                ),
                const SizedBox(height: s3),
                Text(
                  label,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleSmall,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The fastest way in, and how to keep Rasid at the front of the share list.
class _ShareTip extends StatelessWidget {
  const _ShareTip();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return RasidCard(
      key: const Key('add.shareTip'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const ShareRowSketch(),
          const SizedBox(height: s3),
          Text(
            'Fastest: share from eSewa, Khalti or your bank app. Tap Share on the payment screen, then Rasid.',
            style: theme.textTheme.bodyLarge,
          ),
          const SizedBox(height: s1),
          TextButton(
            style: TextButton.styleFrom(
              padding: EdgeInsets.zero,
              alignment: Alignment.centerLeft,
            ),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const ShareTutorialScreen(),
              ),
            ),
            child: const Text('Put Rasid first in the share list'),
          ),
        ],
      ),
    );
  }
}
