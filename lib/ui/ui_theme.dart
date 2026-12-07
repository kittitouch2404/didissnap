// ธีมหน้าตาโปรแกรม (คอม): สีพื้น · แผง · หัวข้อ · ตัวหนังสือ · ฟอนต์ · ขนาด · สีตาราง
// ใช้ผ่าน Ui.xxx (อ่านค่าตั้งล่าสุดทุกครั้ง) · มือถือ/วิทยุ = ธีม Classic เสมอ
import 'package:flutter/material.dart' hide Text;
import '../i18n.dart';

import '../platform_info.dart';
import '../settings.dart';
import 'metric_colors.dart' show pickColorDialog;

class UiPal {
  const UiPal(this.name, this.desc,
      {required this.bg,
      required this.panel,
      required this.tile,
      required this.head,
      required this.headText,
      required this.text,
      required this.text2,
      required this.text3,
      required this.border,
      required this.grid,
      required this.accent,
      required this.cellEmpty,
      required this.cellHas,
      required this.stripe,
      required this.sel,
      this.light = false,
      this.big = false,
      this.mono = false});
  final String name, desc;
  final int bg, panel, tile, head, headText, text, text2, text3, border, grid, accent, cellEmpty, cellHas, stripe, sel;
  final bool light, big, mono;
}

const kUiThemes = [
  UiPal('Didislivelog (ค่าเริ่มต้น)', 'ดำคาร์บอน หัวข้อ/ปุ่มส้ม ตัวเลขขาว',
      bg: 0xFF0E0E0E, panel: 0xFF161616, tile: 0xFF1A1A1A, head: 0xFF202020, headText: 0xFFFF7A1A,
      text: 0xFFEDEDED, text2: 0xFFB0B0B0, text3: 0xFF9A9A9A, border: 0xFF2A2A2A, grid: 0xFF2A2A2A,
      accent: 0xFFFF7A1A, cellEmpty: 0xFF111111, cellHas: 0xFF1C1C1C, stripe: 0xFF151515, sel: 0xFF333333),
  UiPal('Classic (เดิม)', 'แบบที่ใช้อยู่',
      bg: 0xFF000000, panel: 0xFF10141A, tile: 0xFF242424, head: 0xFF1A2230, headText: 0xB3FFFFFF,
      text: 0xFFFFFFFF, text2: 0x99FFFFFF, text3: 0x8AFFFFFF, border: 0xFF263040, grid: 0xFF242424,
      accent: 0xFFFF7A00, cellEmpty: 0xFF0E0E0E, cellHas: 0xFF1A1A1A, stripe: 0xFF142034, sel: 0xFF2E3644),
  UiPal('Carbon', 'ดำด้าน ตัวเลข monospace หัวข้อเหลือง',
      bg: 0xFF0A0A0A, panel: 0xFF151515, tile: 0xFF1B1B1B, head: 0xFF232323, headText: 0xFFFFD200,
      text: 0xFFEDEDED, text2: 0xFFB0B0B0, text3: 0xFF8C8C8C, border: 0xFF2E2E2E, grid: 0xFF222222,
      accent: 0xFFFFD200, cellEmpty: 0xFF101010, cellHas: 0xFF1C1C1C, stripe: 0xFF1A1A1A, sel: 0xFF333333, mono: true),
  UiPal('HTS Blue', 'น้ำเงินเข้มแบบ HTS / Hondata',
      bg: 0xFF071220, panel: 0xFF0D1B2D, tile: 0xFF0F2238, head: 0xFF1E5AA8, headText: 0xFFFFFFFF,
      text: 0xFFFFFFFF, text2: 0xFFB8CCE4, text3: 0xFF8FB3DA, border: 0xFF1D3656, grid: 0xFF132840,
      accent: 0xFF3FC8FF, cellEmpty: 0xFF0A1626, cellHas: 0xFF13263D, stripe: 0xFF102A48, sel: 0xFF1E3A60),
  UiPal('Racing Red', 'ดำ + หัวข้อแดง',
      bg: 0xFF0C0C0E, panel: 0xFF17171B, tile: 0xFF1E1E23, head: 0xFF9A1C1C, headText: 0xFFFFFFFF,
      text: 0xFFFFFFFF, text2: 0xFFC4C4CC, text3: 0xFFA9A9B3, border: 0xFF33333A, grid: 0xFF24242A,
      accent: 0xFFFF3B30, cellEmpty: 0xFF101013, cellHas: 0xFF1D1D22, stripe: 0xFF22161A, sel: 0xFF3A2228),
  UiPal('กลางแดด', 'ดำสนิท ตัวใหญ่ ขอบขาวชัด อ่านง่ายตอนแดดสะท้อนจอ',
      bg: 0xFF000000, panel: 0xFF000000, tile: 0xFF000000, head: 0xFFFFD200, headText: 0xFF000000,
      text: 0xFFFFFFFF, text2: 0xFFFFFFFF, text3: 0xFFDDDDDD, border: 0xFFFFFFFF, grid: 0xFF444444,
      accent: 0xFFFFD200, cellEmpty: 0xFF000000, cellHas: 0xFF1A1A1A, stripe: 0xFF161616, sel: 0xFF3A3A3A, big: true),
  UiPal('Light', 'พื้นขาว ตัวดำ ใช้ในร้าน / ไดโนที่ไฟสว่าง',
      bg: 0xFFE9EDF2, panel: 0xFFFFFFFF, tile: 0xFFFFFFFF, head: 0xFFD5DEEA, headText: 0xFF14202E,
      text: 0xFF101820, text2: 0xFF3A4555, text3: 0xFF5A6575, border: 0xFFC9D2DE, grid: 0xFFDCE2EA,
      accent: 0xFFE06A00, cellEmpty: 0xFFF3F5F8, cellHas: 0xFFE4E9F0, stripe: 0xFFEEF2F7, sel: 0xFFC9D6E8, light: true),
];

