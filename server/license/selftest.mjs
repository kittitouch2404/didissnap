// ทดสอบเซิร์ฟเวอร์สิทธิ์ตัวจริงหลัง deploy (บัญชีชั่วคราว ลบทิ้งตอนจบ) · รหัสแอดมินมาจาก env ADMIN ไม่พิมพ์ออกมา
const url = process.argv[2], AD = process.env.ADMIN;
const id = 'selftest-' + Date.now().toString(36), pass = crypto.randomUUID();
const A = { hw: 'aaaaaaaaaaaa', hw2: '1111111111111111', ver: 'selftest' }, B = { hw: 'bbbbbbbbbbbb', hw2: '2222222222222222', ver: 'selftest' };
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
async function call(p, b, admin) {
  const r = await fetch(url + p, { method: 'POST', body: JSON.stringify(b), headers: { 'content-type': 'application/json', ...(admin ? { authorization: 'Bearer ' + AD } : {}) } });
  const t = await r.text();
  try { return JSON.parse(t); } catch (_) { return { ok: false, code: 'http' + r.status, msg: t.slice(0, 120) }; }
}
let bad = 0;
/// KV ของ Cloudflare กระจายข้อมูลช้าได้ถึง ~60 วิ → ลองซ้ำก่อนตัดสิน
async function T(name, f, want) {
  const t0 = Date.now();
  let r, got;
  for (let i = 0; i < 16; i++) {
    r = await f();
    got = r.ok ? 'ok' : r.code;
    if (got === want) break;
    await sleep(6000);
  }
  const s = ((Date.now() - t0) / 1000).toFixed(1);
  if (got === want) console.log(`PASS ${name} (${s}s)`);
  else { bad++; console.log(`FAIL ${name}: got ${got} want ${want} ${r.msg || ''} (${s}s)`); }
  return r;
}
// เวอร์ชันใหม่กระจายไปทุกจุดของ Cloudflare ช้าได้ถึง ~1-2 นาที → ลองซ้ำก่อนตัดสิน
let pg;
for (let i = 0; i < 16; i++) {
  pg = await fetch(url + '/admin');
  if (pg.status === 200) break;
  await sleep(8000);
}
const html = await pg.text();
if (pg.status === 200 && html.includes('id="login"') && !html.includes('__NONCE__') && (pg.headers.get('content-security-policy') || '').includes("frame-ancestors 'none'")) console.log('PASS admin page');
else { bad++; console.log('FAIL admin page', pg.status); }
try {
  await T('create', () => call('/v1/admin/create', { id, pass, feat: 127, note: 'selftest' }, true), 'ok');
  const l = await T('login PC A', () => call('/v1/login', { id, pass, ...A }), 'ok');
  await T('login PC B blocked', () => call('/v1/login', { id, pass, ...B }), 'other_pc');
  await T('renew', () => call('/v1/renew', { id, token: l.token, ...A }), 'ok');
  const r = await T('renew again with the same token (lost reply)', () => call('/v1/renew', { id, token: l.token, ...A }), 'ok');
  await T('unbind', () => call('/v1/admin/update', { id, unbind: true }, true), 'ok');
  await T('old PC revoked', () => call('/v1/renew', { id, token: r.token, ...A }), 'revoked');
  await T('PC B can log in', () => call('/v1/login', { id, pass, ...B }), 'ok');
  await T('disable', () => call('/v1/admin/update', { id, disabled: true }, true), 'ok');
  await T('disabled account blocked', () => call('/v1/login', { id, pass, ...B }), 'disabled');
} finally {
  const d = await call('/v1/admin/delete', { id }, true);
  console.log('cleanup', d.ok ? 'ok' : d.code);
}
process.exit(bad ? 1 : 0);
