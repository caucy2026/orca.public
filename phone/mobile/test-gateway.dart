import 'dart:io';
import 'dart:convert';
import 'dart:async';
import 'channel.dart';
Future<void> main() async {
 final http=await HttpServer.bind(InternetAddress.loopbackIPv4,0);
 print(http.port);
 stdin.listen((_) {},onDone:()=>exit(0));
 await for(final req in http){
   if(req.headers.value('x-qa')!=Platform.environment['TEST_NONCE']){req.response.statusCode=403;await req.response.close();continue;}
   final c=OrcaMobileChannel();
   final h=await c.open((){});
   final ws=await WebSocketTransformer.upgrade(req);
   int seq=0;
   Future<void> read()async{
     while(ws.readyState==WebSocket.open){
       final r=await c.call('read',h,(){});
       for(final f in r['frames'] as List){ws.add(f['binary']==true?base64.decode(f['data']):f['data']);}
     }
   }
   Future<void> write()async{
     await for(final f in ws){
       await c.call('write',{...h,'seq':seq++,'binary':f is! String,'data':f is String?f:base64.encode(f)},(){});
     }
   }
   try{await Future.any([read(),write()]);}catch(e){print(e.runtimeType);}
   finally{c.close();await ws.close();}
 }
}
