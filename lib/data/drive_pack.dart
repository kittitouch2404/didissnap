// drive_pack.dart — หน้ารถ 3D ที่ผู้ใช้นำเข้าเอง (แอป Didi Monitor .apk / .zip / .html) · Didi Launcher
//  แอปไม่ได้แถมไฟล์นี้: โมเดลรถบางคันห้ามใช้เชิงพาณิชย์ (CC BY-NC-SA) → ผู้ใช้เลือกไฟล์ของตัวเอง เก็บในเครื่องนี้เท่านั้น
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:archive/archive.dart';

/// ตัวเชื่อมที่แทรกในหน้า: คำสั่งจากหน้า → แอป · ค่ารถจากแอป → หน้า (รูปแบบเดิมของ Didi Monitor)
const kDriveShim = r'''<script>(function(){
if(!window.globalThis)window.globalThis=window;
if(!Array.prototype.at)Array.prototype.at=function(i){return this[i<0?this.length+i:i]};
if(!Array.prototype.flat)Array.prototype.flat=function(){return [].concat.apply([],this)};
if(!Object.fromEntries)Object.fromEntries=function(e){var o={};for(var p of e)o[p[0]]=p[1];return o};
var att=false,hold=false,first=true,post=function(o){try{window.DIDI.post(JSON.stringify(o))}catch(e){}};
window.Didis={send:function(a,b){a=String(a);if(a==='disconnect'){hold=att;att=false}post({t:'cmd',a:a,b:b==null?'':String(b)});return true},saveCsv:function(s,m){post({t:'csv',s:s,m:m});return true}};
window.PXA={on:function(){},again:function(){post({t:'ready'})}};
window.PXD=function(on,v,n){var f=window.fromAndroid;if(!f)return;
/* เปิดมาครั้งแรกหน้านี้โชว์ค่าจำลองเอง → ยังไม่ต่อรถให้ขึ้นขีดแทน */
if(first){first=false;if(!on){att=true;f({kind:'connected',protocol:'json',device:'Superlink',mac:''})}}
if(!on){if(att){att=false;f({kind:'status',state:'idle',text:'รอสัญญาณจาก Superlink'})}return}
if(hold)return;
if(!att){att=true;f({kind:'connected',protocol:'json',device:'Superlink',mac:''})}
f({kind:'data',values:v,count:n,test:false})};
document.addEventListener('DOMContentLoaded',function(){
var s=document.createElement('style');s.textContent='#upDrive,#upMenu,#upNotice,#dBluetooth,#connect,#launcher,#dHomeSettings,#ddDev{display:none!important}';document.head.appendChild(s);
['hBle','ddBle'].forEach(function(i){var b=document.getElementById(i);if(b)b.addEventListener('click',function(e){e.stopImmediatePropagation();e.preventDefault();post({t:'link'})},true)});
var h=document.getElementById('hBody'),off=['เชื่อมต่อ BLE','อัปเดตแอป','ตั้งเป็นโฮม','ตั้งค่าระบบ'];
/* อยู่บนหน้าหลัก Launcher: เพิ่มทางไปหน้าเกจ / ตั้งค่าของ Launcher ในเมนูเดิม */
var add=function(){if(!window.PXH||document.getElementById('pxAdd')||!h.lastElementChild)return;var t=(document.getElementById('hTitle')||{}).textContent,D=['dash','หน้าเกจ Didi Launcher','ทุกหน้าเกจที่ปัดซ้าย / ขวาได้'],L=['lnset','ตั้งค่า Didi Launcher','ธีมหน้าปัด · พื้นหลัง'];
/* รุ่น 1.12 ปุ่มหน้าปัดเปิดหน้าปัด 20 แบบเลย (ไม่มีเมนู) → รวมไว้ในเมนูตั้งค่า */
var l=t==='หน้าปัด'?[D]:t==='ตั้งค่าโฮม'?(document.getElementById('dd')?[L,D]:[L]):[],at=h.firstChild,src=h.lastElementChild;
l.forEach(function(a,i){var q=src.cloneNode(true),n=q.querySelector('span');q.id=i?'pxAdd2':'pxAdd';q.style.display='';q.classList.remove('on');if(n){n.textContent=a[1];n.appendChild(document.createElement('br'));var m=document.createElement('small');m.textContent=a[2];n.appendChild(m)}
q.onclick=function(){var x=document.getElementById('hX');if(x)x.click();post({t:'cmd',a:a[0],b:''})};h.insertBefore(q,at)})};
if(h)new MutationObserver(function(){add();[].forEach.call(h.children,function(c){var t=c.textContent||'';if(off.some(function(o){return t.indexOf(o)===0}))c.style.display='none'})}).observe(h,{childList:true,subtree:true});
/* ดูรถ 360° / หน้าปัด 20 แบบ (รุ่น 1.12) ใช้การปัดเอง → บอกแอปไม่ให้แย่งไปเปลี่ยนหน้า */
var w=['dLook','dd'].map(function(i){return document.getElementById(i)}).filter(Boolean),was=null,g=function(){var o=w.some(function(e){return !e.hidden});if(o!==was){was=o;post({t:'grab',on:o})}};
if(w.length){w.forEach(function(e){new MutationObserver(g).observe(e,{attributes:true,attributeFilter:['hidden']})});g()}
});
})();</script>''';

