import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// 斗地主牌桌 WebSocket 客户端（dart:io，无第三方依赖）。
///
/// 协议：每条消息都是 {"type": "...", "data": {...}}；
/// 连接断开时往消息流里补一条 {"type": "_closed", "data": {"error": "..."}}。
class DdzClient {
  WebSocket? _ws;
  bool _closed = true;
  final StreamController<Map<String, dynamic>> _ctrl =
      StreamController<Map<String, dynamic>>.broadcast();

  Stream<Map<String, dynamic>> get stream => _ctrl.stream;

  bool get connected => _ws != null && !_closed;

  Future<void> connect(String url) async {
    await close();
    _closed = false;
    final WebSocket ws;
    if (url.startsWith('wss://')) {
      // 服务器用自签证书（局域网/樱花隧道场景），wss 直接放行证书校验
      final HttpClient http = HttpClient()
        ..badCertificateCallback =
            (X509Certificate cert, String host, int port) => true;
      ws = await WebSocket.connect(url, customClient: http)
          .timeout(const Duration(seconds: 10));
    } else {
      ws = await WebSocket.connect(url).timeout(const Duration(seconds: 10));
    }
    _ws = ws;
    ws.listen(
      (dynamic data) {
        if (data is String) {
          try {
            final decoded = jsonDecode(data);
            if (decoded is Map<String, dynamic>) {
              _ctrl.add(decoded);
            }
          } catch (_) {
            // 非 JSON 数据直接忽略
          }
        }
      },
      onDone: () => _emitClosed('连接已断开'),
      onError: (Object e) => _emitClosed('连接错误: $e'),
      cancelOnError: false,
    );
  }

  void _emitClosed(String reason) {
    if (_closed) return;
    _closed = true;
    _ws = null;
    if (!_ctrl.isClosed) {
      _ctrl.add({
        'type': '_closed',
        'data': {'error': reason},
      });
    }
  }

  void send(String type, [Map<String, dynamic>? data]) {
    final ws = _ws;
    if (ws == null || _closed) return;
    final msg = <String, dynamic>{'type': type};
    if (data != null) msg['data'] = data;
    try {
      ws.add(jsonEncode(msg));
    } catch (_) {
      // 连接刚好断开时忽略
    }
  }

  void login(String qq, String password, {int voiceRole = 1}) {
    send('login', {'qq': qq, 'password': password, 'voice_role': voiceRole});
  }

  Future<void> close() async {
    _closed = true;
    final ws = _ws;
    _ws = null;
    try {
      await ws?.close();
    } catch (_) {}
  }

  void dispose() {
    close();
    if (!_ctrl.isClosed) _ctrl.close();
  }
}
