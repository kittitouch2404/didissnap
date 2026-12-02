// winserial.dart — พอร์ต COM บน Windows (สาย USB ของ Superlink / ELM327 USB / Bluetooth ที่จับคู่ใน Windows)
// เรียก kernel32 / advapi32 ตรงด้วย dart:ffi (ไม่ต้องลงปลั๊กอินเพิ่ม · แอปแอนดรอยด์ไม่ได้ใช้ไฟล์นี้)
// อ่านแบบไม่รอ (ตั้ง timeout ให้คืนค่าทันที) แล้ววนอ่านด้วย Timer ทุก ~15 ms
// ignore_for_file: non_constant_identifier_names
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

final class _Dcb extends Struct {
  @Uint32()
  external int length;
  @Uint32()
  external int baud;
  @Uint32()
  external int flags;
  @Uint16()
  external int res0;
  @Uint16()
  external int xonLim;
  @Uint16()
  external int xoffLim;
  @Uint8()
  external int byteSize;
  @Uint8()
  external int parity;
  @Uint8()
  external int stopBits;
  @Int8()
  external int xonChar;
  @Int8()
  external int xoffChar;
  @Int8()
  external int errorChar;
  @Int8()
  external int eofChar;
  @Int8()
  external int evtChar;
  @Uint16()
  external int res1;
}

final class _Timeouts extends Struct {
  @Uint32()
  external int readInterval;
  @Uint32()
  external int readMul;
  @Uint32()
  external int readConst;
  @Uint32()
  external int writeMul;
  @Uint32()
  external int writeConst;
}

typedef _CreateFileC = IntPtr Function(Pointer<Utf16>, Uint32, Uint32, Pointer<Void>, Uint32, Uint32, IntPtr);
typedef _CreateFileD = int Function(Pointer<Utf16>, int, int, Pointer<Void>, int, int, int);
typedef _RwC = Int32 Function(IntPtr, Pointer<Uint8>, Uint32, Pointer<Uint32>, Pointer<Void>);
typedef _RwD = int Function(int, Pointer<Uint8>, int, Pointer<Uint32>, Pointer<Void>);
typedef _HC = Int32 Function(IntPtr);
typedef _HD = int Function(int);
typedef _DcbC = Int32 Function(IntPtr, Pointer<_Dcb>);
typedef _DcbD = int Function(int, Pointer<_Dcb>);
typedef _ToC = Int32 Function(IntPtr, Pointer<_Timeouts>);
typedef _ToD = int Function(int, Pointer<_Timeouts>);
typedef _HUC = Int32 Function(IntPtr, Uint32);
typedef _HUD = int Function(int, int);
typedef _RegOpenC = Int32 Function(IntPtr, Pointer<Utf16>, Uint32, Uint32, Pointer<IntPtr>);
typedef _RegOpenD = int Function(int, Pointer<Utf16>, int, int, Pointer<IntPtr>);
typedef _RegEnumC = Int32 Function(
    IntPtr, Uint32, Pointer<Utf16>, Pointer<Uint32>, Pointer<Uint32>, Pointer<Uint32>, Pointer<Uint8>, Pointer<Uint32>);
typedef _RegEnumD = int Function(
    int, int, Pointer<Utf16>, Pointer<Uint32>, Pointer<Uint32>, Pointer<Uint32>, Pointer<Uint8>, Pointer<Uint32>);

class _K {
  static final k32 = DynamicLibrary.open('kernel32.dll');
  static final adv = DynamicLibrary.open('advapi32.dll');
  static final createFile = k32.lookupFunction<_CreateFileC, _CreateFileD>('CreateFileW');
  static final readFile = k32.lookupFunction<_RwC, _RwD>('ReadFile');
  static final writeFile = k32.lookupFunction<_RwC, _RwD>('WriteFile');
  static final closeHandle = k32.lookupFunction<_HC, _HD>('CloseHandle');
  static final getCommState = k32.lookupFunction<_DcbC, _DcbD>('GetCommState');
  static final setCommState = k32.lookupFunction<_DcbC, _DcbD>('SetCommState');
  static final setCommTimeouts = k32.lookupFunction<_ToC, _ToD>('SetCommTimeouts');
  static final escape = k32.lookupFunction<_HUC, _HUD>('EscapeCommFunction');
  static final purge = k32.lookupFunction<_HUC, _HUD>('PurgeComm');
  static final regOpen = adv.lookupFunction<_RegOpenC, _RegOpenD>('RegOpenKeyExW');
  static final regEnum = adv.lookupFunction<_RegEnumC, _RegEnumD>('RegEnumValueW');
  static final regClose = adv.lookupFunction<_HC, _HD>('RegCloseKey');
}

/// พอร์ต COM ที่เจอในเครื่อง
class ComPort {
  const ComPort(this.name, this.device);
  final String name; // COM5
  final String device; // \Device\Silabser0

  /// ชนิดของตัวแปลง (เดาจากชื่อไดรเวอร์)
  String get kind {
    final d = device.toLowerCase();
    if (d.contains('silabser')) return 'CP210x (USB)';
    if (d.contains('ch341') || d.contains('ch34') || d.contains('wch')) return 'CH340 (USB)';
    if (d.contains('usbser')) return 'USB (ESP32-C3 / S3 / CDC)';
    if (d.contains('vcp') || d.contains('ftdi')) return 'FTDI (USB)';
    if (d.contains('prolific')) return 'PL2303 (USB)';
    if (d.contains('bth')) return 'Bluetooth';
    return device.split('\\').last;
  }

