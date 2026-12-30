import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'account/mobile_credential_store.dart';
import 'personal_account/mobile_app_session.dart';
import 'personal_account/mobile_protocol.dart';

class OrcaHome extends StatefulWidget {
  final MobileAppSession session;
  const OrcaHome(this.session, {super.key});
  @override
  State<OrcaHome> createState() => _Home();
}

class _Home extends State<OrcaHome> {
  MobileAppSession get session => widget.session;
  // A mounted, keyed page retains its own workspace, draft and feed.
  final pages = <String, OrcaHost>{};
  String? selected;
  int intent = 0;
  Timer? expiry;
  @override
  void initState() {
    super.initState();
    session.addListener(prune);
  }

  void prune() {
    if (!mounted) return;
    final signed = session.accountName != null;
    if (!signed) intent++;
    pages.removeWhere((_, host) => !signed || session.orcaRevoked(host.scope, host.target));
    if (!pages.containsKey(selected)) selected = null;
  }

  void back({bool forget = false, bool logout = false}) {
    if (!mounted) return;
    intent++;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      if (logout) pages.clear();
      if (forget) pages.remove(selected);
      selected = null;
    });
    expiry?.cancel();
    if (pages.isNotEmpty)
      expiry = Timer(const Duration(seconds: 90), () {
        if (mounted && selected == null) setState(pages.clear);
      });
  }

  Future<void> select(PersonalDevice d) async {
    final ticket = ++intent;
    final id = d.installationId;
    final before = session.conversationScope;
    try {
      if (session.selectedDeviceId != id || !pages.containsKey(id)) {
        await session.selectDevice(d);
      }
      if (!mounted || ticket != intent) return;
      final scope = session.conversationScope;
      if (scope == null ||
          session.selectedDeviceId != id ||
          (before != null && (before.accountId != scope.accountId || before.serverId != scope.serverId)) ||
          !session.orcaBindingCurrent(scope, d))
        throw StateError('offline');
      expiry?.cancel();
      setState(() {
        final cached = pages.remove(id);
        final same =
            cached != null &&
            cached.scope.serverId == scope.serverId &&
            cached.scope.accountId == scope.accountId &&
            cached.target.bindingRevision == d.bindingRevision;
        final key = same ? cached.key! : UniqueKey();
        pages[id] = same
            ? cached
            : OrcaHost(
                session,
                d,
                scope,
                key: key,
                onBack: ({bool forget = false}) {
                  if (!mounted || pages[id]?.key != key) return;
                  if (selected == id) {
                    back(forget: forget);
                  } else if (forget) {
                    setState(() {
                      pages.remove(id);
                    });
                  }
                },
              );
        selected = id;
        if (pages.length > 4) pages.remove(pages.keys.first);
      });
    } catch (_) {
      if (mounted && ticket == intent)
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('电脑还未就绪，请稍后重试')));
    }
  }

  @override
  void dispose() {
    session.removeListener(prune);
    expiry?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: session,
    builder: (context, _) {
      final signed = session.accountName != null;
      final hosts = session.devices.where(
        (d) => d.type == CollaborationDeviceType.mac || d.type == CollaborationDeviceType.windows,
      );
      final showing = pages.containsKey(selected);
      final home = Scaffold(
        appBar: AppBar(
          title: const Text('Orca'),
          actions: [
            if (signed)
              IconButton(
                tooltip: '退出登录',
                icon: const Icon(Icons.logout),
                onPressed: () {
                  back(logout: true);
                  unawaited(session.logout());
                },
              ),
          ],
        ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text(signed ? '我的电脑' : '连接你的电脑', style: Theme.of(context).textTheme.headlineMedium),
              const SizedBox(height: 12),
              if (!signed)
                FilledButton(
                  onPressed: session.platformConfirmed ? () => session.login(context) : null,
                  child: const Text('使用 VibeKits 账号登录'),
                ),
              if (signed && hosts.isEmpty) const Text('暂未发现电脑，请确认电脑已登录同一账号。'),
              for (final d in hosts)
                Card(
                  child: ListTile(
                    title: Text(d.nickname),
                    leading: const Icon(Icons.computer),
                    subtitle: Text(d.canSelect ? '在线 · VibeKits 中继' : '离线'),
                    enabled: d.canSelect,
                    onTap: () => select(d),
                  ),
                ),
            ],
          ),
        ),
      );
      return PopScope(
        canPop: !showing,
        onPopInvokedWithResult: (didPop, result) {
          if (!didPop && showing) back();
        },
        child: Stack(
          fit: StackFit.expand,
          children: [
            Offstage(offstage: showing, child: home),
            // Key direct Stack children: IndexedStack wraps them in unkeyed
            // Visibility widgets, which lose state when the LRU order changes.
            for (final row in pages.entries)
              Offstage(key: ObjectKey(row.value), offstage: selected != row.key, child: row.value),
          ],
        ),
      );
    },
  );
}

