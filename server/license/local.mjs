// รันเซิร์ฟเวอร์สิทธิ์ในเครื่อง (เก็บในแรม) ไว้ทดสอบโปรแกรม · node local.mjs <seedhex> <admin> [port]  → พิมพ์ public key
import http from 'node:http';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import crypto from 'node:crypto';
import { fileURLToPath, pathToFileURL } from 'node:url';
const here = path.dirname(fileURLToPath(import.meta.url));
const tmp = path.join(fs.mkdtempSync(path.join(os.tmpdir(), 'lic')), 'w.mjs');
fs.copyFileSync(path.join(here, 'worker.js'), tmp);
fs.copyFileSync(path.join(here, 'admin_page.js'), path.join(path.dirname(tmp), 'admin_page.js'));
fs.writeFileSync(path.join(path.dirname(tmp), 'package.json'), '{"type":"module"}');
const worker = (await import(pathToFileURL(tmp).href)).default;
const m = new Map();
const KV = {
  get: async (k, t) => (m.has(k) ? (t === 'json' ? JSON.parse(m.get(k).v) : m.get(k).v) : null),
  put: async (k, v, o = {}) => void m.set(k, { v, md: o.metadata }),
  delete: async (k) => void m.delete(k),
  list: async ({ prefix }) => ({ keys: [...m].filter(([k]) => k.startsWith(prefix)).sort().map(([name, x]) => ({ name, metadata: x.md })), list_complete: true }),
};
const [, , seed, admin, port = '8787'] = process.argv;
const env = { KV, LICENSE_SEED: seed, ADMIN_TOKEN: admin };
const priv = crypto.createPrivateKey({ key: Buffer.concat([Buffer.from('302e020100300506032b657004220420', 'hex'), Buffer.from(seed, 'hex')]), format: 'der', type: 'pkcs8' });
let drop = false; // /_drop = ทำงานจริงแต่ตัดสายก่อนตอบครั้งถัดไป (จำลองเน็ตหลุด)
http.createServer(async (q, s) => {
  if (q.url === '/_drop') { drop = true; return s.end('{"ok":true}'); }
  const ch = [];
  for await (const c of q) ch.push(c);
  const r = await worker.fetch(new Request('http://x' + q.url, { method: q.method, headers: q.headers, body: ch.length ? Buffer.concat(ch) : undefined }), env);
  const t = await r.text();
  if (drop) { drop = false; return q.socket.destroy(); }
  s.writeHead(r.status, Object.fromEntries(r.headers));
  s.end(t);
}).listen(+port, '127.0.0.1');
console.log(Buffer.from(crypto.createPublicKey(priv).export({ format: 'jwk' }).x, 'base64url').toString('hex'));
