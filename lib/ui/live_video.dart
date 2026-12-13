// ======================================================================
//  หน้าพิท (Windows): ช่องดูไลฟ์สดจากสนาม — วางลิงก์ YouTube (หรือเว็บอื่น) แล้วดูในแอป
//  ใช้ WebView2 ของ Edge (มีมากับ Windows 10/11) · พับเก็บได้
//
//  YouTube: ฝังผ่านหน้าเว็บจากเซิร์ฟเวอร์ในเครื่อง (ต้องมีเว็บต้นทาง ไม่งั้น Error 153)
// ======================================================================
import 'dart:io';

import 'package:flutter/material.dart' hide Text;
import 'package:webview_windows/webview_windows.dart';

import '../i18n.dart';
import '../settings.dart';
import 'ui_theme.dart';

/// รหัสคลิป YouTube จากลิงก์ (watch?v= · youtu.be · /live/ · /embed/ · /shorts/) · ไม่ใช่ YouTube = null
String? ytIdOf(String raw) {
  var s = raw.trim();
  if (s.isEmpty) return null;
  if (!s.contains('://')) s = 'https://$s';
  final u = Uri.tryParse(s);
  if (u == null) return null;
  final h = u.host.toLowerCase();
  String? id;
  if (h.endsWith('youtu.be')) {
    id = u.pathSegments.isNotEmpty ? u.pathSegments.first : null;
  } else if (h.contains('youtube.com')) {
    id = u.queryParameters['v'];
    final seg = u.pathSegments;
    if (id == null && seg.length >= 2 && const ['live', 'embed', 'shorts'].contains(seg[0])) id = seg[1];
  }
  return id == null || id.isEmpty || !RegExp(r'^[A-Za-z0-9_-]{6,20}$').hasMatch(id) ? null : id;
}

/// ลิงก์เต็มสำหรับเปิดในเบราว์เซอร์
String liveUrlOf(String raw) {
  final id = ytIdOf(raw);
  if (id != null) return 'https://www.youtube.com/watch?v=$id';
  var s = raw.trim();
  if (s.isNotEmpty && !s.contains('://')) s = 'https://$s';
  return s;
}

// ---- เซิร์ฟเวอร์เล็ก ๆ ในเครื่อง (127.0.0.1) ให้หน้าเว็บที่ฝังวิดีโอมี "เว็บต้นทาง" จริง
//  YouTube ไม่ยอมเล่นวิดีโอฝังที่ไม่มีต้นทาง (Error 153) · หน้าฝังเป็นตัวเล่นล้วน ๆ (ไม่มีเมนู/คอมเมนต์)
//  + สั่งเล่นต่อเองเมื่อหยุดโดยไม่ได้กด · ถ้าฝังไม่ได้ (เจ้าของปิดการฝัง) → เปิดหน้า YouTube มือถือแทน
HttpServer? _srv;

Future<int> _serverPort() async {
  final s = _srv ??= await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  if (s.port > 0 && _srvOn) return s.port;
  _srvOn = true;
  s.listen((req) {
    final id = req.uri.queryParameters['v'] ?? '';
    final ok = RegExp(r'^[A-Za-z0-9_-]{6,20}$').hasMatch(id);
    req.response.headers.contentType = ContentType.html;
    req.response.headers.set('Referrer-Policy', 'strict-origin-when-cross-origin');
    req.response.write(ok ? _embedHtml(id) : '<html><body style="background:#000"></body></html>');
    req.response.close();
  });
  return s.port;
}

bool _srvOn = false;

String _embedHtml(String id) => '''<!doctype html><html><head><meta charset="utf-8">
<meta name="referrer" content="strict-origin-when-cross-origin">
<style>html,body{margin:0;height:100%;background:#000;overflow:hidden}#p{position:fixed;inset:0;width:100vw;height:100vh}</style>
</head><body><div id="p"></div>
<script>
var player, userAt=0, failed=false;
window.addEventListener('blur', function(){ userAt=Date.now(); }); // คลิกในตัวเล่น = ผู้ใช้กดเอง
var tag=document.createElement('script'); tag.src='https://www.youtube.com/iframe_api'; document.head.appendChild(tag);
function onYouTubeIframeAPIReady(){
  player=new YT.Player('p',{videoId:'$id',width:'100%',height:'100%',
    playerVars:{autoplay:1,mute:1,playsinline:1,rel:0,controls:1,origin:location.origin},
    events:{
      onReady:function(e){ try{e.target.setPlaybackQuality('medium');}catch(x){} e.target.playVideo(); },
      onStateChange:function(e){
        if (e.data===2 && Date.now()-userAt>3000) setTimeout(function(){ try{player.playVideo();}catch(x){} },400);
      },
      onError:function(e){ if(!failed){ failed=true; location.href='https://m.youtube.com/watch?v=$id'; } }
    }});
}
</script></body></html>''';

// กันเว็บเข้าใจว่าหน้าถูกซ่อน (WebView ในแอปบางทีรายงานแบบนั้น → วิดีโอหยุดเอง)
const _visBoot = '''
(function(){
  try {
    Object.defineProperty(document,'hidden',{configurable:true,get:function(){return false;}});
    Object.defineProperty(document,'visibilityState',{configurable:true,get:function(){return 'visible';}});
    document.addEventListener('visibilitychange',function(e){e.stopImmediatePropagation();},true);
  } catch(e) {}
})();
''';

class LiveVideoPanel extends StatefulWidget {
  const LiveVideoPanel({super.key, required this.settings});
  final AppSettings settings;

  @override
  State<LiveVideoPanel> createState() => _LiveVideoPanelState();
}

class _LiveVideoPanelState extends State<LiveVideoPanel> {
  final _wv = WebviewController();
  final _link = TextEditingController();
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
      await _wv.addScriptToExecuteOnDocumentCreated(_visBoot);
      if (!mounted) return;
      setState(() => _ready = true);
      await _load();
    } catch (e) {
      if (mounted) setState(() => _err = '${tr('เปิดช่องดูไลฟ์ไม่ได้')}: $e');
    }
  }

  /// YouTube → หน้าฝังจากเซิร์ฟเวอร์ในเครื่อง · เว็บอื่น → เปิดตรง
  Future<void> _load() async {
    final id = ytIdOf(s.pitLive);
    if (id != null) {
      final port = await _serverPort();
      await _wv.loadUrl('http://127.0.0.1:$port/?v=$id');
    } else {
      final u = liveUrlOf(s.pitLive);
      if (u.isNotEmpty) await _wv.loadUrl(u);
    }
  }

  Future<void> _go() async {
    s.pitLive = _link.text;
    if (s.pitLive.isEmpty) return;
    if (!_ready) {
      await _init();
    } else {
      await _load();
    }
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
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
              final u = liveUrlOf(_link.text);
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
