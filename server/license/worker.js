// Didis license server — Cloudflare Worker + Workers KV
//  ล็อกอิน ID / รหัสผ่าน → ผูกบัญชีกับเครื่อง (HWID) ครั้งแรก → ส่งคีย์ที่เซ็นแล้ว (รูปแบบ D1 เดิมของแอป)
//  คีย์อายุไม่เกิน 7 วัน (ใช้ออฟไลน์ได้) · แอปต่ออายุเองด้วย token ของเครื่อง · แอดมินปลดเครื่อง / ระงับได้
//
//  Secrets (ตั้งใน Cloudflare, ไม่อยู่ในโค้ด):
//    LICENSE_SEED  = กุญแจลับ Ed25519 (32 ไบต์ hex) — เซ็นคีย์
//    ADMIN_TOKEN   = รหัสแอดมิน (ยาว ๆ สุ่ม) — ใช้กับ /v1/admin/*
//  Binding: KV = Workers KV namespace  (acc:<id> = บัญชี JSON · ev:<id>:<ts> = ประวัติ เก็บ 180 วัน)

import { adminPage } from './admin_page.js';

const EPOCH = Date.UTC(2020, 0, 1);
const GRACE_DAYS = 7; // ใช้ออฟไลน์ได้กี่วันต่อคีย์หนึ่งใบ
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

/// วันหมดอายุของคีย์ใบนี้: ไม่เกิน GRACE_DAYS จากวันนี้ และไม่เกินวันหมดอายุบัญชี
function keyExp(acc) {
  const g = today() + GRACE_DAYS;
  return acc.exp_days > 0 ? Math.min(acc.exp_days, g) : g;
}

// ---------- ที่เก็บ (KV) ----------
const ACC_DEFAULT = { hw: '', hw2: '', feat: 1, exp_days: 0, disabled: 0, note: '', token_hash: '', prev_hash: '', revoked: [], fails: 0, lock_until: 0, created: 0, last_seen: 0, last_ver: '' };
async function getAcc(env, id) {
  const v = await env.KV.get('acc:' + id, 'json');
  return v ? { ...ACC_DEFAULT, ...v, id } : null;
}
async function putAcc(env, acc) {
  await env.KV.put('acc:' + acc.id, JSON.stringify(acc));
}
async function listKeys(env, prefix, max = 1000) {
  const out = [];
  let cursor;
  do {
    const r = await env.KV.list({ prefix, cursor, limit: 1000 });
    out.push(...r.keys);
    cursor = r.list_complete ? undefined : r.cursor;
  } while (cursor && out.length < max);
  return out;
}

async function logEv(env, id, act, hw, ip, info = '') {
  try {
    const ts = Date.now();
    // คีย์เรียงย้อนเวลา (ใหม่ก่อน) · หมดอายุเอง 180 วัน
    const rev = String(9999999999999 - ts).padStart(13, '0');
    await env.KV.put(`ev:${id}:${rev}`, '', { expirationTtl: 180 * 86400, metadata: { ts, act, hw: hw || '', ip: ip || '', info } });
  } catch (_) {}
}

const cleanId = (s) => String(s || '').trim().toLowerCase().slice(0, 64);
const cleanHw = (s) => String(s || '').toLowerCase().replace(/[^0-9a-f]/g, '').slice(0, 64);

/// ตรวจบัญชี + เครื่อง แล้วออกคีย์ + token ใหม่ (ใช้ทั้ง login และ renew)
//  used = แฮชของ token ที่ใช้ต่ออายุครั้งนี้ → ยังรับซ้ำได้จนกว่า token ใหม่จะถูกใช้ (คำตอบหายกลางทาง เครื่องยังถือ token เดิม)
async function grant(env, acc, hw, hw2, ver, ip, act, used = '') {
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
  Object.assign(acc, { token_hash: await sha256(token), prev_hash: used, fails: 0, lock_until: 0, last_seen: Date.now(), last_ver: String(ver || '').slice(0, 32) });
  await putAcc(env, acc);
  await logEv(env, acc.id, act, hw, ip);
  // now = เวลาเซิร์ฟเวอร์ (แอปใช้จับนาฬิกาเครื่องที่ตั้งผิด / ตั้งย้อน)
  return json({ ok: true, now: Date.now(), key, token, exp_days: exp, acc_exp_days: acc.exp_days, feat: acc.feat | 1 });
}

