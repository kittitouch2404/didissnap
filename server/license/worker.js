// Didis license server — Cloudflare Worker + D1
//  ล็อกอิน ID / รหัสผ่าน → ผูกบัญชีกับเครื่อง (HWID) ครั้งแรก → ส่งคีย์ที่เซ็นแล้ว (รูปแบบ D1 เดิมของแอป)
//  คีย์อายุไม่เกิน 30 วัน (ใช้ออฟไลน์ได้) · แอปต่ออายุเองด้วย token ของเครื่อง · แอดมินปลดเครื่อง / ระงับได้
//
//  Secrets (ตั้งใน Cloudflare, ไม่อยู่ในโค้ด):
//    LICENSE_SEED  = กุญแจลับ Ed25519 (32 ไบต์ hex) — เซ็นคีย์
//    ADMIN_TOKEN   = รหัสแอดมิน (ยาว ๆ สุ่ม) — ใช้กับ /v1/admin/*
//  Binding: DB = D1 database

const EPOCH = Date.UTC(2020, 0, 1);
const GRACE_DAYS = 30; // ใช้ออฟไลน์ได้กี่วันต่อคีย์หนึ่งใบ
const PBKDF2_ITER = 20000;
const MAX_FAILS = 8; // ใส่รหัสผิดติดกันเท่านี้ → ล็อก 15 นาที
const LOCK_MS = 15 * 60 * 1000;

const enc = new TextEncoder();
const hex = (b) => [...new Uint8Array(b)].map((x) => x.toString(16).padStart(2, '0')).join('');
const unhex = (s) => new Uint8Array(s.match(/../g).map((h) => parseInt(h, 16)));
const b64u = (b) => btoa(String.fromCharCode(...new Uint8Array(b))).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
const today = () => Math.floor((Date.now() - EPOCH) / 86400000);

function json(o, status = 200) {
  return new Response(JSON.stringify(o), { status, headers: { 'content-type': 'application/json; charset=utf-8', 'cache-control': 'no-store' } });
}
const err = (msg, status = 400, code = 'err') => json({ ok: false, code, msg }, status);

async function sha256(s) {
  return hex(await crypto.subtle.digest('SHA-256', enc.encode(s)));
}

async function pbkdf2(pass, saltHex) {
  const k = await crypto.subtle.importKey('raw', enc.encode(pass), 'PBKDF2', false, ['deriveBits']);
  const bits = await crypto.subtle.deriveBits({ name: 'PBKDF2', hash: 'SHA-256', salt: unhex(saltHex), iterations: PBKDF2_ITER }, k, 256);
  return hex(bits);
}

function sameStr(a, b) {
  // เทียบแบบเวลาคงที่
  const x = enc.encode(a), y = enc.encode(b);
  let d = x.length ^ y.length;
  for (let i = 0; i < Math.max(x.length, y.length); i++) d |= (x[i] || 0) ^ (y[i] || 0);
  return d === 0;
}

const randHex = (n) => hex(crypto.getRandomValues(new Uint8Array(n)));

let _signKey;
async function signKey(env) {
  if (_signKey) return _signKey;
  const seed = (env.LICENSE_SEED || '').replace(/[^0-9a-fA-F]/g, '');
  if (seed.length !== 64) throw new Error('LICENSE_SEED not set');
  const pkcs8 = new Uint8Array([...unhex('302e020100300506032b657004220420'), ...unhex(seed)]);
  _signKey = await crypto.subtle.importKey('pkcs8', pkcs8, { name: 'Ed25519' }, false, ['sign']);
  return _signKey;
}

/// คีย์รูปแบบเดียวกับแอป: base64url("D1|mid|exp|feathex") + "." + base64url(sig)
async function issue(env, mid, expDays, feat) {
  const payload = enc.encode(`D1|${mid}|${expDays}|${(feat | 1).toString(16)}`);
  const sig = await crypto.subtle.sign({ name: 'Ed25519' }, await signKey(env), payload);
  return `${b64u(payload)}.${b64u(sig)}`;
}

/// วันหมดอายุของคีย์ใบนี้: ไม่เกิน 30 วันจากวันนี้ และไม่เกินวันหมดอายุบัญชี
function keyExp(acc) {
  const g = today() + GRACE_DAYS;
  return acc.exp_days > 0 ? Math.min(acc.exp_days, g) : g;
}

async function logEv(env, id, act, hw, ip, info = '') {
  try {
    await env.DB.prepare('INSERT INTO events (ts,id,act,hw,ip,info) VALUES (?,?,?,?,?,?)').bind(Date.now(), id, act, hw || '', ip || '', info).run();
  } catch (_) {}
}

