import 'package:flutter/animation.dart';

/// 出牌落桌：1~3 张整组一起从大落到正常；4 张起从左向右逐张变小。
const Duration kPlayedCardDrop = Duration(milliseconds: 320);
const Duration kPlayedCardStagger = Duration(milliseconds: 46);
const double kPlayedCardStartScale = 1.42;
const double kPlayedCardStartLift = 14.0;

bool playedTogether(int count) => count <= 3;

int playedCardDelayMs(int count, int index) {
  if (count <= 1 || index <= 0 || playedTogether(count)) return 0;
  return index * kPlayedCardStagger.inMilliseconds;
}

/// 单张牌当前的落桌进度（0=刚出现，1=已落到正常大小）。
double playedCardProgress({
  required int elapsedMs,
  required int count,
  required int index,
}) {
  final int delay = playedCardDelayMs(count, index);
  final int local = elapsedMs - delay;
  if (local <= 0) return 0.0;
  final double raw =
      (local / kPlayedCardDrop.inMilliseconds).clamp(0.0, 1.0).toDouble();
  return Curves.easeOutCubic.transform(raw);
}

int playedCardsTotalMs(int count) {
  if (count <= 0) return 0;
  if (playedTogether(count)) return kPlayedCardDrop.inMilliseconds;
  return kPlayedCardDrop.inMilliseconds +
      (count - 1) * kPlayedCardStagger.inMilliseconds;
}

/// 安装后仅第一次命中；roll 是 0..99 的整数。
bool shouldTriggerEasterEgg({required bool alreadyUsed, required int roll}) =>
    !alreadyUsed && roll >= 0 && roll < 5;

/// 从曲库随机选本次 App 生命周期的起始曲目。
int pickInitialBgmIndex(int length, int randomValue) {
  if (length <= 0) return 0;
  return randomValue % length;
}
