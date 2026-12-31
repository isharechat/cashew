import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';
import 'cashew_header_icon_button.dart';

/// Standard bottom-sheet shell matching Figma `BillDetailDrawer` (`10:2105`) &
/// `DatePickerDrawer` (`10:2639`): top radius `28`, `#F4F7FC @98%` / `#141A24 @98%`,
/// soft top elevation shadow, keyboard `viewInsets.bottom` awareness.
class CashewBottomSheetShell extends StatelessWidget {
  const CashewBottomSheetShell({
    super.key,
    required this.title,
    required this.child,
    this.trailing,
    this.onClose,
    this.padding = const EdgeInsets.fromLTRB(16, 12, 16, 20),
    this.headerPadding = EdgeInsets.zero,
    this.titleStyle,
    this.subtitle,
    this.subtitleKey,
    this.showHandle = true,
  });

  final String title;
  final Widget child;
  final Widget? trailing;
  final VoidCallback? onClose;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry headerPadding;
  final TextStyle? titleStyle;
  final String? subtitle;
  final Key? subtitleKey;
  final bool showHandle;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    final viewInsets = MediaQuery.viewInsetsOf(context);
    final safeBottom = MediaQuery.paddingOf(context).bottom;
    final screenHeight = MediaQuery.sizeOf(context).height;
    final topInset = MediaQuery.viewPaddingOf(context).top;
    final maxSheetHeight = (screenHeight - viewInsets.bottom - topInset - 12)
        .clamp(120.0, screenHeight)
        .toDouble();

    return Padding(
      padding: EdgeInsets.only(bottom: viewInsets.bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxSheetHeight),
        child: Container(
          decoration: BoxDecoration(
            color: colors.drawerFill,
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(CashewRadius.sheetTop),
            ),
            boxShadow: [
              BoxShadow(
                color: colors.shadowDrawer,
                offset: const Offset(0, -8),
                blurRadius: 28,
              ),
            ],
          ),
          child: Material(
            type: MaterialType.transparency,
            child: SafeArea(
              top: false,
              minimum: EdgeInsets.only(bottom: safeBottom > 0 ? 0 : 8),
              child: Padding(
                padding: padding,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (showHandle)
                      Center(
                        child: Container(
                          width: 36,
                          height: 4,
                          margin: const EdgeInsets.only(bottom: 12),
                          decoration: BoxDecoration(
                            color: colors.borderSubtle,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                    Padding(
                      padding: headerPadding,
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style:
                                      titleStyle ??
                                      CashewTypography.drawerTitle(
                                        color: colors.ink,
                                      ),
                                ),
                                if (subtitle != null) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    subtitle!,
                                    key: subtitleKey,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: CashewTypography.caption(
                                      color: colors.ink3,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          ?trailing,
                          if (onClose != null) ...[
                            if (trailing != null) const SizedBox(width: 8),
                            CashewHeaderIconButton.close(onTap: onClose),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    Flexible(child: child),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Future<T?> showCashewBottomSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
}) {
  final colors = context.cashewColors;
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    barrierColor: colors.scrim,
    builder: builder,
  );
}
