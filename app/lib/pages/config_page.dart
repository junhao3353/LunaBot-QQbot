import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../app_info.dart';
import '../client.dart';
import '../ddz_voice.dart';
import '../time_greeting.dart';
import '../widgets/confirm_button.dart';
import '../widgets/seat_avatar.dart';
import '../widgets/shake_widget.dart';
import 'table_page.dart';

enum _Stage { config, login, welcome, home }

/// 启动页：配置服务器 → 登录 → 头像飞向星星 → 首页（斗地主卡片）。
class ConfigPage extends StatefulWidget {
  const ConfigPage({super.key});

  @override
  State<ConfigPage> createState() => _ConfigPageState();
}

class _ConfigPageState extends State<ConfigPage> with TickerProviderStateMixin {
  final DdzClient _client = DdzClient();
  StreamSubscription<Map<String, dynamic>>? _sub;
  Timer? _loginTimer;
  Timer? _greetingTimer;

  final TextEditingController _urlCtrl = TextEditingController();
  final TextEditingController _qqCtrl = TextEditingController();
  final TextEditingController _pwCtrl = TextEditingController();
  bool _obscure = true;
  bool _obscureUrl = true;

  final GlobalKey _stackKey = GlobalKey();
  final GlobalKey _btnKey = GlobalKey();
  final GlobalKey _starKey = GlobalKey();

