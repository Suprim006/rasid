import 'package:sqflite/sqflite.dart';

import '../domain/owner_match.dart';

class Settings {
  const Settings({
    this.ownerDisplayName,
    this.lockEnabled = false,
    this.secureScreen = false,
    this.reviewThreshold = 0.85,
    this.onboarded = false,
  });
  final String? ownerDisplayName;
  final bool lockEnabled, secureScreen, onboarded;
  final double reviewThreshold;

  Settings copyWith({
    String? ownerDisplayName,
    bool? lockEnabled,
    bool? secureScreen,
    double? reviewThreshold,
    bool? onboarded,
  }) => Settings(
    ownerDisplayName: ownerDisplayName ?? this.ownerDisplayName,
    lockEnabled: lockEnabled ?? this.lockEnabled,
    secureScreen: secureScreen ?? this.secureScreen,
    reviewThreshold: reviewThreshold ?? this.reviewThreshold,
    onboarded: onboarded ?? this.onboarded,
  );
}

class SettingsRepo {
  const SettingsRepo(this._db);
  final DatabaseExecutor _db;

  Future<Settings> get() async {
    final r = (await _db.query('settings')).single;
    return Settings(
      ownerDisplayName: r['owner_display_name'] as String?,
      lockEnabled: r['lock_enabled'] == 1,
      secureScreen: r['secure_screen'] == 1,
      reviewThreshold: (r['review_threshold'] as num).toDouble(),
      onboarded: r['onboarded'] == 1,
    );
  }

  Future<void> save(Settings s) => _db.update('settings', {
    'owner_display_name': s.ownerDisplayName,
    'lock_enabled': s.lockEnabled ? 1 : 0,
    'secure_screen': s.secureScreen ? 1 : 0,
    'review_threshold': s.reviewThreshold,
    'onboarded': s.onboarded ? 1 : 0,
  });

  /// The report period the user last chose (a `PeriodKind` name). Kept out of [Settings] so the
  /// settings screen's whole-row [save] cannot overwrite it with a stale copy.
  Future<String> reportPeriod() async =>
      (await _db.query(
            'settings',
            columns: ['report_period'],
          )).single['report_period']
          as String;

  Future<void> setReportPeriod(String kind) =>
      _db.update('settings', {'report_period': kind});

  /// Whether the owner has dismissed the "put Rasid first when you share" tip with "Got it".
  /// Kept out of [Settings] for the same reason as [reportPeriod].
  Future<bool> shareTipSeen() async =>
      (await _db.query(
        'settings',
        columns: ['share_tip_seen'],
      )).single['share_tip_seen'] ==
      1;

  Future<void> setShareTipSeen(bool seen) =>
      _db.update('settings', {'share_tip_seen': seen ? 1 : 0});
}

class OwnerRepo {
  const OwnerRepo(this._db);
  final DatabaseExecutor _db;

  Future<OwnerProfile> load() async {
    final rows = await _db.query('owner_aliases');
    Set<String> of(String kind) => {
      for (final r in rows)
        if (r['kind'] == kind) r['value_norm'] as String,
    };
    return OwnerProfile(
      names: of('name'),
      phones: of('phone'),
      walletIds: of('wallet_id'),
      accountTails: of('account_tail'),
    );
  }

  /// Replaces the stored profile; values are stored as the (already normalised) profile holds them.
  Future<void> save(OwnerProfile p) async {
    await _db.delete('owner_aliases');
    final batch = _db.batch();
    void add(String kind, Set<String> values) {
      for (final v in values) {
        batch.insert('owner_aliases', {'kind': kind, 'value_norm': v});
      }
    }

    add('name', p.names);
    add('phone', p.phones);
    add('wallet_id', p.walletIds);
    add('account_tail', p.accountTails);
    await batch.commit(noResult: true);
  }
}
