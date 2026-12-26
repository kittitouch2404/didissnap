# gen_all.py — สร้าง lib/data/obdb_presets.dart จาก OBDb (Honda) ทุกค่าที่มีรถจริงตอบ
#  ใช้:  OBDB=/path/to/obdb python3 -I tools/obdb/gen_all.py
#  - เฉพาะคำสั่ง 22 กับกล่อง 18DAxxF1 · ข้ามค่า "Raw first byte" (OBDb เองยังไม่รู้ว่าคืออะไร)
#  - แปลงเป็นสูตรแบบ Torque (A..Z, AA..AZ, {A:7}, SIGNED, S16) แล้วคิดเทียบกับคำตอบจริงในชุดทดสอบ
#    ไม่ตรงแม้แต่ตัวอย่างเดียว = ไม่ใส่
import json, yaml, glob, re, os, sys, collections
ROOT = os.environ.get('OBDB', 'obdb')
OUT = os.path.join(os.path.dirname(__file__), '../../lib/data/obdb_presets.dart')

UNIT = {'celsius': 'C', 'percent': '%', 'kilopascal': 'kPa', 'rpm': 'rpm', 'kilometers': 'km', 'seconds': 's',
        'kilometersPerHour': 'km/h', 'millimeters': 'mm', 'amps': 'A', 'volts': 'V', 'millivolts': 'mV', 'miles': 'mi',
        'ampereHours': 'Ah', 'bars': 'bar', 'fahrenheit': 'F', 'liters': 'L', 'degrees': 'deg', 'minutes': 'min',
        'hours': 'h', 'offon': '', 'scalar': '', 'unknown': '', 'newtonMeters': 'Nm', 'kilowatts': 'kW',
        'gramsPerSecond': 'g/s', 'milliseconds': 'ms', 'meters': 'm', 'watts': 'W', 'psi': 'psi', 'normal': ''}
CAT = {'Engine': 'เครื่องยนต์', 'ECU': 'เครื่องยนต์', 'Transmission': 'เกียร์', 'Fuel': 'น้ำมันเชื้อเพลิง',
       'Electrical': 'ไฟฟ้า', 'Battery': 'แบตไฮบริด', 'Battery.Cells': 'แบตไฮบริด · แรงดันเซลล์', 'Tires': 'ล้อ / ยาง',
       'Climate': 'แอร์ / อุณหภูมิ', 'Clocks': 'เวลา', 'Trips': 'ทริป / ซ่อมบำรุง', 'Movement': 'การเคลื่อนที่'}
CATORD = ['เครื่องยนต์', 'เกียร์', 'น้ำมันเชื้อเพลิง', 'เบรก', 'ล้อ / ยาง', 'แอร์ / อุณหภูมิ', 'ไฟฟ้า', 'แบตไฮบริด', 'แบตไฮบริด · แรงดันเซลล์', 'ทริป / ซ่อมบำรุง', 'เวลา', 'การเคลื่อนที่']
ABBR = [('temperature', 'TEMP'), ('pressure', 'PRESS'), ('voltage', 'VOLT'), ('current', 'CUR'), ('transmission', 'TRANS'),
        ('engine', 'ENG'), ('battery', 'BATT'), ('maintenance', 'MAINT'), ('control', 'CTRL'), ('solenoid', 'SOL'),
        ('variable', 'VAR'), ('timing', 'TIM'), ('individual', ''), ('module', 'MOD'), ('cylinder', 'CYL'),
        ('count', ''), ('distance', 'DIST'), ('traveled', ''), ('since', ''), ('start', 'START'), ('fluid', 'FL'),
        ('speed', 'SPD'), ('sensor', ''), ('state of charge', 'SOC'), ('high voltage', 'HV'), ('ambient', 'AMB'),
        ('outside', 'OUT'), ('air', 'AIR'), ('cabin', 'CAB'), ('master', 'MST'), ('pedal', 'PED'), ('stroke', 'STK'),
        ('commanded', 'CMD'), ('equivalence ratio', 'LAMBDA'), ('catalyst', 'CAT'), ('secondary', 'SEC'), ('shaft', 'SH'),
        ('input', 'IN'), ('torque converter', 'TC'), ('turbine', 'TURB'), ('direct injection', 'DI'),
        ('conditioner', 'CON'), ('conditioning', 'CON'), ('generator', 'GEN'), ('misfire', 'MISF'), ('odometer', 'ODO')]