class OrcaHost extends StatefulWidget {
  final MobileAppSession session;
  final PersonalDevice target;
  final PersonalAccountScope scope;
  final void Function({bool forget}) onBack;
  const OrcaHost(this.session, this.target, this.scope, {required this.onBack, super.key});
  @override
  State<OrcaHost> createState() => _Host();
}

// A request owns both ends until the generation is retired. An old
// completion must never clear a newer socket, even after a rapid second roam.
final class _Relay {
  _Relay(this.request, this.revision);
  final HttpRequest request;
  final int revision;
  WebSocket? socket;
  String? handle;
  bool upgrading = false;
  final retired = Completer<void>();
}

class _Host extends State<OrcaHost> {
  late final s = widget.session;
  late final scope = widget.scope;
  late final target = widget.target;
  late final device = target.installationId;
  late final vault =
      'orca.pair.' +
      sha256
          .convert(
            utf8.encode(
              jsonEncode([
                widget.scope.serverId,
                widget.scope.accountId,
                device,
                widget.target.bindingRevision,
              ]),
            ),
          )
          .toString();
  final input = TextEditingController();
  final key = base64Url.encode(List.generate(32, (_) => Random.secure().nextInt(256)));
  HttpServer? server;
  WebViewController? page;
  _Relay? active;
  bool retired = false, pairing = false, started = false;
  bool waitingForBinding = false, forgetting = false, saved = false;
  Future<void>? saving;
  Future<void> Function()? resumePage;
  String status = '正在连接';
  String invite = '';
  bool get current => !retired && !forgetting && mounted && s.orcaBindingCurrent(scope, target);
  late int revision = s.orcaRouteRevision;
  bool owns(_Relay link) =>
      identical(active, link) && !link.retired.isCompleted && link.revision == s.orcaRouteRevision && current;
  Future<void> release(String id) async {
    if (!s.orcaBindingCurrent(scope, target)) return;
    try {
      await s.orcaCall(device, 'mobile/close', {'id': id}, isLive: () => s.orcaBindingCurrent(scope, target));
    } catch (_) {
      /* Desktop idle timeout bounds abandoned handles. */
    }
  }

  void retire(_Relay link) {
    if (identical(active, link)) active = null;
    if (link.retired.isCompleted) return;
    link.retired.complete();
    final id = link.handle;
    if (id != null) unawaited(release(id));
    if (link.socket != null) {
      unawaited(link.socket!.close().catchError((Object _) {}));
    } else if (!link.upgrading) {
      unawaited(reject(link.request));
    }
  }

  Future<void> reject(HttpRequest req) async {
    try {
      req.response.statusCode = HttpStatus.serviceUnavailable;
      await req.response.close();
    } catch (_) {
      /* The WebView already cancelled this handshake. */
    }
  }

  void changed() {
    if (!mounted || retired) return;
    if (s.orcaRevoked(widget.scope, widget.target)) {
      stop();
      return;
    }
    if (s.orcaRouteRevision != revision) {
      revision = s.orcaRouteRevision;
      final old = active;
      if (old != null) retire(old);
      if (page != null) {
        setState(() => status = '正在恢复中继连接');
        unawaited(page?.runJavaScript('window.orcaNetworkChanged?.()').catchError((Object _) {}));
      }
    }
    if (!current) return;
    final resume = resumePage;
    if (resume != null) {
      resumePage = null;
      unawaited(resume());
    } else if (waitingForBinding && !started && !restoring) {
      waitingForBinding = false;
      unawaited(invite.isEmpty ? restore() : start(invite));
    }
  }

  void stop() {
    retired = true;
    resumePage = null;
    invite = '';
    final old = active;
    if (old != null) retire(old);
    server?.close(force: true);
  }

  bool restoring = false;
  @override
  void initState() {
    super.initState();
    revision = s.orcaRouteRevision;
    s.addListener(changed);
    if (current) {
      unawaited(restore());
    } else {
      waitingForBinding = true;
    }
  }

  @override
  void dispose() {
    s.removeListener(changed);
    stop();
    input.dispose();
    super.dispose();
  }

  Future<void> restore() async {
    if (restoring || started || !current) return;
    waitingForBinding = false;
    restoring = true;
    String? code;
    try {
      code = await MobileCredentialStore.read(vault);
    } catch (_) {
      if (mounted && !retired) setState(() => status = '无法读取本机配对，请重试');
      return;
    } finally {
      restoring = false;
    }
    if (!current) {
      waitingForBinding = true;
      return;
    }
    saved = code != null;
    if (code == null) {
      setState(() => pairing = true);
      return;
    }
    await start(code);
  }

