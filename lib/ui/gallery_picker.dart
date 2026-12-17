import 'dart:typed_data';

import 'package:flutter/material.dart' hide Text;

import '../data/app_log.dart';
import '../data/native.dart';
import '../i18n.dart';

/// เลือกรูปในแอปเอง (อ่านรูปในเครื่องด้วยสิทธิ์ "รูปภาพ") — จอรถบางรุ่นตัวเลือกไฟล์ของระบบเปิดไม่ขึ้น
///  คืน path ไฟล์ที่ก๊อปไว้ใน cache ตามลำดับที่แตะเลือก · ว่าง = ยกเลิก
Future<List<String>> pickImagesSmart(BuildContext context) async {
  final r = await galleryHook(true);
  return r ?? await Native.pickFiles(mime: 'image/*');
}

/// ตัวนำทางหลักของแอป (เปิดแกลเลอรีจากที่ไหนก็ได้)
final appNav = GlobalKey<NavigatorState>();

/// เปิดแกลเลอรีในแอป · null = ใช้ไม่ได้ (ไม่ได้สิทธิ์) · [] = ยกเลิก
Future<List<String>?> galleryHook(bool multi) async {
  bool ok = false;
  try {
    ok = await Native.m.invokeMethod<bool>('reqImages') ?? false;
  } catch (_) {}
  final nav = appNav.currentState;
  if (!ok || nav == null) {
    AppLog.i('เลือกรูป: ${ok ? 'ไม่มีหน้าจอ' : 'ไม่ได้สิทธิ์รูปภาพ'} → ใช้ตัวเลือกไฟล์ของระบบ');
    return null;
  }
  final r = await nav.push<List<String>>(MaterialPageRoute(builder: (_) => _Gallery(multi: multi)));
  return r ?? const [];
}

class _Img {
  _Img(this.uri, this.name, this.bucket, this.mime);
  final String uri, name, bucket, mime;
}

class _Gallery extends StatefulWidget {
  const _Gallery({this.multi = true});
  final bool multi;
  @override
  State<_Gallery> createState() => _GalleryState();
}

