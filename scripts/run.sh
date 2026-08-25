#!/usr/bin/env bash
# 构建 Switch 并安装到固定路径后启动。
# 固定路径 + 稳定开发者签名，避免辅助功能权限每次编译都失效。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
INSTALL_DIR="/Applications"
INSTALL_APP="${INSTALL_DIR}/Switch.app"
DERIVED="${ROOT}/.derivedData"
SRC_APP="${DERIVED}/Build/Products/Debug/Switch.app"

cd "$ROOT"

if command -v xcodegen >/dev/null 2>&1; then
  xcodegen generate
fi

echo "→ Building Switch (Apple Development / Team 534WBL65N6)…"
xcodebuild \
  -scheme Switch \
  -configuration Debug \
  -destination 'platform=macOS' \
  -derivedDataPath "$DERIVED" \
  DEVELOPMENT_TEAM=534WBL65N6 \
  CODE_SIGN_STYLE=Automatic \
  CODE_SIGN_IDENTITY="Apple Development" \
  build

if [[ ! -d "$SRC_APP" ]]; then
  echo "Build product not found: $SRC_APP" >&2
  exit 1
fi

echo "→ Installing to ${INSTALL_APP}"
mkdir -p "$INSTALL_DIR"
pkill -x Switch 2>/dev/null || true
sleep 0.3
rm -rf "$INSTALL_APP"
ditto "$SRC_APP" "$INSTALL_APP"

echo "→ Codesign identity:"
codesign -dv --verbose=2 "$INSTALL_APP" 2>&1 | head -30

echo "→ Launching ${INSTALL_APP}"
open "$INSTALL_APP"
echo ""
echo "Done."
echo "若系统设置 → 隐私与安全性 → 辅助功能 里有多个 Switch："
echo "  删除路径含 DerivedData 的旧条目，只保留 ${INSTALL_APP}"
echo "然后重新打开一次开关即可。"
