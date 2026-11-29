// Web Push and In-App Alert Utilities for Gymlo
import { VAPID_PUBLIC_KEY } from "./vapid-client";

export function urlBase64ToUint8Array(base64String: string): Uint8Array {
  const padding = "=".repeat((4 - (base64String.length % 4)) % 4);
  const base64 = (base64String + padding).replace(/-/g, "+").replace(/_/g, "/");
  const rawData = window.atob(base64);
  const outputArray = new Uint8Array(rawData.length);
  for (let i = 0; i < rawData.length; ++i) {
    outputArray[i] = rawData.charCodeAt(i);
  }
  return outputArray;
}

export async function registerServiceWorker(): Promise<ServiceWorkerRegistration | null> {
  if (typeof window === "undefined" || !("serviceWorker" in navigator)) {
    return null;
  }
  try {
    const reg = await navigator.serviceWorker.register("/sw.js");
    return reg;
  } catch (err) {
    console.warn("ServiceWorker registration failed:", err);
    return null;
  }
}

export async function requestNotificationPermission(): Promise<NotificationPermission | "unsupported"> {
  if (typeof window === "undefined" || !("Notification" in window)) {
    return "unsupported";
  }

  try {
    const permission = await Notification.requestPermission();
    if (permission === "granted") {
      await subscribeToWebPush();
    }
    return permission;
  } catch (err) {
    console.warn("Failed to request notification permission:", err);
    return Notification.permission;
  }
}

function vapidKeysMatch(existing: ArrayBuffer | null, expected: Uint8Array): boolean {
  if (!existing || existing.byteLength !== expected.byteLength) return false;
  const existingBytes = new Uint8Array(existing);
  for (let i = 0; i < expected.length; i++) {
    if (existingBytes[i] !== expected[i]) return false;
  }
  return true;
}

export async function subscribeToWebPush(): Promise<PushSubscription | null> {
  if (
    typeof window === "undefined" ||
    !VAPID_PUBLIC_KEY ||
    !("serviceWorker" in navigator) ||
    !("PushManager" in window)
  ) {
    return null;
  }

  try {
    const reg = await navigator.serviceWorker.ready;
    const convertedVapidKey = urlBase64ToUint8Array(VAPID_PUBLIC_KEY);
    let sub = await reg.pushManager.getSubscription();

    if (sub && !vapidKeysMatch(sub.options?.applicationServerKey ?? null, convertedVapidKey)) {
      await sub.unsubscribe();
      sub = null;
    }

    if (!sub) {
      sub = await reg.pushManager.subscribe({
        userVisibleOnly: true,
        applicationServerKey: convertedVapidKey as unknown as BufferSource,
      });
    }

    return sub;
  } catch (err) {
    console.warn("Failed to subscribe to Web Push:", err);
    return null;
  }
}

// Schedules a server-side push notification that will be delivered by Apple APNs
// even if the user switches apps or locks their phone.
export async function scheduleServerTimerPush(
  timerId: string,
  delaySeconds: number,
  title = "Rest Timer Done! 🔔",
  body = "Time for your next set. Let's get it!"
) {
  if (typeof window === "undefined") return;

  try {
    const sub = await subscribeToWebPush();
    if (!sub) return;

    fetch("/api/timer/schedule", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        timerId,
        subscription: sub.toJSON(),
        delaySeconds,
        title,
        body,
      }),
    }).catch((err) => console.warn("scheduleServerTimerPush failed:", err));
  } catch (err) {
    console.warn("scheduleServerTimerPush error:", err);
  }
}

export async function cancelServerTimerPush(timerId: string) {
  if (typeof window === "undefined" || !timerId) return;
  try {
    fetch("/api/timer/cancel", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ timerId }),
    }).catch(() => {});
  } catch {}
}

// Pleasant ambient chime that does NOT pause Spotify or Apple Music
export function playTimerChime() {
  if (typeof window === "undefined") return;

  try {
    const AudioContextClass =
      window.AudioContext ||
      (window as unknown as { webkitAudioContext?: typeof AudioContext }).webkitAudioContext;
    if (!AudioContextClass) return;
    const ctx = new AudioContextClass();

    // Respect ambient audio session so Spotify/Apple Music is NOT stopped
    if ("audioSession" in navigator) {
      try {
        (navigator as unknown as { audioSession: { type: string } }).audioSession.type = "ambient";
      } catch {}
    }

    const tones = [
      { freq: 659.25, duration: 0.12, start: 0 },
      { freq: 830.61, duration: 0.12, start: 0.13 },
      { freq: 987.77, duration: 0.35, start: 0.26 },
    ];

    tones.forEach(({ freq, duration, start }) => {
      const osc = ctx.createOscillator();
      const gain = ctx.createGain();

      osc.type = "sine";
      osc.frequency.setValueAtTime(freq, ctx.currentTime + start);

      gain.gain.setValueAtTime(0.001, ctx.currentTime + start);
      gain.gain.linearRampToValueAtTime(0.3, ctx.currentTime + start + 0.02);
      gain.gain.exponentialRampToValueAtTime(0.001, ctx.currentTime + start + duration);

      osc.connect(gain);
      gain.connect(ctx.destination);

      osc.start(ctx.currentTime + start);
      osc.stop(ctx.currentTime + start + duration);
    });

    // Close AudioContext after chime completes so repeated sets don't exhaust browser contexts
    setTimeout(() => {
      ctx.close().catch(() => {});
    }, 800);

    if (navigator.vibrate) {
      navigator.vibrate([250, 100, 250, 100, 300]);
    }
  } catch {
    // Audio Context not allowed or supported
  }
}

export async function requestScreenWakeLock(): Promise<WakeLockSentinel | null> {
  if (typeof window === "undefined" || !("wakeLock" in navigator)) return null;
  try {
    const lock = await navigator.wakeLock.request("screen");
    return lock;
  } catch {
    return null;
  }
}

export function releaseScreenWakeLock(lock: WakeLockSentinel | null) {
  if (!lock) return;
  try {
    lock.release().catch(() => {});
  } catch {}
}
