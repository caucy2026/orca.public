import os
from pathlib import Path
source=Path(os.environ['W'])/'source/lib'
def edit(name,match,update):
 p=source/name;s=p.read_text()
 assert s.count(match)==1,match
 p.write_text(s.replace(match,update))
edit('personal_account/mobile_app_session.dart','Duration networkCheckInterval=const Duration(milliseconds:500)','Duration networkCheckInterval=const Duration(milliseconds:180)')
edit('personal_account/mobile_app_session.dart','  void _onNetworkRouteChanged(){','  int orcaRouteRevision = 0;\n  void _onNetworkRouteChanged(){')
# The control reset cooldown must not suppress a second Wi-Fi/cellular switch.
edit('personal_account/mobile_app_session.dart', '''    final lastReset=_lastProactiveControlResetAt;
    if(lastReset!=null&&_now().difference(lastReset)<const Duration(seconds:1)){
      return;
    }
    _proactivelyResetControlAndPrewarm(retireControl:true);''', '''    final lastReset=_lastProactiveControlResetAt;
    if(lastReset!=null&&_now().difference(lastReset)<const Duration(seconds:1)){
      orcaRouteRevision++;
      notifyListeners();
      return;
    }
    _proactivelyResetControlAndPrewarm(retireControl:true);''')
edit('personal_account/mobile_app_session.dart','    _nudgeAllReconnects(prioritizeActive:true);\n  }\n  void _onExplicitUserReconnect()', '''    _nudgeAllReconnects(prioritizeActive:true);
    orcaRouteRevision++;
    notifyListeners();
    final view=_presentations;
    if(view!=null&&_presentationMatchesCandidate&&_authentication.maySend){
      unawaited(view.reconnectSelectedIfNeeded(isCurrent:()=>!_closed&&identical(_presentations,view)&&_presentationMatchesCandidate).catchError((Object _){}));
    }
  }
  void _onExplicitUserReconnect()''')
# A closed tab can still be waiting for the peer's FIFO priority slot.
# Recheck ownership immediately before dispatch, including after that wait.
for name in ('mobile_app_session','personal_companion_session'):
 edit('personal_account/'+name+'.dart','orcaCall(String device,String action,Map<String,Object?> args)async{',
      'orcaCall(String device,String action,Map<String,Object?> args,{bool Function()? isLive})async{')
edit('personal_account/mobile_app_session.dart','await views.orcaCall(device,action,args);',
     'await views.orcaCall(device,action,args,isLive:()=>valid()&&(isLive?.call()??true));')
edit('personal_account/personal_companion_session.dart',"    final key='orca-", """    bool live()=>identical(source,_codexDirectoryFor(device))&&
        source.transportAlive&&source.client.isCurrent()&&(isLive?.call()??true);
    if(!live()||!await wire.waitForPriorityCallSlot(timeout:const Duration(milliseconds:1200))){
      throw StateError('ORCA_RETIRED');
    }
    if(!live()){
      wire.releasePriorityCallSlot();
      throw StateError('ORCA_RETIRED');
    }
    final key='orca-""")

# The peer already owns cancellation and deadlines. A second shorter
# timer was discarding delivered encrypted frames on a busy Windows host.
edit('personal_account/personal_companion_session.dart', '''    final response=action=='send'?await request:await request.timeout(const Duration(milliseconds:1800),onTimeout:(){
      unawaited(wire.cancel(key).catchError((Object _){}));
      throw TimeoutException('ORCA_READ_TIMEOUT');
    });''', '    final response=await request;')
edit('peer/generated/original_mobile_peer_client.dart', "'session/prompt':30000,'session/list':35000", "'vibekitsOrca/mobile/read':20000,'vibekitsOrca/mobile/write':20000,'session/prompt':30000,'session/list':35000")

edit('personal_account/mobile_app_session.dart','  int orcaRouteRevision = 0;', '''  bool orcaBindingCurrent(PersonalAccountScope scope,PersonalDevice target){
    final c=_candidateCredential;
    if(_closed||_logoutUnknown||_authenticationRejectedFinal||c==null||
        c.serverId!=scope.serverId||c.accountId!=scope.accountId)return false;
    final d=devices.where((d)=>d.installationId==target.installationId).firstOrNull;
    if(d!=null)return d.bindingRevision==target.bindingRevision && d.collaborationEnabled;
    return !inventoryValid&&(directory.removedBindingRevision(target.installationId)??0)<target.bindingRevision;
  }
  int orcaRouteRevision = 0;''')

edit('personal_account/mobile_app_session.dart','  bool orcaBindingCurrent(','''  bool orcaRevoked(PersonalAccountScope scope,PersonalDevice target){
    final c=_candidateCredential;
    if(_closed||_logoutUnknown||_authenticationRejectedFinal||_name==null)return true;
    if(c!=null&&(c.serverId!=scope.serverId||c.accountId!=scope.accountId))return true;
    final d=devices.where((d)=>d.installationId==target.installationId).firstOrNull;
    if(d!=null)return d.bindingRevision!=target.bindingRevision||!d.collaborationEnabled;
    return (directory.removedBindingRevision(target.installationId)??0)>=target.bindingRevision;
  }
  bool orcaBindingCurrent(''')