const kUiFonts = ['ปกติ (ของระบบ)', 'Kanit (หัวกลม สปอร์ต)', 'Prompt (ทันสมัย)', 'Sarabun (อ่านง่าย)'];
const _fontFamily = [null, 'KanitUI', 'PromptUI', 'SarabunUI'];
const kUiHeat = ['ฟ้า → เขียว → เหลือง → แดง (เดิม)', 'น้ำเงิน → ขาว → แดง', 'เขียว → เหลือง → แดง', 'สีเดียวไล่เข้ม (สีเน้นของธีม)'];

class Ui {
  static AppSettings? s;
  static bool get _on => kDesktop && s != null;

  static UiPal get pal => _on ? kUiThemes[s!.uiTheme.clamp(0, kUiThemes.length - 1)] : kUiThemes[0];
  static Color _c(String k, int def) {
    if (!_on) return Color(def);
    final v = s!.uiColor(k);
    return Color(v == 0 ? def : v);
  }

  static bool get light => pal.light;
  static bool get big => pal.big;
  static Color get bg => _c('bg', pal.bg);
  static Color get panel => _c('panel', pal.panel);
  static Color get tile => Color(pal.tile);
  static Color get head => _c('head', pal.head);
  static Color get headText => Color(pal.headText);
  static Color get text => _c('text', pal.text);
  static Color get text2 => Color(pal.text2);
  static Color get text3 => Color(pal.text3);
  static Color get border => Color(pal.border);
  static Color get grid => Color(pal.grid);
  static Color get accent => _c('accent', pal.accent);
  static Color get cellEmpty => Color(pal.cellEmpty);
  static Color get cellHas => Color(pal.cellHas);
  static Color get stripe => Color(pal.stripe);
  static Color get sel => Color(pal.sel);

  /// พื้นป้ายโปร่งบนกราฟ
  static Color get labelBg => bg.withValues(alpha: 0.8);
  static double get borderW => big ? 1.6 : 1;

  /// ฟอนต์ทั้งโปรแกรม (null = ของระบบ)
  static String? get font => _on ? _fontFamily[s!.uiFont.clamp(0, 3)] : null;

  /// ฟอนต์ตัวเลข (null = ตามฟอนต์ปกติ)
  static String? get numFont {
    if (!_on) return null;
    final n = s!.uiNum;
    return n == 2 || (n == 0 && pal.mono) ? 'RobotoMono' : null;
  }

  static double get scale => _on ? s!.uiScale / 100 * (big ? 1.1 : 1) : 1;

  /// สีตารางตาม 0..1 · null = ใช้สีเดิมของหน้านั้น
  static Color heat(double t, List<Color> def) {
    t = t.clamp(0.0, 1.0);
    final List<Color> st = switch (_on ? s!.uiHeat : 0) {
      1 => const [Color(0xFF2B5BD7), Color(0xFF9EB8F0), Color(0xFFF2F2F2), Color(0xFFF2A08C), Color(0xFFD7302B)],
      2 => const [Color(0xFF2EC46D), Color(0xFFB8D432), Color(0xFFF4C430), Color(0xFFF08A24), Color(0xFFE5383B)],
      3 => [Color.lerp(cellHas, accent, 0.25)!, accent],
      _ => def,
    };
    final p = t * (st.length - 1);
    final i = p.floor().clamp(0, st.length - 2);
    return Color.lerp(st[i], st[i + 1], p - i)!;
  }

