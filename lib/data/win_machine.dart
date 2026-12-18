// win_machine.dart — รหัสเครื่องของ Windows (MachineGuid) ผ่าน dart:ffi (advapi32)
//  ใช้ทำรหัสเครื่อง (MCID) สำหรับผูกสิทธิ์ใช้งาน · อ่านอย่างเดียว ไม่เขียน registry
//  แอนดรอยด์ไม่ได้ใช้ไฟล์นี้
import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

typedef _RegGetC = Int32 Function(
    IntPtr, Pointer<Utf16>, Pointer<Utf16>, Uint32, Pointer<Uint32>, Pointer<Uint16>, Pointer<Uint32>);
typedef _RegGetD = int Function(int, Pointer<Utf16>, Pointer<Utf16>, int, Pointer<Uint32>, Pointer<Uint16>, Pointer<Uint32>);

const int _hklm = 0x80000002;
const int _rrfRegSz = 0x00000002; // RRF_RT_REG_SZ

/// MachineGuid ของเครื่องนี้ (เช่น "4d2b...") — '' ถ้าอ่านไม่ได้ / ไม่ใช่ Windows
String winMachineGuid() => _regSz(r'SOFTWARE\Microsoft\Cryptography', 'MachineGuid');

/// UUID ของเมนบอร์ด (SMBIOS) จาก HKLM\SYSTEM\HardwareConfig\LastConfig — '' ถ้าอ่านไม่ได้
///  ใช้เป็นลายนิ้วมือเครื่องตัวที่ 2 (ก๊อป MachineGuid ไปเครื่องอื่นแล้วยังไม่ตรง)
String winBiosUuid() => _regSz(r'SYSTEM\HardwareConfig', 'LastConfig').replaceAll(RegExp(r'[{}\s]'), '').toLowerCase();

String _regSz(String subKey, String valueName) {
  if (!Platform.isWindows) return '';
  try {
    final adv = DynamicLibrary.open('advapi32.dll');
    final regGet = adv.lookupFunction<_RegGetC, _RegGetD>('RegGetValueW');
    final sub = subKey.toNativeUtf16();
    final name = valueName.toNativeUtf16();
    final cap = 256;
    final buf = calloc<Uint16>(cap);
    final len = calloc<Uint32>()..value = cap * 2; // ไบต์
    try {
      final rc = regGet(_hklm, sub, name, _rrfRegSz, nullptr, buf, len);
      if (rc != 0) return '';
      return buf.cast<Utf16>().toDartString();
    } finally {
      calloc.free(sub);
      calloc.free(name);
      calloc.free(buf);
      calloc.free(len);
    }
  } catch (_) {
    return '';
  }
}
