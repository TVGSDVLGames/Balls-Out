#!/bin/sh
set -eu
cat parts/* > archive.zip
mkdir -p public
unzip -q archive.zip -d public
mv public/index.html public/game.html
cat > public/index.html <<'EOF'
<!doctype html><html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1,viewport-fit=cover"><title>Case Archive</title><style>body{margin:0;background:#0b0d13;color:#ddd;display:grid;place-items:center;min-height:100vh;min-height:100dvh;font:16px system-ui}main{text-align:center;padding:20px;max-width:35rem}button{padding:15px;min-height:48px;font:inherit;background:#982626;color:white;border:0}p{line-height:1.5}</style></head><body><main><h1>CASE ARCHIVE</h1><p id="status" role="status" aria-live="polite">Preparing evidence vault…</p><button hidden id="retry">Retry</button></main><script>
const statusEl=document.getElementById('status'),retry=document.getElementById('retry');const url=new URL(location.href);const marker='isolation';function bounded(p,ms){let timer;return Promise.race([p,new Promise((_,reject)=>{timer=setTimeout(()=>reject(new Error('Startup timed out. Retry in Safari or Chrome.')),ms)})]).finally(()=>clearTimeout(timer))}retry.addEventListener('click',()=>{url.searchParams.delete(marker);location.replace(url.href)});(async()=>{try{if(crossOriginIsolated){location.replace('./game.html');return}if(url.searchParams.has(marker))throw new Error('This browser could not enable the isolated game runtime. Open the link directly in Safari or Chrome, then retry.');if(!('serviceWorker'in navigator))throw new Error('Open this link in Safari or Chrome to enable the game runtime.');statusEl.textContent='Initializing secure game runtime…';await bounded(navigator.serviceWorker.register('./coi.js'),15000);await bounded(navigator.serviceWorker.ready,15000);if(!navigator.serviceWorker.controller)await bounded(new Promise(resolve=>{const check=()=>{if(navigator.serviceWorker.controller){navigator.serviceWorker.removeEventListener('controllerchange',check);resolve()}};navigator.serviceWorker.addEventListener('controllerchange',check);check()}),15000);url.searchParams.set(marker,'1');location.replace(url.href)}catch(e){statusEl.textContent=e.message||'Unable to start the game.';retry.hidden=false}})();
</script></body></html>
EOF
cat > public/coi.js <<'EOF'
self.addEventListener('install',()=>self.skipWaiting());
self.addEventListener('activate',event=>event.waitUntil(self.clients.claim()));
self.addEventListener('fetch',event=>{if(new URL(event.request.url).origin!==self.location.origin)return;if(event.request.cache==='only-if-cached'&&event.request.mode!=='same-origin')return;event.respondWith(fetch(event.request).then(response=>{if(!response||response.status===0)return response;const headers=new Headers(response.headers);headers.set('Cross-Origin-Opener-Policy','same-origin');headers.set('Cross-Origin-Embedder-Policy','require-corp');headers.set('Cross-Origin-Resource-Policy','same-origin');return new Response(response.body,{status:response.status,statusText:response.statusText,headers})}))});
EOF
rm -f public/serve.py public/README.txt public/vercel.json
