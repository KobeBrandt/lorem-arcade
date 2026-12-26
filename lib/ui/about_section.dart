import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../app_info.dart';
import 'app_theme.dart';

/// Public privacy policy page. Google Play requires a link to it inside the app.
final Uri privacyPolicyUrl = Uri.parse(
  'https://lorem-arcade.kbrandt.dev/privacy',
);

/// Opens [url] and reports whether it worked.
typedef UrlOpener = Future<bool> Function(Uri url);

/// Version, licences, source code and privacy policy of the app.
class AboutSection extends StatelessWidget {
  const AboutSection({super.key, required this.openUrl});

  final UrlOpener openUrl;

  void _showLicences(BuildContext context) => showLicensePage(
    context: context,
    applicationName: appName,
    applicationVersion: appVersion,
    applicationLegalese: appLegalese,
  );

  @override
  Widget build(BuildContext context) => Column(
    children: [
      _AboutRow(
        icon: Icons.info_outline_rounded,
        title: context.l10n.versionLabel(appVersion),
        subtitle: appLegalese,
      ),
      _AboutRow(
        icon: Icons.description_outlined,
        title: context.l10n.licences,
        subtitle: context.l10n.licencesAbout,
        onTap: () => _showLicences(context),
      ),
      _AboutRow(
        icon: Icons.code_rounded,
        title: context.l10n.sourceCode,
        subtitle: context.l10n.opensInBrowser,
        opensBrowser: true,
        onTap: () => _open(context, sourceUrl),
      ),
      _AboutRow(
        icon: Icons.privacy_tip_outlined,
        title: context.l10n.privacyPolicy,
        subtitle: context.l10n.opensInBrowser,
        opensBrowser: true,
        onTap: () => _open(context, privacyPolicyUrl),
      ),
    ],
  );

  /// Opens [url] in the browser, or shows it when that fails.
  Future<void> _open(BuildContext context, Uri url) async {
    final messenger = ScaffoldMessenger.of(context);
    final l10n = context.l10n;
    var opened = false;
    try {
      opened = await openUrl(url);
    } on Exception {
      opened = false;
    }
    if (opened) return;
    messenger.showSnackBar(SnackBar(content: Text(l10n.browserFailed(url))));
  }
}

class _AboutRow extends StatelessWidget {
  const _AboutRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.opensBrowser = false,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool opensBrowser;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    leading: Icon(icon, color: AppColors.text),
    title: Text(title, style: AppText.title.copyWith(fontSize: 18)),
    subtitle: Text(subtitle, style: AppText.caption),
    trailing: opensBrowser
        ? const Icon(Icons.open_in_new, color: AppColors.text)
        : null,
    onTap: onTap,
    contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
  );
}
