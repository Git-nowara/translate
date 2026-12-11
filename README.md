<p align="center">
  <img src="Assets/AppIcon-source.jpg" width="110" alt="QuickTranslate App Icon" />
</p>

# QuickTranslate

应用图标采用真实猫咪照片组合；Apple 各尺寸图标由 `Assets/AppIcon-source.jpg` 自动生成，不对猫咪进行重绘或变形。

轻量、低干扰的系统级划词翻译工具。两个系统分别采用原生实现，代码和安装命令明确分开。

> **Windows 预览版：** 当前功能分支的 CI 构建包可在 [Windows 构建记录](https://github.com/Git-nowara/translate/actions/workflows/windows-build.yml) 的 Artifacts 中下载（`QuickTranslate-Windows-x64`）。这是测试构建，不是正式 Release；正式发布与实机验收尚未完成。

<p>
  <a href="README.md"><img alt="macOS" src="https://img.shields.io/badge/macOS-14%2B-2563EB?style=for-the-badge&logo=apple&logoColor=white"></a>
  <a href="README-WINDOWS.md"><img alt="Windows 10 / 11" src="https://img.shields.io/badge/Windows-10%20%2F%2011-16A34A?style=for-the-badge&logo=windows&logoColor=white"></a>
</p>

| 系统 | 代码位置 | 说明 |
|---|---|---|
| macOS 14+ | `Sources/`、`Package.swift` | Swift + SwiftUI + AppKit + Apple Vision；当前主版本 |
| Windows 10 / 11 | `Windows/QuickTranslate.Windows/` | 独立 C# / .NET 8 原生托盘实现；划词翻译 + 本地截图 OCR + 托盘一键更新 |

**不要在 Windows 上运行 macOS 的 shell 命令，也不要在 Mac 上运行 Windows PowerShell 命令。** 两套实现互不编译、互不引用。

---

## <span style="color:#2563EB">macOS 14+</span>

### 安装（Mac Terminal）

需要 Xcode Command Line Tools：

```bash
xcode-select --install
git clone https://github.com/Git-nowara/translate.git
cd translate
./install.sh
```

### 更新（软件内）

点击菜单栏 QuickTranslate 图标 → **检查更新…**。应用会读取 GitHub 最新 Release，下载 macOS 安装包并自动替换、重启；日常使用不需要手动 `git pull`。源码开发者仍可自行使用 Git 更新代码。

### 功能

- **划词翻译：** 默认 `⌥ + E`；可编辑区域原地替换，不可编辑区域复制译文并轻提示。
- **截图 OCR：** 默认 `⌥ + R`；本地 Apple Vision 识别。
- **剪贴板图片 OCR：** 从菜单栏触发。
- **快捷键：** 可自定义并检测冲突。
- **翻译服务：** Google 公共接口优先，失败时自动降级；并非官方 SLA 服务。

### 首次权限（先配置，再使用）

1. **辅助功能**：系统设置 → 隐私与安全性 → 辅助功能 → 添加 `/Applications/QuickTranslate.app` 并开启。用于读取选区和模拟粘贴。
2. **屏幕录制**：仅在首次使用 `⌥ + R` 时需要，按系统提示授权。
3. 权限以 macOS 记录的应用签名身份为依据。更新必须保持相同 Bundle ID 和稳定签名身份；不要通过删除应用、重建临时签名来“修复权限”。

### 关于更新后权限

软件内更新保留原应用安装路径、Bundle ID、用户配置和本地数据，不主动清理 macOS 权限记录。更新器会校验新旧应用的 Team Identifier 一致，并验证新应用签名；签名身份不一致或为 ad-hoc 时拒绝自动替换，避免静默破坏权限连续性。macOS 最终仍掌握 TCC 授权，不能承诺系统永不重新询问。

**要让软件内更新可用，正式 Release 必须使用同一个 Developer ID / Apple Development 签名身份。** GitHub Actions 需配置 `APPLE_CERTIFICATE_P12`、`APPLE_CERTIFICATE_PASSWORD`、`APPLE_SIGNING_IDENTITY` 三个仓库 Secrets。首次从旧 ad-hoc 本地构建迁移到稳定证书时，macOS 可能要求最后一次重新授权；此后持续使用同一身份。先运行 `security find-identity -v -p codesigning` 查看本机身份，再用下面的方式构建：

```bash
QT_CODESIGN_IDENTITY="Apple Development: 你的证书名称 (TEAMID)" ./install.sh
```

如果没有可用的稳定签名身份，ad-hoc 本地构建无法保证系统权限连续性。仓库不会自动删除或重置用户的系统权限。

---

## <span style="color:#16A34A">Windows 10 / 11</span>

Windows 代码、安装指令、已实现功能和限制请看独立说明：

**[打开 Windows 安装与使用说明](README-WINDOWS.md)**

### 安装（Windows PowerShell）

需要 .NET 8 SDK：

```powershell
git clone https://github.com/Git-nowara/translate.git
cd translate
dotnet run --project .\Windows\QuickTranslate.Windows\QuickTranslate.Windows.csproj
```

### 更新（Windows）

使用独立发布版运行时，系统托盘菜单提供 **检查更新并安装**。源码运行模式也能从菜单下载正式便携版，安装到当前用户目录并启动，不需要手动 `git pull`。

Windows 版支持托盘常驻、`Alt + E` 划词翻译、`Alt + R` 框选 OCR 和托盘一键更新。自定义快捷键等仍未实现，尚待 Windows 10 / 11 实机验收。

---

## 开发与测试

### macOS

```bash
swift test --disable-sandbox
./scripts/build_app.sh
```

### Windows

```powershell
dotnet build .\Windows\QuickTranslate.Windows\QuickTranslate.Windows.csproj -c Release
```
