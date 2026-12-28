# Orca × VibeKits

让独立 Orca 手机端通过 VibeKits 账号和自有中继连接 Mac 或 Windows 上的 Orca。电脑运行原版 Orca 和带网关的 VibeKits，手机运行独立 Orca。工作区、聊天、终端、文件沿用原版移动界面。

**[编译、配对、调试和验收技能](skills/orca-vibekits/SKILL.md)** · [原版电脑端](upstream/src) · [原版手机端](upstream/mobile) · [桌面网关](desktop) · [独立手机宿主](phone)

| 目录 | 用途 |
| --- | --- |
| upstream | [stablyai/orca v1.4.323](https://github.com/stablyai/orca/tree/d0ea8932dcc60124d16507afa9c7b3b31a541d27) 的完整源码快照，含原始 [MIT 许可](upstream/LICENSE)。原版自带的联网选项与本仓的专用路径分开。 |
| desktop | VibeKits 3069 的本机 Orca 通道、Windows 监听归属检查、分派补丁及测试。 |
| phone | 独立 Flutter 宿主、原版页面桥、鸿蒙 ARM64、iOS 模拟器、Android PAD 构建脚本与原生补丁。 |
| skills/orca-vibekits | 给开发者和智能体的操作说明，含依赖边界、故障定位与验收清单。 |

### 如何接通

1. 电脑启动原版 Orca，启用手机配对。运行带有上述桌面网关的 VibeKits，保持账号在线。
2. 独立 Orca 手机端使用相同 VibeKits 账号登录，选择电脑，首次配对使用这台电脑生成的 Orca 邀请。
3. 手机桥只用邀请中的设备令牌和公钥，连接手机应用内部的回环代理。账号通道要求实际路由为 relay，电脑网关核对本机 Orca 的监听进程后才转发。无需公开 6768 端口。此约束适用于 phone 适配路径，单独启动上游手机应用不会自动启用它。

### 可复现范围

公开仓库提供原版两端源码和接入改动。可独立运行桌面监听测试。完整 VibeKits 联调依赖已获授权的账号客户端、原生 peer、前端资源、部署配置和各平台签名环境。仓库不附生产服务端、私有 SDK、配对资料或签名材料。具备团队访问权的开发者可用 [配套 VibeKits 分支](https://github.com/caucy2026/vibekits/tree/codex/orca-mobile-3069)。

当前为开发快照。Windows 3069 与 iOS 模拟器曾通过自有中继读取原测试消息，Codex 身份验证阻断了助手回复。三秒恢复、四机并发及鸿蒙蜂窝全链路尚未验收。公开导出后已在独立目录复测桌面解析和补丁，未重建全部平台。
