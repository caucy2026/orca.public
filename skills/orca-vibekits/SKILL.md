---
name: orca-vibekits
description: 编译与调试原版 Orca 电脑端、独立鸿蒙手机端、iOS 模拟器和 Android PAD，接入 VibeKits 同账号自有中继，定位配对、会话和切网问题。
---

# Orca 跨端编译和调试

从仓库根目录执行。若技能单独安装，先定位含 upstream、desktop、phone 的检出。未获授权的环境可做上游开发和桌面解析测试。涉及设备、账号、签名、部署时使用该环境已有的授权入口。不要将真实配对链接、手机号、令牌、账号目录、聊天正文或签名材料写入仓库或日志。

## 0. 取得完整 SDK

先读 [首次拉取说明](../../BUILD.md) 和 [VibeKits 服务端接入](../../docs/VIBEKITS_SERVER.md)。先按指南拉取 sdk/vibekits 子模块并运行 python3 -B sdk/check.py。子模块锁定账号客户端底座、平台输入与服务端历史说明。平台工具链、账号和签名材料由开发环境提供。

## 1. 固定源码

- 原版 Orca 使用 v1.4.323，提交 d0ea8932dcc60124d16507afa9c7b3b31a541d27。公开仓的 upstream 目录树应为 37adfc3635876102bd3a5daba5c2838649613cb1。部分构建工具读取原仓 Git 元数据，构建时使用单独的同版 Git 检出 U。
- VibeKits 电脑端对应 d483c491e4e4384c04423f62d78f59a0c5ee6e80。独立 Orca 手机宿主以本仓 phone 目录为准。手机底座由脚本从 R 的 cf95f3c7c41b3c7de977afca5b12646de63aff27 导出，R 必须有该对象。切勿用整份私有仓替换公开仓。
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

在仓库根目录按 [BUILD.md](../../BUILD.md) 选择目标。独立桌面原仓的 U 仅供电脑端构建。执行 source sdk/env.sh 后手机脚本自动使用仓内 upstream、手机桥和已核对的 SDK。无需本机旧版 HAP、已安装的 Mac Orca 或同事的构建缓存。保留原版页面清单和原生库哈希检查。每个目标使用一个新 W。

- 鸿蒙运行 bash phone/build-mobile.sh，再用 python3.12 -B phone/mobile/verify.py 核实独立身份、权限和原生库。输出在 W，旧版 build-native.sh 仅供原维护环境重做底层库，不属于正常拉取流程。使用专属 Profile 和证书签名并验签，核准目标后用 hdc -t "$TARGET" install -r "$SIGNED_HAP"。
- Android PAD 运行 bash phone/build-pad.sh。对 W/source/build/app/outputs/flutter-apk/app-profile.apk 用 apksigner verify --print-certs 检查签名，与原应用相同后再执行 adb -s "$SERIAL" install -r "$APK"。
- iOS 模拟器使用 [编译说明中的原生 peer 步骤](../../BUILD.md)。静态库必须属于模拟器平台 7。运行 xcrun simctl bootstatus "$SIMULATOR_ID" -b，用 xcrun simctl install "$SIMULATOR_ID" "$W/DerivedData/Build/Products/Debug-iphonesimulator/Runner.app" 安装，执行 xcrun simctl launch "$SIMULATOR_ID" com.newlinksz.orca。无 call 和 free 导出时仅能验账号页面。

## 4. 从手机接通电脑

1. 在电脑启动已安装的 Orca 和带网关的 VibeKits。打开 Orca 的手机配对功能，确认监听进程属于该程序。Mac 使用 lsof -nP -iTCP:6768 -sTCP:LISTEN。Windows 使用 Get-NetTCPConnection -LocalPort 6768 -State Listen，再用 Get-Process -Id 查看对应 OwningProcess 路径。
2. 电脑 VibeKits 和手机独立 Orca 登录同一 VibeKits 账号，确认设备在线，允许账号协同。手机不要求入房或开启仿真。手机从设备列表选目标电脑，按界面输入该电脑签发的 Orca 手机配对链接。仅在对应应用内使用，禁止贴到工单。
3. 首次配对后保留设备身份。手机本地 WebSocket 由 phone/mobile/host.dart 转发到账号 peer。检查实际路由为 relay，确认部署的是自有中继，核对电脑侧接入回执。仅看到页面、中继标题、房间心跳或登录成功均不足以证明业务可用。
4. 在专用工作区打开本人创建的一条测试会话。电脑先发唯一标记，手机读出后在原线程续聊。观察助手回复自动出现，再用电脑核对同一线程 ID、消息角色、顺序和次数。不要手动刷新。只记录脱敏状态和耗时。
5. 关闭 Wi-Fi，仅用蜂窝重复。排除 VPN、局域网直连与 USB 转发。分别核工作区、会话、测试终端和小文件摘要。四台电脑反复切换检查不串台。每轮记录从切换到原会话真实恢复读写的时间，最慢不得超过 3000 毫秒，保留失败轮次。

## 5. 故障定位和清场

先执行 [不编译检查](../../BUILD.md#只检查不编译)。出现 Windows 可以读取会话但不能续聊时，在目标电脑按 [Codex 目录诊断](../../docs/WINDOWS_CODEX.md) 复核。仅在设备使用者要登录时启动官方认证，不自动替换其他账号。四机切换时先核每台电脑的设备 ID、绑定版本和原工作区，再查承载通道的实时状态；缓存页面保留和四台同时在线分别记录。

| 现象 | 操作 |
|---|---|
| 账号可登录，电脑列表或连接失败 | 检查同账号绑定、在线心跳、原生 peer 导出符号和桌面分派版本。确认自有中继可用，不切换至官方中继。 |
| ORCA_OWNER 或 ORCA_LOCAL_UNAVAILABLE | 核对 6768 的唯一监听进程和安装路径。开发服务器、多个监听者或不受支持的路径均需先解决。 |
| ORCA_BUSY、ORCA_RETIRED、ORCA_RESPONSE | 按设备和连接代次检查前一连接关闭情况、端到端回执与手机网络变化。读失败可以重连，写入无回执先核原消息，避免重发。 |
| Windows 启动 Codex 失败、spawn EPERM | 比对 Orca 的进程环境与交互终端中 Get-Command codex 的结果，核官方 CLI 的签名和实际路径。修复启动环境后正常重启 Orca，不降低系统权限。 |
| Codex 提示未登录 | VibeKits 设备登录、Orca 配对、模型账号分别核对。原版会对自定义 CODEX_HOME 使用镜像。以 Orca 实际启动上下文中的 account/read 状态为准，必要时通过官方入口登录，禁止复制账号目录或令牌。 |
| 回复没有自动显示 | 分别查电脑端助手是否产生回复、通道读帧和手机事件订阅。错误行更新不能充当回复。 |

每台电脑固定复用一个自建测试线程。结束时按原线程 ID 和标记核对所有权，经正式入口删除本人测试线程和草稿，复查电脑活跃、归档及手机端。关闭本人测试终端，删除测试文件，恢复网络。保留源码、必要证据、签名材料、用户数据和仍在使用的输入。仅清理本轮闲置生成物，记录路径、数量和清理前后可用空间。
