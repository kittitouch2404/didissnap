import 'dart:io';

import 'package:flutter/gestures.dart' show kSecondaryMouseButton;

import 'package:flutter/material.dart' hide Text;
import '../i18n.dart';

import '../data/log_run.dart';
import '../data/services.dart';
import 'ui_theme.dart';

/// รายการไฟล์ log แบ่งโฟลเดอร์ตามทะเบียน/ชื่อรถ (แบบหน้า Timeplot) · ไม่ระบุรถ · ไฟล์นำเข้า
class LogGroups extends StatefulWidget {
  const LogGroups({super.key, required this.files, required this.item, this.selected, this.onFileChanged});
  final List<File> files;

  /// เปลี่ยนชื่อ/ย้ายไฟล์ (คลิกขวา) แล้ว — หน้าที่ใช้ควรสแกนรายการใหม่
  final void Function(File old, File nw)? onFileChanged;

  /// วาดแต่ละไฟล์ (ชื่อที่ตัดทะเบียนออกแล้วส่งมาให้)
  final Widget Function(File f, String shortName) item;

  /// ไฟล์ที่เลือกอยู่ (กลุ่มที่มีไฟล์เหล่านี้จะกางไว้)
  final bool Function(File f)? selected;

  @override
  State<LogGroups> createState() => _LogGroupsState();
}

class _LogGroupsState extends State<LogGroups> {
  Directory? _root;
  Set<String>? _open; // กลุ่มที่กางอยู่ (เข้าหน้า = หุบหมด ยกเว้นกลุ่มที่มีไฟล์ที่เลือกไว้)

  @override
  void initState() {
    super.initState();
    DataLogger.dir().then((d) {
      if (mounted) setState(() => _root = d);
    });
  }

  @override
  Widget build(BuildContext context) {
    final g = <String, List<File>>{};
    for (final f in widget.files) {
      final car = _root == null ? '' : DataLogger.carOf(f, _root!);
      (g[car] ??= []).add(f);
    }
    int rank(String k) => k == LogRun.importDir ? 2 : (k.isEmpty ? 1 : 0);
    final keys = g.keys.toList()
      ..sort((a, b) {
        final r = rank(a).compareTo(rank(b));
        return r != 0 ? r : a.toLowerCase().compareTo(b.toLowerCase());
      });
    if (_root != null) {
      _open ??= {
        for (final k in keys)
          if (g[k]!.any((f) => widget.selected?.call(f) ?? false)) k,
      };
    }
    final open = _open ?? const <String>{};
    return ListView(padding: const EdgeInsets.symmetric(vertical: 4), children: [
      for (final k in keys) ...[
        InkWell(
          onTap: () => setState(() {
            final o = _open ??= {};
            o.contains(k) ? o.remove(k) : o.add(k);
          }),
          child: SizedBox(
            height: 28,
            child: Row(children: [
              const SizedBox(width: 4),
              Icon(open.contains(k) ? Icons.expand_more : Icons.chevron_right, size: 16, color: Ui.text3),
              const SizedBox(width: 2),
              Icon(k == LogRun.importDir ? Icons.file_open_outlined : (k.isEmpty ? Icons.folder_outlined : Icons.directions_car_outlined), size: 14, color: Ui.accent),
              const SizedBox(width: 6),
              Expanded(
                child: Text(k.isEmpty ? 'ไม่ระบุรถ' : k,
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5)),
              ),
              if (g[k]!.any((f) => widget.selected?.call(f) ?? false))
                Padding(padding: const EdgeInsets.only(right: 6), child: Icon(Icons.circle, size: 7, color: Ui.accent)),
              Text('${g[k]!.length}', style: TextStyle(fontSize: 11, color: Ui.text3)),
              const SizedBox(width: 8),
            ]),
          ),
        ),
        if (open.contains(k))
          for (var i = 0; i < g[k]!.length; i++)
            Row(children: [
              SizedBox(width: 30, height: 30, child: CustomPaint(painter: LogTreeLine(i == g[k]!.length - 1, Ui.border))),
              Expanded(
                child: logFileMenuArea(
                  file: g[k]![i],
                  onChanged: (o, n) => widget.onFileChanged?.call(o, n),
                  child: widget.item(
                  g[k]![i],
                  LogRun.base(g[k]![i].path)
                      .replaceFirst(RegExp(r'^log_'), '')
                      .replaceFirst(RegExp(r'\.csv$', caseSensitive: false), '')
                      .replaceFirst(k.isEmpty || k == LogRun.importDir ? '\u0000' : '${k}_', ''),
                ),
                ),
              ),
            ]),
      ],
    ]);
  }
}

