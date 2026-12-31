// dash20.dart — หน้าปัดชุด "Didi 20 แบบ" ทีละแบบเป็นหน้าเกจของตัวเอง (เฉพาะ Didi Launcher)
//  ตัววาดอยู่ในไฟล์ Didi Monitor ของผู้ใช้ (.apk / .html รุ่น 1.12+) — แอปไม่ได้แถม ดึงออกมาเก็บในเครื่องนี้เท่านั้น
//  ไฟล์ .json (DidiMonitor.GaugePresets) มีแค่ เลขแบบ + ค่าในแต่ละช่อง ไม่มีตัววาด
import 'dart:convert';
import 'dart:typed_data';

/// หน้าปัด 1 แบบ: เลข · ชื่อ · ค่าที่ตั้งไว้ในแต่ละช่อง
class DashFace {
  const DashFace(this.no, this.name, [this.slots = const {}]);
  final int no;
  final String name;
  final Map<String, String> slots;
  String get id => 'd20-${no.toString().padLeft(2, '0')}';
  String get title => '${no.toString().padLeft(2, '0')} $name';
}

final _key = RegExp(r'^[A-Za-z][A-Za-z0-9]{0,23}$');

/// .json ของ Didi Monitor → รายการหน้าปัด · null = ไม่ใช่ไฟล์แบบนี้
List<DashFace>? dashPresets(Uint8List b) {
  if (b.length > 4 << 20) return null;
  try {
    final j = jsonDecode(utf8.decode(b));
    if (j is! Map || j['format'] != 'DidiMonitor.GaugePresets' || j['pages'] is! List) return null;
    final out = <DashFace>[];
    for (final p in (j['pages'] as List).whereType<Map>()) {
      final n = p['rendererId'] ?? p['id'];
      if (n is! int || n < 1 || n > 99) continue;
      final s = p['slotOverrides'];
      out.add(DashFace(n, '${p['name'] ?? 'แบบ $n'}'.replaceAll(RegExp(r'[|\r\n]'), ' '), {
        if (s is Map)
          for (final e in s.entries)
            if (int.tryParse('${e.key}') != null && _key.hasMatch('${e.value}')) '${e.key}': '${e.value}',
      }));
    }
    return out;
  } catch (_) {
    return null;
  }
}

