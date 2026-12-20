import 'package:flutter_test/flutter_test.dart';
import 'package:lunabot_ddz/models.dart';

void main() {
  test('牌面编码与显示', () {
    expect(cardRankLabel(0), '3');
    expect(cardRankLabel(51), '2');
    expect(cardRankLabel(52), '小王');
    expect(cardRankLabel(53), '大王');
    expect(cardSuitLabel(0), '♠');
    expect(cardSuitLabel(1), '♥');
    expect(cardSuitLabel(52), '');
    expect(isRedCard(0), isFalse);
    expect(isRedCard(1), isTrue);
    expect(isRedCard(53), isTrue);
    expect(isJokerCard(52), isTrue);
  });

  test('手牌排序：大小王在最左，其余先按张数再按大小', () {
    // 0=3♠ 4=4♠ 52=小王 53=大王：大王、小王最左，其余单张按点数降序
    expect(sortHand([0, 53, 4, 52]), [53, 52, 4, 0]);
    expect(sortHand([1, 0]), [0, 1]);
    expect(cardsText([0, 1, 52]), '小王 3♠ 3♥');
    // 用户样例：222 AAA 888 99 55 44 33 大王 小王 → 显示为 大王 小王 222 AAA 888 99 55 44 33
    final List<int> hand = <int>[
      48, 49, 50, 44, 45, 46, 20, 21, 22, 24, 25, 8, 9, 4, 5, 0, 1, 53, 52,
    ];
    expect(
      cardsText(hand),
      '大王 小王 2♠ 2♥ 2♣ A♠ A♥ A♣ 8♠ 8♥ 8♣ 9♠ 9♥ 5♠ 5♥ 4♠ 4♥ 3♠ 3♥',
    );
  });

  test('room.state 解析', () {
    final st = RoomState.fromJson({
      'room_phase': 'play',
      'phase': 'play',
      'turn': 1,
      'landlord': 0,
      'bottom': [52, 53, 51],
      'last': {
        'seat': 0,
        'cards': [4, 5],
        'combo': 'PAIR',
        'combo_name': '对子',
      },
      'hands': [15, 17, 17],
      'hand': [0, 4, 5],
      'winner': null,
      'winner_seat': null,
      'seats': [
        {'seat': 0, 'qq': '10001', 'name': '甲', 'kind': 'human', 'auto': false, 'online': true},
        {'seat': 1, 'qq': 'ai:main', 'name': 'AI', 'kind': 'ai', 'auto': false, 'online': true},
        null,
      ],
      'observers': [
        {'qq': '10002', 'name': '丙'},
      ],
      'all_hands': null,
    });
    expect(st.roomPhase, 'play');
    expect(st.inGame, isTrue);
    expect(st.turn, 1);
    expect(st.landlord, 0);
    expect(st.bottom, [52, 53, 51]);
    expect(st.last?.comboName, '对子');
    expect(st.last?.cards, [4, 5]);
    expect(st.hands, [15, 17, 17]);
    expect(st.hand, [0, 4, 5]);
    expect(st.handCount(1), 17);
    expect(st.seatAt(0)?.kindName, '玩家');
    expect(st.seatAt(1)?.kind, 'ai');
    expect(st.seatAt(2), isNull);
    expect(st.hasEmptySeat, isTrue);
    expect(st.hasAi, isTrue);
    expect(st.observers.first['name'], '丙');
  });

  test('观战状态带 all_hands', () {
    final st = RoomState.fromJson({
      'room_phase': 'bid',
      'phase': 'bid',
      'turn': 2,
      'landlord': null,
      'bottom': [52, 53, 51],
      'last': null,
      'hands': [17, 17, 17],
      'hand': null,
      'all_hands': [
        [0, 1],
        [2, 3],
        [4, 5],
      ],
      'seats': [null, null, null],
      'observers': [],
    });
    expect(st.roomPhase, 'bid');
    expect(st.hand, isNull);
    expect(st.allHands?.length, 3);
    expect(st.landlord, isNull);
    expect(st.hasAi, isFalse);
  });
}
