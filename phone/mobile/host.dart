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
  const OrcaHome(this.session,{super.key});
  @override State<OrcaHome> createState()=>_Home();
}
class _Home extends State<OrcaHome>{
  MobileAppSession get session=>widget.session;
  OrcaHost? recent;
  bool visible=false;
  int intent=0;
  Timer? expiry;
  void back({bool forget=false}){
    if(!mounted)return;
    intent++;
    FocusManager.instance.primaryFocus?.unfocus();
    setState((){visible=false;if(forget)recent=null;});
    expiry?.cancel();
    if(recent!=null)expiry=Timer(const Duration(seconds:90),(){
      if(mounted&&!visible)setState(()=>recent=null);
    });
  }
  @override void dispose(){expiry?.cancel();super.dispose();}
  @override Widget build(BuildContext context)=>ListenableBuilder(listenable:session,builder:(context,_) {
    final signed=session.accountName!=null;
    final hosts=session.devices.where((d)=>d.type==CollaborationDeviceType.mac || d.type==CollaborationDeviceType.windows);
    final cached=recent;
    final usable=signed&&cached!=null&&!session.orcaRevoked(cached.scope,cached.target);
    final home=Scaffold(appBar:AppBar(title:const Text('Orca'),actions:[if(signed) IconButton(tooltip:'退出登录',icon:const Icon(Icons.logout),onPressed:(){back(forget:true);unawaited(session.logout());})]),
      body:SafeArea(child:ListView(padding:const EdgeInsets.all(20),children:[
        Text(signed?'我的电脑':'连接你的电脑',style:Theme.of(context).textTheme.headlineMedium),
        const SizedBox(height:12),
        if(!signed) FilledButton(onPressed:session.platformConfirmed?()=>session.login(context):null,child:const Text('使用 VibeKits 账号登录')),
        if(signed&&hosts.isEmpty)const Text('暂未发现电脑，请确认电脑已登录同一账号。'),
        for(final d in hosts)Card(child:ListTile(title:Text(d.nickname),leading:const Icon(Icons.computer),
          subtitle:Text(d.canSelect?'在线 · VibeKits 中继':'离线'),enabled:d.canSelect,
          onTap:()async{
            try {
              final ticket=++intent;
              if(usable&&cached.target.installationId==d.installationId&&
                 session.orcaBindingCurrent(cached.scope,d)&&session.selectedDeviceId==d.installationId){
                expiry?.cancel();
                setState(()=>visible=true);
                return;
              }
              await session.selectDevice(d);
              if(ticket!=intent)return;
              if(!context.mounted)return;
              final scope=session.conversationScope;
              if(scope==null||session.selectedDeviceId!=d.installationId)throw StateError('offline');
              expiry?.cancel();
              setState((){
                recent=OrcaHost(session,d,scope,onBack:back,key:UniqueKey());
                visible=true;
              });
            }catch(_){if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('电脑还未就绪，请稍后重试')));}
          }))
      ])));
    return PopScope(canPop:!visible||!usable,onPopInvokedWithResult:(didPop,result){
      if(!didPop&&visible)back();
    },child:IndexedStack(index:visible&&usable?1:0,children:[home,if(usable)cached]));
  });
}

class OrcaHost extends StatefulWidget {
  final MobileAppSession session;
  final PersonalDevice target;
  final PersonalAccountScope scope;
  final void Function({bool forget}) onBack;
  const OrcaHost(this.session,this.target,this.scope,{required this.onBack,super.key});
  @override State<OrcaHost> createState()=>_Host();
}

