// Membuat aplikasi tetap terbuka tanpa internet. Naikkan VERSI setiap kali Anda mengunggah perubahan.
const VERSI = 'kingco-11';
const BERKAS = ['./', 'index.html', 'landing.css', 'js/info.js', 'js/landing.js', 'app.html', 'app.css', 'js/config.js', 'js/identitas.js', 'js/data.js', 'js/analitik.js', 'js/app.js', 'demo.html', 'js/demo.js', 'vendor/supabase.js', 'vendor/qrcode.js', 'vendor/font/inter.woff2', 'vendor/font/plus-jakarta-sans.woff2', 'ikon/ikon.svg', 'manifest.webmanifest'];
self.addEventListener('install', e => e.waitUntil(caches.open(VERSI).then(c => c.addAll(BERKAS.map(b => new Request(b, { cache: 'reload' })))).then(() => self.skipWaiting())));
self.addEventListener('activate', e => e.waitUntil(caches.keys().then(k => Promise.all(k.filter(x => x !== VERSI).map(x => caches.delete(x)))).then(() => self.clients.claim())));
self.addEventListener('fetch', e => {
  const u = new URL(e.request.url);
  if (e.request.method !== 'GET' || u.origin !== location.origin || /\/(rest|auth|functions)\/v1\//.test(u.pathname)) return;
  e.respondWith((async () => {
    const c = await caches.open(VERSI);
    const dariNet = fetch(e.request).then(r => { if (r.ok) c.put(e.request, r.clone()); return r; });
    dariNet.catch(() => {});
    try { return await Promise.race([dariNet, new Promise((_, no) => setTimeout(no, 3000))]); }
    catch { return (await c.match(e.request, { ignoreSearch: true })) || (e.request.mode === 'navigate' && await c.match('app.html')) || dariNet; }
  })());
});