/// ตัวขับ: วาดหน้าเดียวเต็มจอ รับค่าจากแอป · บอกตำแหน่งช่องกลับไปให้กดค้างเปลี่ยนค่าได้
const _driver = r'''<script>/*d20drv*/(function(){
var D=window.Dash20,cv=document.getElementById('c'),post=function(o){try{window.DIDI.post(JSON.stringify(o))}catch(e){}};
var cfg={face:1,slots:{},red:7000},tgt={},cur={},hist=[],on=true,live=false,last=0,lt=0,sig='',own=[];
function fit(){var k=Math.min(innerWidth/1280,innerHeight/600),s=Math.max(640,Math.min(1920,Math.round(1280*k*(window.devicePixelRatio||1)/32)*32));
cv.style.width=Math.round(1280*k)+'px';cv.style.height=Math.round(600*k)+'px';if(cv.width!==s){cv.width=s;cv.height=Math.round(s*600/1280)}}
/* ค่าที่ตัววาดเขียนตายตัวในหน้า (เกียร์ ความเร็ว เวลารอบ ฯลฯ) → ให้กดค้างเปลี่ยนได้ด้วย
   ครอบตัวช่วยวาด: เปลี่ยนเฉพาะตัวเลข + ชื่อ + หน่วยของค่านั้น · เข็ม / แถบที่พิมพ์สเกลไว้แล้วไม่แตะ (เลขจะไม่ตรงสเกล) */
var FK=['gear','speed','lap','time','best','last','delta','trip','fuel','map'],LAB={gear:['GEAR'],speed:['SPEED'],lap:['LAP'],time:['CURRENT LAP','LAP TIME'],best:['BEST LAP','BEST'],last:['LAST LAP','LAST'],delta:['DELTA'],trip:['TRIP'],fuel:['FUEL'],map:['MAP']},
raw={},fixH=[],mode={},hasLab={},pc=document.createElement('canvas');pc.width=1280;pc.height=600;
var real=function(k){return k.charAt(0)==='~'?k.slice(1):k},mk=function(k){return String.fromCharCode(0xE000+FK.indexOf(k))},clean=function(s){return s.replace(/[\uE000-\uE00F]/g,'')};
var nrm=function(s){return s.replace(/\s+/g,' ').trim()};
function probe(){fixH=[];mode={};hasLab={};var o=raw[cfg.face];if(!o)return;var fn={},box={},cur=null,slotK={},base=1;
var add=function(k,c,x0,y0,x1,y1){var m=c.getTransform?c.getTransform():null;if(!m)return;[[x0,y0],[x1,y0],[x0,y1],[x1,y1]].forEach(function(p){var X=m.a*p[0]+m.c*p[1]+m.e,Y=m.b*p[0]+m.d*p[1]+m.f,b=box[k]||(box[k]=[1e9,1e9,-1e9,-1e9]);b[0]=Math.min(b[0],X);b[1]=Math.min(b[1],Y);b[2]=Math.max(b[2],X);b[3]=Math.max(b[3],Y)})};
D[cfg.face]=function(u){var w=Object.create(u);['n','v','label','unit','frac','range'].forEach(function(f){w[f]=function(k){var q=real(k),sl=q!==k,r=u[f](q);if(f!=='n')cur=null;if(sl||FK.indexOf(q)<0)return r;(fn[q]=fn[q]||{})[f]=1;if(f==='v'){cur=q;return mk(q)+r}return r}});
w.slot=function(i,k,x,y,ww,h){cur=null;return '~'+u.slot(i,k,x,y,ww,h)};
w.poly=function(p,c){if(cur&&!(mode[cur]==='t'))p.forEach(function(a){add(cur,u.c,a[0],a[1],a[0],a[1])});u.poly(p,c)};
w.text=function(s,x,y,z,c,al,mw,f,wt){s=String(s);var t=clean(s);u.text(t,x,y,z,c,al,mw,f,wt);var tw=Math.min(u.c.measureText(t).width,mw||1280),l=al==='left'?x:al==='right'?x-tw:x-tw/2;
FK.forEach(function(k){if(s.indexOf(mk(k))>=0){if(mode[k]!=='t'){mode[k]='t';delete box[k]}if(t.indexOf('\u2022')>=0){var a=s.split('\u2022'),i=a[0].indexOf(mk(k))>=0?0:1;add(k,u.c,l+tw*(i?.5:0),y-z/2,l+tw*(i?1:.5),y+z/2)}else add(k,u.c,l,y-z/2,l+tw,y+z/2)}if(LAB[k].some(function(q){return nrm(t).indexOf(q)===0&&!/PRESS|RATE|TEMP/.test(t)}))hasLab[k]=1});if(s===t)cur=null};
o(w)};
try{D.draw(pc,cfg.face,D.demo(8.25),{slots:cfg.slots,redline:99999,hist:[],demo:false})}catch(e){}
D[cfg.face]=o;
FK.forEach(function(k,i){var f=fn[k],b=box[k];if(!f||!b||!f.v||f.range&&!f.label&&f.n)return;
if(f.n&&k!=='delta'&&k!=='fuel')return;if(f.frac&&(f.n||!f.label))return;
var x=(b[0]+b[2])/2,y=(b[1]+b[3])/2,W=Math.max(120,b[2]-b[0]+24),H=Math.max(84,b[3]-b[1]+28);fixH.push([20+i,x-W/2,y-H/2,W,H])})}
function wrap(){var F=cfg.face,o=raw[F]||(raw[F]=D[F]);if(!o)return;D[F]=o;probe();var fx={};fixH.forEach(function(h){var k=FK[h[0]-20],v=(cfg.fix||{})[k];if(v&&D.vars[v])fx[k]=v});if(!Object.keys(fx).length)return;
D[F]=function(u){var w=Object.create(u);['n','v','label','unit','frac','range'].forEach(function(f){w[f]=function(k){var q=real(k);if(f==='n'&&k==='delta'&&fx.delta)return null;if(q!==k||!fx[q]||f==='n')return u[f](q);var r=u[f](fx[q]);return f==='v'&&mode[q]==='t'?mk(q)+r:r}});
w.slot=function(i,k,x,y,ww,h){var r=u.slot(i,k,x,y,ww,h);return fx[r]?'~'+r:r};
w.text=function(s,x,y,z,c,al,mw,f,wt){if(fx.gear&&(F===12||F>13&&F<17)&&nrm(clean(String(s)))==='GEAR'){u.c.font='700 '+z+'px '+(f||'D20')+',sans-serif';return u.text(u.label(fx.gear),x,y,z,c,al,u.c.measureText('GEAR').width*1.35,f,wt)}s=String(s).split('\u2022').map(function(p){for(var k in fx){var nl=u.label(fx[k]),nu=u.unit(fx[k]),t=nrm(clean(p)),ou=D.vars[k][1];
if(p.indexOf(mk(k))>=0){var i=p.indexOf(mk(k)),pre=nrm(clean(p.slice(0,i))),val=u.v(fx[k]),rest=nrm(p.slice(i+1+val.length));if(LAB[k].indexOf(pre)>=0)return ' '+nl+'  '+val+(nu?' '+nu:'')+' ';if(rest)return pre+(hasLab[k]?'':nl+' ')+val+(nu?' '+nu:'');return clean(p)}
if(LAB[k].indexOf(t)>=0)return nl+(k==='speed'||!nu?'':'  '+nu);
if(ou&&LAB[k].some(function(q){return t===q+' '+ou}))return nl+(nu?'  '+nu:'');
if(k==='speed'&&t===ou)return hasLab[k]?nu:nl+(nu?'  '+nu:'')}return p}).join('\u2022');u.text(clean(s),x,y,z,c,al,mw,f,wt)};o(w)}}
var soft={rpm:1,speed:1,map:1,boost:1,tps:1,maf:1};
function tick(n){if(!on)return;requestAnimationFrame(tick);if(n-last<32)return;last=n;
for(var k in tgt){var b=tgt[k],a=cur[k];cur[k]=soft[k]&&a!=null&&b!=null?a+(b-a)*.4:b}
var t=n/1000;if(live&&t-lt>.095){lt=t;var h={t:t};for(var q in cur)h[q]=cur[q];hist.push(h);while(hist.length>325||hist.length&&hist[0].t<t-30.15)hist.shift()}
try{var r=D.draw(cv,cfg.face,cur,{slots:cfg.slots,redline:cfg.red,hist:hist,alert:null,demo:false})||[],z=JSON.stringify(r.map(function(e){return [e.i,Math.round(e.x),Math.round(e.y),Math.round(e.w),Math.round(e.h)]}));
if(z!==sig){sig=z;post({t:'hits',h:r.map(function(e){return [e.i,e.x,e.y,e.w,e.h]}).concat(fixH)})}}catch(e){if(sig!=='x'){sig='x';post({t:'err',m:String(e)})}}}
window.PXA={on:function(v){if(!v)on=false},again:function(){if(!on){on=true;requestAnimationFrame(tick)}sig='';post({t:'ready'})}};
window.D20={set:function(c){own.forEach(function(k){delete D.vars[k];delete cur[k];delete tgt[k]});own=Object.keys(c.vars||{});own.forEach(function(k){D.vars[k]=c.vars[k]});if(raw[cfg.face])D[cfg.face]=raw[cfg.face];cfg=c;sig='';hist=[];try{wrap()}catch(e){fixH=[];if(raw[cfg.face])D[cfg.face]=raw[cfg.face];post({t:'err',m:'wrap '+e})}},
live:function(v,s){live=v;tgt=D.from(s);if(!v)cur={}}};
addEventListener('resize',fit);fit();tgt=D.from({});
var go=function(){requestAnimationFrame(tick);post({t:'ready'})};
if(document.fonts&&document.fonts.load)Promise.all(['D20','D20I','D20R'].map(function(f){return document.fonts.load('700 26px '+f)})).then(go,go);else go();
})();</script>''';

