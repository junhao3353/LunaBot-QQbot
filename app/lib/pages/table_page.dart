import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../client.dart';
import '../models.dart';
import '../widgets/playing_card.dart';
import '../widgets/seat_avatar.dart';

class _Line {
  final String text;
  final Color color;
  final bool bold;

  _Line(this.text, {this.color = const Color(0xFFE8EEF5), this.bold = false});
}

/// 牌桌页（横屏）：背景图 + 对手头像 + 中间菜单/出牌区 + 底部手牌。
class TablePage extends StatefulWidget {
  final String url;
  final String qq;
  final String password;

  const TablePage({
    super.key,
    required this.url,
    required this.qq,
    required this.password,
  });

  @override
  State<TablePage> createState() => _TablePageState();
}

class _TablePageState extends State<TablePage> {
  final DdzClient _client = DdzClient();
  StreamSubscription<Map<String, dynamic>>? _sub;
  RoomState? _state;
  int _mySeat = -1;
  String _myName = '';
  String _status = '连接中…';
  bool _loggedIn = false;
  bool _connecting = false;
  String? _loginError;
  bool _authErr = false;

  final Set<int> _selected = <int>{};
  final Map<int, List<int>> _lastCards = <int, List<int>>{};
  final Map<int, bool> _lastPass = <int, bool>{};
  final List<_Line> _lines = <_Line>[];
  final ScrollController _scroll = ScrollController();
  final TextEditingController _chatCtrl = TextEditingController();
  bool _showPanel = true;

