# QuickTranslate for Windows

![Windows 10 / 11](https://img.shields.io/badge/Windows-10%20%2F%2011-16A34A?style=flat-square&logo=windows&logoColor=white)

这是独立的 Windows 原生实现，代码位于 `Windows/QuickTranslate.Windows`。它不编译、不引用 macOS 的 Swift、AppKit、Carbon、Vision 或辅助功能代码。

## 当前版本范围

- Windows 10 / 11。
- 托盘常驻。
- 全局快捷键：`Alt + E`。
- 选中文字后按 `Alt + E`，自动读取选区、翻译并尝试原地粘贴译文。
- 按 `Alt + R` 框选屏幕区域，使用本地 Tesseract OCR（英语 + 简体中文）识别，再翻译并复制译文。
- 托盘菜单提供「检查更新并安装」；从 GitHub Releases 下载新版本，关闭旧进程、备份并替换程序文件，失败时回滚后重启。源码运行模式也可一键切换到用户目录中的正式安装版。
- 常见 GitHub Insights 术语优先按产品语境翻译，例如 `Pulse` →「活跃度概览」、`Traffic` →「流量」。
- 翻译服务使用 Google 公共接口；这些不是承诺稳定的官方商业 API。OCR 在本机完成，不上传截图。

当前 Windows 版仍不包含自定义快捷键界面和开机启动。

## 安装与运行（Windows PowerShell）

需要安装 .NET 8 SDK。首次源码构建前运行 `powershell -ExecutionPolicy Bypass -File .\\scripts\\generate_windows_icon.ps1` 生成真实照片图标。源码运行时，OCR 语言文件还需放入程序输出目录下的 `tessdata` 文件夹；正式发布包会自动包含英语和简体中文模型。

```powershell
git clone https://github.com/Git-nowara/translate.git
cd translate
dotnet run --project .\Windows\QuickTranslate.Windows\QuickTranslate.Windows.csproj
```

## 更新

使用独立发布版运行时，打开托盘菜单 → **检查更新并安装**。程序会检查 GitHub 最新 Release，下载完整便携包，关闭旧进程、备份并替换程序文件，失败时回滚后重启。

如果当前是从源码运行（`dotnet run`），点击同一菜单项也会下载正式便携版并安装到当前用户的 `%LOCALAPPDATA%\\Programs\\QuickTranslate`，之后从该安装目录启动；不需要手动 `git pull`。

## 发布为独立目录

```powershell
dotnet publish .\Windows\QuickTranslate.Windows\QuickTranslate.Windows.csproj -c Release -r win-x64 --self-contained true -p:PublishSingleFile=true -o .\dist\windows
```

发布后运行 `dist\windows\QuickTranslate.exe`。自包含发布不要求目标电脑另外安装 .NET Runtime。

## 权限与更新

Windows 当前不申请辅助功能或屏幕录制权限，不需要管理员身份运行。快捷键由当前用户会话注册；若冲突，托盘会提示。Tesseract OCR 依赖 Microsoft Visual C++ 2015–2022 x64 运行库；若电脑缺少该运行库，OCR 可能无法启动，需要先安装官方运行库。

更新时替换程序文件即可，不需要删除 Windows 隐私权限或重新授权。OCR 使用本地 Tesseract 语言模型，不申请屏幕录制权限；首次发布包会包含英语和简体中文模型。

## 已知限制

- 选区读取依赖目标应用响应 Ctrl+C；某些终端、远程桌面、安全软件或受保护窗口可能不允许。
- 当前版本通过 Ctrl+V 尝试原地替换，目标应用是否接受粘贴取决于应用自身。
- 翻译期间如果切换了前台窗口，程序不会向新窗口粘贴，避免误操作；译文会保留在剪贴板。
- 一键更新仅适用于独立运行的 `QuickTranslate.exe` 发布包；源码 `dotnet run` 模式需手动拉取更新。
- 目前尚未完成 Windows 10 / 11 实机兼容性测试；仓库构建通过不等于已在两种系统上验收。
