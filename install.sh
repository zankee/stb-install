#!/usr/bin/env bash
# One-click CCTV online: go2rtc + Cloudflare Tunnel (STB Armbian/Debian/Ubuntu)
# Pakai:  GO2RTC_PASS='passwordmu' bash <(curl -fsSL URL_RAW_INSTALL_SH)
set -e

# ====== Pengaturan (bisa diubah lewat environment variable) ======
GO2RTC_USER="${GO2RTC_USER:-admin}"
GO2RTC_PASS="${GO2RTC_PASS:-}"
CAM_IP="${CAM_IP:-192.168.1.17}"
CAM_USER="${CAM_USER:-admin}"
CAM_PASS="${CAM_PASS:-admin}"
CAM_PATH="${CAM_PATH:-/ucast/11}"
TUNNEL_TOKEN="${TUNNEL_TOKEN:-}"   # kosong = link acak trycloudflare.com

[ "$(id -u)" -eq 0 ] || { echo "Jalankan sebagai root (sudo -i)"; exit 1; }

if [ -z "$GO2RTC_PASS" ]; then
  read -rsp "Password web UI go2rtc: " GO2RTC_PASS </dev/tty; echo
fi

case "$(uname -m)" in
  aarch64|arm64) ARCH=arm64 ;;
  armv7l|armv6l) ARCH=arm ;;
  x86_64)        ARCH=amd64 ;;
  *) echo "Arsitektur tidak didukung: $(uname -m)"; exit 1 ;;
esac

command -v curl >/dev/null || { apt-get update -y && apt-get install -y curl; }

# ====== go2rtc ======
mkdir -p /opt/go2rtc
echo ">> Unduh go2rtc ($ARCH)"
curl -fL -o /opt/go2rtc/go2rtc \
  "https://github.com/AlexxIT/go2rtc/releases/latest/download/go2rtc_linux_${ARCH}"
chmod +x /opt/go2rtc/go2rtc

esc() { printf "%s" "$1" | sed "s/'/''/g"; }

cat > /opt/go2rtc/go2rtc.yaml <<EOF
api:
  listen: "127.0.0.1:1984"
  username: '$(esc "$GO2RTC_USER")'
  password: '$(esc "$GO2RTC_PASS")'
rtsp:
  listen: ""
streams:
  cctv1: rtsp://${CAM_USER}:${CAM_PASS}@${CAM_IP}:554${CAM_PATH}
EOF
chmod 600 /opt/go2rtc/go2rtc.yaml

cat > /etc/systemd/system/go2rtc.service <<EOF
[Unit]
Description=go2rtc
After=network-online.target
Wants=network-online.target

[Service]
WorkingDirectory=/opt/go2rtc
ExecStart=/opt/go2rtc/go2rtc
Restart=always
RestartSec=5

[Install]
WantedBy=multi-user.target
EOF

# ====== cloudflared ======
echo ">> Unduh cloudflared ($ARCH)"
curl -fL -o /usr/local/bin/cloudflared \
  "https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-linux-${ARCH}"
chmod +x /usr/local/bin/cloudflared

if [ -n "$TUNNEL_TOKEN" ]; then
  CF_CMD="/usr/local/bin/cloudflared tunnel --no-autoupdate run --token ${TUNNEL_TOKEN}"
else
  CF_CMD="/usr/local/bin/cloudflared tunnel --no-autoupdate --url http://127.0.0.1:1984"
fi

cat > /etc/systemd/system/cloudflared-cctv.service <<EOF
[Unit]
Description=Cloudflare Tunnel CCTV
After=network-online.target go2rtc.service
Wants=network-online.target

[Service]
ExecStart=${CF_CMD}
Restart=always
RestartSec=5

[Install]
WantedBy=multi-user.target
EOF

systemctl daemon-reload
systemctl enable go2rtc cloudflared-cctv >/dev/null 2>&1
systemctl restart go2rtc
systemctl restart cloudflared-cctv

# ====== Tampilkan link ======
echo ">> Menunggu link tunnel..."
if [ -n "$TUNNEL_TOKEN" ]; then
  echo "Tunnel permanen aktif. Buka hostname yang kamu atur di dashboard Cloudflare."
else
  URL=""
  for i in $(seq 1 30); do
    URL=$(journalctl -u cloudflared-cctv --no-pager 2>/dev/null \
      | grep -o 'https://[a-z0-9-]*\.trycloudflare\.com' | tail -1 || true)
    [ -n "$URL" ] && break
    sleep 1
  done
  echo
  echo "=============================================="
  echo " Link CCTV : ${URL:-belum muncul, cek: journalctl -u cloudflared-cctv}"
  echo " Login     : ${GO2RTC_USER} / (password yang kamu set)"
  echo " Stream    : ${URL}/stream.html?src=cctv1"
  echo " Catatan   : link berubah tiap restart. Cek ulang dengan:"
  echo "   journalctl -u cloudflared-cctv | grep trycloudflare | tail -1"
  echo "=============================================="
fi
