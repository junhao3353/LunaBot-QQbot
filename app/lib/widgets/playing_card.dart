import 'dart:math' as math;

import 'package:flutter/material.dart';

/// 一张扑克牌（用素材图 `assets/cards/<编码>.png`，编码 0..53 与协议一致）。
/// 选中时：上浮 + 轻微晃动。`onTap == null` 时只展示（出牌区 / 底牌区）。
class PlayingCard extends StatefulWidget {
  final int card;
  final bool selected;
  final double height;
  final VoidCallback? onTap;

  const PlayingCard({
    super.key,
    required this.card,
    this.selected = false,
    this.height = 96,
    this.onTap,
  });

  static const double aspect = 469 / 702;

  @override
  State<PlayingCard> createState() => _PlayingCardState();
}

class _PlayingCardState extends State<PlayingCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _wobble = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 280),
  );

  @override
  void didUpdateWidget(covariant PlayingCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selected && !oldWidget.selected) {
      _wobble.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _wobble.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final double w = widget.height * PlayingCard.aspect;
    final double radius = w * 0.13;

    final Widget image = ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Image.asset(
        'assets/cards/${widget.card}.png',
        width: w,
        height: widget.height,
        fit: BoxFit.fill,
        filterQuality: FilterQuality.medium,
      ),
    );

    final Widget card = AnimatedBuilder(
      animation: _wobble,
      child: image,
      builder: (BuildContext context, Widget? child) {
        final double t = _wobble.value;
        final double ang = widget.selected
            ? math.sin(t * math.pi * 4) * 0.05 * (1 - t)
            : 0.0;
        return Transform.rotate(
          angle: ang,
          alignment: Alignment.bottomCenter,
          child: child,
        );
      },
    );

    final Widget wrapped = TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: widget.selected ? 1 : 0),
      duration: const Duration(milliseconds: 130),
      curve: Curves.easeOut,
      builder: (BuildContext context, double sel, Widget? child) {
        return Transform.translate(
          offset: Offset(0, -sel * widget.height * 0.16),
          child: Container(
            width: w,
            height: widget.height,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(radius),
              boxShadow: <BoxShadow>[
                BoxShadow(
                  color: Color.fromRGBO(0, 0, 0, 0.22 + 0.20 * sel),
                  blurRadius: 4 + 6 * sel,
                  offset: Offset(0, 1.5 + 3 * sel),
                ),
              ],
            ),
            child: child,
          ),
        );
      },
      child: card,
    );

    if (widget.onTap == null) return wrapped;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onTap,
      child: wrapped,
    );
  }
}
