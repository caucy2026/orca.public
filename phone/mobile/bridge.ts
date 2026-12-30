import 'core-js/stable/array/find-last-index'
import 'core-js/stable/array/find-last'
import 'core-js/stable/array/at'
import 'core-js/stable/string/at'
import 'core-js/stable/object/has-own'
import 'core-js/stable/structured-clone'
import 'core-js/stable/array/to-sorted'
import 'core-js/stable/array/to-reversed'
import { clientIdForStoredToken } from 'orca/mobile/src/host-credentials/mobile-device-key'
import { DirectRpcClient } from 'orca/mobile/src/transport/rpc/direct-rpc-client'
import { createBridgeHost } from 'orca/mobile/src/mobile-web-shell/host-bridge/bridge-host'
import { parsePairingCode } from 'orca/src/shared/remote-runtime/pairing/pairing'
import manifest from 'mobile-manifest'
import {createRouteRecovery} from './route-recovery.mjs'
const no = () => {}
let client, bridge
const recovery=createRouteRecovery({
  state:()=>client?.getState(),
  hidden:()=>document.hidden,
  wake:()=>client?.notifyForeground('focus')
})
const channel = {onmessage:null,postMessage:(s:string)=>bridge?.receive(s)}
globalThis.orcaBridge=channel
globalThis.startOrca=(config)=>{
  if(bridge) return
  const link=/^orca:\/\/pair\/?[?#](?:code=)?([A-Za-z0-9_-]+)$/.exec(config.invite)
  const offer=parsePairingCode(link ? link[1] : config.invite)
  if(!offer?.deviceToken || !offer.publicKeyB64) throw Error('PAIRING_REQUIRED')
  const hostId=config.device
  const endpoint='ws://'+location.host+'/wire/'+config.key
  client=new DirectRpcClient(endpoint,offer.deviceToken,offer.publicKeyB64,{hostId,
    onStateChange:(state)=>{recovery.stateChanged(state);globalThis.OrcaStatus.postMessage(state)}})
  const grants=Array.from(new Set(manifest.routes.flatMap(r=>r.grants)))
  bridge=createBridgeHost({
    client,sessionEstablished:false,sessionId:Array.from(crypto.getRandomValues(new Uint8Array(16)),x=>x.toString(16).padStart(2,"0")).join(""),buildId:manifest.buildId,
    route:{pathname:'/h/'+encodeURIComponent(hostId)},pageRoutes:manifest.routes.map(r=>r.pathname),
    routeGrants:grants,host:{id:hostId,name:config.name,endpoint:'vibekits://relay',lastConnected:0},
    readClientIdentity:()=>client.getAuthenticatedDeviceKeyId?.() ?? clientIdForStoredToken(offer.deviceToken),readStorage:()=>({storage:{},storageOversize:[]}),
    post:async data=>channel.onmessage?.({data}),
    onStorageWrite:no,onNavigate:href=>{
      const u=new URL(href,location.href)
      if(u.origin===location.origin && u.pathname.startsWith('/h/'+encodeURIComponent(hostId)+'/'))
        bridge.publishRoute({pathname:u.pathname,params:Object.fromEntries(u.searchParams)})
    },
    serveNativeVerb:async()=>{throw Error('NATIVE_FEATURE_UNAVAILABLE')},
    onExternalLink:no,onHaptic:no,onNavigateBack:()=>{history.back();return 'handled'},
    onPageFault:()=>globalThis.OrcaStatus.postMessage('page-fault'),
    onPageReady:no,onPagePainted:no,onPageBackClaim:no,onPageLocation:no
  })
}
addEventListener('pagehide',()=>{recovery.stop();bridge?.dispose();client?.close()})
globalThis.orcaNetworkChanged=()=>{
  if(!client)return
  recovery.changed()
  if(client.getState()!=='reconnecting')client.notifyForeground('network-change')
}
addEventListener('online',globalThis.orcaNetworkChanged)
addEventListener('visibilitychange',()=>{if(document.hidden)recovery.stop();else client?.notifyForeground('app-resume')})
