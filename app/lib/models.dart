// 牌面与房间状态的数据模型（与 card-phone-server 的协议字段一一对应）。

const List<String> kRanks = [
  '3',
  '4',
  '5',
  '6',
  '7',
  '8',
  '9',
  '10',
  'J',
  'Q',
  'K',
  'A',
  '2'
];
const List<String> kSuits = ['♠', '♥', '♣', '♦'];

/// 牌编码：0..51 = 普通牌（rank = c ~/ 4，suit = c % 4），52 = 小王，53 = 大王。
bool isJokerCard(int c) => c >= 52;

int cardRank(int c) {
  if (c >= 52) return c == 52 ? 13 : 14;
  return c ~/ 4;
}

String cardRankLabel(int c) {
  if (c == 52) return '小王';
  if (c == 53) return '大王';
  return kRanks[c ~/ 4];
}

String cardSuitLabel(int c) => c >= 52 ? '' : kSuits[c % 4];

bool isRedCard(int c) => c == 53 || (c < 52 && (c % 4 == 1 || c % 4 == 3));

/// 手牌显示顺序（从左到右）：大小王永远在最左边（大王、小王），
/// 其余先按同点数张数从多到少，再按点数大小降序，同点数按花色。
List<int> sortHand(Iterable<int> cards) {
  final list = cards.toList();
  final Map<int, int> cnt = <int, int>{};
  for (final c in list) {
    if (isJokerCard(c)) continue;
    final r = cardRank(c);
    cnt[r] = (cnt[r] ?? 0) + 1;
  }
  list.sort((a, b) {
    final ja = isJokerCard(a);
    final jb = isJokerCard(b);
    if (ja != jb) return ja ? -1 : 1; // 大小王永远在最左边
    final ra = cardRank(a);
    final rb = cardRank(b);
    if (ja) return rb.compareTo(ra); // 大王(14) 在小王(13) 左边
    final ca = cnt[ra] ?? 1;
    final cb = cnt[rb] ?? 1;
    if (ca != cb) return cb.compareTo(ca); // 张数多的在前
    if (ra != rb) return rb.compareTo(ra); // 同张数按大小降序
    return (a % 4).compareTo(b % 4); // 同 rank 按花色
  });
  return list;
}

String cardsText(Iterable<int> cards) {
  final sorted = sortHand(cards);
  return sorted
      .map((c) => isJokerCard(c)
          ? cardRankLabel(c)
          : '${cardRankLabel(c)}${cardSuitLabel(c)}')
      .join(' ');
}

const Map<String, String> kKindNames = {
  'human': '玩家',
  'ai': 'AI',
  'bot': '人机',
};

const Map<String, String> kPhaseNames = {
  'lobby': '等待开局',
  'bid': '叫地主',
  'play': '出牌中',
  'over': '本局结束',
};

class SeatInfo {
  final int seat;
  final String qq;
  final String name;
  final String kind;
  final bool auto;
  final bool online;
  final int voiceRole;

  const SeatInfo({
    required this.seat,
    required this.qq,
    required this.name,
    required this.kind,
    required this.auto,
    required this.online,
    this.voiceRole = 1,
  });

  factory SeatInfo.fromJson(Map<String, dynamic> j) {
    return SeatInfo(
      seat: (j['seat'] as num?)?.toInt() ?? 0,
      qq: '${j['qq'] ?? ''}',
      name: '${j['name'] ?? ''}',
      kind: '${j['kind'] ?? 'human'}',
      auto: j['auto'] == true,
      online: j['online'] != false,
      voiceRole: (j['voice_role'] as num?)?.toInt() ?? 1,
    );
  }

  String get kindName => kKindNames[kind] ?? kind;
}

class LastPlay {
  final int seat;
  final List<int> cards;
  final String combo;
  final String comboName;

  const LastPlay({
    required this.seat,
    required this.cards,
    required this.combo,
    required this.comboName,
  });

  factory LastPlay.fromJson(Map<String, dynamic> j) {
    final rawCards = (j['cards'] as List?) ?? const [];
    return LastPlay(
      seat: (j['seat'] as num?)?.toInt() ?? 0,
      cards: rawCards.map((e) => (e as num).toInt()).toList(),
      combo: '${j['combo'] ?? ''}',
      comboName: '${j['combo_name'] ?? ''}',
    );
  }
}

List<int> _intList(Object? raw) {
  if (raw is! List) return <int>[];
  return raw.map((e) => (e as num).toInt()).toList();
}

/// 服务器 room.state 的解析结果。
class RoomState {
  /// 房间阶段：lobby / bid / play / over
  final String roomPhase;

  /// 牌局阶段：bid / play / over
  final String gamePhase;
  final int? turn;
  final int? landlord;
  final List<int> bottom;
  final LastPlay? last;

  /// 每个座位剩余张数
  final List<int> hands;

  /// 自己的手牌（观战者为 null）
  final List<int>? hand;

  /// 观战者可见的所有人手牌
  final List<List<int>>? allHands;
  final String? winner;
  final int? winnerSeat;
  final List<SeatInfo?> seats;
  final List<Map<String, dynamic>> observers;

  const RoomState({
    required this.roomPhase,
    required this.gamePhase,
    required this.turn,
    required this.landlord,
    required this.bottom,
    required this.last,
    required this.hands,
    required this.hand,
    required this.allHands,
    required this.winner,
    required this.winnerSeat,
    required this.seats,
    required this.observers,
  });

  factory RoomState.fromJson(Map<String, dynamic> j) {
    final rawSeats = (j['seats'] as List?) ?? const [];
    final seats = rawSeats
        .map((e) =>
            e is Map ? SeatInfo.fromJson(Map<String, dynamic>.from(e)) : null)
        .toList();
    final rawObs = (j['observers'] as List?) ?? const [];
    final observers = rawObs
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
    final rawAll = j['all_hands'];
    List<List<int>>? allHands;
    if (rawAll is List) {
      allHands = rawAll.map((h) => _intList(h)).toList();
    }
    final lastRaw = j['last'];
    return RoomState(
      roomPhase: '${j['room_phase'] ?? j['phase'] ?? 'lobby'}',
      gamePhase: '${j['phase'] ?? 'bid'}',
      turn: (j['turn'] as num?)?.toInt(),
      landlord: (j['landlord'] as num?)?.toInt(),
      bottom: _intList(j['bottom']),
      last: lastRaw is Map
          ? LastPlay.fromJson(Map<String, dynamic>.from(lastRaw))
          : null,
      hands: _intList(j['hands']),
      hand: j['hand'] is List ? _intList(j['hand']) : null,
      allHands: allHands,
      winner: j['winner'] as String?,
      winnerSeat: (j['winner_seat'] as num?)?.toInt(),
      seats: seats,
      observers: observers,
    );
  }

  bool get inGame => roomPhase == 'bid' || roomPhase == 'play';

  bool get hasEmptySeat => seats.length < 3 || seats.any((s) => s == null);

  bool get hasAi => seats.any((s) => s != null && s.kind == 'ai');

  SeatInfo? seatAt(int i) => (i >= 0 && i < seats.length) ? seats[i] : null;

  int handCount(int i) => (i >= 0 && i < hands.length) ? hands[i] : 0;
}