class DrivePackError implements Exception {
  const DrivePackError(this.msg);
  final String msg;
  @override
  String toString() => msg;
}

int _find(Uint8List d, List<int> k, [int from = 0]) {
  final n = d.length - k.length;
  final a = k[0];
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

/// หน้านี้คือ Didi Monitor รุ่นที่มีรถ 3D ไหม
bool _isDrive(Uint8List h) => _find(h, utf8.encode('</head>')) >= 0 && _find(h, utf8.encode('window.fromAndroid')) >= 0 && _find(h, utf8.encode('roadGL')) >= 0;

/// หาหน้า Didi Monitor ในไฟล์ · zip ที่มี .apk / .zip ซ้อนอยู่ก็หาต่อให้ (zip แจกมักใส่ .apk คู่กับหน้าพรีวิว / คู่มือ .html)
Uint8List? _drivePage(Uint8List raw, [int depth = 0]) {
  if (raw.length <= 4 || raw[0] != 0x50 || raw[1] != 0x4B) return _isDrive(raw) ? raw : null;
  final Archive a;
  try {
    a = ZipDecoder().decodeBytes(raw);
  } catch (_) {
    if (depth > 0) return null;
    throw const DrivePackError('เปิดไฟล์ไม่ได้ ไฟล์อาจไม่ครบ ลองดาวน์โหลดใหม่');
  }
  List<ArchiveFile> of(List<String> ext) =>
      [for (final f in a.files) if (f.isFile && f.size <= 200 << 20 && ext.any(f.name.toLowerCase().endsWith)) f]..sort((x, y) => y.size.compareTo(x.size));
  for (final f in [...of(const ['.html', '.htm']), if (depth < 2) ...of(const ['.apk', '.zip'])]) {
    final Uint8List b;
    try {
      final Object? c = f.content;
      b = c is Uint8List ? c : Uint8List.fromList(c as List<int>); // ไม่ก๊อปซ้ำ (หน้าใหญ่ ~54 MB จอรถแรมน้อย)
    } catch (_) {
      continue; // ไฟล์นี้เสีย ลองไฟล์ถัดไป
    }
    final h = _drivePage(b, depth + 1);
    if (h != null) return h;
  }
  return null;
}

/// ไบต์ไฟล์ (.apk / .zip / .html) → หน้า html ที่แทรกตัวเชื่อมแล้ว (3 ท่อน เขียนต่อกัน)
List<List<int>> drivePackHtml(Uint8List raw) {
  final html = _drivePage(raw);
  if (html == null) throw const DrivePackError('ไฟล์นี้ไม่ใช่ Didi Monitor รุ่นที่มีหน้ารถ 3D');
  final head = _find(html, utf8.encode('</head>'));
  return [Uint8List.sublistView(html, 0, head), utf8.encode(kDriveShim), Uint8List.sublistView(html, head)];
}

/// นำเข้าแล้วเขียนลง [dst] (ทำในเธรดแยก: ไฟล์ ~50 MB)
Future<void> importDrivePack(String src, String dst) => Isolate.run(() {
      final f = File(src);
      if (f.lengthSync() > 200 << 20) throw const DrivePackError('ไฟล์ใหญ่เกินไป (ไม่เกิน 200 MB)');
      final parts = drivePackHtml(f.readAsBytesSync());
      final tmp = File('$dst.tmp'), w = tmp.openSync(mode: FileMode.write);
      try {
        for (final p in parts) {
          w.writeFromSync(p);
        }
      } finally {
        w.closeSync();
      }
      tmp.renameSync(dst);
    });
