// admin_page.js — หน้าเว็บจัดการบัญชีลูกค้า (เปิดที่ <เซิร์ฟเวอร์>/admin · ออกแบบสำหรับมือถือ)
//  ใช้ API /v1/admin/* เดิม + รหัสแอดมินเดิม · ตัวหน้าไม่มีความลับ ไม่มีรหัสก็ทำอะไรไม่ได้
//  ข้อความทุกตัวใส่ด้วย textContent (ชื่อรุ่นโปรแกรม / โน้ต มาจากภายนอก) · __NONCE__ เปลี่ยนทุกครั้งที่เปิด
export const ADMIN_HTML = String.raw`<!doctype html>
<html lang="th"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1,viewport-fit=cover">
<meta name="robots" content="noindex,nofollow"><meta name="theme-color" content="#0c0d0f"><title>บัญชีลูกค้า Didis</title>
<style nonce="__NONCE__">
:root{color-scheme:dark;--bg:#0c0d0f;--card:#17191d;--in:#0f1114;--ln:#2a2e35;--tx:#f2f0ec;--mu:#a3a8b0;--ac:#ff7a00;--ok:#4cd98a;--bad:#ff6b6b;--warn:#ffc24d}
*{box-sizing:border-box}[hidden]{display:none!important}
body{margin:0;background:var(--bg);color:var(--tx);font:16px/1.5 system-ui,-apple-system,"Noto Sans Thai",Thonburi,"Leelawadee UI",sans-serif;-webkit-text-size-adjust:100%}
main{max-width:720px;margin:0 auto;padding:16px 16px calc(96px + env(safe-area-inset-bottom))}
h1{font-size:22px;margin:0}h2{font-size:19px;margin:0 0 14px}p{margin:0 0 12px}.mu{color:var(--mu);font-size:14px}
button,input,select{font:inherit;color:inherit;border-radius:10px;border:1px solid var(--ln);min-height:46px}
button{background:#22262c;padding:10px 16px;cursor:pointer;touch-action:manipulation}button:active{transform:scale(.98)}button:disabled{opacity:.5}
button.pri{background:var(--ac);border-color:var(--ac);color:#180b00;font-weight:700}button.bad{color:var(--bad)}
input,select{background:var(--in);width:100%;padding:10px 12px}input[type=checkbox]{width:22px;min-height:22px;height:22px;accent-color:var(--ac);flex:none}
:focus-visible{outline:2px solid var(--ac);outline-offset:2px}
label.f{display:block;margin-bottom:14px}label.f>span{display:block;font-size:14px;color:var(--mu);margin-bottom:5px}
label.c{display:flex;gap:10px;align-items:center;min-height:44px}
.row{display:flex;gap:8px;align-items:center}.row>.g{flex:1;min-width:0}
header{display:flex;gap:8px;align-items:center;margin-bottom:14px}header h1{flex:1}
#login{max-width:420px;margin:12vh auto 0}
#msg{min-height:24px;color:var(--bad);margin:10px 0}
.acc{display:block;width:100%;text-align:left;background:var(--card);border:1px solid var(--ln);border-radius:12px;padding:13px 14px;margin-top:10px}
.acc b{font-size:17px;overflow-wrap:anywhere}.acc .n{color:var(--tx)}.acc div{overflow-wrap:anywhere}
.tag{font-size:13px;font-weight:600;white-space:nowrap}.t-ok{color:var(--ok)}.t-bad{color:var(--bad)}.t-new{color:var(--mu)}.t-warn{color:var(--warn)}
#add{position:fixed;right:max(16px,calc(50vw - 344px));bottom:calc(18px + env(safe-area-inset-bottom));padding:13px 22px;box-shadow:0 6px 20px rgba(0,0,0,.5)}
dialog{background:var(--card);color:var(--tx);border:1px solid var(--ln);border-radius:16px;padding:20px;width:min(480px,calc(100vw - 24px));max-height:calc(100dvh - 32px);overflow:auto}
dialog::backdrop{background:rgba(0,0,0,.65)}.act{display:grid;gap:8px;margin-top:16px}.end{display:flex;gap:8px;justify-content:flex-end;margin-top:18px}
dl{display:grid;grid-template-columns:auto 1fr;gap:6px 14px;margin:0;font-size:15px}dt{color:var(--mu)}dd{margin:0;overflow-wrap:anywhere}
.cred{background:var(--in);border:1px solid var(--ln);border-radius:10px;padding:14px;font:18px/1.7 ui-monospace,Menlo,Consolas,monospace;white-space:pre-wrap;overflow-wrap:anywhere;user-select:all;-webkit-user-select:all}
.ev{border-top:1px solid var(--ln);padding:9px 0;font-size:15px}summary{min-height:44px;display:flex;align-items:center;cursor:pointer;color:var(--mu)}
#toast{position:fixed;left:50%;bottom:calc(86px + env(safe-area-inset-bottom));transform:translateX(-50%);background:#f2f0ec;color:#111;border-radius:10px;padding:10px 16px;max-width:calc(100vw - 32px);z-index:9}
@media(prefers-reduced-motion:reduce){button:active{transform:none}}
</style></head><body><main>
<form id="login" hidden><h1>บัญชีลูกค้า</h1><p class="mu">สำหรับเจ้าของโปรแกรมเท่านั้น</p>
<label class="f"><span>รหัสแอดมิน</span><input id="tk" type="password" autocomplete="current-password" autocapitalize="none" spellcheck="false" required></label>
<label class="c"><input id="rem" type="checkbox"><span>จำไว้ในเครื่องนี้ (เฉพาะมือถือของคุณเอง)</span></label>
<p id="msg" role="alert"></p><button class="pri" id="go" style="width:100%">เข้าใช้งาน</button></form>
<section id="app" hidden><header><h1>บัญชีลูกค้า</h1><button id="rl">โหลดใหม่</button><button id="out">ออก</button></header>
<input id="q" type="search" placeholder="ค้นหา ID หรือโน้ต" aria-label="ค้นหา ID หรือโน้ต"><p id="cnt" class="mu" style="margin:10px 0 0"></p><div id="list"></div>
<button id="add" class="pri">สร้างบัญชี</button></section></main>
<dialog id="dlg"></dialog><div id="toast" role="status" hidden></div>
<script nonce="__NONCE__">
(function(){'use strict';
var $=function(i){return document.getElementById(i)},D=$('dlg'),tok='',accs=[],today=0,KEY='didis-admin';
var FE=[[1,'ดู / วิเคราะห์ไฟล์ล็อก'],[2,'จอแข่ง + จับเวลารอบ'],[3,'ไดโน่'],[4,'กล่องแต่ง ECU'],[5,'สแกน Honda + Custom PID'],[6,'จับเวลาออกตัว']];
var EV={login:'ล็อกอิน',renew:'ต่ออายุ',bind:'ผูกเครื่อง',other_pc:'เครื่องอื่นพยายามใช้',bad_pass:'ใส่รหัสผิด',created:'สร้างบัญชี',update:'แก้ไข',unbind:'ปลดเครื่อง',deleted:'ลบบัญชี'};
function el(t,o,kids){var e=document.createElement(t);for(var k in o||{}){if(k==='on')e.addEventListener('click',o[k]);else if(k==='cls')e.className=o[k];else e[k]=o[k]}(kids||[]).forEach(function(c){if(c!=null)e.append(c)});return e}
function store(f){try{return f()}catch(e){return null}}
var tt=0;var TO=$('toast');function toast(s){(D.open?D:document.body).append(TO);TO.textContent=s;TO.hidden=false;clearTimeout(tt);tt=setTimeout(function(){TO.hidden=true},3200)}
function api(p,b){var c=new AbortController(),t=setTimeout(function(){c.abort()},20000);
return fetch('/v1/admin/'+p,{method:'POST',signal:c.signal,headers:{'content-type':'application/json',authorization:'Bearer '+tok},body:JSON.stringify(b||{})}).then(function(r){return r.json()}).catch(function(){return{ok:false,code:'net',msg:'ต่อเซิร์ฟเวอร์ไม่ได้ เช็กอินเทอร์เน็ต'}}).then(function(r){clearTimeout(t);if(r.code==='admin'&&!$('app').hidden)logout(r.msg);return r})}
function day(d){return new Date(Date.UTC(2020,0,1)+d*864e5).toLocaleDateString('th-TH',{timeZone:'UTC',day:'numeric',month:'short',year:'numeric'})}
function iso(d){return new Date(Date.UTC(2020,0,1)+d*864e5).toISOString().slice(0,10)}
function toDay(s){return Math.round((Date.parse(s+'T00:00:00Z')-Date.UTC(2020,0,1))/864e5)}
function when(ms){return ms?new Date(ms).toLocaleString('th-TH',{day:'numeric',month:'short',year:'2-digit',hour:'2-digit',minute:'2-digit'}):'ยังไม่เคย'}
function hw(h){h=(h||'').toUpperCase();return h.length===12?'DL-'+h.slice(0,4)+'-'+h.slice(4,8)+'-'+h.slice(8):''}
function pw(){var c='abcdefghjkmnpqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789',o='',a=new Uint8Array(1);while(o.length<10){crypto.getRandomValues(a);if(a[0]<c.length*4)o+=c[a[0]%c.length]}return o}
function st(a){if(a.disabled)return['ระงับอยู่','t-bad'];if(a.exp_days>0&&today>a.exp_days)return['หมดอายุ','t-bad'];if(a.lock_until>Date.now())return['ล็อก 15 นาที','t-warn'];return a.hw?['ใช้งานอยู่','t-ok']:['ยังไม่ผูกเครื่อง','t-new']}
function draw(){var q=$('q').value.trim().toLowerCase(),L=accs.filter(function(a){return !q||(a.id+' '+(a.note||'')).toLowerCase().indexOf(q)>=0});
$('cnt').textContent=!accs.length?'ยังไม่มีบัญชี กด "สร้างบัญชี" เพื่อเริ่ม':q?'พบ '+L.length+' จาก '+accs.length+' บัญชี':accs.length+' บัญชี';$('list').textContent='';
L.forEach(function(a){var s=st(a);$('list').append(el('button',{cls:'acc',type:'button',on:function(){view(a)}},[el('div',{cls:'row'},[el('b',{cls:'g',textContent:a.id}),el('span',{cls:'tag '+s[1],textContent:s[0]})]),a.note?el('div',{cls:'n',textContent:a.note}):null,el('div',{cls:'mu',textContent:(a.exp_days?'ถึง '+day(a.exp_days):'ตลอดไป')+' · ใช้ล่าสุด '+when(a.last_seen)})]))})}
function load(quiet){$('rl').disabled=true;return api('list').then(function(r){$('rl').disabled=false;if(r.ok){accs=r.accounts;today=r.today;draw()}else if(!quiet)toast(r.msg);return r})}
function logout(m){tok='';accs=[];store(function(){localStorage.removeItem(KEY)});store(function(){sessionStorage.removeItem(KEY)});if(D.open)D.close();$('app').hidden=true;$('login').hidden=false;$('tk').value='';$('msg').textContent=m||''}
function enter(t,rem){tok=t;$('go').disabled=true;$('msg').textContent='';return load(true).then(function(r){$('go').disabled=false;if(!r.ok){$('msg').textContent=r.msg;$('login').hidden=false;if(r.code==='admin'){tok='';store(function(){localStorage.removeItem(KEY)});store(function(){sessionStorage.removeItem(KEY)})}return}
store(function(){(rem?localStorage:sessionStorage).setItem(KEY,t)});$('tk').value='';$('login').hidden=true;$('app').hidden=false})}
function open(kids){D.textContent='';kids.forEach(function(k){if(k)D.append(k)});if(!D.open)D.showModal();D.scrollTop=0}
function close(){D.close()}D.addEventListener('close',function(){if(D.contains(TO))document.body.append(TO)});
function ask(t,b,yes,f,back){open([el('h2',{textContent:t}),el('p',{textContent:b}),el('div',{cls:'end'},[el('button',{type:'button',textContent:'ยกเลิก',on:back||close}),el('button',{type:'button',cls:'pri',textContent:yes,on:function(e){e.target.disabled=true;f()}})])])}
function put(a,b,done){return api('update',Object.assign({id:a.id},b)).then(function(r){if(!r.ok){toast(r.msg);return r}
/* เซิร์ฟเวอร์กระจายข้อมูลช้าได้ถึง 1 นาที → แก้ในหน้านี้เลย ไม่รอโหลดใหม่ */
['feat','exp_days','note'].forEach(function(k){if(b[k]!==undefined)a[k]=b[k]});if(b.disabled!==undefined)a.disabled=b.disabled?1:0;if(b.unbind)a.hw=a.hw2='';if(b.unlock)a.lock_until=0;draw();if(done)toast(done);return r})}
function cred(id,p){var t='ID: '+id+'\nรหัสผ่าน: '+p;open([el('h2',{textContent:'ส่งให้ลูกค้า'}),el('div',{cls:'cred',textContent:t}),el('p',{cls:'mu',style:'margin-top:12px',textContent:'คัดลอกตอนนี้เลย ดูรหัสผ่านย้อนหลังไม่ได้ · ล็อกอินครั้งแรกที่คอมเครื่องไหน บัญชีจะผูกกับเครื่องนั้น'}),el('div',{cls:'act'},[
el('button',{type:'button',cls:'pri',textContent:'คัดลอก',on:function(){(navigator.clipboard?navigator.clipboard.writeText(t):Promise.reject()).then(function(){toast('คัดลอกแล้ว')},function(){toast('คัดลอกไม่ได้ แตะค้างที่ข้อความแทน')})}}),
navigator.share?el('button',{type:'button',textContent:'ส่งผ่านแอปอื่น',on:function(){navigator.share({text:t}).catch(function(){})}}):null,el('button',{type:'button',textContent:'เสร็จแล้ว',on:close})])])}
function form(a){var id=el('input',{autocapitalize:'none',autocomplete:'off',spellcheck:false,maxLength:64}),p=el('input',{value:pw(),autocapitalize:'none',autocomplete:'off',spellcheck:false}),note=el('input',{value:a?a.note||'':'',maxLength:200,autocomplete:'off'}),
sel=el('select',{},[['0','ตลอดไป'],['30','30 วัน'],['90','90 วัน'],['365','1 ปี'],['d','เลือกวันที่']].map(function(o){return el('option',{value:o[0],textContent:o[1]})})),dt=el('input',{type:'date',hidden:true,min:iso(today),value:iso(today+365)}),m=el('p',{cls:'t-bad',role:'alert',textContent:''}),ft=a?a.feat:127;dt.setAttribute('aria-label','วันหมดอายุ');
if(a&&a.exp_days){sel.value='d';dt.value=iso(a.exp_days);dt.hidden=false}sel.onchange=function(){dt.hidden=sel.value!=='d'};
var ok=el('button',{cls:'pri',textContent:a?'บันทึก':'สร้าง'}),f=function(t,c){return el('label',{cls:'f'},[el('span',{textContent:t}),c])};
var fm=el('form',{noValidate:true},[el('h2',{textContent:a?'แก้บัญชี '+a.id:'สร้างบัญชี'}),a?null:f('ID (ตัวอังกฤษหรือตัวเลข 3 ตัวขึ้นไป)',id),a?null:el('div',{cls:'row',style:'align-items:end'},[el('div',{cls:'g'},[f('รหัสผ่าน (8 ตัวขึ้นไป)',p)]),el('button',{type:'button',style:'margin-bottom:14px',textContent:'สุ่มใหม่',on:function(){p.value=pw()}})]),f('โน้ต (ชื่อลูกค้า / ร้าน / เบอร์)',note),f('อายุบัญชี',sel),dt,
el('details',{},[el('summary',{textContent:'ฟีเจอร์ที่เปิด (ตอนนี้มีผลแค่ไดโน่)'})].concat(FE.map(function(x){return el('label',{cls:'c'},[el('input',{type:'checkbox',checked:!!(ft&1<<x[0]),onchange:function(e){ft=e.target.checked?ft|1<<x[0]:ft&~(1<<x[0])}}),el('span',{textContent:x[1]})])}))),m,
el('div',{cls:'end'},[el('button',{type:'button',textContent:'ยกเลิก',on:function(){a?view(a):close()}}),ok])]);
fm.onsubmit=function(e){e.preventDefault();var i=id.value.trim().toLowerCase(),x=sel.value==='d'?(dt.value?toDay(dt.value):-1):+sel.value?today+ +sel.value:0;m.textContent='';
if(!a&&!/^[a-z0-9._@-]{3,64}$/.test(i)){m.textContent='ID ใช้ได้เฉพาะ a-z 0-9 . _ - @ ยาว 3 ตัวขึ้นไป';return id.focus()}if(!a&&p.value.length<8){m.textContent='รหัสผ่านต้องยาว 8 ตัวขึ้นไป';return p.focus()}if(x<0||(sel.value==='d'&&x<today&&!(a&&x===a.exp_days))){m.textContent='เลือกวันหมดอายุที่ยังไม่ผ่าน';return dt.focus()}
ok.disabled=true;if(a)return put(a,{note:note.value.trim(),feat:ft|1,exp_days:x},'บันทึกแล้ว').then(function(r){r.ok?view(a):ok.disabled=false});
api('create',{id:i,pass:p.value,note:note.value.trim(),feat:ft|1,exp_days:x}).then(function(r){if(!r.ok){m.textContent=r.msg;ok.disabled=false;return}
accs.unshift({id:i,note:note.value.trim(),feat:ft|1,exp_days:x,hw:'',hw2:'',disabled:0,lock_until:0,last_seen:0,last_ver:'',created:Date.now()});draw();cred(i,p.value)})};open([fm])}
function reset(a){var p=el('input',{value:pw(),autocapitalize:'none',autocomplete:'off',spellcheck:false}),m=el('p',{cls:'t-bad',role:'alert'}),ok=el('button',{cls:'pri',textContent:'ตั้งรหัสใหม่'});var fm=el('form',{noValidate:true},[el('h2',{textContent:'ตั้งรหัสผ่านใหม่ '+a.id}),el('label',{cls:'f'},[el('span',{textContent:'รหัสผ่านใหม่ (8 ตัวขึ้นไป)'}),p]),el('p',{cls:'mu',textContent:'ลูกค้าต้องล็อกอินใหม่ด้วยรหัสนี้ บัญชียังผูกกับเครื่องเดิม'}),m,el('div',{cls:'end'},[el('button',{type:'button',textContent:'ยกเลิก',on:function(){view(a)}}),ok])]);
fm.onsubmit=function(e){e.preventDefault();if(p.value.length<8){m.textContent='รหัสผ่านต้องยาว 8 ตัวขึ้นไป';return}ok.disabled=true;put(a,{pass:p.value,unlock:true}).then(function(r){r.ok?cred(a.id,p.value):ok.disabled=false})};open([fm])}
function hist(a){open([el('h2',{textContent:'ประวัติ '+a.id}),el('p',{textContent:'กำลังโหลด...'})]);api('events',{id:a.id}).then(function(r){if(!D.open)return;open([el('h2',{textContent:'ประวัติ '+a.id}),r.ok&&r.events.length?null:el('p',{textContent:r.ok?'ยังไม่มีประวัติ':r.msg})].concat((r.events||[]).map(function(e){return el('div',{cls:'ev'},[el('div',{cls:e.act==='other_pc'||e.act==='bad_pass'?'t-warn':'',textContent:EV[e.act]||e.act}),el('div',{cls:'mu',textContent:[when(e.ts),hw(e.hw),e.ip].filter(Boolean).join(' · ')})])}),[el('div',{cls:'end'},[el('button',{type:'button',textContent:'กลับ',on:function(){view(a)}})])]))})}
function view(a){var s=st(a),b=function(t,f,c){return el('button',{type:'button',cls:c||'',textContent:t,on:f})},k=function(t,v){return v?[el('dt',{textContent:t}),el('dd',{textContent:v})]:[]},bk=function(){view(a)};
open([el('div',{cls:'row',style:'margin-bottom:14px'},[el('h2',{cls:'g',style:'margin:0;overflow-wrap:anywhere',textContent:a.id}),el('span',{cls:'tag '+s[1],textContent:s[0]})]),
el('dl',{},[].concat(k('โน้ต',a.note),k('อายุ',a.exp_days?'ถึง '+day(a.exp_days):'ตลอดไป'),k('เครื่อง',hw(a.hw)||'ยังไม่ผูก'),k('ใช้ล่าสุด',when(a.last_seen)),k('รุ่นโปรแกรม',a.last_ver),k('สร้างเมื่อ',when(a.created)))),
el('div',{cls:'act'},[b('แก้โน้ต / อายุ / ฟีเจอร์',function(){form(a)}),a.hw?b('ปลดเครื่อง (ลูกค้าเปลี่ยนคอม)',function(){ask('ปลดเครื่อง '+a.id+'?','ลูกค้าล็อกอินที่เครื่องใหม่ได้หลังจากนี้ราว 1 นาที · เครื่องเก่าใช้ไม่ได้ใน 1-2 วันถ้าต่อเน็ต หรือไม่เกิน 7 วันถ้าไม่ต่อเลย','ปลดเครื่อง',function(){put(a,{unbind:true},'ปลดเครื่องแล้ว').then(bk)},bk)}):null,
b('ตั้งรหัสผ่านใหม่',function(){reset(a)}),a.lock_until>Date.now()?b('ปลดล็อก (ใส่รหัสผิดหลายครั้ง)',function(){put(a,{unlock:true},'ปลดล็อกแล้ว').then(bk)}):null,b('ดูประวัติ',function(){hist(a)}),
a.disabled?b('เลิกระงับ',function(){put(a,{disabled:false},'เปิดใช้แล้ว').then(bk)}):b('ระงับบัญชี',function(){ask('ระงับ '+a.id+'?','ลูกค้าจะเข้าโปรแกรมไม่ได้ใน 1-2 วันถ้าต่อเน็ต หรือไม่เกิน 7 วันถ้าไม่ต่อเลย · เลิกระงับได้ทุกเมื่อ','ระงับ',function(){put(a,{disabled:true},'ระงับแล้ว').then(bk)},bk)},'bad'),
b('ลบบัญชี',function(){ask('ลบ '+a.id+' ถาวร?','กู้คืนไม่ได้ ถ้าแค่อยากหยุดใช้ชั่วคราวให้ใช้ "ระงับบัญชี" แทน','ลบถาวร',function(){api('delete',{id:a.id}).then(function(r){if(!r.ok){toast(r.msg);return bk()}accs=accs.filter(function(x){return x!==a});draw();close();toast('ลบแล้ว')})},bk)},'bad'),b('ปิด',close)])])}
$('login').onsubmit=function(e){e.preventDefault();var t=$('tk').value.trim();if(t.length<16){$('msg').textContent='รหัสแอดมินยาว 16 ตัวขึ้นไป';return}enter(t,$('rem').checked)};
$('out').onclick=function(){logout('')};$('rl').onclick=function(){load().then(function(r){if(r.ok)toast('โหลดแล้ว')})};$('add').onclick=function(){form()};$('q').oninput=draw;D.onclick=function(e){if(e.target===D&&!D.querySelector('form,.cred'))close()};
var l=store(function(){return localStorage.getItem(KEY)}),s=store(function(){return sessionStorage.getItem(KEY)});if(l||s)enter(l||s,!!l);else $('login').hidden=false;
})();
</script></body></html>`;

/// หน้าเว็บ + หัวกันฝังในเว็บอื่น / กันสคริปต์แปลกปลอม
export function adminPage() {
  const nonce = btoa(String.fromCharCode(...crypto.getRandomValues(new Uint8Array(16))));
  return new Response(ADMIN_HTML.replaceAll('__NONCE__', nonce), {
    headers: {
      'content-type': 'text/html; charset=utf-8',
      'cache-control': 'no-store',
      'content-security-policy': `default-src 'none'; script-src 'nonce-${nonce}'; style-src 'nonce-${nonce}'; style-src-attr 'unsafe-inline'; connect-src 'self'; form-action 'none'; base-uri 'none'; frame-ancestors 'none'`,
      'x-frame-options': 'DENY',
      'x-content-type-options': 'nosniff',
      'referrer-policy': 'no-referrer',
      'x-robots-tag': 'noindex, nofollow',
      'strict-transport-security': 'max-age=31536000',
    },
  });
}
