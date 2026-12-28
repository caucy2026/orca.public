const {chromium}=require('playwright')
const fs=require('fs'),http=require('http'),assert=require('node:assert/strict'),cp=require('node:child_process')
const {W}=process.env
const {WebSocketServer,WebSocket}=require(W+'/deps/node_modules/ws')
const root=W+'/source/orca/'
const types=JSON.parse(fs.readFileSync(root+'mime.json'))
const offer=JSON.parse(cp.execFileSync('orca',['pair','--mobile','--address','127.0.0.1','--environment','local','--json'],{cwd:W+'/lab/root',env:{...process.env,ORCA_USER_DATA_PATH:W+'/lab/profile'}})).result
assert.equal(offer.endpoint,'ws://127.0.0.1:26768')
const server=http.createServer((req,res)=>{
 const path=req.url==='/'?'index.html':req.url.slice(1)
 if(!Object.hasOwn(types,path)){res.writeHead(404);res.end();return}
 res.setHeader('Content-Type',types[path]);res.end(fs.readFileSync(root+path))
})
const proxy=new WebSocketServer({noServer:true})
let sent=0,received=0
server.on('upgrade',(req,s,h)=>{
 if(req.url!='/wire/'+nonce||req.headers.origin!=='http://127.0.0.1:'+server.address().port)return s.destroy()
 const target=new WebSocket('ws://127.0.0.1:'+process.env.TEST_PORT,{headers:{'x-qa':process.env.TEST_NONCE}})
 target.on('error',()=>s.destroy())
 target.on('open',()=>proxy.handleUpgrade(req,s,h,client=>{
   client.on('message',(b,binary)=>{sent++;target.send(b,{binary})})
   target.on('message',(b,binary)=>{received++;client.send(b,{binary})})
   target.on('close',()=>client.close());client.on('close',()=>target.close())
 }))
})
const nonce=require('node:crypto').randomUUID()
server.listen(0,'127.0.0.1',async()=>{
 let browser
 try {
 browser=await chromium.launch({executablePath:'/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',headless:true})
 const page=await browser.newPage({viewport:{width:400,height:800}})
 page.on('pageerror',e=>console.log(e.name,e.message.replace(/[a-zA-Z0-9_/-]{15,}/g,'...').slice(0,75)))
 const url='http://127.0.0.1:'+server.address().port+'/'
 await page.route('**/*',route=>route.request().url().startsWith(url)?route.continue():route.abort())
 await page.addInitScript(()=>{window.states=[];window.OrcaStatus={postMessage:v=>window.states.push(v)}})
 await page.goto(url)
 await page.evaluate(c=>window.startOrca(c),{invite:offer.pairingUrl,key:nonce,device:'test-mac',name:'QA'})
 await page.evaluate(()=>{window.d=[]; const tx=orcaBridge.postMessage,rx=orcaBridge.onmessage;orcaBridge.postMessage=s=>{const r=JSON.parse(s);if(r.method)window.d.push([r.type,r.method]);tx(s)};orcaBridge.onmessage=e=>{const r=JSON.parse(e.data);if(r.type==='error'||r.payload?.ok===false)window.d.push([r.type,r.payload?.error?.code,r.error?.name]);rx(e)}})
 await page.waitForTimeout(1700)
 await page.locator('[aria-label^="OrcaQA,"]').first().click({timeout:1700});await page.waitForTimeout(850)
 await page.waitForTimeout(700)
 await page.locator('[aria-label="1 个标签页"]').last().click({timeout:1700});await page.waitForTimeout(500)

 await page.getByText('文件',{exact:true}).first().click({timeout:1500});await page.waitForTimeout(850);
 await page.getByText('acceptance.txt',{exact:true}).last().click({timeout:1500});await page.waitForTimeout(900);assert((await page.evaluate(()=>document.body.innerText)).includes('Orca scoped file test'));console.log('Dart gateway: real file read PASS')
 assert(await page.evaluate(()=>window.states.at(-1)==='connected'&&document.documentElement.dataset.orcaWebEntry==='mounted'))
 const before=await page.evaluate(()=>location.pathname)
 for(let i=0;i<3;i++){
  const start=Date.now()
  const count=await page.evaluate(()=>window.states.filter(s=>s==='connected').length)
  for(const c of proxy.clients)c.terminate()
  await page.evaluate(()=>window.orcaNetworkChanged())
  await page.waitForFunction(n=>window.states.filter(s=>s==='connected').length>n,count,{timeout:8000})
  assert.equal(await page.evaluate(()=>location.pathname),before)
  console.log('local reconnect',i,Date.now()-start)
 }
 }catch(e){console.error(e.name,e.message.replace(/[a-zA-Z0-9_/-]{15,}/g,'...').slice(0,130));process.exitCode=1}finally{await browser?.close();proxy.close();server.close()}
})
