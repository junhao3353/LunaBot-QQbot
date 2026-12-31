import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../client.dart';
import '../ddz_voice.dart';
import '../models.dart';
import '../play_fx.dart';
import '../widgets/played_cards.dart';
import '../widgets/playing_card.dart';
import '../widgets/seat_avatar.dart';

/// 牌桌页（横屏）：背景图 + 对手头像 + 桌面中央出牌/小菜单 + 底部手牌。
/// 聊天：右上输入框，消息以气泡形式从头像旁弹出；不再有聊天/日志面板。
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

/// 电脑窗口放大时，牌桌内容整体等比放大；手机/小窗口维持原来的尺寸。
/// 以 1280×720 为基准，取宽、高方向较小的倍率，保证控件不会只横着拉大。
double tableContentScale(double width, double height) {
  if (width <= 0 || height <= 0) return 1.0;
  return math.max(1.0, math.min(width / 1280.0, height / 720.0));
}

class _TablePageState extends State<TablePage> {
  static const String _kVoiceRoleKey = 'ddz_voice_role';
  static const String _kEasterUsedKey = 'ddz_easter_used';
  static const String _kEasterAvatar = 'assets/easter/gunmu.jpg';
  static const int _kVoiceMaxBytes = 1048576;
  static final Map<String, String> _voiceFileCache = <String, String>{};
  static final RegExp _kVoiceHash = RegExp(r'^[0-9a-f]{64}$');

  final DdzClient _client = DdzClient();
  StreamSubscription<Map<String, dynamic>>? _sub;
  final Completer<void> _prefsReady = Completer<void>();
  RoomState? _state;
  int _mySeat = -1;
  String _myName = '';
  String _status = '连接中…';
  bool _loggedIn = false;
  bool _connecting = false;
  String? _loginError;
  bool _authErr = false;
  bool _disposed = false;
  int _voiceRole = 1;

  final Set<int> _selected = <int>{};

  // 滑动选牌：手指/鼠标按住在一排牌上划过 → 划过的牌连续选中或取消（不用一张张点）
  bool _dragSelecting = false;
  bool _dragSelectAdd = true;
  int _dragLastIdx = -1;
  final Map<String, String> _bubbles = <String, String>{}; // qq -> 气泡文字
  final Map<String, Timer> _bubbleTimers = <String, Timer>{};
  String _notice = '';
  Timer? _noticeTimer;
  double _safeInset = 0;
  final Map<int, List<int>> _seatPlay = <int, List<int>>{}; // 座位 -> 最近一手牌
  final Map<int, int> _playSerial = <int, int>{}; // 每座位每出一手就换 key 重播落桌动画
  final TextEditingController _chatCtrl = TextEditingController();

  // 语音：人类角色用安装包内素材，AI 用服务端缓存下发；全部在一台播放器上排队。
  final AudioPlayer _voicePlayer = AudioPlayer();
  StreamSubscription<void>? _voiceCompleteSub;
  Completer<void>? _voiceWait;
  final List<Map<String, dynamic>> _voiceQueue = <Map<String, dynamic>>[];
  final Map<String, Completer<String?>> _voiceRequests =
      <String, Completer<String?>>{};
  final VoiceVariantPicker _voicePicker = VoiceVariantPicker();
  bool _voicePlaying = false;

  // 进桌彩蛋：安装后首次进桌才有 5% 机会，命中后播枪声并临时换下所有有人座位头像。
  final AudioPlayer _easterPlayer = AudioPlayer();
  StreamSubscription<void>? _easterCompleteSub;
  Timer? _easterTimer;
  bool _easterUsed = false;
  bool _easterRolledThisEntry = false;
  bool _easterActive = false;

  // 背景音乐：设置里可关（prefs: ddz_music）；三首依次播，第三首放完回到第一首无限循环
  final AudioPlayer _music = AudioPlayer();
  StreamSubscription<void>? _musicDone;
  StreamSubscription<Duration>? _musicDur;
  Timer? _bgmWatchdog;
  int _bgmGen = 0;
  bool _musicOn = true;
  int _bgmIdx = 0;
  static const List<String> _bgmTracks = <String>[
    'music/bgm1.mp3',
    'music/bgm2.mp3',
    'music/bgm3.mp3',
  ];