  @override
  void initState() {
    super.initState();
    SystemChrome.setPreferredOrientations(const <DeviceOrientation>[
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    _sub = _client.stream.listen(_onMessage);
    _connectAndLogin();
  }

  @override
  void dispose() {
    _sub?.cancel();
    _scroll.dispose();
    _chatCtrl.dispose();
    _client.dispose();
    SystemChrome.setPreferredOrientations(const <DeviceOrientation>[
      DeviceOrientation.portraitUp,
    ]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  // ---------- 网络 ----------
  Future<void> _connectAndLogin() async {
    if (_connecting) return;
    setState(() {
      _connecting = true;
      _authErr = false;
      _loginError = null;
      _status = '连接中…';
    });
    try {
      await _client.connect(widget.url);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _connecting = false;
        _loginError = '连接服务器失败：$e';
        _status = '未连接';
      });
      return;
    }
    if (!mounted) return;
    setState(() => _status = '已连接，正在登录…');
    _client.login(widget.qq, widget.password);
  }

  void _send(String type, [Map<String, dynamic>? data]) {
    _client.send(type, data);
  }

  void _toast(String msg) {
    if (!mounted || msg.isEmpty) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), duration: const Duration(seconds: 2)),
    );
  }

  void _addLine(String text, {Color? color, bool bold = false}) {
    if (!mounted) return;
    setState(() {
      _lines.add(_Line(
        text,
        color: color ?? const Color(0xFFE8EEF5),
        bold: bold,
      ));
      if (_lines.length > 300) {
        _lines.removeRange(0, _lines.length - 300);
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.jumpTo(_scroll.position.maxScrollExtent);
      }
    });
  }

  // ---------- 消息处理 ----------
  void _onMessage(Map<String, dynamic> m) {
    final t = m['type'];
    final rawData = m['data'];
    final data = rawData is Map
        ? Map<String, dynamic>.from(rawData)
        : <String, dynamic>{};

    switch (t) {
      case 'login.ok':
        setState(() {
          _loggedIn = true;
          _connecting = false;
          _loginError = null;
          _myName = '${data['name'] ?? widget.qq}';
          _status = '已登录：$_myName';
        });
        _addLine('登录成功：$_myName');
        break;
      case 'login.err':
        _authErr = true;
        setState(() {
          _loggedIn = false;
          _connecting = false;
          _loginError = '${data['error'] ?? '登录失败'}';
          _status = '登录失败';
        });
        break;
      case '_closed':
        if (_authErr) {
          _authErr = false;
          return;
        }
        setState(() {
          _loggedIn = false;
          _connecting = false;
          _status = '连接断开';
          _loginError = '${data['error'] ?? '连接已断开'}';
        });
        _addLine('连接断开：${data['error'] ?? ''}', color: Colors.redAccent);
        break;
      case 'room.joined':
        _mySeat = (data['seat'] as num?)?.toInt() ?? -1;
        if (_mySeat >= 0) {
          _addLine('你已入座：座位 $_mySeat');
        } else {
          _addLine('牌桌已满，你是观战（能看所有人的牌，可发言）');
        }
        setState(() {});
        break;
      case 'room.state':
        final st = RoomState.fromJson(data);
        setState(() {
          _state = st;
          final hand = st.hand;
          if (hand != null) {
            _selected.removeWhere((c) => !hand.contains(c));
          } else {
            _selected.clear();
          }
        });
        break;
      case 'event':
        _onEvent(data);
        break;
      case 'chat':
        final isAi = data['from_ai'] == true;
        final name = '${data['name'] ?? data['qq'] ?? ''}';
        _addLine(
          '${isAi ? '🤖 ' : ''}$name：${data['text'] ?? ''}',
          color: isAi ? const Color(0xFFD1B3FF) : const Color(0xFF9FD4FF),
        );
        break;
      case 'invite.pending':
        _addLine(
          '已发邀请，等 AI 回应…（第 ${data['invited_before'] ?? data['count'] ?? 1} 次邀请）',
        );
        break;
      case 'invite.result':
        if (data['ok'] == true || data['accepted'] == true) {
          _addLine('AI 接受了邀请，进桌了', color: const Color(0xFF8BE28B));
        } else {
          _addLine('邀请未成功：${data['error'] ?? 'AI 没接受'}');
        }
        break;
      case 'game.result':
        final w = data['winner'] == 'landlord' ? '地主' : '农民';
        _addLine(
          '本局结束：$w 赢（赢家座位 ${data['winner_seat']}）',
          color: const Color(0xFF8BE28B),
          bold: true,
        );
        break;
      case 'takeover.result':
        _addLine(data['ok'] == true ? '接管座位成功' : '接管失败（你不在托管中）');
        break;
      case 'error':
        final err = '${data['error'] ?? ''}';
        _addLine('错误：$err', color: const Color(0xFFFF8A80));
        _toast(err);
        break;
      default:
        break;
    }
  }

  void _onEvent(Map<String, dynamic> d) {
    final k = d['kind'];
    switch (k) {
      case 'start':
        _lastCards.clear();
        _lastPass.clear();
        final order = ((d['order'] as List?) ?? const [])
            .map((e) => '座位$e')
            .join('、');
        _addLine('—— 新一局开始，叫地主顺序：$order', bold: true);
        break;
      case 'bid':
        _addLine('座位${d['seat']} ${d['call'] == true ? '叫地主' : '不叫'}');
        break;
      case 'landlord':
        _addLine('地主是 座位${d['seat']}', bold: true);
        final bottom = ((d['bottom'] as List?) ?? const [])
            .map((e) => (e as num).toInt())
            .toList();
        if (bottom.isNotEmpty) _addLine('底牌：${cardsText(bottom)}');
        break;
      case 'redeal':
        _addLine('三家都不叫，重新发牌');
        break;
      case 'play':
        final seat = (d['seat'] as num?)?.toInt() ?? -1;
        final cards = ((d['cards'] as List?) ?? const [])
            .map((e) => (e as num).toInt())
            .toList();
        if (seat >= 0) {
          _lastCards[seat] = cards;
          _lastPass.remove(seat);
        }
        _addLine('座位$seat 出牌：${cardsText(cards)}');
        break;
      case 'pass':
        final seat = (d['seat'] as num?)?.toInt() ?? -1;
        if (seat >= 0) {
          _lastPass[seat] = true;
          _lastCards.remove(seat);
        }
        _addLine('座位$seat 不要');
        break;
      case 'auto_takeover':
        _addLine('座位${d['seat']} 超时，人机代打（${d['name'] ?? ''}）');
        break;
      case 'takeover':
        _addLine('座位${d['seat']} 接管了座位（${d['name'] ?? ''}）');
        break;
      case 'bot_join':
        _addLine('${d['name'] ?? '人机'} 进桌（座位${d['seat']}）');
        break;
      case 'bot_kick':
        _addLine('人机离桌（座位${d['seat']}）');
        break;
      case 'invite_accept':
        _addLine('AI 进桌了（座位${d['seat']}）', color: const Color(0xFF8BE28B));
        break;
      default:
        _addLine('事件：$k');
    }
    if (mounted) setState(() {});
  }

  // ---------- 操作 ----------
  void _play() {
    if (_selected.isEmpty) return;
    final cards = _selected.toList()..sort();
    _send('game.play', {'cards': cards});
  }

  void _chat() {
    final text = _chatCtrl.text.trim();
    if (text.isEmpty) return;
    _send('chat', {'text': text});
    _chatCtrl.clear();
  }

  void _toggleCard(int c) {
    setState(() {
      if (!_selected.remove(c)) _selected.add(c);
    });
  }

  Future<void> _confirmLeave() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: const Text('离开牌桌'),
        content: const Text('确定要离开牌桌吗？'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('再玩会'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('离开'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await _client.close();
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  // ---------- 界面 ----------
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF10161D),
      body: !_loggedIn
          ? _buildLoginPanel()
          : LayoutBuilder(
              builder: (BuildContext context, BoxConstraints c) =>
                  _buildTable(c),
            ),
    );
  }

  Widget _buildLoginPanel() {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const Icon(Icons.casino, size: 52, color: Color(0xFF4FC3F7)),
            const SizedBox(height: 8),
            const Text(
              '斗地主',
              style: TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '服务器：${widget.url}',
              style: const TextStyle(color: Colors.white70, fontSize: 12),
            ),
            Text(
              'QQ：${widget.qq}',
              style: const TextStyle(color: Colors.white70, fontSize: 12),
            ),
            const SizedBox(height: 6),
            Text(
              _status,
              style: const TextStyle(color: Colors.white70, fontSize: 12),
            ),
            if (_loginError != null) ...<Widget>[
              const SizedBox(height: 6),
              Text(
                _loginError!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Color(0xFFFF8A80), fontSize: 12),
              ),
            ],
            const SizedBox(height: 12),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                FilledButton(
                  onPressed: _connecting ? null : _connectAndLogin,
                  child: Text(_connecting ? '连接中…' : '重新连接'),
                ),
                const SizedBox(width: 10),
                TextButton(
                  onPressed: () => Navigator.of(context).maybePop(),
                  child: const Text('返回'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTable(BoxConstraints c) {
    final st = _state;
    final double w = c.maxWidth;
    final double h = c.maxHeight;
    final int leftSeat = _mySeat >= 0 ? (_mySeat + 2) % 3 : 0;
    final int rightSeat = _mySeat >= 0 ? (_mySeat + 1) % 3 : 1;

    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        Image.asset('assets/bg.png', fit: BoxFit.cover),
        // 顶部中间：底牌
        if (st != null && st.bottom.isNotEmpty && st.landlord != null)
          Positioned(
            top: h * 0.03,
            left: 0,
            right: 0,
            child: Center(child: _bottomRow(st.bottom, h)),
          ),
        // 左右对手
        Positioned(
          left: 10,
          top: h * 0.035,
          child: _opponent(leftSeat, st),
        ),
        Positioned(
          right: 10,
          top: h * 0.035,
          child: _opponent(rightSeat, st),
        ),
        // 对手出牌区
        Positioned(
          left: 10,
          top: h * 0.035 + 92,
          child: _playedBubble(leftSeat, h),
        ),
        Positioned(
          right: 10,
          top: h * 0.035 + 92,
          child: _playedBubble(rightSeat, h),
        ),
        // 中间：大厅菜单 / 局后结果
        if (st != null)
          Positioned(
            top: h * 0.30,
            left: 0,
            right: 0,
            child: Center(child: _centerMenu(st)),
          ),
        // 我（左下）
        if (st != null) Positioned(left: 10, bottom: 10, child: _meBadge(st)),
        // 手牌
        if (st != null)
          Positioned(
            left: 0,
            right: 0,
            bottom: 6,
            child: _handArea(st, w, h),
          ),
        // 操作按钮（右下）
        if (st != null)
          Positioned(right: 12, bottom: 10, child: _actionButtons(st)),
        // 右上：面板开关 / 离开
        Positioned(
          right: 70,
          top: h * 0.035,
          child: Row(
            children: <Widget>[
              _iconBtn(
                Icons.article_outlined,
                '记录',
                () => setState(() => _showPanel = !_showPanel),
              ),
              const SizedBox(width: 6),
              _iconBtn(Icons.logout_rounded, '离开', _confirmLeave),
            ],
          ),
        ),
        // 面板：日志 + 发言
        if (_showPanel)
          Positioned(
            left: 10,
            top: h * 0.035 + 96,
            width: math.min(240.0, w * 0.30),
            height: h * 0.42,
            child: _panel(),
          ),
      ],
    );
  }

  Widget _iconBtn(IconData icon, String tip, VoidCallback onTap) {
    return Tooltip(
      message: tip,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.black.withOpacity(0.42),
            border: Border.all(color: Colors.white30),
          ),
          child: Icon(icon, size: 18, color: Colors.white),
        ),
      ),
    );
  }

  Widget _tag(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        text,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 10,
          height: 1.3,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _opponent(int seatIdx, RoomState? st) {
    final SeatInfo? s = st?.seatAt(seatIdx);
    final bool isTurn = st != null && st.inGame && st.turn == seatIdx;
    final bool isLandlord = st != null && st.landlord == seatIdx;
    final int count = st?.handCount(seatIdx) ?? 0;
    const double size = 46;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Container(
          padding: const EdgeInsets.all(2.5),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.white.withOpacity(0.2),
            border: Border.all(
              color: isTurn ? const Color(0xFFFFC83D) : Colors.white60,
              width: isTurn ? 3 : 1.5,
            ),
            boxShadow: isTurn
                ? const <BoxShadow>[
                    BoxShadow(color: Color(0x99FFC83D), blurRadius: 10),
                  ]
                : null,
          ),
          child: SeatAvatar(seat: s, size: size),
        ),
        const SizedBox(height: 3),
        Container(
          constraints: const BoxConstraints(maxWidth: 96),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1.5),
          decoration: BoxDecoration(
            color: Colors.black.withOpacity(0.45),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            s == null ? '空位' : (s.name.isEmpty ? s.kindName : s.name),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(height: 2),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (isLandlord) ...<Widget>[
              _tag('地主', const Color(0xFFE65100)),
              const SizedBox(width: 4),
            ],
            if (s != null) _tag('剩 $count', const Color(0xFF1B5E20)),
            if (s != null && s.auto) ...<Widget>[
              const SizedBox(width: 4),
              _tag('托管', const Color(0xFF6A1B9A)),
            ],
          ],
        ),
      ],
    );
  }

  Widget _playedBubble(int seatIdx, double h) {
    final List<int>? cards = _lastCards[seatIdx];
    final bool passed = _lastPass[seatIdx] == true;
    if (!passed && (cards == null || cards.isEmpty)) {
      return const SizedBox.shrink();
    }
    final double ch = math.max(30.0, h * 0.115);
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.28),
        borderRadius: BorderRadius.circular(10),
      ),
      child: passed
          ? const Padding(
              padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              child: Text(
                '要不起',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            )
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                for (final int c in cards!)
                  Padding(
                    padding: const EdgeInsets.only(right: 2),
                    child: PlayingCard(card: c, height: ch),
                  ),
              ],
            ),
    );
  }

  Widget _bottomRow(List<int> bottom, double h) {
    final double ch = math.max(30.0, h * 0.12);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.35),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const Padding(
            padding: EdgeInsets.only(right: 6),
            child: Text(
              '底牌',
              style: TextStyle(color: Colors.white70, fontSize: 11),
            ),
          ),
          for (final int c in bottom)
            Padding(
              padding: const EdgeInsets.only(right: 2),
              child: PlayingCard(card: c, height: ch),
            ),
        ],
      ),
    );
  }

  Widget _menuBtn(String label, {VoidCallback? onTap, bool primary = false}) {
    final bool enabled = onTap != null;
    return GestureDetector(
      onTap: onTap,
      child: Opacity(
        opacity: enabled ? 1 : 0.45,
        child: Container(
          constraints: const BoxConstraints(minWidth: 84),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            gradient: primary
                ? const LinearGradient(
                    colors: <Color>[Color(0xFFFFD54F), Color(0xFFF9A825)],
                  )
                : null,
            color: primary ? null : Colors.white.withOpacity(0.16),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: primary ? const Color(0xFFFFF3C4) : Colors.white38,
              width: 1.2,
            ),
            boxShadow: enabled
                ? const <BoxShadow>[
                    BoxShadow(
                      color: Color(0x44000000),
                      blurRadius: 6,
                      offset: Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Text(
            label,
            style: TextStyle(
              color: primary ? const Color(0xFF3E2723) : Colors.white,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }

  Widget _centerMenu(RoomState st) {
    if (st.inGame) return const SizedBox.shrink();
    final int my = _mySeat;
    final bool seated =
        my >= 0 && st.seatAt(my) != null && st.seatAt(my)!.kind == 'human';
    final bool hasEmpty = st.hasEmptySeat;
    final bool hasAi = st.hasAi;
    final bool hasBot =
        st.seats.any((SeatInfo? s) => s != null && s.kind == 'bot');
    final bool over = st.roomPhase == 'over';

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (over)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              st.winner == 'landlord' ? '地主获胜' : '农民获胜',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 22,
                fontWeight: FontWeight.w800,
                shadows: <Shadow>[
                  Shadow(color: Colors.black54, blurRadius: 8),
                ],
              ),
            ),
          ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: Colors.black.withOpacity(0.38),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: Colors.white24),
          ),
          child: Wrap(
            spacing: 10,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: <Widget>[
              _menuBtn(
                '邀请AI',
                onTap: seated && hasEmpty && !hasAi
                    ? () => _send('invite.ai')
                    : null,
              ),
              _menuBtn(
                '邀请人机',
                onTap: seated && hasEmpty ? () => _send('invite.bot') : null,
              ),
              _menuBtn(
                '踢出人机',
                onTap: seated && hasBot ? () => _send('kick.bot') : null,
              ),
              _menuBtn('离开', onTap: _confirmLeave),
              _menuBtn(
                over ? '下一局' : '开始牌局',
                primary: true,
                onTap: seated ? () => _send('game.start') : null,
              ),
            ],
          ),
        ),
        if (!seated)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text(
              '观战中（可在面板里发言）',
              style: TextStyle(color: Colors.white70, fontSize: 12),
            ),
          ),
      ],
    );
  }

  Widget _meBadge(RoomState st) {
    final SeatInfo? s = _mySeat >= 0 ? st.seatAt(_mySeat) : null;
    final bool isLandlord = st.landlord == _mySeat;
    final bool isTurn = st.inGame && st.turn == _mySeat;
    final bool auto = s?.auto == true;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Container(
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: isTurn ? const Color(0xFFFFC83D) : Colors.white70,
              width: isTurn ? 3 : 1.5,
            ),
            boxShadow: isTurn
                ? const <BoxShadow>[
                    BoxShadow(color: Color(0x99FFC83D), blurRadius: 10),
                  ]
                : null,
          ),
          child: QqAvatar(qq: widget.qq, name: _myName, size: 40),
        ),
        const SizedBox(height: 3),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1.5),
          decoration: BoxDecoration(
            color: Colors.black.withOpacity(0.45),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            _mySeat < 0 ? '观战' : '我 · ${_myName.isEmpty ? widget.qq : _myName}',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        if (isLandlord || auto)
          Padding(
            padding: const EdgeInsets.only(top: 3),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                if (isLandlord) _tag('地主', const Color(0xFFE65100)),
                if (isLandlord && auto) const SizedBox(width: 4),
                if (auto) _tag('托管中', const Color(0xFF6A1B9A)),
              ],
            ),
          ),
      ],
    );
  }

  Widget _handArea(RoomState st, double w, double h) {
    final List<int>? hand = st.hand;
    if (hand == null) {
      return Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: Colors.black.withOpacity(0.4),
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Text(
            '观战中 · 点右上「记录」可看对局信息',
            style: TextStyle(color: Colors.white70, fontSize: 12),
          ),
        ),
      );
    }
    if (hand.isEmpty) {
      return Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: Colors.black.withOpacity(0.4),
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Text(
            '手牌已出完',
            style: TextStyle(color: Colors.white70, fontSize: 12),
          ),
        ),
      );
    }
    final List<int> cards = sortHand(hand).reversed.toList();
    final double cardH = math.min(96.0, h * 0.27);
    final double cardW = cardH * PlayingCard.aspect;
    final int n = cards.length;
    final double reserve = math.min(w * 0.30, 260.0);
    final double avail = math.max(cardW, w - reserve);
    final double step =
        n <= 1 ? 0.0 : math.min(cardW * 0.60, (avail - cardW) / (n - 1));
    final double total = cardW + step * (n - 1);
    final double lift = cardH * 0.16;

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: <Widget>[
        SizedBox(
          width: total,
          height: cardH + lift + 4,
          child: Stack(
            clipBehavior: Clip.none,
            children: <Widget>[
              for (int i = 0; i < n; i++)
                Positioned(
                  left: i * step,
                  bottom: 2,
                  child: PlayingCard(
                    card: cards[i],
                    height: cardH,
                    selected: _selected.contains(cards[i]),
                    onTap: () => _toggleCard(cards[i]),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _actBtn(String label, {VoidCallback? onTap, bool primary = false}) {
    final bool enabled = onTap != null;
    return GestureDetector(
      onTap: onTap,
      child: Opacity(
        opacity: enabled ? 1 : 0.45,
        child: Container(
          constraints: const BoxConstraints(minWidth: 92),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            gradient: primary
                ? const LinearGradient(
                    colors: <Color>[Color(0xFFFFD54F), Color(0xFFF9A825)],
                  )
                : null,
            color: primary ? null : Colors.black.withOpacity(0.5),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: primary ? const Color(0xFFFFF3C4) : Colors.white38,
              width: 1.2,
            ),
            boxShadow: enabled
                ? const <BoxShadow>[
                    BoxShadow(
                      color: Color(0x55000000),
                      blurRadius: 6,
                      offset: Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Text(
            label,
            style: TextStyle(
              color: primary ? const Color(0xFF3E2723) : Colors.white,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }

  Widget _actionButtons(RoomState st) {
    final int my = _mySeat;
    final SeatInfo? s = my >= 0 ? st.seatAt(my) : null;
    final bool seated = my >= 0 && s != null && s.kind == 'human';
    if (!seated) return const SizedBox.shrink();
    final LastPlay? last = st.last;
    final bool myTurn = st.turn == my;
    final bool meAuto = s.auto;

    final List<Widget> buttons = <Widget>[];
    if (meAuto && st.inGame) {
      buttons.add(
        _actBtn('接管座位', onTap: () => _send('takeover'), primary: true),
      );
    }
    if (!meAuto && st.roomPhase == 'bid' && myTurn) {
      buttons.add(
        _actBtn(
          '叫地主',
          onTap: () => _send('game.bid', {'call': true}),
          primary: true,
        ),
      );
      buttons.add(
        _actBtn('不叫', onTap: () => _send('game.bid', {'call': false})),
      );
    }
    if (!meAuto && st.roomPhase == 'play' && myTurn) {
      final bool canPass = last != null && last.seat != my;
      buttons.add(
        _actBtn('出牌', onTap: _selected.isEmpty ? null : _play, primary: true),
      );
      buttons.add(
        _actBtn('要不起', onTap: canPass ? () => _send('game.pass') : null),
      );
    }
    if (buttons.isEmpty) {
      if (!st.inGame) return const SizedBox.shrink();
      final SeatInfo? ts = st.turn != null ? st.seatAt(st.turn!) : null;
      final String who = ts?.name ?? '座位${st.turn ?? '—'}';
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: Colors.black.withOpacity(0.42),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          st.roomPhase == 'bid' ? '等 $who 叫地主…' : '轮到 $who 出牌…',
          style: const TextStyle(color: Colors.white, fontSize: 12),
        ),
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: buttons,
    );
  }

  Widget _panel() {
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.42),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white24),
      ),
      child: Column(
        children: <Widget>[
          Expanded(
            child: ListView.builder(
              controller: _scroll,
              itemCount: _lines.length,
              itemBuilder: (BuildContext context, int i) {
                final _Line l = _lines[i];
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 1),
                  child: Text(
                    l.text,
                    style: TextStyle(
                      fontSize: 11.5,
                      height: 1.25,
                      color: l.color,
                      fontWeight:
                          l.bold ? FontWeight.bold : FontWeight.normal,
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 4),
          Row(
            children: <Widget>[
              Expanded(
                child: TextField(
                  controller: _chatCtrl,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _chat(),
                  style: const TextStyle(color: Colors.white, fontSize: 12),
                  decoration: InputDecoration(
                    hintText: '牌桌发言…',
                    hintStyle: const TextStyle(
                      color: Colors.white54,
                      fontSize: 12,
                    ),
                    isDense: true,
                    filled: true,
                    fillColor: Colors.white.withOpacity(0.12),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              GestureDetector(
                onTap: _chat,
                child: Container(
                  padding: const EdgeInsets.all(7),
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: Color(0xFF3B6FD8),
                  ),
                  child: const Icon(
                    Icons.send_rounded,
                    size: 15,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
