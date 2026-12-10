// license_page.dart — หน้า "ยืนยันสิทธิ์ใช้งาน" (Windows) + โหมดเจ้าของสร้างคีย์
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';

import '../data/license.dart';
import '../i18n.dart';
import '../settings.dart';

const _acc = Color(0xFFFF7A00);

/// หน้ายืนยันสิทธิ์: โชว์รหัสเครื่อง + ช่องวางคีย์ · ผ่านแล้วไป [next]
class ActivationPage extends StatefulWidget {
  const ActivationPage({super.key, required this.settings, required this.next});
  final AppSettings settings;
  final Widget Function() next;

  @override
  State<ActivationPage> createState() => _LicensePageState();
}

class _LicensePageState extends State<ActivationPage> {
  final _key = TextEditingController();
  String _msg = '';

  @override
  void initState() {
    super.initState();
    _key.text = widget.settings.licenseKey;
  }

  @override
  void dispose() {
    _key.dispose();
    super.dispose();
  }

  void _check() {
    final r = License.verify(_key.text);
    if (r.valid) {
      widget.settings.licenseKey = _key.text.trim();
      widget.settings.unlocked = true;
      Navigator.of(context).pushReplacement(MaterialPageRoute<void>(builder: (_) => widget.next()));
    } else {
      setState(() => _msg = r.reason);
    }
  }

  @override
  Widget build(BuildContext context) {
    final id = License.displayId();
    return Scaffold(
      backgroundColor: const Color(0xFF070707),
      floatingActionButtonLocation: FloatingActionButtonLocation.endTop,
      floatingActionButton: Row(mainAxisSize: MainAxisSize.min, children: [
        if (License.isOwnerMachine)
          TextButton.icon(
            onPressed: () => showKeygen(context),
            icon: const Icon(Icons.vpn_key, color: _acc),
            label: Text('โหมดเจ้าของ: สร้างคีย์', style: const TextStyle(color: _acc, fontSize: 16)),
          ),
        TextButton(
          onPressed: () {
            widget.settings.langEn = !widget.settings.langEn;
            langEn.value = widget.settings.langEn;
            setState(() {});
          },
          child: Text(langEn.value ? 'ภาษาไทย' : 'English', style: const TextStyle(fontSize: 18)),
        ),
      ]),
      body: Center(
        child: SizedBox(
          width: 560,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Icon(Icons.verified_user_outlined, size: 56, color: _acc),
            const SizedBox(height: 12),
            const Text('ยืนยันสิทธิ์ใช้งาน', style: TextStyle(fontSize: 38, fontWeight: FontWeight.w900, letterSpacing: 1)),
            const Text('โปรแกรมนี้ผูกกับเครื่องนี้ · ส่งรหัสเครื่องให้ผู้ขายเพื่อรับคีย์', style: TextStyle(fontSize: 17, color: Colors.white70)),
            const SizedBox(height: 22),
            const Text('รหัสเครื่องของคุณ', style: TextStyle(fontSize: 14, color: Colors.white54)),
            const SizedBox(height: 6),
            Row(children: [
              Expanded(
                child: SelectableText(id,
                    style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800, letterSpacing: 2, fontFeatures: [FontFeature.tabularFigures()])),
              ),
              IconButton(
                tooltip: tr('คัดลอก'),
                icon: const Icon(Icons.copy, color: Colors.white70),
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: id));
                  setState(() => _msg = tr('คัดลอกรหัสเครื่องแล้ว'));
                },
              ),
            ]),
            const SizedBox(height: 20),
            const Text('วางคีย์ที่ได้รับ', style: TextStyle(fontSize: 14, color: Colors.white54)),
            const SizedBox(height: 6),
            TextField(
              controller: _key,
              maxLines: 3,
              style: const TextStyle(fontSize: 15, fontFamily: 'RobotoMono'),
              decoration: InputDecoration(
                filled: true,
                fillColor: const Color(0xFF141414),
                hintText: 'วางคีย์ที่นี่…',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
              ),
            ),
            const SizedBox(height: 8),
            Row(children: [
              TextButton.icon(
                onPressed: () async {
                  final d = await Clipboard.getData('text/plain');
                  if (d?.text != null) setState(() => _key.text = d!.text!.trim());
                },
                icon: const Icon(Icons.content_paste, color: Colors.white70),
                label: Text('วางจากคลิปบอร์ด', style: const TextStyle(color: Colors.white70)),
              ),
              const Spacer(),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: _acc, padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16)),
                onPressed: _check,
                child: const Text('เปิดใช้งาน', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Colors.black)),
              ),
            ]),
            const SizedBox(height: 10),
            if (_msg.isNotEmpty) Text(_msg, style: const TextStyle(fontSize: 16, color: Color(0xFFFF4A55))),
          ]),
        ),
      ),
    );
  }
}

