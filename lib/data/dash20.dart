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
const _driver = r'''<script>(function(){
var D=window.Dash20,cv=document.getElementById('c'),post=function(o){try{window.DIDI.post(JSON.stringify(o))}catch(e){}};
var cfg={face:1,slots:{},red:7000},tgt={},cur={},hist=[],on=true,live=false,last=0,lt=0,sig='',own=[];
function fit(){var k=Math.min(innerWidth/1280,innerHeight/600),s=Math.max(640,Math.min(1920,Math.round(1280*k*(window.devicePixelRatio||1)/32)*32));
cv.style.width=Math.round(1280*k)+'px';cv.style.height=Math.round(600*k)+'px';if(cv.width!==s){cv.width=s;cv.height=Math.round(s*600/1280)}}
var soft={rpm:1,speed:1,map:1,boost:1,tps:1,maf:1};
function tick(n){if(!on)return;requestAnimationFrame(tick);if(n-last<32)return;last=n;
for(var k in tgt){var b=tgt[k],a=cur[k];cur[k]=soft[k]&&a!=null&&b!=null?a+(b-a)*.4:b}
var t=n/1000;if(live&&t-lt>.095){lt=t;var h={t:t};for(var q in cur)h[q]=cur[q];hist.push(h);while(hist.length>325||hist.length&&hist[0].t<t-30.15)hist.shift()}
try{var r=D.draw(cv,cfg.face,cur,{slots:cfg.slots,redline:cfg.red,hist:hist,alert:null,demo:false})||[],z=JSON.stringify(r.map(function(e){return [e.i,Math.round(e.x),Math.round(e.y),Math.round(e.w),Math.round(e.h)]}));
if(z!==sig){sig=z;post({t:'hits',h:r.map(function(e){return [e.i,e.x,e.y,e.w,e.h]})})}}catch(e){if(sig!=='x'){sig='x';post({t:'err',m:String(e)})}}}
window.PXA={on:function(v){if(!v)on=false},again:function(){if(!on){on=true;requestAnimationFrame(tick)}sig='';post({t:'ready'})}};
window.D20={set:function(c){own.forEach(function(k){delete D.vars[k];delete cur[k];delete tgt[k]});own=Object.keys(c.vars||{});own.forEach(function(k){D.vars[k]=c.vars[k]});cfg=c;sig='';hist=[]},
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
///  ตัดคำสั่งเปิดทิ้ง + ให้มีแต่หน้าปัดบนจอ · ใช้ซ้ำกับไฟล์ที่แอปรุ่น 1.2.4 เก็บไว้แล้วได้ (ไม่ต้องนำเข้าใหม่)
String dashFix(String html) {
  if (html.contains(_fixMark)) return html;
  return html
      .replaceFirst('</style></head>', '$_fixMark body>*:not(#c){display:none!important}#c{position:fixed;left:50%;top:50%;transform:translate(-50%,-50%)}</style></head>')
      .replaceAll(RegExp(r'window\.Dash20\.install\(\{[\s\S]*?\}\);?\s*(?=</script>)'), '');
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
