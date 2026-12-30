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
var s=document.createElement('style');s.textContent='#upDrive,#upMenu,#upNotice,#dBluetooth,#connect,#launcher,#dHomeSettings{display:none!important}';document.head.appendChild(s);
var b=document.getElementById('hBle');if(b)b.addEventListener('click',function(e){e.stopImmediatePropagation();e.preventDefault();post({t:'link'})},true);
var h=document.getElementById('hBody'),off=['เชื่อมต่อ BLE','อัปเดตแอป','ตั้งเป็นโฮม','ตั้งค่าระบบ'];
/* อยู่บนหน้าหลัก Launcher: เพิ่มทางไปหน้าเกจ / ตั้งค่าของ Launcher ในเมนูเดิม */
var add=function(){if(!window.PXH||document.getElementById('pxAdd')||!h.lastElementChild)return;var t=(document.getElementById('hTitle')||{}).textContent,a=t==='หน้าปัด'?['dash','หน้าเกจ Didi Launcher','ทุกหน้าเกจที่ปัดซ้าย / ขวาได้']:t==='ตั้งค่าโฮม'?['lnset','ตั้งค่า Didi Launcher','พื้นหลัง · ธีม · หน้าหลัก']:null;if(!a)return;
var q=h.lastElementChild.cloneNode(true),n=q.querySelector('span');q.id='pxAdd';q.style.display='';q.classList.remove('on');if(n){n.textContent=a[1];n.appendChild(document.createElement('br'));var m=document.createElement('small');m.textContent=a[2];n.appendChild(m)}
q.onclick=function(){var x=document.getElementById('hX');if(x)x.click();post({t:'cmd',a:a[0],b:''})};h.insertBefore(q,h.firstChild)};
if(h)new MutationObserver(function(){add();[].forEach.call(h.children,function(c){var t=c.textContent||'';if(off.some(function(o){return t.indexOf(o)===0}))c.style.display='none'})}).observe(h,{childList:true,subtree:true});
var l=document.getElementById('dLook'),was=null,g=function(){var o=!!l&&!l.hidden;if(o!==was){was=o;post({t:'grab',on:o})}};
if(l){new MutationObserver(g).observe(l,{attributes:true,attributeFilter:['hidden']});g()}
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

/// ไบต์ไฟล์ (.apk / .zip / .html) → หน้า html ที่แทรกตัวเชื่อมแล้ว (3 ท่อน เขียนต่อกัน)
List<List<int>> drivePackHtml(Uint8List raw) {
  Uint8List html = raw;
  if (raw.length > 4 && raw[0] == 0x50 && raw[1] == 0x4B) {
    final Archive a;
    try {
      a = ZipDecoder().decodeBytes(raw);
    } catch (_) {
      throw const DrivePackError('เปิดไฟล์ไม่ได้ ไฟล์อาจไม่ครบ ลองดาวน์โหลดใหม่');
    }
    ArchiveFile? best;
    for (final f in a.files) {
      if (f.isFile && f.name.toLowerCase().endsWith('.html') && (best == null || f.size > best.size)) best = f;
    }
    if (best == null) throw const DrivePackError('ในไฟล์นี้ไม่มีหน้า Didi Monitor');
    html = Uint8List.fromList(best.content as List<int>);
  }
  final head = _find(html, utf8.encode('</head>'));
  if (head < 0 || _find(html, utf8.encode('window.fromAndroid')) < 0 || _find(html, utf8.encode('roadGL')) < 0) {
    throw const DrivePackError('ไฟล์นี้ไม่ใช่ Didi Monitor รุ่นที่มีหน้ารถ 3D');
  }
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
