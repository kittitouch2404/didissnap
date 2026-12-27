// license_admin.dart — จัดการบัญชีลูกค้า (เจ้าของเท่านั้น): สร้างบัญชี · ปลดเครื่อง · ระงับ · รีเซ็ตรหัส · ฟีเจอร์ / วันหมดอายุ
//  คุยกับเซิร์ฟเวอร์ด้วยรหัสแอดมิน (ตั้งเป็น GitHub secret LICENSE_ADMIN_TOKEN) — ไม่มีรหัสนี้ทำอะไรไม่ได้
import 'dart:math' as math;

import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';

import '../data/license.dart';
import '../data/license_server.dart';
import '../i18n.dart';
import '../settings.dart';

final _epoch = DateTime.utc(2020, 1, 1);
String _d(int days) {
  final d = _epoch.add(Duration(days: days));
  return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

String _hwId(String hw) {
  if (hw.length != 12) return '';
  final u = hw.toUpperCase();
  return 'DL-${u.substring(0, 4)}-${u.substring(4, 8)}-${u.substring(8, 12)}';
}

/// รหัสผ่านสุ่ม 10 ตัว (ตัดตัวที่สับสน 0/O/1/l/I)
String _randPass() {
  const c = 'abcdefghjkmnpqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  final r = math.Random.secure();
  return List.generate(10, (_) => c[r.nextInt(c.length)]).join();
}

Future<void> showLicenseAdmin(BuildContext context, AppSettings s) async {
  var token = s.licAdmin;
  if (token.isEmpty) {
    final t = TextEditingController();
    var remember = false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: const Text('รหัสแอดมิน'),
          content: SizedBox(
            width: 420,
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('ใส่รหัสเดียวกับ GitHub secret LICENSE_ADMIN_TOKEN', style: TextStyle(color: Colors.white70)),
              const SizedBox(height: 8),
              TextField(controller: t, obscureText: true, autofocus: true),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: remember,
                onChanged: (v) => set(() => remember = v == true),
                title: const Text('จำไว้ในเครื่องนี้ (ใช้เฉพาะคอมของเจ้าของ)'),
              ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('ยกเลิก')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('ตกลง')),
          ],
        ),
      ),
    );
    if (ok != true || t.text.trim().length < 16) return;
    token = t.text.trim();
    if (remember) s.licAdmin = token;
  }
  if (!context.mounted) return;
  await showDialog<void>(context: context, builder: (_) => _Admin(s: s, token: token));
}

class _Admin extends StatefulWidget {
  const _Admin({required this.s, required this.token});
  final AppSettings s;
  final String token;
  @override
  State<_Admin> createState() => _AdminState();
}

class _AdminState extends State<_Admin> {
  List<Map<String, dynamic>> _acc = [];
  int _today = 0;
  bool _busy = true;
  String _msg = '';
  String _q = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<LicRes> _cmd(String cmd, [Map<String, dynamic> b = const {}]) => LicenseServer.admin(widget.token, cmd, b);

