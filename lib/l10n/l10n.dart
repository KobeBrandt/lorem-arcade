import 'package:material_ui/material_ui.dart';

import '../settings.dart';
import 'app_localizations.dart';
import 'app_localizations_en.dart';

export 'app_localizations.dart';
export 'titles.dart';

/// Looks up a text once the language is known.
typedef L10nText = String Function(AppLocalizations l10n);

/// The texts when no language is set, and of everything not translated.
final AppLocalizations englishTexts = AppLocalizationsEn();

extension L10nContext on BuildContext {
  /// The texts in the language of the app.
  AppLocalizations get l10n => AppLocalizations.of(this) ?? englishTexts;
}

/// The locale to force for [language], or null to follow the phone.
Locale? localeOf(AppLanguage language) => switch (language) {
  AppLanguage.system => null,
  AppLanguage.english => const Locale('en'),
  AppLanguage.dutch => const Locale('nl'),
};

/// Loads the texts of the app and of the widgets it is made of.
const List<LocalizationsDelegate<dynamic>> textDelegates = [
  AppLocalizations.delegate,
  ...GlobalMaterialLocalizations.delegates,
];
