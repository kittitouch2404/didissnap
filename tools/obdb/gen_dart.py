import json,yaml,glob,os,re,sys

import os; ROOT=os.environ.get('OBDB','obdb')
sigs=json.load(open('obdb_sigs.json'))
def L(k): return chr(65+k) if k<26 else 'A'+chr(65+k-26)
def ranges(ys):
    ys=sorted(ys); out=[]; s=p=ys[0]
    for y in ys[1:]:
        if y==p+1: p=y; continue
        out.append((s,p)); s=p=y
    out.append((s,p))
    return ', '.join(f'{a}' if a==b else f'{a}–{b}' for a,b in out)
CHASSIS={'Honda-Civic':{'Eighth Generation':'FD','Ninth Generation':'FB','Tenth Generation':'FC/FK','Eleventh Generation':'FE/FL'},
         'Honda-Fit':{'Second Generation':'GE','Third Generation':'GK','Third Generation (Facelift)':'GK','Fourth Generation':'GR'},
         'Honda-Jazz':{}, 'Honda-City':{}}
def gens(repo,years):
    try: g=yaml.safe_load(open(f'{ROOT}/{repo}/generations.yaml'))['generations']
    except Exception: return ''
    names=[]
    for y in years:
        hit=[x for x in g if x['start_year']<=y and (x['end_year'] is None or y<=x['end_year'])]
        if not hit: continue
        if len(hit)>1:                                   # ปีคาบเกี่ยวสองรุ่น: บอกทั้งสอง
          labs=[CHASSIS.get(repo,{}).get(x['name']) for x in hit]
          if all(labs):
            for lab in labs:
              if lab not in names: names.append(lab)
            continue
        x=hit[0]
        n=CHASSIS.get(repo,{}).get(x['name'])
        lab=n or re.sub(r' Generation.*','',x['name']).replace('First','1').replace('Second','2').replace('Third','3').replace('Fourth','4').replace('Fifth','5').replace('Sixth','6').replace('Seventh','7').replace('Eighth','8').replace('Ninth','9').replace('Tenth','10').replace('Eleventh','11')
        if not n: lab='รุ่นที่ '+lab
        if lab not in names: names.append(lab)
    return ' · '.join(names)
def frames(resp):
    data=[];total=None
    for line in resp.split():
        if len(line)<10: continue
        b=bytes.fromhex(line[8:]); pci=b[0]>>4
        if pci==0: data=list(b[1:1+(b[0]&15)]); total=len(data)
        elif pci==1: total=((b[0]&15)<<8)|b[1]; data=list(b[2:])
        elif pci==2: data+=list(b[1:])
    return data[:total]