def short(n):
    s = n.lower()
    s = re.sub(r'\(.*?\)', '', s)
    s = re.sub(r',? ?(variant|variation) \d+', '', s)
    for a, b in ABBR:
        s = s.replace(a, b.lower())
    s = re.sub(r'[^a-z0-9/#% ]', ' ', s)
    w = [x for x in s.upper().split() if x not in ('OF', 'THE', 'AT', 'FROM', 'A', 'AN', 'LAST', 'TO', 'FOR')]
    # ยาวเกิน 12 ตัว → ตัดคำที่ยาวที่สุดทีละตัวอักษร (เหลืออย่างน้อย 3) แล้วค่อยเอาช่องว่างออก
    while len(' '.join(w)) > 12:
        k = max(range(len(w)), key=lambda j: len(w[j]))
        if len(w[k]) <= 3:
            break
        w[k] = w[k][:-1]
    out = ' '.join(w)
    if len(out) > 12:
        out = ''.join(w)[:12]
    return out or 'CUSTOM'


def catOf(s):
    n = s['name'].lower()
    if 'odometer' in n or 'maintenance' in n or 'oil life' in n: return 'ทริป / ซ่อมบำรุง'
    if 'brake' in n or 'cylinder stroke' in n: return 'เบรก'
    if 'tire' in n or 'tyre' in n: return 'ล้อ / ยาง'
    if ('gear' in n or 'transmission' in n or 'shaft' in n) and 'cell' not in n: return 'เกียร์'
    if 'fuel level' in n or 'distance to empty' in n: return 'น้ำมันเชื้อเพลิง'
    if 'a/c' in n or 'air conditioner' in n or 'outside' in n or 'ambient' in n: return 'แอร์ / อุณหภูมิ'
    return CAT.get(s.get('path', ''), 'อื่น ๆ')


def L(k):
    return chr(65 + k) if k < 26 else 'A' + chr(65 + k - 26)


def formula(f):
    """OBDb fmt → สูตร Torque (None = แปลงไม่ได้)"""
    bix, ln = f.get('bix', 0), f['len']
    mul, div, add = f.get('mul', 1), f.get('div', 1), f.get('add', 0)
    sign = f.get('sign', False)
    if ln == 1:
        by, bit = bix // 8, 7 - bix % 8
        if by > 51:
            return None
        raw = '{%s:%d}' % (L(by), bit)
    elif bix % 8 == 0 and ln in (8, 16, 24, 32):
        by = bix // 8
        nb = ln // 8
        if by + nb - 1 > 51:
            return None
        parts = [L(by + i) for i in range(nb)]
        if nb == 1:
            raw = parts[0]
        else:
            raw = '+'.join(f'{p}*{256 ** (nb - 1 - i)}' if i < nb - 1 else p for i, p in enumerate(parts))
        if sign:
            if nb == 1:
                raw = f'SIGNED({raw})'
            elif nb == 2:
                raw = f'S16({raw})'
            else:
                return None
    else:
        return None
    e = f'({raw})' if '+' in raw and (mul != 1 or div != 1) else raw
    if mul != 1:
        e = f'{e}*{fmt(mul)}'
    if div != 1:
        e = f'{e}/{fmt(div)}'
    if add:
        e = f'{e}{"+" if add > 0 else "-"}{fmt(abs(add))}'
    return e if len(e) <= 39 else None


def fmt(x):
    return str(int(x)) if float(x).is_integer() else repr(float(x))


# ---- ตัวคิดสูตร (เหมือน custom_pid.dart / custeval.h)
def evalf(s, b):
    i = 0
    def peek():
        nonlocal i
        while i < len(s) and s[i] == ' ': i += 1
        return s[i] if i < len(s) else None
    def atom():
        nonlocal i
        c = peek()
        if c == '(':
            i += 1; v = expr(); assert peek() == ')'; i += 1; return v
        if c == '{':
            e = s.index('}', i); a, bt = s[i + 1:e].split(':'); i = e + 1
            k = ord(a) - 65 if len(a) == 1 else 26 + ord(a[1]) - 65
            return (b[k] >> int(bt)) & 1
        m = re.compile(r'([A-Z][A-Z0-9]+)\(').match(s, i)
        if m:
            i = m.end(); v = expr(); assert peek() == ')'; i += 1
            return v - 256 if (m.group(1) == 'SIGNED' and v >= 128) else (v - 65536 if (m.group(1) == 'S16' and v >= 32768) else v)
        m = re.compile(r'A([A-Z])(?![A-Z0-9(])').match(s, i)
        if m:
            i = m.end(); return b[26 + ord(m.group(1)) - 65]
        if c and c.isalpha():
            i += 1; return b[ord(c) - 65]
        m = re.compile(r'\d+(\.\d+)?').match(s, i); i = m.end(); return float(m.group(0))
    def unary():
        nonlocal i
        if peek() == '-':
            i += 1; return -unary()
        return atom()
    def term():
        nonlocal i
        v = unary()
        while peek() in ('*', '/'):
            op = s[i]; i += 1; r = unary(); v = v * r if op == '*' else v / r
        return v
    def expr():
        nonlocal i
        v = term()
        while peek() in ('+', '-'):
            op = s[i]; i += 1; r = term(); v = v + r if op == '+' else v - r
        return v
    return expr()


