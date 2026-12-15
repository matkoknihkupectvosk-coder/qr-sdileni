#!/bin/bash
# 📱 Sdílení přes QR kód – soubory mezi Macem a telefonem přes Wi-Fi
# Spuštění:  curl -fsSL https://raw.githubusercontent.com/matkoknihkupectvosk-coder/qr-sdileni/main/sdileni.sh | bash
set -e

echo ""
echo "📱  Sdílení přes QR kód"
echo "────────────────────────"
echo "🔍  Kontroluji potřebné programy…"

DIR="$HOME/.qr-sdileni"
mkdir -p "$DIR"
export PATH="$HOME/.local/bin:$PATH"

# 1) Hledám Python 3.8+ (/usr/bin/python3 na Macu bez vývojářských nástrojů je jen zástupce – ten přeskočím)
PY=""
if [ "${QR_FORCE_UV:-0}" != "1" ]; then
  for c in python3.13 python3.12 python3.11 python3.10 python3.9 python3; do
    p=$(command -v "$c" 2>/dev/null) || continue
    if [ "$p" = "/usr/bin/python3" ] && [ "$(uname)" = "Darwin" ] && ! xcode-select -p >/dev/null 2>&1; then continue; fi
    if "$p" -c 'import sys; sys.exit(0 if sys.version_info >= (3, 8) else 1)' 2>/dev/null; then PY="$p"; break; fi
  done
fi

if [ -n "$PY" ]; then
  echo "  ✅  Python $("$PY" -c 'import platform; print(platform.python_version())') – už máte"
  # 2) Knihovna na QR kódy (ve vlastní složce, nic nemění v systému)
  if PYTHONPATH="$DIR/lib" "$PY" -c 'import qrcode' 2>/dev/null; then
    echo "  ✅  Knihovna na QR kódy – už máte"
  else
    echo "  ⬇️   Knihovna na QR kódy chybí – stahuji…"
    if "$PY" -m pip install --quiet --disable-pip-version-check --target "$DIR/lib" "qrcode>=7.4" >/dev/null 2>&1 \
       && PYTHONPATH="$DIR/lib" "$PY" -c 'import qrcode' 2>/dev/null; then
      echo "  ✅  Staženo"
    else
      echo "  ⚠️   Tímhle Pythonem to nejde, použiji náhradní cestu"
      PY=""
    fi
  fi
else
  echo "  ❌  Python 3 nenalezen"
fi

# 3) Záložní cesta: uv (stáhne si vlastní Python), jen když je potřeba
if [ -z "$PY" ]; then
  if command -v uv >/dev/null 2>&1; then
    echo "  ✅  Pomocník uv – už máte"
  else
    echo "  ⬇️   Stahuji pomocníka uv (jednorázově, bez hesla)…"
    curl -LsSf https://astral.sh/uv/install.sh | env UV_NO_MODIFY_PATH=1 sh >/dev/null 2>&1
    echo "  ✅  Staženo"
  fi
fi

# Vlastní program
cat > "$DIR/server.py" <<'PYTHON'
import os, sys, socket, secrets, json, html, subprocess, shutil, urllib.parse, time
from http.server import ThreadingHTTPServer, BaseHTTPRequestHandler
import qrcode, qrcode.image.svg

FOLDER = os.path.expanduser(sys.argv[1] if len(sys.argv) > 1 else "~/Desktop/Sdílení QR")
os.makedirs(FOLDER, exist_ok=True)
TOKEN = secrets.token_urlsafe(8)

def lan_ip():
    s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    try:
        s.connect(("10.255.255.255", 1)); return s.getsockname()[0]
    except Exception:
        return "127.0.0.1"
    finally:
        s.close()

def free_port(start=8080):
    for p in range(start, start + 200):
        with socket.socket() as s:
            try: s.bind(("", p)); return p
            except OSError: pass
    raise SystemExit("Nenašel jsem volný port.")

IP, PORT = lan_ip(), free_port()
URL = f"http://{IP}:{PORT}/?k={TOKEN}"

def qr_svg(data):
    img = qrcode.make(data, image_factory=qrcode.image.svg.SvgPathImage, box_size=12, border=2)
    return img.to_string(encoding="unicode")

def safe_name(name):
    name = os.path.basename(name.replace("\\", "/")).strip()
    name = "".join(c for c in name if c not in '\x00:') or "soubor"
    if name.startswith("."): name = "_" + name[1:]
    return name[:200]

def unique_path(name):
    base, ext = os.path.splitext(name)
    path, i = os.path.join(FOLDER, name), 1
    while os.path.exists(path):
        path = os.path.join(FOLDER, f"{base} ({i}){ext}"); i += 1
    return path

