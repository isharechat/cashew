import 'package:material_ui/material_ui.dart';

import '../../core/domain/category_icon_catalog.dart';

export '../../core/widgets/cashew_category_icon.dart';

/// Figma CoverArt nodes 20:4384, 20:4406 and 20:4519, exported at 3x.
const kCashewCoverPresets = [
  (key: 'cover_electric_blue', name: '静谧夜空'),
  (key: 'cover_ocean_wave', name: '蓝调山峰'),
  (key: 'cover_sunset_glass', name: '落日沙丘'),
];

class CashewCoverArt extends StatelessWidget {
  const CashewCoverArt({
    super.key,
    required this.coverKey,
    this.height = 136,
    this.borderRadius = 18,
    this.child,
  });

  final String coverKey;
  final double height;
  final double borderRadius;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final preset = kCashewCoverPresets.firstWhere(
      (p) => p.key == coverKey,
      orElse: () => kCashewCoverPresets.first,
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: SizedBox(
        height: height,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.asset(
              'assets/covers/${preset.key}.png',
              fit: BoxFit.cover,
              excludeFromSemantics: true,
            ),
            ?child,
          ],
        ),
      ),
    );
  }
}

/// Resolves a category icon token (semantic key, emoji, or arbitrary text) to
/// an icon. Unknown tokens fall back to [fallback].
IconData cashewCategoryIconData(
  String icon, {
  IconData fallback = Icons.category_rounded,
}) {
  final trimmed = icon.trim();
  if (trimmed.isEmpty) return fallback;
  return CategoryIconCatalog.iconFor(trimmed);
}
