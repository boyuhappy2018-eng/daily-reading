const CACHE_NAME = 'daily-reading-pwa-v17';
const ASSETS = [
  './',
  './index.html',
  './manifest.json',
  './page-flip.browser.js',
  './icon-192.png',
  './icon-512.png',
  './apple-touch-icon.png'
];

self.addEventListener('install', (event) => {
  event.waitUntil(
    caches.open(CACHE_NAME).then((cache) => cache.addAll(ASSETS)).then(() => self.skipWaiting())
  );
});

self.addEventListener('activate', (event) => {
  event.waitUntil(
    caches.keys().then((keys) =>
      Promise.all(keys.filter((k) => k.startsWith('daily-reading-pwa-') && k !== CACHE_NAME).map((k) => caches.delete(k)))
    ).then(() => self.clients.claim())
  );
});

self.addEventListener('message', (event) => {
  if (event.data === 'SKIP_WAITING') {
    self.skipWaiting();
  }
});

self.addEventListener('fetch', (event) => {
  const url = new URL(event.request.url);
  if (event.request.method !== 'GET' || url.origin !== self.location.origin) {
    return;
  }

  // Network-first navigation with 2.5s fallback to cached shell so updates arrive immediately when online
  if (event.request.mode === 'navigate') {
    event.respondWith((async () => {
      const cachedShell = await caches.match('./index.html', { ignoreSearch: true });
      const networkPromise = fetch('./index.html', { cache: 'no-cache' })
        .then((res) => {
          const ctype = (res.headers.get('content-type') || '').toLowerCase();
          if (res && res.ok && !res.redirected && ctype.includes('text/html')) {
            const copy = res.clone();
            caches.open(CACHE_NAME).then((cache) => cache.put('./index.html', copy));
            return res;
          }
          return cachedShell || res;
        })
        .catch(() => cachedShell);
      if (!cachedShell) {
        return networkPromise;
      }
      let timerId = null;
      const timeoutPromise = new Promise((resolve) => {
        timerId = setTimeout(() => resolve(cachedShell), 2500);
      });
      const result = await Promise.race([networkPromise, timeoutPromise]);
      if (timerId) clearTimeout(timerId);
      return result || cachedShell;
    })());
    return;
  }

  event.respondWith(
    caches.match(event.request, { ignoreSearch: true }).then((cached) => {
      const networkFetch = fetch(event.request)
        .then((res) => {
          if (res && res.ok && !res.redirected) {
            const copy = res.clone();
            caches.open(CACHE_NAME).then((cache) => cache.put(event.request, copy));
          }
          return res;
        })
        .catch(() => cached || caches.match('./index.html'));
      return cached || networkFetch;
    })
  );
});