PAGE = r"""<!doctype html><html lang="cs"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>Sdílení QR</title><style>
*{box-sizing:border-box}body{margin:0;font-family:-apple-system,system-ui,sans-serif;background:#0f1220;color:#eef;min-height:100vh}
.w{max-width:640px;margin:auto;padding:20px}h1{font-size:22px;margin:6px 0 18px}
.drop{border:2px dashed #5b6cff;border-radius:18px;padding:34px 16px;text-align:center;background:#171b30;cursor:pointer;transition:.2s}
.drop.on{background:#232a55}.drop b{font-size:18px;display:block;margin-bottom:6px}.drop span{opacity:.7;font-size:14px}
.up{margin-top:12px}.bar{background:#232842;border-radius:10px;margin:8px 0;padding:10px 12px;font-size:14px}
.bar i{display:block;height:6px;border-radius:3px;background:#5b6cff;margin-top:6px;width:0;transition:width .15s}
h2{font-size:16px;margin:26px 0 8px;opacity:.85}
.f{display:flex;align-items:center;gap:10px;background:#171b30;border-radius:12px;padding:12px;margin:6px 0;text-decoration:none;color:inherit}
.f:active{background:#232a55}.n{flex:1;word-break:break-all}.s{opacity:.6;font-size:13px;white-space:nowrap}
.e{opacity:.6;text-align:center;padding:20px}
</style></head><body><div class="w">
<h1>📱 Sdílení s Macem</h1>
<label class="drop" id="d"><input type="file" id="i" multiple hidden>
<b>⬆️ Nahrát soubory do Macu</b><span>Klepněte nebo sem soubory přetáhněte</span></label>
<div class="up" id="u"></div>
<h2>⬇️ Soubory na Macu</h2><div id="l"><div class="e">Načítám…</div></div>
</div><script>
const fmt=b=>b<1024?b+' B':b<1048576?(b/1024).toFixed(0)+' kB':b<1073741824?(b/1048576).toFixed(1)+' MB':(b/1073741824).toFixed(2)+' GB';
const ic=n=>/\.(jpe?g|png|heic|gif|webp)$/i.test(n)?'🖼️':/\.(mp4|mov|m4v|avi)$/i.test(n)?'🎬':/\.(mp3|m4a|wav)$/i.test(n)?'🎵':/\.pdf$/i.test(n)?'📕':/\.(zip|rar|7z)$/i.test(n)?'🗜️':'📄';
async function load(){try{const r=await fetch('/api/list');const a=await r.json();const l=document.getElementById('l');
if(!a.length){l.innerHTML='<div class="e">Složka je zatím prázdná</div>';return}
l.innerHTML=a.map(f=>`<a class="f" href="/f/${encodeURIComponent(f.n)}" download><span>${ic(f.n)}</span><span class="n"></span><span class="s">${fmt(f.s)}</span></a>`).join('');
l.querySelectorAll('.n').forEach((e,i)=>e.textContent=a[i].n)}catch(e){}}
function send(file){const box=document.createElement('div');box.className='bar';box.textContent=file.name;const bar=document.createElement('i');box.appendChild(bar);
document.getElementById('u').prepend(box);const x=new XMLHttpRequest();x.open('POST','/upload?name='+encodeURIComponent(file.name));
x.upload.onprogress=e=>{if(e.lengthComputable)bar.style.width=(e.loaded/e.total*100)+'%'};
x.onload=()=>{if(x.status==200){box.firstChild.textContent='✅ '+file.name;bar.style.width='100%';load()}else box.firstChild.textContent='❌ '+file.name};
x.onerror=()=>box.firstChild.textContent='❌ '+file.name;x.send(file)}
const i=document.getElementById('i'),d=document.getElementById('d');
i.onchange=()=>{[...i.files].forEach(send);i.value=''};
['dragover','dragenter'].forEach(t=>d.addEventListener(t,e=>{e.preventDefault();d.classList.add('on')}));
['dragleave','drop'].forEach(t=>d.addEventListener(t,e=>{e.preventDefault();d.classList.remove('on')}));
d.addEventListener('drop',e=>[...e.dataTransfer.files].forEach(send));
load();setInterval(load,3000);
</script></body></html>"""

QR_PAGE = """<!doctype html><html lang="cs"><head><meta charset="utf-8"><title>QR – Sdílení</title><style>
body{margin:0;font-family:-apple-system,system-ui,sans-serif;background:#0f1220;color:#eef;display:flex;align-items:center;justify-content:center;min-height:100vh;text-align:center}
.q{background:#fff;padding:18px;border-radius:24px;display:inline-block}.q svg{width:340px;height:340px;display:block}
h1{font-size:26px}p{opacity:.75;font-size:15px}code{background:#232842;padding:4px 8px;border-radius:6px}
</style></head><body><div><h1>📱 Naskenujte telefonem</h1><div class="q">%SVG%</div>
<p>Telefon musí být ve stejné Wi-Fi jako tento Mac.</p><p><code>%URL%</code></p>
<p>Složka na Macu: <b>%FOLDER%</b><br>Sdílení ukončíte zavřením okna Terminálu (nebo Ctrl+C).</p></div></body></html>"""