const cleanId = (s) => String(s || '').trim().toLowerCase().slice(0, 64);
const cleanHw = (s) => String(s || '').toLowerCase().replace(/[^0-9a-f]/g, '').slice(0, 64);

/// ตรวจบัญชี + เครื่อง แล้วออกคีย์ + token ใหม่ (ใช้ทั้ง login และ renew)
async function grant(env, acc, hw, hw2, ver, ip, act) {
  if (acc.disabled) return err('บัญชีนี้ถูกระงับ ติดต่อผู้ขาย', 403, 'disabled');
  if (acc.exp_days > 0 && today() > acc.exp_days) return err('บัญชีหมดอายุแล้ว ติดต่อผู้ขาย', 403, 'expired');
  if (!acc.hw) {
    acc.hw = hw;
    acc.hw2 = hw2;
    await logEv(env, acc.id, 'bind', hw, ip, hw2);
  } else if (acc.hw !== hw || (acc.hw2 && hw2 && acc.hw2 !== hw2)) {
    await logEv(env, acc.id, 'other_pc', hw, ip, hw2);
    return err('บัญชีนี้ใช้กับเครื่องอื่นอยู่แล้ว · ต้องการย้ายเครื่อง ติดต่อผู้ขายให้ปลดเครื่องเก่า', 403, 'other_pc');
  } else if (!acc.hw2 && hw2) {
    acc.hw2 = hw2;
  }
  const token = randHex(32);
  const exp = keyExp(acc);
  const key = await issue(env, acc.hw, exp, acc.feat);
  await env.DB.prepare('UPDATE accounts SET hw=?, hw2=?, token_hash=?, fails=0, lock_until=0, last_seen=?, last_ver=? WHERE id=?')
    .bind(acc.hw, acc.hw2, await sha256(token), Date.now(), String(ver || '').slice(0, 32), acc.id).run();
  await logEv(env, acc.id, act, hw, ip);
  return json({ ok: true, key, token, exp_days: exp, acc_exp_days: acc.exp_days, feat: acc.feat | 1 });
}

async function login(env, b, ip) {
  const id = cleanId(b.id), pass = String(b.pass || ''), hw = cleanHw(b.hw), hw2 = cleanHw(b.hw2);
  if (!id || !pass) return err('ใส่ ID และรหัสผ่าน');
  if (hw.length !== 12) return err('อ่านรหัสเครื่องไม่ได้');
  const acc = await env.DB.prepare('SELECT * FROM accounts WHERE id=?').bind(id).first();
  if (!acc) {
    await pbkdf2(pass, '00'); // ใช้เวลาเท่ากัน ไม่บอกใบ้ว่ามี ID นี้ไหม
    return err('ID หรือรหัสผ่านไม่ถูกต้อง', 401, 'bad_login');
  }
  if (acc.lock_until > Date.now()) return err('ใส่รหัสผิดหลายครั้ง ลองใหม่ใน 15 นาที', 429, 'locked');
  if (!sameStr(await pbkdf2(pass, acc.salt), acc.hash)) {
    const f = acc.fails + 1;
    await env.DB.prepare('UPDATE accounts SET fails=?, lock_until=? WHERE id=?').bind(f >= MAX_FAILS ? 0 : f, f >= MAX_FAILS ? Date.now() + LOCK_MS : 0, id).run();
    await logEv(env, id, 'bad_pass', hw, ip);
    return err('ID หรือรหัสผ่านไม่ถูกต้อง', 401, 'bad_login');
  }
  return grant(env, acc, hw, hw2, b.ver, ip, 'login');
}

async function renew(env, b, ip) {
  const id = cleanId(b.id), token = String(b.token || ''), hw = cleanHw(b.hw), hw2 = cleanHw(b.hw2);
  const acc = id ? await env.DB.prepare('SELECT * FROM accounts WHERE id=?').bind(id).first() : null;
  if (!acc || !token || !acc.token_hash || !sameStr(await sha256(token), acc.token_hash)) {
    return err('ต้องล็อกอินใหม่', 401, 'relogin');
  }
  return grant(env, acc, hw, hw2, b.ver, ip, 'renew');
}