const _poly = r'''<script>if(!window.globalThis)window.globalThis=window;
if(!Array.prototype.at)Array.prototype.at=function(i){return this[i<0?this.length+i:i]};
if(!Array.prototype.flat)Array.prototype.flat=function(){return [].concat.apply([],this)};
if(!Object.fromEntries)Object.fromEntries=function(e){var o={};for(var p of e)o[p[0]]=p[1];return o};
if(!CanvasRenderingContext2D.prototype.roundRect)CanvasRenderingContext2D.prototype.roundRect=function(x,y,w,h,r){r=Math.min(r,w/2,h/2);this.moveTo(x+r,y);this.arcTo(x+w,y,x+w,y+h,r);this.arcTo(x+w,y+h,x,y+h,r);this.arcTo(x,y+h,x,y,r);this.arcTo(x,y,x+w,y,r);this.closePath()};</script>''';

/// หน้า Didi Monitor → หน้าเล็ก ๆ ที่มีแค่ตัววาด 20 แบบ (~0.6 MB จาก ~54 MB) · null = ไม่มีตัววาดชุดนี้
String? dashEngine(Uint8List html) {
  // ไฟล์ส่วนใหญ่เป็น base64 (ASCII) → หาตำแหน่งจากไบต์ ถอดเป็นข้อความเฉพาะท่อนที่ใช้
  final a = _find(html, 'window.Dash20={}');
  if (a < 0) return null;
  final s0 = _back(html, '<script', a), s1 = _find(html, '</script>', a);
  if (s0 < 0 || s1 < 0) return null;
  final b0 = html.indexOf(0x3E, s0) + 1; // หลัง >
  final code = utf8.decode(Uint8List.sublistView(html, b0, s1), allowMalformed: true);
  final names = dashNames(code);
  if (names.length < 2 || !code.contains('D.draw=')) return null;
  final fonts = StringBuffer();
  for (var i = _find(html, '@font-face'); i >= 0; i = _find(html, '@font-face', i + 10)) {
    final e = html.indexOf(0x7D, i); // }
    if (e < 0) break;
    final head = ascii.decode(Uint8List.sublistView(html, i, i + 80 > e ? e : i + 80), allowInvalid: true);
    if (RegExp(r'''font-family:\s*["']?D20''').hasMatch(head)) fonts.write(ascii.decode(Uint8List.sublistView(html, i, e + 1), allowInvalid: true));
  }
  // ในแอป (.apk) ฟอนต์อยู่เป็นรายการใน JS: ["D20", "700", "<base64>"]
  if (fonts.isEmpty) {
    for (var i = _find(html, '["D20'); i >= 0; i = _find(html, '["D20', i + 5)) {
      final m = RegExp(r'^\["(D20\w?)",\s*"(\d+)",\s*"').firstMatch(ascii.decode(Uint8List.sublistView(html, i, i + 40 > html.length ? html.length : i + 40), allowInvalid: true));
      if (m == null) continue;
      final b = i + m.end, e = html.indexOf(0x22, b); // "
      if (e < 0) break;
      fonts.write('@font-face{font-family:${m[1]};font-weight:${m[2]};src:url(data:font/ttf;base64,${ascii.decode(Uint8List.sublistView(html, b, e), allowInvalid: true)}) format("truetype")}');
    }
  }
  return dashFix('<!--dash20 ${jsonEncode(names)}-->\n<!doctype html><html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">'
      '<style>$fonts html,body{margin:0;height:100%;background:#060910;overflow:hidden}body{display:flex;align-items:center;justify-content:center}</style></head>'
      '<body><canvas id="c" width="1280" height="600"></canvas>$_poly<script>$code</script>$_driver</body></html>');
}