/// แถวไฟล์แบบ tree (ช่องติ๊กเล็ก · ชื่อบรรทัดเดียว · ขนาด/รายละเอียดชิดขวา)
Widget logTreeRow({required String title, String sub = '', required bool checked, Color? color, required VoidCallback onTap}) => InkWell(
      onTap: onTap,
      child: SizedBox(
        height: 30,
        child: Row(children: [
          SizedBox(
            width: 22,
            height: 22,
            child: Checkbox(
              value: checked,
              onChanged: (_) => onTap(),
              activeColor: color,
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Tooltip(
              message: title,
              waitDuration: const Duration(milliseconds: 600),
              child: Text(title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12.5, color: checked ? (color ?? Ui.accent) : Ui.text, fontWeight: checked ? FontWeight.w700 : FontWeight.w400)),
            ),
          ),
          if (sub.isNotEmpty) Padding(padding: const EdgeInsets.only(left: 6), child: Text(sub, style: TextStyle(fontSize: 11, color: Ui.text3))),
          const SizedBox(width: 8),
        ]),
      ),
    );

/// เส้นกิ่ง tree (├ / └)
class LogTreeLine extends CustomPainter {
  LogTreeLine(this.last, this.col);
  final bool last;
  final Color col;

  @override
  void paint(Canvas c, Size s) {
    final p = Paint()
      ..color = col
      ..strokeWidth = 1;
    const x = 13.0;
    c.drawLine(const Offset(x, 0), Offset(x, last ? s.height / 2 : s.height), p);
    c.drawLine(Offset(x, s.height / 2), Offset(s.width - 2, s.height / 2), p);
  }

  @override
  bool shouldRepaint(LogTreeLine o) => o.last != last || o.col != col;
}

// ---------------------------------------------------------------- คลิกขวาที่ไฟล์: เปลี่ยนชื่อ / ย้ายโฟลเดอร์
/// ห่อแถวไฟล์: คลิกขวา (คอม) หรือกดค้าง (จอสัมผัส) = เมนูไฟล์ · คืนไฟล์ใหม่ผ่าน onChanged
Widget logFileMenuArea({required File file, required Widget child, required void Function(File old, File nw) onChanged}) => Builder(
      builder: (context) {
        Future<void> open(Offset pos) async {
          final nw = await logFileMenu(context, file, pos);
          if (nw != null) onChanged(file, nw);
        }

        return Listener(
          onPointerDown: (e) {
            if (e.buttons == kSecondaryMouseButton) open(e.position);
          },
          child: GestureDetector(onLongPressStart: (d) => open(d.globalPosition), child: child),
        );
      },
    );

/// เมนูไฟล์ log: เปลี่ยนชื่อ · ย้ายไปโฟลเดอร์รถอื่น · คืนไฟล์ใหม่ (null = ไม่ได้เปลี่ยน)
Future<File?> logFileMenu(BuildContext context, File f, Offset pos) async {
  final v = await showMenu<String>(
    context: context,
    position: RelativeRect.fromLTRB(pos.dx, pos.dy, pos.dx + 1, pos.dy + 1),
    items: [
      PopupMenuItem(value: 'ren', child: Row(children: [const Icon(Icons.drive_file_rename_outline, size: 18), const SizedBox(width: 10), Text(tr('เปลี่ยนชื่อไฟล์…'))])),
      PopupMenuItem(value: 'mv', child: Row(children: [const Icon(Icons.drive_file_move_outline, size: 18), const SizedBox(width: 10), Text(tr('ย้ายไปโฟลเดอร์อื่น…'))])),
    ],
  );
  if (v == null || !context.mounted) return null;
  try {
    return v == 'ren' ? await _renameLog(context, f) : await _moveLog(context, f);
  } catch (e) {
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${tr('ทำไม่สำเร็จ')}: $e')));
    return null;
  }
}

String _stem(File f) => LogRun.base(f.path).replaceFirst(RegExp(r'\.[^.]+$'), '');
String _ext(File f) => RegExp(r'\.[^.]+$').firstMatch(LogRun.base(f.path))?.group(0) ?? '.csv';

