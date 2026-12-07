#!/data/data/com.termux/files/usr/bin/bash
# One-click CCTV online untuk Termux (Android STB): go2rtc + Cloudflare Tunnel
# Pakai:  GO2RTC_PASS='passwordmu' bash <(curl -fsSL URL_RAW_INSTALL_TERMUX_SH)
set -e

GO2RTC_USER="${GO2RTC_USER:-admin}"
GO2RTC_PASS="${GO2RTC_PASS:-}"
CAM_IP="${CAM_IP:-192.168.1.17}"
CAM_USER="${CAM_USER:-admin}"
CAM_PASS="${CAM_PASS:-admin}"
CAM_PATH="${CAM_PATH:-/ucast/11}"
TUNNEL_TOKEN="${TUNNEL_TOKEN:-}"

if [ -z "$GO2RTC_PASS" ]; then
  read -rsp "Password web UI go2rtc: " GO2RTC_PASS </dev/tty; echo
fi

case "$(uname -m)" in
  aarch64|arm64) ARCH=arm64 ;;
  armv7l|armv8l|arm) ARCH=arm ;;
  x86_64) ARCH=amd64 ;;
  *) echo "Arsitektur tidak didukung: $(uname -m)"; exit 1 ;;
esac

echo ">> Pasang paket"
pkg update -y
pkg install -y curl cloudflared

D="$HOME/go2rtc"
mkdir -p "$D"
echo ">> Unduh go2rtc ($ARCH)"
curl -fL -o "$D/go2rtc" \
  "https://github.com/AlexxIT/go2rtc/releases/latest/download/go2rtc_linux_${ARCH}"
chmod +x "$D/go2rtc"

esc() { printf "%s" "$1" | sed "s/'/''/g"; }

cat > "$D/go2rtc.yaml" <<EOF
api:
  listen: "127.0.0.1:1984"
  username: '$(esc "$GO2RTC_USER")'
  password: '$(esc "$GO2RTC_PASS")'
rtsp:
  listen: ""
streams:
  cctv1: rtsp://${CAM_USER}:${CAM_PASS}@${CAM_IP}:554${CAM_PATH}
EOF
chmod 600 "$D/go2rtc.yaml"

# Script start (dipakai manual & saat boot)
cat > "$HOME/start-cctv.sh" <<'EOF'
#!/data/data/com.termux/files/usr/bin/bash
termux-wake-lock 2>/dev/null || true
pkill -x go2rtc 2>/dev/null || true
pkill -x cloudflared 2>/dev/null || true
sleep 1
cd "$HOME/go2rtc"
nohup ./go2rtc -config go2rtc.yaml > "$HOME/go2rtc.log" 2>&1 &
sleep 2
EOF

if [ -n "$TUNNEL_TOKEN" ]; then
  echo "nohup cloudflared tunnel --no-autoupdate run --token ${TUNNEL_TOKEN} > \"\$HOME/cloudflared.log\" 2>&1 &" >> "$HOME/start-cctv.sh"
else
  echo 'nohup cloudflared tunnel --no-autoupdate --url http://127.0.0.1:1984 > "$HOME/cloudflared.log" 2>&1 &' >> "$HOME/start-cctv.sh"
fi
chmod +x "$HOME/start-cctv.sh"

# Auto-start kalau Termux:Boot terpasang
mkdir -p "$HOME/.termux/boot"
cp "$HOME/start-cctv.sh" "$HOME/.termux/boot/start-cctv.sh"

echo ">> Menjalankan"
"$HOME/start-cctv.sh"

if [ -n "$TUNNEL_TOKEN" ]; then
  echo "Tunnel permanen aktif. Buka hostname dari dashboard Cloudflare."
else
  URL=""
  for i in $(seq 1 40); do
    URL=$(grep -o 'https://[a-z0-9-]*\.trycloudflare\.com' "$HOME/cloudflared.log" 2>/dev/null | tail -1 || true)
    [ -n "$URL" ] && break
    sleep 1
  done
  echo
  echo "=============================================="
  echo " Link   : ${URL:-belum muncul, cek: cat ~/cloudflared.log}"
  echo " Login  : ${GO2RTC_USER} / (password yang kamu set)"
  echo " Stream : ${URL}/stream.html?src=cctv1"
  echo " Restart: ~/start-cctv.sh"
  echo "=============================================="
fi