const _fixMark = '/*d20fix1*/';

/// ตัววาดจากหน้าพรีวิว (.html) เปิด "หน้าเลือกหน้าปัด" ของมันเองต่อท้าย → ไปเบียดหน้าปัดจนเลื่อนออกนอกจอ
///  ตัดคำสั่งเปิดทิ้ง + ให้มีแต่หน้าปัดบนจอ + ใส่ตัวขับรุ่นล่าสุด · ใช้ซ้ำกับไฟล์ที่แอปรุ่นก่อนเก็บไว้ได้ (ไม่ต้องนำเข้าใหม่)
String dashFix(String html) {
  var h = html;
  if (!h.contains(_fixMark)) {
    h = h
        .replaceFirst('</style></head>', '$_fixMark body>*:not(#c){display:none!important}#c{position:fixed;left:50%;top:50%;transform:translate(-50%,-50%)}</style></head>')
        .replaceAll(RegExp(r'window\.Dash20\.install\(\{[\s\S]*?\}\);?\s*(?=</script>)'), '');
  }
  // ตัวขับ = สคริปต์สุดท้ายของหน้า
  final i = h.lastIndexOf('<script>');
  return i > 0 && !h.endsWith('$_driver</body></html>') ? '${h.substring(0, i)}$_driver</body></html>' : h;
}

/// ชื่อหน้าปัดในตัววาด (ดัชนี = เลขแบบ · ช่อง 0 ว่าง)
List<String> dashNames(String code) {
  final m = RegExp(r'D\.names=\[([^\]]*)\]').firstMatch(code);
  if (m == null) return const [];
  return [for (final x in RegExp(r"'([^']*)'").allMatches(m[1]!)) x[1]!];
}

/// ชื่อจากหัวไฟล์ตัววาดที่เก็บไว้
List<String> dashEngineNames(String head) {
  final m = RegExp(r'^<!--dash20 (\[.*?\])-->').firstMatch(head);
  try {
    return m == null ? const [] : (jsonDecode(m[1]!) as List).cast<String>();
  } catch (_) {
    return const [];
  }
}

/// ค่าที่เขียนตายตัวในหน้าปัด (ช่องที่ 20 + ดัชนี) — ลำดับเดียวกับ FK ในตัวขับ
const kDashFixed = ['gear', 'speed', 'lap', 'time', 'best', 'last', 'delta', 'trip', 'fuel', 'map'];

int _find(Uint8List d, String s, [int from = 0]) {
  final k = ascii.encode(s), n = d.length - k.length, a = k[0];
  outer:
  for (var i = from; i <= n; i++) {
    if (d[i] != a) continue;
    for (var j = 1; j < k.length; j++) {
      if (d[i + j] != k[j]) continue outer;
    }
    return i;
  }
  return -1;
}

int _back(Uint8List d, String s, int from) {
  final k = ascii.encode(s);
  outer:
  for (var i = from - k.length; i >= 0; i--) {
    for (var j = 0; j < k.length; j++) {
      if (d[i + j] != k[j]) continue outer;
    }
    return i;
  }
  return -1;
}