/// หน้าต่างสร้างคีย์ (โหมดเจ้าของ) — ต้องมีไฟล์ didissnap_master.key ข้างโปรแกรม
Future<void> showKeygen(BuildContext context) async {
  await showDialog<void>(context: context, builder: (_) => const _Keygen());
}

class _Keygen extends StatefulWidget {
  const _Keygen();
  @override
  State<_Keygen> createState() => _KeygenState();
}

class _KeygenState extends State<_Keygen> {
  final _mid = TextEditingController();
  final _days = TextEditingController();
  bool _forever = true;
  final Set<String> _feat = {for (final f in kLicenseFeatures) f.$2}; // ติ๊กครบไว้ก่อน
  String _out = '';
  String _msg = '';

  @override
  void dispose() {
    _mid.dispose();
    _days.dispose();
    super.dispose();
  }

  int get _mask {
    var m = 1;
    for (final f in kLicenseFeatures) {
      if (_feat.contains(f.$2)) m |= 1 << f.$1;
    }
    return m;
  }

  void _make() {
    final mid = _mid.text;
    int exp = 0;
    if (!_forever) {
      final days = int.tryParse(_days.text.trim()) ?? 0;
      if (days <= 0) {
        setState(() {
          _msg = 'ใส่จำนวนวันให้ถูกต้อง';
          _out = '';
        });
        return;
      }
      exp = DateTime.now().toUtc().add(Duration(days: days)).difference(DateTime.utc(2020, 1, 1)).inDays;
    }
    final (key, err) = License.issue(mid, exp, _mask);
    setState(() {
      _out = key;
      _msg = err;
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: const Color(0xFF141414),
      title: const Text('สร้างคีย์ (โหมดเจ้าของ)', style: TextStyle(fontWeight: FontWeight.w800)),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('รหัสเครื่องของลูกค้า', style: TextStyle(color: Colors.white54)),
            TextField(controller: _mid, style: const TextStyle(fontFamily: 'RobotoMono'), decoration: const InputDecoration(hintText: 'DL-ABCD-EF12-3456')),
            const SizedBox(height: 14),
            Row(children: [
              const Text('อายุคีย์:  '),
              ChoiceChip(label: const Text('ตลอดไป'), selected: _forever, onSelected: (_) => setState(() => _forever = true)),
              const SizedBox(width: 8),
              ChoiceChip(label: const Text('หมดอายุใน'), selected: !_forever, onSelected: (_) => setState(() => _forever = false)),
              const SizedBox(width: 8),
              if (!_forever)
                SizedBox(
                  width: 90,
                  child: TextField(controller: _days, keyboardType: TextInputType.number, decoration: const InputDecoration(suffixText: 'วัน')),
                ),
            ]),
            const SizedBox(height: 14),
            const Text('ฟีเจอร์ที่เปิด', style: TextStyle(color: Colors.white54)),
            for (final f in kLicenseFeatures)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                value: _feat.contains(f.$2),
                title: Text(f.$3, style: const TextStyle(fontSize: 14)),
                onChanged: (v) => setState(() => v == true ? _feat.add(f.$2) : _feat.remove(f.$2)),
              ),
            const SizedBox(height: 10),
            FilledButton(onPressed: _make, child: const Text('สร้างคีย์')),
            if (_msg.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_msg, style: const TextStyle(color: Color(0xFFFF4A55)))),
            if (_out.isNotEmpty) ...[
              const SizedBox(height: 12),
              const Text('คีย์ (ส่งให้ลูกค้า)', style: TextStyle(color: Colors.white54)),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: const Color(0xFF0C0C0C), borderRadius: BorderRadius.circular(8)),
                child: SelectableText(_out, style: const TextStyle(fontSize: 13, fontFamily: 'RobotoMono')),
              ),
              const SizedBox(height: 6),
              TextButton.icon(
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: _out));
                  setState(() => _msg = 'คัดลอกคีย์แล้ว');
                },
                icon: const Icon(Icons.copy),
                label: const Text('คัดลอกคีย์'),
              ),
            ],
          ]),
        ),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('ปิด'))],
    );
  }
}

