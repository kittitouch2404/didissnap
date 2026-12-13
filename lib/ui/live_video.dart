// ======================================================================
//  หน้าพิท (Windows): ช่องดูไลฟ์สดจากสนาม — วางลิงก์ YouTube (หรือเว็บอื่น) แล้วดูในแอป
//  ใช้ WebView2 ของ Edge (มีมากับ Windows 10/11) · พับเก็บได้
//
//  หมายเหตุ YouTube: เปิดหน้า watch ตรง ๆ (ไม่ใช้ /embed) เพราะ embed ในแอปที่ไม่มีเว็บต้นทาง
//  มักขึ้น Error 153 → ฉีด CSS ให้เหลือแต่ตัววิดีโอเต็มช่อง
// ======================================================================
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart' hide Text;
import 'package:webview_windows/webview_windows.dart';

import '../i18n.dart';
import '../settings.dart';
import 'ui_theme.dart';

/// แปลงลิงก์ที่วางมา → ลิงก์ที่จะเปิด (YouTube: หน้า watch ของคลิปนั้น)
String liveUrlOf(String raw) {
  var s = raw.trim();
  if (s.isEmpty) return '';
  if (!s.contains('://')) s = 'https://$s';
  final u = Uri.tryParse(s);
  if (u == null) return s;
  final h = u.host.toLowerCase();
  String? id;
  if (h.endsWith('youtu.be')) {
    id = u.pathSegments.isNotEmpty ? u.pathSegments.first : null;
  } else if (h.contains('youtube.com')) {
    id = u.queryParameters['v'];
    final seg = u.pathSegments;
    if (id == null && seg.length >= 2 && const ['live', 'embed', 'shorts'].contains(seg[0])) id = seg[1];
  }
  if (id == null || id.isEmpty) return s;
  return 'https://m.youtube.com/watch?v=$id';
}

// YouTube แบบมือถือ: ตัวเล่นอยู่บนสุด กว้างเต็มจอ 16:9 (พอดีช่อง) → ซ่อนแถบบน + ล็อกไม่ให้เลื่อน
// (รุ่นก่อนบังคับตัวเล่นของหน้าเดสก์ท็อปให้เต็มจอ → ขึ้นจอดำ)
const _ytCss = '''
(function(){
  if (!location.host.includes('youtube.com')) return;
  var id='didi-live-css'; if (document.getElementById(id)) return;
  var s=document.createElement('style'); s.id=id;
  s.textContent='html,body{overflow:hidden!important;background:#000!important}'
   +'ytm-mobile-topbar-renderer,#header-bar,header.mobile-topbar-header{display:none!important}'
   +'#player-container-id,.player-container{position:fixed!important;top:0!important;left:0!important;width:100vw!important;height:100vh!important;z-index:9999!important;background:#000!important}'
   +'#player-container-id #player,#player-container-id .html5-video-player,#player-container-id .html5-video-container{width:100vw!important;height:100vh!important;padding:0!important}'
   +'#player-container-id video{width:100vw!important;height:100vh!important;left:0!important;top:0!important;object-fit:contain!important}';
  document.documentElement.appendChild(s);
  window.scrollTo(0,0);
  window.dispatchEvent(new Event('resize'));
})();
''';

// ใส่ตั้งแต่หน้าเว็บเริ่มโหลด:
//  1) บอกเว็บว่า "หน้านี้มองเห็นอยู่เสมอ" — WebView ในแอปบางทีรายงานว่าซ่อน → YouTube หยุดวิดีโอเอง (อาการหยุด ๆ เล่น ๆ)
//  2) ถ้าวิดีโอหยุดเองโดยที่ไม่ได้กด → เล่นต่อ
//  3) ลดความละเอียดลง (ช่องเล็ก · เน็ตในสนามช้า) ลดการโหลดค้าง
const _ytBoot = '''
(function(){
  try {
    Object.defineProperty(document,'hidden',{configurable:true,get:function(){return false;}});
    Object.defineProperty(document,'visibilityState',{configurable:true,get:function(){return 'visible';}});
    Object.defineProperty(document,'webkitHidden',{configurable:true,get:function(){return false;}});
    document.hasFocus=function(){return true;};
    var stop=function(e){e.stopImmediatePropagation();};
    document.addEventListener('visibilitychange',stop,true);
    window.addEventListener('blur',stop,true);
    window.addEventListener('pagehide',stop,true);
  } catch(e) {}
  var userAt=0;
  ['pointerdown','keydown','touchstart'].forEach(function(n){window.addEventListener(n,function(){userAt=Date.now();},true);});
  setInterval(function(){
    if (!location.host.includes('youtube.com')) return;
    var v=document.querySelector('video');
    if (v && v.paused && !v.ended && v.readyState>=2 && Date.now()-userAt>4000) { v.play().catch(function(){ v.muted=true; v.play().catch(function(){}); }); }
    var p=document.getElementById('movie_player');
    if (p && p.setPlaybackQualityRange && !window.__didiQ) { try { p.setPlaybackQualityRange('medium','medium'); window.__didiQ=1; } catch(e){} }
  },1500);
})();
''';

// ให้ YouTube ส่งหน้าแบบมือถือ (ตัวเล่นบนสุด)
const _mobileUA = 'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36';

