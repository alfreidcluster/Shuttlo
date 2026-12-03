'use strict';

const CACHE_PREFIX = 'shuttlo-pwa-';
const FALLBACK_CACHE_NAME = `${CACHE_PREFIX}fallback-v1`;

const FALLBACK_ASSETS = [
  './',
  './index.html',
  './flutter_bootstrap.js',
  './main.dart.js',
  './manifest.json',
  './favicon.png',
  './sqlite3.wasm',
  './sqflite_sw.js',
  './icons/Icon-192.png',
  './icons/Icon-512.png',
  './icons/Icon-maskable-192.png',
  './icons/Icon-maskable-512.png',
  './assets/AssetManifest.bin.json',
  './assets/FontManifest.json',
  './assets/NOTICES.Z',
  './assets/assets/icon/shuttlo_icon.png',
  './assets/assets/google_fonts/Inter-Regular.ttf',
  './assets/assets/google_fonts/Inter-Medium.ttf',
  './assets/assets/google_fonts/Inter-SemiBold.ttf',
  './assets/assets/google_fonts/Inter-Bold.ttf',
  './assets/assets/google_fonts/PlusJakartaSans-Regular.ttf',
  './assets/assets/google_fonts/PlusJakartaSans-Medium.ttf',
  './assets/assets/google_fonts/PlusJakartaSans-SemiBold.ttf',
  './assets/assets/google_fonts/PlusJakartaSans-Bold.ttf',
  './assets/assets/google_fonts/PlusJakartaSans-ExtraBold.ttf',
  './canvaskit/canvaskit.js',
  './canvaskit/canvaskit.wasm',
  './canvaskit/chromium/canvaskit.js',
  './canvaskit/chromium/canvaskit.wasm',
];

function simpleHash(str) {
  let hash = 2166136261;
  for (let i = 0; i < str.length; i++) {
    hash ^= str.charCodeAt(i);
    hash = Math.imul(hash, 16777619);
  }
  return (hash >>> 0).toString(16);
}

let activeCacheNamePromise = null;

async function resolveActiveCacheName() {
  try {
    const res = await fetch(new URL('./precache_manifest.json', self.location.href).href, {
      cache: 'no-cache',
    });
    if (res.ok) {
      const text = await res.text();
      return `${CACHE_PREFIX}${simpleHash(text)}`;
    }
  } catch (_) {
    // Fallback below when offline or built without precache_manifest.json
  }
  const existingKeys = await caches.keys();
  const shuttloCaches = existingKeys.filter((k) => k.startsWith(CACHE_PREFIX));
  if (shuttloCaches.length > 0) {
    return shuttloCaches[shuttloCaches.length - 1];
  }
  return FALLBACK_CACHE_NAME;
}

function getActiveCacheName() {
  if (!activeCacheNamePromise) {
    activeCacheNamePromise = resolveActiveCacheName();
  }
  return activeCacheNamePromise;
}