  @override
  void initState() {
    super.initState();
    SystemChrome.setPreferredOrientations(const <DeviceOrientation>[
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    _voiceCompleteSub = _voicePlayer.onPlayerComplete.listen((_) {
      final Completer<void>? wait = _voiceWait;
      if (wait != null && !wait.isCompleted) wait.complete();
    });
    _easterCompleteSub =
        _easterPlayer.onPlayerComplete.listen((_) => _endEasterEgg());
    unawaited(_prepareAuxAudio());
    _loadPrefs();
    _sub = _client.stream.listen(_onMessage);
    _connectAndLogin();
  }

  Future<void> _loadPrefs() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final double v = prefs.getDouble('ddz_safe') ?? 0.0;
      final bool musicOn = prefs.getBool('ddz_music') ?? true;
      final int role = normalizeVoiceRole(prefs.get(_kVoiceRoleKey));
      final bool easterUsed = prefs.getBool(_kEasterUsedKey) ?? false;
      if (!mounted) return;
      setState(() {
        _safeInset = v;
        _musicOn = musicOn;
        _voiceRole = role;
        _easterUsed = easterUsed;
        _bgmIdx = pickInitialBgmIndex(
          _bgmTracks.length,
          math.Random().nextInt(1 << 31),
        );
      });
      if (musicOn) _startMusic();
    } catch (_) {
    } finally {
      if (!_prefsReady.isCompleted) _prefsReady.complete();
    }
  }

  Future<void> _prepareAuxAudio() async {
    final AudioContext ctx =
        AudioContextConfig(focus: AudioContextConfigFocus.mixWithOthers)
            .build();
    for (final AudioPlayer p in <AudioPlayer>[_voicePlayer, _easterPlayer]) {
      try {
        await p.setReleaseMode(ReleaseMode.stop);
        await p.setAudioContext(ctx);
      } catch (_) {}
    }
  }

  void _startMusic() {
    if (_musicDone != null) return;
    _musicDone = _music.onPlayerComplete.listen((_) => _onBgmFinished());
    _musicDur = _music.onDurationChanged.listen(_armBgmWatchdog);
    _prepareMusic();
    _playBgm();
  }

  Future<void> _prepareMusic() async {
    try {
      // ReleaseMode.stop：播完不释放播放器，下一首直接能接着播（release 模式下 iOS 第二/三首后容易没声）
      await _music.setReleaseMode(ReleaseMode.stop);
      await _music.setAudioContext(AudioContext(
        iOS: AudioContextIOS(category: AVAudioSessionCategory.playback),
      ));
    } catch (_) {}
  }

  void _onBgmFinished() {
    if (!mounted || !_musicOn) return;
    _bgmWatchdog?.cancel();
    _bgmIdx = (_bgmIdx + 1) % _bgmTracks.length;
    _playBgm();
  }

  /// 兜底：个别系统播完不发 complete 事件，按歌曲时长 + 2 秒自己切到下一首
  void _armBgmWatchdog(Duration d) {
    _bgmWatchdog?.cancel();
    if (d <= Duration.zero) return;
    final int gen = _bgmGen;
    _bgmWatchdog = Timer(d + const Duration(seconds: 2), () {
      if (!mounted || !_musicOn || gen != _bgmGen) return;
      _onBgmFinished();
    });
  }

  Future<void> _playBgm() async {
    _bgmWatchdog?.cancel();
    final int gen = ++_bgmGen;
    try {
      try {
        await _music.stop();
      } catch (_) {}
      if (!mounted || !_musicOn || gen != _bgmGen) return;
      await _music.play(AssetSource(_bgmTracks[_bgmIdx]), volume: 0.45);
    } catch (_) {}
  }