  Future<void> _load() async {
    setState(() => _busy = true);
    final r = await _cmd('list');
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (r.ok) {
        _acc = [for (final a in (r.data['accounts'] as List? ?? [])) Map<String, dynamic>.from(a as Map)];
        _today = (r.data['today'] as num?)?.toInt() ?? 0;
        _msg = '';
      } else {
        _msg = r.msg;
        if (r.code == 'admin') widget.s.licAdmin = '';
      }
    });
  }

  Future<void> _do(String cmd, Map<String, dynamic> b, String done) async {
    final r = await _cmd(cmd, b);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(r.ok ? done : r.msg)));
    if (r.ok) _load();
  }

  Future<bool> _confirm(String title, String body) async =>
      await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(title),
          content: Text(body),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('ยกเลิก')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('ตกลง')),
          ],
        ),
      ) ==
      true;

  Future<void> _showPass(String id, String pass) => showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('ส่งให้ลูกค้า'),
          content: SelectableText('ID: $id\nรหัสผ่าน: $pass', style: const TextStyle(fontSize: 18, fontFamily: 'RobotoMono')),
          actions: [
            TextButton(
              onPressed: () => Clipboard.setData(ClipboardData(text: 'ID: $id\nรหัสผ่าน: $pass')),
              child: const Text('คัดลอก'),
            ),
            FilledButton(onPressed: () => Navigator.pop(c), child: const Text('ปิด')),
          ],
        ),
      );

  /// สร้างบัญชี / แก้ฟีเจอร์ + วันหมดอายุ + โน้ต
  Future<void> _edit([Map<String, dynamic>? a]) async {
    final id = TextEditingController(text: a?['id'] as String? ?? '');
    final pass = TextEditingController(text: a == null ? _randPass() : '');
    final note = TextEditingController(text: a?['note'] as String? ?? '');
    final exp0 = (a?['exp_days'] as num?)?.toInt() ?? 0;
    var forever = exp0 == 0;
    final days = TextEditingController(text: exp0 == 0 ? '365' : '${math.max(1, exp0 - _today)}');
    var feat = (a?['feat'] as num?)?.toInt() ?? 0x7f;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: Text(a == null ? 'สร้างบัญชีลูกค้า' : 'แก้บัญชี ${a['id']}'),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (a == null) ...[
                  TextField(controller: id, decoration: const InputDecoration(labelText: 'ID (a-z 0-9 . _ - @ · 3 ตัวขึ้นไป)')),
                  Row(children: [
                    Expanded(child: TextField(controller: pass, decoration: const InputDecoration(labelText: 'รหัสผ่าน (≥ 8 ตัว)'))),
                    IconButton(tooltip: tr('สุ่มใหม่'), icon: const Icon(Icons.casino_outlined), onPressed: () => set(() => pass.text = _randPass())),
                  ]),
                ],
                TextField(controller: note, decoration: const InputDecoration(labelText: 'โน้ต (ชื่อลูกค้า / ร้าน / เบอร์)')),
                const SizedBox(height: 12),
                Row(children: [
                  const Text('อายุบัญชี:  '),
                  ChoiceChip(label: const Text('ตลอดไป'), selected: forever, onSelected: (_) => set(() => forever = true)),
                  const SizedBox(width: 8),
                  ChoiceChip(label: const Text('อีก'), selected: !forever, onSelected: (_) => set(() => forever = false)),
                  const SizedBox(width: 8),
                  if (!forever)
                    SizedBox(width: 90, child: TextField(controller: days, keyboardType: TextInputType.number, decoration: const InputDecoration(suffixText: 'วัน'))),
                ]),
                const SizedBox(height: 10),
                const Text('ฟีเจอร์ที่เปิด', style: TextStyle(color: Colors.white54)),
                for (final f in kLicenseFeatures)
                  CheckboxListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    value: feat & (1 << f.$1) != 0,
                    title: Text(f.$3, style: const TextStyle(fontSize: 14)),
                    onChanged: (v) => set(() => feat = v == true ? feat | (1 << f.$1) : feat & ~(1 << f.$1)),
                  ),
              ]),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('ยกเลิก')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(a == null ? 'สร้าง' : 'บันทึก')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    final exp = forever ? 0 : _today + math.max(1, int.tryParse(days.text.trim()) ?? 0);
    if (a == null) {
      final r = await _cmd('create', {'id': id.text.trim(), 'pass': pass.text, 'feat': feat | 1, 'exp_days': exp, 'note': note.text});
      if (!mounted) return;
      if (!r.ok) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(r.msg)));
        return;
      }
      await _showPass(id.text.trim().toLowerCase(), pass.text);
      _load();
    } else {
      await _do('update', {'id': a['id'], 'feat': feat | 1, 'exp_days': exp, 'note': note.text}, 'บันทึกแล้ว');
    }
  }

  Future<void> _events(String id) async {
    final r = await _cmd('events', {'id': id});
    if (!mounted) return;
    final ev = [for (final e in (r.data['events'] as List? ?? [])) Map<String, dynamic>.from(e as Map)];
    const names = {
      'login': 'ล็อกอิน', 'renew': 'ต่ออายุ', 'bind': 'ผูกเครื่อง', 'other_pc': 'เครื่องอื่นพยายามใช้', 'bad_pass': 'รหัสผิด',
      'created': 'สร้างบัญชี', 'update': 'แก้ไข', 'unbind': 'ปลดเครื่อง', 'deleted': 'ลบ',
    };
    await showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('ประวัติ $id'),
        content: SizedBox(
          width: 560,
          height: 420,
          child: ListView(children: [
            for (final e in ev)
              Text(
                '${DateTime.fromMillisecondsSinceEpoch((e['ts'] as num).toInt()).toString().substring(0, 19)}  '
                '${names[e['act']] ?? e['act']}  ${_hwId('${e['hw']}')}  ${e['ip']}',
                style: TextStyle(fontSize: 13, fontFamily: 'RobotoMono', color: e['act'] == 'other_pc' || e['act'] == 'bad_pass' ? const Color(0xFFFF8A65) : null),
              ),
            if (ev.isEmpty) const Text('ยังไม่มี'),
          ]),
        ),
        actions: [FilledButton(onPressed: () => Navigator.pop(c), child: const Text('ปิด'))],
      ),
    );
  }

  Future<void> _menu(Map<String, dynamic> a, String v) async {
    final id = a['id'] as String;
    switch (v) {
      case 'edit':
        return _edit(a);
      case 'unbind':
        if (await _confirm('ปลดเครื่อง $id?', 'ลูกค้าล็อกอินเครื่องใหม่ได้ · เครื่องเก่าจะใช้ไม่ได้เมื่อเช็กสิทธิ์ครั้งถัดไป (ต่อเน็ตอยู่ = ภายใน ~5 วัน · ไม่ต่อเน็ตเลย = ไม่เกิน 30 วัน)')) {
          await _do('update', {'id': id, 'unbind': true}, 'ปลดเครื่องแล้ว');
        }
      case 'disable':
        final dis = (a['disabled'] as num?) == 1;
        await _do('update', {'id': id, 'disabled': !dis}, dis ? 'เปิดบัญชีแล้ว' : 'ระงับบัญชีแล้ว (มีผลเมื่อเครื่องนั้นต่ออายุครั้งถัดไป)');
      case 'pass':
        final p = _randPass();
        if (await _confirm('ตั้งรหัสผ่านใหม่ให้ $id?', 'รหัสใหม่: $p\nเครื่องที่ล็อกอินอยู่ต้องล็อกอินใหม่ตอนต่ออายุ')) {
          final r = await _cmd('update', {'id': id, 'pass': p, 'unlock': true});
          if (!mounted) return;
          if (r.ok) {
            await _showPass(id, p);
          } else {
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(r.msg)));
          }
        }
      case 'events':
        return _events(id);
      case 'delete':
        if (await _confirm('ลบบัญชี $id?', 'ลบถาวร · เครื่องนั้นใช้ต่อได้จนคีย์หมดอายุ (≤ 30 วัน)')) {
          await _do('delete', {'id': id}, 'ลบแล้ว');
        }
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = _acc.where((a) => _q.isEmpty || '${a['id']} ${a['note']}'.toLowerCase().contains(_q)).toList();
    return AlertDialog(
      backgroundColor: const Color(0xFF141414),
      title: Row(children: [
        const Text('บัญชีลูกค้า', style: TextStyle(fontWeight: FontWeight.w800)),
        const SizedBox(width: 12),
        Text('${_acc.length} บัญชี', style: const TextStyle(fontSize: 14, color: Colors.white54)),
        const Spacer(),
        SizedBox(
          width: 200,
          child: TextField(decoration: const InputDecoration(isDense: true, hintText: 'ค้นหา', prefixIcon: Icon(Icons.search, size: 18)), onChanged: (v) => setState(() => _q = v.toLowerCase())),
        ),
        IconButton(tooltip: tr('โหลดใหม่'), onPressed: _load, icon: const Icon(Icons.refresh)),
        FilledButton.icon(onPressed: () => _edit(), icon: const Icon(Icons.person_add_alt), label: const Text('สร้างบัญชี')),
      ]),
      content: SizedBox(
        width: 900,
        height: 520,
        child: _busy
            ? const Center(child: CircularProgressIndicator())
            : _msg.isNotEmpty
                ? Center(child: Text(_msg, style: const TextStyle(color: Color(0xFFFF4A55), fontSize: 16)))
                : ListView.separated(
                    itemCount: list.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (_, i) {
                      final a = list[i];
                      final exp = (a['exp_days'] as num?)?.toInt() ?? 0;
                      final dis = (a['disabled'] as num?) == 1;
                      final hw = _hwId('${a['hw']}');
                      final seen = (a['last_seen'] as num?)?.toInt() ?? 0;
                      Widget chip(String t, Color c) => Container(
                            margin: const EdgeInsets.only(right: 6),
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(color: c.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(6)),
                            child: Text(t, style: TextStyle(fontSize: 12, color: c)),
                          );
                      return ListTile(
                        title: Row(children: [
                          Text('${a['id']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                          const SizedBox(width: 10),
                          if (dis) chip('ระงับ', const Color(0xFFFF4A55)),
                          if (exp > 0 && exp < _today) chip('หมดอายุ', const Color(0xFFFF4A55)),
                          chip(hw.isEmpty ? 'ยังไม่ผูกเครื่อง' : hw, hw.isEmpty ? Colors.white54 : const Color(0xFF3DDC84)),
                          chip(exp == 0 ? 'ตลอดไป' : 'ถึง ${_d(exp)}', Colors.white70),
                        ]),
                        subtitle: Text(
                          '${a['note'] ?? ''}${seen > 0 ? '  ·  ใช้ล่าสุด ${DateTime.fromMillisecondsSinceEpoch(seen).toString().substring(0, 16)} (${a['last_ver']})' : ''}',
                          style: const TextStyle(fontSize: 12, color: Colors.white54),
                        ),
                        trailing: PopupMenuButton<String>(
                          onSelected: (v) => _menu(a, v),
                          itemBuilder: (_) => [
                            const PopupMenuItem(value: 'edit', child: Text('แก้ฟีเจอร์ / อายุ / โน้ต')),
                            if (hw.isNotEmpty) const PopupMenuItem(value: 'unbind', child: Text('ปลดเครื่อง (ให้ย้ายเครื่อง)')),
                            PopupMenuItem(value: 'disable', child: Text(dis ? 'เปิดบัญชี' : 'ระงับบัญชี')),
                            const PopupMenuItem(value: 'pass', child: Text('ตั้งรหัสผ่านใหม่')),
                            const PopupMenuItem(value: 'events', child: Text('ประวัติการใช้')),
                            const PopupMenuItem(value: 'delete', child: Text('ลบบัญชี', style: TextStyle(color: Color(0xFFFF4A55)))),
                          ],
                        ),
                      );
                    },
                  ),
      ),
      actions: [
        if (widget.s.licAdmin.isNotEmpty)
          TextButton(
            onPressed: () {
              widget.s.licAdmin = '';
              Navigator.pop(context);
            },
            child: const Text('ลืมรหัสแอดมินในเครื่องนี้'),
          ),
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('ปิด')),
      ],
    );
  }
}