async function precacheAppShell() {
  try {
    const manifestUrl = new URL('./precache_manifest.json', self.location.href).href;
    const response = await fetch(manifestUrl, { cache: 'no-cache' });
    if (response.ok) {
      const text = await response.text();
      const data = JSON.parse(text);
      const cacheName = `${CACHE_PREFIX}${simpleHash(text)}`;
      activeCacheNamePromise = Promise.resolve(cacheName);
      const cache = await caches.open(cacheName);

      // Always keep precache_manifest.json and root scope URL cached
      await cache.put(manifestUrl, new Response(text, {
        headers: { 'Content-Type': 'application/json' },
      }));

      const entries = Array.isArray(data.entries) ? data.entries : [];
      const urlsToCache = new Map();
      urlsToCache.set(new URL('./', self.location.href).href, false);

      for (const entry of entries) {
        if (!entry || !entry.url) continue;
        if (entry.url === 'sw.js' || entry.url === 'flutter_service_worker.js') continue;
        // Skip unused SkWasm/Wimp/WebParagraph WASM variants in precache; they are still runtime-cached if ever requested.
        if (
          entry.url.startsWith('canvaskit/') &&
          entry.url !== 'canvaskit/canvaskit.js' &&
          entry.url !== 'canvaskit/canvaskit.wasm' &&
          entry.url !== 'canvaskit/chromium/canvaskit.js' &&
          entry.url !== 'canvaskit/chromium/canvaskit.wasm'
        ) {
          continue;
        }
        const resolved = new URL(`./${entry.url}`, self.location.href).href;
        urlsToCache.set(resolved, Boolean(entry.urlHashed));
      }

      const tasks = Array.from(urlsToCache.entries()).map(async ([url, urlHashed]) => {
        const req = new Request(url, { cache: urlHashed ? 'default' : 'no-cache' });
        const assetRes = await fetch(req);
        if (assetRes.ok) {
          await cache.put(url, assetRes);
        }
      });

      await Promise.all(tasks);
      return cacheName;
    }
  } catch (err) {
    console.warn('Precache manifest fetch failed, using fallback list:', err);
  }

  activeCacheNamePromise = Promise.resolve(FALLBACK_CACHE_NAME);
  const cache = await caches.open(FALLBACK_CACHE_NAME);
  await Promise.allSettled(
    FALLBACK_ASSETS.map(async (relPath) => {
      const url = new URL(relPath, self.location.href).href;
      const assetRes = await fetch(new Request(url, { cache: 'no-cache' }));
      if (assetRes.ok) {
        await cache.put(url, assetRes);
      }
    }),
  );
  return FALLBACK_CACHE_NAME;
}

self.addEventListener('install', (event) => {
  event.waitUntil(
    precacheAppShell().then(() => self.skipWaiting()),
  );
});

self.addEventListener('activate', (event) => {
  event.waitUntil(
    (async () => {
      const currentCache = await getActiveCacheName();
      const keys = await caches.keys();
      await Promise.all(
        keys
          .filter((key) => key.startsWith(CACHE_PREFIX) && key !== currentCache)
          .map((key) => caches.delete(key)),
      );
      await self.clients.claim();
    })(),
  );
});

async function fetchWithTimeout(request, timeoutMs) {
  const controller = new AbortController();
  const timerId = setTimeout(() => controller.abort(), timeoutMs);
  try {
    return await fetch(request, { signal: controller.signal });
  } finally {
    clearTimeout(timerId);
  }
}

function isAppShellRequest(request, url) {
  if (request.mode === 'navigate') return true;
  const scopePath = new URL('./', self.location.href).pathname;
  return (
    url.pathname === scopePath ||
    url.pathname === `${scopePath}index.html` ||
    url.pathname === `${scopePath}flutter_bootstrap.js` ||
    url.pathname === `${scopePath}precache_manifest.json`
  );
}

self.addEventListener('fetch', (event) => {
  const { request } = event;
  if (request.method !== 'GET') return;

  const url = new URL(request.url);
  if (url.origin !== self.location.origin) return;

  if (isAppShellRequest(request, url)) {
    event.respondWith(
      (async () => {
        const cacheName = await getActiveCacheName();
        const cache = await caches.open(cacheName);
        try {
          const networkResponse = await fetchWithTimeout(request, 2500);
          if (networkResponse && networkResponse.ok) {
            await cache.put(request, networkResponse.clone());
            return networkResponse;
          }
        } catch (_) {
          // Offline or timed out — serve cached shell immediately
        }
        return (
          (await caches.match(request)) ||
          (await caches.match(new URL('./index.html', self.location.href).href)) ||
          (await caches.match(new URL('./', self.location.href).href))
        );
      })(),
    );
    return;
  }

  event.respondWith(
    (async () => {
      const cached = await caches.match(request);
      if (cached) {
        return cached;
      }

      const networkResponse = await fetch(request);
      if (networkResponse && networkResponse.ok) {
        const cacheName = await getActiveCacheName();
        const cache = await caches.open(cacheName);
        await cache.put(request, networkResponse.clone());
      }
      return networkResponse;
    })(),
  );
});
