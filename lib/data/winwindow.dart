// winwindow.dart — Windows: สลับเต็มจอ (F11) ด้วย user32 ผ่าน dart:ffi
import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart';

typedef _FindC = IntPtr Function(Pointer<Utf16>, Pointer<Utf16>);
typedef _FindD = int Function(Pointer<Utf16>, Pointer<Utf16>);
typedef _GetLC = IntPtr Function(IntPtr, Int32);
typedef _GetLD = int Function(int, int);
typedef _SetLC = IntPtr Function(IntPtr, Int32, IntPtr);
typedef _SetLD = int Function(int, int, int);
typedef _MonC = IntPtr Function(IntPtr, Uint32);
typedef _MonD = int Function(int, int);
typedef _MonInfoC = Int32 Function(IntPtr, Pointer<Int32>);
typedef _MonInfoD = int Function(int, Pointer<Int32>);
typedef _PosC = Int32 Function(IntPtr, IntPtr, Int32, Int32, Int32, Int32, Uint32);
typedef _PosD = int Function(int, int, int, int, int, int, int);
typedef _RectC = Int32 Function(IntPtr, Pointer<Int32>);
typedef _RectD = int Function(int, Pointer<Int32>);
typedef _HC = Int32 Function(IntPtr);
typedef _HD = int Function(int);
typedef _ShowC = Int32 Function(IntPtr, Int32);
typedef _ShowD = int Function(int, int);

class WinWindow {
  static final _u = Platform.isWindows ? DynamicLibrary.open('user32.dll') : null;
  static final _find = _u?.lookupFunction<_FindC, _FindD>('FindWindowW');
  static final _getL = _u?.lookupFunction<_GetLC, _GetLD>('GetWindowLongPtrW');
  static final _setL = _u?.lookupFunction<_SetLC, _SetLD>('SetWindowLongPtrW');
  static final _mon = _u?.lookupFunction<_MonC, _MonD>('MonitorFromWindow');
  static final _monInfo = _u?.lookupFunction<_MonInfoC, _MonInfoD>('GetMonitorInfoW');
  static final _pos = _u?.lookupFunction<_PosC, _PosD>('SetWindowPos');
  static final _rect = _u?.lookupFunction<_RectC, _RectD>('GetWindowRect');
  static final _zoomed = _u?.lookupFunction<_HC, _HD>('IsZoomed');
  static final _show = _u?.lookupFunction<_ShowC, _ShowD>('ShowWindow');

  static final ValueNotifier<bool> full = ValueNotifier(false);
  static int _oldStyle = 0;
  static bool _wasMax = false;
  static final List<int> _oldRect = [0, 0, 1280, 760];

  static int _hwnd() {
    final f = _find;
    if (f == null) return 0;
    final cls = 'FLUTTER_RUNNER_WIN32_WINDOW'.toNativeUtf16();
    final title = 'Didissnap'.toNativeUtf16();
    try {
      var h = f(cls, title);
      if (h == 0) h = f(cls, nullptr);
      return h;
    } finally {
      calloc.free(cls);
      calloc.free(title);
    }
  }

  static void toggle() => set(!full.value);

  static void set(bool on) {
    if (!Platform.isWindows || on == full.value) return;
    final h = _hwnd();
    if (h == 0) return;
    const gwlStyle = -16, wsOverlapped = 0x00CF0000;
    const swpFlags = 0x0020 | 0x0200 | 0x0040; // FRAMECHANGED | NOOWNERZORDER | SHOWWINDOW
    if (on) {
      _oldStyle = _getL!(h, gwlStyle);
      _wasMax = _zoomed!(h) != 0;
      if (_wasMax) _show!(h, 9); // SW_RESTORE ก่อน จะได้จำขนาดหน้าต่างปกติ
      final r = calloc<Int32>(4);
      _rect!(h, r);
      for (var i = 0; i < 4; i++) {
        _oldRect[i] = r[i];
      }
      calloc.free(r);
      final mi = calloc<Int32>(10);
      mi[0] = 40; // cbSize
      _monInfo!(_mon!(h, 2), mi); // MONITOR_DEFAULTTONEAREST
      final x = mi[1], y = mi[2], w = mi[3] - mi[1], hh = mi[4] - mi[2];
      calloc.free(mi);
      _setL!(h, gwlStyle, _oldStyle & ~wsOverlapped);
      _pos!(h, 0, x, y, w, hh, swpFlags);
    } else {
      _setL!(h, gwlStyle, _oldStyle == 0 ? (0x10000000 | wsOverlapped) : _oldStyle);
      _pos!(h, 0, _oldRect[0], _oldRect[1], _oldRect[2] - _oldRect[0], _oldRect[3] - _oldRect[1], swpFlags);
      if (_wasMax) _show!(h, 3); // SW_MAXIMIZE
    }
    full.value = on;
  }
}
