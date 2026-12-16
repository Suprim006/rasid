import 'package:flutter/material.dart';

/// The privacy statement, one fact per section (PLAN section 13). Worded so the owner can publish
/// it as it stands.
const privacyHeadline = 'Your bills never leave this phone.';

const privacySections = <(IconData, String, String)>[
  (
    Icons.person_off_rounded,
    'No account',
    'Rasid has no account and no server. There is nothing to sign in to.',
  ),
  (
    Icons.wifi_off_rounded,
    'No internet permission',
    'The app has no internet permission, so it cannot send your bills, names, phone numbers or amounts anywhere.',
  ),
  (
    Icons.phone_android_rounded,
    'Read on the phone',
    "Text is read from your photos by Google ML Kit running on the phone, with its models built into the app. Photos and records live in the app's private storage.",
  ),
  (
    Icons.save_alt_rounded,
    'Backups are files you make',
    'Android cloud backup is turned off for Rasid. The only copy that ever leaves the app is an export file you make yourself. That file is not encrypted, so keep it somewhere safe.',
  ),
  (
    Icons.delete_outline_rounded,
    'Uninstalling deletes everything',
    'Uninstalling the app deletes everything you have not exported.',
  ),
];