def frames(resp, src=None):
    data = []; total = None
    for line in resp.splitlines():
        line = line.replace(' ', '').strip().upper()
        if len(line) < 10: continue
        if src and not line.startswith(src): continue
        bb = bytes.fromhex(line[8:]); pci = bb[0] >> 4
        if pci == 0: data = list(bb[1:1 + (bb[0] & 15)]); total = len(data)
        elif pci == 1: total = ((bb[0] & 15) << 8) | bb[1]; data = list(bb[2:])
        elif pci == 2: data += list(bb[1:])
    return data[:total] if total is not None else data


def rng(ys):
    ys = sorted(ys); out = []; s = p = ys[0]
    for y in ys[1:]:
        if y == p + 1: p = y; continue
        out.append((s, p)); s = p = y
    out.append((s, p))
    return ', '.join(f'{a}' if a == b else f'{a}–{b}' for a, b in out)


CHASSIS = {'Honda-Civic': {'Eighth Generation': 'FD', 'Ninth Generation': 'FB', 'Tenth Generation': 'FC/FK', 'Eleventh Generation': 'FE/FL'},
           'Honda-Fit': {'Second Generation': 'GE', 'Third Generation': 'GK', 'Third Generation (Facelift)': 'GK', 'Fourth Generation': 'GR'}}


def gens(repo, years):
    try:
        g = yaml.safe_load(open(f'{ROOT}/{repo}/generations.yaml'))['generations']
    except Exception:
        return ''
    names = []
    for y in years:
        for x in g:
            if x['start_year'] <= y and (x['end_year'] is None or y <= x['end_year']):
                lab = CHASSIS.get(repo, {}).get(x['name'])
                if lab and lab not in names: names.append(lab)
    order = list(dict.fromkeys(CHASSIS.get(repo, {}).values()))
    return ' · '.join(sorted(names, key=order.index))


def dq(s):
    return s.replace('\\', '\\\\').replace("'", "\\'").replace('$', '\\$')


