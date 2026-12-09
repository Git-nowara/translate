#!/bin/zsh
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"

if ! command -v swift >/dev/null 2>&1; then
    echo "未检测到 Swift 编译环境。请先在终端运行：xcode-select --install"
    exit 1
fi

echo "==> 正在编译并打包 QuickTranslate.app..."
"$PROJECT_DIR/scripts/build_app.sh"

echo "==> 正在安装到 /Applications/QuickTranslate.app..."
pkill -x QuickTranslate 2>/dev/null || true
rm -rf /Applications/QuickTranslate.app
cp -R "$PROJECT_DIR/dist/QuickTranslate.app" /Applications/QuickTranslate.app

echo "==> 正在启动 QuickTranslate..."
open -n /Applications/QuickTranslate.app

echo ""
echo "安装完成！如首次使用："
echo "1. 划词翻译（默认 ⌥+E）：前往 系统设置 → 隐私与安全性 → 辅助功能 → 点 + 添加 /Applications/QuickTranslate.app"
echo "2. 截图翻译（默认 ⌥+R）：首次触发按提示开启 屏幕录制 权限即可"