  /// ThemeData ของทั้งโปรแกรม
  static ThemeData theme(Color seed) {
    final b = light ? Brightness.light : Brightness.dark;
    final base = ThemeData(
      useMaterial3: true,
      brightness: b,
      fontFamily: font,
      colorScheme: ColorScheme.fromSeed(seedColor: _on ? accent : seed, brightness: b).copyWith(
        surface: _on ? panel : null,
        onSurface: _on ? text : null,
        // หน้าต่าง / เมนูเด้ง ใช้สีแผงของธีม (เดิมได้สีน้ำตาลจากสีเน้นส้ม)
        surfaceContainerLowest: _on ? bg : null,
        surfaceContainerLow: _on ? panel : null,
        surfaceContainer: _on ? panel : null,
        surfaceContainerHigh: _on ? Color.lerp(panel, text, 0.04) : null,
        surfaceContainerHighest: _on ? Color.lerp(panel, text, 0.08) : null,
        surfaceTint: _on ? Colors.transparent : null,
      ),
      scaffoldBackgroundColor: _on ? bg : const Color(0xFF0B0B0B),
    );
    if (!_on) return base;
    return base.copyWith(
      appBarTheme: AppBarTheme(backgroundColor: panel, foregroundColor: text),
      dividerColor: border,
      cardColor: tile,
    );
  }

  /// หัวข้อแผง: เต็มแถบ หรือ เส้นใต้ (ตั้งได้)
  static Widget header(String title, {Widget? action, double size = 12.5}) {
    final line = _on && s!.uiHead == 1;
    return Container(
      decoration: line
          ? BoxDecoration(border: Border(bottom: BorderSide(color: accent, width: 2)))
          : BoxDecoration(color: head),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      child: Row(children: [
        Expanded(
          child: Text(title,
              style: TextStyle(fontSize: size, fontWeight: FontWeight.w800, color: line ? accent : headText)),
        ),
        if (action != null) action,
      ]),
    );
  }
}