# choose nicer example (non-zero, plausible) by rescanning commands
def example(repo,s):
    best=None
    for cf in sorted(glob.glob(f'{ROOT}/{repo}/tests/test_cases/*/commands/*.yaml')):
        y=int(re.search(r'/(\d{4})/',cf).group(1)); d=yaml.safe_load(open(cf))
        for tc in d.get('test_cases') or []:
            v=(tc.get('expected_values') or {}).get(s['id'])
            if not isinstance(v,(int,float)): continue
            try:
                cmd=list(s['cmd'].values())[0]; dd=frames(tc['response'])[len(cmd)//2+1:]; r=dd[s['byte']]
                if abs(r+s['add']-v)>.01: continue
            except Exception: continue
            score=(v!=0 and v!=-40, v if s['kind']=='gear' else y)
            if best is None or score>best[0]: best=(score,y,tc['response'],v)
    if not best: return None
    _,y,resp,v=best
    cmd=list(s['cmd'].values())[0]; n=len(cmd)//2+1
    p=frames(resp); data=p[n:]; b=s['byte']; raw=data[b]
    val=raw+s['add']
    assert abs(val-v)<.01,(s['id'],val,v)
    return dict(year=y,data=''.join(f'{x:02X}' for x in data),raw=raw,val=v)
KIND={'atf':('ATF TEMP','อุณหภูมิน้ำมันเกียร์','C',20,130,0),'gear':('GEAR','เกียร์ปัจจุบัน','',0,6,0),'eot':('OIL TEMP','อุณหภูมิน้ำมันเครื่อง','C',40,140,0)}
cars={}
for s in sigs:
    if s['len']!=8 or s['mul']!=1 or s['div']!=1: continue
    repo=s['car']; k=s['kind']; nm,th,u,lo,hi,dec=KIND[k]
    hdr='18DA'+s['hdr'][2:]+'F1'
    cmd=list(s['cmd'].keys())[0]+list(s['cmd'].values())[0]
    f=L(s['byte'])+(f'-{-s["add"]}' if s['add']<0 else '')
    ex=example(repo,s)
    # ตัวอย่างทุกอันเป็น 0 (เกียร์) / -40 (อุณหภูมิ) = ยังพิสูจน์ไม่ได้ว่าใช้ได้ → ไม่ใส่
    if not ex or ex['val'] in (0,-40): continue
    cars.setdefault(repo,[]).append(dict(id=s['id'],kind=k,name=nm,th=th,unit=u,hdr=hdr,cmd=cmd,byte=s['byte'],f=f,add=s['add'],lo=lo,hi=hi,dec=dec,
        years=ranges(s['years']),gen=gens(repo,s['years']),ex=ex))
order=['Honda-Civic','Honda-City','Honda-Fit','Honda-Jazz','Honda-HR-V','Honda-Accord','Honda-CR-V','Honda-Insight','Honda-Odyssey','Honda-Pilot']
title={'Honda-Fit':'Jazz / Fit','Honda-Jazz':'Jazz (ยุโรป)'}
kord={'atf':0,'gear':1,'eot':2}
o=[]
o.append('''// obdb_presets.dart — ค่าเฉพาะ Honda (อุณหภูมิน้ำมันเกียร์ / เกียร์ปัจจุบัน / อุณหภูมิน้ำมันเครื่อง) แยกตามรุ่น
// สร้างจากฐานข้อมูล OBDb (https://github.com/OBDb) — ดัดแปลงจาก OBDb โดยผู้ร่วมพัฒนา · สัญญาอนุญาต CC BY-SA 4.0
//   https://creativecommons.org/licenses/by-sa/4.0/  (ไฟล์นี้ใช้สัญญาอนุญาตเดียวกัน)
// เลือกเฉพาะค่าที่ "มีรถจริงตอบ" ในชุดทดสอบของ OBDb (ปีที่ยืนยัน = years) · ตัวอย่าง = คำตอบจริงจากชุดทดสอบ
//  สูตรเขียนแบบ Torque: A = ไบต์แรกหลัง echo คำสั่ง (62 xx xx) · AA = ไบต์ที่ 26
// อ่านอย่างเดียว (service 22) — ไม่เขียนอะไรลงกล่อง · ห้ามแก้ค่าในไฟล์นี้เอง ให้สร้างใหม่จาก OBDb

const String kObdbCredit = 'ข้อมูลบางส่วนดัดแปลงจาก OBDb (github.com/OBDb) โดยผู้ร่วมพัฒนา · สัญญาอนุญาต CC BY-SA 4.0';
const String kObdbUrl = 'https://github.com/OBDb';
const String kObdbLicenseUrl = 'https://creativecommons.org/licenses/by-sa/4.0/';

class ObdbSig {
  const ObdbSig(this.id, this.kind, this.name, this.label, this.unit, this.hdr, this.cmd, this.byte, this.add, this.formula,
      this.lo, this.hi, this.years, this.gen, this.exYear, this.exData, this.exRaw, this.exVal);
  final String id, kind, name, label, unit, hdr, cmd, formula, years, gen;
  final int byte, add;
  final double lo, hi;
  /// ตัวอย่างจากชุดทดสอบ OBDb: ปีรถ · ข้อมูลหลัง echo (hex) · ค่าดิบของไบต์ · ผลลัพธ์ (exYear 0 = ไม่มีตัวอย่าง)
  final int exYear, exRaw;
  final String exData;
  final double exVal;
  bool get isAtf => kind == 'atf';
}

class ObdbCar {
  const ObdbCar(this.title, this.repo, this.sigs);
  final String title, repo;
  final List<ObdbSig> sigs;
}

const List<ObdbCar> kObdbCars = [''')
for repo in order:
    if repo not in cars: continue
    lst=sorted(cars[repo],key=lambda x:(kord[x['kind']],x['id']))
    t=title.get(repo,repo.replace('Honda-',''))
    o.append(f"  ObdbCar('{t}', '{repo}', [")
    for s in lst:
        e=s['ex'] or dict(year=0,data='',raw=0,val=0)
        o.append(f"    ObdbSig('{s['id']}', '{s['kind']}', '{s['name']}', '{s['th']}', '{s['unit']}', '{s['hdr']}', '{s['cmd']}', {s['byte']}, {s['add']}, '{s['f']}',\n"
                 f"        {float(s['lo'])}, {float(s['hi'])}, '{s['years']}', '{s['gen']}', {e['year']}, '{e['data']}', {e['raw']}, {float(e['val'])}),")
    o.append('  ]),')
o.append('];\n')
open('../../lib/data/obdb_presets.dart','w').write('\n'.join(o))
for repo in order:
    for s in sorted(cars.get(repo,[]),key=lambda x:(kord[x['kind']],x['id'])):
        e=s['ex']; print(repo,s['th'],s['hdr'],s['cmd'],s['f'],s['years'],'|',s['gen'],'| ex',e and (e['year'],e['raw'],e['val']))
