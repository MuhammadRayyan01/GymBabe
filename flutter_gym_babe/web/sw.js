'use strict';

const CACHE_NAME = 'gymbabe-offline-v4';

const PRECACHE_URLS = [
  './',
  './index.html',
  './manifest.json',
  './favicon.png',
  './flutter_bootstrap.js',
  './main.dart.js',
  './icons/Icon-192.png',
  './icons/Icon-512.png',
  './icons/Icon-maskable-192.png',
  './icons/Icon-maskable-512.png',
  './assets/FontManifest.json',
  './assets/AssetManifest.bin.json',
  './assets/assets/fonts/NunitoSans-Variable.ttf',
  './assets/assets/fonts/Literata-Variable.ttf',
  './assets/fonts/MaterialIcons-Regular.otf',
];

self.addEventListener('install', (event) => {
  event.waitUntil(
    caches.open(CACHE_NAME).then((cache) =>
      Promise.allSettled(
        PRECACHE_URLS.map((url) =>
          cache.add(new Request(url, { cache: 'reload' }))
        )
      )
    )
  );
  self.skipWaiting();
});

self.addEventListener('activate', (event) => {
  event.waitUntil(
    caches.keys()
      .then((keys) =>
        Promise.all(
          keys
            .filter((key) => key !== CACHE_NAME)
            .map((key) => caches.delete(key))
        )
      )
      .then(() => self.clients.claim())
  );
});

self.addEventListener('fetch', (event) => {
  const req = event.request;
  if (req.method !== 'GET') return;

  const url = new URL(req.url);
  // Skip cross-origin requests (e.g. Supabase API) so app-level IndexedDB fallback handles offline state cleanly.
  if (url.origin !== self.location.origin) return;

  // Navigation requests: network-first, fall back to cached index.html when offline.
  if (req.mode === 'navigate') {
    event.respondWith(
      fetch(req)
        .then((res) => {
          if (res && res.ok) {
            const copy = res.clone();
            caches.open(CACHE_NAME).then((cache) => cache.put('./index.html', copy));
          }
          return res;
        })
        .catch(() => caches.match('./index.html').then((r) => r || caches.match('./')))
    );
    return;
  }

  // Tree-shaken icon fonts & manifests change across builds -> keep them network-first with cache fallback.
  const isMutableManifestOrIconFont =
    url.pathname.endsWith('MaterialIcons-Regular.otf') ||
    url.pathname.endsWith('CupertinoIcons.ttf') ||
    url.pathname.endsWith('FontManifest.json') ||
    url.pathname.endsWith('AssetManifest.bin.json');

  // Static heavy assets (canvaskit, wasm, custom fonts, app icons): cache-first with background populate.
  const isStaticAsset =
    !isMutableManifestOrIconFont &&
    (url.pathname.includes('/canvaskit/') ||
      url.pathname.includes('/assets/') ||
      url.pathname.includes('/icons/') ||
      url.pathname.endsWith('.wasm') ||
      url.pathname.endsWith('.ttf') ||
      url.pathname.endsWith('.otf') ||
      url.pathname.endsWith('.png'));

  if (isStaticAsset) {
    event.respondWith(
      caches.match(req).then((cached) => {
        if (cached) return cached;
        return fetch(req).then((res) => {
          if (res && res.ok) {
            const copy = res.clone();
            caches.open(CACHE_NAME).then((cache) => cache.put(req, copy));
          }
          return res;
        });
      })
    );
    return;
  }

  // App code (main.dart.js, flutter_bootstrap.js, manifest.json): network-first with offline cache fallback.
  event.respondWith(
    fetch(req)
      .then((res) => {
        if (res && res.ok) {
          const copy = res.clone();
          caches.open(CACHE_NAME).then((cache) => cache.put(req, copy));
        }
        return res;
      })
      .catch(() => caches.match(req))
  );
});
