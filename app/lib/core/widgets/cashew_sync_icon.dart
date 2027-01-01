import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// 钱小满自绘同步图标：两段带箭头的环形弧线（替代系统 Material `Icons.sync`）。
///
/// 颜色默认取 `IconTheme`（在帮助面板里自动继承品牌色），尺寸随 [size] 缩放。
class CashewSyncIcon extends StatelessWidget {
  const CashewSyncIcon({super.key, this.size = 20, this.color, this.progress});

  final double size;
  final Color? color;

  /// 非空时绘制进度弧（0.0–1.0），用于同步进行中。
  final double? progress;

  @override
  Widget build(BuildContext context) {
    final resolved =
        color ?? IconTheme.of(context).color ?? const Color(0xFF0066F0);
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _CashewSyncPainter(color: resolved, progress: progress),
      ),
    );
  }
}

class _CashewSyncPainter extends CustomPainter {
  const _CashewSyncPainter({required this.color, this.progress});

  final Color color;
  final double? progress;

  @override
  void paint(Canvas canvas, Size size) {
    final side = size.shortestSide;
    final stroke = side * 0.13;
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (side - stroke * 2.6) / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);

    final strokePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final value = progress;
    if (value != null) {
      const totalSweep = math.pi * 1.6;
      final trackPaint = Paint()
        ..color = color.withValues(alpha: 0.22)
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(rect, -math.pi / 2, totalSweep, false, trackPaint);
      canvas.drawArc(
        rect,
        -math.pi / 2,
        totalSweep * value.clamp(0.0, 1.0),
        false,
        strokePaint,
      );
      return;
    }

    final arcs = <(double, double)>[
      (-math.pi * 0.35, math.pi * 0.92),
      (math.pi * 0.65, math.pi * 0.92),
    ];
    for (final (start, sweep) in arcs) {
      _drawArrowArc(canvas, rect, start, sweep, stroke, strokePaint);
    }
  }

  void _drawArrowArc(
    Canvas canvas,
    Rect rect,
    double startAngle,
    double sweepAngle,
    double stroke,
    Paint strokePaint,
  ) {
    final headReserve = math.min(0.55, sweepAngle * 0.35);
    final bodySweep = sweepAngle - headReserve;
    canvas.drawArc(rect, startAngle, bodySweep, false, strokePaint);

    final endAngle = startAngle + bodySweep;
    final center = rect.center;
    final radius = rect.width / 2;
    final tip = Offset(
      center.dx + math.cos(endAngle) * radius,
      center.dy + math.sin(endAngle) * radius,
    );
    // 画布 y 轴向下，顺时针切线方向为 (-sin, cos)。
    final tangent = Offset(-math.sin(endAngle), math.cos(endAngle));
    final normal = Offset(math.cos(endAngle), math.sin(endAngle));
    final headLength = stroke * 2.1;
    final headHalfWidth = stroke * 1.35;
    final base = tip - tangent * headLength;
    final head = Path()
      ..moveTo(tip.dx, tip.dy)
      ..lineTo(
        base.dx + normal.dx * headHalfWidth,
        base.dy + normal.dy * headHalfWidth,
      )
      ..lineTo(
        base.dx - normal.dx * headHalfWidth,
        base.dy - normal.dy * headHalfWidth,
      )
      ..close();
    canvas.drawPath(
      head,
      Paint()
        ..color = color
        ..style = PaintingStyle.fill,
    );
  }

  @override
  bool shouldRepaint(_CashewSyncPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.progress != progress;
}
