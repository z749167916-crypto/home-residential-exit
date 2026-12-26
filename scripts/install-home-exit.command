#!/bin/bash
# 安装home exit后台服务（LaunchAgent）：双击一次即可，之后开机自启、无终端窗口。
set -e
SRC_DIR="$(cd "$(dirname "$0")" && pwd)"
BASE="$HOME/Library/Application Support/HomeExit"
LABEL="com.example.home-exit"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
mkdir -p "$BASE" "$HOME/Library/LaunchAgents"
cp "$SRC_DIR/home-exit-daemon.sh" "$BASE/home-exit-daemon.sh"
chmod +x "$BASE/home-exit-daemon.sh"
cat > "$PLIST" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>$LABEL</string>
  <key>ProgramArguments</key>
  <array><string>/bin/bash</string><string>$BASE/home-exit-daemon.sh</string></array>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><true/>
  <key>ThrottleInterval</key><integer>10</integer>
  <key>ProcessType</key><string>Background</string>
  <key>StandardOutPath</key><string>$BASE/launchd.log</string>
  <key>StandardErrorPath</key><string>$BASE/launchd.log</string>
</dict>
</plist>
EOF
plutil -lint "$PLIST"
launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
launchctl bootstrap "gui/$(id -u)" "$PLIST"
echo "home exit后台服务已安装并启动（$LABEL）。"
echo "Background service will take over port 18080."
echo "Uninstall：launchctl bootout gui/\$(id -u)/$LABEL 并删除 $PLIST"
read -p "Press Enter to close"