/// หน้าต่างตั้งค่าหน้าตา (ธีม · ตัวหนังสือ · หัวข้อ · พื้นหลัง · สีตาราง)
Future<void> showUiThemeDialog(BuildContext context, AppSettings s) => showDialog<void>(
      context: context,
      builder: (ctx) => ListenableBuilder(
        listenable: s,
        builder: (ctx, _) {
          Widget sec(String t) => Padding(
                padding: const EdgeInsets.only(top: 14, bottom: 6),
                child: Text(t, style: TextStyle(fontWeight: FontWeight.w900, color: Ui.accent)),
              );
          Widget dd(String label, int v, List<String> items, ValueChanged<int> on) => Row(children: [
                SizedBox(width: 150, child: Text(label)),
                Expanded(
                  child: DropdownButton<int>(
                    isExpanded: true,
                    value: v.clamp(0, items.length - 1),
                    items: [for (var i = 0; i < items.length; i++) DropdownMenuItem(value: i, child: Text(items[i]))],
                    onChanged: (x) => on(x ?? 0),
                  ),
                ),
              ]);
          Widget colorRow(String label, String key, int def, List<int> sw) {
            final cur = s.uiColor(key);
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(children: [
                SizedBox(width: 150, child: Text(label)),
                for (final c in sw)
                  InkWell(
                    onTap: () => s.setUiColor(key, c),
                    child: Container(
                      width: 26,
                      height: 26,
                      margin: const EdgeInsets.only(right: 6),
                      decoration: BoxDecoration(
                        color: Color(c),
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(color: cur == c ? Ui.accent : Colors.grey, width: cur == c ? 3 : 1),
                      ),
                    ),
                  ),
                IconButton(
                  tooltip: tr('สีอื่น'),
                  icon: const Icon(Icons.palette_outlined, size: 20),
                  onPressed: () async {
                    final v = await pickColorDialog(ctx, label, cur == 0 ? def : cur, 'ตามธีม');
                    if (v != null) s.setUiColor(key, v == -1 ? 0 : v);
                  },
                ),
                if (cur != 0)
                  TextButton(onPressed: () => s.setUiColor(key, 0), child: const Text('ตามธีม')),
              ]),
            );
          }

          final p = Ui.pal;
          return AlertDialog(
            title: const Text('หน้าตาโปรแกรม (ธีม)'),
            content: SizedBox(
              width: 620,
              child: SingleChildScrollView(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
                  sec('ธีม'),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (var i = 0; i < kUiThemes.length; i++)
                      InkWell(
                        onTap: () => s.uiTheme = i,
                        child: Container(
                          width: 190,
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: Color(kUiThemes[i].bg),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: s.uiTheme == i ? Ui.accent : Color(kUiThemes[i].border), width: s.uiTheme == i ? 3 : 1),
                          ),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                            Container(
                              color: Color(kUiThemes[i].head),
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              child: Text(kUiThemes[i].name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(kUiThemes[i].headText))),
                            ),
                            Container(
                              color: Color(kUiThemes[i].panel),
                              padding: const EdgeInsets.fromLTRB(6, 4, 6, 4),
                              child: Row(children: [
                                Expanded(child: Text('RPM', style: TextStyle(fontSize: 12, color: Color(kUiThemes[i].text3)))),
                                Text('6588',
                                    style: TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.w900,
                                        fontFamily: kUiThemes[i].mono ? 'RobotoMono' : null,
                                        color: Color(kUiThemes[i].accent))),
                              ]),
                            ),
                          ]),
                        ),
                      ),
                  ]),
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(p.desc, style: TextStyle(fontSize: 12.5, color: Ui.text3)),
                  ),
                  sec('ตัวหนังสือ'),
                  dd('ฟอนต์', s.uiFont, kUiFonts, (v) => s.uiFont = v),
                  dd('ตัวเลข', s.uiNum, const ['ตามธีม', 'ปกติ', 'Monospace (หลักตรงกัน ไม่กระโดด)'], (v) => s.uiNum = v),
                  Row(children: [
                    const SizedBox(width: 150, child: Text('ขนาดตัวหนังสือ')),
                    Expanded(
                      child: Slider(
                        value: s.uiScale.clamp(80, 140).toDouble(),
                        min: 80,
                        max: 140,
                        divisions: 12,
                        label: '${s.uiScale}%',
                        onChanged: (v) => s.uiScale = v.round(),
                      ),
                    ),
                    SizedBox(width: 50, child: Text('${s.uiScale}%')),
                  ]),
                  sec('หัวข้อแผง'),
                  dd('แบบหัวข้อ', s.uiHead, const ['เต็มแถบ (สีพื้นหัวข้อ)', 'เส้นใต้ (สีเน้น)'], (v) => s.uiHead = v),
                  colorRow('สีหัวข้อ', 'head', p.head, const [0xFF1A2230, 0xFF232323, 0xFF1E5AA8, 0xFF9A1C1C, 0xFF2E7D32, 0xFF5E35B1]),
                  sec('พื้นหลัง / สีเน้น'),
                  colorRow('พื้นหลัง', 'bg', p.bg, const [0xFF000000, 0xFF0A0A0A, 0xFF071220, 0xFF101418, 0xFF1A1A1A, 0xFFE9EDF2]),
                  colorRow('พื้นแผง', 'panel', p.panel, const [0xFF10141A, 0xFF151515, 0xFF0D1B2D, 0xFF17171B, 0xFF202020, 0xFFFFFFFF]),
                  colorRow('สีเน้น', 'accent', p.accent, const [0xFFFF7A00, 0xFFFFD200, 0xFF3FC8FF, 0xFFFF3B30, 0xFF34C759, 0xFFB05CFF]),
                  colorRow('ตัวหนังสือ', 'text', p.text, const [0xFFFFFFFF, 0xFFEDEDED, 0xFFFFE9B0, 0xFFCFE8FF, 0xFF101820]),
                  sec('สีในตาราง (Live data / ตารางน้ำมัน-ไฟ / XY)'),
                  dd('ชุดสี', s.uiHeat, kUiHeat, (v) => s.uiHeat = v),
                  const SizedBox(height: 6),
                  Text('ตาราง AFR − เป้า ยังใช้สีตามความหมาย (ฟ้า = หนา · เขียว = ตรง · แดง = บาง)',
                      style: TextStyle(fontSize: 12, color: Ui.text3)),
                ]),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () {
                  s.resetUiColors();
                  s.uiScale = 100;
                  s.uiFont = 0;
                  s.uiNum = 0;
                  s.uiHead = 0;
                  s.uiHeat = 0;
                },
                child: const Text('คืนค่าเริ่มต้น (ยกเว้นธีม)'),
              ),
              FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('เสร็จ')),
            ],
          );
        },
      ),
    );