/// หน้าต่างดูสถานะสิทธิ์ใช้งาน (เรียกจากเมนูตั้งค่า บน Windows)
Future<void> showLicenseManage(BuildContext context, AppSettings settings) async {
  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
      final r = License.verify(settings.licenseKey);
      final key = TextEditingController(text: settings.licenseKey);
      String exp = r.expDays == 0 ? 'ใช้ได้ตลอดไป' : (r.expiry == null ? '-' : 'ถึง ${r.expiry!.toLocal().toString().split(' ').first}');
      return AlertDialog(
        backgroundColor: const Color(0xFF141414),
        title: const Text('สิทธิ์ใช้งาน', style: TextStyle(fontWeight: FontWeight.w800)),
        content: SizedBox(
          width: 520,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(r.valid ? Icons.check_circle : Icons.error, color: r.valid ? const Color(0xFF3DDC84) : const Color(0xFFFF4A55)),
              const SizedBox(width: 8),
              Text(r.valid ? 'เปิดใช้งานแล้ว · $exp' : r.reason, style: const TextStyle(fontSize: 16)),
            ]),
            const SizedBox(height: 12),
            const Text('รหัสเครื่อง', style: TextStyle(color: Colors.white54)),
            Row(children: [
              Expanded(child: SelectableText(License.displayId(), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: 1))),
              IconButton(icon: const Icon(Icons.copy, size: 18), onPressed: () => Clipboard.setData(ClipboardData(text: License.displayId()))),
            ]),
            if (r.valid) ...[
              const SizedBox(height: 8),
              const Text('ฟีเจอร์ที่เปิด', style: TextStyle(color: Colors.white54)),
              for (final f in kLicenseFeatures)
                Row(children: [
                  Icon(r.feat & (1 << f.$1) != 0 ? Icons.check : Icons.remove, size: 16, color: r.feat & (1 << f.$1) != 0 ? const Color(0xFF3DDC84) : Colors.white38),
                  const SizedBox(width: 6),
                  Expanded(child: Text(f.$3, style: const TextStyle(fontSize: 13))),
                ]),
            ],
            const SizedBox(height: 12),
            const Text('เปลี่ยน / ใส่คีย์ใหม่', style: TextStyle(color: Colors.white54)),
            TextField(controller: key, maxLines: 2, style: const TextStyle(fontSize: 13, fontFamily: 'RobotoMono')),
            const SizedBox(height: 6),
            Row(children: [
              if (License.isOwnerMachine)
                TextButton.icon(onPressed: () => showKeygen(ctx), icon: const Icon(Icons.vpn_key), label: const Text('สร้างคีย์')),
              const Spacer(),
              FilledButton(
                onPressed: () {
                  final v = License.verify(key.text);
                  if (v.valid) {
                    settings.licenseKey = key.text.trim();
                    set(() {});
                  } else {
                    ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text(v.reason)));
                  }
                },
                child: const Text('บันทึกคีย์'),
              ),
            ]),
          ]),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('ปิด'))],
      );
    }),
  );
}
