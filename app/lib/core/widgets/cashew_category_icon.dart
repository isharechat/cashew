import 'package:material_ui/material_ui.dart';

import '../domain/category_icon_catalog.dart';
import '../theme/theme.dart';

/// Unified category icon renderer supporting:
/// 1. Custom uploaded image Data URIs (`data:image/(png|jpeg|webp);base64,...`)
///    clipped cleanly to a circle with memory-cached decoding.
/// 2. Built-in semantic icon keys (resolved via [CategoryIconCatalog.iconFor]).
/// 3. Legacy emoji / non-ASCII tokens rendered verbatim.
///
/// Optionally renders the bottom-right `•••` badge indicating subcategories
/// (matching Figma `28 分类管理` & `02 记一笔`).
class CashewCategoryIcon extends StatelessWidget {
  const CashewCategoryIcon({
    super.key,
    required this.icon,
    this.name,
    this.size = 20,
    this.color,
    this.background,
    this.diameter,
    this.border,
    this.showSubIndicator = false,
    this.subIndicatorColor,
    this.subIndicatorBorderColor,
  });

  final String? icon;
  final String? name;
  final double size;
  final Color? color;
  final Color? background;
  final double? diameter;
  final BoxBorder? border;
  final bool showSubIndicator;
  final Color? subIndicatorColor;
  final Color? subIndicatorBorderColor;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    final trimmed = (icon ?? '').trim();
    final box = diameter ?? size * 1.8;
    final customBytes = CategoryIconCatalog.decodeCustomImageIcon(trimmed);
    final isEmoji =
        customBytes == null &&
        trimmed.isNotEmpty &&
        trimmed.runes.any((r) => r > 0x7F);

    Widget content;
    if (customBytes != null) {
      content = ClipOval(
        child: Image.memory(
          customBytes,
          width: box,
          height: box,
          fit: BoxFit.cover,
          gaplessPlayback: true,
          filterQuality: FilterQuality.medium,
          errorBuilder: (_, _, _) => Icon(
            CategoryIconCatalog.iconFor(null, name: name),
            size: size,
            color: color ?? colors.ink2,
          ),
        ),
      );
    } else if (isEmoji) {
      content = Text(
        String.fromCharCodes(trimmed.runes.take(2)),
        style: TextStyle(fontSize: size * 0.92, height: 1.0),
      );
    } else {
      content = Icon(
        CategoryIconCatalog.iconFor(trimmed, name: name),
        size: size,
        color: color ?? colors.brandText,
      );
    }

    final circle = Container(
      width: box,
      height: box,
      decoration: BoxDecoration(
        color: background ?? colors.brandSoftBg,
        shape: BoxShape.circle,
        border: border,
      ),
      alignment: Alignment.center,
      child: content,
    );

    if (!showSubIndicator) return circle;

    final badgeSize = (box * 0.37).clamp(13.0, 16.0);
    return SizedBox(
      width: box,
      height: box,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          circle,
          Positioned(
            right: -1,
            bottom: -1,
            child: Container(
              width: badgeSize,
              height: badgeSize,
              decoration: BoxDecoration(
                color: subIndicatorColor ?? colors.ink3,
                shape: BoxShape.circle,
                border: Border.all(
                  color: subIndicatorBorderColor ?? colors.surfaceCard,
                  width: 1.5,
                ),
              ),
              alignment: Alignment.center,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: List.generate(
                  3,
                  (i) => Container(
                    width: 2,
                    height: 2,
                    margin: EdgeInsets.only(left: i == 0 ? 0 : 1.1),
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
