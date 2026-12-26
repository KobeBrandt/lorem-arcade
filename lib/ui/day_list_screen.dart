import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import 'app_theme.dart';
import 'escape_to_go_back.dart';
import 'glass_page.dart';

/// The daily puzzles of a game: today on top, then every earlier day. A
/// day without a solve looks like any other, so nothing seems missed.
class DayListScreen extends StatefulWidget {
  const DayListScreen({
    super.key,
    required this.title,
    required this.today,
    required this.onOpen,
    this.starsOf,
  });

  final String title;
  final DateTime today;

  /// Opens the puzzle of a day; ends when the player is back.
  final Future<void> Function(DateTime day) onOpen;

  /// Stars of a solved day, 0 when not solved. Null when the game keeps
  /// none for its days.
  final int Function(DateTime day)? starsOf;

  /// The oldest day in the list.
  static final DateTime firstDay = DateTime(2024);

  @override
  State<DayListScreen> createState() => _DayListScreenState();
}

class _DayListScreenState extends State<DayListScreen> {
  /// The day [back] days ago. The calendar counts, not 24 hours, for the
  /// days on which the clock changes.
  DateTime _day(int back) {
    final today = widget.today;
    return DateTime(today.year, today.month, today.day - back);
  }

  /// All days from [DayListScreen.firstDay] to today.
  late final int _count =
      _day(0).difference(DayListScreen.firstDay).inHours ~/
          Duration.hoursPerDay +
      1;

  Future<void> _open(DateTime day) async {
    await widget.onOpen(day);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.bgDeep,
    body: Stack(
      children: [
        const GlowBackground(),
        EscapeToGoBack(
          child: SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) =>
                  _list(pagePadding(constraints.maxWidth)),
            ),
          ),
        ),
      ],
    ),
  );

  Widget _list(EdgeInsets padding) => ListView.builder(
    padding: padding,
    itemCount: _count + 1,
    itemBuilder: (context, index) =>
        index == 0 ? GlassHeader(title: widget.title) : _row(index - 1),
  );

  Widget _row(int back) {
    final day = _day(back);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: _DayTile(
        title: back == 0 ? context.l10n.today : context.l10n.weekday(day),
        date: context.l10n.dayName(day),
        stars: widget.starsOf?.call(day) ?? 0,
        onTap: () => _open(day),
      ),
    );
  }
}

class _DayTile extends StatelessWidget {
  const _DayTile({
    required this.title,
    required this.date,
    required this.stars,
    required this.onTap,
  });

  final String title;
  final String date;
  final int stars;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: AppColors.glassFill,
    borderRadius: BorderRadius.circular(AppRadii.card),
    clipBehavior: Clip.antiAlias,
    child: ListTile(
      title: Text(title, style: AppText.title.copyWith(fontSize: 18)),
      subtitle: Text(date, style: AppText.caption),
      trailing: stars > 0
          ? StarRow(filled: stars, size: 20)
          : const Icon(Icons.chevron_right_rounded, color: AppColors.textMuted),
      onTap: onTap,
    ),
  );
}
