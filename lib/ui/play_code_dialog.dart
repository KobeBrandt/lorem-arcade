import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../l10n/l10n.dart';
import '../arcade/arcade_catalog.dart';
import '../arcade/share_code.dart';
import 'app_theme.dart';

/// Shares a level code. Tests pass a fake to avoid the share sheet.
typedef CodeSharer = Future<void> Function(ShareParams params);

/// Opens the system share sheet.
Future<void> shareWithSheet(ShareParams params) async {
  await SharePlus.instance.share(params);
}

/// Shares [code] with its one-line message through [share]. When sharing
/// fails, copies the code instead and says so.
Future<void> shareLevelCode(
  BuildContext context,
  ShareCode code, {
  CodeSharer share = shareWithSheet,
}) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final l10n = context.l10n;
  try {
    await share(
      ShareParams(text: shareMessage(code, l10n), subject: l10n.codeSubject),
    );
  } on Exception {
    await Clipboard.setData(ClipboardData(text: encodeShareCode(code)));
    messenger?.showSnackBar(SnackBar(content: Text(l10n.codeShareFailed)));
  }
}

/// Asks for a level code and checks it. Pops the [ShareCode] when it can
/// be played. A code for a secret game only works once it is found.
class PlayCodeDialog extends StatefulWidget {
  const PlayCodeDialog({super.key, required this.lockedSecrets});

  /// Secret games not found yet, whose codes wait until they are.
  final Set<ArcadeGame> lockedSecrets;

  @override
  State<PlayCodeDialog> createState() => _PlayCodeDialogState();
}

class _PlayCodeDialogState extends State<PlayCodeDialog> {
  final _controller = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _check() {
    try {
      final code = decodeShareCode(_controller.text);
      final blocker = shareCodeBlocker(
        code,
        lockedSecrets: widget.lockedSecrets,
      );
      if (blocker != null) {
        setState(() => _error = blocker(context.l10n));
        return;
      }
      Navigator.of(context).pop(code);
    } on ShareCodeException catch (e) {
      setState(() => _error = e.message(context.l10n));
    }
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text;
    if (text == null || !mounted) return;
    setState(() {
      _controller.text = text.trim();
      _error = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20) + MediaQuery.viewInsetsOf(context),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: GlassCard(
            padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
            child: Material(
              type: MaterialType.transparency,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      context.l10n.playCode,
                      style: AppText.title,
                      textAlign: TextAlign.center,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    context.l10n.playCodeDialogAbout,
                    style: AppText.caption,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 16),
                  _field(),
                  const SizedBox(height: 24),
                  AccentButton(label: context.l10n.play, onPressed: _check),
                  const SizedBox(height: 10),
                  GlassButton(
                    label: context.l10n.cancel,
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _field() => TextField(
    controller: _controller,
    style: AppText.body.copyWith(color: AppColors.text),
    autocorrect: false,
    enableSuggestions: false,
    textCapitalization: TextCapitalization.characters,
    textInputAction: TextInputAction.go,
    onSubmitted: (_) => _check(),
    decoration: InputDecoration(
      labelText: context.l10n.levelCode,
      hintText: 'LA-GLYPH-42-18',
      errorText: _error,
      errorMaxLines: 3,
      border: const OutlineInputBorder(),
      suffixIcon: IconButton(
        icon: const Icon(Icons.content_paste_rounded),
        tooltip: context.l10n.paste,
        onPressed: _paste,
      ),
    ),
  );
}
