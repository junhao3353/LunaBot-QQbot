# 斗地主手机端（Flutter）

与 `card-phone-server`（容器 `qq-game`，App 端口 7010）配套的手机牌桌客户端。

## 技术栈与依赖

- 框架：Flutter（Dart 3.3+ / Flutter 3.24.5），Material 3。
- 依赖包：仅 `shared_preferences`（记住服务器地址 / QQ / 密码）；WebSocket 用 `dart:io` 自带的 `WebSocket`，没有其它三方包。
- iOS 构建：GitHub Actions `macos-14` 生成无签名 IPA（`.github/workflows/ios.yml`），iOS 16.2.1 + Dopamine + TrollStore 免签安装。

## 页面与功能

- **启动/配置/登录页**（`lib/pages/config_page.dart`）：
  - 首次启动先填服务器地址（`ws://主机:7010`，可省略 `ws://` 与 `:7010`）；确认按钮为圆形箭头，连接中转圈，失败时输入框左右抖动并显示红色错误。
  - 连接成功保存地址，输入区左滑切到 QQ 号 / 密码；登录失败报错并抖动，12 秒无响应提示超时。
  - 登录成功：头像从按钮位置放大并飞向首页的星星槽，随后斗地主卡片自下而上浮入；首页显示 QQ 头像、昵称、按时段问候和「QQ xxx」。
  - 首页右上角设置：显示当前服务器地址；「修改服务器 / 退出登录」回到配置页。
  - 下次启动自动连接已保存的地址并自动登录；连接失败回配置页并抖动提示。
- **牌桌页**（`lib/pages/table_page.dart`，横屏）：
  - 背景图铺底；左右两个对手头像（QQ 头像 / Lunabot 图标 / 机器人图标）+ 名字 + 地主 / 剩 N 张 / 托管标签，轮到谁谁的头像金边发光。
  - 顶部底牌；对手出牌显示在各自头像下方（牌面图片，要不起显示文字）。
  - 中间大厅菜单：邀请AI / 邀请人机 / 踢出人机 / 离开 / 开始牌局（局后显示胜负 + 下一局）。
  - 底部手牌按牌面图片重叠排布，点选浮起并轻微晃动；右下操作：叫地主 / 不叫 / 出牌 / 要不起 / 接管座位。
  - 左下自己的头像与身份标签；左侧可折叠面板：日志 + 牌桌发言输入（发言不同步到 QQ）；右上「记录」「离开」（离开需确认）。
  - 观战时不显示手牌，可看所有人信息并发言。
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
2. 生成 iOS 脚手架并写入 Info.plist：相机/麦克风/本地网络权限、`NSAllowsArbitraryLoads`、显示名「斗地主」
3. `flutter pub get` → `flutter analyze` → `flutter build ios --release --no-codesign`
4. `Payload/Runner.app` 打包为 `lunabot-ddz-unsigned.ipa` 上传 artifact

下载 artifact 解压后，用 TrollStore / 自签工具安装到手机。
