import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/sync/sync.dart';
import '../../core/theme/theme.dart';
import '../auth/cashew_app_controller.dart';

enum _PullPhase { idle, pulling, armed, loading, success, failure }

/// Shared pull-to-refresh wrapper for pages.
///
/// Pulling down slides the entire page content downward and reveals a custom
/// loading indicator. The user must pull at least [triggerRatio] of the
/// viewport before releasing to trigger a full bidirectional sync. Success or
/// failure is shown inside the indicator itself; once it finishes the page
/// slides back to its normal resting position.
class CashewPullToRefresh extends StatefulWidget {
  const CashewPullToRefresh({
    super.key,
    required this.controller,
    required this.child,
    this.onRefresh,
    this.triggerRatio = 0.4,
  });

  final CashewAppController controller;
  final Widget child;

  /// Optional custom refresh action returning the sync result shown in the
  /// indicator. When omitted the widget runs [CashewAppController.syncNow].
  final Future<SyncResult?> Function()? onRefresh;

  /// Fraction of the scroll viewport that must be pulled before releasing
  /// triggers refresh. Defaults to 40%, deliberately higher than Flutter's
  /// built-in RefreshIndicator so accidental short pulls do not sync.
  final double triggerRatio;

  @override
  State<CashewPullToRefresh> createState() => _CashewPullToRefreshState();
}

