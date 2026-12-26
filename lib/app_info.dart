import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// The version in pubspec.yaml, kept equal by a test.
const String appVersion = '0.10.1';

const String appName = 'Lorem Arcade';
const String appLegalese = 'GPL-3.0, © 2026 KBrandt.dev';

/// Where the source code and every new version are.
final Uri sourceUrl = Uri.parse('https://github.com/KobeBrandt/lorem-arcade');

/// Licence texts that ship as an asset, by what they are for. Flutter adds
/// those of the packages by itself.
const Map<String, List<String>> _licenceAssets = {
  'LICENSE': [appName],
  'assets/licenses/noto_sans_symbols.txt': ['Noto Sans Symbols'],
  'assets/licenses/roboto.txt': ['Roboto'],
  'assets/licenses/material_icons.txt': ['Material Icons'],
};

/// Puts the licence of the app and of its fonts on the licence page.
void registerLicences() => LicenseRegistry.addLicense(() async* {
  for (final MapEntry(key: asset, value: names) in _licenceAssets.entries) {
    yield LicenseEntryWithLineBreaks(names, await rootBundle.loadString(asset));
  }
});
