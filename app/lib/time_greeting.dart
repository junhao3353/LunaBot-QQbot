/// 新年限定问候：按北京时间（UTC+8）的 01-01 00:00 至 01-02 00:00。
bool isNewYearGreetingTime(DateTime now) {
  final DateTime bj = now.toUtc().add(const Duration(hours: 8));
  return bj.month == 1 && bj.day == 1;
}

/// 返回带标点的完整问候。非新年按设备本地时间；新年只在北京时间元旦当天。
String greetingText(DateTime now, {bool newYearEnglish = false}) {
  if (isNewYearGreetingTime(now)) {
    return newYearEnglish ? 'Happy New Year!' : '新年好！';
  }
  final int h = now.hour;
  if (h < 5) return '夜深了！';
  if (h < 11) return '早上好！';
  if (h < 13) return '中午好！';
  if (h < 18) return '下午好！';
  if (h < 23) return '晚上好！';
  return '夜深了！';
}

bool isNewYearNow() => isNewYearGreetingTime(DateTime.now());

/// 到北京时间下一个自然日零点还有多久；页面可据此在跨日时刷新问候。
Duration untilNextGreetingRefresh(DateTime now) {
  final DateTime utc = now.toUtc();
  final DateTime bj = utc.add(const Duration(hours: 8));
  final DateTime nextBj =
      DateTime.utc(bj.year, bj.month, bj.day).add(const Duration(days: 1));
  return nextBj.subtract(const Duration(hours: 8)).difference(utc);
}
