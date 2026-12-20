import 'dart:math' as math;

import 'package:flutter/material.dart';

/// 确认按钮（按草稿）：
/// 闲置 = 圆圈 + 向右箭头；
/// 按下（loading=true）→ 箭头弯成圆形箭头开始旋转，外圈收成一段缺口圆弧跟着转；
/// 加载结束（loading=false）→ 恢复成圆圈 + 右箭头。
class ConfirmButton extends StatefulWidget {
  final double size;
  final Color color;
  final bool loading;
  final VoidCallback? onTap;
  final String semanticLabel;

  const ConfirmButton({
    super.key,
    this.size = 66,
    this.color = const Color(0xFF1F2937),
    this.loading = false,
    this.onTap,
    this.semanticLabel = '确认',
  });

  @override
  State<ConfirmButton> createState() => _ConfirmButtonState();
}

class _ConfirmButtonState extends State<ConfirmButton>
    with TickerProviderStateMixin {
  late final AnimationController _morph = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 320),
  );
  late final AnimationController _spin = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1000),
  );

  @override
  void initState() {
    super.initState();
    if (widget.loading) {
      _morph.value = 1;
      _spin.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant ConfirmButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.loading != oldWidget.loading) {
      if (widget.loading) {
        _morph.forward();
        _spin.repeat();
      } else {
        _morph.reverse();
        _spin.stop();
      }
    }
  }

  @override
  void dispose() {
    _morph.dispose();
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: widget.semanticLabel,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.loading ? null : widget.onTap,
        child: AnimatedBuilder(
          animation: Listenable.merge(<Listenable>[_morph, _spin]),
          builder: (BuildContext context, Widget? child) {
            return CustomPaint(
              size: Size.square(widget.size),
              painter: _ConfirmPainter(
                bend: _morph.value,
                spin: _spin.value * math.pi * 2,
                color: widget.color,
              ),
            );
          },
        ),
      ),
    );
  }
}

class _ConfirmPainter extends CustomPainter {
  final double bend;
  final double spin;
  final Color color;

  const _ConfirmPainter({
    required this.bend,
    required this.spin,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final Offset c = size.center(Offset.zero);
    final double r = size.shortestSide / 2 - 2.5;
    final double b = bend.clamp(0.0, 1.0);

    final Paint ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round
      ..color = color;

    // 外圈：整圆 → 缺口圆弧（并旋转）
    if (b <= 0.001) {
      canvas.drawCircle(c, r, ring);
    } else {
      final double sweep = 2 * math.pi * (1 - 0.30 * b);
      final double start = -math.pi / 2 + spin * b;
      canvas.drawArc(Rect.fromCircle(center: c, radius: r), start, sweep, false, ring);
    }

    // 直箭头（淡出、微微旋转缩小）
    if (b < 0.999) {
      final Paint p = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = color.withOpacity((1 - b).clamp(0.0, 1.0));
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.rotate(-0.9 * b);
      final double s = 1 - 0.30 * b;
      canvas.scale(s, s);
      final double arm = r * 0.44;
      final double head = r * 0.30;
      final Path shaft = Path()
        ..moveTo(-arm, 0)
        ..lineTo(arm, 0)
        ..moveTo(arm - head, -head)
        ..lineTo(arm, 0)
        ..lineTo(arm - head, head);
      canvas.drawPath(shaft, p);
      canvas.restore();
    }

    // 圆形箭头（淡入并随 spin 旋转）
    if (b > 0.001) {
      final Paint p = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = color.withOpacity(b.clamp(0.0, 1.0));
      final double ar = r * 0.46;
      final double a0 = spin - math.pi * 0.55;
      const double sweepA = math.pi * 1.45;
      canvas.drawArc(Rect.fromCircle(center: c, radius: ar), a0, sweepA, false, p);
      final double a1 = a0 + sweepA;
      final Offset end = c + Offset(math.cos(a1), math.sin(a1)) * ar;
      final Offset tangent = Offset(-math.sin(a1), math.cos(a1));
      final Offset normal = Offset(math.cos(a1), math.sin(a1));
      final double h = ar * 0.58;
      final Path head = Path()
        ..moveTo(
          end.dx - tangent.dx * h + normal.dx * h * 0.85,
          end.dy - tangent.dy * h + normal.dy * h * 0.85,
        )
        ..lineTo(end.dx, end.dy)
        ..lineTo(
          end.dx - tangent.dx * h - normal.dx * h * 0.85,
          end.dy - tangent.dy * h - normal.dy * h * 0.85,
        );
      canvas.drawPath(head, p);
    }
  }

  @override
  bool shouldRepaint(covariant _ConfirmPainter oldDelegate) {
    return oldDelegate.bend != bend ||
        oldDelegate.spin != spin ||
        oldDelegate.color != color;
  }
}
