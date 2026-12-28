# Orca 与 VibeKits 服务器接入

## 连接路径

Orca 手机界面 → 手机本地桥 → VibeKits 同账号 peer → VibeKits 自有中继 → 目标电脑 VibeKits 网关 → 本机 Orca。hbbv 处理账号、安装身份、在线目录、协同权限和票据。手机通过已经认证的 peer 收发 Orca 帧。hbbv 的账号接口不提供 Orca 的本机聊天数据库，普通 HTTP 请求也不能代替这条会话通道。

手机底座 apps/mobile-companion/lib/main.dart 使用 VIBEKITS_ACCOUNT_ORIGIN，默认 [VibeKits 账号服务](https://kemi-chat.newlinksz.com:21122)。[能力声明](https://kemi-chat.newlinksz.com:21122/api/v2/account/capabilities) 用于确认部署提供哪些能力。这里记录的是源码配置，未在本次同步中请求生产服务。

首次设置先核对电脑和手机使用同一服务、同一账号。电脑端保持 VibeKits 与 Orca 运行，启用 Orca 手机配对。手机选择正确电脑后在应用内使用该机签发的配对信息。手机无需房间权限和仿真开关。已配对设备的本地记录按服务器、账号、安装 ID、绑定版本区分。切换账号和撤销绑定不能沿用原链路。

## 服务器文件在哪里

以下路径相对于 sdk/vibekits。账号底座以 a73399b32 的 apps/mobile-companion 为准。可用 git -C sdk/vibekits show a73399b32:apps/mobile-companion/lib/main.dart 查阅冻结版本。

| 查什么 | 代码或配置 |
|---|---|
| 默认账号地址、注册、登录、签名请求 | apps/mobile-companion/lib/main.dart、lib/personal_account 下的 phone_http_transport.dart、phone_account_api.dart、phone_login_transaction.dart |
| 在线设备、绑定、切网 | 同一底座 lib/personal_account/mobile_app_session.dart、personal_companion_session.dart 和 lib/peer/phone_native_peer_control_session.dart |
| 原生 peer 和通道证书校验 | apps/orca-sdk/source/client/src/harness_mobile_account_peer.rs、vibekits_account_channel.rs |
| 自有集群、公开服务密钥和区域策略 | apps/orca-sdk/source/client/res/production-cluster-defines.json；Android 使用 apps/orca-sdk/android/cluster.json |
| 集群输入校验 | apps/orca-sdk/source/client/res/with-cluster-config.py、apps/mobile-companion/tool/mobile_native_component_inputs.py |
| 电脑端手机来源校验和 RPC 分派 | lib/features/dev_tools/domain/harness_account_original_sdk_gateway.dart、orca_mobile_channel.dart、orca_windows_listener.dart |
| 独立手机接入改动 | 公开主仓 phone/mobile 下的 host.dart、bridge.ts、route.py、stage.py |

调整部署环境必须同时核对账号 origin、集群标识、节点、公开密钥、区域策略和客户端原生库中的嵌入配置。单改网页地址不能完成切换。不要公开服务私钥、凭据、数据库、配对链接或给手机填电脑的 127.0.0.1 地址。

## 接口与排错顺序

| 阶段 | 检查点 | 遇到故障先看 |
|---|---|---|
| 账号 | /api/v2/account/capabilities、mobile/enrollment、mobile/login 的 challenge、prepare、activate、status 等操作按 SDK 调用 | HTTPS、服务身份、首次登记和登录事务状态。登录不明先核 status |
| 设备发现 | /api/v2/account/devices、device-presence、device-events | 账号、安装 ID、绑定版本、心跳时间、协同开关。房间在线不等于个人协同在线 |
| 建链 | /api/v2/account/mobile/native-link/challenge、peer/access-trust、peer/presence、peer/tickets 的 challenge、issue、revoke | 目标安装身份、票据状态及有效连接代次。保留原生签名和来源证明 |
| 业务 | vibekitsOrca/mobile/open、write、read、close 是 peer RPC | 路由须返回 relay。电脑核唯一 Orca 监听进程和固定回环端口 6768，手机按序号对账 |
| 续聊 | 同一工作区、原线程、用户输入和助手回复 | VibeKits 登录与 Codex 模型账号各自核验。错误提示自动更新不能当成回复 |
| 断网 | 原会话重新读写和未确认消息对账 | 记录路由就绪、读取成功、助手内容上屏的耗时。禁止自动重放不确定的写操作 |

表中简写的账号子路径均在 /api/v2/account/ 下，具体方法和请求字段以冻结源码为准。普通协同队列或文件 HTTP 接口不等于 Orca 帧转发。实际测试只记录脱敏回执，不记录聊天、签名、票据或文件正文。

## 历史文档和当前依据

团队仓 [hbbv 文档归档](https://github.com/caucy2026/vibekits/tree/cf95f3c7c41b3c7de977afca5b12646de63aff27/apps/orca-server-docs) 随子模块同步到 apps/orca-server-docs。注册、账号和房间规则、同账号协同、手机统一接入、原生请求及启用记录共十份。归档已处理部分设备标识和本地路径。历史记录不能代表当前线上配置或测试通过。

[手机合同与验收](https://github.com/caucy2026/vibekits/tree/cf95f3c7c41b3c7de977afca5b12646de63aff27/apps/mobile-companion/docs) 包括后端合同、原生账号联接、设备目录和文件中继。历史测试夹具不替代蜂窝与多机实测。有关版本、安装、故障和清场见[编译指南](../BUILD.md)和[技能](../skills/orca-vibekits/SKILL.md)。
