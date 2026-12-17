// مُنتَلا — service worker.
//
// The app is a single-page Flutter build, so the shell (index.html, the
// compiled app, assets and the CanvasKit engine) is all that is needed to run
// offline. Prices are fetched from other origins and are deliberately left
// alone: they must never come from a cache.
//
// Strategy:
//   * navigation + app code -> network first, cache as fallback, so a new
//     deploy is picked up on the next load instead of being pinned in a cache;
//   * everything else same-origin -> cache first, refreshed in the background.
//
// A new worker installs but waits (no skipWaiting on install): the page notices
// it and offers a reload, so open tabs are never switched under the user.

// Stamped by the Pages workflow with the deployed commit SHA. A new deploy
// therefore gets a brand-new cache, and the old one is dropped on activate;
// the literal placeholder only survives a local, unreleased build.
const CACHE_VERSION = '__MONTALA_CACHE_VERSION__';
const CACHE = 'montala-' + CACHE_VERSION;

const SHELL = [
  './',
  'index.html',
  'manifest.json',
  'flutter_bootstrap.js',
  'favicon.png',
  'icons/Icon-192.png',
  'icons/Icon-512.png',
  'icons/Icon-maskable-192.png',
  'icons/Icon-maskable-512.png',
];

// Files that change with every release; never serve them from cache first.
const NETWORK_FIRST = [
  /\/main\.dart\.js$/,
  /\/flutter_bootstrap\.js$/,
  /\/version\.json$/,
];

self.addEventListener('install', (event) => {
  event.waitUntil((async () => {
    const cache = await caches.open(CACHE);
    // One missing optional file must not abort the whole install.
    await Promise.all(SHELL.map(async (url) => {
      try {
        await cache.add(new Request(url, { cache: 'reload' }));
      } catch (error) {
        // Ignored: the file is optional, the runtime cache still fills it in.
      }
    }));
  })());
});

// Sent by the page's "reload" banner once the user accepts the update.
self.addEventListener('message', (event) => {
  if (event.data && event.data.type === 'SKIP_WAITING') self.skipWaiting();
});

self.addEventListener('activate', (event) => {
  event.waitUntil((async () => {
    const keys = await caches.keys();
    await Promise.all(keys
      .filter((key) => key.startsWith('montala-') && key !== CACHE)
      .map((key) => caches.delete(key)));
    await self.clients.claim();
  })());
});

function isCacheable(response) {
  return response && response.ok && response.status === 200 &&
      response.type === 'basic';
}

async function networkFirst(request, isNavigation) {
  const cache = await caches.open(CACHE);
  try {
    const fresh = await fetch(request);
    if (isCacheable(fresh)) cache.put(request, fresh.clone());
    return fresh;
  } catch (error) {
    const cached = await cache.match(request, { ignoreSearch: true });
    if (cached) return cached;
    if (isNavigation) {
      const shell = await cache.match('index.html');
      if (shell) return shell;
    }
    throw error;
  }
}

async function cacheFirst(request) {
  const cache = await caches.open(CACHE);
  const cached = await cache.match(request, { ignoreSearch: true });
  const network = fetch(request).then((response) => {
    if (isCacheable(response)) cache.put(request, response.clone());
    return response;
  }).catch(() => cached);
  return cached || network;
}

self.addEventListener('fetch', (event) => {
  const request = event.request;
  if (request.method !== 'GET') return;

  const url = new URL(request.url);
  // Prices and anything else cross-origin stay live: no caching, no offline
  // fallback, exactly as before.
  if (url.origin !== self.location.origin) return;

  // Range requests (and any partial content) cannot be stored by the Cache
  // API; let the browser handle them.
  if (request.headers.has('range')) return;

  const isNavigation = request.mode === 'navigate';
  const mustRefresh = NETWORK_FIRST.some((pattern) => pattern.test(url.pathname));

  event.respondWith(
    isNavigation || mustRefresh
        ? networkFirst(request, isNavigation)
        : cacheFirst(request),
  );
});
