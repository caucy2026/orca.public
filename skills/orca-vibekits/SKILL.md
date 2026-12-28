---
name: orca-vibekits
description: 编译与调试原版 Orca 电脑端、独立鸿蒙手机端、iOS 模拟器和 Android PAD，接入 VibeKits 同账号自有中继，定位配对、会话和切网问题。
---

# Orca 跨端编译和调试

从仓库根目录执行。若技能单独安装，先定位含 upstream、desktop、phone 的检出。未获授权的环境可做上游开发和桌面解析测试。涉及设备、账号、签名、部署时使用该环境已有的授权入口。不要将真实配对链接、手机号、令牌、账号目录、聊天正文或签名材料写入仓库或日志。

## 1. 固定源码

- 原版 Orca 使用 v1.4.323，提交 d0ea8932dcc60124d16507afa9c7b3b31a541d27。公开仓的 upstream 目录树应为 37adfc3635876102bd3a5daba5c2838649613cb1。部分构建工具读取原仓 Git 元数据，构建时使用单独的同版 Git 检出 U。
- VibeKits 电脑端对应 d483c491e4e4384c04423f62d78f59a0c5ee6e80。手机宿主对应 885bf71c9a55c2945509dceff76e6c1e88b4c62a 的 apps/orca。公开脚本将专用路径改为外部输入。手机底座由脚本从 R 的 a73399b32b4293b3d67258f3c48c64521a08755c 导出，R 必须有该对象。切勿用整份私有仓替换公开仓。
- 先检查可用空间。B 是已有、可写、物理绝对路径以 /kemi-build-cache 结尾的构建卷目录，W 是它下面尚不存在的新目录。各次构建用不同 W。不要占用共享缓存锁或在正在使用的源码树打补丁。

```bash
export PUBLIC_ROOT="$PWD" O="$PWD/phone"
export U="${U:?set an unused absolute checkout path}"
git rev-parse HEAD:upstream
git clone --depth 1 --branch v1.4.323 https://github.com/stablyai/orca.git "$U"
test "$(git -C "$U" rev-parse HEAD)" = d0ea8932dcc60124d16507afa9c7b3b31a541d27
```

## 2. 电脑端

准备 Node 24、pnpm 12.18.0、Rust、Python、原生编译工具。Mac 使用 Xcode 命令行工具，Windows 使用 VS 2022 的 x64 Native Tools 环境及 Windows SDK。以原仓锁文件安装。Windows 可在已批准的独立构建任务内设置 8 GiB 进程树提交内存上限，限制并行数，避免在有较小额度的远程命令进程里直接编译。Node 堆参数只约束单个进程。

```bash
cd "$U"
pnpm install --frozen-lockfile
pnpm --dir mobile install --frozen-lockfile
pnpm run build:mobile-web
pnpm run dev
```

开发运行仅检查原版 UI。退出开发进程后，Mac 用 pnpm run build:mac，Windows 在原仓根目录执行以下命令制作本地解包候选。

```powershell
$env:npm_config_jobs = "2"
$env:NODE_OPTIONS = "--max-old-space-size=4608"
pnpm run build:desktop
pnpm run ensure:electron-runtime
pnpm exec electron-builder --config config/electron-builder.config.cjs --win --x64 --dir --publish never
```

联调时按原应用身份签名、核验、安装。Mac 监听归属要求 /Applications/Orca.app/Contents/MacOS/Orca。Windows 可使用当前用户 LocalAppData 下的 Programs/Orca/Orca.exe 或 Program Files 下的 Orca/Orca.exe。不要通过放宽进程检查来接入开发服务器。覆盖安装前准备原版本恢复入口，保留原登录和数据。

### 网关接入

```bash
cd "$PUBLIC_ROOT/desktop"
flutter pub get
flutter test test/orca_windows_listener_test.dart
```

桌面包需要 Dart 3.11 及兼容 Flutter。已有 3069 配套分支时直接用其签名客户端。若在已获授权的独立 VibeKits 工作树从手机底座同版源码移植，先确认 git status 干净，已有 ffi 2.2.0、win32 5.15.0。在仓库根目录用 git apply --check 检查 desktop/dispatch.patch，再应用并按相对路径加入 desktop/lib 下两个 Dart 文件和 desktop/test 下测试。已有同名文件先比对，禁止重复应用。重新跑监听测试后沿 VibeKits 的正式桌面流程构建。原版 Orca 的 electron-builder 不会编译 VibeKits。

