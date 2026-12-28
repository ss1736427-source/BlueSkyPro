// Offline integration: the exact bundled MapLibre, production elevation
// lifecycle and renderer, a synthetic flat 100 m DEM, and a 94 m higher line.
// No provider, credentials, operational route, or network beyond localhost.
import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import http from 'node:http';
import zlib from 'node:zlib';
import {spawn} from 'node:child_process';
import {fileURLToPath} from 'node:url';

const here=path.dirname(fileURLToPath(import.meta.url));
const dist=path.resolve(process.argv[2]||path.join(here,'../build/maplibre-npm/package/dist'));
const browser=process.argv[3]||'google-chrome';
const qml=fs.readFileSync(path.join(here,'../qml/MapTilerWebMap.qml'),'utf8');
const lines=qml.split('\n');
const start=lines.findIndex(l=>l.includes('"let elevatedRoute=[]'));
const end=lines.findIndex(l=>l.includes('"let localReplayMarker='));
assert.ok(start>=0&&end>start);
const production=lines.slice(start,end).concat(lines.filter(l=>l.includes('"window.blueskySetRouteElevation=function')))
    .map(l=>JSON.parse(l.trim().replace(/,$/,''))).join('\n');
const resources={
    '/maplibre-gl.mjs':fs.readFileSync(path.join(dist,'maplibre-gl.mjs')),
    '/maplibre-gl-worker.mjs':fs.readFileSync(path.join(dist,'maplibre-gl-worker.mjs')),
    '/maplibre-gl.css':fs.readFileSync(path.join(dist,'maplibre-gl.css')),
    '/RouteElevation.mjs':fs.readFileSync(path.join(here,'../qml/RouteElevation.mjs'))
};
function png(rgb) {
    const crc=bytes=>{let n=0xffffffff;for(const byte of bytes){n^=byte;for(let i=0;i<8;i++)n=(n>>>1)^((n&1)?0xedb88320:0);}return (n^0xffffffff)>>>0;};
    const chunk=(type,data)=>{const t=Buffer.from(type),header=Buffer.alloc(4),tail=Buffer.alloc(4);header.writeUInt32BE(data.length);tail.writeUInt32BE(crc(Buffer.concat([t,data])));return Buffer.concat([header,t,data,tail]);};
    const header=Buffer.alloc(13);header.writeUInt32BE(256,0);header.writeUInt32BE(256,4);header[8]=8;header[9]=2;
    const row=Buffer.alloc(1+256*3);for(let i=0;i<256;i++)row.set(rgb,1+i*3);
    return Buffer.concat([Buffer.from('89504e470d0a1a0a','hex'),chunk('IHDR',header),chunk('IDAT',zlib.deflateSync(Buffer.concat(Array(256).fill(row)))),chunk('IEND',Buffer.alloc(0))]);
}
// Mapbox Terrain-RGB: -10000 + (1*65536 + 138*256 + 136)*0.1 = 100 m.
const dem=png([1,138,136]),surface=png([18,35,38]);
const page=`<!doctype html><meta charset="utf-8"><link rel="stylesheet" href="/maplibre-gl.css">
<style>body{margin:0}#map{width:800px;height:600px}</style><div id="map"></div><div id="route-elevation-status"></div>
<script type="module">
import * as maplibregl from '/maplibre-gl.mjs';
import {routeElevationRenderer} from '/RouteElevation.mjs';
maplibregl.setWorkerUrl('/maplibre-gl-worker.mjs');
let terrainOn=true,routeDrag=null,routeTone='#55C9C7',finished=false;
const points=[[7.904,46.57],[7.916,46.57]];
let routeData={features:[{properties:{kind:'route'}}]};
const style={version:8,projection:{type:'mercator'},sources:{
 dem:{type:'raster-dem',tiles:[location.origin+'/dem/{z}/{x}/{y}.png'],tileSize:256,maxzoom:14,encoding:'mapbox'},
 surface:{type:'raster',tiles:[location.origin+'/surface/{z}/{x}/{y}.png'],tileSize:256,maxzoom:14},
 route:{type:'geojson',data:{type:'Feature',properties:{kind:'route'},geometry:{type:'LineString',coordinates:points}}}
},terrain:{source:'dem',exaggeration:1},layers:[
 {id:'surface',type:'raster',source:'surface',paint:{'raster-fade-duration':0}},
 {id:'bluesky-route-line',type:'line',source:'route',paint:{'line-color':'#FF3030','line-width':3,'line-opacity':1,'line-opacity-transition':{duration:0,delay:0}}}
]};
const done=async(result)=>{if(finished)return;finished=true;await fetch('/result',{method:'POST',body:JSON.stringify(result)});};
window.addEventListener('error',e=>done({ok:false,error:String(e.message).slice(0,500)}));
window.addEventListener('unhandledrejection',e=>done({ok:false,error:String(e.reason).slice(0,500)}));
const map=new maplibregl.Map({container:'map',style,center:[7.91,46.57],zoom:14,pitch:60,bearing:0,fadeDuration:0,attributionControl:false,canvasContextAttributes:{preserveDrawingBuffer:true,antialias:false}});
${production}
routeVersionForElevation='fixture-v1';routeKeyForElevation='fixture-key';
window.blueskySetRouteElevation({version:'fixture-v1',key:'fixture-key',mode:'ORIGINAL_PREVIEW',reason:'OK',points:points.map(p=>[...p,194])});
function inspect(){
 if(finished)return;
 const label=document.getElementById('route-elevation-status');
 if(!map.getTerrain()||!label.title.startsWith('DRAWN')||!map.isStyleLoaded())return;
 // Read the real WebGL framebuffer after a complete frame, not a mock draw.
 const src=map.getCanvas(),c=document.createElement('canvas');c.width=src.width;c.height=src.height;
 const ctx=c.getContext('2d',{willReadFrequently:true});ctx.drawImage(src,0,0);
 const pixels=ctx.getImageData(0,0,c.width,c.height).data;
 const red=[],blue=[];
 for(let y=0;y<c.height;y++)for(let x=Math.floor(c.width*.25);x<Math.floor(c.width*.75);x++){
   const i=4*(y*c.width+x),r=pixels[i],g=pixels[i+1],b=pixels[i+2];
   if(r>35&&r>1.6*g&&r>1.6*b)red.push(y);
   if(r>130&&g>170&&b>200&&b>r+30)blue.push(y);
 }
 const middle=a=>a.length?a[Math.floor(a.length/2)]:null;
 const delta=red.length&&blue.length?middle(red)-middle(blue):null;
 done({ok:red.length>10&&blue.length>10&&delta>=5,redPixels:red.length,bluePixels:blue.length,verticalSeparationPx:delta,status:label.title});
}
map.on('idle',()=>requestAnimationFrame(()=>{map.once('render',inspect);map.triggerRepaint();}));
setTimeout(()=>done({ok:false,error:'Timed out before elevated draw',status:document.getElementById('route-elevation-status').title}),25000);
</script>`;
let resolveResult;
const result=new Promise(resolve=>{resolveResult=resolve});
const server=http.createServer((req,res)=>{
    const p=new URL(req.url,'http://localhost').pathname;
    if(p==='/result'&&req.method==='POST'){let s='';req.on('data',c=>s+=c);req.on('end',()=>{res.end('ok');try{resolveResult(JSON.parse(s));}catch(e){resolveResult({ok:false,error:'Invalid result'});}});return;}
    if(p==='/'){res.writeHead(200,{'Content-Type':'text/html; charset=utf-8'});res.end(page);return;}
    if(resources[p]){res.writeHead(200,{'Content-Type':p.endsWith('.css')?'text/css':'application/javascript'});res.end(resources[p]);return;}
    if(/^\/(dem|surface)\/\d+\/\d+\/\d+\.png$/.test(p)){res.writeHead(200,{'Content-Type':'image/png'});res.end(p.startsWith('/dem/')?dem:surface);return;}
    res.writeHead(404);res.end();
});
await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve));
const profile=fs.mkdtempSync(path.join(os.tmpdir(),'bluesky-webgl-'));
let child,timeout,stderr='';
try{
    child=spawn(browser,['--headless','--no-sandbox','--disable-dev-shm-usage','--use-angle=swiftshader','--enable-unsafe-swiftshader','--disable-background-networking','--no-first-run',`--user-data-dir=${profile}`,'--window-size=900,700',`http://127.0.0.1:${server.address().port}/`],{stdio:['ignore','ignore','pipe']});
    child.stderr.on('data',b=>{stderr=(stderr+b.toString()).slice(-3000)});
    child.on('error',e=>resolveResult({ok:false,error:e.message}));
    child.on('exit',(code,signal)=>resolveResult({ok:false,error:`Browser exited: ${code}/${signal}`}));
    timeout=setTimeout(()=>resolveResult({ok:false,error:'Browser test timed out'}),45000);
    const outcome=await result;
    console.log('Route elevation real WebGL:',JSON.stringify(outcome));
    if(!outcome.ok)console.error(stderr);
    assert.equal(outcome.ok,true,'The elevated route must produce visible pixels above the ground projection');
}finally{
    clearTimeout(timeout);
    if(child&&!child.killed){const exited=new Promise(resolve=>child.once('exit',resolve));child.kill();await Promise.race([exited,new Promise(resolve=>setTimeout(resolve,1500))]);}
    server.closeAllConnections();
    server.close();
    fs.rmSync(profile,{recursive:true,force:true,maxRetries:3});
}
