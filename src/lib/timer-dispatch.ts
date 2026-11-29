import crypto from "crypto";
import { send } from "@vercel/queue";
import { prisma } from "./prisma";
import { getWebPush } from "./vapid";
import { getJwtSecretString } from "./auth";

function getDispatchSecret(): string {
  return process.env.TIMER_DISPATCH_SECRET || getJwtSecretString();
}

export function signDispatchToken(timerId: string): string {
  return crypto
    .createHmac("sha256", getDispatchSecret())
    .update(timerId)
    .digest("hex");
}

export function verifyDispatchToken(timerId: string, token: string | null): boolean {
  if (!timerId || !token) return false;
  const expected = signDispatchToken(timerId);
  const a = Buffer.from(expected, "utf8");
  const b = Buffer.from(token, "utf8");
  if (a.length !== b.length) return false;
  return crypto.timingSafeEqual(a, b);
}

export function getTrustedBaseUrl(request: Request): string {
  if (process.env.NEXT_PUBLIC_APP_URL) {
    return process.env.NEXT_PUBLIC_APP_URL.replace(/\/$/, "");
  }
  if (process.env.VERCEL_URL) {
    return `https://${process.env.VERCEL_URL}`;
  }
  return new URL(request.url).origin;
}

export function isLocalUrl(url: string): boolean {
  try {
    const hostname = new URL(url).hostname.toLowerCase();
    return (
      hostname === "localhost" ||
      hostname === "127.0.0.1" ||
      hostname === "::1" ||
      hostname === "[::1]"
    );
  } catch {
    return true;
  }
}

export async function scheduleViaVercelQueue({
  timerId,
  delaySeconds,
}: {
  timerId: string;
  delaySeconds: number;
}): Promise<boolean> {
  if (process.env.VERCEL !== "1") {
    return false;
  }

  try {
    await send(
      "rest-timers",
      { timerId },
      {
        delaySeconds,
        retentionSeconds: Math.max(3600, delaySeconds + 600),
        idempotencyKey: timerId,
      }
    );
    return true;
  } catch (err) {
    console.warn("Vercel Queue schedule failed:", err);
    return false;
  }
}

export async function scheduleViaQStash({
  timerId,
  delaySeconds,
  baseUrl,
}: {
  timerId: string;
  delaySeconds: number;
  baseUrl: string;
}): Promise<boolean> {
  const token = process.env.QSTASH_TOKEN;
  if (!token || isLocalUrl(baseUrl)) {
    return false;
  }

  const qstashBase = (process.env.QSTASH_URL || "https://qstash.upstash.io").replace(/\/$/, "");
  const destination = `${baseUrl}/api/timer/dispatch`;

  try {
    const res = await fetch(`${qstashBase}/v2/publish/${destination}`, {
      method: "POST",
      headers: {
        Authorization: `Bearer ${token}`,
        "Content-Type": "application/json",
        "Upstash-Delay": `${delaySeconds}s`,
        "Upstash-Retries": "2",
        "Upstash-Forward-x-timer-dispatch-secret": signDispatchToken(timerId),
      },
      body: JSON.stringify({ timerId }),
    });

    if (!res.ok) {
      const errText = await res.text().catch(() => "");
      console.warn("QStash publish failed:", res.status, errText);
      return false;
    }

    return true;
  } catch (err) {
    console.warn("QStash schedule error:", err);
    return false;
  }
}

export async function deliverTimerPush(
  timerId: string,
  targetTimestamp: number
): Promise<void> {
  const remainingMs = targetTimestamp - Date.now();
  if (remainingMs > 0) {
    // 500ms grace period so in-app completion/cancellation lands before push fires
    await new Promise((resolve) => setTimeout(resolve, remainingMs + 500));
  }

  // Atomic claim: prevents duplicate push delivery if two deliveries overlap
  const claimed = await prisma.scheduledTimer.updateMany({
    where: {
      timerId,
      isCancelled: false,
      isSent: false,
    },
    data: { isSent: true },
  });

  if (claimed.count === 1) {
    const fresh = await prisma.scheduledTimer.findUnique({
      where: { timerId },
    });

    if (fresh) {
      const sub = await prisma.pushSubscription.findUnique({
        where: { endpoint: fresh.endpoint },
      });

      const wp = getWebPush();
      if (sub && wp) {
        const pushSubscription = {
          endpoint: sub.endpoint,
          keys: {
            p256dh: sub.p256dh,
            auth: sub.auth,
          },
        };

        const payload = JSON.stringify({
          title: fresh.title,
          body: fresh.body,
        });

        await wp.sendNotification(pushSubscription, payload).catch(async (err: unknown) => {
          const pushErr = err as { statusCode?: number; message?: string };
          console.warn("Failed to deliver Web Push:", pushErr?.statusCode || pushErr?.message);
          if (pushErr?.statusCode === 404 || pushErr?.statusCode === 410) {
            await prisma.pushSubscription
              .deleteMany({
                where: { endpoint: sub.endpoint },
              })
              .catch(() => {});
          }
        });
      }
    }
  }

  // Opportunistic cleanup of stale completed/cancelled timers older than 24h
  const staleCutoff = new Date(Date.now() - 24 * 60 * 60 * 1000);
  await prisma.scheduledTimer
    .deleteMany({
      where: {
        createdAt: { lt: staleCutoff },
        OR: [{ isSent: true }, { isCancelled: true }],
      },
    })
    .catch(() => {});
}

export async function scheduleOrDispatchTimerHop({
  timerId,
  targetTimestamp,
  baseUrl,
}: {
  timerId: string;
  targetTimestamp: number;
  baseUrl: string;
}): Promise<void> {
  const remainingMs = targetTimestamp - Date.now();

  if (remainingMs <= 50_000) {
    await deliverTimerPush(timerId, targetTimestamp);
  } else {
    // Wait 45s, then dispatch next hop
    await new Promise((resolve) => setTimeout(resolve, 45_000));

    const fresh = await prisma.scheduledTimer.findUnique({
      where: { timerId },
    });

    if (fresh && !fresh.isCancelled && !fresh.isSent) {
      await fetch(`${baseUrl}/api/timer/dispatch`, {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          "x-timer-dispatch-secret": signDispatchToken(timerId),
        },
        body: JSON.stringify({ timerId }),
      }).catch((err) => console.warn("Timer dispatch chain failed:", err));
    }
  }
}
