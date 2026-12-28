import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'orca_windows_listener.dart';

/// One Orca connection per verified phone gateway. Orca owns its pairing and
/// end-to-end framing. No host, URL, credential or method can be supplied here.
final class OrcaMobileChannel {
  static const _endpoint = 'ws://127.0.0.1:6768';
  final _incoming = Queue<Map<String, Object>>();
  WebSocket? _socket;
  String? _id;
  int _epoch = 0, _next = 0, _pendingBytes = 0;
  bool _opening = false;
  Timer? _idle;
  Completer<void>? _wait;

  static Future<int> _listener() async {
    if (Platform.isWindows) return windowsOrcaListener();
    if (!Platform.isMacOS) throw StateError('ORCA_MAC_REQUIRED');
    final p = await Process.run('/usr/sbin/lsof', [
      '-nP',
      '-a',
      '-iTCP:6768',
      '-sTCP:LISTEN',
      '-Fpnc',
    ]).timeout(const Duration(seconds: 2));
    final rows = (p.stdout as String).split('\n');
    if (p.exitCode != 0 ||
        !(rows.contains('n127.0.0.1:6768') || rows.contains('n*:6768')) ||
        !rows.contains('cOrca') ||
        rows.where((s) => s.startsWith('p')).length != 1) {
      throw StateError('ORCA_LOCAL_UNAVAILABLE');
    }
    final pid = int.parse(rows.first.substring(1));
    final owner = await Process.run('/bin/ps', ['-p', '$pid', '-o', 'comm=']);
    if ((owner.stdout as String).trim() !=
        '/Applications/Orca.app/Contents/MacOS/Orca') {
      throw StateError('ORCA_OWNER');
    }
    return pid;
  }

  Future<Map<String, Object>> open(void Function() check) async {
    check();
    if (_opening || _socket != null) throw StateError('ORCA_BUSY');
    _opening = true;
    final epoch = ++_epoch;
    WebSocket? candidate;
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 2)
      ..findProxy = (_) => 'DIRECT';
    try {
      final pid = await _listener();
      check();
      candidate = await WebSocket.connect(
        _endpoint,
        customClient: client,
      ).timeout(const Duration(seconds: 3));
      if (await _listener() != pid || epoch != _epoch)
        throw StateError('ORCA_RETIRED');
      check();
      final socket = candidate;
      final random = Random.secure();
      final id = base64Url.encode(
        List.generate(18, (_) => random.nextInt(256)),
      );
      _id = id;
      _socket = socket;
      candidate = null;
      _next = 0;
      void lost() {
        if (epoch == _epoch) close();
      }

      socket.listen(
        (dynamic value) {
          if (epoch != _epoch) return;
          final binary = value is List<int>;
          final text = binary ? base64.encode(value) : value as String;
          final size = utf8.encode(text).length;
          if (size > 48000 ||
              _incoming.length >= 128 ||
              size + _pendingBytes > 524288) {
            lost();
            return;
          }
          _pendingBytes += size;
          _incoming.add({'binary': binary, 'data': text});
          _wait?.complete();
          _wait = null;
        },
        onDone: lost,
        onError: (Object _) => lost(),
      );
      _touch();
      return {'id': id};
    } finally {
      _opening = false;
      if (candidate != null) unawaited(candidate.close());
      client.close(force: _socket == null);
    }
  }

  void _touch() {
    _idle?.cancel();
    _idle = Timer(const Duration(seconds: 25), close);
  }

  Future<Map<String, Object>> call(
    String action,
    Map args,
    void Function() check,
  ) async {
    if (action == 'open' && args.isEmpty) return open(check);
    check();
    final socket = _socket;
    if (socket == null || args['id'] != _id) throw StateError('ORCA_RETIRED');
    if (action == 'close' && args.length == 1) {
      close();
      return {'closed': true};
    }
    if (action == 'write' && args.length == 4) {
      final data = args['data'];
      if (data is! String ||
          data.length > 48000 ||
          args['binary'] is! bool ||
          args['seq'] is! int ||
          args['seq'] != _next)
        throw FormatException('ORCA_FRAME');
      socket.add(args['binary'] == true ? base64.decode(data) : data);
      _touch();
      return {'accepted': _next++};
    }
    if (action != 'read' || args.length != 1 || _wait != null)
      throw FormatException('ORCA_READ');
    _touch();
    if (_incoming.isEmpty) {
      final w = Completer<void>();
      _wait = w;
      try {
        await w.future.timeout(
          const Duration(milliseconds: 650),
          onTimeout: () {},
        );
      } finally {
        if (identical(_wait, w)) _wait = null;
      }
    }
    check();
    if (!identical(_socket, socket)) throw StateError('ORCA_RETIRED');
    final frames = <Map<String, Object>>[];
    int size = 0;
    while (_incoming.isNotEmpty && frames.length < 16) {
      final n = utf8.encode(_incoming.first['data']! as String).length;
      if (size + n > 48000) break;
      frames.add(_incoming.removeFirst());
      size += n;
      _pendingBytes -= n;
    }
    return {'frames': frames};
  }

  void close() {
    _epoch++;
    _idle?.cancel();
    _wait?.complete();
    _wait = null;
    final socket = _socket;
    _socket = null;
    _id = null;
    _incoming.clear();
    _pendingBytes = 0;
    if (socket != null) unawaited(socket.close());
  }
}
