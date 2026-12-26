import 'dart:async';
import 'dart:convert';

import 'package:file_selector/file_selector.dart' show openFile;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../arcade/arcade_level_game.dart' show plural;
import '../backup.dart';
import '../settings.dart';
import 'app_theme.dart';
import 'confirm_dialog.dart';

/// Shares a backup. Tests pass a fake to avoid the share sheet.
typedef BackupSharer = Future<void> Function(ShareParams params);

Future<void> _shareWithSheet(ShareParams params) async {
  await SharePlus.instance.share(params);
}

/// Name of the shared backup file.
String backupFileName(DateTime now) {
  return 'lorem-arcade-backup-${now.year}${_two(now.month)}${_two(now.day)}'
      '.json';
}

/// Text shown before restoring [backup] over progress with [starsNow]
/// level stars.
String backupSummary(Backup backup, {required int starsNow}) {
  final when = backup.createdAt.toLocal();
  final date = '${when.year}-${_two(when.month)}-${_two(when.day)}';
  final stars = backup.levelStars;
  final lost = starsNow - stars;
  return [
    'Backup from $date: ${plural(stars, 'level star')}.',
    'Now on this device: ${plural(starsNow, 'level star')}.',
    if (lost > 0) 'Careful: you will lose ${plural(lost, 'star')}.',
    'This replaces your current progress and settings.',
  ].join('\n');
}

/// Lets the player choose a file and returns its text, or null when none
/// was chosen. Throws a [BackupException] when it can not be read.
typedef BackupPicker = Future<String?> Function();

Future<String?> _pickBackupFile() async {
  // No type filter: some phones do not know the type of a .json file.
  final file = await openFile();
  if (file == null) return null;
  if (await file.length() > backupMaxBytes) {
    throw const BackupException('This file is too large for a backup.');
  }
  return file.readAsString();
}

String _two(int n) => n.toString().padLeft(2, '0');

/// Settings rows to share, copy and restore a backup of all progress.
class BackupSection extends StatelessWidget {
  const BackupSection({
    super.key,
    required this.settings,
    this.share = _shareWithSheet,
    this.pickFile = _pickBackupFile,
  });

  final Settings settings;
  final BackupSharer share;
  final BackupPicker pickFile;

  Future<void> _share(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final now = DateTime.now();
    final json = exportBackupJson(settings.prefs, now: now);
    try {
      await share(
        ShareParams(
          files: [
            XFile.fromData(
              utf8.encode(json),
              mimeType: 'application/json',
              name: backupFileName(now),
            ),
          ],
          fileNameOverrides: [backupFileName(now)],
          subject: 'Lorem Arcade backup',
        ),
      );
    } on Exception {
      messenger.showSnackBar(
        const SnackBar(content: Text('Could not share. Try Copy code.')),
      );
    }
  }

  Future<void> _copy(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final code = exportBackupCode(settings.prefs);
    await Clipboard.setData(ClipboardData(text: code));
    messenger.showSnackBar(
      const SnackBar(content: Text('Backup code copied.')),
    );
  }

  Future<void> _restore(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final backup = await showDialog<Backup>(
      context: context,
      barrierColor: AppColors.bgDeep.withValues(alpha: 0.6),
      builder: (_) => RestoreBackupDialog(pickFile: pickFile),
    );
    if (backup == null || !context.mounted) return;
    final confirmed = await showConfirmDialog(
      context,
      title: 'Replace progress?',
      message: backupSummary(
        backup,
        starsNow: levelStarsIn(snapshotPrefs(settings.prefs)),
      ),
      confirmLabel: 'Replace',
    );
    if (!confirmed) return;
    if (!context.mounted) return;
    final error = await _restoreBehindProgress(context, backup);
    settings.reload();
    if (error != null) {
      messenger.showSnackBar(SnackBar(content: Text(error)));
      return;
    }
    messenger.showSnackBar(const SnackBar(content: Text('Backup restored.')));
  }

  /// Restores [backup] while a card that cannot be closed covers the app,
  /// so nothing else writes progress meanwhile. Returns the message of an
  /// error, or null when it worked.
  Future<String?> _restoreBehindProgress(
    BuildContext context,
    Backup backup,
  ) async {
    final navigator = Navigator.of(context, rootNavigator: true);
    final progress = DialogRoute<void>(
      context: context,
      barrierDismissible: false,
      barrierColor: AppColors.bgDeep.withValues(alpha: 0.6),
      builder: (_) => PopScope(
        canPop: false,
        child: Center(
          child: Semantics(
            label: 'Restoring',
            child: const CircularProgressIndicator(color: AppColors.accentMint),
          ),
        ),
      ),
    );
    unawaited(navigator.push(progress));
    try {
      await restoreBackup(settings.prefs, backup);
      return null;
    } on BackupException catch (e) {
      return e.message;
    } finally {
      navigator.removeRoute(progress);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _row(
          icon: Icons.ios_share,
          title: 'Share backup',
          subtitle: 'Save a backup file of your progress.',
          onTap: () => _share(context),
        ),
        _row(
          icon: Icons.copy,
          title: 'Copy code',
          subtitle: 'Copy a backup code to paste somewhere safe.',
          onTap: () => _copy(context),
        ),
        _row(
          icon: Icons.restore,
          title: 'Restore backup',
          subtitle: 'Choose a backup file or paste a code.',
          onTap: () => _restore(context),
        ),
      ],
    );
  }

  Widget _row({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Semantics(
      button: true,
      label: '$title. $subtitle',
      onTap: onTap,
      excludeSemantics: true,
      child: ListTile(
        leading: Icon(icon, color: AppColors.text),
        title: Text(title, style: AppText.title.copyWith(fontSize: 18)),
        subtitle: Text(subtitle, style: AppText.caption),
        onTap: onTap,
        contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
      ),
    );
  }
}

/// Asks for a backup code and checks it. Pops the [Backup] when valid.
class RestoreBackupDialog extends StatefulWidget {
  const RestoreBackupDialog({super.key, this.pickFile = _pickBackupFile});

  final BackupPicker pickFile;

  @override
  State<RestoreBackupDialog> createState() => _RestoreBackupDialogState();
}

class _RestoreBackupDialogState extends State<RestoreBackupDialog> {
  final _controller = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _check(String text) {
    try {
      Navigator.of(context).pop(parseBackup(text));
    } on BackupException catch (e) {
      setState(() => _error = e.message);
    }
  }

  Future<void> _chooseFile() async {
    try {
      final text = await widget.pickFile();
      if (text != null && mounted) _check(text);
    } on BackupException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } on Object {
      // No file picker, no access, or a file that is not text.
      if (mounted) setState(() => _error = 'This file can not be read.');
    }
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
                      'Restore backup',
                      style: AppText.title,
                      textAlign: TextAlign.center,
                    ),
                  ),
                  const SizedBox(height: 16),
                  GlassButton(label: 'Choose file', onPressed: _chooseFile),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _controller,
                    minLines: 3,
                    maxLines: 6,
                    style: AppText.body,
                    decoration: InputDecoration(
                      labelText: 'Backup code',
                      hintText: 'Or paste your backup code here.',
                      errorText: _error,
                      errorMaxLines: 3,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 24),
                  AccentButton(
                    label: 'Continue',
                    onPressed: () => _check(_controller.text),
                  ),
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
}