/// ย้าย/เปลี่ยนชื่อ + ไฟล์คู่ (ชื่อเดียวกัน .json / _laps.json) · ข้ามไดรฟ์ = คัดลอกแล้วลบ
Future<File> _moveTo(File f, String dir, String stem) async {
  final sep = Platform.pathSeparator, ext = _ext(f), old = _stem(f), odir = f.parent.path;
  final dst = File('$dir$sep$stem$ext');
  if (await dst.exists()) throw tr('มีไฟล์ชื่อนี้อยู่แล้ว');
  await Directory(dir).create(recursive: true);
  Future<void> mv(File a, File b) async {
    try {
      await a.rename(b.path);
    } on FileSystemException {
      await a.copy(b.path);
      await a.delete();
    }
  }

  await mv(f, dst);
  for (final suf in const ['.json', '_laps.json']) {
    final c = File('$odir$sep$old$suf');
    if (await c.exists()) await mv(c, File('$dir$sep$stem$suf'));
  }
  final i = LogRun.extraFiles.indexWhere((x) => x.path == f.path);
  if (i >= 0) LogRun.extraFiles[i] = dst;
  return dst;
}

Future<File?> _renameLog(BuildContext context, File f) async {
  final c = TextEditingController(text: _stem(f));
  final name = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(tr('เปลี่ยนชื่อไฟล์')),
      content: TextField(
        controller: c,
        autofocus: true,
        decoration: InputDecoration(suffixText: _ext(f), helperText: tr('ห้ามใช้ \\ / : * ? " < > |')),
        onSubmitted: (s) => Navigator.pop(ctx, s),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('ยกเลิก'))),
        FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: Text(tr('ตกลง'))),
      ],
    ),
  );
  final n = name == null ? '' : DataLogger.safe(name);
  if (n.isEmpty || n == _stem(f)) return null;
  return _moveTo(f, f.parent.path, n);
}

Future<File?> _moveLog(BuildContext context, File f) async {
  final root = await DataLogger.dir();
  final cur = DataLogger.carOf(f, root);
  final dirs = root.listSync().whereType<Directory>().map((d) => LogRun.base(d.path)).toList()
    ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  if (!context.mounted) return null;
  final pick = await showDialog<String>(
    context: context,
    builder: (ctx) => SimpleDialog(
      title: Text(tr('ย้ายไปโฟลเดอร์')),
      children: [
        for (final d in ['', ...dirs])
          SimpleDialogOption(
            onPressed: d == cur ? null : () => Navigator.pop(ctx, d.isEmpty ? '\u0000' : d),
            child: Row(children: [
              Icon(d.isEmpty ? Icons.folder_outlined : (d == LogRun.importDir ? Icons.file_open_outlined : Icons.directions_car_outlined), size: 18,
                  color: d == cur ? Ui.text3 : Ui.accent),
              const SizedBox(width: 10),
              Expanded(child: Text(d.isEmpty ? tr('ไม่ระบุรถ') : d, style: TextStyle(color: d == cur ? Ui.text3 : null))),
              if (d == cur) Text(tr('(อยู่ที่นี่)'), style: TextStyle(fontSize: 11, color: Ui.text3)),
            ]),
          ),
        const Divider(),
        SimpleDialogOption(
          onPressed: () => Navigator.pop(ctx, '\u0001new'),
          child: Row(children: [Icon(Icons.create_new_folder_outlined, size: 18, color: Ui.accent), const SizedBox(width: 10), Text(tr('โฟลเดอร์ใหม่…'))]),
        ),
      ],
    ),
  );
  if (pick == null || !context.mounted) return null;
  var to = pick == '\u0000' ? '' : pick;
  if (pick == '\u0001new') {
    final c = TextEditingController();
    final n = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('ชื่อโฟลเดอร์ใหม่ (ทะเบียน / ชื่อรถ)')),
        content: TextField(controller: c, autofocus: true, onSubmitted: (s) => Navigator.pop(ctx, s)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('ยกเลิก'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: Text(tr('ตกลง'))),
        ],
      ),
    );
    to = n == null ? '' : DataLogger.safe(n);
    if (to.isEmpty) return null;
  }
  final sep = Platform.pathSeparator;
  return _moveTo(f, to.isEmpty ? root.path : '${root.path}$sep$to', _stem(f));
}
