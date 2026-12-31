import 'package:flutter/semantics.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';

/// A single trailing action button revealed when left-swiping a
/// [CashewSwipeActionRow].
class CashewSwipeAction {
  const CashewSwipeAction({
    this.key,
    required this.icon,
    required this.label,
    required this.backgroundColor,
    this.foregroundColor = Colors.white,
    required this.onTap,
  });

  final Key? key;
  final IconData icon;
  final String label;
  final Color backgroundColor;
  final Color foregroundColor;
  final VoidCallback? onTap;
}

/// Reusable left-swipe action row used in bound accounts, home bill list, and
/// account overview list.
///
/// - Only mounts the trailing action buttons while slid open (`_offset > 0`).
/// - Wraps the shifted foreground in `AbsorbPointer` + tap-to-close so tapping
///   an open row smoothly collapses it instead of triggering navigation.
/// - Places `GestureDetector` inside `Transform.translate` so revealed action
///   buttons receive hit-tests cleanly.
class CashewSwipeActionRow extends StatefulWidget {
  const CashewSwipeActionRow({
    super.key,
    required this.actions,
    required this.isOpen,
    required this.onOpenChanged,
    required this.child,
    this.actionWidth = 68,
    this.enabled = true,
    this.foregroundColor,
  });

  final List<CashewSwipeAction> actions;
  final bool isOpen;
  final ValueChanged<bool> onOpenChanged;
  final Widget child;
  final double actionWidth;
  final bool enabled;
  final Color? foregroundColor;

  @override
  State<CashewSwipeActionRow> createState() => _CashewSwipeActionRowState();
}

class _CashewSwipeActionRowState extends State<CashewSwipeActionRow>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 180),
  );

  double get _totalWidth => widget.actions.length * widget.actionWidth;
  bool get _swipeEnabled => widget.enabled && widget.actions.isNotEmpty;

  @override
  void initState() {
    super.initState();
    if (widget.isOpen && _swipeEnabled) {
      _controller.value = 1;
    }
  }

  @override
  void didUpdateWidget(covariant CashewSwipeActionRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if ((!widget.isOpen || !_swipeEnabled) && _controller.value > 0) {
      _animateTo(0);
    } else if (widget.isOpen && !oldWidget.isOpen && _swipeEnabled) {
      _animateTo(1);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _animateTo(double target) {
    _controller.animateTo(target, curve: Curves.easeOutCubic);
  }

  void _handleDragUpdate(DragUpdateDetails details) {
    if (!_swipeEnabled) return;
    final total = _totalWidth;
    if (total <= 0) return;
    final current = _controller.value * total;
    final next = (current - details.delta.dx).clamp(0.0, total);
    if (next == current) return;
    _controller.stop();
    _controller.value = next / total;
  }

  void _handleDragEnd(DragEndDetails details) {
    if (!_swipeEnabled) return;
    final total = _totalWidth;
    if (total <= 0) return;
    final current = _controller.value * total;
    final vx = details.primaryVelocity ?? 0;
    final shouldOpen = vx < -260
        ? true
        : vx > 260
        ? false
        : current >= total * 0.4;
    _animateTo(shouldOpen ? 1 : 0);
    if (shouldOpen != widget.isOpen) {
      widget.onOpenChanged(shouldOpen);
    }
  }

  void _close() {
    if (_controller.value > 0) {
      _animateTo(0);
    }
    if (widget.isOpen) {
      widget.onOpenChanged(false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.actions.isEmpty) {
      return widget.child;
    }

    final colors = context.cashewColors;
    final totalWidth = _totalWidth;

    return Semantics(
      customSemanticsActions: {
        for (final action in widget.actions)
          if (action.onTap != null)
            CustomSemanticsAction(label: action.label): action.onTap!,
      },
      child: AnimatedBuilder(
        animation: _controller,
        child: widget.child,
        builder: (context, child) {
          final offset = _controller.value * totalWidth;
          final fgBg = offset > 0
              ? (widget.foregroundColor ?? colors.surfaceCard)
              : Colors.transparent;
          return Stack(
            children: [
              if (offset > 0)
                Positioned.fill(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (final action in widget.actions)
                          SizedBox(
                            width: widget.actionWidth,
                            height: double.infinity,
                            child: Material(
                              color: action.backgroundColor,
                              child: InkWell(
                                key: action.key,
                                onTap: action.onTap == null
                                    ? null
                                    : () {
                                        _close();
                                        action.onTap!();
                                      },
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      action.icon,
                                      size: 20,
                                      color: action.foregroundColor,
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      action.label,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: CashewTypography.captionMedium(
                                        color: action.foregroundColor,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              Transform.translate(
                offset: Offset(-offset, 0),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: offset > 0 ? _close : null,
                  onHorizontalDragUpdate:
                      _swipeEnabled ? _handleDragUpdate : null,
                  onHorizontalDragEnd: _swipeEnabled ? _handleDragEnd : null,
                  child: ColoredBox(
                    color: fgBg,
                    child: AbsorbPointer(
                      absorbing: offset > 0,
                      child: child,
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