class H(BaseHTTPRequestHandler):
    def log_message(self, *a): pass

    def local(self): return self.client_address[0] in ("127.0.0.1", "::1")

    def authed(self):
        if self.local(): return True
        c = self.headers.get("Cookie", "")
        return f"k={TOKEN}" in [x.strip() for x in c.split(";")]

    def out(self, code, body, ctype="text/html; charset=utf-8", extra=None):
        b = body.encode() if isinstance(body, str) else body
        self.send_response(code)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(b)))
        for k, v in (extra or {}).items(): self.send_header(k, v)
        self.end_headers(); self.wfile.write(b)

    def do_GET(self):
        u = urllib.parse.urlparse(self.path)
        q = urllib.parse.parse_qs(u.query)
        if u.path == "/" and q.get("k", [""])[0] == TOKEN:
            return self.out(302, "", extra={"Location": "/", "Set-Cookie": f"k={TOKEN}; Path=/; HttpOnly; SameSite=Lax"})
        if u.path == "/qr" and self.local():
            page = QR_PAGE.replace("%SVG%", qr_svg(URL)).replace("%URL%", html.escape(URL)).replace("%FOLDER%", html.escape(FOLDER))
            return self.out(200, page)
        if not self.authed():
            return self.out(403, "<meta name=viewport content='width=device-width'><h2 style='font-family:sans-serif'>🔒 Naskenujte QR kód na Macu znovu.</h2>")
        if u.path == "/":
            return self.out(200, PAGE)
        if u.path == "/api/list":
            files = []
            for n in os.listdir(FOLDER):
                p = os.path.join(FOLDER, n)
                if n.startswith(".") or not os.path.isfile(p): continue
                st = os.stat(p); files.append({"n": n, "s": st.st_size, "m": st.st_mtime})
            files.sort(key=lambda f: -f["m"])
            return self.out(200, json.dumps(files), "application/json")
        if u.path.startswith("/f/"):
            name = safe_name(urllib.parse.unquote(u.path[3:]))
            p = os.path.join(FOLDER, name)
            if not os.path.isfile(p): return self.out(404, "Soubor nenalezen")
            self.send_response(200)
            self.send_header("Content-Type", "application/octet-stream")
            self.send_header("Content-Length", str(os.path.getsize(p)))
            self.send_header("Content-Disposition", "attachment; filename*=UTF-8''" + urllib.parse.quote(name))
            self.end_headers()
            with open(p, "rb") as f: shutil.copyfileobj(f, self.wfile, 1024 * 1024)
            return
        self.out(404, "Nenalezeno")

    def do_POST(self):
        u = urllib.parse.urlparse(self.path)
        if u.path != "/upload" or not self.authed(): return self.out(403, "Zakázáno")
        name = safe_name(urllib.parse.parse_qs(u.query).get("name", ["soubor"])[0])
        left = int(self.headers.get("Content-Length", 0))
        dest = unique_path(name); tmp = dest + ".part"
        try:
            with open(tmp, "wb") as f:
                while left > 0:
                    chunk = self.rfile.read(min(left, 1024 * 1024))
                    if not chunk: break
                    f.write(chunk); left -= len(chunk)
            if left > 0: raise IOError("přerušeno")
            os.replace(tmp, dest)
        except Exception:
            if os.path.exists(tmp): os.remove(tmp)
            return self.out(500, "Chyba")
        print(f"  ⬆️  Přijato: {os.path.basename(dest)}", flush=True)
        self.out(200, "ok")

srv = ThreadingHTTPServer(("0.0.0.0", PORT), H)
print(f"\n✅  Sdílení běží!\n")
print(f"  📂  Složka:  {FOLDER}")
print(f"  🔗  Adresa:  {URL}\n")
print("  QR kód se otevřel v prohlížeči – naskenujte ho telefonem.")
print("  Když se Mac zeptá na příchozí připojení, klikněte na Povolit.")
print("  Ukončení: zavřete okno nebo stiskněte Ctrl+C.\n")
if sys.platform == "darwin" and os.environ.get("QR_NO_OPEN") != "1":
    subprocess.Popen(["open", f"http://127.0.0.1:{PORT}/qr"])
    subprocess.Popen(["open", FOLDER])
try:
    srv.serve_forever()
except KeyboardInterrupt:
    print("\n👋  Sdílení ukončeno.")
PYTHON

# 4) Spuštění
echo "🚀  Spouštím…"
if [ -n "$PY" ]; then
  PYTHONPATH="$DIR/lib" exec "$PY" "$DIR/server.py" "$@"
else
  exec uv run --quiet --python 3.12 --with "qrcode>=7.4" "$DIR/server.py" "$@"
fi
