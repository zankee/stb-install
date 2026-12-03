import socket,time,json,threading,base64,urllib.request,os,random
from http.server import BaseHTTPRequestHandler,ThreadingHTTPServer
DNS="192.168.1.23"
AGH="http://127.0.0.1:3000"
AUSER="";APASS=""
H=[];A=[None]
def tcp(ip):
    t=time.time()
    try:
        socket.create_connection((ip,443),2).close();return round((time.time()-t)*1000)
    except: return None
def dns():
    q=bytes([random.randrange(256),1,1,0,0,1,0,0,0,0,0,0])+b"".join(bytes([len(x)])+x.encode() for x in "google.com".split("."))+b"\x00\x00\x01\x00\x01"
    s=socket.socket(socket.AF_INET,socket.SOCK_DGRAM);s.settimeout(2);t=time.time()
    try:
        s.sendto(q,(DNS,53));s.recv(512);return round((time.time()-t)*1000)
    except: return None
    finally: s.close()
def agh():
    try:
        r=urllib.request.Request(AGH+"/control/stats")
        if AUSER: r.add_header("Authorization","Basic "+base64.b64encode((AUSER+":"+APASS).encode()).decode())
        d=json.load(urllib.request.urlopen(r,timeout=3))
        return {"q":d["num_dns_queries"],"b":d["num_blocked_filtering"],"ms":round(d["avg_processing_time"]*1000)}
    except: return None
def sysinfo():
    o={}
    try:
        v=int(open("/sys/class/thermal/thermal_zone0/temp").read())
        o["temp"]=round(v/1000 if v>1000 else v)
    except: pass
    try:
        m={l.split(":")[0]:int(l.split()[1]) for l in open("/proc/meminfo")}
        o["mem"]=round(100-m["MemAvailable"]*100/m["MemTotal"])
    except: pass
    try: o["up"]=int(float(open("/proc/uptime").read().split()[0])//60)
    except: pass
    return o
def loop():
    n=0
    while True:
        H.append({"t":int(time.time()),"cf":tcp("1.1.1.1"),"gg":tcp("8.8.8.8"),"dns":dns()})
        del H[:-180]
        if n%3==0: A[0]=agh()
        n+=1;time.sleep(10)
PAGE=r"""<!doctype html><meta name=viewport content="width=device-width,initial-scale=1"><title>STB Monitor</title>
<style>body{margin:0;padding:14px;background:#121212;color:#eee;font:15px sans-serif}h1{font-size:18px;margin:0 0 12px}
.g{display:grid;grid-template-columns:1fr 1fr;gap:10px}.c{background:#1f1f1f;border-radius:12px;padding:12px}
.c b{display:block;font-size:22px;margin-top:4px}.s{grid-column:1/3;font-size:20px}.ok{color:#5cb870}.no{color:#ff6b4a}
canvas{width:100%;height:130px;background:#1f1f1f;border-radius:12px;margin-top:10px}small{color:#999}</style>
<h1>STB Monitor</h1><div class=g id=g></div>
<canvas id=cv></canvas><small>Biru: Cloudflare · Kuning: Google · Hijau: DNS STB (ms) · refresh 10 dtk</small>
<script>
function dr(s,cl){const c=document.getElementById('cv'),x=c.getContext('2d'),w=c.width=c.clientWidth*2,h=c.height=260;
x.clearRect(0,0,w,h);let m=50;s.forEach(a=>a.forEach(v=>{if(v>m)m=v}));
s.forEach((a,i)=>{x.strokeStyle=cl[i];x.lineWidth=3;x.beginPath();let f=1;
a.forEach((v,j)=>{if(v==null){f=1;return}const X=j/Math.max(a.length-1,1)*w,Y=h-8-v/m*(h-16);f?x.moveTo(X,Y):x.lineTo(X,Y);f=0});x.stroke()});
x.fillStyle='#888';x.font='22px sans-serif';x.fillText(m+' ms',6,22)}
const f=v=>v==null?'<span class=no>timeout</span>':v+' ms';
async function go(){try{const d=await(await fetch('/api')).json(),h=d.h,l=h[h.length-1]||{},a=d.a,y=d.y;
const on=l.cf!=null||l.gg!=null;
let t='<div class="c s">Internet: '+(on?'<span class=ok>ONLINE</span>':'<span class=no>OFFLINE</span>')+'</div>'+
'<div class=c>Ping Cloudflare<b>'+f(l.cf)+'</b></div><div class=c>Ping Google<b>'+f(l.gg)+'</b></div>'+
'<div class=c>DNS STB<b>'+f(l.dns)+'</b></div>'+
'<div class=c>AdGuard<b>'+(a?a.q+' kueri':'isi user/pass')+'</b>'+(a?'<small>blokir '+(a.q?(a.b*100/a.q).toFixed(1):0)+'% · '+a.ms+' ms rata-rata</small>':'')+'</div>'+
'<div class=c>Suhu<b>'+(y.temp!=null?y.temp+'°C':'-')+'</b></div><div class=c>Memori<b>'+(y.mem!=null?y.mem+'%':'-')+'</b></div>'+
'<div class="c s">Uptime: '+(y.up!=null?Math.floor(y.up/60)+' jam '+y.up%60+' menit':'-')+'</div>';
document.getElementById('g').innerHTML=t;dr([h.map(r=>r.cf),h.map(r=>r.gg),h.map(r=>r.dns)],['#4da3ff','#ffd24d','#5cb870'])}catch(e){}}
go();setInterval(go,10000)
</script>"""
class R(BaseHTTPRequestHandler):
    def log_message(self,*a): pass
    def do_GET(self):
        if self.path=="/api":
            b=json.dumps({"h":H,"a":A[0],"y":sysinfo()}).encode();ct="application/json"
        else:
            b=PAGE.encode();ct="text/html; charset=utf-8"
        self.send_response(200);self.send_header("Content-Type",ct);self.end_headers();self.wfile.write(b)
threading.Thread(target=loop,daemon=True).start()
ThreadingHTTPServer(("0.0.0.0",8080),R).serve_forever()