  Future<Map<String, dynamic>> call(_Relay link, String method, Map<String, Object?> args) async {
    if (!current) throw StateError('retired');
    final clock = Stopwatch()..start();
    try {
      final r = await s.orcaCall(device, 'mobile/$method', args, isLive: () => owns(link));
      if ((method != 'open' && !current) || r['transport'] != 'relay') throw StateError('route');
      if (kDebugMode && (method == 'open' || clock.elapsedMilliseconds > 1500)) {
        debugPrint('Orca relay $method success ${clock.elapsedMilliseconds}ms');
      }
      return r;
    } catch (e) {
      if (kDebugMode) debugPrint('Orca relay $method failed ${clock.elapsedMilliseconds}ms ${e.runtimeType}');
      rethrow;
    }
  }

  Future<void> relay(HttpRequest req) async {
    if (!current || active != null) return reject(req);
    final link = _Relay(req, revision);
    active = link;
    try {
      // The original Orca handshake clock starts when the WebView socket
      // opens. Establish the authenticated desktop route before starting it.
      final opened = await call(link, 'open', {});
      final handle = opened['id'] as String;
      if (link.retired.isCompleted) {
        unawaited(release(handle));
        return;
      }
      link.handle = handle;
      if (!owns(link)) return;
      link.upgrading = true;
      final ws = await WebSocketTransformer.upgrade(req);
      if (link.retired.isCompleted) {
        unawaited(ws.close().catchError((Object _) {}));
        return;
      }
      link.socket = ws;
      if (!owns(link)) return;
      final hello = Completer<void>();
      int seq = 0;
      Future<void> read() async {
        await hello.future.timeout(const Duration(seconds: 10));
        while (owns(link) && ws.readyState == WebSocket.open) {
          final r = await call(link, 'read', {'id': handle});
          if (!owns(link)) return;
          for (final f in r['frames'] as List) {
            ws.add(f['binary'] == true ? base64Decode(f['data'] as String) : f['data'] as String);
          }
        }
      }

      Future<void> write() async {
        await for (final f in ws) {
          if (!owns(link)) return;
          final r = await call(link, 'write', {
            'id': handle,
            'seq': seq,
            'binary': f is! String,
            'data': f is String ? f : base64Encode(f as List<int>),
          });
          if (!owns(link)) return;
          if (r['accepted'] != seq++) throw StateError('unconfirmed');
          if (!hello.isCompleted) hello.complete();
        }
      }

      await Future.any([write(), read(), link.retired.future]);
    } catch (e) {
      if (!owns(link)) return;
      final reason = e is StateError && RegExp(r'^[A-Z_]{3,52}$').hasMatch(e.message)
          ? e.message
          : e.runtimeType.toString();
      debugPrint('Orca transport ended: $reason');
      if (current)
        setState(
          () => status = e is TimeoutException
              ? '中继读取超时'
              : e is StateError && e.message == 'ORCA_RELAY_REQUIRED'
              ? '正在等待自有中继'
              : '正在恢复中继连接',
        );
    } finally {
      retire(link);
    }
  }

