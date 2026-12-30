#!/bin/sh
set -eu
cat parts/* > archive.zip
mkdir -p public
unzip -q archive.zip -d public
mv public/index.html public/game.html
cat > public/index.html <<'EOF'
<!doctype html><html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1,viewport-fit=cover"><title>Case Archive</title><style>body{margin:0;background:#0b0d13;color:#ddd;display:grid;place-items:center;height:100dvh;font:16px system-ui}main{text-align:center;padding:20px}button{padding:15px;font:inherit;background:#982626;color:white;border:0}</style></head><body><main><h1>CASE ARCHIVE</h1><p id="status">Preparing evidence vault…</p><button hidden id="retry" onclick="location.reload()">Retry</button></main><script>(async()=>{try{if(!crossOriginIsolated){if(!('serviceWorker'in navigator))throw Error('This browser does not support the game runtime.');await navigator.serviceWorker.register('./coi.js');await navigator.serviceWorker.ready;if(!navigator.serviceWorker.controller)await new Promise((resolve,reject)=>{navigator.serviceWorker.addEventListener('controllerchange',resolve,{once:true});setTimeout(()=>reject(Error('Reload to start the game.')),12000)});}location.replace('./game.html')}catch(e){document.getElementById('status').textContent=e.message;document.getElementById('retry').hidden=false}})();</script></body></html>
EOF
cat > public/coi.js <<'EOF'
self.addEventListener('install',()=>self.skipWaiting());
self.addEventListener('activate',event=>event.waitUntil(self.clients.claim()));
self.addEventListener('fetch',event=>{if(event.request.cache==='only-if-cached'&&event.request.mode!=='same-origin')return;event.respondWith(fetch(event.request).then(response=>{if(!response||response.status===0)return response;const headers=new Headers(response.headers);headers.set('Cross-Origin-Opener-Policy','same-origin');headers.set('Cross-Origin-Embedder-Policy','require-corp');headers.set('Cross-Origin-Resource-Policy','same-origin');return new Response(response.body,{status:response.status,statusText:response.statusText,headers})}))});
EOF
rm -f public/serve.py public/README.txt public/vercel.json
