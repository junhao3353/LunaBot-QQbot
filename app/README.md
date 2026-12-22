# Lunabot 客户端（Flutter，手机 + Windows 电脑）

与 `card-phone-server`（容器 `qq-game`，App 端口 7010）配套的游戏客户端，目前提供斗地主牌桌，后续可扩展其他游戏。iOS、安卓和 Windows 共用同一套 Dart 页面、素材与交互，电脑版不是另一套简化 UI。当前版本 **0.3.4+34**，开发者 GitHub：**[@junhao3353](https://github.com/junhao3353)**。

## 技术栈与依赖

- 框架：Flutter（Dart 3.3+ / Flutter 3.24.5），Material 3。
- 依赖包：`shared_preferences`（记住服务器地址 / QQ / 密码 / 安全区域边距 / 背景音乐开关）与 `audioplayers`（^6.4.0，牌桌背景音乐）；WebSocket 用 `dart:io` 自带的 `WebSocket`，没有其它三方包。
- iOS 构建：GitHub Actions `macos-15` 生成无签名 IPA（`.github/workflows/ios.yml`），iOS 16.2.1 + Dopamine + TrollStore 免签安装。
- 安卓构建：GitHub Actions `ubuntu-latest` 生成 release APK（`.github/workflows/android.yml`）。
- Windows 构建：GitHub Actions `windows-2022` 生成 x64 Release，使用 `windows_installer.iss` 制作单文件安装程序 `Lunabot-Setup-0.3.4.exe`，同时提供免安装 ZIP（`.github/workflows/windows.yml`）。

## 页面与功能

- **启动/配置/登录页**（`lib/pages/config_page.dart`）：
  - 首次启动先填服务器地址（`ws://主机:7010`，可省略 `ws://` 与 `:7010`），地址默认用 `*` 遮蔽，点输入框右侧眼睛切换显示/隐藏；确认按钮为圆形箭头，连接中转圈，失败时输入框左右抖动并显示红色错误。
  - 连接成功保存地址，输入区左滑切到 QQ 号 / 密码；登录失败报错并抖动，12 秒无响应提示超时。
  - 登录成功：头像从按钮位置放大并飞向首页头像位，随后斗地主卡片自下而上浮入；首页显示 QQ 头像、昵称、按时段问候和「QQ xxx」。
  - 首页右上角设置：服务器地址默认显示星号，点眼睛才显示，随后眼睛变为复制按钮，点击复制到剪贴板；关闭设置后自动恢复遮蔽，下次打开需重新点眼睛。「安全区域边距」滑块（0–40，存 `ddz_safe`）给屏幕圆角/刘海/摄像头留位，牌桌内容整体内收；「修改服务器 / 退出登录」回到配置页；最底部显示应用名 `Lunabot`、版本 `0.3.4（34）` 和开发者 GitHub `@junhao3353`（`lib/app_info.dart`）。
  - 下次启动自动连接已保存的地址并自动登录；连接失败回配置页并抖动提示。
- **牌桌页**（`lib/pages/table_page.dart`，横屏）：
  - 背景图铺底；牌桌以 1280×720 为基准，电脑窗口超过基准后按宽/高方向较小倍率整体等比放大：手牌、各方出牌、头像、文字、聊天框、菜单与操作按钮一起变大，点击/滑选坐标同步缩放；小窗口和手机保持原有尺寸，背景始终 cover 铺满实际窗口。
  - 左右两个对手头像（QQ 头像 / Lunabot 图标 / 机器人图标）+ 名字 + 地主 / 剩 N 张 / 托管标签，轮到谁谁的头像金边发光。
  - 顶部底牌；出牌按座位就近显示：左右对手的牌各自贴在自己那一侧（大牌面，不再居中），自己的牌居中显示在手牌上方；牌型文字不再在桌面重复提示。
  - 桌面中央小按钮（大厅/局后）：邀请AI / 邀请人机 / 踢出人机 / 离开 / 开始牌局（局后显示胜负 + 下一局）。
  - 底部手牌放大（大小王固定最左，其余先按同点数张数、再按点数排序）；单点牌可切换选中，手指或鼠标按住划过一排便可连续选中/取消（例如划过 `33322` 一次全选）；选中后直接向上浮起，随后以 1.4 秒周期轻微上下浮动，不再左右摆动。右下操作：叫地主 / 不叫 / 出牌 / 要不起 / 接管座位。
  - 左下自己的头像与身份标签；右上为聊天输入框（原「记录」按钮位置）+ 离开按钮（离开需确认）。
  - 聊天消息、「要不起 / 叫地主 / 不叫」以气泡形式从头像旁弹出（对手气泡在自己头像下方、自己的气泡在自己头像上方，最顶层绘制、不会被输入框或按钮遮挡）；系统提示在顶部短暂显示（不再有日志/聊天面板）。
  - 背景音乐：进入牌桌后循环播放 `assets/music/bgm1..3.mp3` 三首（`audioplayers`，音量 0.45，iOS 切 playback 类别）；首页设置里「牌桌背景音乐」开关（存 `ddz_music`，下局进桌生效）。
  - 观战时不显示手牌，可看所有人的牌并发言。
- 头像：人类与 AI 都用 QQ 头像（服务端 ai 座位 `qq` 是主程序机器人 QQ 号，`GAME_AI_QQ` 可改）；人机用 `avatar_bot.png`，空位用人形占位。
- **资源**（`app/assets/`）：`bg.png` 牌桌背景、`ddz_card.png` 首页卡片、`avatar_ai.png` / `avatar_bot.png` 头像、`cards/0.png..53.png` 54 张牌面（rank 3..2 → 0..12，花色 黑桃0/红心1/梅花2/方块3，52 小王 53 大王）、`music/bgm1..3.mp3` 三首背景音乐；应用图标 `app/ios_icon/app_icon.png`（1024，CI 裁 iOS AppIcon / LaunchImage）、`app/android_icon/mipmap-*/ic_launcher.png`（安卓各密度）。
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

1. `macos-15` + `subosito/flutter-action@v2`（3.24.5 stable）
2. 生成 iOS 脚手架并写入 Info.plist：相机/麦克风/本地网络权限、`NSAllowsArbitraryLoads`、显示名 `Lunabot`；用 `app/ios_icon/app_icon.png`（Lunabot 图标 1024）通过 `sips` 覆盖 AppIcon 与 LaunchImage
3. `flutter pub get` → `flutter analyze` → `flutter build ios --release --no-codesign`
4. `Payload/Runner.app` 打包为 `lunabot-ddz-unsigned.ipa` 上传 artifact

下载 artifact 解压后，用 TrollStore / 自签工具安装到手机。

## 安卓 APK（GitHub Actions）

推送 `app/` 或 `.github/workflows/android.yml` 改动后自动触发，也可手动 `workflow_dispatch`：

1. `ubuntu-latest` + Temurin JDK 17 + `subosito/flutter-action@v2`（3.24.5 stable）
2. 生成 Android 脚手架并打补丁：显示名 `Lunabot`、`INTERNET` 权限 + `usesCleartextTraffic="true"`（连 `ws://局域网IP:7010`）、`compileSdk = 35` 并在 `gradle.properties` 加 `android.suppressUnsupportedCompileSdk=35`；用 `app/android_icon/mipmap-*/ic_launcher.png` 覆盖各密度图标
3. `flutter pub get` → `flutter analyze` → `flutter build apk --release`（首次会自动下载 Android SDK/NDK/AGP 依赖）
4. `build/app/outputs/flutter-apk/app-release.apk` → `app/lunabot-ddz-release.apk` 上传 artifact `lunabot-ddz-apk`

下载解压后直接安装到安卓手机；若手机系统不允许明文/未知来源，按提示允许即可。

## Windows 电脑版（GitHub Actions）

推送 `app/` 或 `.github/workflows/windows.yml` 改动后自动触发，也可手动 `workflow_dispatch`：

1. `windows-2022` + `subosito/flutter-action@v2`（3.24.5 stable），使用仓库内 `app/windows/` 脚手架，执行 `flutter pub get` → `flutter analyze` → `flutter test` → `flutter build windows --release`。
2. 原生窗口标题为「Lunabot」，初始尺寸 1280×720，可执行文件为 `Lunabot.exe`；`windows/runner/Runner.rc` 写入公司/开发者 `junhao3353`、产品名 `Lunabot` 与版本信息，图标使用 `app_icon.ico`。
3. Inno Setup 按 `windows_installer.iss` 生成单文件安装程序 **`Lunabot-Setup-0.3.4.exe`**：默认安装到当前用户 `Programs\Lunabot`，无需管理员权限，可选桌面快捷方式，安装器属性同样带版本与开发者信息。
4. 同时把 Release 整个目录压成 **`lunabot-ddz-windows-x64.zip`** 作为免安装版。二者一起上传到 artifact `lunabot-ddz-windows`。

日常使用选安装程序 EXE，双击后按向导安装并启动。免安装 ZIP 必须完整解压，运行其中的 `Lunabot.exe`；`data/` 和随附 DLL 要放在同一目录，不能只把 EXE 单独拷走。电脑端页面、QQ 登录、观战席、聊天、AI/人机、背景音乐和滑选牌交互与手机端一致。