async function login(env, b, ip) {
  const id = cleanId(b.id), pass = String(b.pass || ''), hw = cleanHw(b.hw), hw2 = cleanHw(b.hw2);
  if (!id || !pass) return err('ใส่ ID และรหัสผ่าน');
  if (hw.length !== 12) return err('อ่านรหัสเครื่องไม่ได้');
  const acc = await getAcc(env, id);
  if (!acc) {
    await pbkdf2(pass, '00'); // ใช้เวลาเท่ากัน ไม่บอกใบ้ว่ามี ID นี้ไหม
    return err('ID หรือรหัสผ่านไม่ถูกต้อง', 401, 'bad_login');
  }
  if (acc.lock_until > Date.now()) return err('ใส่รหัสผิดหลายครั้ง ลองใหม่ใน 15 นาที', 429, 'locked');
  if (!sameStr(await pbkdf2(pass, acc.salt), acc.hash)) {
    const f = acc.fails + 1;
    acc.fails = f >= MAX_FAILS ? 0 : f;
    acc.lock_until = f >= MAX_FAILS ? Date.now() + LOCK_MS : 0;
    await putAcc(env, acc);
    await logEv(env, id, 'bad_pass', hw, ip);
    return err('ID หรือรหัสผ่านไม่ถูกต้อง', 401, 'bad_login');
  }
  return grant(env, acc, hw, hw2, b.ver, ip, 'login');
}

async function renew(env, b, ip) {
  const id = cleanId(b.id), token = String(b.token || ''), hw = cleanHw(b.hw), hw2 = cleanHw(b.hw2);
  const acc = id ? await getAcc(env, id) : null;
  if (!acc || !token) return err('ต้องล็อกอินใหม่', 401, 'relogin');
  const h = await sha256(token);
  // token ที่ผู้ขายยกเลิกเอง (ปลดเครื่อง / ตั้งรหัสใหม่) = แอปลบคีย์ทันที · ต่างจาก relogin (token ไม่ตรงเฉย ๆ = คีย์เดิมใช้ต่อจนหมดอายุ)
  if (acc.revoked.includes(h)) return err('ผู้ขายปลดเครื่องนี้หรือตั้งรหัสผ่านใหม่ ต้องล็อกอินใหม่', 403, 'revoked');
  const okTok = (acc.token_hash && sameStr(h, acc.token_hash)) || (acc.prev_hash && sameStr(h, acc.prev_hash));
  if (!okTok) return err('ต้องล็อกอินใหม่', 401, 'relogin');
  return grant(env, acc, hw, hw2, b.ver, ip, 'renew', h);
}

/// ยกเลิก token ที่ออกไปแล้วของบัญชีนี้
function revoke(acc) {
  acc.revoked = [...acc.revoked, acc.token_hash, acc.prev_hash].filter(Boolean).slice(-8);
  acc.token_hash = '';
  acc.prev_hash = '';
}

