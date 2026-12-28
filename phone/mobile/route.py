import os
from pathlib import Path
source=Path(os.environ['W'])/'source/lib'
def edit(name,match,update):
 p=source/name;s=p.read_text()
 assert s.count(match)==1,match
 p.write_text(s.replace(match,update))
edit('main.dart','postControlPriorityHeadStart:const Duration(milliseconds:450)','postControlPriorityHeadStart:const Duration(milliseconds:900)')
edit('personal_account/mobile_app_session.dart','Duration networkCheckInterval=const Duration(milliseconds:500)','Duration networkCheckInterval=const Duration(milliseconds:180)')
edit('personal_account/mobile_app_session.dart','  void _onNetworkRouteChanged(){','  int orcaRouteRevision = 0;\n  void _onNetworkRouteChanged(){')
edit('personal_account/mobile_app_session.dart','    _nudgeAllReconnects(prioritizeActive:true);\n  }\n  void _onExplicitUserReconnect()', '''    _nudgeAllReconnects(prioritizeActive:true);
    orcaRouteRevision++;
    notifyListeners();
    final view=_presentations;
    if(view!=null&&_presentationMatchesCandidate&&_authentication.maySend){
      unawaited(view.reconnectSelectedIfNeeded(isCurrent:()=>!_closed&&identical(_presentations,view)&&_presentationMatchesCandidate).catchError((Object _){}));
    }
  }
  void _onExplicitUserReconnect()''')
edit('personal_account/personal_companion_session.dart',"    final key='orca-", """    if(!await wire.waitForPriorityCallSlot(timeout:const Duration(seconds:3))||
        !identical(source,_codexDirectoryFor(device))||!source.transportAlive)throw StateError('ORCA_RETIRED');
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