网关只允许已验证的手机来源调用 vibekitsOrca/mobile/open、read、write、close。每个连接使用独立句柄，写入按序号确认，关闭网关同时释放通道。回环目标固定为 127.0.0.1:6768。禁止从公网转发该端口。

## 3. 手机构建输入

三条脚本以 macOS 为构建主机。先导出以下环境变量，不要把变量实际值提交进仓库。未准备齐私有输入时只能验证上游组件和公开网关。

| 变量 | 来源 |
|---|---|
| U、R | 独立原版 Git 目录、已授权 VibeKits 完整检出 |
| B、W、O | 外部缓存根、未创建的本轮输出、当前仓的 phone 目录 |
| X | 经验证的原生输入根，需与移动快照一致 |
| VK_FRONTEND | 配套 SDK 的已校验 original_frontend 资源目录 |
| SESSION_NAME、SESSION_ID、SCOPE | 本次执行者真实会话与已登记构建范围，由 R/tool/check_build_executor_qualification.py 核验 |
| SDK、CLI、JAVA_HOME | Flutter OH 检出、DevEco CLI、JDK 17。SDK 固定到 eea47c62cc5ff1000db068306ffe7279d53e889b |

确认 python3.12、Node、npm、Git、平台 SDK 已安装。B/shared 下准备对应 Flutter SDK 和离线 pub-cache。运行下列预检。脚本使用已验签的 Mac Orca 安装内的 mobile-web，stage-mobile.mjs 核原版 1.4.323 的清单 buildId、资源长度和哈希。自行构建的清单不同先调查差异，不能移除校验。

```bash
cd "$PUBLIC_ROOT"
git -C "$R" cat-file -e 'a73399b32b4293b3d67258f3c48c64521a08755c^{commit}'
codesign --verify --deep --strict /Applications/Orca.app
test -f /Applications/Orca.app/Contents/Resources/app.asar.unpacked/out/mobile-web/manifest.json
test -d "$VK_FRONTEND" && test -d "$B" && test -d "$X"
export W="$B/orca-$(date +%Y%m%d-%H%M%S)"
```

### 鸿蒙 ARM64

X 需要已审核的 source、deps、vcpkg、target、link660.sh 和冻结的 orca749-x5 原生库输入及摘要。需要 Rust 1.90.0 OHOS 环境、DevEco NDK、B/vibekits-companion/flutter-ohos-webview-5a9d005。先确认 X/link660.sh 的输入输出均指向本轮专用环境。构建脚本使用 APFS 克隆，使用同卷工作区。

```bash
export root="$B/orca-native-$(date +%Y%m%d-%H%M%S)"
bash "$O/mobile/build-native.sh"
bash "$O/build-mobile.sh"
python3.12 -B "$O/mobile/verify.py"
hdc list targets -v
```

核对 W/source/build/ohos/hap/entry-default-unsigned.hap 的包名 com.newlinksz.orca、ARM64 原生库和权限。使用自己的 DevEco 签名环境和覆盖该目标的匹配 Profile 签名并验签。仅对已核对的设备执行 hdc -t "$TARGET" install -r "$SIGNED_HAP"。保留独立 VibeKits 应用和它的登录状态。不要把未签包当作可安装包。

### iOS 模拟器

使用 Apple Silicon、Xcode、CocoaPods、Rust 1.97.1、aarch64-apple-ios-sim 和 B/shared/npm-10.9.3。NATIVE_COPY 是 B 下包含 client 和 shared 的一次性完整副本，不含 Git 元数据。导出专用 CARGO_TARGET_DIR 和 TMPDIR。VCPKG_ROOT/installed/arm64-ios/lib 需包含模拟器平台的 vpx、yuv、opus、jpeg 静态库，SIM_SODIUM 指向模拟器 libsodium.a。仅有 arm64 架构不够，脚本要求 Mach-O 平台 7。

```bash
xcrun simctl list devices available
# 选择已有专用模拟器并设置 SIMULATOR_ID，必要时先开机
xcrun simctl bootstatus "$SIMULATOR_ID" -b
bash "$O/mobile/build-ios-peer.sh"
export ORCA_SIM_PEER="$CARGO_TARGET_DIR/aarch64-apple-ios-sim/debug/liblibrustdesk.a"
export ORCA_SIM_PEER_SHA256="$(shasum -a 256 "$ORCA_SIM_PEER" | awk '{print $1}')"
bash "$O/build-ios-simulator.sh"
APP="$W/DerivedData/Build/Products/Debug-iphonesimulator/Runner.app"
xcrun nm -gU "$APP/Runner" | grep ' T _vibekits_mobile_peer_'
xcrun simctl install "$SIMULATOR_ID" "$APP"
xcrun simctl launch "$SIMULATOR_ID" com.newlinksz.orca
```

