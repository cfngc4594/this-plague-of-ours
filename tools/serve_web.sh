#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
WEB_DIR="${ROOT_DIR}/build/web"
PORT="${1:-8060}"

if [[ ! -f "${WEB_DIR}/index.html" ]]; then
  echo "未找到 ${WEB_DIR}/index.html，请先执行 Web 导出："
  echo "  /Applications/Godot.app/Contents/MacOS/Godot --headless --path \"${ROOT_DIR}\" --export-release \"Web\" build/web/index.html"
  exit 1
fi

echo "正在启动本地 Web 试玩服务（单线程模式，无需 COOP/COEP 响应头）："
echo "  访问地址: http://127.0.0.1:${PORT}/"
echo "  目录路径: ${WEB_DIR}"
echo "  按 Ctrl+C 停止服务"
echo ""
cd "${WEB_DIR}"
exec python3 -m http.server "${PORT}" --bind 127.0.0.1
