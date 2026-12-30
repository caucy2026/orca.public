from pathlib import Path
import os,json,hashlib,zipfile,shutil,re,subprocess,sys
W,O,X,M=[Path(os.environ[k]) for k in ('W','O','X','M')]
p=W/'source'
assert p.resolve().parent==W and W.parent.name=='kemi-build-cache'
assert json.load(open(W/'inputs.json'))['commit']==os.environ['ORCA_MOBILE_REF']
subprocess.run(['node',O/'stage-mobile.mjs',M,p/'orca'],check=True)
shutil.copy(W/'bridge.js',p/'orca/bridge.js')
html=p/'orca/index.html'
assert html.read_text().count('<div id="root">')==1, 'mobile root missing'
html.write_text(html.read_text().replace('<div id="root">','<script src="/bridge.js"></script><div id="root">'))
types=p/'orca/mime.json'
types.write_text(json.dumps({**json.loads(types.read_text()),'bridge.js':'text/javascript'}))
def edit(f,old,new):
 f=p/f;s=f.read_text();assert s.count(old)==1,(f,old);f.write_text(s.replace(old,new))
edit('pubspec.yaml','version: 0.1.0+755','version: 1.4.323+5')
edit('pubspec.yaml','  assets:\n','  assets:\n    - orca/\n    - orca/assets/\n    - orca/catalogs/\n')
bundle=json.load(open(O/'AppScope/app.json5'))['app']['bundleName']
assert bundle not in ('com.newlinksz.vibekits.mobile','com.newlinksz.vibekits.invitetest')
edit('lib/account/installed_app_info.dart','com.newlinksz.vibekits.mobile',bundle)
edit('lib/personal_account/personal_companion_session.dart',"{'list','read','send'}.contains(action)","{'mobile/open','mobile/close','mobile/read','mobile/write'}.contains(action)")
edit('lib/personal_account/personal_companion_session.dart',"final route=await wire.peer.orcaTransport();","final route=await wire.peer.orcaTransport();if(route!='relay')throw StateError('ORCA_RELAY_REQUIRED');")
f=p/'lib/main.dart'
marker='  @override Widget build(BuildContext context)=>Directionality'
s=f.read_text()
assert s.count(marker)==1,'unexpected mobile root'
s=s.split(marker)[0]
s=s.replace("import 'presentation/companion_app.dart';","")
f.write_text("import 'orca_host.dart';\n"+s+"""  @override Widget build(BuildContext context)=>MaterialApp(
  title:'Orca',debugShowCheckedModeBanner:false,
  theme:ThemeData.dark(useMaterial3:true),home:OrcaHome(session));
}
""")
shutil.copy(O/'mobile/host.dart',p/'lib/orca_host.dart')
edit('lib/diagnostics/mobile_flight_recorder.dart','0.1.0+755','1.4.323+5')

if __name__=='__main__':
    for a in ['AppScope','entry/src/main']:
     prefix='ohos/'+a+'/resources/base/'
     edit(prefix+'element/string.json','vibekits(手机版)','Orca')
     icon=p/(prefix+'media/'+('app_icon' if a=='AppScope' else 'icon')+'.png')
     icon.unlink()
     shutil.copy(O/'AppScope/resources/base/media/icon.svg',icon.with_suffix('.svg'))
    f=p/'ohos/AppScope/app.json5';v=json.loads(f.read_text());v['app'].update(bundleName=bundle,versionCode=5,versionName='1.4.323');f.write_text(json.dumps(v))
    f=p/'ohos/entry/src/main/ets/platform/CompanionCredentialPlugin.ets'
    f.write_text(f.read_text().replace('vibekits.companion.credentials.v1.','orca.mobile.credentials.v1.'))
    edit('ohos/entry/src/main/ets/platform/CompanionPlatform.ets',"this.peer = new CompanionPeer(this.context.filesDir + '/account-peer-native');","""const peerBase = this.context.filesDir + '/orca-mobile-v1';
        if (!fileIo.accessSync(peerBase)) { fileIo.mkdirSync(peerBase, true); }
        this.peer = new CompanionPeer(peerBase + '/account-peer-native');""")
    native=p/'ohos/entry/libs/arm64-v8a';native.mkdir(parents=True)
    for name,digest in json.load(open(X/'ohos/native.json')).items():
     if name=='liblibrustdesk.so':assert digest==(O/'mobile/native.sha256').read_text().strip()
     raw=(X/'ohos'/name).read_bytes()
     assert hashlib.sha256(raw).hexdigest()==digest
     (native/name).write_bytes(raw)
    sys.path.insert(0,str(p/'tool'))
    from mobile_native_component_inputs import verify_native_cluster
    verify_native_cluster(native/'liblibrustdesk.so',X/'source/client/res/production-cluster-defines.json')
