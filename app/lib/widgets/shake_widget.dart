import 'dart:math' as math;

import 'package:flutter/material.dart';

/// 输入框晃动提示：`trigger` 每次变化就左右晃一下（幅度衰减）。
class ShakeWidget extends StatefulWidget {
  final int trigger;
  final Widget child;
  final double amplitude;

  const ShakeWidget({
    super.key,
    required this.trigger,
    required this.child,
    this.amplitude = 10,
  });

  @override
  State<ShakeWidget> createState() => _ShakeWidgetState();
}

class _ShakeWidgetState extends State<ShakeWidget>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 440),
  );

  @override
  void didUpdateWidget(covariant ShakeWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.trigger != oldWidget.trigger && widget.trigger > 0) {
      _c.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      child: widget.child,
      builder: (BuildContext context, Widget? child) {
        final double t = _c.value;
        final double dx =
            math.sin(t * math.pi * 5) * widget.amplitude * (1 - t);
        return Transform.translate(offset: Offset(dx, 0), child: child);
      },
    );
  }
}