  @override
  void dispose() {
    _disposed = true;
    _easterTimer?.cancel();
    _easterCompleteSub?.cancel();
    _voiceCompleteSub?.cancel();
    _voiceQueue.clear();
    for (final Completer<String?> c in _voiceRequests.values) {
      if (!c.isCompleted) c.complete(null);
    }
    _voiceRequests.clear();
    final Completer<void>? wait = _voiceWait;
    _voiceWait = null;
    if (wait != null && !wait.isCompleted) wait.complete();
    _voicePlayer.dispose();
    _easterPlayer.dispose();
    _sub?.cancel();
    _noticeTimer?.cancel();
    for (final Timer t in _bubbleTimers.values) {
      t.cancel();
    }
    _bgmWatchdog?.cancel();
    _musicDur?.cancel();
    _musicDone?.cancel();
    _music.dispose();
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
    await _prefsReady.future;
    if (!mounted) return;
    _client.login(
      widget.qq,
      widget.password,
      voiceRole: normalizeVoiceRole(_voiceRole),
    );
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

  /// 系统提示：短暂显示在桌面中央偏上的位置。
  void _flash(String text) {
    if (!mounted || text.isEmpty) return;
    _noticeTimer?.cancel();
    setState(() => _notice = text);
    _noticeTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _notice = '');
    });
  }

  // ---------- 牌桌语音 ----------
  void _enqueueLocalVoice(String asset) {
    if (_disposed) return;
    _voiceQueue.add(<String, dynamic>{'asset': asset});
    unawaited(_drainVoiceQueue());
  }

  void _playHumanVoice(String kind, int seat, {bool? call, String? combo}) {
    final SeatInfo? s = _state?.seatAt(seat);
    if (s == null) return;
    final String? category = humanVoiceCategory(
      s.kind,
      action: kind,
      call: call,
      combo: combo,
    );
    if (category == null) return;
    final String? clip = _voicePicker.next(s.voiceRole, category);
    if (clip != null) _enqueueLocalVoice(clip);
  }

  void _onVoicePlay(Map<String, dynamic> d) {
    final String hash = '${d['hash'] ?? ''}';
    final int size = (d['size'] as num?)?.toInt() ?? 0;
    if (_disposed || !_kVoiceHash.hasMatch(hash)) return;
    if (size <= 0 || size > _kVoiceMaxBytes) return;
    _voiceQueue.add(<String, dynamic>{'hash': hash, 'size': size});
    unawaited(_drainVoiceQueue());
  }

  Future<String?> _ensureVoiceFile(String hash, int size) async {
    final String? cached = _voiceFileCache[hash];
    if (cached != null) {
      final File f = File(cached);
      if (await f.exists() && await f.length() == size) return cached;
      _voiceFileCache.remove(hash);
    }
    if (_disposed) return null;
    final Completer<String?> c = Completer<String?>();
    _voiceRequests[hash] = c;
    _send('voice.get', <String, dynamic>{'hash': hash});
    try {
      final String? path = await c.future.timeout(const Duration(seconds: 20));
      if (path == null) return null;
      final File f = File(path);
      if (!await f.exists() || await f.length() != size) return null;
      return path;
    } on TimeoutException {
      return null;
    } finally {
      if (identical(_voiceRequests[hash], c)) _voiceRequests.remove(hash);
    }
  }

  Future<void> _acceptVoiceData(Map<String, dynamic> d) async {
    final String hash = '${d['hash'] ?? ''}';
    final Completer<String?>? pending = _voiceRequests[hash];
    if (pending == null) return;
    String? tmp;
    try {
      if (!_kVoiceHash.hasMatch(hash)) throw const FormatException('bad hash');
      final List<int> bytes = base64Decode('${d['data'] ?? ''}');
      if (bytes.isEmpty || bytes.length > _kVoiceMaxBytes) {
        throw const FormatException('bad voice size');
      }
      final Directory dir = Directory(
        '${Directory.systemTemp.path}${Platform.pathSeparator}ddz_voice_cache',
      );
      await dir.create(recursive: true);
      final String path = '${dir.path}${Platform.pathSeparator}$hash.mp3';
      tmp = '$path.${DateTime.now().microsecondsSinceEpoch}.tmp';
      await File(tmp).writeAsBytes(bytes, flush: true);
      final File out = File(path);
      if (await out.exists()) await out.delete();
      await File(tmp).rename(path);
      tmp = null;
      _voiceFileCache[hash] = path;
      if (!pending.isCompleted) pending.complete(path);
    } catch (_) {
      if (tmp != null) {
        try {
          await File(tmp).delete();
        } catch (_) {}
      }
      if (!pending.isCompleted) pending.complete(null);
    }
  }

  Future<void> _drainVoiceQueue() async {
    if (_voicePlaying || _disposed) return;
    _voicePlaying = true;
    try {
      while (!_disposed && mounted && _voiceQueue.isNotEmpty) {
        final Map<String, dynamic> item = _voiceQueue.removeAt(0);
        final Completer<void> wait = Completer<void>();
        _voiceWait = wait;
        try {
          await _voicePlayer.stop();
          if (item['asset'] != null) {
            await _voicePlayer.play(
              AssetSource('${item['asset']}'),
              volume: 1.0,
            );
            await wait.future.timeout(const Duration(seconds: 32));
          } else {
            final String hash = '${item['hash']}';
            final int size = item['size'] as int;
            final String? path = await _ensureVoiceFile(hash, size);
            if (path == null) continue;
            await _voicePlayer.play(DeviceFileSource(path), volume: 1.0);
            final int secs = math.max(15, math.min(240, (size / 4000).ceil()));
            await wait.future.timeout(Duration(seconds: secs));
          }
        } on TimeoutException {
          try {
            await _voicePlayer.stop();
          } catch (_) {}
        } catch (_) {
          try {
            await _voicePlayer.stop();
          } catch (_) {}
        } finally {
          if (identical(_voiceWait, wait)) _voiceWait = null;
        }
      }
    } finally {
      _voicePlaying = false;
    }
  }

  // ---------- 进桌一次性彩蛋 ----------
  void _rollEasterEggOnce() {
    if (_easterRolledThisEntry) return;
    _easterRolledThisEntry = true;
    final bool hit = shouldTriggerEasterEgg(
      alreadyUsed: _easterUsed,
      roll: math.Random().nextInt(100),
    );
    if (!hit) return;
    _easterUsed = true;
    if (mounted) setState(() => _easterActive = true);
    unawaited(_saveEasterUsed());
    unawaited(_playEasterAudio());
  }

  Future<void> _saveEasterUsed() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_kEasterUsedKey, true);
    } catch (_) {}
  }

  Future<void> _playEasterAudio() async {
    _easterTimer?.cancel();
    // 正常由播放完成事件收起头像；个别系统不发完成事件时，90 秒兜底恢复。
    _easterTimer = Timer(const Duration(seconds: 90), _endEasterEgg);
    try {
      await _easterPlayer.play(AssetSource('easter/gunmu.mp3'), volume: 1.0);
    } catch (_) {}
  }

  void _endEasterEgg() {
    _easterTimer?.cancel();
    _easterTimer = null;
    if (!_disposed && mounted && _easterActive) {
      setState(() => _easterActive = false);
    }
  }

  /// 头像旁的气泡（聊天 / 要不起 / 叫地主 等），几秒后自动消失。
  void _setBubble(String key, String text, {int seconds = 4}) {
    if (key.isEmpty) return;
    _bubbleTimers.remove(key)?.cancel();
    if (!mounted) return;
    setState(() => _bubbles[key] = text);
    _bubbleTimers[key] = Timer(Duration(seconds: seconds), () {
      if (!mounted) return;
      setState(() => _bubbles.remove(key));
    });
  }

  void _clearBubble(String key) {
    if (key.isEmpty) return;
    _bubbleTimers.remove(key)?.cancel();
    if (!mounted) return;
    if (_bubbles.containsKey(key)) setState(() => _bubbles.remove(key));
  }

  // 叫地主 / 不叫 / 要不起 这类「状态气泡」：别盖掉 / 别清掉刚发的聊天文字
  static const Set<String> _kStatusBubbles = <String>{'叫地主！', '不叫', '要不起'};

  void _clearStatusBubble(String key) {
    if (key.isEmpty) return;
    final String? cur = _bubbles[key];
    if (cur != null && _kStatusBubbles.contains(cur)) _clearBubble(key);
  }

  void _statusBubble(String key, String text, {int seconds = 2}) {
    if (key.isEmpty) return;
    final String? cur = _bubbles[key];
    if (cur != null && !_kStatusBubbles.contains(cur)) return; // 聊天气泡优先，不被状态盖掉
    _setBubble(key, text, seconds: seconds);
  }

  String _seatName(int seat) {
    final SeatInfo? s = _state?.seatAt(seat);
    if (s == null) return '座位$seat';
    if (seat == _mySeat) return '你';
    return s.name.isEmpty ? '座位$seat' : s.name;
  }

  String _seatQq(int seat) => _state?.seatAt(seat)?.qq ?? '';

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
        _flash('登录成功：$_myName');
        _rollEasterEggOnce();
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
        break;
      case 'room.joined':
        _mySeat = (data['seat'] as num?)?.toInt() ?? -1;
        if (_mySeat >= 0) {
          _flash('你已入座：座位 $_mySeat');
        } else {
          _flash('牌桌已满，你是观战（能看所有人的牌，可发言）');
        }
        if (mounted) setState(() {});
        break;
      case 'room.state':
        final RoomState st = RoomState.fromJson(data);
        setState(() {
          _state = st;
          final List<int>? hand = st.hand;
          if (hand != null) {
            _selected.removeWhere((int c) => !hand.contains(c));
          } else {
            _selected.clear();
          }
          if (st.last == null) _seatPlay.clear();
        });
        break;
      case 'event':
        _onEvent(data);
        break;
      case 'chat':
        final String qq = '${data['qq'] ?? ''}';
        final String text = '${data['text'] ?? ''}';
        if (text.isNotEmpty) _setBubble(qq, text);
        break;
      case 'voice.play':
        _onVoicePlay(data);
        break;
      case 'voice.data':
        unawaited(_acceptVoiceData(data));
        break;
      case 'voice.missing':
        final Completer<String?>? pending =
            _voiceRequests['${data['hash'] ?? ''}'];
        if (pending != null && !pending.isCompleted) pending.complete(null);
        break;
      case 'invite.pending':
        _flash(
            '已发邀请，等 AI 回应…（第 ${data['invited_before'] ?? data['count'] ?? 1} 次）');
        break;
      case 'invite.result':
        if (data['ok'] == true || data['accepted'] == true) {
          _flash('AI 接受了邀请，进桌了');
        } else {
          _flash('邀请未成功：${data['error'] ?? 'AI 没接受'}');
        }
        break;
      case 'game.result':
        final String w = data['winner'] == 'landlord' ? '地主' : '农民';
        _flash('本局结束：$w 赢');
        break;
      case 'takeover.result':
        _flash(data['ok'] == true ? '接管座位成功' : '接管失败（你不在托管中）');
        break;
      case 'error':
        final String err = '${data['error'] ?? ''}';
        _flash('错误：$err');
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
        _bubbles.clear();
        for (final Timer t in _bubbleTimers.values) {
          t.cancel();
        }
        _bubbleTimers.clear();
        _seatPlay.clear();
        _flash('新一局开始');
        break;
      case 'bid':
        final int seat = (d['seat'] as num?)?.toInt() ?? -1;
        final bool call = d['call'] == true;
        if (seat >= 0) {
          _statusBubble(_seatQq(seat), call ? '叫地主！' : '不叫');
          _playHumanVoice('bid', seat, call: call);
        }
        break;
      case 'landlord':
        _flash('地主是 ${_seatName((d['seat'] as num?)?.toInt() ?? -1)}');
        break;
      case 'redeal':
        _seatPlay.clear();
        _flash('三家都不叫，重新发牌');
        break;
      case 'play':
        final int seat = (d['seat'] as num?)?.toInt() ?? -1;
        final List<int> cards = ((d['cards'] as List?) ?? const <Object?>[])
            .map((e) => (e as num).toInt())
            .toList();
        if (seat >= 0) {
          _clearStatusBubble(_seatQq(seat));
          _seatPlay[seat] = cards;
          _playSerial[seat] = (_playSerial[seat] ?? 0) + 1;
          _playHumanVoice('play', seat, combo: '${d['combo'] ?? ''}');
        }
        break;
      case 'pass':
        final int seat = (d['seat'] as num?)?.toInt() ?? -1;
        if (seat >= 0) {
          _statusBubble(_seatQq(seat), '要不起');
          _seatPlay.remove(seat);
          _playHumanVoice('pass', seat);
        }
        break;
      case 'auto_takeover':
        _flash('${_seatName((d['seat'] as num?)?.toInt() ?? -1)} 超时，人机代打');
        break;
      case 'takeover':
        _flash('${_seatName((d['seat'] as num?)?.toInt() ?? -1)} 接管了座位');
        break;
      case 'bot_join':
        _flash('${d['name'] ?? '人机'} 进桌（座位${d['seat']}）');
        break;
      case 'bot_kick':
        _flash('人机离桌（座位${d['seat']}）');
        break;
      case 'invite_accept':
        _flash('AI 进桌了（座位${d['seat']}）');
        break;
      case 'ai_leave':
        _flash('${d['name'] ?? 'AI'} 离开牌桌了（房间 5 分钟没有真人）');
        break;
      default:
        break;
    }
    if (mounted) setState(() {});
  }

  // ---------- 操作 ----------
  void _play() {
    if (_selected.isEmpty) return;
    final List<int> cards = _selected.toList()..sort();
    _send('game.play', {'cards': cards});
  }

  void _chat() {
    final String text = _chatCtrl.text.trim();
    if (text.isEmpty) return;
    _send('chat', {'text': text});
    _chatCtrl.clear();
  }

  void _toggleCard(int c) {
    setState(() {
      if (!_selected.remove(c)) _selected.add(c);
    });
  }

  void _endDragSelect() {
    if (!_dragSelecting) return;
    setState(() {
      _dragSelecting = false;
      _dragLastIdx = -1;
    });
  }

  Future<void> _confirmLeave() async {
    final bool? ok = await showDialog<bool>(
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
              'Lunabot',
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
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        Image.asset('assets/bg.png', fit: BoxFit.cover),
        Padding(
          padding: EdgeInsets.all(_safeInset),
          child: LayoutBuilder(
            builder: (BuildContext context, BoxConstraints c2) {
              final double w = c2.maxWidth;
              final double h = c2.maxHeight;
              final double scale = tableContentScale(w, h);
              final double logicalW = w / scale;
              final double logicalH = h / scale;
              // FittedBox 同时缩放手牌、出牌、头像、文字和所有按钮，并正确转换点击坐标。
              // 背景图仍在实际窗口里 cover 铺满，不参与缩放，因此拉伸窗口不会留黑边。
              return FittedBox(
                fit: BoxFit.fill,
                alignment: Alignment.topLeft,
                child: SizedBox(
                  width: logicalW,
                  height: logicalH,
                  child: _tableContent(logicalW, logicalH),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _tableContent(double w, double h) {
    final RoomState? st = _state;
    final int leftSeat = _mySeat >= 0 ? (_mySeat + 2) % 3 : 0;
    final int rightSeat = _mySeat >= 0 ? (_mySeat + 1) % 3 : 1;
    final int bottomSeat = _mySeat >= 0 ? _mySeat : 2;
    final double oppPlayH = math.min(118.0, h * 0.24);
    final double myPlayH = math.min(132.0, h * 0.24);
    final double handCardH = math.min(132.0, h * 0.33);
    final double handBlock = handCardH * 1.20 + 8;
    const double oppCardTop = 138; // 对手出牌：放在气泡下方（气泡在 top:92），避免和消息重叠
    final double oppInset = math.max(40.0, w * 0.075); // 对手出牌往中间靠（不再贴边），右侧对称
    final double oppCardMaxW = w * 0.20;

    return Stack(
      clipBehavior: Clip.none,
      children: <Widget>[
        // 顶部中间：底牌
        if (st != null && st.bottom.isNotEmpty && st.landlord != null)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: Center(child: _bottomRow(st.bottom, h)),
          ),
        // 左右对手
        Positioned(left: 0, top: 0, child: _opponent(leftSeat, st)),
        Positioned(right: 0, top: 0, child: _opponent(rightSeat, st)),
        // 各座位最近出的一手牌（靠近本人位置，放大显示）
        if (st != null && st.inGame) ...<Widget>[
          if (_playOf(st, leftSeat) != null)
            Positioned(
              left: oppInset,
              top: oppCardTop,
              child: IgnorePointer(
                child: _playedCards(
                  _playOf(st, leftSeat)!,
                  oppPlayH,
                  oppCardMaxW,
                  leftSeat,
                ),
              ),
            ),
          if (_playOf(st, rightSeat) != null)
            Positioned(
              right: oppInset,
              top: oppCardTop,
              child: IgnorePointer(
                child: _playedCards(
                  _playOf(st, rightSeat)!,
                  oppPlayH,
                  oppCardMaxW,
                  rightSeat,
                ),
              ),
            ),
          if (_playOf(st, bottomSeat) != null)
            Positioned(
              left: 0,
              right: 0,
              bottom: handBlock + 4,
              child: Center(
                child: IgnorePointer(
                  child: _playedCards(
                    _playOf(st, bottomSeat)!,
                    myPlayH,
                    w * 0.42,
                    bottomSeat,
                  ),
                ),
              ),
            ),
        ],
        // 中央：非对局时显示小菜单（对局中桌面中央不放牌）
        if (st != null && !st.inGame)
          Positioned.fill(child: Center(child: _centerMenu(st))),
        // 系统提示（顶部中间，底牌下方）
        if (_notice.isNotEmpty)
          Positioned(
            left: 0,
            right: 0,
            top: 56,
            child: Center(child: _noticePill(_notice)),
          ),
        // 我（左下）；观战时左下显示 2 号座位的玩家
        if (st != null)
          Positioned(
            left: 0,
            bottom: 0,
            child: _mySeat >= 0 ? _meBadge(st) : _opponent(bottomSeat, st),
          ),
        // 手牌
        if (st != null)
          Positioned(
            left: 0,
            right: 0,
            bottom: 4,
            child: _handArea(st, w, h),
          ),
        // 操作按钮（右下）
        if (st != null)
          Positioned(right: 0, bottom: 2, child: _actionButtons(st)),
        // 右上：聊天输入框 + 离开
        Positioned(right: 62, top: 0, child: _topRight(w)),
        // 观战席（有观战者时显示在顶部左侧、左对手头像与底牌之间的空位，观战者的发言从观战席冒出来）
        if (st != null && st.observers.isNotEmpty)
          Positioned(
            left: 96,
            top: 2,
            child: SizedBox(
              width: math.min(220.0, math.max(110.0, w * 0.22)),
              child: _observerArea(st, w),
            ),
          ),
        // 气泡消息画在最上层，避免被输入框/按钮/手牌盖住
        if (st != null) ..._allBubbles(st, leftSeat, rightSeat),
      ],
    );
  }

  List<int>? _playOf(RoomState st, int seat) {
    final List<int>? mine = _seatPlay[seat];
    if (mine != null) return mine;
    final LastPlay? last = st.last;
    if (last != null && last.seat == seat && last.cards.isNotEmpty) {
      return last.cards;
    }
    return null;
  }

  /// 一组出的牌：叠放显示，近座位位置放大；换座位出牌序号时重播落桌动画。
  Widget _playedCards(List<int> cards, double ch, double maxW, int seat) {
    return PlayedCards(
      key: ValueKey<String>('played-$seat-${_playSerial[seat] ?? 0}'),
      cards: cards,
      height: ch,
      maxWidth: maxW,
    );
  }

  Widget _iconBtn(IconData icon, String tip, VoidCallback onTap) {
    return Tooltip(
      message: tip,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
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
    const double size = 44;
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
          child: SeatAvatar(
            seat: s,
            size: size,
            overrideAsset: _easterActive ? _kEasterAvatar : null,
          ),
        ),
        const SizedBox(height: 3),
        Container(
          constraints: const BoxConstraints(maxWidth: 90),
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

  Widget _bubbleBox(String text) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 150),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.93),
          borderRadius: BorderRadius.circular(12),
          boxShadow: const <BoxShadow>[
            BoxShadow(color: Color(0x33000000), blurRadius: 4),
          ],
        ),
        child: Text(
          text,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: Color(0xFF1B1F24),
            fontSize: 12,
            height: 1.25,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  List<Widget> _allBubbles(RoomState st, int leftSeat, int rightSeat) {
    final List<Widget> out = <Widget>[];
    final String lq = st.seatAt(leftSeat)?.qq ?? '';
    final String rq = st.seatAt(rightSeat)?.qq ?? '';
    final int bottomSeat = _mySeat >= 0 ? _mySeat : 2;
    final String mq =
        st.seatAt(bottomSeat)?.qq ?? (_mySeat >= 0 ? widget.qq : '');
    // 气泡放在各自头像下方（对手）/ 上方（自己），并限制在安全区内，
    // 不再压到右上角输入框和离开按钮。
    if (lq.isNotEmpty && _bubbles.containsKey(lq)) {
      out.add(Positioned(left: 14, top: 92, child: _bubbleBox(_bubbles[lq]!)));
    }
    if (rq.isNotEmpty && _bubbles.containsKey(rq)) {
      out.add(Positioned(right: 14, top: 92, child: _bubbleBox(_bubbles[rq]!)));
    }
    if (mq.isNotEmpty && _bubbles.containsKey(mq)) {
      out.add(
          Positioned(left: 4, bottom: 88, child: _bubbleBox(_bubbles[mq]!)));
    }
    return out;
  }

  /// 观战席：所有观战者的头像 + 昵称（顶部左侧空位）；观战者的发言气泡从这里冒出来。
  Widget _observerArea(RoomState st, double w) {
    final List<Map<String, dynamic>> obs = st.observers;
    if (obs.isEmpty) return const SizedBox.shrink();
    final double maxW = math.max(110.0, w * 0.22);
    final List<Widget> items = <Widget>[];
    for (final Map<String, dynamic> o in obs) {
      final String qq = '${o['qq'] ?? ''}';
      final String nm = '${o['name'] ?? qq}';
      final bool mine = qq.isNotEmpty && qq == widget.qq;
      items.add(Padding(
        padding: const EdgeInsets.only(left: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            QqAvatar(qq: qq, name: nm, size: 18),
            const SizedBox(width: 3),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 64),
              child: Text(
                mine ? '$nm(你)' : nm,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ));
    }
    final List<Widget> bubbles = <Widget>[];
    for (final Map<String, dynamic> o in obs) {
      final String qq = '${o['qq'] ?? ''}';
      final String? b = _bubbles[qq];
      if (b == null) continue;
      bubbles.add(Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            QqAvatar(qq: qq, name: '${o['name'] ?? qq}', size: 20),
            const SizedBox(width: 4),
            Flexible(child: _bubbleBox(b)),
          ],
        ),
      ));
      if (bubbles.length >= 2) break;
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxW),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.black.withOpacity(0.38),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white24),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  const Text(
                    '观战席',
                    style: TextStyle(
                      color: Colors.white70,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  ...items,
                ],
              ),
            ),
          ),
        ),
        ...bubbles,
      ],
    );
  }

  Widget _noticePill(String text) {
    return IgnorePointer(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        decoration: BoxDecoration(
          color: Colors.black.withOpacity(0.5),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          text,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  Widget _bottomRow(List<int> bottom, double h) {
    final double ch = math.max(28.0, h * 0.105);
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

  /// 桌面中央的小按钮（大厅/局后）。
  Widget _menuBtn(String label, {VoidCallback? onTap, bool primary = false}) {
    final bool enabled = onTap != null;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Opacity(
        opacity: enabled ? 1 : 0.45,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: primary
                ? const Color(0xFFF9A825)
                : Colors.black.withOpacity(0.42),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: primary ? const Color(0xFFFFF3C4) : Colors.white38,
              width: 1,
            ),
            boxShadow: enabled
                ? const <BoxShadow>[
                    BoxShadow(
                      color: Color(0x44000000),
                      blurRadius: 4,
                      offset: Offset(0, 1),
                    ),
                  ]
                : null,
          ),
          child: Text(
            label,
            style: TextStyle(
              color: primary ? const Color(0xFF3E2723) : Colors.white,
              fontSize: 12.5,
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
                fontSize: 18,
                fontWeight: FontWeight.w800,
                shadows: <Shadow>[Shadow(color: Colors.black54, blurRadius: 8)],
              ),
            ),
          ),
        Wrap(
          spacing: 8,
          runSpacing: 6,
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
        if (!seated)
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Text(
              '观战中（可在右上输入框发言）',
              style: TextStyle(color: Colors.white70, fontSize: 11),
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
          child: _easterActive && _mySeat >= 0
              ? ClipOval(
                  child: Image.asset(
                    _kEasterAvatar,
                    width: 36,
                    height: 36,
                    fit: BoxFit.cover,
                  ),
                )
              : QqAvatar(qq: widget.qq, name: _myName, size: 36),
        ),
        const SizedBox(height: 3),
        Container(
          constraints: const BoxConstraints(maxWidth: 76),
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1.5),
          decoration: BoxDecoration(
            color: Colors.black.withOpacity(0.45),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            _mySeat < 0 ? '观战' : (_myName.isEmpty ? widget.qq : _myName),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 10.5,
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
            '观战中 · 可看所有人的牌',
            style: TextStyle(color: Colors.white70, fontSize: 11),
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
    final List<int> cards = sortHand(hand);
    final double cardH = math.min(132.0, h * 0.33);
    final double cardW = cardH * PlayingCard.aspect;
    final int n = cards.length;
    final double avail = math.max(cardW, w - 78 - 108);
    final double step =
        n <= 1 ? 0.0 : math.min(cardW * 0.60, (avail - cardW) / (n - 1));
    final double total = cardW + step * (n - 1);
    // 牌面横坐标 → 牌的下标（后面的牌叠在前面，取最上层的那张）
    int idxAt(double dx) {
      if (n <= 0) return -1;
      if (dx < 0) return 0;
      if (dx > total) return n - 1;
      if (n == 1 || step <= 0) return 0;
      return (dx / step).floor().clamp(0, n - 1);
    }

    void applyDragTo(int i) {
      if (i < 0 || i >= n) return;
      if (_dragSelectAdd) {
        _selected.add(cards[i]);
      } else {
        _selected.remove(cards[i]);
      }
    }

    return Padding(
      padding: const EdgeInsets.only(left: 78, right: 108),
      child: Center(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onPanStart: (DragStartDetails d) {
            final int i = idxAt(d.localPosition.dx);
            if (i < 0) return;
            setState(() {
              _dragSelecting = true;
              // 起点那张已选中 → 划过时取消；未选中 → 划过时选中
              _dragSelectAdd = !_selected.contains(cards[i]);
              _dragLastIdx = i;
              applyDragTo(i);
            });
          },
          onPanUpdate: (DragUpdateDetails d) {
            if (!_dragSelecting) return;
            final int i = idxAt(d.localPosition.dx);
            if (i < 0 || i == _dragLastIdx) return;
            setState(() {
              final int from = math.min(_dragLastIdx, i);
              final int to = math.max(_dragLastIdx, i);
              for (int k = from; k <= to; k++) {
                applyDragTo(k);
              }
              _dragLastIdx = i;
            });
          },
          onPanEnd: (DragEndDetails _) => _endDragSelect(),
          onPanCancel: _endDragSelect,
          child: SizedBox(
            width: total,
            height:
                cardH * (1 + PlayingCard.liftRatio + PlayingCard.bobRatio) + 6,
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
        ),
      ),
    );
  }

  Widget _actBtn(String label, {VoidCallback? onTap, bool primary = false}) {
    final bool enabled = onTap != null;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Opacity(
        opacity: enabled ? 1 : 0.45,
        child: Container(
          constraints: const BoxConstraints(minWidth: 88),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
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
      children: <Widget>[
        for (int i = 0; i < buttons.length; i++) ...<Widget>[
          if (i > 0) const SizedBox(height: 6),
          buttons[i],
        ],
      ],
    );
  }

  /// 右上：聊天输入框（原来「记录」按钮的位置）+ 离开按钮。
  Widget _topRight(double w) {
    final double inputW = math.min(190.0, math.max(110.0, w * 0.22));
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Container(
          width: inputW,
          height: 32,
          decoration: BoxDecoration(
            color: Colors.black.withOpacity(0.42),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white30),
          ),
          child: Row(
            children: <Widget>[
              Expanded(
                child: TextField(
                  controller: _chatCtrl,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _chat(),
                  style: const TextStyle(color: Colors.white, fontSize: 12),
                  decoration: const InputDecoration(
                    hintText: '牌桌发言…',
                    hintStyle: TextStyle(color: Colors.white54, fontSize: 12),
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    border: InputBorder.none,
                  ),
                ),
              ),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _chat,
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 8, vertical: 7),
                  child: Icon(
                    Icons.send_rounded,
                    size: 15,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 6),
        _iconBtn(Icons.logout_rounded, '离开', _confirmLeave),
      ],
    );
  }
}