class LiveVideoPanel extends StatefulWidget {
  const LiveVideoPanel({super.key, required this.settings});
  final AppSettings settings;

  @override
  State<LiveVideoPanel> createState() => _LiveVideoPanelState();
}

class _LiveVideoPanelState extends State<LiveVideoPanel> {
  final _wv = WebviewController();
  final _link = TextEditingController();
  StreamSubscription? _sub;
  bool _ready = false;
  String _err = '';

  AppSettings get s => widget.settings;

  @override
  void initState() {
    super.initState();
    _link.text = s.pitLive;
    if (s.pitLiveOpen && s.pitLive.isNotEmpty) _init();
  }

  Future<void> _init() async {
    if (_ready || !Platform.isWindows) return;
    try {
      if (await WebviewController.getWebViewVersion() == null) {
        setState(() => _err = tr('เครื่องนี้ไม่มี WebView2 Runtime — ติดตั้งจาก Microsoft (ฟรี) แล้วเปิดแอปใหม่'));
        return;
      }
      await _wv.initialize();
      await _wv.setBackgroundColor(Colors.black);
      await _wv.setPopupWindowPolicy(WebviewPopupWindowPolicy.deny);
      await _wv.setUserAgent(_mobileUA);
      await _wv.addScriptToExecuteOnDocumentCreated(_ytBoot);
      _sub = _wv.loadingState.listen((st) {
        if (st == LoadingState.navigationCompleted) {
          _wv.executeScript(_ytCss);
          // YouTube โหลดตัวเล่นทีหลัง → ฉีดซ้ำอีกรอบ
          Future.delayed(const Duration(seconds: 2), () => _ready ? _wv.executeScript(_ytCss) : null);
        }
      });
      if (!mounted) return;
      setState(() => _ready = true);
      final u = liveUrlOf(s.pitLive);
      if (u.isNotEmpty) await _wv.loadUrl(u);
    } catch (e) {
      if (mounted) setState(() => _err = '${tr('เปิดช่องดูไลฟ์ไม่ได้')}: $e');
    }
  }

  Future<void> _go() async {
    s.pitLive = _link.text;
    final u = liveUrlOf(s.pitLive);
    if (u.isEmpty) return;
    if (!_ready) {
      await _init();
    } else {
      await _wv.loadUrl(u);
    }
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _sub?.cancel();
    if (_ready) _wv.dispose();
    _link.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final open = s.pitLiveOpen;
    if (!open) {
      // พับ: แถบแคบ ๆ กดเพื่อเปิด
      return InkWell(
        onTap: () {
          s.pitLiveOpen = true;
          setState(() {});
          if (s.pitLive.isNotEmpty) _init();
        },
        child: Container(
          width: 30,
          decoration: BoxDecoration(color: Ui.panel, border: Border.all(color: Ui.border)),
          child: Column(children: [
            const SizedBox(height: 6),
            Icon(Icons.live_tv, size: 18, color: Ui.accent),
            const SizedBox(height: 6),
            Expanded(
              child: RotatedBox(
                quarterTurns: 1,
                child: Center(child: Text(tr('ไลฟ์สนาม'), style: TextStyle(fontSize: 12, color: Ui.text2, fontWeight: FontWeight.w700))),
              ),
            ),
          ]),
        ),
      );
    }
    return Container(
      decoration: BoxDecoration(color: Ui.panel, border: Border.all(color: Ui.border)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const SizedBox(width: 6),
          Icon(Icons.live_tv, size: 16, color: Ui.accent),
          const SizedBox(width: 6),
          Expanded(
            child: TextField(
              controller: _link,
              style: const TextStyle(fontSize: 12.5),
              decoration: InputDecoration(isDense: true, border: InputBorder.none, hintText: tr('วางลิงก์ไลฟ์ YouTube แล้วกด Enter')),
              onSubmitted: (_) => _go(),
            ),
          ),
          IconButton(tooltip: tr('เปิด / โหลดใหม่'), visualDensity: VisualDensity.compact, icon: const Icon(Icons.refresh, size: 18), onPressed: _go),
          IconButton(
            tooltip: tr('เปิดในเบราว์เซอร์'),
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.open_in_new, size: 17),
            onPressed: () {
              final u = liveUrlOf(_link.text).replaceFirst('://m.youtube.com', '://www.youtube.com');
              if (u.isNotEmpty && Platform.isWindows) Process.run('rundll32', ['url.dll,FileProtocolHandler', u]);
            },
          ),
          IconButton(
            tooltip: tr('พับเก็บ'),
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.chevron_right, size: 20),
            onPressed: () => setState(() => s.pitLiveOpen = false),
          ),
        ]),
        Expanded(
          child: Container(
            color: Colors.black,
            child: _err.isNotEmpty
                ? Center(child: Padding(padding: const EdgeInsets.all(12), child: Text(_err, textAlign: TextAlign.center, style: TextStyle(color: Ui.text2))))
                : !_ready
                    ? Center(child: Text(tr('วางลิงก์ไลฟ์จากสนามด้านบน'), style: TextStyle(color: Ui.text3)))
                    : RepaintBoundary(child: Webview(_wv)),
          ),
        ),
      ]),
    );
  }
}
