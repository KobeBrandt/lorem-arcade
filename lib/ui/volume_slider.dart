import 'package:material_ui/material_ui.dart';

import 'app_theme.dart';

/// A volume from 0 to 1 in 5% steps, greyed out without [onChanged].
class VolumeSlider extends StatelessWidget {
  const VolumeSlider({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
  });

  /// What screen readers call it.
  final String label;
  final double value;
  final ValueChanged<double>? onChanged;

  static const int _steps = 20;
  static const double _percent = 100;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 8, 8, 4),
    child: Row(
      children: [
        const ExcludeSemantics(
          child: Icon(Icons.volume_down_rounded, color: AppColors.text),
        ),
        Expanded(
          // Merged, or the slider is an item of its own without a name.
          child: MergeSemantics(
            child: Semantics(
              label: label,
              child: Slider(
                value: value,
                divisions: _steps,
                onChanged: onChanged,
                semanticFormatterCallback: (value) =>
                    '${(value * _percent).round()}%',
                activeColor: AppColors.accentMint,
                inactiveColor: AppColors.glassStrong,
              ),
            ),
          ),
        ),
      ],
    ),
  );
}
