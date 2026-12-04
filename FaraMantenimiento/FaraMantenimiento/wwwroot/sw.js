/* FarajFix PWA — cache solo assets estáticos; nunca HTML autenticado ni POST. */
const CACHE = 'fara-static-v4';
const CARPETAS = ['/assets/', '/css/', '/js/', '/icons/', '/lib/'];
// Nunca pasan por la caché, aunque la ruta termine en .png o .js.
const EXCLUIDAS = /^\/(?:webauthn|account)(?:\/|$)/i;

self.addEventListener('install', (event) => {
  self.skipWaiting();
  event.waitUntil(caches.open(CACHE));
});

self.addEventListener('activate', (event) => {
  event.waitUntil(
    caches.keys().then((keys) =>
      Promise.all(keys.filter((k) => k !== CACHE).map((k) => caches.delete(k)))
    ).then(() => self.clients.claim())
  );
});

self.addEventListener('fetch', (event) => {
  const req = event.request;
  if (req.method !== 'GET') return;

  const url = new URL(req.url);
  if (url.origin !== self.location.origin) return;

  const path = url.pathname;
  if (req.mode === 'navigate' || EXCLUIDAS.test(path)) return;
  if (!CARPETAS.some((c) => path.startsWith(c))) return;

  event.respondWith(
    caches.open(CACHE).then(async (cache) => {
      const cached = await cache.match(req);
      if (cached) return cached;
      try {
        const res = await fetch(req);
        if (res && res.ok && res.type === 'basic' && !/no-store|private/i.test(res.headers.get('Cache-Control') || '')) {
          cache.put(req, res.clone());
        }
        return res;
      } catch (err) {
        return cached || Promise.reject(err);
      }
    })
  );
});