cars = []
total = skipped = bad = 0
for repo in sorted(glob.glob(ROOT + '/Honda-*')):
    rn = os.path.basename(repo)
    try:
        ss = json.load(open(repo + '/signalsets/v3/default.json'))
    except Exception:
        continue
    sig = {}
    for c in ss.get('commands', []):
        svc = list(c['cmd'].keys())[0]
        if svc != '22' or not re.fullmatch(r'DA[0-9A-F]{2}', c['hdr']): continue
        cmd = svc + c['cmd'][svc]
        for s in c.get('signals', []):
            if s.get('name', '').startswith('Raw first byte'): continue
            sig[s['id']] = (s, c, cmd)
    yrs = collections.defaultdict(set)
    for cs in glob.glob(repo + '/tests/test_cases/*/command_support.yaml'):
        y = int(re.search(r'/(\d{4})/', cs).group(1)); d = yaml.safe_load(open(cs))
        for ecu, lst in (d.get('supported_commands_by_ecu') or {}).items():
            for e in lst or []:
                e = str(e)
                if ':' in e:
                    for sid in e.split(':', 1)[1].split(','):
                        if sid in sig: yrs[sid].add(y)
    exs = collections.defaultdict(list)
    for cf in glob.glob(repo + '/tests/test_cases/*/commands/*.yaml'):
        y = int(re.search(r'/(\d{4})/', cf).group(1)); d = yaml.safe_load(open(cf))
        for tc in d.get('test_cases') or []:
            for k, v in (tc.get('expected_values') or {}).items():
                if k in sig and isinstance(v, (int, float)) and not isinstance(v, bool):
                    exs[k].append((y, tc['response'], v))
    items = []
    for sid, (s, c, cmd) in sig.items():
        if not yrs[sid]: continue
        total += 1
        f = s.get('fmt', {})
        if 'len' not in f: skipped += 1; continue
        fm = formula(f)
        if fm is None:
            skipped += 1
            if os.environ.get('DBG2'): print('SKIP', f.get('bix'), f['len'], f.get('sign'), f.get('map') is not None, s['name'][:50])
            continue
        n = len(cmd) // 2
        ok = True; best = None
        for (y, resp, v) in exs.get(sid, []):
            try:
                data = frames(resp, '18DAF1' + c['hdr'][2:])[n:]
                got = evalf(fm, data)
            except Exception as ex:
                if os.environ.get('DBG'): print('EXC', sid, fm, repr(ex), resp[:120])
                ok = False; break
            if abs(got - v) > max(0.02, abs(v) * 0.002): ok = False; break
            sc = (v not in (0, -40), y)
            if best is None or sc > best[0]: best = (sc, y, v)
        if not ok:
            bad += 1
            if os.environ.get('DBG'): print('FAIL', rn, sid, fm, f, exs[sid][0][2])
            continue
        unit = UNIT.get(f.get('unit') or '', '')
        lo = f.get('min', 0); hi = f.get('max', 100)
        dec = 0 if (f.get('div', 1) == 1 and float(f.get('mul', 1)).is_integer()) else (1 if f.get('div', 1) <= 10 else 2)
        nl = s['name'].lower()
        cvtb = f['bix'] // 8 if (('transmission' in nl or 'cvt' in nl or 'atf' in nl) and 'temperature' in nl and f['len'] == 8
                                and f.get('add') == -40 and f.get('mul', 1) == 1 and f.get('div', 1) == 1 and f['bix'] % 8 == 0) else -1
        items.append(dict(id=sid, cat=catOf(s), name=re.sub(r',\s*,', ',', s['name']), short=short(s['name']), unit=unit,
                          hdr='18DA' + c['hdr'][2:] + 'F1', cmd=cmd, f=fm, lo=lo, hi=hi, dec=dec, yset=set(yrs[sid]),
                          ex=best[1:] if best else None, nex=len(exs.get(sid, [])),
                          vary=len({e[2] for e in exs.get(sid, [])}) > 1, cvt=cvtb))
    # ค่าเดียวกันที่ OBDb แยกไว้หลายชื่อ (variant / PCM) แต่ถามกล่องเดียวกัน สูตรเดียวกัน → รวมเป็นอันเดียว
    merged = {}
    for x in sorted(items, key=lambda x: ('variant' in x['name'] or 'variation' in x['name'], -len(x['yset']), x['name'])):
        k = (x['hdr'], x['cmd'], x['f'], x['unit'])
        if k not in merged:
            merged[k] = x; continue
        m = merged[k]
        m['yset'] |= x['yset']; m['nex'] += x['nex']; m['vary'] |= x['vary']
        if m['ex'] is None or (x['ex'] and x['ex'][1] not in (0, -40) and m['ex'][1] in (0, -40)): m['ex'] = x['ex']
    items = list(merged.values())
    for x in items:
        x['years'] = rng(x['yset']); x['gen'] = gens(rn, x['yset'])
    if items:
        cars.append((rn, items))

title = {'Honda-Fit': 'Jazz / Fit', 'Honda-Jazz': 'Jazz (ยุโรป)'}
order = ['Honda-Civic', 'Honda-City', 'Honda-Fit', 'Honda-Jazz', 'Honda-HR-V', 'Honda-Brio', 'Honda-Accord', 'Honda-CR-V',
         'Honda-ZR-V', 'Honda-CR-Z', 'Honda-Insight', 'Honda-Odyssey', 'Honda-Pilot']
# ก้อน 222301 ของกล่องเครื่อง+เกียร์ (0E) — OBDb มีแค่คำตอบดิบ เราถอดเอง:
#  อุณหภูมิ = ไบต์ 26 − 40 (แปรผกผันกับแรงดันเซ็นเซอร์ไบต์ 25 เป็นเส้นเดียวกันทั้ง 2 คัน) · รอบพูลเลย์ตามที่ผู้ใช้ HR-V ถอดไว้ (hrvforum.com 15834)
#  ยืนยัน: อัตราทดที่คำนวณได้ 2.56 → 0.46 ตรงสเปก CVT ของ Fit GK (2.526–0.408)
def _cvt0e(sid, name, short, unit, f, lo, hi, dec, ex, cvt=-1):
    return {'id': sid, 'cat': 'เกียร์', 'name': name, 'short': short, 'unit': unit, 'hdr': '18DA0EF1', 'cmd': '222301', 'f': f, 'lo': lo, 'hi': hi,
            'dec': dec, 'years': '2018–2019', 'gen': 'GK CVT', 'ex': (2018, ex), 'nex': 18, 'vary': True, 'cvt': cvt}
