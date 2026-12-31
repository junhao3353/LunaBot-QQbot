import 'package:flutter/material.dart';

import '../models.dart';

/// 人类玩家头像：QQ 头像（qlogo 接口），取不到时退回「名字首字 + 蓝底」。
class QqAvatar extends StatelessWidget {
  final String qq;
  final String name;
  final double size;

  const QqAvatar({
    super.key,
    required this.qq,
    required this.name,
    this.size = 56,
  });

  static final RegExp _digits = RegExp(r'^\d+$');

  @override
  Widget build(BuildContext context) {
    final String q = qq.trim();
    final Widget fallback = _letterAvatar(name, size);
    final Widget child = _digits.hasMatch(q)
        ? Image.network(
            'https://q1.qlogo.cn/g?b=qq&nk=$q&s=160',
            width: size,
            height: size,
            fit: BoxFit.cover,
            errorBuilder:
                (BuildContext context, Object error, StackTrace? st) =>
                    fallback,
            loadingBuilder: (BuildContext context, Widget child,
                ImageChunkEvent? progress) {
              return progress == null ? child : fallback;
            },
          )
        : fallback;
    return ClipOval(
      child: SizedBox(width: size, height: size, child: child),
    );
  }
}

Widget _letterAvatar(String name, double size) {
  final String n = name.trim();
  final String ch = n.isEmpty ? '?' : n.substring(0, 1);
  return Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: <Color>[Color(0xFF4C7DF0), Color(0xFF7FB2F5)],
      ),
    ),
    child: Text(
      ch,
      style: TextStyle(
        color: Colors.white,
        fontSize: size * 0.44,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}

/// 座位头像：AI 用 Lunabot 素材，人机用机器人素材，人类用 QQ 头像，空位用占位图标。
class SeatAvatar extends StatelessWidget {
  final SeatInfo? seat;
  final double size;

  /// 进桌彩蛋期间临时盖住有人座位的头像；空位不替换。
  final String? overrideAsset;

  const SeatAvatar({
    super.key,
    required this.seat,
    this.size = 46,
    this.overrideAsset,
  });

  @override
  Widget build(BuildContext context) {
    final SeatInfo? s = seat;
    if (s == null) {
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.white.withOpacity(0.22),
          border: Border.all(color: Colors.white54, width: 1.4),
        ),
        child: Icon(
          Icons.person_outline,
          size: size * 0.55,
          color: Colors.white70,
        ),
      );
    }
    if (overrideAsset != null) {
      return ClipOval(
        child: Image.asset(
          overrideAsset!,
          width: size,
          height: size,
          fit: BoxFit.cover,
        ),
      );
    }
    if (s.kind == 'ai') {
      // AI 用主程序自己的 QQ 头像（服务端 ai 座位的 qq 就是机器人 QQ 号）
      if (RegExp(r'^\d+$').hasMatch(s.qq.trim())) {
        return QqAvatar(qq: s.qq, name: s.name, size: size);
      }
      return ClipOval(
        child: Image.asset(
          'assets/avatar_ai.png',
          width: size,
          height: size,
          fit: BoxFit.cover,
        ),
      );
    }
    if (s.kind == 'bot') {
      return ClipOval(
        child: Container(
          color: Colors.white,
          width: size,
          height: size,
          child: Image.asset(
            'assets/avatar_bot.png',
            width: size,
            height: size,
            fit: BoxFit.cover,
          ),
        ),
      );
    }
    return QqAvatar(qq: s.qq, name: s.name, size: size);
  }
}
