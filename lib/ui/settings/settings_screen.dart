import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../design/cards.dart';
import '../design/feedback.dart';
import '../design/licenses.dart';
import '../design/tokens.dart';
import '../onboarding/profile_screen.dart';
import '../share/share_tutorial.dart';
import 'privacy_screen.dart';

/// Your details, sharing, privacy switches, backup and restore, photo clean-up and re-reading
/// every bill.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  var _busy = false;

  Future<void> _run(Future<String> action) async {
    setState(() => _busy = true);
    final message = await action;
    if (!mounted) {
      return;
    }
    setState(() => _busy = false);
    showRasidSnackBar(context, message);
  }

  Future<bool> _confirm(String question, String yes) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          content: Text(question),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(yes),
            ),
          ],
        ),
      ) ??
      false;

  void _open(Widget screen) =>
      Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => screen));

  @override
  Widget build(BuildContext context) {
    final settings = AppScope.of(context).settings;
    return Scaffold(
      body: CustomScrollView(
        slivers: [
          const SliverAppBar.medium(title: Text('Settings'), pinned: true),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(pagePadding, 0, pagePadding, s8),
            sliver: SliverToBoxAdapter(
              child: ListenableBuilder(
                listenable: settings,
                builder: (context, _) => Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_busy) const LinearProgressIndicator(),
                    const SectionLabel('You'),
                    _Group([
                      _Row(
                        icon: Icons.person_rounded,
                        title: 'Your details',
                        subtitle: 'Names, phones and wallet ids that tell paid from received.',
                        onTap: () => _open(const ProfileScreen()),
                      ),
                    ]),
                    const SectionLabel('Sharing'),
                    _Group([
                      _Row(
                        icon: Icons.ios_share_rounded,
                        title: 'Put Rasid first in the share list',
                        subtitle: 'Three steps, on any phone.',
                        onTap: () => _open(const ShareTutorialScreen()),
                      ),
                      if (settings.canPin)
                        _Row(
                          icon: Icons.add_to_home_screen_rounded,
                          title: "Add 'Add bill' to home screen",
                          subtitle: 'A shortcut that opens Add straight away.',
                          enabled: !_busy,
                          onTap: () => _run(settings.pinAddShortcut()),
                        ),
                    ]),
                    const SectionLabel('Privacy'),
                    _Group([
                      SwitchListTile(
                        secondary: const Icon(Icons.lock_rounded),
                        title: const Text('Lock Rasid'),
                        subtitle: const Text(
                          'Asks for the PIN, pattern or fingerprint when you open '
                          'it and after a minute away.',
                        ),
                        value: settings.settings.lockEnabled,
                        onChanged: _busy
                            ? null
                            : (on) => _run(settings.setLock(on)),
                      ),
                      SwitchListTile(
                        secondary: const Icon(Icons.visibility_off_rounded),
                        title: const Text(
                          'Hide Rasid in recent apps and screenshots',
                        ),
                        subtitle: const Text(
                          'Screenshots of Rasid come out black while this is on.',
                        ),
                        value: settings.settings.secureScreen,
                        onChanged: settings.setSecureScreen,
                      ),
                      _Row(
                        icon: Icons.privacy_tip_rounded,
                        title: 'Privacy statement',
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => _open(const PrivacyScreen()),
                      ),
                    ]),
                    const SectionLabel('Backup'),
                    _Group([
                      _Row(
                        icon: Icons.file_upload_rounded,
                        title: 'Save a backup',
                        subtitle:
                            'One file with every bill and the text we read. Photos are not '
                            'included. The file is not encrypted.',
                        enabled: !_busy,
                        onTap: () => _run(settings.exportBackup()),
                      ),
                      _Row(
                        icon: Icons.fact_check_rounded,
                        title: 'Export labelled examples',
                        subtitle:
                            'Bills you marked as examples, for the accuracy check on a computer. '
                            'Holds your names, phone numbers and bills; not encrypted.',
                        enabled: !_busy,
                        onTap: () => _run(settings.exportLabels()),
                      ),
                      _Row(
                        icon: Icons.file_download_rounded,
                        title: 'Restore from a backup',
                        subtitle: 'Replaces everything in Rasid with the file.',
                        enabled: !_busy,
                        onTap: () async {
                          if (await _confirm(
                            'Everything in Rasid now will be replaced by the backup file. Continue?',
                            'Replace',
                          )) {
                            await _run(settings.importBackup());
                          }
                        },
                      ),
                    ]),
                    const SectionLabel('Tidy up'),
                    _Group([
                      _Row(
                        icon: Icons.delete_sweep_rounded,
                        title: 'Delete photos older than 90 days',
                        subtitle: 'Bills and the text we read stay; only the pictures go.',
                        enabled: !_busy,
                        onTap: () async {
                          if (await _confirm(
                            'Delete every stored photo older than 90 days?',
                            'Delete',
                          )) {
                            await _run(settings.deleteOldPhotos());
                          }
                        },
                      ),
                      _Row(
                        icon: Icons.refresh_rounded,
                        title: 'Re-read all bills',
                        subtitle: 'Run this after updating Rasid so unclassified bills are sorted again. Your own fixes stay.',
                        enabled: !_busy,
                        onTap: () => _run(settings.reparseAll()),
                      ),
                    ]),
                    const SectionLabel('Advanced'),
                    _Group([
                      _Row(
                        icon: Icons.tune_rounded,
                        title: 'Check threshold',
                        subtitle:
                            'How sure Rasid must be before counting a bill without asking: '
                            '${(settings.settings.reviewThreshold * 100).round()}%. '
                            'Lower means fewer checks, more mistakes.',
                      ),
                    ]),
                    const SectionLabel('About'),
                    _Group([
                      _Row(
                        icon: Icons.info_rounded,
                        title: 'Rasid $appVersion',
                        subtitle:
                            'Reads bills on your phone. Nothing is uploaded.',
                      ),
                      _Row(
                        icon: Icons.description_rounded,
                        title: 'Open-source licences',
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => showLicensePage(
                          context: context,
                          applicationName: 'Rasid',
                          applicationVersion: appVersion,
                        ),
                      ),
                    ]),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// One card of settings rows with hairlines between them.
class _Group extends StatelessWidget {
  const _Group(this.rows);

  final List<Widget> rows;

  @override
  Widget build(BuildContext context) => RasidCard(
    padding: EdgeInsets.zero,
    child: Column(
      children: [
        for (final (i, r) in rows.indexed) ...[
          if (i > 0) const Divider(indent: 56),
          r,
        ],
      ],
    ),
  );
}

class _Row extends StatelessWidget {
  const _Row({
    required this.icon,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
    this.enabled = true,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool enabled;

  @override
  Widget build(BuildContext context) => ListTile(
    minTileHeight: 64,
    leading: Icon(icon, color: Theme.of(context).colorScheme.onSurfaceVariant),
    title: Text(title),
    subtitle: subtitle == null ? null : Text(subtitle!),
    trailing: trailing,
    enabled: enabled,
    onTap: onTap,
  );
}