// ---------- แอดมิน ----------
async function admin(env, path, b) {
  if (path === 'list') {
    const keys = await listKeys(env, 'acc:');
    const accs = (await Promise.all(keys.map((k) => getAcc(env, k.name.slice(4))))).filter(Boolean);
    accs.sort((a, b) => b.created - a.created);
    const pub = accs.map(({ salt, hash, token_hash, prev_hash, revoked, ...rest }) => rest);
    return json({ ok: true, today: today(), accounts: pub });
  }
  if (path === 'events') {
    const qid = cleanId(b.id);
    const keys = await listKeys(env, qid ? `ev:${qid}:` : 'ev:', 200);
    const ev = keys.map((k) => ({ id: k.name.split(':')[1], ...(k.metadata || {}) })).sort((a, b) => b.ts - a.ts).slice(0, 200);
    return json({ ok: true, events: ev });
  }
  const id = cleanId(b.id);
  if (!id) return err('ไม่มี ID');
  if (path === 'create') {
    if (!/^[a-z0-9._@-]{3,64}$/.test(id)) return err('ID ใช้ได้ a-z 0-9 . _ - @ ยาว 3-64 ตัว');
    const pass = String(b.pass || '');
    if (pass.length < 8) return err('รหัสผ่านอย่างน้อย 8 ตัว');
    if (await getAcc(env, id)) return err('มี ID นี้แล้ว');
    const salt = randHex(16);
    await putAcc(env, { ...ACC_DEFAULT, id, salt, hash: await pbkdf2(pass, salt), feat: (b.feat | 0) | 1, exp_days: Math.max(0, b.exp_days | 0), note: String(b.note || '').slice(0, 200), created: Date.now() });
    await logEv(env, id, 'created', '', '');
    return json({ ok: true });
  }
  const acc = await getAcc(env, id);
  if (!acc) return err('ไม่พบ ID นี้', 404);
  if (path === 'update') {
    if (b.pass !== undefined) {
      const pass = String(b.pass);
      if (pass.length < 8) return err('รหัสผ่านอย่างน้อย 8 ตัว');
      acc.salt = randHex(16);
      acc.hash = await pbkdf2(pass, acc.salt);
      revoke(acc); // เปลี่ยนรหัส = เครื่องต้องล็อกอินใหม่ตอนต่ออายุ
    }
    if (b.feat !== undefined) acc.feat = (b.feat | 0) | 1;
    if (b.exp_days !== undefined) acc.exp_days = Math.max(0, b.exp_days | 0);
    if (b.disabled !== undefined) acc.disabled = b.disabled ? 1 : 0;
    if (b.note !== undefined) acc.note = String(b.note).slice(0, 200);
    if (b.unbind) {
      acc.hw = '';
      acc.hw2 = '';
      revoke(acc);
    }
    if (b.unlock) acc.lock_until = 0;
    acc.fails = 0;
    await putAcc(env, acc);
    await logEv(env, id, b.unbind ? 'unbind' : 'update', '', '');
    return json({ ok: true });
  }
  if (path === 'delete') {
    await env.KV.delete('acc:' + id);
    await logEv(env, id, 'deleted', '', '');
    return json({ ok: true });
  }
  return err('ไม่รู้จักคำสั่ง', 404);
}

// กันเดารหัสแอดมิน: ผิด 10 ครั้งจากที่เดียวกัน → พัก 15 นาที (จำในแรมของเซิร์ฟเวอร์แต่ละจุด = กันได้ระดับหนึ่ง ตัวกันจริงคือรหัสที่ยาว)
const _bad = new Map();
function badAdmin(ip, add = false) {
  const now = Date.now();
  let x = _bad.get(ip);
  if (x && now - x.t > LOCK_MS) {
    _bad.delete(ip);
    x = undefined;
  }
  if (add) {
    if (_bad.size > 5000) _bad.clear();
    _bad.set(ip, { n: (x?.n || 0) + 1, t: now });
  }
  return (x?.n || 0) >= 10;
}

export default {
  async fetch(req, env) {
    const url = new URL(req.url);
    const ip = req.headers.get('cf-connecting-ip') || '';
    if (url.pathname === '/' || url.pathname === '/v1/ping') return json({ ok: true, service: 'didis-license', today: today() });
    if (url.pathname === '/admin' && req.method === 'GET') return adminPage();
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
        if (badAdmin(ip)) return err('ใส่รหัสแอดมินผิดหลายครั้ง ลองใหม่ใน 15 นาที', 429, 'locked');
        const auth = (req.headers.get('authorization') || '').replace(/^Bearer\s+/i, '');
        if (!env.ADMIN_TOKEN || env.ADMIN_TOKEN.length < 16 || !sameStr(auth, env.ADMIN_TOKEN)) {
          badAdmin(ip, true);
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
