#!/bin/bash
# home exit守护进程（LaunchAgent 后台运行，无终端窗口）
# 监听 Tailscale 私网 18080，bind 物理网卡绕开VPN TUN。
set -u
BASE="$HOME/Library/Application Support/HomeExit"
mkdir -p "$BASE"
LOG="$BASE/home-exit.log"
# 日志轮转：超过 1MB 保留一份旧日志
if [ -f "$LOG" ] && [ "$(stat -f%z "$LOG" 2>/dev/null || echo 0)" -gt 1048576 ]; then
  mv -f "$LOG" "$LOG.1"
fi
exec >>"$LOG" 2>&1
echo "[$(date '+%F %T')] home-exit daemon starting"

TS="/Applications/Tailscale.app/Contents/MacOS/Tailscale"
IP=""
for i in $(seq 1 60); do
  if [ -x "$TS" ]; then IP=$("$TS" ip -4 2>/dev/null | head -1); fi
  [ -n "$IP" ] && break
  sleep 2
done
if [ -z "$IP" ]; then echo "no tailscale ip, exit for launchd retry"; exit 1; fi

# 物理网卡：Wi-Fi/Ethernet 中有局域网 IP 的那个（绕开 TUN 默认路由）
IFACE=""
while read -r dev; do
  [ -n "$dev" ] || continue
  if ipconfig getifaddr "$dev" >/dev/null 2>&1; then IFACE="$dev"; break; fi
done <<EOF
$(networksetup -listallhardwareports 2>/dev/null | awk '/Wi-Fi|Ethernet/{getline; print $2}')
EOF
if [ -z "$IFACE" ]; then echo "no physical iface, exit for launchd retry"; exit 1; fi

SB=""
for c in "/Applications/sing-box.app/Contents/MacOS/sing-box" \
         "/Applications/SFM.app/Contents/MacOS/sing-box" \
         "/Applications/sing-box.app/Contents/MacOS/sing-box" \
         "/opt/homebrew/bin/sing-box" "/usr/local/bin/sing-box"; do
  if [ -x "$c" ]; then SB="$c"; break; fi
done
if [ -z "$SB" ]; then echo "sing-box binary not found"; exit 1; fi

# Credentials: reuse existing config.json users, or set HOME_EXIT_USER/HOME_EXIT_PASS
OLD_CFG="$HOME/Desktop/home exit/config.json"
CFG="$BASE/config.json"
IP="$IP" IFACE="$IFACE" OLD_CFG="$OLD_CFG" CFG="$CFG" /usr/bin/python3 - <<'PY'
import json, os, sys
old = os.environ["OLD_CFG"]
try:
    users = json.load(open(old))["inbounds"][0]["users"]
except Exception as e:
    print("cannot read credentials from old config:", e); sys.exit(1)
cfg = {
  "log": {"level": "warn", "timestamp": True},
  "inbounds": [{"type": "mixed", "tag": "home-exit-in",
                "listen": os.environ["IP"], "listen_port": 18080,
                "users": users}],
  "outbounds": [{"type": "direct", "tag": "direct",
                 "bind_interface": os.environ["IFACE"]}],
  "route": {"final": "direct"},
}
json.dump(cfg, open(os.environ["CFG"], "w"))
print("config written listen=%s iface=%s" % (os.environ["IP"], os.environ["IFACE"]))
PY
[ $? -ne 0 ] && exit 1
chmod 600 "$CFG"
"$SB" check -c "$CFG" || exit 1
echo "[$(date '+%F %T')] exec sing-box $IP:18080 bind $IFACE"
exec "$SB" run -c "$CFG"