class _Host extends State<OrcaHost>{
  late final s=widget.session;
  late final device=widget.target.installationId;
  late final vault='orca.pair.'+sha256.convert(utf8.encode(jsonEncode([widget.scope.serverId,widget.scope.accountId,device,widget.target.bindingRevision]))).toString();
  final input=TextEditingController();
  final key=base64Url.encode(List.generate(32,(_)=>Random.secure().nextInt(256)));
  HttpServer? server;
  WebViewController? page;
  WebSocket? active;
  bool retired=false, pairing=false, started=false;
  String status='正在连接';
  String invite='';
  bool get current=>!retired&&mounted&&s.orcaBindingCurrent(widget.scope,widget.target);
  late int revision=s.orcaRouteRevision;
  void changed(){
    if(!mounted||retired)return;

    if(current&&s.orcaRouteRevision!=revision){
      revision=s.orcaRouteRevision;
      final old=active;
      active=null;
      unawaited(old?.close());
      unawaited(page?.runJavaScript('window.orcaNetworkChanged?.()').catchError((Object _){}));
    }
    if(!current&&!retired&&s.orcaRevoked(widget.scope,widget.target)){stop();if(mounted)setState((){pairing=false;page=null;status='设备或账号已变更，请返回';});}}
  void stop(){retired=true;invite='';active?.close();server?.close(force:true);}
  @override void initState(){super.initState();revision=s.orcaRouteRevision;s.addListener(changed);unawaited(restore());}
  @override void dispose(){s.removeListener(changed);stop();input.dispose();super.dispose();}
  Future<void> restore()async{
    final code=await MobileCredentialStore.read(vault).catchError((_)=>null);
    if(!current)return;
    if(code==null){setState(()=>pairing=true);return;}
    await start(code);
  }
  Future<Map<String,dynamic>> call(String method,Map<String,Object?> args)async{
    if(!current)throw StateError('retired');
    final clock=Stopwatch()..start();
    try{
      final r=await s.orcaCall(device,'mobile/$method',args);
      if((method!='open'&&!current)||r['transport']!='relay')throw StateError('route');
      if(kDebugMode && (method=='open'||clock.elapsedMilliseconds>1500)){
        debugPrint('Orca relay $method success ${clock.elapsedMilliseconds}ms');
      }
      return r;
    }catch(e){
      if(kDebugMode)debugPrint('Orca relay $method failed ${clock.elapsedMilliseconds}ms ${e.runtimeType}');
      rethrow;
    }
  }
  bool opening=false;
  Future<void> relay(HttpRequest req)async{
    if(!current||active!=null||opening){
      req.response.statusCode=HttpStatus.serviceUnavailable;
      await req.response.close();return;
    }
    final generation=revision;
    opening=true;
    final scope=widget.scope;
    final target=widget.target;
    String? id;
    WebSocket? upgraded;
    try{
      // The original Orca handshake clock starts when the WebView socket
      // opens. Establish the authenticated desktop route before starting it.
      final opened=await call('open',{});
      id=opened['id'] as String;
      final handle=id;
      if(!current||generation!=s.orcaRouteRevision)return;
      final ws=await WebSocketTransformer.upgrade(req);
      upgraded=ws;
      if(!current||generation!=s.orcaRouteRevision)return;
      active=ws;
      opening=false;
      final hello=Completer<void>();
      int seq=0;
      Future<void> read()async{
        await hello.future.timeout(const Duration(seconds:10));
        while(current&&identical(active,ws)&&ws.readyState==WebSocket.open){
          final r=await call('read',{'id':handle});
          if(!identical(active,ws))return;
          for(final f in r['frames'] as List){
            ws.add(f['binary']==true?base64Decode(f['data'] as String):f['data'] as String);
          }
        }
      }
      Future<void> write()async{
        await for(final f in ws){
          if(!current||!identical(ws,active))return;
          final r=await call('write',{'id':handle,'seq':seq,'binary':f is! String,'data':f is String?f:base64Encode(f as List<int>)});
          if(r['accepted']!=seq++)throw StateError('unconfirmed');
          if(!hello.isCompleted)hello.complete();
        }
      }
      await Future.any([write(),read()]);
    }catch(e){
      final reason=e is StateError && RegExp(r'^[A-Z_]{3,52}$').hasMatch(e.message)?e.message:e.runtimeType.toString();
      debugPrint('Orca transport ended: $reason');
      if(current)setState(()=>status=e is TimeoutException?'中继读取超时':e is StateError && e.message=='ORCA_RELAY_REQUIRED'?'正在等待自有中继':'正在恢复中继连接');}
    finally{
      if(upgraded==null){
        opening=false;
        try{req.response.statusCode=503;await req.response.close();}catch(_){}
      }else{
        if(identical(upgraded,active))active=null;
        if(active==null)opening=false;
        unawaited(upgraded.close());
      }
      // Disposal retires the page before the pending read finishes. Release
      // only this handle on its original authenticated device binding.
      if(id!=null){
        try{
          if(s.orcaBindingCurrent(scope,target)){
            await s.orcaCall(device,'mobile/close',{'id':id});
          }
        }catch(_){/* The gateway also bounds abandoned handles by idle time. */}
      }
    }
  }
  Future<void> start(String code)async{
    if(started)return;
    if(!current){changed();if(mounted&&!retired)setState(()=>status='正在恢复账号，请稍后重试');return;}
    if(code.isEmpty){setState(()=>status='请输入配对链接');return;}
    started=true;invite=code;input.clear();
    setState(()=>pairing=false);
    try{
      final files=jsonDecode(await rootBundle.loadString('orca/mime.json')) as Map;
      final http=await HttpServer.bind(InternetAddress.loopbackIPv4,0);
      if(!current){await http.close(force:true);return;}
      server=http;
      final origin='http://127.0.0.1:${http.port}';
      http.listen((req) async{
        final res=req.response;
        try{
          if(retired||!mounted||req.method!='GET'||req.headers.value('host')!='127.0.0.1:${http.port}')throw StateError('invalid');
          if(req.uri.path=='/wire/$key'&&req.headers.value('origin')==origin&&WebSocketTransformer.isUpgradeRequest(req)){
            unawaited(relay(req));return;
          }
          final path=req.uri.path=='/'?'index.html':req.uri.path.substring(1);
          if(!files.containsKey(path))throw StateError('missing');
          res.headers.set('Content-Security-Policy',"default-src 'self'; connect-src 'self' ws://127.0.0.1:${http.port}; style-src 'self' 'unsafe-inline'; img-src 'self' data: blob:; object-src 'none'; base-uri 'none'; frame-ancestors 'none'");
          res.headers.contentType=ContentType.parse(files[path] as String);
          final data=await rootBundle.load('orca/$path');
          res.add(data.buffer.asUint8List(data.offsetInBytes,data.lengthInBytes));
        }catch(_){res.statusCode=404;}
        await res.close();
      });
      final controller=WebViewController();
      await controller.setJavaScriptMode(JavaScriptMode.unrestricted);
      await controller.addJavaScriptChannel('OrcaStatus',onMessageReceived:(m){
        if(!current)return;
        if(m.message=='connected'){
          unawaited(MobileCredentialStore.write(vault,invite).catchError((_){}));
          setState(()=>status='VibeKits 中继');
        }else if(m.message=='auth-failed'||m.message=='invalid'){
          setState(()=>status='原版 Orca 配对未通过');
        }else if(m.message=='bridge-fault'){setState(()=>status='原生桥启动失败');}else if(m.message=='page-fault'){setState(()=>status='页面加载失败');}
        else{setState(()=>status='正在连接');}
      });
      await controller.setNavigationDelegate(NavigationDelegate(
        onNavigationRequest:(r)=>r.url.startsWith('$origin/')?NavigationDecision.navigate:NavigationDecision.prevent,
        onPageFinished:(url)async{
          if(!current||url!='$origin/')return;
          final ready=await controller.runJavaScriptReturningResult("typeof window.startOrca==='function'");
          if(ready.toString()!='true'){if(current)setState(()=>status='Orca 页面加载失败');return;}
          final config=jsonEncode({'device':device,'name':widget.target.nickname,'key':key,'invite':invite});
          await controller.runJavaScript("try{window.startOrca($config)}catch(e){OrcaStatus.postMessage(e.message==='PAIRING_REQUIRED'?'invalid':'bridge-fault')}");
        }));
      if(!current)return;
      setState(()=>page=controller);
      await controller.loadRequest(Uri.parse('$origin/'));
    }catch(_){if(current)setState(()=>status='启动失败，请返回后重试');}
  }
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(leading:BackButton(onPressed:()=>widget.onBack(forget:pairing||retired)),title:Text(pairing?'首次关联 Orca':status),actions:[
    if(!pairing&&current) IconButton(tooltip:'解除本机保存的配对',icon:const Icon(Icons.link_off),onPressed:()async{
      await MobileCredentialStore.delete(vault);if(mounted)widget.onBack(forget:true);
    })]),body:SafeArea(child:pairing?ListView(padding:const EdgeInsets.all(20),children:[
      Text(widget.target.nickname,style:Theme.of(context).textTheme.headlineSmall),
      const Text('首次连接需验证原版 Orca 身份。在目标电脑的 Orca 共享设置中获取配对链接。网络仅使用 VibeKits 中继。'),
      TextField(controller:input,obscureText:true,enableSuggestions:false,autocorrect:false,decoration:const InputDecoration(labelText:'Orca 配对链接')),
      if(status!='正在连接')Text(status),
      FilledButton(onPressed:()=>start(input.text.trim()),child:const Text('连接'))
    ]):page==null?Center(child:Text(status)):WebViewWidget(controller:page!)));
}
