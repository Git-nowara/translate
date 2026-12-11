#!/bin/zsh
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
APP_SOURCE="$PROJECT_DIR/dist/QuickTranslate.app"
APP_DEST="/Applications/QuickTranslate.app"

if ! command -v swift >/dev/null 2>&1; then
    echo "未检测到 Swift 编译环境。请先在终端运行：xcode-select --install"
    exit 1
fi

echo "==> 正在编译并打包 QuickTranslate.app..."
"$PROJECT_DIR/scripts/build_app.sh"

if [[ ! -d "$APP_SOURCE" ]]; then
    echo "构建产物不存在：$APP_SOURCE"
    exit 1
fi

echo "==> 正在更新 /Applications/QuickTranslate.app..."
# Keep the existing bundle directory and stable install path. Do not rm -rf the installed app:
# macOS TCC permissions are associated with the app's signing identity and bundle identifier.
pkill -x QuickTranslate 2>/dev/null || true
sleep 1

ditto --rsrc --extattr "$APP_SOURCE" "$APP_DEST"

echo "==> 验证应用签名..."
codesign --verify --deep --strict "$APP_DEST"

echo "==> 正在启动 QuickTranslate..."
open -n "$APP_DEST"

echo ""
echo "更新完成。正常更新不会主动删除或重置系统权限。"
echo "首次使用仍需按需配置："
echo "1. 辅助功能：系统设置 → 隐私与安全性 → 辅助功能 → 添加 /Applications/QuickTranslate.app"
echo "2. 屏幕录制：仅首次使用 ⌥+R 时按系统提示授权"
echo ""
echo "注意：若使用 ad-hoc 本地签名，macOS 仍可能因签名身份变化要求重新授权。"
echo "要提高跨版本权限保留可靠性，请用固定的 Developer ID 签名身份构建（QT_CODESIGN_IDENTITY）。"
