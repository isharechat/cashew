import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';
import 'cashew_bottom_sheet.dart';
import 'cashew_buttons.dart';

/// A single structured explanation entry inside [CashewHelpSheet].
class CashewHelpItem {
  const CashewHelpItem({
    required this.title,
    required this.description,
    this.icon,
    this.iconWidget,
  });

  final IconData? icon;

  /// 自绘图标（如 `CashewSyncIcon`），优先于 [icon] 渲染并继承品牌色。
  final Widget? iconWidget;
  final String title;
  final String description;
}

/// Global unified help bottom sheet matching Figma `Comp/Sheet/HelpDrawer`
/// (`43:13551` Light AA / `43:13596` Dark AA).
class CashewHelpSheet extends StatelessWidget {
  const CashewHelpSheet({
    super.key,
    required this.title,
    required this.items,
    this.leadingContent,
    this.trailing,
    this.footer,
    this.confirmLabel = '知道了',
    this.confirmKey,
    this.onClose,
  });

  final String title;
  final List<CashewHelpItem> items;
  final Widget? leadingContent;
  final Widget? trailing;
  final Widget? footer;
  final String confirmLabel;
  final Key? confirmKey;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    final close = onClose ?? () => Navigator.of(context).pop();

    return CashewBottomSheetShell(
      title: title,
      trailing: trailing,
      onClose: close,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * 0.62,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (leadingContent != null) ...[
                      leadingContent!,
                      const SizedBox(height: 12),
                    ],
                    if (items.isNotEmpty)
                      Container(
                        decoration: BoxDecoration(
                          color: colors.surfaceCard,
                          borderRadius: BorderRadius.circular(
                            CashewRadius.card,
                          ),
                          border: Border.all(color: colors.borderHairline),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (var i = 0; i < items.length; i++) ...[
                              if (i > 0)
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                  ),
                                  child: Divider(
                                    height: 1,
                                    thickness: 1,
                                    color: colors.divider,
                                  ),
                                ),
                              _CashewHelpItemRow(item: items[i]),
                            ],
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          footer ??
              CashewPrimaryButton(
                key: confirmKey,
                label: confirmLabel,
                fullWidth: true,
                minHeight: 46,
                onPressed: close,
              ),
        ],
      ),
    );
  }
}

class _CashewHelpItemRow extends StatelessWidget {
  const _CashewHelpItemRow({required this.item});

  final CashewHelpItem item;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (item.iconWidget != null || item.icon != null) ...[
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: colors.brandSoftBg,
                borderRadius: BorderRadius.circular(10),
              ),
              alignment: Alignment.center,
              child:
                  item.iconWidget ??
                  Icon(item.icon, size: 16, color: colors.brandText),
            ),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.title,
                  style: CashewTypography.cjk(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: colors.ink,
                    height: 20 / 14,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  item.description,
                  style: CashewTypography.cjk(
                    fontSize: 12,
                    fontWeight: FontWeight.w400,
                    color: colors.ink2,
                    height: 18 / 12,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Presents the unified [CashewHelpSheet] modal bottom sheet.
Future<void> showCashewHelpSheet({
  required BuildContext context,
  required String title,
  required List<CashewHelpItem> items,
  Widget? leadingContent,
  Widget? trailing,
  Widget? footer,
  String confirmLabel = '知道了',
  Key? confirmKey,
}) {
  return showCashewBottomSheet<void>(
    context: context,
    builder: (sheetContext) => CashewHelpSheet(
      title: title,
      items: items,
      leadingContent: leadingContent,
      trailing: trailing,
      footer: footer,
      confirmLabel: confirmLabel,
      confirmKey: confirmKey,
      onClose: () => Navigator.of(sheetContext).pop(),
    ),
  );
}
