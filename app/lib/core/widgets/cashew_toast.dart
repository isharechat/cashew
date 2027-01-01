import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';

/// 应用内自定义轻提示的语义色调。
enum CashewToastTone { info, success, error }

OverlayEntry? _activeToastEntry;

/// 展示应用自定义风格的悬浮轻提示（复用设计系统色板/圆角/字阶），
/// 替代系统 Material `SnackBar`，保证所有提示与 App 视觉一致。
void showCashewToast(
  BuildContext context,
  String message, {
  CashewToastTone tone = CashewToastTone.info,
  Duration duration = const Duration(milliseconds: 2400),
}) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  final previous = _activeToastEntry;
  _activeToastEntry = null;
  previous?.remove();

  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => _CashewToastView(
      message: message,
      tone: tone,
      duration: duration,
      onDismissed: () {
        if (_activeToastEntry == entry) _activeToastEntry = null;
        if (entry.mounted) entry.remove();
      },
    ),
  );
  _activeToastEntry = entry;
  overlay.insert(entry);
}

class _CashewToastView extends StatefulWidget {
  const _CashewToastView({
    required this.message,
    required this.tone,
    required this.duration,
    required this.onDismissed,
  });

  final String message;
  final CashewToastTone tone;
  final Duration duration;
  final VoidCallback onDismissed;

  @override
  State<_CashewToastView> createState() => _CashewToastViewState();
}

class _CashewToastViewState extends State<_CashewToastView>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _fade;
  late final Animation<Offset> _slide;
  Timer? _timer;
  bool _dismissing = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 180),
      reverseDuration: const Duration(milliseconds: 140),
    );
    _fade = CurvedAnimation(parent: _controller, curve: Curves.easeOut);
    _slide = Tween<Offset>(
      begin: const Offset(0, 0.35),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic));
    _controller.forward();
    _timer = Timer(widget.duration, _dismiss);
  }

  void _dismiss() {
    if (_dismissing) return;
    _dismissing = true;
    _timer?.cancel();
    if (!mounted) return;
    _controller.reverse().whenComplete(() {
      if (mounted) widget.onDismissed();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    final (icon, iconColor, badgeBg) = switch (widget.tone) {
      CashewToastTone.success => (
        Icons.check_circle_rounded,
        colors.income,
        colors.incomeSoftBg,
      ),
      CashewToastTone.error => (
        Icons.error_outline_rounded,
        colors.expense,
        colors.expenseSoftBg,
      ),
      CashewToastTone.info => (
        Icons.info_outline_rounded,
        colors.brandText,
        colors.brandSoftBg,
      ),
    };
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return Positioned(
      left: CashewSpacing.s4,
      right: CashewSpacing.s4,
      bottom: bottomInset + CashewSpacing.dockClearance,
      child: IgnorePointer(
        child: FadeTransition(
          opacity: _fade,
          child: SlideTransition(
            position: _slide,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 360),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: CashewSpacing.s3,
                    vertical: CashewSpacing.cardGap,
                  ),
                  decoration: BoxDecoration(
                    color: colors.surfaceCard,
                    borderRadius: BorderRadius.circular(CashewRadius.subBubble),
                    border: Border.all(color: colors.borderHairline),
                    boxShadow: [
                      BoxShadow(
                        color: colors.shadowAmbient,
                        offset: const Offset(0, 8),
                        blurRadius: 24,
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: badgeBg,
                          shape: BoxShape.circle,
                        ),
                        alignment: Alignment.center,
                        child: Icon(icon, size: 17, color: iconColor),
                      ),
                      const SizedBox(width: CashewSpacing.s2),
                      Flexible(
                        child: Text(
                          widget.message,
                          style: CashewTypography.body(color: colors.ink),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
