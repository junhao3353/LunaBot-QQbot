import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../play_fx.dart';
import 'playing_card.dart';

/// 桌上最近出的一手牌：1~3 张一起从偏大、略高处落到正常大小；
/// 4 张起从左到右逐张落下。由父级以座位+出牌序号换 key，重新出牌才重播。
class PlayedCards extends StatefulWidget {
  final List<int> cards;
  final double height;
  final double maxWidth;

  const PlayedCards({
    super.key,
    required this.cards,
    required this.height,
    required this.maxWidth,
  });

  @override
  State<PlayedCards> createState() => _PlayedCardsState();
}

class _PlayedCardsState extends State<PlayedCards>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  int get _totalMs => playedCardsTotalMs(widget.cards.length);

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: _totalMs),
    );
    if (widget.cards.isNotEmpty) _ctrl.forward();
  }

  @override
  void didUpdateWidget(covariant PlayedCards oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!listEquals(oldWidget.cards, widget.cards)) {
      _ctrl.duration = Duration(milliseconds: _totalMs);
      if (widget.cards.isEmpty) {
        _ctrl.reset();
      } else {
        _ctrl.forward(from: 0);
      }
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final List<int> cards = widget.cards;
    final int n = cards.length;
    if (n == 0) return const SizedBox.shrink();
    final double ch = widget.height;
    final double cw = ch * PlayingCard.aspect;
    final double step = n <= 1
        ? 0.0
        : math.min(
            cw * 0.58,
            math.max(8.0, (widget.maxWidth - cw) / (n - 1)),
          );
    final double total = cw + step * (n - 1);
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (BuildContext context, Widget? child) {
        final int elapsedMs = (_ctrl.value * _totalMs).round();
        return SizedBox(
          width: total,
          height: ch,
          child: Stack(
            clipBehavior: Clip.none,
            children: <Widget>[
              for (int i = 0; i < n; i++)
                Positioned(
                  left: i * step,
                  top: 0,
                  child: _landing(
                    card: cards[i],
                    height: ch,
                    progress: playedCardProgress(
                      elapsedMs: elapsedMs,
                      count: n,
                      index: i,
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _landing({
    required int card,
    required double height,
    required double progress,
  }) {
    final double scale = 1.0 + (kPlayedCardStartScale - 1.0) * (1.0 - progress);
    final double lift = -kPlayedCardStartLift * (1.0 - progress);
    return Transform.translate(
      offset: Offset(0, lift),
      child: Transform.scale(
        scale: scale,
        alignment: Alignment.center,
        child: PlayingCard(card: card, height: height),
      ),
    );
  }
}
