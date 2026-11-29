// Gymlo Service Worker for Web Push Notifications & Static App Shell Reliability
const STATIC_CACHE = "gymlo-static-v1";

self.addEventListener("install", () => {
  self.skipWaiting();
});

self.addEventListener("activate", (event) => {
  event.waitUntil(
    Promise.all([
      self.clients.claim(),
      caches.keys().then((keys) =>
        Promise.all(
          keys
            .filter((k) => k !== STATIC_CACHE)
            .map((k) => caches.delete(k))
        )
      ),
    ])
  );
});

// Network-first caching strictly for static assets (never cache /api/ requests)
self.addEventListener("fetch", (event) => {
  const req = event.request;
  if (req.method !== "GET") return;

  const url = new URL(req.url);
  if (url.origin !== self.location.origin) return;
  if (url.pathname.startsWith("/api/")) return;

  const isStaticAsset =
    url.pathname.startsWith("/_next/static/") ||
    url.pathname === "/manifest.json" ||
    url.pathname === "/icon-192.png" ||
    url.pathname === "/icon-512.png" ||
    url.pathname === "/apple-touch-icon.png" ||
    url.pathname === "/corgi-icon.svg";

  if (!isStaticAsset) return;

  event.respondWith(
    fetch(req)
      .then((res) => {
        if (res && res.ok) {
          const clone = res.clone();
          caches.open(STATIC_CACHE).then((cache) => cache.put(req, clone)).catch(() => {});
        }
        return res;
      })
      .catch(() => caches.match(req))
  );
});

// Handle real Web Push notifications from Apple APNs / server
self.addEventListener("push", (event) => {
  let data = {
    title: "Rest Timer Done! 🔔",
    body: "Time for your next set. Let's get it!",
  };

  try {
    if (event.data) {
      data = event.data.json();
    }
  } catch {
    if (event.data) {
      data.body = event.data.text();
    }
  }

  const options = {
    body: data.body || "Time for your next set. Let's get it!",
    icon: "/icon-192.png",
    badge: "/icon-192.png",
    tag: "gymlo-rest-timer", // Deduplicates so at most 1 notification is ever visible
    renotify: true,
    vibrate: [250, 100, 250, 100, 300],
    data: { url: "/" },
  };

  event.waitUntil(
    self.registration.showNotification(data.title || "Rest Timer Done! 🔔", options)
  );
});

self.addEventListener("notificationclick", (event) => {
  event.notification.close();
  event.waitUntil(
    self.clients.matchAll({ type: "window", includeUncontrolled: true }).then((clientList) => {
      for (const client of clientList) {
        if ("focus" in client) {
          return client.focus();
        }
      }
      if (self.clients.openWindow) {
        return self.clients.openWindow("/");
      }
    })
  );
});
