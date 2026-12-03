import socket,time,json,threading,base64,urllib.request,subprocess,random,re,os
from http.server import BaseHTTPRequestHandler,ThreadingHTTPServer
DNS="192.168.1.23"
AGH="http://127.0.0.1:3000"
AUSER="";APASS=""
try:
    _a=open(os.path.expanduser("~/.dash_auth")).read().split("\n");AUSER,APASS=_a[0],_a[1]
except Exception: pass
IFACE="eth0"
PORT=8080
H=[];S={"agh":None,"cl":[],"bw":{"rx":0,"tx":0}}
def sh(c):
    try: return subprocess.run(["su","-c",c],capture_output=True,timeout=8).stdout.decode()
    except Exception: return ""
def tcp(ip):
    t=time.time()
    try:
        socket.create_connection((ip,443),2).close();return round((time.time()-t)*1000)
    except Exception: return None
def dnsms():
    q=bytes([random.randrange(256),1,1,0,0,1,0,0,0,0,0,0])+b"".join(bytes([len(x)])+x.encode() for x in "google.com".split("."))+b"\x00\x00\x01\x00\x01"
    s=socket.socket(socket.AF_INET,socket.SOCK_DGRAM);s.settimeout(2);t=time.time()
    try:
        s.sendto(q,(DNS,53));s.recv(512);return round((time.time()-t)*1000)
    except Exception: return None
    finally: s.close()
def api(path):
    r=urllib.request.Request(AGH+path)
    if AUSER: r.add_header("Authorization","Basic "+base64.b64encode((AUSER+":"+APASS).encode()).decode())
    return json.load(urllib.request.urlopen(r,timeout=4))
def agh():
    try:
        d=api("/control/stats");names={}
        try:
            c=api("/control/clients")
            for a in (c.get("auto_clients") or []): names[a["ip"]]=a.get("name","")
            for a in (c.get("clients") or []):
                for i in a.get("ids",[]): names[i]=a.get("name","")
        except Exception: pass
        top={}
        for e in d.get("top_clients",[]):
            for k,v in e.items(): top[k]=v
        S["agh"]={"q":d["num_dns_queries"],"b":d["num_blocked_filtering"],"ms":round(d["avg_processing_time"]*1000)}
        S["names"]=names;S["top"]=top
    except Exception:
        S["agh"]=None
def clients():
    base=".".join(DNS.split(".")[:3])
    s=socket.socket(socket.AF_INET,socket.SOCK_DGRAM)
    for i in range(1,255):
        try: s.sendto(b"x",(base+"."+str(i),9))
        except Exception: pass
    s.close();time.sleep(2)
    out=sh("ip neigh")
    live=[]
    for l in out.splitlines():
        p=l.split()
        if len(p)>=5 and re.match(r"\d+\.\d+\.\d+\.\d+",p[0]) and "lladdr" in p:
            st=p[-1]
            if st!="FAILED": live.append({"ip":p[0],"mac":p[p.index("lladdr")+1],"st":st})
    names=S.get("names",{});top=S.get("top",{})
    for c in live:
        c["name"]=names.get(c["ip"],"");c["dns"]=top.get(c["ip"],0)
    live.sort(key=lambda c:-c["dns"])
    S["cl"]=live
def netdev():
    try: t=open("/proc/net/dev").read()
    except Exception: t=sh("cat /proc/net/dev")
    for l in t.splitlines():
        if l.strip().startswith(IFACE+":"):
            f=l.split(":")[1].split();return int(f[0]),int(f[8])
    return None
def temp():
    best=None
    for i in range(10):
        try:
            v=int(open("/sys/class/thermal/thermal_zone%d/temp"%i).read())
        except Exception:
            v=None
            o=sh("cat /sys/class/thermal/thermal_zone%d/temp"%i).strip()
            if o.lstrip("-").isdigit(): v=int(o)
        if v is None: continue
        v=v/1000 if abs(v)>1000 else v
        if 0<v<150 and (best is None or v>best): best=v
    return round(best) if best is not None else None
