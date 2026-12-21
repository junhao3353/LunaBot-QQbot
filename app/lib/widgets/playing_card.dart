import 'dart:math' as math;

import 'package:flutter/material.dart';

/// 一张扑克牌（用素材图 `assets/cards/<编码>.png`，编码 0..53 与协议一致）。
/// 选中时：向上浮起，并且一直轻微上下浮动（不再左右摆动）。
/// `onTap == null` 时只展示（出牌区 / 底牌区）。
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

  /// 选中上浮高度（占牌高的比例）。
  static const double liftRatio = 0.16;

  /// 选中后上下浮动的幅度（占牌高的比例）。
  static const double bobRatio = 0.018;

  @override
  State<PlayingCard> createState() => _PlayingCardState();
}

class _PlayingCardState extends State<PlayingCard>
    with TickerProviderStateMixin {
  // 选中/取消的过渡（上浮、下沉）
  late final AnimationController _sel = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 150),
  );
  // 选中后的上下浮动（循环 0→1，用 sin 做平滑上下）
  late final AnimationController _bob = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  @override
  void initState() {
    super.initState();
    if (widget.selected) {
      _sel.value = 1;
      _bob.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant PlayingCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selected != oldWidget.selected) {
      if (widget.selected) {
        _sel.forward();
        _bob.repeat();
      } else {
        _sel.reverse();
        _bob.stop();
        _bob.value = 0;
      }
    }
  }

  @override
  void dispose() {
    _sel.dispose();
    _bob.dispose();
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

    final Widget wrapped = AnimatedBuilder(
      animation: Listenable.merge(<Listenable>[_sel, _bob]),
      child: image,
      builder: (BuildContext context, Widget? child) {
        final double sel = _sel.value;
        final double bob = math.sin(_bob.value * math.pi * 2);
        final double dy = -sel *
            widget.height *
            (PlayingCard.liftRatio + bob * PlayingCard.bobRatio);
        return Transform.translate(
          offset: Offset(0, dy),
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
    );

    if (widget.onTap == null) return wrapped;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: wrapped,
      ),
    );
  }
}
