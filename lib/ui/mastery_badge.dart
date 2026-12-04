import 'package:material_ui/material_ui.dart';

import '../mastery.dart';
import 'app_theme.dart';

/// Round game icon of [size]. With a [tier] above none it gets a ring in
/// the tier's colors (bronze, silver, gold or crown).
class MasteryBadge extends StatelessWidget {
  const MasteryBadge({
    super.key,
    required this.icon,
    required this.size,
    this.tier = MasteryTier.none,
  });

  final IconData icon;
  final double size;
  final MasteryTier tier;

  @override
  Widget build(BuildContext context) {
    final ringed = tier != MasteryTier.none;
    return Container(
      width: size,
      height: size,
      padding: ringed ? EdgeInsets.all(size / 16) : null,
      decoration: ringed
          ? BoxDecoration(
              shape: BoxShape.circle,
              gradient: SweepGradient(
                colors: [...tier.colors, tier.colors.first],
              ),
            )
          : null,
      child: Container(
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          gradient: AppColors.accentGradient,
        ),
        alignment: Alignment.center,
        child: Icon(icon, color: AppColors.textOnAccent, size: size / 2),
      ),
    );
  }
}
