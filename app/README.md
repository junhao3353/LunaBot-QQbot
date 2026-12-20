# 斗地主手机端（Flutter）

与 `card-phone-server`（容器 `qq-game`，App 端口 7010）配套的手机牌桌客户端。

## 技术栈与依赖

- 框架：Flutter（Dart 3.3+ / Flutter 3.24.5），Material 3。
- 依赖包：仅 `shared_preferences`（记住服务器地址 / QQ / 密码）；WebSocket 用 `dart:io` 自带的 `WebSocket`，没有其它三方包。
- iOS 构建：GitHub Actions `macos-15` 生成无签名 IPA（`.github/workflows/ios.yml`），iOS 16.2.1 + Dopamine + TrollStore 免签安装。

## 页面与功能

- **启动/配置/登录页**（`lib/pages/config_page.dart`）：
  - 首次启动先填服务器地址（`ws://主机:7010`，可省略 `ws://` 与 `:7010`）；确认按钮为圆形箭头，连接中转圈，失败时输入框左右抖动并显示红色错误。
  - 连接成功保存地址，输入区左滑切到 QQ 号 / 密码；登录失败报错并抖动，12 秒无响应提示超时。
  - 登录成功：头像从按钮位置放大并飞向首页头像位，随后斗地主卡片自下而上浮入；首页显示 QQ 头像、昵称、按时段问候和「QQ xxx」。
  - 首页右上角设置：显示当前服务器地址；「安全区域边距」滑块（0–40，存 `ddz_safe`）给屏幕圆角/刘海/摄像头留位，牌桌内容整体内收；「修改服务器 / 退出登录」回到配置页。
  - 下次启动自动连接已保存的地址并自动登录；连接失败回配置页并抖动提示。
- **牌桌页**（`lib/pages/table_page.dart`，横屏）：
  - 背景图铺底；左右两个对手头像（QQ 头像 / Lunabot 图标 / 机器人图标）+ 名字 + 地主 / 剩 N 张 / 托管标签，轮到谁谁的头像金边发光。
  - 顶部底牌；桌面中央用大牌面显示上一手出的牌并标注「谁 · 牌型」。
  - 桌面中央小按钮（大厅/局后）：邀请AI / 邀请人机 / 踢出人机 / 离开 / 开始牌局（局后显示胜负 + 下一局）。
  - 底部手牌放大（按牌面图片重叠排布），点选浮起并轻微晃动；右下操作：叫地主 / 不叫 / 出牌 / 要不起 / 接管座位。
  - 左下自己的头像与身份标签；右上为聊天输入框（原「记录」按钮位置）+ 离开按钮（离开需确认）。
  - 聊天消息、「要不起 / 叫地主 / 不叫」以气泡形式从头像旁弹出；系统提示在桌面中央短暂显示（不再有日志/聊天面板）。
  - 观战时不显示手牌，可看所有人的牌并发言。
- 头像：人类与 AI 都用 QQ 头像（服务端 ai 座位 `qq` 是主程序机器人 QQ 号，`GAME_AI_QQ` 可改）；人机用 `avatar_bot.png`，空位用人形占位。
- **资源**（`app/assets/`）：`bg.png` 牌桌背景、`ddz_card.png` 首页卡片、`avatar_ai.png` / `avatar_bot.png` 头像、`cards/0.png..53.png` 54 张牌面（rank 3..2 → 0..12，花色 黑桃0/红心1/梅花2/方块3，52 小王 53 大王）。
- **协议**（`lib/client.dart`、`lib/models.dart`）：与 `card-phone-server/server.py` 的 `handle_app` 一致——`login`、`game.start/bid/play/pass`、`chat`、`invite.ai/bot`、`kick.bot`、`takeover`、`ping`；接收 `room.joined/room.state/event/chat/invite.*/game.result/takeover.result/error`。

## 本地开发 / 构建

```bash
# 需要 Flutter SDK 3.24.x
cd app
flutter create --platforms=ios --org com.lunabot --project-name lunabot_ddz /tmp/scaffold
cp -R /tmp/scaffold/ios ./ios     # iOS 工程脚手架不进仓库，由 CI/本地生成
flutter pub get
flutter analyze
flutter run -d <device>            # 安卓/越狱 iOS 真机调试
```

## 无签名 IPA（GitHub Actions）

推送 `app/` 或 `.github/workflows/ios.yml` 改动后自动触发，也可手动 `workflow_dispatch`：

1. `macos-14` + `subosito/flutter-action@v2`（3.24.5 stable）
2. 生成 iOS 脚手架并写入 Info.plist：相机/麦克风/本地网络权限、`NSAllowsArbitraryLoads`、显示名 `Lunabot`；用 `app/ios_icon/app_icon.png`（Lunabot 图标 1024）通过 `sips` 覆盖 AppIcon 与 LaunchImage
3. `flutter pub get` → `flutter analyze` → `flutter build ios --release --no-codesign`
4. `Payload/Runner.app` 打包为 `lunabot-ddz-unsigned.ipa` 上传 artifact

下载 artifact 解压后，用 TrollStore / 自签工具安装到手机。
