import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lunabot_ddz/ddz_voice.dart';
import 'package:lunabot_ddz/ddz_voice_catalog.g.dart';
import 'package:lunabot_ddz/models.dart';
import 'package:lunabot_ddz/play_fx.dart';
import 'package:lunabot_ddz/time_greeting.dart';
import 'package:lunabot_ddz/widgets/played_cards.dart';
import 'package:lunabot_ddz/widgets/seat_avatar.dart';

void main() {
  group('配音素材与角色', () {
    test('两套音色、15 类动作、77 个文件全部存在', () {
      expect(kDdzVoiceCatalog.keys.toSet(), <int>{1, 2});
      expect(kDdzVoiceRoles.map((DdzVoiceRole r) => r.id).toSet(), <int>{1, 2});
      int count = 0;
      for (final Map<String, List<String>> clips in kDdzVoiceCatalog.values) {
        expect(clips.length, 15);
        for (final List<String> paths in clips.values) {
          expect(paths, isNotEmpty);
          for (final String p in paths) {
            expect(File('assets/$p').existsSync(), isTrue, reason: p);
            count++;
          }
        }
      }
      expect(count, 77);
      expect(normalizeVoiceRole(2), 2);
      expect(normalizeVoiceRole('1'), 1);
      expect(normalizeVoiceRole(3), 1);
      expect(normalizeVoiceRole(null), 1);
    });

    test('动作规范化映射：规则人机和 AI 不用人类素材', () {
      expect(humanVoiceCategory('human', action: 'bid', call: true), 'bid_yes');
      expect(humanVoiceCategory('human', action: 'bid', call: false), 'bid_no');
      expect(humanVoiceCategory('human', action: ''), isNull);
      expect(humanVoiceCategory('bot', action: 'bid', call: true), isNull);
      expect(humanVoiceCategory('ai', action: 'play', combo: 'PAIR'), isNull);
      expect(humanVoiceCategory('human', action: 'play', combo: 'SINGLE'),
          'play_single');
      expect(humanVoiceCategory('human', action: 'play', combo: 'PAIR'),
          'play_pair');
      expect(humanVoiceCategory('human', action: 'play', combo: 'TRIPLE'),
          'play_triple');
      expect(humanVoiceCategory('human', action: 'play', combo: 'TRIPLE_1'),
          'play_triple_one');
      expect(humanVoiceCategory('human', action: 'play', combo: 'TRIPLE_2'),
          'play_triple_two');
      expect(humanVoiceCategory('human', action: 'play', combo: 'STRAIGHT'),
          'play_straight');
      expect(
          humanVoiceCategory('human', action: 'play', combo: 'STRAIGHT_PAIR'),
          'play_straight_pair');
      expect(humanVoiceCategory('human', action: 'play', combo: 'PLANE'),
          'play_plane');
      expect(humanVoiceCategory('human', action: 'play', combo: 'PLANE_1'),
          'play_plane_wing');
      expect(humanVoiceCategory('human', action: 'play', combo: 'PLANE_2'),
          'play_plane_wing');
      expect(humanVoiceCategory('human', action: 'play', combo: 'FOUR_2'),
          'play_four_two');
      expect(humanVoiceCategory('human', action: 'play', combo: 'BOMB'),
          'play_bomb');
      expect(humanVoiceCategory('human', action: 'play', combo: 'ROCKET'),
          'play_rocket');
      expect(humanVoiceCategory('human', action: 'pass'), 'pass');
      for (final String category in <String>{
        'bid_no',
        'bid_yes',
        'pass',
        'play_single',
        'play_pair',
        'play_triple',
        'play_triple_one',
        'play_triple_two',
        'play_straight',
        'play_straight_pair',
        'play_plane',
        'play_plane_wing',
        'play_four_two',
        'play_bomb',
        'play_rocket',
      }) {
        expect(kDdzVoiceCatalog[1]![category], isNotEmpty, reason: category);
        expect(kDdzVoiceCatalog[2]![category], isNotEmpty, reason: category);
      }
      expect(
          humanVoiceCategory('human', action: 'play', combo: 'PASS'), isNull);
    });

    test('同角色同分类一轮内不重复，轮与轮边界也不连播同一句', () {
      final VoiceVariantPicker picker = VoiceVariantPicker(math.Random(7));
      final Set<String> seen = <String>{};
      String? previous;
      for (int i = 0; i < 150; i++) {
        final String? clip = picker.next(1, 'pass');
        expect(clip, isNotNull);
        expect(clip, isNot(previous));
        seen.add(clip!);
        previous = clip;
      }
      expect(seen, kDdzVoiceCatalog[1]!['pass']!.toSet());
      expect(picker.next(2, 'play_bomb')!.startsWith('voice/role_2/'), isTrue);
    });
  });

  group('落桌动画与随机音乐', () {
    test('1~3 张同步，4 张起逐张延迟', () {
      expect(playedTogether(1), isTrue);
      expect(playedTogether(3), isTrue);
      expect(playedTogether(4), isFalse);
      for (int i = 0; i < 3; i++) {
        expect(playedCardDelayMs(3, i), 0);
      }
      expect(playedCardDelayMs(4, 0), 0);
      expect(playedCardDelayMs(4, 3), 3 * kPlayedCardStagger.inMilliseconds);
      expect(playedCardsTotalMs(3), kPlayedCardDrop.inMilliseconds);
      expect(
          playedCardsTotalMs(4),
          kPlayedCardDrop.inMilliseconds +
              3 * kPlayedCardStagger.inMilliseconds);
    });

    test('从放大到正常，最后一张按总时长落桌', () {
      expect(playedCardProgress(elapsedMs: 0, count: 1, index: 0), 0);
      final double early =
          playedCardProgress(elapsedMs: 80, count: 1, index: 0);
      expect(early, greaterThan(0));
      expect(early, lessThan(1));
      expect(playedCardProgress(elapsedMs: 320, count: 1, index: 0), 1);
      expect(playedCardProgress(elapsedMs: 184, count: 5, index: 4), 0);
      expect(playedCardProgress(elapsedMs: 500, count: 5, index: 4),
          greaterThan(0));
      expect(
          playedCardProgress(
              elapsedMs: playedCardsTotalMs(5), count: 5, index: 4),
          1);
    });

    test('起始曲目按随机值在 3 首中选择，之后顺序循环', () {
      expect(pickInitialBgmIndex(3, 0), 0);
      expect(pickInitialBgmIndex(3, 1), 1);
      expect(pickInitialBgmIndex(3, 2), 2);
      expect(pickInitialBgmIndex(3, 15), 0);
      expect(pickInitialBgmIndex(0, 15), 0);
    });

    test('彩蛋只接受安装后首次的 0..4', () {
      for (int roll = 0; roll < 5; roll++) {
        expect(shouldTriggerEasterEgg(alreadyUsed: false, roll: roll), isTrue);
      }
      for (int roll = 5; roll < 100; roll++) {
        expect(shouldTriggerEasterEgg(alreadyUsed: false, roll: roll), isFalse);
      }
      for (int roll = 0; roll < 100; roll++) {
        expect(shouldTriggerEasterEgg(alreadyUsed: true, roll: roll), isFalse);
      }
      expect(shouldTriggerEasterEgg(alreadyUsed: false, roll: -1), isFalse);
    });
  });

  group('元旦问候按北京时间', () {
    test('01-01 当天双语，跨到 01-02 恢复普通问候', () {
      final DateTime start = DateTime.utc(2026, 12, 31, 16);
      expect(isNewYearGreetingTime(start), isTrue);
      expect(greetingText(start), '新年好！');
      expect(greetingText(start, newYearEnglish: true), 'Happy New Year!');
      final DateTime almostEnd = DateTime.utc(2027, 1, 1, 15, 59, 59);
      expect(isNewYearGreetingTime(almostEnd), isTrue);
      expect(greetingText(almostEnd), '新年好！');
      final DateTime after = DateTime.utc(2027, 1, 1, 16);
      expect(isNewYearGreetingTime(after), isFalse);
      expect(greetingText(after), isNot('新年好！'));
      expect(greetingText(DateTime.utc(2026, 12, 31, 15)), isNot('新年好！'));
    });

    test('跨日刷新间隔精确到北京时间零点', () {
      expect(
        untilNextGreetingRefresh(DateTime.utc(2026, 12, 31, 16)),
        const Duration(days: 1),
      );
      expect(
        untilNextGreetingRefresh(DateTime.utc(2027, 1, 1, 15, 59, 59, 500)),
        const Duration(milliseconds: 500),
      );
      expect(
        untilNextGreetingRefresh(DateTime.utc(2026, 12, 31, 15)),
        const Duration(hours: 1),
      );
    });
  });

  group('部件', () {
    testWidgets('出牌落桌组件创建并跑完动画', (WidgetTester tester) async {
      await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
          body: Center(
            child: PlayedCards(
              key: ValueKey<String>('played-0-1'),
              cards: <int>[0, 4, 8, 12, 16],
              height: 90,
              maxWidth: 300,
            ),
          ),
        ),
      ));
      expect(find.byType(PlayedCards), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.takeException(), isNull);
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.takeException(), isNull);
    });

    testWidgets('彩蛋只覆盖有人座位，空位保持占位图标', (WidgetTester tester) async {
      const SeatInfo human = SeatInfo(
        seat: 0,
        qq: '10001',
        name: '甲',
        kind: 'human',
        auto: false,
        online: true,
        voiceRole: 2,
      );
      expect(human.voiceRole, 2);
      final SeatInfo parsed = SeatInfo.fromJson(<String, dynamic>{
        'seat': 0,
        'qq': '10001',
        'name': '甲',
        'kind': 'human',
        'auto': false,
        'online': true,
        'voice_role': 2,
      });
      expect(parsed.voiceRole, 2);
      await tester.pumpWidget(const MaterialApp(
        home: Row(
          children: <Widget>[
            SeatAvatar(
              seat: human,
              overrideAsset: 'assets/easter/gunmu.jpg',
            ),
            SeatAvatar(
              seat: null,
              overrideAsset: 'assets/easter/gunmu.jpg',
            ),
          ],
        ),
      ));
      final Iterable<Image> images =
          tester.widgetList<Image>(find.byType(Image));
      expect(images.length, 1);
      final AssetImage asset = images.single.image as AssetImage;
      expect(asset.assetName, 'assets/easter/gunmu.jpg');
    });
  });
}