  bool get isBluetooth => device.toLowerCase().contains('bth');

  int get num => int.tryParse(name.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
}

class WinSerial {
  WinSerial._(this._h);
  int _h;
  final Pointer<Uint8> _buf = calloc<Uint8>(4096);
  final Pointer<Uint32> _n = calloc<Uint32>();
  bool _dead = false, _closed = false;

  static bool get supported => Platform.isWindows;

  /// รายชื่อพอร์ต COM (จาก HKLM\HARDWARE\DEVICEMAP\SERIALCOMM)
  static List<ComPort> list() {
    if (!Platform.isWindows) return const [];
    final out = <ComPort>[];
    final hk = calloc<IntPtr>();
    final sub = r'HARDWARE\DEVICEMAP\SERIALCOMM'.toNativeUtf16();
    try {
      const hklm = -2147483646; // HKEY_LOCAL_MACHINE (0x80000002 แบบมีเครื่องหมาย)
      if (_K.regOpen(hklm, sub, 0, 0x20019, hk) != 0) return const [];
      final name = calloc<Uint16>(512).cast<Utf16>();
      final nameLen = calloc<Uint32>();
      final type = calloc<Uint32>();
      final data = calloc<Uint8>(512);
      final dataLen = calloc<Uint32>();
      try {
        for (var i = 0; i < 256; i++) {
          nameLen.value = 256;
          dataLen.value = 510;
          final r = _K.regEnum(hk.value, i, name, nameLen, nullptr, type, data, dataLen);
          if (r != 0) break;
          final dev = name.toDartString(length: nameLen.value);
          final com = data.cast<Utf16>().toDartString();
          if (com.isNotEmpty) out.add(ComPort(com, dev));
        }
      } finally {
        calloc.free(name);
        calloc.free(nameLen);
        calloc.free(type);
        calloc.free(data);
        calloc.free(dataLen);
        _K.regClose(hk.value);
      }
    } catch (_) {
      return const [];
    } finally {
      calloc.free(hk);
      calloc.free(sub);
    }
    out.sort((a, b) => a.num.compareTo(b.num));
    return out;
  }

  /// เปิดพอร์ต (8N1, ไม่ใช้ DTR/RTS — บอร์ด ESP32 ไม่รีเซ็ตตัวเองตอนเปิดพอร์ต) · null = เปิดไม่ได้ (ไม่มี / มีโปรแกรมอื่นใช้อยู่)
  static WinSerial? open(String port, int baud) {
    if (!Platform.isWindows) return null;
    final p = '\\\\.\\$port'.toNativeUtf16();
    final h = _K.createFile(p, 0xC0000000, 0, nullptr, 3, 0, 0);
    calloc.free(p);
    if (h == -1 || h == 0) return null;
    final dcb = calloc<_Dcb>();
    final to = calloc<_Timeouts>();
    try {
      dcb.ref.length = sizeOf<_Dcb>();
      if (_K.getCommState(h, dcb) == 0) {
        _K.closeHandle(h);
        return null;
      }
      dcb.ref.baud = baud;
      dcb.ref.flags = 1; // fBinary · DTR/RTS = ปิด · ไม่มี flow control
      dcb.ref.byteSize = 8;
      dcb.ref.parity = 0;
      dcb.ref.stopBits = 0;
      if (_K.setCommState(h, dcb) == 0) {
        _K.closeHandle(h);
        return null;
      }
      to.ref.readInterval = 0xFFFFFFFF; // อ่าน = คืนเท่าที่มีทันที
      to.ref.readMul = 0;
      to.ref.readConst = 0;
      to.ref.writeMul = 0;
      to.ref.writeConst = 300;
      _K.setCommTimeouts(h, to);
      _K.escape(h, 6); // CLRDTR
      _K.escape(h, 4); // CLRRTS
      _K.purge(h, 0x000F);
    } finally {
      calloc.free(dcb);
      calloc.free(to);
    }
    return WinSerial._(h);
  }

  bool get ok => _h != 0 && !_dead;

  /// อ่านเท่าที่มี (ไม่รอ) · ถอดสาย = ok เป็น false
  Uint8List read() {
    if (!ok) return Uint8List(0);
    final out = <int>[];
    for (var i = 0; i < 8; i++) {
      _n.value = 0;
      if (_K.readFile(_h, _buf, 4096, _n, nullptr) == 0) {
        _dead = true;
        break;
      }
      final n = _n.value;
      if (n == 0) break;
      out.addAll(_buf.asTypedList(n));
      if (n < 4096) break;
    }
    return Uint8List.fromList(out);
  }

  bool write(List<int> d) {
    if (!ok || d.isEmpty) return false;
    final p = calloc<Uint8>(d.length);
    try {
      p.asTypedList(d.length).setAll(0, d);
      _n.value = 0;
      if (_K.writeFile(_h, p, d.length, _n, nullptr) == 0) {
        _dead = true;
        return false;
      }
      return _n.value == d.length;
    } finally {
      calloc.free(p);
    }
  }

  void close() {
    if (_closed) return;
    _closed = true;
    if (_h != 0) {
      _K.closeHandle(_h);
      _h = 0;
    }
    calloc.free(_buf);
    calloc.free(_n);
  }
}
