# DreamSkin AutoStart

Windows 登录后自动应用 Codex Dream Skin 上次使用的皮肤。

这是独立的第三方启动助手，不是 OpenAI 或 Dream Skin 官方插件。需要先安装 [Codex Dream Skin](https://github.com/Fei-Away/Codex-Dream-Skin)。不包含上游代码、用户图片、主题、聊天内容或账号配置。

## 为什么需要它

检查 Dream Skin 1.5.21 的 Windows 托盘脚本后发现：其登录启动快捷方式只启动 `tray-dream-skin.ps1`；脚本进入消息循环后，并不自动调用应用主题的操作。因此托盘出现不代表皮肤已应用。

本项目使用原版 `start-dream-skin.ps1` 和 `verify-dream-skin.ps1`，在用户登录后等待 20 秒，再应用现有 active-theme。仅在验证器报告真实渲染成功时记录 Applied。每次运行只应用一次，失败或验证未通过后直接停止，不自动重试；单次应用最多 180 秒，验证最多 60 秒。超时后停止，不重复不确定的操作。

## 安装

1. 先安装 Dream Skin，并手动成功应用一次喜欢的主题。
2. 下载本项目 ZIP，解压到普通文件夹。如果 Windows 标记了下载文件，请先核对来源，再在 ZIP 的属性中使用“解除锁定”，然后解压；不需要关闭系统安全功能。
3. 双击 `Install.cmd`。成功后会提示 Installed。
4. 下次登录 Windows 后会自动启动 Codex 并应用上次的主题。

安装到 `%LOCALAPPDATA%\DreamSkinAutoStart`，在当前用户 Startup 文件夹创建 `DreamSkin AutoStart Helper.lnk`。无管理员权限、无全局执行策略更改、无常驻监控、无网络请求、无统计上传。现有 Dream Skin 托盘自启动可保留：上游自身的互斥锁避免重复托盘。

可在 PowerShell 自定义延迟：

```powershell
.\Install.ps1 -DelaySeconds 30
```

只预览安装，不写入文件：

```powershell
.\Install.ps1 -WhatIf
```

## 现在试一次 / 诊断

先保存工作并手动退出 Codex，然后运行：

```powershell
& "$env:LOCALAPPDATA\DreamSkinAutoStart\Start-DreamSkinAutoStart.ps1" -DelaySeconds 0
```

只检查依赖，不启动应用：

```powershell
& "$env:LOCALAPPDATA\DreamSkinAutoStart\Start-DreamSkinAutoStart.ps1" -CheckOnly
```

日志在 `%LOCALAPPDATA%\DreamSkinAutoStart`：`autostart.log`、`apply.stdout.log`、`apply.stderr.log`、`verify.stdout.log`、`verify.stderr.log`。日志可能包含本机路径，分享前请检查。末次尝试覆盖子进程日志，主日志超过 1 MiB 后保留一份轮换记录。

## 行为边界

- 开机启动指 **用户登录后的桌面会话**，不是登录前的系统服务。
- 尊重 Dream Skin 的暂停标记：暂停时不自动恢复皮肤。
- 已经以普通方式打开的 Codex 不会被强制关闭。不传 `RestartExisting` 或 `PromptRestart`；这种情况下上游可能拒绝应用，记录错误后停止，不自动重试。可关闭 Codex 的其他登录启动入口，让本助手负责启动，以免争抢启动顺序。
- 不修改 Codex 二进制、WindowsApps 权限、API Key、Base URL 或主题文件。上游自身可能调整外观配置并维护备份，本助手保留上游行为。
- Dream Skin 仍使用本机 CDP 调试接口。停用本助手仅停止下次登录启动；结束现有 CDP 会话需要在 Dream Skin 中执行 Restore 并完整重启官方应用。
- 不能修复上游与新 Codex 版本不兼容或无法建立 CDP 的问题；会保留错误，不伪报成功。
- 仅针对 Dream Skin 1.5.21 的脚本接口开发；未来版本应重新测试。

## 停用

双击 `Uninstall.cmd`，或运行安装目录中的 `Uninstall.ps1`。它只移除自己创建的登录快捷方式，保留文件和日志，也不卸载 Dream Skin。已运行的助手可能会完成当前这一次尝试。

## 测试与发布

在 Windows PowerShell 5.1 中运行：

```powershell
powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File .\tests\Test-Worker.ps1
```

测试使用本项目目录下独立、被 Git 忽略的假 Dream Skin，不启动真实 Codex；覆盖暂停、失败后只运行一次、验证失败、缺少依赖、超时及脚本解析。真实登录验证需要安装后注销/登录测试，不能由模拟测试替代。

上传 GitHub 时只上传本项目文件夹，不要上传用户目录、Dream Skin 数据或 `.test-output`。建议在验证真实登录成功后发布首个 Release。

## License

MIT. See [LICENSE](LICENSE).
