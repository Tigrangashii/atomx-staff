const CACHE_NAME = "atomx-staff-shell-v1";

self.addEventListener("install", (event) => {
  event.waitUntil(self.skipWaiting());
});

self.addEventListener("activate", (event) => {
  event.waitUntil(self.clients.claim());
});

self.addEventListener("fetch", (event) => {
  if (event.request.method !== "GET") return;
  event.respondWith(
    fetch(event.request).catch(
      // respondWith must get a Response, and a cache miss resolves to undefined.
      async () => (await caches.match(event.request)) ?? Response.error(),
    ),
  );
});
