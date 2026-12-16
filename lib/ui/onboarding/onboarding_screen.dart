import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../design/app_mark.dart';
import '../design/tokens.dart';
import '../settings/privacy_screen.dart';
import '../share/share_tutorial.dart';
import 'profile_screen.dart';

/// First run: what Rasid is, who you are (so paid and received can be told apart), and how to
/// put Rasid first in the share list. "Set up later" skips the profile.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _pages = PageController();
  ProfileDraft? _draft;
  var _page = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _draft ??= ProfileDraft(AppScope.of(context).settings.owner);
  }

  @override
  void dispose() {
    _pages.dispose();
    _draft?.dispose();
    super.dispose();
  }

  void _go(int page) {
    setState(() => _page = page);
    _pages.animateToPage(
      page,
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 250),
      curve: Curves.easeOut,
    );
  }

  void _next() {
    if (_page == 1 && !_draft!.validate()) {
      return;
    }
    _go(_page + 1);
  }

  /// Ends onboarding with the profile as typed; [seen] is whether the tip needs to come back.
  Future<void> _finish({required bool seen}) async {
    final settings = AppScope.of(context).settings;
    await settings.setShareTipSeen(seen);
    await _draft!.save(settings);
  }

  @override
  Widget build(BuildContext context) {
    final settings = AppScope.of(context).settings;
    final theme = Theme.of(context);
    return PopScope(
      canPop: _page == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _go(_page - 1);
      },
      child: Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: PageView(
                  controller: _pages,
                  physics: const NeverScrollableScrollPhysics(),
                  children: [
                    const _Welcome(),
                    _Page(
                      children: [
                        Text(
                          'About you',
                          style: theme.textTheme.headlineMedium,
                        ),
                        const SizedBox(height: s2),
                        Text(
                          'So Rasid can tell what you paid from what you received. This stays on your phone.',
                          style: theme.textTheme.bodyLarge?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: s5),
                        ProfileFields(draft: _draft!),
                      ],
                    ),
                    const _Page(children: [ShareTutorial()]),
                  ],
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < 3; i++)
                    Container(
                      width: i == _page ? 20 : 8,
                      height: 8,
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      decoration: BoxDecoration(
                        color: i == _page
                            ? theme.colorScheme.primary
                            : theme.colorScheme.outline,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  pagePadding,
                  s4,
                  pagePadding,
                  s2,
                ),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _page < 2 ? _next : () => _finish(seen: true),
                    child: Text(_page < 2 ? 'Next' : 'Got it'),
                  ),
                ),
              ),
              if (_page == 1)
                TextButton(
                  onPressed: settings.skipOnboarding,
                  child: const Text('Set up later'),
                )
              else if (_page == 2)
                TextButton(
                  onPressed: () => _finish(seen: false),
                  child: const Text('Show me again later'),
                )
              else
                const SizedBox(height: 48),
              const SizedBox(height: s2),
            ],
          ),
        ),
      ),
    );
  }
}

class _Page extends StatelessWidget {
  const _Page({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.fromLTRB(pagePadding, s6, pagePadding, s4),
    children: children,
  );
}

class _Welcome extends StatelessWidget {
  const _Welcome();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return _Page(
      children: [
        const Align(child: AppMark(size: 96)),
        const SizedBox(height: s5),
        Text(
          'Rasid',
          textAlign: TextAlign.center,
          style: theme.textTheme.headlineMedium,
        ),
        const SizedBox(height: s2),
        Text(
          'See where your money goes, from bills and payment screenshots.',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyLarge?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: s8),
        for (final (icon, text) in const [
          (Icons.photo_camera_rounded, 'Photo or screenshot'),
          (Icons.insights_rounded, 'Clear monthly report'),
          (Icons.lock_rounded, 'Never leaves your phone'),
        ])
          Padding(
            padding: const EdgeInsets.symmetric(vertical: s2),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primaryContainer,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    icon,
                    color: theme.colorScheme.onPrimaryContainer,
                  ),
                ),
                const SizedBox(width: s4),
                Expanded(child: Text(text, style: theme.textTheme.titleSmall)),
              ],
            ),
          ),
        const SizedBox(height: s4),
        Center(
          child: TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const PrivacyScreen()),
            ),
            child: const Text('How we keep it private'),
          ),
        ),
      ],
    );
  }
}