class _GalleryState extends State<_Gallery> {
  List<_Img>? _all;
  String _bucket = '';
  final _sel = <String>[]; // uri ตามลำดับที่เลือก
  final _thumbs = <String, Future<Uint8List?>>{};
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final l = await Native.m.invokeMethod<List<Object?>>('listImages') ?? const [];
      _all = [
        for (final e in l.whereType<Map<Object?, Object?>>()) _Img('${e['uri']}', '${e['name']}', '${e['bucket']}', '${e['mime']}'),
      ];
    } catch (_) {
      _all = [];
    }
    AppLog.i('แกลเลอรีในแอป: พบรูป ${_all!.length} รูป');
    if (mounted) setState(() {});
  }

  Future<Uint8List?> _thumb(String uri) => _thumbs.putIfAbsent(uri, () async {
        try {
          return await Native.m.invokeMethod<Uint8List>('imgThumb', {'uri': uri});
        } catch (_) {
          return null;
        }
      });

  Future<void> _done() async {
    if (_sel.isEmpty) return;
    setState(() => _busy = true);
    List<String> paths = const [];
    try {
      paths = (await Native.m.invokeMethod<List<Object?>>('copyUris', {'uris': _sel}) ?? const []).map((e) => '$e').toList();
    } catch (_) {}
    AppLog.i('แกลเลอรีในแอป: เลือก ${_sel.length} · ก๊อปได้ ${paths.length}');
    if (mounted) Navigator.pop(context, paths);
  }

  @override
  Widget build(BuildContext context) {
    final all = _all;
    final buckets = <String>{for (final i in all ?? const <_Img>[]) i.bucket}.toList()..sort();
    final list = all == null ? const <_Img>[] : (_bucket.isEmpty ? all : all.where((e) => e.bucket == _bucket).toList());
    return Scaffold(
      backgroundColor: const Color(0xFF0B1226),
      appBar: AppBar(
        backgroundColor: const Color(0xFF121F45),
        foregroundColor: Colors.white,
        title: Text(!widget.multi ? 'แตะรูปที่ต้องการ' : _sel.isEmpty ? 'เลือกรูป (แตะได้หลายรูป)' : '${tr('เลือกแล้ว')} ${_sel.length}'),
        actions: [
          TextButton(
            onPressed: () async {
              final p = widget.multi ? await Native.pickFiles(mime: 'image/*') : [if (await Native.pickFile(mime: 'image/*') case final String f) f];
              if (context.mounted && p.isNotEmpty) Navigator.pop(context, p);
            },
            child: Text('ตัวเลือกไฟล์ของระบบ', style: const TextStyle(color: Color(0xFFB8C4E8))),
          ),
        ],
      ),
      body: all == null
          ? const Center(child: CircularProgressIndicator())
          : Column(children: [
              SizedBox(
                height: 52,
                child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8), children: [
                  for (final b in ['', ...buckets])
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(b.isEmpty ? '${tr('ทั้งหมด')} (${all.length})' : b),
                        selected: _bucket == b,
                        onSelected: (_) => setState(() => _bucket = b),
                      ),
                    ),
                ]),
              ),
              Expanded(
                child: list.isEmpty
                    ? Center(
                        child: Text('ไม่พบรูปในเครื่อง · ถ้าไฟล์อยู่ใน .zip ให้แตกไฟล์ก่อน', style: const TextStyle(color: Color(0xFF8D9BC4), fontSize: 16)),
                      )
                    : GridView.builder(
                        padding: const EdgeInsets.all(10),
                        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 140, mainAxisSpacing: 8, crossAxisSpacing: 8),
                        itemCount: list.length,
                        itemBuilder: (_, i) {
                          final it = list[i];
                          final n = _sel.indexOf(it.uri);
                          return GestureDetector(
                            onTap: () {
                              if (!widget.multi) {
                                // เลือกรูปเดียว: แตะ = เลือกเลย
                                _sel
                                  ..clear()
                                  ..add(it.uri);
                                _done();
                                return;
                              }
                              setState(() => n >= 0 ? _sel.remove(it.uri) : _sel.add(it.uri));
                            },
                            child: Stack(fit: StackFit.expand, children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: ColoredBox(
                                  color: const Color(0xFF1A2752),
                                  child: FutureBuilder<Uint8List?>(
                                    future: _thumb(it.uri),
                                    builder: (_, s) => s.data == null
                                        ? const SizedBox()
                                        : Image.memory(s.data!, fit: BoxFit.cover, gaplessPlayback: true, filterQuality: FilterQuality.none),
                                  ),
                                ),
                              ),
                              if (it.mime == 'image/gif')
                                Positioned(
                                  left: 4,
                                  bottom: 4,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                    decoration: BoxDecoration(color: const Color(0xCC000000), borderRadius: BorderRadius.circular(5)),
                                    child: Text('GIF', style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700)),
                                  ),
                                ),
                              if (n >= 0) ...[
                                Container(
                                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(10), border: Border.all(color: const Color(0xFFFF7A2F), width: 3)),
                                ),
                                Positioned(
                                  right: 5,
                                  top: 5,
                                  child: CircleAvatar(
                                    radius: 13,
                                    backgroundColor: const Color(0xFFFF7A2F),
                                    child: Text('${n + 1}', style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700)),
                                  ),
                                ),
                              ],
                            ]),
                          );
                        },
                      ),
              ),
              if (widget.multi)
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
                  child: SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: FilledButton(
                      style: FilledButton.styleFrom(backgroundColor: const Color(0xFFFF7A2F)),
                      onPressed: _sel.isEmpty || _busy ? null : _done,
                      child: Text(_busy ? 'กำลังเพิ่ม...' : '${tr('เพิ่ม')} ${_sel.length} ${tr('รูป')}', style: const TextStyle(fontSize: 18)),
                    ),
                  ),
                ),
              ),
            ]),
    );
  }
}
