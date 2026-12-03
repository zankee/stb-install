#!/data/data/com.termux/files/usr/bin/sh
U="https://raw.githubusercontent.com/zankee/stb-install/refs/heads/main/dash2.py"
cd "$HOME" || exit 1
if [ -n "$1" ]; then
  printf '%s\n%s\n' "$1" "$2" > "$HOME/.dash_auth"
  chmod 600 "$HOME/.dash_auth"
fi
command -v python >/dev/null 2>&1 || pkg install -y python
curl -fsSL "$U" -o dash2.py.new && mv dash2.py.new dash2.py || { echo "Gagal unduh dash2.py"; exit 1; }
mkdir -p "$HOME/.termux/boot"
B="$HOME/.termux/boot/adguard.sh"
[ -f "$B" ] || printf '#!/data/data/com.termux/files/usr/bin/sh\ntermux-wake-lock\nsshd\n' > "$B"
grep -q dash2.py "$B" || echo 'nohup python ~/dash2.py > ~/dash.log 2>&1 &' >> "$B"
chmod +x "$B"
pkill -f dash2.py 2>/dev/null
nohup python "$HOME/dash2.py" > "$HOME/dash.log" 2>&1 &
sleep 3
if [ -f "$HOME/.dash_auth" ]; then echo "Login AdGuard: tersimpan"; else echo "Login AdGuard: belum diisi"; fi
echo "Selesai. Buka http://192.168.1.23:8080"
