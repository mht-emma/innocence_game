/*
 * Service worker INNOCENCE (PWA, décision D-P11).
 * - Rend l'application installable et accélère les démarrages.
 * - Navigation « réseau d'abord » : la version en ligne est toujours prioritaire.
 * - Fichiers statiques de la même origine (scripts, styles, polices, icônes) : cache, mis à jour en arrière-plan.
 * - Ne met JAMAIS en cache les requêtes vers d'autres domaines (Supabase, fournisseur de GIF).
 * Changer VERSION pour invalider le cache lors d'une évolution de ce fichier.
 */
const VERSION = 'innocence-v1';
const SHELL = ['/', '/manifest.webmanifest', '/icons/icon-192.png', '/fonts/DMSans-Variable.woff', '/fonts/Gelasio-Variable.woff'];

self.addEventListener('install', (event) => {
  event.waitUntil(caches.open(VERSION).then((cache) => cache.addAll(SHELL)).then(() => self.skipWaiting()));
});

self.addEventListener('activate', (event) => {
  event.waitUntil(
    caches
      .keys()
      .then((keys) => Promise.all(keys.filter((k) => k !== VERSION).map((k) => caches.delete(k))))
      .then(() => self.clients.claim()),
  );
});

self.addEventListener('fetch', (event) => {
  const { request } = event;
  if (request.method !== 'GET') return;
  const url = new URL(request.url);
  if (url.origin !== self.location.origin) return; // Supabase & co : jamais en cache

  if (request.mode === 'navigate') {
    event.respondWith(
      fetch(request)
        .then((res) => {
          const copy = res.clone();
          caches.open(VERSION).then((c) => c.put('/', copy));
          return res;
        })
        .catch(() => caches.match('/')),
    );
    return;
  }

  if (/^\/(assets|fonts|icons)\//.test(url.pathname) || url.pathname === '/favicon.svg') {
    event.respondWith(
      caches.open(VERSION).then(async (cache) => {
        const cached = await cache.match(request);
        const network = fetch(request)
          .then((res) => {
            if (res.ok) cache.put(request, res.clone());
            return res;
          })
          .catch(() => cached);
        return cached || network;
      }),
    );
  }
});