def sysinfo():
    o={"temp":S.get("temp")}
    try:
        m={l.split(":")[0]:int(l.split()[1]) for l in open("/proc/meminfo")}
        o["mem"]=round(100-m["MemAvailable"]*100/m["MemTotal"])
    except Exception: pass
    try: o["up"]=int(float(open("/proc/uptime").read().split()[0])//60)
    except Exception: pass
    return o
def loop():
    n=0;last=netdev();lt=time.time()
    while True:
        H.append({"t":int(time.time()),"cf":tcp("1.1.1.1"),"gg":tcp("8.8.8.8"),"dns":dnsms()})
        del H[:-180]
        cur=netdev();now=time.time()
        if cur and last and now>lt:
            S["bw"]={"rx":max(0,(cur[0]-last[0])/(now-lt)),"tx":max(0,(cur[1]-last[1])/(now-lt))}
        last=cur;lt=now
        if n%3==0: agh()
        if n%6==0: S["temp"]=temp()
        n+=1;time.sleep(10)
def cloop():
    time.sleep(15)
    while True:
        try: clients()
        except Exception: pass
        time.sleep(60)
PAGE=r"""<!doctype html><meta name=viewport content="width=device-width,initial-scale=1"><title>STB Monitor</title>
<style>body{margin:0;padding:14px;background:#121212;color:#eee;font:15px sans-serif}h1{font-size:18px;margin:0 0 12px}h2{font-size:15px;margin:18px 0 8px;color:#bbb}
.g{display:grid;grid-template-columns:1fr 1fr;gap:10px}.c{background:#1f1f1f;border-radius:12px;padding:12px}
.c b{display:block;font-size:21px;margin-top:4px}.s{grid-column:1/3;font-size:20px}.ok{color:#5cb870}.no{color:#ff6b4a}.w{color:#ffd24d}
canvas{width:100%;height:130px;background:#1f1f1f;border-radius:12px}small{color:#999}
.r{background:#1f1f1f;border-radius:12px;padding:10px 12px;margin-bottom:8px}.r div{display:flex;justify-content:space-between}
.bar{height:6px;background:#333;border-radius:3px;margin-top:6px}.bar i{display:block;height:6px;background:#5cb870;border-radius:3px}</style>
<h1>STB Monitor</h1><div class=g id=g></div>
<h2>Latensi</h2><canvas id=cv></canvas><small>Biru: Cloudflare · Kuning: Google · Hijau: DNS STB</small>
<h2 id=ct>Perangkat</h2><div id=cl></div>
<small>Angka kueri DNS = indikator keaktifan, bukan pemakaian data. Bandwidth per perangkat butuh data dari router.</small>
<script>
function dr(s,cl){const c=document.getElementById('cv'),x=c.getContext('2d'),w=c.width=c.clientWidth*2,h=c.height=260;
x.clearRect(0,0,w,h);let m=50;s.forEach(a=>a.forEach(v=>{if(v>m)m=v}));
s.forEach((a,i)=>{x.strokeStyle=cl[i];x.lineWidth=3;x.beginPath();let f=1;
a.forEach((v,j)=>{if(v==null){f=1;return}const X=j/Math.max(a.length-1,1)*w,Y=h-8-v/m*(h-16);f?x.moveTo(X,Y):x.lineTo(X,Y);f=0});x.stroke()});
x.fillStyle='#888';x.font='22px sans-serif';x.fillText(m+' ms',6,22)}
const f=v=>v==null?'<span class=no>timeout</span>':v+' ms';
const rate=b=>b>1048576?(b/1048576).toFixed(1)+' MB/s':(b/1024).toFixed(0)+' KB/s';
const esc=s=>String(s).replace(/[&<>]/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;'}[c]));
async function go(){try{const d=await(await fetch('/api')).json(),h=d.h,l=h[h.length-1]||{},a=d.a,y=d.y,b=d.bw;
const on=l.cf!=null||l.gg!=null;
const tc=y.temp==null?'':(y.temp>=75?'no':y.temp>=60?'w':'ok');
let t='<div class="c s">Internet: '+(on?'<span class=ok>ONLINE</span>':'<span class=no>OFFLINE</span>')+'</div>'+
'<div class=c>Ping Cloudflare<b>'+f(l.cf)+'</b></div><div class=c>Ping Google<b>'+f(l.gg)+'</b></div>'+
'<div class=c>DNS STB<b>'+f(l.dns)+'</b></div>'+
'<div class=c>AdGuard<b>'+(a?a.q+' kueri':'isi user/pass')+'</b>'+(a?'<small>blokir '+(a.q?(a.b*100/a.q).toFixed(1):0)+'%</small>':'')+'</div>'+
'<div class=c>Suhu STB<b class='+tc+'>'+(y.temp!=null?y.temp+'°C':'-')+'</b></div><div class=c>Memori<b>'+(y.mem!=null?y.mem+'%':'-')+'</b></div>'+
'<div class=c>Unduh STB<b>'+rate(b.rx)+'</b></div><div class=c>Unggah STB<b>'+rate(b.tx)+'</b></div>'+
'<div class="c s">Uptime: '+(y.up!=null?Math.floor(y.up/60)+' jam '+y.up%60+' menit':'-')+'</div>';
document.getElementById('g').innerHTML=t;
dr([h.map(r=>r.cf),h.map(r=>r.gg),h.map(r=>r.dns)],['#4da3ff','#ffd24d','#5cb870']);
const cl=d.cl;document.getElementById('ct').textContent='Perangkat ('+cl.length+')';
let mx=1;cl.forEach(c=>{if(c.dns>mx)mx=c.dns});
document.getElementById('cl').innerHTML=cl.length?cl.map(c=>'<div class=r><div><span>'+esc(c.name||c.ip)+'</span><span>'+c.dns+' kueri</span></div><small>'+c.ip+' · '+c.mac+'</small><div class=bar><i style="width:'+(c.dns*100/mx)+'%"></i></div></div>').join(''):'<small>Memindai jaringan, tunggu sekitar 30 detik...</small>'}catch(e){}}
go();setInterval(go,10000)
</script>"""
class R(BaseHTTPRequestHandler):
    def log_message(self,*a): pass
    def do_GET(self):
        if self.path=="/api":
            b=json.dumps({"h":H,"a":S["agh"],"y":sysinfo(),"bw":S["bw"],"cl":S["cl"]}).encode();ct="application/json"
        else:
            b=PAGE.encode();ct="text/html; charset=utf-8"
        self.send_response(200);self.send_header("Content-Type",ct);self.end_headers();self.wfile.write(b)
threading.Thread(target=loop,daemon=True).start()
threading.Thread(target=cloop,daemon=True).start()
ThreadingHTTPServer(("0.0.0.0",PORT),R).serve_forever()
