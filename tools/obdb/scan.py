import json,yaml,glob,re,os,sys,collections
ROOT=sys.argv[1]
KEYS={'atf':('TRANSMISSION FLUID TEMP','ATF','CVTF'),'gear':('CURRENT GEAR','TRANSMISSION GEAR'),'eot':('ENGINE OIL TEMP',)}
def kind(s):
    n=s.get('name','').upper()
    for k,ws in KEYS.items():
        if any(w in n for w in ws): return k
def frames_to_payload(resp):
    # ISO-TP multi frame, 29-bit ids 18DAF1xx
    data=[]; total=None
    for line in resp.split():
        line=line.strip()
        if len(line)<10: continue
        b=bytes.fromhex(line[8:])
        pci=b[0]>>4
        if pci==0: data=list(b[1:1+(b[0]&15)]); total=len(data)
        elif pci==1: total=((b[0]&15)<<8)|b[1]; data=list(b[2:])
        elif pci==2: data+=list(b[1:])
    return data[:total] if total else data
out=[]
for repo in sorted(glob.glob(ROOT+'/Honda-*')):
    car=os.path.basename(repo)
    try: ss=json.load(open(repo+'/signalsets/v3/default.json'))
    except: continue
    sigs={}
    for c in ss.get('commands',[]):
        for s in c.get('signals',[]):
            k=kind(s)
            if not k: continue
            f=s.get('fmt',{})
            if f.get('bix',0)%8 or f.get('len') not in (8,16) or 'map' in f: continue
            sigs[s['id']]=dict(kind=k,name=s['name'],hdr=c['hdr'],cmd=c['cmd'],byte=f.get('bix',0)//8,len=f['len'],
                add=f.get('add',0),mul=f.get('mul',1),div=f.get('div',1),unit=f.get('unit'),sign=f.get('sign',False),
                rax=c.get('rax'),filt=c.get('filter'))
    yrs=collections.defaultdict(set); ex={}
    for cs in glob.glob(repo+'/tests/test_cases/*/command_support.yaml'):
        y=int(re.search(r'/(\d{4})/',cs).group(1)); d=yaml.safe_load(open(cs))
        for ecu,lst in (d.get('supported_commands_by_ecu') or {}).items():
            for e in lst or []:
                e=str(e)
                if ':' in e:
                    for sid in e.split(':',1)[1].split(','):
                        if sid in sigs: yrs[sid].add(y)
    for cf in glob.glob(repo+'/tests/test_cases/*/commands/*.yaml'):
        y=int(re.search(r'/(\d{4})/',cf).group(1)); d=yaml.safe_load(open(cf))
        for tc in d.get('test_cases') or []:
            for sid,v in (tc.get('expected_values') or {}).items():
                if sid in sigs and sid not in ex and isinstance(v,(int,float)):
                    ex[sid]=(y,tc['response'],v)
    for sid,s in sigs.items():
        if not yrs[sid]: continue
        ok=None
        if sid in ex:
            y,resp,v=ex[sid]; p=frames_to_payload(resp)
            dlen=len(s['cmd'][list(s['cmd'])[0]])//2+1  # service+DID echo
            data=p[dlen:]; b=s['byte']
            if b+s['len']//8<=len(data):
                raw=data[b] if s['len']==8 else data[b]*256+data[b+1]
                if s['sign'] and s['len']==8 and raw>127: raw-=256
                val=raw*s['mul']/s['div']+s['add']
                ok=(abs(val-v)<0.01,val,v,raw,y)
        out.append(dict(car=car,id=sid,years=sorted(yrs[sid]),check=ok,ex=ex.get(sid),**s))
json.dump(out,open('obdb_sigs.json','w'),indent=1,default=str)
for o in out:
    print(o['car'],o['id'],o['kind'],o['hdr'],o['cmd'],'b',o['byte'],o['len'],'add',o['add'],'mul',o['mul'],'div',o['div'],o['unit'],o['years'],'CHECK',o['check'])