必须同时导出 call 和 free。未指定 ORCA_SIM_PEER 的产物仅可验账号界面。模拟器联通不计作蜂窝真机测试。

### Android PAD

设置 ANDROID_HOME、JAVA_HOME、VK_PAD_NATIVE_MANIFEST 和 VK_CLUSTER_DEFINES，分别对应 Android SDK、JDK、已核验的 ARM64 组件清单和同环境集群定义。准备 Build Tools 36.0.0 和 B/shared/gradle-home 下的 Gradle 8.14.3 离线缓存。另选一个新 W。

```bash
bash "$O/build-pad.sh"
APK="$W/source/build/app/outputs/flutter-apk/app-profile.apk"
apksigner verify --print-certs "$APK"
adb devices -l
```

确认设备序列号、应用 ID 和已有签名一致，再执行 adb -s "$SERIAL" install -r "$APK"。签名不匹配时停止覆盖并核对原渠道，不能卸载清数据。

## 4. 从手机接通电脑

1. 在电脑启动已安装的 Orca 和带网关的 VibeKits。打开 Orca 的手机配对功能，确认监听进程属于该程序。Mac 使用 lsof -nP -iTCP:6768 -sTCP:LISTEN。Windows 使用 Get-NetTCPConnection -LocalPort 6768 -State Listen，再用 Get-Process -Id 查看对应 OwningProcess 路径。
2. 电脑 VibeKits 和手机独立 Orca 登录同一 VibeKits 账号，确认设备在线，允许账号协同。手机不要求入房或开启仿真。手机从设备列表选目标电脑，按界面输入该电脑签发的 Orca 手机配对链接。仅在对应应用内使用，禁止贴到工单。
3. 首次配对后保留设备身份。手机本地 WebSocket 由 phone/mobile/host.dart 转发到账号 peer。检查实际路由为 relay，确认部署的是自有中继，核对电脑侧接入回执。仅看到页面、中继标题、房间心跳或登录成功均不足以证明业务可用。
4. 在专用工作区打开本人创建的一条测试会话。电脑先发唯一标记，手机读出后在原线程续聊。观察助手回复自动出现，再用电脑核对同一线程 ID、消息角色、顺序和次数。不要手动刷新。只记录脱敏状态和耗时。
5. 关闭 Wi-Fi，仅用蜂窝重复。排除 VPN、局域网直连与 USB 转发。分别核工作区、会话、测试终端和小文件摘要。四台电脑反复切换检查不串台。每轮记录从切换到原会话真实恢复读写的时间，最慢不得超过 3000 毫秒，保留失败轮次。

## 5. 故障定位和清场

| 现象 | 操作 |
|---|---|
| 账号可登录，电脑列表或连接失败 | 检查同账号绑定、在线心跳、原生 peer 导出符号和桌面分派版本。确认自有中继可用，不切换至官方中继。 |
| ORCA_OWNER 或 ORCA_LOCAL_UNAVAILABLE | 核对 6768 的唯一监听进程和安装路径。开发服务器、多个监听者或不受支持的路径均需先解决。 |
| ORCA_BUSY、ORCA_RETIRED、ORCA_RESPONSE | 按设备和连接代次检查前一连接关闭情况、端到端回执与手机网络变化。读失败可以重连，写入无回执先核原消息，避免重发。 |
| Windows 启动 Codex 失败、spawn EPERM | 比对 Orca 的进程环境与交互终端中 Get-Command codex 的结果，核官方 CLI 的签名和实际路径。修复启动环境后正常重启 Orca，不降低系统权限。 |
| Codex 提示未登录 | VibeKits 设备登录、Orca 配对、模型账号分别核对。原版会对自定义 CODEX_HOME 使用镜像。以 Orca 实际启动上下文中的 account/read 状态为准，必要时通过官方入口登录，禁止复制账号目录或令牌。 |
| 回复没有自动显示 | 分别查电脑端助手是否产生回复、通道读帧和手机事件订阅。错误行更新不能充当回复。 |

每台电脑固定复用一个自建测试线程。结束时按原线程 ID 和标记核对所有权，经正式入口删除本人测试线程和草稿，复查电脑活跃、归档及手机端。关闭本人测试终端，删除测试文件，恢复网络。保留源码、必要证据、签名材料、用户数据和仍在使用的输入。仅清理本轮闲置生成物，记录路径、数量和清理前后可用空间。
