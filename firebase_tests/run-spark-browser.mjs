// Serves only the compiled integration fixture on loopback for the lifetime of the test.
import './seed-spark-flutter.mjs';
import {createServer} from 'node:http';
import {spawn} from 'node:child_process';
import {mkdtemp,readFile,stat} from 'node:fs/promises';
import {tmpdir} from 'node:os';
import path from 'node:path';
import {fileURLToPath} from 'node:url';

const root=fileURLToPath(new URL('../.dart_tool/spark-web/',import.meta.url));
const types={'.js':'text/javascript','.mjs':'text/javascript','.json':'application/json','.wasm':'application/wasm','.html':'text/html','.png':'image/png','.css':'text/css'};
const server=createServer(async(req,res)=>{
  try{
    const pathname=decodeURIComponent(new URL(req.url,'http://localhost').pathname);
    const file=path.resolve(root,'.'+(pathname==='/'?'/index.html':pathname));
    if(!file.startsWith(root) || !(await stat(file)).isFile()){res.writeHead(404).end();return;}
    res.writeHead(200,{'Content-Type':types[path.extname(file)]??'application/octet-stream'}).end(await readFile(file));
  }catch{res.writeHead(404).end();}
});
await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve));
const url='http://127.0.0.1:'+server.address().port;
const profile=await mkdtemp(path.join(tmpdir(),'papikost-browser-'));
const chrome=spawn(process.env.CHROME_EXECUTABLE??'C:/Program Files/Google/Chrome/Application/chrome.exe',
  ['--headless=new','--disable-gpu','--disable-extensions','--no-first-run','--remote-debugging-port=0','--user-data-dir='+profile,url],{windowsHide:true,stdio:'ignore'});
let ws;
try{
  let port;
  for(let i=0;i<100&&!port;i++){
    await new Promise(resolve=>setTimeout(resolve,200));
    try{port=(await readFile(path.join(profile,'DevToolsActivePort'),'utf8')).split(/\r?\n/)[0];}catch{}
  }
  if(!port)throw Error('Chrome did not start');
  const tabs=await (await fetch('http://127.0.0.1:'+port+'/json/list')).json();
  const tab=tabs.find(t=>t.type==='page');
  if(!tab)throw Error('Test page missing');
  await new Promise((resolve,reject)=>{
    const timer=setTimeout(()=>reject(Error('Flutter workflow timeout')),120000);
    ws=new WebSocket(tab.webSocketDebuggerUrl);
    ws.onopen=()=>{
      ws.send(JSON.stringify({id:1,method:'Runtime.enable'}));
      ws.send(JSON.stringify({id:2,method:'Network.enable'}));
    };
    ws.onerror=()=>{clearTimeout(timer);reject(Error('Chrome connection failed'));};
    ws.onmessage=event=>{
      const m=JSON.parse(event.data);
      if(m.method==='Network.responseReceived' && m.params.response.url==='https://api.cloudinary.com/v1_1/u4uspioj/image/upload') console.log('Cloudinary unsigned upload HTTP',m.params.response.status);
      if(m.method==='Runtime.exceptionThrown'){
        clearTimeout(timer);reject(Error(m.params.exceptionDetails.exception?.description??'Flutter exception'));
      }
      if(m.method!=='Runtime.consoleAPICalled')return;
      const line=m.params.args.map(a=>a.value??'').join(' ');
      if(line.startsWith('SPARK_DEMO ')) console.log(line);
      if(line.includes('SPARK_WORKFLOW_PASSED')){clearTimeout(timer);resolve();}
      if(line.includes('SPARK_WORKFLOW_FAILED')){clearTimeout(timer);reject(Error(line));}
    };
  });
  console.log('PASS: Flutter Auth, lookup, shared booking, decisions, inventory and ticket.');
}finally{
  ws?.close();chrome.kill();server.closeAllConnections();server.close();
}
