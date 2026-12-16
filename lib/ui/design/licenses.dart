import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// The version shown under About; keep it equal to `version:` in pubspec.yaml (a test checks).
const appVersion = '1.0.0';

/// The two bundled fonts are SIL OFL: the licence text must travel with them, so it is listed on
/// the licence page.
void registerFontLicenses() {
  LicenseRegistry.addLicense(() async* {
    for (final (package, asset) in [
      ('Manrope', 'assets/fonts/OFL-Manrope.txt'),
      ('Noto Sans Devanagari', 'assets/fonts/OFL-NotoSansDevanagari.txt'),
    ]) {
      yield LicenseEntryWithLineBreaks([
        package,
      ], await rootBundle.loadString(asset));
    }
  });
}