  Future<void> start(String code) async {
    if (started || retired || !mounted) return;
    if (!current) {
      if (mounted && !retired && !forgetting) {
        invite = code;
        waitingForBinding = true;
        setState(() => status = '正在恢复账号');
      }
      return;
    }
    if (code.isEmpty) {
      setState(() => status = '请输入配对链接');
      return;
    }
    started = true;
    invite = code;
    input.clear();
    setState(() => pairing = false);
    try {
      final files = jsonDecode(await rootBundle.loadString('orca/mime.json')) as Map;
      final http = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      if (!current) {
        started = false;
        waitingForBinding = true;
        await http.close(force: true);
        return;
      }
      server = http;
      final origin = 'http://127.0.0.1:${http.port}';
      http.listen((req) async {
        final res = req.response;
        try {
          if (retired ||
              !mounted ||
              req.method != 'GET' ||
              req.headers.value('host') != '127.0.0.1:${http.port}')
            throw StateError('invalid');
          if (req.uri.path == '/wire/$key' &&
              req.headers.value('origin') == origin &&
              WebSocketTransformer.isUpgradeRequest(req)) {
            unawaited(relay(req));
            return;
          }
          final path = req.uri.path == '/' ? 'index.html' : req.uri.path.substring(1);
          if (!files.containsKey(path)) throw StateError('missing');
          res.headers.set(
            'Content-Security-Policy',
            "default-src 'self'; connect-src 'self' ws://127.0.0.1:${http.port}; style-src 'self' 'unsafe-inline'; img-src 'self' data: blob:; object-src 'none'; base-uri 'none'; frame-ancestors 'none'",
          );
          res.headers.contentType = ContentType.parse(files[path] as String);
          final data = await rootBundle.load('orca/$path');
          res.add(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
        } catch (_) {
          res.statusCode = 404;
        }
        await res.close();
      });
      final controller = WebViewController();
      await controller.setJavaScriptMode(JavaScriptMode.unrestricted);
      await controller.addJavaScriptChannel(
        'OrcaStatus',
        onMessageReceived: (m) {
          if (!current || !identical(page, controller)) return;
          if (m.message == 'connected') {
            if (!saved && saving == null) {
              saving = MobileCredentialStore.write(vault, invite)
                  .then<void>(
                    (_) {
                      saved = true;
                    },
                    onError: (Object _) {
                      if (current) setState(() => status = '已连接，配对未保存');
                    },
                  )
                  .whenComplete(() {
                    saving = null;
                  });
            }
            setState(() => status = 'VibeKits 中继');
          } else if (m.message == 'auth-failed' || m.message == 'invalid') {
            setState(() => status = '原版 Orca 配对未通过');
          } else if (m.message == 'bridge-fault') {
            setState(() => status = '原生桥启动失败');
          } else if (m.message == 'page-fault') {
            setState(() => status = '页面加载失败');
          } else {
            setState(() => status = '正在连接');
          }
        },
      );
      Future<void> attach() async {
        if (!mounted || retired || !identical(page, controller)) return;
        if (!current) {
          resumePage = attach;
          return;
        }
        try {
          final ready = await controller.runJavaScriptReturningResult("typeof window.startOrca==='function'");
          if (!mounted || retired || !identical(page, controller)) return;
          if (!current) {
            resumePage = attach;
            return;
          }
          if (ready.toString() != 'true') {
            setState(() => status = 'Orca 页面加载失败');
            return;
          }
          final config = jsonEncode({
            'device': device,
            'name': target.nickname,
            'key': key,
            'invite': invite,
          });
          await controller.runJavaScript(
            "try{window.startOrca($config)}catch(e){OrcaStatus.postMessage(e.message==='PAIRING_REQUIRED'?'invalid':'bridge-fault')}",
          );
        } catch (_) {
          if (current && identical(page, controller)) setState(() => status = '原生桥启动失败');
        }
      }

      await controller.setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (r) =>
              r.url.startsWith('$origin/') ? NavigationDecision.navigate : NavigationDecision.prevent,
          onPageFinished: (url) async {
            if (url == '$origin/') await attach();
          },
        ),
      );
      if (!current) {
        started = false;
        waitingForBinding = true;
        server = null;
        await http.close(force: true);
        return;
      }
      setState(() => page = controller);
      await controller.loadRequest(Uri.parse('$origin/'));
    } catch (_) {
      if (retired || !mounted) return;
      server?.close(force: true);
      server = null;
      setState(() {
        page = null;
        started = false;
        status = '启动失败，请重试';
      });
    }
  }

  Future<void> forget() async {
    if (forgetting || !current) return;
    final keyToDelete = vault;
    forgetting = true;
    try {
      // Finish this page's one pending save before deleting its own pairing.
      await saving;
      await MobileCredentialStore.delete(keyToDelete);
      if (mounted && !retired) widget.onBack(forget: true);
    } catch (_) {
      forgetting = false;
      if (mounted && !retired) setState(() => status = '解除配对失败，请重试');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      leading: BackButton(onPressed: () => widget.onBack(forget: pairing || retired)),
      title: Text(pairing ? '首次关联 Orca' : status),
      actions: [
        if (!started && !pairing && current && !restoring)
          IconButton(
            tooltip: '重新读取配对',
            icon: const Icon(Icons.refresh),
            onPressed: () => invite.isEmpty ? restore() : start(invite),
          ),
        if (!pairing && current)
          IconButton(tooltip: '解除本机保存的配对', icon: const Icon(Icons.link_off), onPressed: forget),
      ],
    ),
    body: SafeArea(
      child: pairing
          ? ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Text(widget.target.nickname, style: Theme.of(context).textTheme.headlineSmall),
                const Text('首次连接需验证原版 Orca 身份。在目标电脑的 Orca 共享设置中获取配对链接。网络仅使用 VibeKits 中继。'),
                TextField(
                  controller: input,
                  obscureText: true,
                  enableSuggestions: false,
                  autocorrect: false,
                  decoration: const InputDecoration(labelText: 'Orca 配对链接'),
                ),
                if (status != '正在连接') Text(status),
                FilledButton(onPressed: () => start(input.text.trim()), child: const Text('连接')),
              ],
            )
          : page == null
          ? Center(child: Text(status))
          : WebViewWidget(controller: page!),
    ),
  );
}
