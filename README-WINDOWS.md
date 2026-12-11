# QuickTranslate for Windows

![Windows 10 / 11](https://img.shields.io/badge/Windows-10%20%2F%2011-16A34A?style=flat-square&logo=windows&logoColor=white)

这是独立的 Windows 原生实现，代码位于 `Windows/QuickTranslate.Windows`。它不编译、不引用 macOS 的 Swift、AppKit、Carbon、Vision 或辅助功能代码。

## 当前版本范围

- Windows 10 / 11。
- 托盘常驻。
- 全局快捷键：`Alt + E`。
- 选中文字后按快捷键，自动复制选区、翻译并尝试原地粘贴译文。
- 翻译服务使用 Google 公共接口；这些不是承诺稳定的官方商业 API。

当前 Windows 首版不包含截图框选 OCR、自定义快捷键界面和开机启动。不要把这些未实现功能当成已交付能力。

## 安装与运行（Windows PowerShell）

需要安装 .NET 8 SDK。

```powershell
git clone https://github.com/Git-nowara/translate.git
cd translate
dotnet run --project .\\Windows\\QuickTranslate.Windows\\QuickTranslate.Windows.csproj
```

## 更新（Windows PowerShell）

```powershell
git pull
dotnet run --project .\\Windows\\QuickTranslate.Windows\\QuickTranslate.Windows.csproj
```

## 发布为独立目录

```powershell
dotnet publish .\\Windows\\QuickTranslate.Windows\\QuickTranslate.Windows.csproj -c Release -r win-x64 --self-contained true -p:PublishSingleFile=true -o .\\dist\\windows
```

发布后运行 `dist\\windows\\QuickTranslate.exe`。自包含发布不要求目标电脑另外安装 .NET Runtime。

## 权限与更新

Windows 当前首版不申请辅助功能或屏幕录制权限，不需要管理员身份运行。快捷键由当前用户会话注册；若冲突，托盘会提示。

更新时替换程序文件即可，不需要删除 Windows 隐私权限或重新授权。后续如果加入 UI Automation、截图或开机启动，会在对应功能首次启用前说明所需权限。

## 已知限制

- 选区读取依赖目标应用响应 Ctrl+C；某些终端、远程桌面、安全软件或受保护窗口可能不允许。
- 当前版本通过 Ctrl+V 尝试原地替换，目标应用是否接受粘贴取决于应用自身。
- 翻译期间如果切换了前台窗口，程序不会向新窗口粘贴，避免误操作；译文会保留在剪贴板。
- 目前尚未完成 Windows 10 / 11 实机兼容性测试；仓库构建通过不等于已在两种系统上验收。
