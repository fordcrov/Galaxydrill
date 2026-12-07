/* Galaxy Drill offline shell. Keep cache schema stable across ordinary game patches. */
const CACHE='galaxy-drill-offline-v1';
const root=new URL(self.registration.scope);
const canonical=new URL('index.html',root).href;
const assets=['index.html','manifest.webmanifest','icons/icon-192.png','icons/icon-512.png'].map(p=>new URL(p,root).href);
const validGame=async r=>r&&r.ok&&!r.redirected&&(r.headers.get('content-type')||'').includes('text/html')&&(await r.clone().text()).includes('Galaxy Drill — Ultimate Edition');
self.addEventListener('install',event=>event.waitUntil((async()=>{
  const results=await Promise.all(assets.map(url=>fetch(url,{cache:'reload'})));
  if(!await validGame(results[0])||results.some(r=>!r.ok))throw Error('Offline files incomplete');
  const cache=await caches.open(CACHE);
  await Promise.all(results.map((r,i)=>cache.put(assets[i],r)));
  await self.skipWaiting();
})()));
self.addEventListener('activate',event=>event.waitUntil((async()=>{
  for(const key of await caches.keys())if(key.startsWith('galaxy-drill-offline-')&&key!==CACHE)await caches.delete(key);
  await self.clients.claim();
})()));
async function navigation(request){
  const cache=await caches.open(CACHE);
  const saved=await cache.match(canonical);
  const controller=new AbortController();
  const timer=saved?setTimeout(()=>controller.abort(),4500):null;
  try{
    // Bypass the HTTP cache for new launches, including versioned update URLs.
    const response=await fetch(request,{cache:'no-store',signal:controller.signal});
    if(await validGame(response)){try{await cache.put(canonical,response.clone())}catch(e){}return response}
    return saved||response;
  }catch(e){return saved||new Response('Galaxy Drill needs an internet connection for its first offline download.',{status:503,headers:{'Content-Type':'text/plain;charset=utf-8'}})}
  finally{if(timer!==null)clearTimeout(timer)}
}
async function asset(request,url){
  const cache=await caches.open(CACHE);
  const saved=await cache.match(url);
  if(saved)return saved;
  const response=await fetch(request);
  if(response.ok&&!response.redirected)try{await cache.put(url,response.clone())}catch(e){}
  return response
}
self.addEventListener('fetch',event=>{
  const request=event.request,u=new URL(request.url);
  if(request.method!=='GET'||u.origin!==root.origin||!u.pathname.startsWith(root.pathname))return;
  // The game's update checker must see the real server, never a cached page.
  if(u.searchParams.has('_update'))return;
  if(request.mode==='navigate'&&(u.pathname===root.pathname||u.pathname===new URL(canonical).pathname)){
    event.respondWith(navigation(request));return
  }
  const clean=new URL(u.pathname,u.origin).href;
  if(assets.slice(1).includes(clean))event.respondWith(asset(request,clean));
});
