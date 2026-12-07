#!/data/data/com.termux/files/usr/bin/bash
# Alamat tetap namaproject.web.app -> redirect otomatis ke link trycloudflare terbaru
#
# MODE=deploy : di HP/perangkat apa saja (pasang firebase-tools, deploy halaman + rules)
# MODE=sync   : di STB (kirim link tunnel ke Firebase otomatis tiap start)
# MODE=all    : keduanya di satu perangkat (default)
#
# deploy: butuh FB_PROJECT FB_DB FB_EMAIL
# sync  : butuh FB_API_KEY FB_DB FB_EMAIL FB_PASS (dan install-termux.sh sudah dijalankan)
set -e

MODE="${MODE:-all}"
case "$MODE" in
  deploy) NEED="FB_PROJECT FB_DB FB_EMAIL" ;;
  sync)   NEED="FB_API_KEY FB_DB FB_EMAIL FB_PASS" ;;
  all)    NEED="FB_PROJECT FB_API_KEY FB_DB FB_EMAIL FB_PASS" ;;
  *) echo "MODE harus deploy, sync, atau all"; exit 1 ;;
esac
for v in $NEED; do
  if [ -z "${!v}" ]; then echo "Kurang variabel: $v"; exit 1; fi
done
FB_DB="${FB_DB%/}"

# ====================== DEPLOY ======================
do_deploy() {
  echo ">> Pasang nodejs + firebase-tools (bisa beberapa menit)"
  pkg install -y nodejs
  npm install -g firebase-tools

  W="$HOME/firebase-site"
  mkdir -p "$W/public"
  cd "$W"

  cat > firebase.json <<'EOF'
{
  "hosting": { "public": "public" },
  "database": { "rules": "database.rules.json" }
}
EOF

  cat > database.rules.json <<'EOF'
{
  "rules": {
    ".read": false,
    ".write": false,
    "cctv": {
      "url": {
        ".read": true,
        ".write": "auth != null && auth.token.email == '__EMAIL__'",
        ".validate": "newData.isString() && newData.val().matches(/^https:\\/\\/[a-z0-9-]+\\.trycloudflare\\.com$/)"
      }
    }
  }
}
EOF
  sed -i "s|__EMAIL__|${FB_EMAIL}|" database.rules.json

  cat > public/index.html <<'EOF'
<!doctype html>
<html lang="id">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>CCTV</title>
</head>
<body style="font-family:sans-serif;text-align:center;padding:3em 1em">
<h2>Membuka CCTV...</h2>
<p id="m">Mengambil alamat terbaru</p>
<script>
fetch("__DB__/cctv/url.json", {cache: "no-store"})
  .then(function (r) { return r.json(); })
  .then(function (u) {
    if (typeof u !== "string" || !/^https:\/\/[a-z0-9-]+\.trycloudflare\.com$/.test(u)) throw 0;
    var t = u + "/stream.html?src=cctv1";
    var a = document.createElement("a");
    a.href = t;
    a.textContent = "Klik di sini jika tidak otomatis";
    var m = document.getElementById("m");
    m.textContent = "";
    m.appendChild(a);
    location.replace(t);
  })
  .catch(function () {
    document.getElementById("m").textContent = "CCTV sedang offline atau link belum tersedia.";
  });
</script>
</body>
</html>
EOF
  sed -i "s|__DB__|${FB_DB}|" public/index.html

  echo ">> Login Firebase (buka link di browser HP, lalu tempel kodenya)"
  firebase login --no-localhost

  echo ">> Deploy"
  firebase deploy --only hosting,database --project "$FB_PROJECT"
  echo "Alamat tetap: https://${FB_PROJECT}.web.app"
}

# ====================== SYNC (STB) ======================
do_sync() {
  [ -f "$HOME/start-cctv.sh" ] || { echo "Jalankan install-termux.sh dulu"; exit 1; }
  command -v curl >/dev/null || pkg install -y curl

  {
    printf 'FB_API_KEY=%q\n' "$FB_API_KEY"
    printf 'FB_DB=%q\n' "$FB_DB"
    printf 'FB_EMAIL=%q\n' "$FB_EMAIL"
    printf 'FB_PASS=%q\n' "$FB_PASS"
  } > "$HOME/firebase.env"
  chmod 600 "$HOME/firebase.env"

  cat > "$HOME/push-url.sh" <<'EOF'
#!/data/data/com.termux/files/usr/bin/bash
. "$HOME/firebase.env"
URL=""
for i in $(seq 1 90); do
  URL=$(grep -o 'https://[a-z0-9-]*\.trycloudflare\.com' "$HOME/cloudflared.log" 2>/dev/null | tail -1)
  [ -n "$URL" ] && break
  sleep 1
done
[ -z "$URL" ] && { echo "Link tunnel tidak ditemukan"; exit 1; }

for i in $(seq 1 12); do
  TOKEN=$(curl -s -X POST \
    "https://identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=${FB_API_KEY}" \
    -H 'Content-Type: application/json' \
    -d "{\"email\":\"${FB_EMAIL}\",\"password\":\"${FB_PASS}\",\"returnSecureToken\":true}" \
    | sed -n 's/.*"idToken": *"\([^"]*\)".*/\1/p')
  if [ -n "$TOKEN" ]; then
    R=$(curl -s -X PUT "${FB_DB}/cctv/url.json?auth=${TOKEN}" -d "\"${URL}\"")
    echo "Terkirim: $R"
    exit 0
  fi
  sleep 5
done
echo "Gagal login Firebase"
exit 1
EOF
  chmod +x "$HOME/push-url.sh"

  grep -q push-url "$HOME/start-cctv.sh" || \
    echo '"$HOME/push-url.sh" > "$HOME/push-url.log" 2>&1 &' >> "$HOME/start-cctv.sh"
  mkdir -p "$HOME/.termux/boot"
  cp "$HOME/start-cctv.sh" "$HOME/.termux/boot/start-cctv.sh"

  echo ">> Kirim link sekarang"
  "$HOME/push-url.sh" || true
}

case "$MODE" in
  deploy) do_deploy ;;
  sync)   do_sync ;;
  all)    do_deploy; do_sync ;;
esac

echo
echo "Selesai (MODE=$MODE)."
