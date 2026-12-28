const {chromium}=require('playwright')
const fs=require('fs'), http=require('http'),assert=require('node:assert/strict')
const root=process.env.W+'/source/orca/'
const types=JSON.parse(fs.readFileSync(root+'mime.json'))
const server=http.createServer((req,res)=>{
 const path=req.url==='/'?'index.html':req.url.slice(1)
 if(!Object.hasOwn(types,path)){res.writeHead(404);res.end();return}
 res.setHeader('Content-Type',types[path]);res.end(fs.readFileSync(root+path))
})
server.listen(0,'127.0.0.1',async()=>{
 let browser
 try {
 browser=await chromium.launch({executablePath:'/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',headless:true})
 const page=await browser.newPage({viewport:{width:400,height:800}})
 const errors=[],external=[]
 page.on('pageerror',e=>{errors.push(e.name);console.log(e.message.slice(0,130))})
 const url='http://127.0.0.1:'+server.address().port+'/'
 await page.route('**/*',route=>{if(route.request().url().startsWith(url))return route.continue();external.push(1);return route.abort()})
 await page.addInitScript(()=>{window.OrcaStatus={postMessage:()=>{}}})
 await page.goto(url)
 await page.evaluate(()=>{
 const offer={v:2,deviceToken:'local-test',endpoint:'ws://unused.invalid',publicKeyB64:btoa('x'.repeat(32)),scope:'mobile'}
 window.startOrca({invite:'orca://pair?code='+btoa(JSON.stringify(offer)).replace(/=+$/,''),key:'test',device:'test-mac',name:'QA'})
 })
 await page.waitForFunction(()=>document.documentElement.dataset.orcaWebEntry==='mounted',null,{timeout:5000})
 console.log('mounted',await page.evaluate(()=>location.pathname),errors.length,external.length)
 assert.equal(errors.length,0);assert.equal(external.length,0)
 }catch(e){console.error(e.message.slice(0,240));process.exitCode=1}finally{await browser?.close();server.close()}
})
