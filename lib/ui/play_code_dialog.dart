import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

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
  try {
    await share(
      ShareParams(text: shareMessage(code), subject: 'Lorem Arcade level'),
    );
  } on Exception {
    await Clipboard.setData(ClipboardData(text: encodeShareCode(code)));
    messenger?.showSnackBar(
      const SnackBar(content: Text('Could not share. The code is copied.')),
    );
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
        setState(() => _error = blocker);
        return;
      }
      Navigator.of(context).pop(code);
    } on ShareCodeException catch (e) {
      setState(() => _error = e.message);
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
                    child: const Text(
                      'Play a code',
                      style: AppText.title,
                      textAlign: TextAlign.center,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Play a level or run a friend shared. It does not '
                    'change your level progress.',
                    style: AppText.caption,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 16),
                  _field(),
                  const SizedBox(height: 24),
                  AccentButton(label: 'Play', onPressed: _check),
                  const SizedBox(height: 10),
                  GlassButton(
                    label: 'Cancel',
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
      labelText: 'Level code',
      hintText: 'LA-GLYPH-42-18',
      errorText: _error,
      errorMaxLines: 3,
      border: const OutlineInputBorder(),
      suffixIcon: IconButton(
        icon: const Icon(Icons.content_paste_rounded),
        tooltip: 'Paste',
        onPressed: _paste,
      ),
    ),
  );
}