  late final AnimationController _slideCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 380),
  );
  late final AnimationController _flyCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1150),
  );
  late final AnimationController _cardCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 620),
  );

  _Stage _stage = _Stage.config;
  bool _busy = false;
  bool _closedByErr = false;
  bool _closingQuietly = false;
  String? _error;
  int _shakeConfig = 0;
  int _shakeLogin = 0;

  bool _avatarLanded = false;
  double _safeInset = 0;
  bool _musicOn = true;
  int _voiceRole = 1;
  Offset? _btnCenter;
  Offset? _starCenter;
  double _btnSize = 66;
  static const double _starSize = 56;
  int _measureTries = 0;

  String _name = '';
  String _qq = '';
  String _serverUrl = '';

  @override
  void initState() {
    super.initState();
    _sub = _client.stream.listen(_onMessage);
    _slideCtrl.addListener(_onAnimTick);
    _flyCtrl.addListener(_onAnimTick);
    _cardCtrl.addListener(_onAnimTick);
    _flyCtrl.addStatusListener(_onFlyStatus);
    _cardCtrl.addStatusListener(_onCardStatus);
    _scheduleGreetingRefresh();
    _restoreAndAutoConnect();
  }

  @override
  void dispose() {
    _loginTimer?.cancel();
    _greetingTimer?.cancel();
    _sub?.cancel();
    _client.dispose();
    _urlCtrl.dispose();
    _qqCtrl.dispose();
    _pwCtrl.dispose();
    _slideCtrl.dispose();
    _flyCtrl.dispose();
    _cardCtrl.dispose();
    super.dispose();
  }

  void _onAnimTick() {
    if (mounted) setState(() {});
  }

  void _scheduleGreetingRefresh() {
    _greetingTimer?.cancel();
    final Duration wait = untilNextGreetingRefresh(DateTime.now());
    _greetingTimer = Timer(wait + const Duration(milliseconds: 200), () {
      if (!mounted) return;
      setState(() {});
      _scheduleGreetingRefresh();
    });
  }

  // ---------- 地址与连接 ----------
  String _normalizeUrl(String raw) {
    var s = raw.trim();
    if (s.isEmpty) return '';
    if (!s.startsWith('ws://') && !s.startsWith('wss://')) {
      s = 'ws://$s';
    }
    final String rest = s.substring(s.indexOf('://') + 3);
    if (!rest.contains(':') && !rest.contains('/')) {
      s = '$s:7010';
    }
    return s;
  }

  Future<bool> _connect(String raw) async {
    final String url = _normalizeUrl(raw);
    if (url.isEmpty) return false;
    try {
      await _client.connect(url);
      _serverUrl = url;
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _restoreAndAutoConnect() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final String url = (prefs.getString('ddz_url') ?? '').trim();
    final String qq = prefs.getString('ddz_qq') ?? '';
    final String pw = prefs.getString('ddz_pw') ?? '';
    if (!mounted) return;
    _urlCtrl.text = url;
    _qqCtrl.text = qq;
    _pwCtrl.text = pw;
    setState(() {
      _safeInset = prefs.getDouble('ddz_safe') ?? 0.0;
      _musicOn = prefs.getBool('ddz_music') ?? true;
      _voiceRole = normalizeVoiceRole(prefs.get('ddz_voice_role'));
    });
    if (url.isEmpty) return;

    setState(() {
      _busy = true;
      _error = null;
    });
    final bool ok = await _connect(url);
    if (!mounted) return;
    if (!ok) {
      setState(() {
        _busy = false;
        _error = '连接服务器失败，请检查地址';
        _shakeConfig++;
      });
      return;
    }
    setState(() {
      _busy = false;
      _stage = _Stage.login;
      _error = null;
    });
    _slideCtrl.value = 1;
    if (qq.isNotEmpty && pw.isNotEmpty) {
      _submitLogin();
    }
  }

  // ---------- 确认按钮 ----------
  void _onConfirm() {
    if (_busy) return;
    if (_stage == _Stage.config) {
      _submitConfig();
    } else if (_stage == _Stage.login) {
      _submitLogin();
    }
  }

  Future<void> _submitConfig() async {
    final String url = _normalizeUrl(_urlCtrl.text);
    if (url.isEmpty) {
      setState(() {
        _error = '请输入服务器地址';
        _shakeConfig++;
      });
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final bool ok = await _connect(url);
    if (!mounted) return;
    if (!ok) {
      setState(() {
        _busy = false;
        _error = '连接失败，请检查服务器地址';
        _shakeConfig++;
      });
      return;
    }
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString('ddz_url', url);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _stage = _Stage.login;
      _error = null;
    });
    _slideCtrl.forward();
  }

  void _submitLogin() {
    final String qq = _qqCtrl.text.trim();
    final String pw = _pwCtrl.text;
    if (qq.isEmpty || pw.isEmpty) {
      setState(() {
        _error = '请输入 QQ 号和密码';
        _shakeLogin++;
      });
      return;
    }
    if (!_client.connected) {
      _reconnectThenLogin();
      return;
    }
    _closedByErr = false;
    setState(() {
      _busy = true;
      _error = null;
    });
    _client.login(qq, pw);
    _loginTimer?.cancel();
    _loginTimer = Timer(const Duration(seconds: 12), () {
      if (!mounted || _stage != _Stage.login) return;
      setState(() {
        _busy = false;
        _error = '登录超时，请重试';
        _shakeLogin++;
      });
    });
  }

  Future<void> _reconnectThenLogin() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final bool ok = await _connect(
      _serverUrl.isEmpty ? _urlCtrl.text : _serverUrl,
    );
    if (!mounted) return;
    if (!ok) {
      setState(() {
        _busy = false;
        _error = '连接失败，请检查服务器地址';
        _shakeLogin++;
      });
      return;
    }
    setState(() => _busy = false);
    _submitLogin();
  }

  // ---------- 消息 ----------
  void _onMessage(Map<String, dynamic> m) {
    final String t = '${m['type']}';
    final dynamic raw = m['data'];
    final Map<String, dynamic> data =
        raw is Map ? Map<String, dynamic>.from(raw) : <String, dynamic>{};
    if (t == 'login.ok') {
      _loginTimer?.cancel();
      final String qq = _qqCtrl.text.trim();
      final String name = '${data['name'] ?? qq}';
      _saveCreds();
      // 登录成功后不再需要这条连接：关掉它，进牌桌时由 TablePage 自己连。
      // 否则两条连接用同一个 QQ，配置页这条断开时会把牌桌座位也一起踢掉。
      _closingQuietly = true;
      _client.close();
      if (!mounted) return;
      setState(() {
        _qq = qq;
        _name = name;
        _busy = false;
        _error = null;
      });
      _startWelcome();
    } else if (t == 'login.err') {
      _loginTimer?.cancel();
      _closedByErr = true;
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = '${data['error'] ?? '登录失败'}';
        _shakeLogin++;
      });
    } else if (t == '_closed') {
      if (_closingQuietly) {
        _closingQuietly = false;
        return;
      }
      if (!mounted) return;
      if (_stage == _Stage.login) {
        _loginTimer?.cancel();
        if (_closedByErr) {
          _closedByErr = false;
          return;
        }
        setState(() {
          _busy = false;
          _error = '连接已断开，请重试';
          _shakeLogin++;
        });
      } else if (_stage == _Stage.config) {
        setState(() {
          _busy = false;
          _error = '连接已断开，请检查服务器地址';
          _shakeConfig++;
        });
      } else {
        _toast('与服务器的连接已断开');
      }
    }
  }

  Future<void> _saveCreds() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString('ddz_url', _serverUrl);
    await prefs.setString('ddz_qq', _qqCtrl.text.trim());
    await prefs.setString('ddz_pw', _pwCtrl.text);
  }

  void _toast(String msg) {
    if (!mounted || msg.isEmpty) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), duration: const Duration(seconds: 2)),
    );
  }

  // ---------- 头像飞星动画 ----------
  void _startWelcome() {
    final Offset? btn = _measure(_btnKey);
    final double? size = _measureSize(_btnKey);
    final Size screen = MediaQuery.of(context).size;
    setState(() {
      _stage = _Stage.welcome;
      _avatarLanded = false;
      _btnCenter = btn ?? Offset(screen.width / 2, screen.height * 0.62);
      _btnSize = size ?? 66;
      _starCenter = null;
      _measureTries = 0;
      _flyCtrl.value = 0;
      _cardCtrl.value = 0;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _measureStarAndFly());
  }

  void _measureStarAndFly() {
    if (!mounted) return;
    final Offset? star = _measure(_starKey);
    if (star == null) {
      _measureTries++;
      if (_measureTries < 12) {
        WidgetsBinding.instance
            .addPostFrameCallback((_) => _measureStarAndFly());
      }
      return;
    }
    setState(() => _starCenter = star);
    _flyCtrl.forward(from: 0);
  }

  Offset? _measure(GlobalKey key) {
    final BuildContext? ctx = key.currentContext;
    final RenderObject? stackObj = _stackKey.currentContext?.findRenderObject();
    if (ctx == null || stackObj is! RenderBox) return null;
    final RenderObject? obj = ctx.findRenderObject();
    if (obj is! RenderBox || !obj.hasSize) return null;
    final Offset global = obj.localToGlobal(obj.size.center(Offset.zero));
    return stackObj.globalToLocal(global);
  }

  double? _measureSize(GlobalKey key) {
    final RenderObject? obj = key.currentContext?.findRenderObject();
    if (obj is! RenderBox || !obj.hasSize) return null;
    return obj.size.width;
  }

  void _onFlyStatus(AnimationStatus s) {
    if (s == AnimationStatus.completed && mounted) {
      setState(() => _avatarLanded = true);
      _cardCtrl.forward(from: 0);
    }
  }

  void _onCardStatus(AnimationStatus s) {
    if (s == AnimationStatus.completed && mounted && _stage == _Stage.welcome) {
      setState(() => _stage = _Stage.home);
    }
  }

  // ---------- 首页操作 ----------
  void _openTable() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TablePage(
          url: _serverUrl,
          qq: _qq,
          password: _pwCtrl.text,
        ),
      ),
    );
  }

  void _backToConfig() {
    _loginTimer?.cancel();
    _client.close();
    setState(() {
      _stage = _Stage.config;
      _busy = false;
      _error = null;
      _avatarLanded = false;
    });
    _slideCtrl.value = 0;
    _cardCtrl.value = 0;
    _flyCtrl.value = 0;
  }

  void _openSettings() {
    double safe = _safeInset;
    bool music = _musicOn;
    int voiceRole = normalizeVoiceRole(_voiceRole);
    // 每次打开设置都重新隐藏；眼睛只负责显示，显示后原位变成复制按钮。
    bool showServer = false;
    final String server = _serverUrl.isEmpty ? _urlCtrl.text : _serverUrl;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (BuildContext ctx) {
        return StatefulBuilder(
          builder: (BuildContext ctx, StateSetter setModal) {
            return SafeArea(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    ListTile(
                      leading: const Icon(Icons.dns_outlined),
                      title: const Text('服务器地址'),
                      subtitle: Text(
                        server.isEmpty
                            ? '未配置'
                            : showServer
                                ? server
                                : '************',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: IconButton(
                        tooltip: showServer ? '复制服务器地址' : '显示服务器地址',
                        icon: Icon(
                          showServer
                              ? Icons.copy_rounded
                              : Icons.visibility_outlined,
                        ),
                        onPressed: server.isEmpty
                            ? null
                            : () {
                                if (!showServer) {
                                  setModal(() => showServer = true);
                                  return;
                                }
                                Clipboard.setData(ClipboardData(text: server));
                                ScaffoldMessenger.of(ctx).showSnackBar(
                                  const SnackBar(
                                    content: Text('服务器地址已复制到剪贴板'),
                                    duration: Duration(seconds: 2),
                                  ),
                                );
                              },
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            '安全区域边距：${safe.round()}',
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF1B1F24),
                            ),
                          ),
                          Slider(
                            value: safe,
                            min: 0,
                            max: 40,
                            divisions: 40,
                            label: '${safe.round()}',
                            onChanged: (double v) {
                              setModal(() => safe = v);
                              setState(() => _safeInset = v);
                            },
                            onChangeEnd: _saveSafeInset,
                          ),
                          const Text(
                            '牌桌上的头像、手牌、按钮会整体往里收，避免被屏幕圆角 / 刘海 / 摄像头挡住。拖动后进牌桌生效。',
                            style: TextStyle(
                              fontSize: 12,
                              color: Color(0xFF7A8694),
                            ),
                          ),
                        ],
                      ),
                    ),
                    SwitchListTile(
                      secondary: const Icon(Icons.music_note_outlined),
                      title: const Text(
                        '牌桌背景音乐',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF1B1F24),
                        ),
                      ),
                      subtitle: const Text(
                        '每次进入牌桌随机选一首开始，之后顺序轮播；下局进桌生效',
                        style:
                            TextStyle(fontSize: 12, color: Color(0xFF7A8694)),
                      ),
                      value: music,
                      onChanged: (bool v) {
                        setModal(() => music = v);
                        _saveMusic(v);
                      },
                    ),
                    const Padding(
                      padding: EdgeInsets.fromLTRB(18, 8, 18, 2),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          '我的牌桌音色',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF1B1F24),
                          ),
                        ),
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 18),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          '只改变你出牌、叫地主时的声音，其他玩家也会听到；AI 用自己的动态语音。选好后下局进桌生效。',
                          style: TextStyle(
                            fontSize: 12,
                            color: Color(0xFF7A8694),
                          ),
                        ),
                      ),
                    ),
                    for (final DdzVoiceRole role in kDdzVoiceRoles)
                      RadioListTile<int>(
                        key: ValueKey<String>('voice-role-${role.id}'),
                        value: role.id,
                        groupValue: voiceRole,
                        dense: true,
                        secondary: Icon(
                          role.id == 1
                              ? Icons.nightlight_round
                              : Icons.record_voice_over_outlined,
                        ),
                        title: Text(
                          role.name,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: Text(
                          role.description,
                          style: const TextStyle(fontSize: 12),
                        ),
                        onChanged: (int? v) {
                          if (v == null) return;
                          setModal(() => voiceRole = v);
                          _saveVoiceRole(v);
                        },
                      ),
                    ListTile(
                      leading: const Icon(Icons.logout_rounded),
                      title: const Text('修改服务器 / 退出登录'),
                      onTap: () {
                        Navigator.of(ctx).pop();
                        _backToConfig();
                      },
                    ),
                    const Divider(height: 20),
                    // 最底下：应用名 / 版本号 / 开发者 GitHub
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                      child: Column(
                        children: <Widget>[
                          const Text(
                            kAppName,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF1B1F24),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            kAppVersionLine,
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFF7A8694),
                            ),
                          ),
                          const SizedBox(height: 2),
                          SelectableText(
                            kDeveloperLine,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFF7A8694),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 4),
                  ],
                ),
              ),
            );
          },
        );
      },
    ).whenComplete(() => showServer = false);
  }

  // ---------- 界面 ----------
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        key: _stackKey,
        children: <Widget>[
          Positioned.fill(child: _pageBackground()),
          if (_stage == _Stage.config || _stage == _Stage.login)
            ..._buildAuth(),
          if (_stage == _Stage.welcome || _stage == _Stage.home)
            ..._buildHome(),
        ],
      ),
    );
  }

  Widget _pageBackground() {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[Color(0xFFF7FAFF), Color(0xFFE8F0FA)],
        ),
      ),
    );
  }

  InputDecoration _decoration(
    String hint, {
    IconData? prefixIcon,
    Widget? suffix,
  }) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: Color(0xFF9AA5B1), fontSize: 15),
      filled: true,
      fillColor: Colors.white,
      prefixIcon: prefixIcon == null
          ? null
          : Icon(prefixIcon, color: const Color(0xFF6B7A8C), size: 20),
      suffixIcon: suffix,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Color(0xFFD0D9E3)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Color(0xFF3B6FD8), width: 1.6),
      ),
    );
  }

  List<Widget> _buildAuth() {
    final double t = _slideCtrl.value;
    return <Widget>[
      Positioned.fill(
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints c) {
            final double fieldW = math.min(c.maxWidth - 56, 400.0);
            final double top = c.maxHeight * 0.30;
            final double btnTop = top + 150 + 18;
            return Stack(
              children: <Widget>[
                // 标题
                Positioned(
                  left: 0,
                  right: 0,
                  top: top - 58,
                  child: Stack(
                    alignment: Alignment.center,
                    children: <Widget>[
                      Opacity(
                        opacity: (1 - t).clamp(0.0, 1.0),
                        child: const Text(
                          '请输入服务器地址',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF1F2937),
                          ),
                        ),
                      ),
                      Opacity(
                        opacity: t.clamp(0.0, 1.0),
                        child: const Text(
                          '请输入 QQ 号和密码',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF1F2937),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                // 输入框区域（配置 ↔ 登录 左右滑动）
                Positioned(
                  left: (c.maxWidth - fieldW) / 2,
                  top: top,
                  width: fieldW,
                  height: 150,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: <Widget>[
                      Positioned.fill(
                        child: IgnorePointer(
                          ignoring: _stage != _Stage.config,
                          child: Opacity(
                            opacity: (1 - t).clamp(0.0, 1.0),
                            child: FractionalTranslation(
                              translation: Offset(-t, 0),
                              child: ShakeWidget(
                                trigger: _shakeConfig,
                                child: _configField(),
                              ),
                            ),
                          ),
                        ),
                      ),
                      Positioned.fill(
                        child: IgnorePointer(
                          ignoring: _stage != _Stage.login,
                          child: Opacity(
                            opacity: t.clamp(0.0, 1.0),
                            child: FractionalTranslation(
                              translation: Offset(1 - t, 0),
                              child: ShakeWidget(
                                trigger: _shakeLogin,
                                child: _loginFields(),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                // 确认按钮（不随输入框移动）
                Positioned(
                  left: 0,
                  right: 0,
                  top: btnTop,
                  child: Center(
                    child: ConfirmButton(
                      key: _btnKey,
                      size: 66,
                      loading: _busy,
                      onTap: _onConfirm,
                    ),
                  ),
                ),
                if (_error != null)
                  Positioned(
                    left: 24,
                    right: 24,
                    top: btnTop + 66 + 16,
                    child: Text(
                      _error!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Color(0xFFC62828),
                        fontSize: 13.5,
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    ];
  }

  Widget _configField() {
    return TextField(
      controller: _urlCtrl,
      keyboardType: TextInputType.url,
      autocorrect: false,
      enableSuggestions: false,
      obscureText: _obscureUrl,
      obscuringCharacter: '*',
      textInputAction: TextInputAction.done,
      onSubmitted: (_) => _onConfirm(),
      decoration: _decoration(
        '例如 192.168.1.10:7010 或 ws://host:7010',
        prefixIcon: Icons.dns_outlined,
        suffix: IconButton(
          tooltip: _obscureUrl ? '显示服务器地址' : '隐藏服务器地址',
          icon: Icon(
            _obscureUrl
                ? Icons.visibility_off_outlined
                : Icons.visibility_outlined,
            size: 20,
            color: const Color(0xFF6B7A8C),
          ),
          onPressed: () => setState(() => _obscureUrl = !_obscureUrl),
        ),
      ),
    );
  }

  Widget _loginFields() {
    return Column(
      children: <Widget>[
        TextField(
          controller: _qqCtrl,
          keyboardType: TextInputType.number,
          textInputAction: TextInputAction.next,
          decoration: _decoration('QQ 号', prefixIcon: Icons.person_outline),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _pwCtrl,
          obscureText: _obscure,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _onConfirm(),
          decoration: _decoration(
            '密码',
            prefixIcon: Icons.lock_outline,
            suffix: IconButton(
              tooltip: _obscure ? '显示密码' : '隐藏密码',
              icon: Icon(
                _obscure
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
                size: 20,
                color: const Color(0xFF6B7A8C),
              ),
              onPressed: () => setState(() => _obscure = !_obscure),
            ),
          ),
        ),
      ],
    );
  }

  List<Widget> _buildHome() {
    return <Widget>[
      Positioned.fill(child: _homeContent()),
      if (_stage == _Stage.welcome && !_avatarLanded && _btnCenter != null)
        _flyingAvatar(),
    ];
  }

  Widget _starSlot() {
    // 头像直接落在这个位置（不再画星星占位）
    return SizedBox(
      key: _starKey,
      width: _starSize,
      height: _starSize,
      child: _avatarLanded
          ? QqAvatar(qq: _qq, name: _name, size: _starSize)
          : null,
    );
  }

  Future<void> _saveMusic(bool v) async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setBool('ddz_music', v);
    } catch (_) {}
    if (mounted) setState(() => _musicOn = v);
  }

  Future<void> _saveSafeInset(double v) async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setDouble('ddz_safe', v);
    } catch (_) {}
    if (mounted) setState(() => _safeInset = v);
  }

  Future<void> _saveVoiceRole(int role) async {
    final int v = normalizeVoiceRole(role);
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setInt('ddz_voice_role', v);
    } catch (_) {}
    if (mounted) setState(() => _voiceRole = v);
  }

  Widget _homeContent() {
    final double mqWidth = MediaQuery.of(context).size.width;
    final double cardT = Curves.easeOutCubic.transform(_cardCtrl.value);
    final double cardW = math.min(mqWidth - 44, 420.0);
    final DateTime now = DateTime.now();
    final bool newYear = isNewYearGreetingTime(now);
    final String greeting = greetingText(now);
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[Color(0xFFFFFFFF), Color(0xFFF1F5FB)],
        ),
      ),
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const SizedBox(height: 14),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                children: <Widget>[
                  _starSlot(),
                  const SizedBox(width: 14),
                  Expanded(
                    child: AnimatedOpacity(
                      opacity: _avatarLanded ? 1 : 0,
                      duration: const Duration(milliseconds: 320),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            '$_name  $greeting',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 21,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF1B1F24),
                            ),
                          ),
                          if (newYear) ...<Widget>[
                            const SizedBox(height: 2),
                            Text(
                              greetingText(now, newYearEnglish: true),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFFE65100),
                              ),
                            ),
                          ],
                          const SizedBox(height: 4),
                          Text(
                            'QQ $_qq',
                            style: const TextStyle(
                              fontSize: 13,
                              color: Color(0xFF7A8694),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: '设置',
                    onPressed: _openSettings,
                    icon: const Icon(
                      Icons.settings_outlined,
                      color: Color(0xFF55606B),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 26),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 22),
              child: Opacity(
                opacity: cardT,
                child: Transform.translate(
                  offset: Offset(0, (1 - cardT) * 320),
                  child: GestureDetector(
                    onTap: _openTable,
                    child: Container(
                      width: cardW,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(22),
                        boxShadow: const <BoxShadow>[
                          BoxShadow(
                            color: Color(0x33000000),
                            blurRadius: 18,
                            offset: Offset(0, 8),
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(22),
                        child: AspectRatio(
                          aspectRatio: 1881 / 1254,
                          child: Image.asset(
                            'assets/ddz_card.png',
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _flyingAvatar() {
    final Offset from = _btnCenter!;
    final Offset to = _starCenter ?? from;
    final double t = _flyCtrl.value;
    const double growEnd = 0.32;
    double scale;
    double size;
    Offset pos;
    if (t < growEnd) {
      final double g = Curves.easeOutBack.transform(
        (t / growEnd).clamp(0.0, 1.0),
      );
      scale = g;
      size = _btnSize;
      pos = from;
    } else {
      final double f = Curves.easeInOutCubic.transform(
        ((t - growEnd) / (1 - growEnd)).clamp(0.0, 1.0),
      );
      scale = 1.0;
      size = _btnSize + (_starSize - _btnSize) * f;
      pos = Offset.lerp(from, to, f)!;
    }
    return Positioned(
      left: pos.dx - size / 2,
      top: pos.dy - size / 2,
      child: IgnorePointer(
        child: Transform.scale(
          scale: scale,
          child: QqAvatar(qq: _qq, name: _name, size: size),
        ),
      ),
    );
  }
}