for rn, items in cars:
    if rn == 'Honda-Fit':
        items += [
            _cvt0e('FIT_CVTF_T_0E', 'CVT fluid temperature (CVTF)', 'CVTF TEMP', 'C', 'AA-40', -40, 160, 0, 65, 26),
            _cvt0e('FIT_CVT_RATIO_0E', 'CVT ratio (actual, from pulleys)', 'CVT RATIO', '', '(J*256+K)/(L*256+M)', 0.3, 3, 2, 0.98),
            _cvt0e('FIT_CVT_IN_0E', 'CVT drive pulley speed', 'CVT IN RPM', 'rpm', 'J*256+K', 0, 8000, 0, 1502),
            _cvt0e('FIT_CVT_OUT_0E', 'CVT driven pulley speed', 'CVT OUT RPM', 'rpm', 'L*256+M', 0, 12000, 0, 1527),
        ]
cars.sort(key=lambda c: order.index(c[0]) if c[0] in order else 99)
o = ['''// obdb_presets.dart — สร้างอัตโนมัติด้วย tools/obdb/gen_all.py (ห้ามแก้มือ)
// ค่าเฉพาะ Honda ทุกค่าที่มีรถจริงตอบในชุดทดสอบของ OBDb (https://github.com/OBDb)
//  ดัดแปลงจาก OBDb โดยผู้ร่วมพัฒนา · สัญญาอนุญาต CC BY-SA 4.0 (https://creativecommons.org/licenses/by-sa/4.0/) · ไฟล์นี้ใช้สัญญาอนุญาตเดียวกัน
//  การดัดแปลง: เลือกเฉพาะค่าที่รถตอบจริง · แปลงเป็นสูตรแบบ Torque · ตรวจสูตรกับคำตอบจริงทุกตัวอย่าง · ย่อชื่อ / จัดหมวดเป็นภาษาไทย
// อ่านอย่างเดียว (service 22)

const String kObdbCredit = 'ข้อมูลบางส่วนดัดแปลงจาก OBDb (github.com/OBDb) โดยผู้ร่วมพัฒนา · สัญญาอนุญาต CC BY-SA 4.0';
const String kObdbUrl = 'https://github.com/OBDb';
const String kObdbLicenseUrl = 'https://creativecommons.org/licenses/by-sa/4.0/';

class ObdbSig {
  const ObdbSig(this.id, this.cat, this.name, this.short, this.unit, this.hdr, this.cmd, this.formula, this.lo, this.hi, this.dec,
      this.years, this.gen, this.exYear, this.exVal, this.nEx, this.vary, this.cvtByte);
  final String id, cat, name, short, unit, hdr, cmd, formula, years, gen;
  final double lo, hi, exVal;
  final int dec, exYear, nEx, cvtByte;
  /// ตัวอย่างค่าเปลี่ยนไปมา (ไม่ใช่ค่าคงที่ตัวเดียว)
  final bool vary;
  /// ใส่ช่อง CVT TEMP ได้ (อุณหภูมิน้ำมันเกียร์ ไบต์เดียว −40)
  bool get isAtf => cvtByte >= 0;
}

class ObdbCar {
  const ObdbCar(this.title, this.repo, this.sigs);
  final String title, repo;
  final List<ObdbSig> sigs;
}

const List<String> kObdbCats = [''' + ', '.join(f"'{c}'" for c in CATORD + ['อื่น ๆ']) + '''];

const List<ObdbCar> kObdbCars = [''']
n = 0
for rn, items in cars:
    items.sort(key=lambda x: ((CATORD + ['อื่น ๆ']).index(x['cat']), x['name']))
    o.append(f"  ObdbCar('{title.get(rn, rn.replace('Honda-', ''))}', '{rn}', [")
    for x in items:
        e = x['ex'] or (0, 0)
        o.append(f"    ObdbSig('{x['id']}', '{x['cat']}', '{dq(x['name'])}', '{dq(x['short'])}', '{x['unit']}', '{x['hdr']}', '{x['cmd']}', "
                 f"'{x['f']}', {float(x['lo'])}, {float(x['hi'])}, {x['dec']}, '{x['years']}', '{x['gen']}', {e[0]}, {float(e[1])}, {x['nex']}, "
                 f"{'true' if x['vary'] else 'false'}, {x['cvt']}),")
        n += 1
    o.append('  ]),')
o.append('];\n')
open(OUT, 'w').write('\n'.join(o))
print(f'signals with confirmed years: {total} · written {n} · formula not convertible {skipped} · failed check {bad}')
for rn, items in cars: print(' ', rn, len(items))
