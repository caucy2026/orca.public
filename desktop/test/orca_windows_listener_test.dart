import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import '../lib/features/dev_tools/domain/orca_windows_listener.dart';

ByteData listeners(
  List<int> pids, {
  int port = 6768,
  int address = 0x7f000001,
  int state = 2,
}) {
  final table = ByteData(4 + 24 * pids.length)
    ..setUint32(0, pids.length, Endian.little);
  for (var i = 0; i < pids.length; i++) {
    final row = 4 + i * 24;
    table
      ..setUint32(row, state, Endian.little)
      ..setUint32(row + 4, address)
      ..setUint16(row + 8, port)
      ..setUint32(row + 20, pids[i], Endian.little);
  }
  return table;
}

void main() {
  test(
    'Windows listener owner uses network byte order and accepts one local owner',
    () {
      expect(orcaWindowsOwner(listeners([513])), 513);
      expect(orcaWindowsOwner(listeners([514, 514], address: 0)), 514);
    },
  );
  test(
    'Ignore unrelated ports and reject ambiguous, incomplete or nonlocal tables',
    () {
      for (final table in [
        ByteData(3),
        ByteData(4)..setUint32(0, 1, Endian.little),
        listeners([]),
        listeners([0]),
        listeners([1, 2]),
        listeners([3], port: 6769),
        listeners([4], address: 0xc0a8033a),
        listeners([5], state: 5),
      ]) {
        expect(() => orcaWindowsOwner(table), throwsStateError);
      }
    },
  );
}
