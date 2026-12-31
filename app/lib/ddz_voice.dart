import 'dart:math' as math;

import 'ddz_voice_catalog.g.dart';

/// 两套实际生成的人类角色音色（素材见 assets/voice/role_*）。
class DdzVoiceRole {
  final int id;
  final String name;
  final String description;

  const DdzVoiceRole(this.id, this.name, this.description);
}

const List<DdzVoiceRole> kDdzVoiceRoles = <DdzVoiceRole>[
  DdzVoiceRole(1, '午夜摆渡者', '清亮灵动，出牌干脆'),
  DdzVoiceRole(2, '巷弄老匠人', '沉稳诙谐，像老街坊'),
];

int normalizeVoiceRole(Object? raw) {
  final int v = raw is num ? raw.toInt() : int.tryParse('$raw') ?? 1;
  return kDdzVoiceCatalog.containsKey(v) ? v : 1;
}

/// 把服务端事件映射到素材分类；规则人机和 AI 不走本地素材。
String? humanVoiceCategory(
  String seatKind, {
  required String action,
  bool? call,
  String? combo,
}) {
  if (seatKind != 'human') return null;
  switch (action) {
    case 'bid':
      return call == true ? 'bid_yes' : 'bid_no';
    case 'pass':
      return 'pass';
    case 'play':
      switch (combo) {
        case 'SINGLE':
          return 'play_single';
        case 'PAIR':
          return 'play_pair';
        case 'TRIPLE':
          return 'play_triple';
        case 'TRIPLE_1':
          return 'play_triple_one';
        case 'TRIPLE_2':
          return 'play_triple_two';
        case 'STRAIGHT':
          return 'play_straight';
        case 'STRAIGHT_PAIR':
          return 'play_straight_pair';
        case 'PLANE':
          return 'play_plane';
        case 'PLANE_1':
        case 'PLANE_2':
          return 'play_plane_wing';
        case 'FOUR_2':
          return 'play_four_two';
        case 'BOMB':
          return 'play_bomb';
        case 'ROCKET':
          return 'play_rocket';
      }
  }
  return null;
}

/// 随机但不连续重复：每轮把某角色某分类的素材洗牌，抽完一轮再洗。
class VoiceVariantPicker {
  final math.Random _rng;
  final Map<String, List<int>> _bags = <String, List<int>>{};
  final Map<String, int> _last = <String, int>{};

  VoiceVariantPicker([math.Random? rng]) : _rng = rng ?? math.Random();

  String? next(int role, String category) {
    final int voiceRole = normalizeVoiceRole(role);
    final List<String>? clips = kDdzVoiceCatalog[voiceRole]?[category];
    if (clips == null || clips.isEmpty) return null;
    if (clips.length == 1) return clips.first;
    final String key = '$voiceRole/$category';
    List<int>? bag = _bags[key];
    if (bag == null || bag.isEmpty) {
      bag = List<int>.generate(clips.length, (int i) => i);
      for (int i = bag.length - 1; i > 0; i--) {
        final int j = _rng.nextInt(i + 1);
        final int tmp = bag[i];
        bag[i] = bag[j];
        bag[j] = tmp;
      }
      // bag.last 是下一轮第一个；若刚好等于上轮最后一个则与另一个位置交换。
      final int? prev = _last[key];
      if (prev != null && bag.last == prev) {
        final int j = _rng.nextInt(bag.length - 1);
        final int tmp = bag.last;
        bag[bag.length - 1] = bag[j];
        bag[j] = tmp;
      }
      _bags[key] = bag;
    }
    final int picked = bag.removeLast();
    _last[key] = picked;
    return clips[picked];
  }
}
