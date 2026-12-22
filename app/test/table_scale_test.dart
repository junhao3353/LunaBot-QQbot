import 'package:flutter_test/flutter_test.dart';
import 'package:lunabot_ddz/pages/table_page.dart';

void main() {
  test('牌桌按窗口尺寸等比缩放，小窗口不缩小', () {
    expect(tableContentScale(1280, 720), 1.0);
    expect(tableContentScale(1920, 1080), 1.5);
    expect(tableContentScale(2560, 1440), 2.0);
    expect(tableContentScale(800, 360), 1.0);
    expect(tableContentScale(0, 0), 1.0);
  });

  test('宽屏按高度缩放，避免只横向放大', () {
    expect(tableContentScale(2560, 1080), 1.5);
    expect(tableContentScale(1920, 800), closeTo(10 / 9, 0.000001));
  });
}
