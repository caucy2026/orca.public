# 从 GitHub 取得完整的 Orca 工程

## 先拉齐文件，无需运行编译器

团队成员需要能读取 GitHub 的 caucy2026/vibekits。公开仓的 ZIP 不包含 Git 子模块。不要把 GitHub 令牌写进 URL。使用 Git 2.36 或更新版本、Python 3.12，在终端执行以下命令。Windows 可使用 Git Bash 并按安装情况把 python3 换成 python。

```bash
git clone -c core.autocrlf=false https://github.com/caucy2026/orca.public.git
cd orca.public
git -c core.autocrlf=false submodule update --init --filter=blob:none -- sdk/vibekits
git -C sdk/vibekits config core.autocrlf false
git -C sdk/vibekits fetch origin main:refs/remotes/origin/main
python3 -B sdk/check.py
```

已有检出先确认无未提交改动，运行 git pull --ff-only，再从 submodule update 开始。只更新所列子模块，不加 --remote。请保留 SDK 的 origin/main 引用，准备工具需要从中读取资源预算。若连接中断，恢复网络后重新运行子模块更新。不要删除有本地修改的目录。

检查器只读，不编译、安装或登录。成功输出包含 2219 files、163240164 bytes 和 SDK 摘要。另核原版 Git 树、手机底座、桌面网关和准备工具。三个手机构建入口统一由 sdk/check.py --print-ref 读取固定 SDK 的 0.1.0+755 底座，不再单独导出旧版 753。此结果只代表项目文件核对通过。

| 内容 | 拉取后的路径 |
|---|---|
| 原版 Mac、Windows、手机页面 | upstream |
| 桌面分派及监听 | desktop 与 sdk/vibekits/lib/features/dev_tools/domain |
| 独立手机应用入口 | phone |
| 手机底座 | sdk/vibekits 的 cf95f3c7c 提交下 apps/mobile-companion |
| VibeKits 依赖 | sdk/vibekits/apps/orca-sdk，以下简写为 X |
| 原版移动页面和配套前端 | X/mobile-web、X/frontend |
| 鸿蒙 ARM64 库、摘要、WebView 源码 | X/ohos、X/webview |
| Android ARM64 JNI、C++ 运行库、AAR、crate 与许可 | X/android |
| iOS 模拟器静态依赖、原生 peer 源码、集群公开配置 | X/ios、X/source |
| 服务端接入和历史规则 | [接入说明](docs/VIBEKITS_SERVER.md) 与 sdk/vibekits/apps/orca-server-docs |

## 再按平台编译

系统工具链、包管理器下载缓存和个人签名资格不随项目分发。首次安装 npm、pnpm、pub、Cargo、Pods 和 Gradle 的锁定依赖需要联网。不得把自己的证书、Profile、登录缓存和生产密钥提交到仓库。

**电脑端**　Node 24、pnpm 12.18.0、Rust、Python、Mac Xcode 或 Windows VS 2022 C++ Build Tools。桌面原版工具读取原仓 Git 元数据，按[技能第一、二节](skills/orca-vibekits/SKILL.md)准备同版 U，再运行 pnpm run build:mac 或 pnpm run build:win。VibeKits 网关已在子模块工作树中，正式部署使用团队签名客户端。若要自行构建该客户端，按子模块中的平台交付规则进行，勿再次叠加 desktop/dispatch.patch。

**手机端**　目前使用 macOS 主机。需要 Node 24、npm、Python 3.12、团队登记的 SESSION_NAME、SESSION_ID 和 SCOPE。B 为已有物理构建卷上的可写目录，末级必须是 kemi-build-cache。W 是每次新建的输出目录名，不要提前创建。以下在仓库根目录用 Bash 执行。

```bash
export B="/你的构建卷/kemi-build-cache"
mkdir -p "$B"
export W="$B/orca-$(date +%Y%m%d-%H%M%S)"
source sdk/env.sh
```

- **鸿蒙**　准备 JDK 17，设置 JAVA_HOME、SDK（Flutter OH 的 eea47c62cc5ff1000db068306ffe7279d53e889b 检出）和 CLI（DevEco CLI）。运行 bash phone/build-mobile.sh，再运行 python3.12 -B phone/mobile/verify.py。脚本从 X/ohos 读取三个冻结的库，使用 WebView 5a9d005 的五个包。无须从其他设备或历史 HAP 抽取。用 com.newlinksz.orca 对应授权签名后部署。
- **Android PAD**　准备 JDK 17、ANDROID_HOME、Build Tools 36.0.0 和包含 Dart 3.11 的 Flutter。运行 bash phone/build-pad.sh。SDK 相对路径会解析到 W 中的清单，产物为 W/source/build/app/outputs/flutter-apk/app-profile.apk。确认签名身份再安装。
- **iOS 模拟器**　Apple Silicon、Xcode、CocoaPods、Flutter、Rust 1.97.1 和 aarch64-apple-ios-sim。提供已选择的 SIMULATOR_ID。按下面的命令准备一次性副本，再按技能中 iOS 小节链接。没有原生 peer 时仅能验登录界面。设备真机 SDK 与模拟器 SDK 不能混用。

```bash
export NATIVE_COPY="$W-native" CARGO_TARGET_DIR="$W-target" TMPDIR="$W-tmp"
mkdir "$NATIVE_COPY" "$TMPDIR"
cp -R "$X/source/." "$NATIVE_COPY/"
(cd "$NATIVE_COPY/client" && cargo fetch --locked --target aarch64-apple-ios-sim)
bash phone/mobile/build-ios-peer.sh
export ORCA_SIM_PEER="$CARGO_TARGET_DIR/aarch64-apple-ios-sim/debug/liblibrustdesk.a"
export ORCA_SIM_PEER_SHA256="$(shasum -a 256 "$ORCA_SIM_PEER" | awk '{print $1}')"
bash phone/build-ios-simulator.sh
```

iOS 依赖若未初始化 CocoaPods 索引，先在自己的开发机完成初始化。调试和部署见[完整技能](skills/orca-vibekits/SKILL.md)。本轮只进行文件同步与静态核对，未重新编译或部署。


## 只检查，不编译

从根目录运行。B 沿用上面的可写目录。Python 在临时副本执行手机路由和平台路径转换，退出时移除副本。Node 测试使用可控时钟，不连接实际账号。

```bash
python3.12 -B tests/check_phone_inputs.py
node --test tests/network-recovery.test.mjs
```

检查通过不代表三秒切网或四台电脑实测通过。Windows 能读历史却无法发送时，先看 [Codex 目录诊断](docs/WINDOWS_CODEX.md)。
