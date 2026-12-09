<p align="center">
  <img src="Assets/AppIcon-preview.png" width="110" alt="QuickTranslate App Icon" />
</p>

# QuickTranslate

轻量级 **macOS 原生**菜单栏划词 & 截图 OCR 翻译工具（Swift + SwiftUI + AppKit + Apple Vision）。

> **平台说明**：本项目基于 macOS 原生系统框架（`AppKit` / `Carbon` / `ApplicationServices` / `Vision`）开发，**支持 macOS 14+ 的 Terminal（`zsh` / `bash`）直接拉取编译安装**；**不支持 Windows PowerShell**。

## 快速安装（macOS Terminal）

只要本机已安装 Xcode Command Line Tools（未安装时系统会提示，或先运行 `xcode-select --install`），拉取仓库后一行命令即可编译、安装到 `/Applications` 并启动：

```bash
git clone https://github.com/Git-nowara/translate.git
cd translate
chmod +x install.sh
./install.sh
```

后续同步更新只需：

```bash
git pull && ./install.sh
```

## 功能特点

- **一键划词直译（默认 `⌥ + E`）**：鼠标选中文字后无需先按 `⌘C`，直接按 `⌥ + E` 即可触发翻译。
  - **可编辑区域**：翻译完成后直接用译文**原地替换**选中的原文，不弹交互窗口、不抢焦点。
  - **不可编辑区域**：自动复制译文到剪贴板，并在屏幕顶部短暂显示不抢焦点、不可点击的轻提示条。
- **截图识别翻译（默认 `⌥ + R`，解决无法选中文字的场景）**：
  - 遇到图片、弹窗报错、按钮标签、视频字幕、不可复制的网页/PDF 时，按 **`⌥ + R`** 框选区域，通过本地 Apple Vision OCR 识别后自动翻译并复制译文。
  - 菜单栏也支持 **识别剪贴板图片并翻译**。
- **防冲突与自定义快捷键**：点击菜单栏图标 → **划词快捷键 / 截图翻译快捷键 → 自定义快捷键…**，可直接录制任意组合键并实时检测是否被其他应用占用。
- **多接口自动降级**：`clients5.google.com` 主用 + `translate.googleapis.com` / `MyMemory` 自动兜底，遇到限流时自动切换。
- **自动中英互译**：检测到中文自动译为英文，其他语言（含英文、日文等）自动译为简体中文。

## 首次使用权限设置

1. **辅助功能权限**（划词读取和原地替换必需）：
   - 打开 **系统设置 → 隐私与安全性 → 辅助功能**
   - 若列表中未自动出现 `QuickTranslate`，点击左下角 **`+`** 选择 **`/Applications/QuickTranslate.app`** 并开启开关。
2. **屏幕录制权限**（仅 `⌥ + R` 截图翻译需要）：
   - 首次触发截图时按系统提示在 **屏幕录制** 中勾选 `QuickTranslate` 即可。

## 手动测试与重新生成图标

```bash
swift test --disable-sandbox
./scripts/generate_icons.swift
./scripts/build_app.sh
```
