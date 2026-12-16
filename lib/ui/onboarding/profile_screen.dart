import 'package:flutter/material.dart';

import '../../domain/owner_match.dart';
import '../app_scope.dart';
import '../design/tokens.dart';
import '../settings_controller.dart';

List<String> _split(String raw) => [
  for (final v in raw.split(RegExp(r'[,\n]')))
    if (v.trim().isNotEmpty) v.trim(),
];

/// What the owner has typed in the four profile fields, and whether it is acceptable.
class ProfileDraft extends ChangeNotifier {
  ProfileDraft(OwnerProfile o) {
    names.text = o.names.join(', ');
    phones.text = o.phones.join(', ');
    wallets.text = o.walletIds.join(', ');
    tails.text = o.accountTails.join(', ');
  }

  final names = TextEditingController();
  final phones = TextEditingController();
  final wallets = TextEditingController();
  final tails = TextEditingController();
  String? phoneError, tailError;

  /// Sets the field errors; true when nothing needs fixing.
  bool validate() {
    final badPhone = _split(phones.text)
        .where((p) => normalisePhone(p) == null);
    final badTail = _split(tails.text)
        .where((t) => t.replaceAll(RegExp(r'\D'), '').length < 3);
    phoneError = badPhone.isEmpty
        ? null
        : 'Check this number: ${badPhone.first}';
    tailError = badTail.isEmpty
        ? null
        : 'Type the last 3 or 4 digits: ${badTail.first}';
    notifyListeners();
    return phoneError == null && tailError == null;
  }

  Future<void> save(SettingsController settings) => settings.saveProfile(
    names: _split(names.text),
    phones: _split(phones.text),
    walletIds: _split(wallets.text),
    accountTails: _split(tails.text),
  );

  @override
  void dispose() {
    for (final c in [names, phones, wallets, tails]) {
      c.dispose();
    }
    super.dispose();
  }
}

/// The four profile fields with short labels and a line of help under each.
class ProfileFields extends StatelessWidget {
  const ProfileFields({super.key, required this.draft});

  final ProfileDraft draft;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: draft,
    builder: (context, _) => Column(
      children: [
        TextField(
          controller: draft.names,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(
            labelText: 'Your name',
            helperText: 'Other spellings, separated by commas',
            helperMaxLines: 2,
          ),
        ),
        const SizedBox(height: s4),
        TextField(
          controller: draft.phones,
          keyboardType: TextInputType.phone,
          decoration: InputDecoration(
            labelText: 'Phone numbers',
            errorText: draft.phoneError,
          ),
        ),
        const SizedBox(height: s4),
        TextField(
          controller: draft.wallets,
          decoration: const InputDecoration(labelText: 'Wallet IDs (optional)'),
        ),
        const SizedBox(height: s4),
        TextField(
          controller: draft.tails,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            labelText: 'Bank account last digits (optional)',
            errorText: draft.tailError,
          ),
        ),
      ],
    ),
  );
}

/// The owner's own names, phones and wallet ids, edited later from Settings or the Check tab:
/// used only to tell paid from received. (First run uses the same fields on the second page of
/// onboarding.)
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  ProfileDraft? _draft;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _draft ??= ProfileDraft(AppScope.of(context).settings.owner);
  }

  @override
  void dispose() {
    _draft?.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final draft = _draft!;
    if (!draft.validate()) {
      return;
    }
    final navigator = Navigator.of(context);
    await draft.save(AppScope.of(context).settings);
    if (mounted) {
      navigator.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Your details')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(pagePadding, s2, pagePadding, s8),
        children: [
          Text(
            'So Rasid can tell what you paid from what you received. This stays on your phone.',
            style: theme.textTheme.bodyLarge?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: s5),
          ProfileFields(draft: _draft!),
          const SizedBox(height: s6),
          FilledButton(onPressed: _save, child: const Text('Save')),
        ],
      ),
    );
  }
}
