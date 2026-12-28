import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:win32/win32.dart'
    show
        OpenProcess,
        QueryFullProcessImageName,
        CloseHandle,
        PROCESS_QUERY_LIMITED_INFORMATION;

typedef _TableNative =
    Uint32 Function(
      Pointer<Void>,
      Pointer<Uint32>,
      Int32,
      Uint32,
      Int32,
      Uint32,
    );
typedef _Table =
    int Function(Pointer<Void>, Pointer<Uint32>, int, int, int, int);

/// MIB_TCPTABLE_OWNER_PID contains a DWORD count and 24-byte IPv4 rows.
/// Both address and port fields are in network byte order.
int orcaWindowsOwner(ByteData bytes) {
  if (bytes.lengthInBytes < 4) throw StateError('ORCA_TCP_TABLE');
  final count = bytes.getUint32(0, Endian.little);
  if (count > (bytes.lengthInBytes - 4) ~/ 24)
    throw StateError('ORCA_TCP_TABLE');
  final owners = <int>{};
  for (int i = 0; i < count; i++) {
    final offset = 4 + i * 24;
    final addr = bytes.getUint32(offset + 4);
    if (bytes.getUint32(offset, Endian.little) == 2 &&
        (addr == 0 || addr == 0x7f000001) &&
        bytes.getUint16(offset + 8) == 6768) {
      owners.add(bytes.getUint32(offset + 20, Endian.little));
    }
  }
  if (owners.length != 1 || owners.single == 0)
    throw StateError('ORCA_LOCAL_UNAVAILABLE');
  return owners.single;
}

int windowsOrcaListener() {
  if (!Platform.isWindows) throw UnsupportedError('Windows only');
  final getTable = DynamicLibrary.open(
    'iphlpapi.dll',
  ).lookupFunction<_TableNative, _Table>('GetExtendedTcpTable');
  return using((arena) {
    final size = arena<Uint32>();
    // AF_INET, TCP_TABLE_OWNER_PID_LISTENER. Retry if listeners changed.
    int status = getTable(nullptr, size, 0, 2, 3, 0);
    for (int i = 0; i < 3 && status == 122; i++) {
      final capacity = size.value;
      if (capacity < 4 || capacity > 16 * 1024 * 1024) break;
      final buf = arena<Uint8>(capacity);
      status = getTable(buf.cast(), size, 0, 2, 3, 0);
      if (status != 0) continue;
      final pid = orcaWindowsOwner(
        ByteData.sublistView(buf.asTypedList(capacity)),
      );
      final handle = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, 0, pid);
      if (handle == 0) throw StateError('ORCA_OWNER');
      try {
        final path = arena<Uint16>(32768).cast<Utf16>();
        final length = arena<Uint32>()..value = 32768;
        if (QueryFullProcessImageName(handle, 0, path, length) == 0)
          throw StateError('ORCA_OWNER');
        final exe = path.toDartString(length: length.value).toLowerCase();
        final local = Platform.environment['LOCALAPPDATA'];
        final program = Platform.environment['ProgramFiles'];
        final allowed = {
          r'D:\KEMI-Test\apps\Orca\Orca.exe',
          if (local != null) local + r'\Programs\Orca\Orca.exe',
          if (program != null) program + r'\Orca\Orca.exe',
        };
        if (!allowed.any((p) => p.toLowerCase() == exe))
          throw StateError('ORCA_OWNER');
        return pid;
      } finally {
        CloseHandle(handle);
      }
    }
    throw StateError('ORCA_TCP_TABLE');
  });
}
