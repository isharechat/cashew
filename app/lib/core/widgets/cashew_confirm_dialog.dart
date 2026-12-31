import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';

/// Semantic tone for [CashewConfirmDialog].
enum CashewConfirmTone { destructive, warning, primary }

/// Global unified secondary confirmation dialog matching Figma
/// `Comp/Dialog/Confirm` (`43:13610` Light AA / `43:13623` Dark AA).
class CashewConfirmDialog extends StatelessWidget {
  const CashewConfirmDialog({
    super.key,
    required this.title,
    this.message,
    this.warningBanner,
    this.body,
    this.cancelLabel = '取消',
    this.confirmLabel = '确定',
    this.tone = CashewConfirmTone.destructive,
    this.icon,
    this.confirmEnabled = true,
    this.cancelKey,
    this.confirmKey,
    this.onCancel,
    this.onConfirm,
  });

  final String title;
  final String? message;
  final String? warningBanner;
  final Widget? body;
  final String cancelLabel;
  final String confirmLabel;
  final CashewConfirmTone tone;
  final IconData? icon;
  final bool confirmEnabled;
  final Key? cancelKey;
  final Key? confirmKey;
  final VoidCallback? onCancel;
  final VoidCallback? onConfirm;

  IconData get _effectiveIcon =>
      icon ??
      switch (tone) {
        CashewConfirmTone.destructive => Icons.delete_outline_rounded,
        CashewConfirmTone.warning => Icons.warning_amber_rounded,
        CashewConfirmTone.primary => Icons.help_outline_rounded,
      };

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cancel = onCancel ?? () => Navigator.of(context).pop(false);
    final confirm = onConfirm ?? () => Navigator.of(context).pop(true);

    final (badgeBg, badgeIconColor) = switch (tone) {
      CashewConfirmTone.destructive => (colors.expenseSoftBg, colors.expense),
      CashewConfirmTone.warning => (colors.pendingSoftBg, colors.pending),
      CashewConfirmTone.primary => (colors.brandSoftBg, colors.brandText),
    };

    final (confirmBg, confirmGradient, confirmFg) = switch (tone) {
      CashewConfirmTone.destructive => (
        isDark ? const Color(0xFFDC2626) : colors.expense,
        null,
        Colors.white,
      ),
      CashewConfirmTone.warning => (
        isDark ? colors.pending : colors.pending,
        null,
        isDark ? const Color(0xFF0F172A) : Colors.white,
      ),
      CashewConfirmTone.primary => (null, colors.primaryGradient, Colors.white),
    };

    final leftAlignContent =
        body != null || (message != null && message!.contains('\n'));

    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 334),
        child: Container(
          decoration: BoxDecoration(
            color: colors.surfaceCard,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: colors.borderHairline, width: 1),
            boxShadow: [
              BoxShadow(
                color: isDark
                    ? const Color(0x6B000000)
                    : const Color(0x240F1C38),
                offset: const Offset(0, 12),
                blurRadius: 32,
              ),
            ],
          ),
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: badgeBg,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Icon(_effectiveIcon, size: 22, color: badgeIconColor),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                title,
                textAlign: TextAlign.center,
                style: CashewTypography.navTitle(color: colors.ink),
              ),
              if (warningBanner != null || message != null || body != null) ...[
                const SizedBox(height: 8),
                Flexible(
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: leftAlignContent
                          ? CrossAxisAlignment.stretch
                          : CrossAxisAlignment.center,
                      children: [
                        if (warningBanner != null) ...[
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: colors.pendingSoftBg,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              warningBanner!,
                              style: CashewTypography.captionMedium(
                                color: colors.pending,
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                        ],
                        if (message != null)
                          Text(
                            message!,
                            textAlign: leftAlignContent
                                ? TextAlign.start
                                : TextAlign.center,
                            style: CashewTypography.cjk(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w400,
                              color: colors.ink2,
                              height: 20 / 13.5,
                            ),
                          ),
                        if (body != null) ...[
                          if (message != null) const SizedBox(height: 12),
                          body!,
                        ],
                      ],
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: Material(
                      color: colors.surfaceMuted,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(CashewRadius.pill),
                        side: BorderSide(
                          color: colors.borderHairline,
                          width: 1,
                        ),
                      ),
                      child: InkWell(
                        key: cancelKey,
                        onTap: cancel,
                        borderRadius: BorderRadius.circular(CashewRadius.pill),
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 44),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            cancelLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: CashewTypography.cjk(
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                              color: colors.ink,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Opacity(
                      opacity: confirmEnabled ? 1.0 : 0.45,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: confirmBg,
                          gradient: confirmGradient,
                          borderRadius: BorderRadius.circular(
                            CashewRadius.pill,
                          ),
                        ),
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            key: confirmKey,
                            onTap: confirmEnabled ? confirm : null,
                            borderRadius: BorderRadius.circular(
                              CashewRadius.pill,
                            ),
                            child: Container(
                              constraints: const BoxConstraints(minHeight: 44),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 10,
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                confirmLabel,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: CashewTypography.cjk(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: confirmFg,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Presents the unified [CashewConfirmDialog] and returns `true` when confirmed.
Future<bool> showCashewConfirmDialog({
  required BuildContext context,
  required String title,
  String? message,
  String? warningBanner,
  Widget? body,
  String cancelLabel = '取消',
  String confirmLabel = '确定',
  CashewConfirmTone tone = CashewConfirmTone.destructive,
  IconData? icon,
  bool confirmEnabled = true,
  Key? dialogKey,
  Key? cancelKey,
  Key? confirmKey,
}) async {
  final result = await showDialog<bool>(
    context: context,
    barrierColor: context.cashewColors.scrim,
    builder: (ctx) => CashewConfirmDialog(
      key: dialogKey,
      title: title,
      message: message,
      warningBanner: warningBanner,
      body: body,
      cancelLabel: cancelLabel,
      confirmLabel: confirmLabel,
      tone: tone,
      icon: icon,
      confirmEnabled: confirmEnabled,
      cancelKey: cancelKey,
      confirmKey: confirmKey,
      onCancel: () => Navigator.of(ctx).pop(false),
      onConfirm: () => Navigator.of(ctx).pop(true),
    ),
  );
  return result == true;
}
