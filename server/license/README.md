# Didis license server (Cloudflare Workers + KV)

ล็อกอิน ID / รหัสผ่าน → ผูกบัญชีกับเครื่อง (HWID) เครื่องเดียว → ส่งคีย์ที่เซ็นแล้ว (อายุ ≤ 7 วัน ใช้ออฟไลน์ได้)
แอปต่ออายุคีย์เองเมื่อต่อเน็ต · แอดมินปลดเครื่อง / ระงับ / ตั้งรหัสใหม่ ได้จากในโปรแกรม Windows (โหมดเจ้าของ → บัญชีลูกค้า)

## ตั้งครั้งแรก
1. สมัคร Cloudflare (ฟรี) → Account API Tokens → Create Token → template **Edit Cloudflare Workers** → สร้าง → ได้ token
   (ต้องมี Workers Scripts + Workers KV Storage แบบ Write — template นี้มีครบแล้ว)
2. Account ID: หน้า Workers & Pages ด้านขวา
3. GitHub repo → Settings → Secrets and variables → Actions → New repository secret:
   - `CLOUDFLARE_API_TOKEN` = token จากข้อ 1
   - `CLOUDFLARE_ACCOUNT_ID` = จากข้อ 2
   - `LICENSE_ADMIN_TOKEN` = รหัสแอดมิน ตั้งเองยาว ๆ (≥ 16 ตัว) จดเก็บไว้ ใช้ตอนเปิดหน้า "บัญชีลูกค้า"
4. Actions → **Deploy license server** → Run workflow
5. หน้า Summary ของรอบนั้นจะมี **URL** และ **Public key** → ใส่ใน `lib/data/license.dart`
   (`kLicenseServer`, `kServerPubHex`) แล้ว build Windows

ห้ามใส่ token / รหัสแอดมิน ลงในโค้ด แชท หรือไฟล์ใน repo — ใส่ใน GitHub secrets เท่านั้น
กุญแจลับที่ใช้เซ็นคีย์ถูกสร้างในเครื่อง GitHub Actions แล้วส่งเข้า Cloudflare ตรง ๆ ไม่มีใครเห็น

## หน้าเว็บจัดการบัญชี
เปิด `<เซิร์ฟเวอร์>/admin` จากมือถือ / คอม ใส่รหัสแอดมินเดียวกัน (ในโปรแกรม Windows ก็ยังจัดการได้เหมือนเดิม)

## API
- `POST /v1/login` `{id, pass, hw, hw2, ver}` → `{key, token, exp_days, now}`
- `POST /v1/renew` `{id, token, hw, hw2, ver}` · code `revoked` = ผู้ขายปลดเครื่อง/ตั้งรหัสใหม่ (แอปลบคีย์) · `relogin` = token ไม่ตรง (แอปเก็บคีย์เดิมไว้จนหมดอายุ)
- `POST /v1/admin/{list|create|update|delete|events}` (header `Authorization: Bearer <ADMIN_TOKEN>`)
