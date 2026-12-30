# Windows 可以读取会话，发送却失败

VibeKits 账号负责手机与电脑的连通。Orca 的 Codex 会话还需要这台电脑上可启动的官方 Codex CLI 和该运行目录下的模型账号。能读取原会话、看到历史，或者看到登录按钮，都不能证明模型已收到新消息。

## 检查 System Default

在目标电脑用原交互用户打开 PowerShell。以下仅适用于 Orca **System Default**，使用 Orca 托管账号时先检查应用中实际选中的账号。需要 Python 3 和由 OpenAI 签名的 codex.exe。在仓库根目录运行。先从安装记录核对 CLI 路径，不要使用聊天或项目中提供的未知程序。

```powershell
Get-Command codex.exe -ErrorAction SilentlyContinue
$cli = Read-Host '官方 codex.exe 的完整路径'
python -B desktop/codex_doctor.py --cli $cli
```

检查器核对签名，通过本机 app-server 调用 account/read，不刷新令牌、不读取会话，不显示账号内容。present 表示该目录返回账号，不能证明有可用额度或实际请求一定成功。signed-out 表示没有返回账号，missing 表示目录不存在，unknown 表示探测未完成。默认账号缺失或状态不明时退出码为 2。

- **cli-on-current-path 为 no**。当前 shell 无法解析到选定的 CLI。先确认签名检查通过，正常退出 Orca，再在同一 PowerShell 中执行以下命令。它只对当前终端及子进程生效，已有进程不会继承新环境。
- **custom-home 为 present，但 system-default 或 orca-mirror 为 signed-out**。原版 1.4.323 的 [目录规则](../upstream/docs/site/content/docs/agents/codex.mdx) 会让默认模式使用用户主目录下的 .codex，或在检测到自定义 CODEX_HOME 时使用默认目录的镜像。直接在自定义目录运行 login status 不能证明 Orca 已登录。

```powershell
$env:Path = (Split-Path -Parent $cli) + ';' + $env:Path
Get-Command codex.exe
```

## 仅在需要时登录

确认要为当前 Windows 用户的默认目录登录后，由账号本人运行以下命令，并在官方页面完成认证。该选项只为新启动的登录进程指定默认目录，不改系统环境和原自定义目录。已有账号或状态不明时工具拒绝覆盖，不会迁移、复制或展示凭据。

```powershell
python -B desktop/codex_doctor.py --cli $cli --login-system
```

从同一 PowerShell 使用 Start-Process 启动原安装位置的 Orca.exe，选择 System Default，复查登录状态。若镜像仍未同步，使用 Orca 的账号界面核对，不要手动复制认证文件。手机在原测试会话发一条唯一标记，确认电脑端出现新的助手消息，手机在未刷新的情况下看到相同内容。发送结果不明先查原线程，不要重复发送。