// ---------- แอดมิน ----------
async function admin(env, path, b) {
  const db = env.DB;
  if (path === 'list') {
    const r = await db.prepare('SELECT id,hw,hw2,feat,exp_days,disabled,note,created,last_seen,last_ver,lock_until FROM accounts ORDER BY created DESC').all();
    return json({ ok: true, today: today(), accounts: r.results });
  }
  if (path === 'events') {
    const r = await db.prepare('SELECT * FROM events WHERE (?1 = \'\' OR id = ?1) ORDER BY ts DESC LIMIT 200').bind(cleanId(b.id)).all();
    return json({ ok: true, events: r.results });
  }
  const id = cleanId(b.id);
  if (!id) return err('ไม่มี ID');
  if (path === 'create') {
    if (!/^[a-z0-9._@-]{3,64}$/.test(id)) return err('ID ใช้ได้ a-z 0-9 . _ - @ ยาว 3-64 ตัว');
    const pass = String(b.pass || '');
    if (pass.length < 8) return err('รหัสผ่านอย่างน้อย 8 ตัว');
    const salt = randHex(16);
    try {
      await db.prepare('INSERT INTO accounts (id,salt,hash,feat,exp_days,note,created) VALUES (?,?,?,?,?,?,?)')
        .bind(id, salt, await pbkdf2(pass, salt), (b.feat | 0) | 1, Math.max(0, b.exp_days | 0), String(b.note || '').slice(0, 200), Date.now()).run();
    } catch (_) {
      return err('มี ID นี้แล้ว');
    }
    await logEv(env, id, 'created', '', '');
    return json({ ok: true });
  }
  const acc = await db.prepare('SELECT * FROM accounts WHERE id=?').bind(id).first();
  if (!acc) return err('ไม่พบ ID นี้', 404);
  if (path === 'update') {
    if (b.pass !== undefined) {
      const pass = String(b.pass);
      if (pass.length < 8) return err('รหัสผ่านอย่างน้อย 8 ตัว');
      acc.salt = randHex(16);
      acc.hash = await pbkdf2(pass, acc.salt);
      acc.token_hash = ''; // เปลี่ยนรหัส = เครื่องต้องล็อกอินใหม่ตอนต่ออายุ
    }
    if (b.feat !== undefined) acc.feat = (b.feat | 0) | 1;
    if (b.exp_days !== undefined) acc.exp_days = Math.max(0, b.exp_days | 0);
    if (b.disabled !== undefined) acc.disabled = b.disabled ? 1 : 0;
    if (b.note !== undefined) acc.note = String(b.note).slice(0, 200);
    if (b.unbind) {
      acc.hw = '';
      acc.hw2 = '';
      acc.token_hash = '';
    }
    if (b.unlock) acc.lock_until = 0;
    await db.prepare('UPDATE accounts SET salt=?,hash=?,feat=?,exp_days=?,disabled=?,note=?,hw=?,hw2=?,token_hash=?,lock_until=?,fails=0 WHERE id=?')
      .bind(acc.salt, acc.hash, acc.feat, acc.exp_days, acc.disabled, acc.note, acc.hw, acc.hw2, acc.token_hash, acc.lock_until, id).run();
    await logEv(env, id, b.unbind ? 'unbind' : 'update', '', '');
    return json({ ok: true });
  }
  if (path === 'delete') {
    await db.prepare('DELETE FROM accounts WHERE id=?').bind(id).run();
    await logEv(env, id, 'deleted', '', '');
    return json({ ok: true });
  }
  return err('ไม่รู้จักคำสั่ง', 404);
}

export default {
  async fetch(req, env) {
    const url = new URL(req.url);
    const ip = req.headers.get('cf-connecting-ip') || '';
    if (url.pathname === '/' || url.pathname === '/v1/ping') return json({ ok: true, service: 'didis-license', today: today() });
    if (req.method !== 'POST') return err('POST only', 405);
    let b = {};
    try {
      b = await req.json();
    } catch (_) {
      return err('ข้อมูลไม่ถูกต้อง');
    }
    try {
      if (url.pathname === '/v1/login') return await login(env, b, ip);
      if (url.pathname === '/v1/renew') return await renew(env, b, ip);
      if (url.pathname.startsWith('/v1/admin/')) {
        const auth = (req.headers.get('authorization') || '').replace(/^Bearer\s+/i, '');
        if (!env.ADMIN_TOKEN || env.ADMIN_TOKEN.length < 16 || !sameStr(auth, env.ADMIN_TOKEN)) {
          await new Promise((r) => setTimeout(r, 400));
          return err('รหัสแอดมินไม่ถูกต้อง', 401, 'admin');
        }
        return await admin(env, url.pathname.slice('/v1/admin/'.length), b);
      }
      return err('ไม่พบ', 404);
    } catch (e) {
      return err('เซิร์ฟเวอร์ผิดพลาด', 500, 'server');
    }
  },
};