class _CashewPullToRefreshState extends State<CashewPullToRefresh>
    with TickerProviderStateMixin {
  static const double _minTriggerDistance = 140;
  static const double _maxPageSlide = 96;
  static const Duration _successHold = Duration(milliseconds: 1100);
  static const Duration _failureHold = Duration(milliseconds: 1800);

  late final AnimationController _settle;
  late final AnimationController _spin;
  double _settleFrom = 0;
  double _settleTarget = 0;
  double _progress = 0;
  double _dragDistance = 0;
  double _triggerDistance = 0;
  bool _dragging = false;
  _PullPhase _phase = _PullPhase.idle;
  String? _resultMessage;
  Timer? _resultTimer;

  bool get _showResult =>
      _phase == _PullPhase.success || _phase == _PullPhase.failure;

  @override
  void initState() {
    super.initState();
    _settle =
        AnimationController(
            vsync: this,
            duration: const Duration(milliseconds: 220),
          )
          ..addListener(_onSettleTick)
          ..addStatusListener(_onSettleStatus);
    _spin = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
  }

  void _onSettleTick() {
    if (!mounted || _dragging) return;
    final curved = Curves.easeOutCubic.transform(_settle.value);
    setState(() {
      _progress = _settleFrom + (_settleTarget - _settleFrom) * curved;
    });
  }

  void _onSettleStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed || _dragging) return;
    if (_settleTarget <= 0.001 &&
        _phase != _PullPhase.loading &&
        _phase != _PullPhase.idle) {
      setState(() {
        _phase = _PullPhase.idle;
        _resultMessage = null;
      });
    }
  }

  void _animateProgressTo(double target) {
    _settleFrom = _progress;
    _settleTarget = target;
    _settle.forward(from: 0);
  }

  @override
  void dispose() {
    _resultTimer?.cancel();
    _settle.dispose();
    _spin.dispose();
    super.dispose();
  }

  bool _handleScrollNotification(ScrollNotification notification) {
    if (notification.depth != 0) return false;
    final metrics = notification.metrics;
    if (metrics.axisDirection != AxisDirection.down) return false;
    if (_phase == _PullPhase.loading ||
        _phase == _PullPhase.success ||
        _phase == _PullPhase.failure) {
      return false;
    }

    if (notification is ScrollStartNotification) {
      if (!_dragging &&
          notification.dragDetails != null &&
          metrics.extentBefore == 0.0) {
        _resultTimer?.cancel();
        _settle.stop();
        setState(() {
          _dragging = true;
          _phase = _PullPhase.pulling;
          _dragDistance = 0;
          _progress = 0;
          _resultMessage = null;
          _triggerDistance = math.max(
            _minTriggerDistance,
            metrics.viewportDimension * widget.triggerRatio,
          );
        });
      }
      return false;
    }
    if (_dragging && notification is ScrollUpdateNotification) {
      if (notification.dragDetails != null &&
          notification.scrollDelta != null) {
        _dragDistance = math.max(
          0.0,
          _dragDistance - notification.scrollDelta!,
        );
        _applyDragProgress();
      }
      return false;
    }
    if (_dragging && notification is OverscrollNotification) {
      _dragDistance = math.max(0.0, _dragDistance - notification.overscroll);
      _applyDragProgress();
      return false;
    }
    if (notification is ScrollEndNotification && _dragging) {
      _dragging = false;
      if (_phase == _PullPhase.armed) {
        _startRefresh();
      } else {
        _animateProgressTo(0);
      }
      return false;
    }
    return false;
  }

  void _applyDragProgress() {
    final next = _triggerDistance <= 0
        ? 0.0
        : (_dragDistance / _triggerDistance).clamp(0.0, 1.0);
    final armedNow = next >= 1.0;
    if (armedNow && _phase != _PullPhase.armed) {
      HapticFeedback.selectionClick();
    }
    setState(() {
      _progress = next;
      _phase = armedNow ? _PullPhase.armed : _PullPhase.pulling;
    });
  }

  Future<void> _startRefresh() async {
    if (_phase == _PullPhase.loading) return;
    setState(() {
      _phase = _PullPhase.loading;
      _progress = 1;
      _dragDistance = 0;
      _resultMessage = null;
    });
    _spin.repeat();

    SyncResult? result;
    try {
      result = await (widget.onRefresh != null
          ? widget.onRefresh!()
          : widget.controller.syncNow());
    } catch (e) {
      result = SyncResult(
        succeeded: false,
        phase: SyncPhase.error,
        errorMessage: '$e',
      );
    }
    if (!mounted) return;
    _spin.stop();
    _spin.value = 0;
    final succeeded = result?.succeeded ?? true;
    final message = _resultLabel(result, succeeded);
    setState(() {
      _phase = succeeded ? _PullPhase.success : _PullPhase.failure;
      _resultMessage = message;
    });
    _resultTimer?.cancel();
    _resultTimer = Timer(succeeded ? _successHold : _failureHold, () {
      if (!mounted) return;
      _animateProgressTo(0);
    });
  }

  String _resultLabel(SyncResult? result, bool succeeded) {
    if (succeeded) return '同步完成';
    if (result?.phase == SyncPhase.authRequired) return '登录已失效';
    return '同步失败';
  }

  @override
  Widget build(BuildContext context) {
    final showIndicator =
        _dragging || _phase != _PullPhase.idle || _progress > 0.001;
    final slideCurve = Curves.easeOutCubic.transform(_progress.clamp(0.0, 1.0));
    final pageSlide = _maxPageSlide * slideCurve;
    final indicatorTop = math.max(0.0, (pageSlide - 66) / 2);
    final opacity = _showResult ? 1.0 : (_progress * 1.4).clamp(0.0, 1.0);

    return NotificationListener<ScrollNotification>(
      onNotification: _handleScrollNotification,
      child: Stack(
        fit: StackFit.passthrough,
        clipBehavior: Clip.none,
        children: [
          if (showIndicator)
            Positioned(
              top: indicatorTop,
              left: 0,
              right: 0,
              child: IgnorePointer(
                child: Opacity(
                  opacity: opacity,
                  child: _buildIndicator(context),
                ),
              ),
            ),
          Transform.translate(
            key: const Key('pull_refresh_content'),
            offset: Offset(0, pageSlide),
            child: widget.child,
          ),
        ],
      ),
    );
  }

  Widget _buildIndicator(BuildContext context) {
    final colors = context.cashewColors;
    final isSuccess = _phase == _PullPhase.success;
    final isFailure = _phase == _PullPhase.failure;
    final isLoading = _phase == _PullPhase.loading;
    final isArmed = _phase == _PullPhase.armed;
    final accent = isSuccess
        ? colors.income
        : isFailure
        ? colors.expense
        : colors.brandText;
    final label = switch (_phase) {
      _PullPhase.success => _resultMessage ?? '同步完成',
      _PullPhase.failure => _resultMessage ?? '同步失败',
      _PullPhase.loading => '正在同步…',
      _PullPhase.armed => '松开同步',
      _PullPhase.pulling => '下拉同步',
      _PullPhase.idle => '',
    };
    final icon = isSuccess
        ? Icons.check_rounded
        : isFailure
        ? Icons.close_rounded
        : Icons.arrow_downward_rounded;
    final labelColor = isSuccess
        ? colors.income
        : isFailure
        ? colors.expense
        : colors.ink2;

    return Center(
      child: Semantics(
        liveRegion: true,
        label: label,
        child: Column(
          key: const Key('pull_refresh_indicator'),
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOutCubic,
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: _showResult ? accent : colors.surfaceCard,
                shape: BoxShape.circle,
                border: Border.all(
                  color: _showResult
                      ? accent
                      : isArmed
                      ? colors.brandText.withValues(alpha: 0.45)
                      : colors.borderHairline,
                ),
                boxShadow: [
                  BoxShadow(
                    color: _showResult
                        ? accent.withValues(alpha: 0.28)
                        : colors.shadowAmbient,
                    offset: const Offset(0, 4),
                    blurRadius: 12,
                  ),
                ],
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  if (!_showResult)
                    Positioned.fill(
                      child: Padding(
                        padding: const EdgeInsets.all(3.5),
                        child: RotationTransition(
                          turns: _spin,
                          child: CustomPaint(
                            painter: _SyncRingPainter(
                              progress: _progress,
                              color: accent,
                              trackColor: colors.divider,
                              busy: isLoading,
                            ),
                          ),
                        ),
                      ),
                    ),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 200),
                    transitionBuilder: (child, animation) => ScaleTransition(
                      scale: CurvedAnimation(
                        parent: animation,
                        curve: Curves.easeOutBack,
                      ),
                      child: FadeTransition(opacity: animation, child: child),
                    ),
                    child: isLoading
                        ? _LoadingDots(
                            key: const ValueKey('pull_icon_loading'),
                            animation: _spin,
                            color: accent,
                          )
                        : AnimatedRotation(
                            key: ValueKey('pull_icon_$_phase'),
                            turns: isArmed ? 0.5 : 0,
                            duration: const Duration(milliseconds: 180),
                            child: Icon(
                              icon,
                              size: 17,
                              color: _showResult ? Colors.white : accent,
                            ),
                          ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            SizedBox(
              key: const Key('pull_refresh_status'),
              height: 18,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 160),
                child: Text(
                  label,
                  key: ValueKey(_phase),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: CashewTypography.captionMedium(color: labelColor),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LoadingDots extends StatelessWidget {
  const _LoadingDots({super.key, required this.animation, required this.color});

  final Animation<double> animation;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) {
        final t = animation.value;
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < 3; i++) ...[
              if (i > 0) const SizedBox(width: 3),
              Opacity(
                opacity: 0.35 + 0.65 * _pulse(t - i * 0.16),
                child: Container(
                  width: 4.5,
                  height: 4.5,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ],
          ],
        );
      },
    );
  }

  double _pulse(double phase) {
    final normalized = phase - phase.floorToDouble();
    return (0.5 + 0.5 * math.sin(normalized * math.pi * 2)).clamp(0.0, 1.0);
  }
}

class _SyncRingPainter extends CustomPainter {
  const _SyncRingPainter({
    required this.progress,
    required this.color,
    required this.trackColor,
    required this.busy,
  });

  final double progress;
  final Color color;
  final Color trackColor;
  final bool busy;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = 2.6;
    final rect = Offset.zero & size;
    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..color = trackColor;
    canvas.drawArc(rect, 0, math.pi * 2, false, track);

    final sweep = busy
        ? math.pi * 1.35
        : math.pi * 2 * progress.clamp(0.0, 1.0);
    if (sweep <= 0.01) return;
    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..color = color;
    canvas.drawArc(rect, -math.pi / 2, sweep, false, arc);
  }

  @override
  bool shouldRepaint(covariant _SyncRingPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.color != color ||
        oldDelegate.trackColor != trackColor ||
        oldDelegate.busy != busy;
  }
}
