import { NextResponse, after } from "next/server";
import { prisma } from "@/lib/prisma";
import { getSessionUser } from "@/lib/auth";
import {
  getTrustedBaseUrl,
  scheduleOrDispatchTimerHop,
  scheduleViaQStash,
  scheduleViaVercelQueue,
} from "@/lib/timer-dispatch";

export const maxDuration = 60;

export async function POST(request: Request) {
  try {
    const user = await getSessionUser(request);
    if (!user) {
      return NextResponse.json({ success: false, error: "Authentication required" }, { status: 401 });
    }

    const body = await request.json();
    const { timerId, subscription, delaySeconds, title, body: notifBody } = body;

    if (
      typeof timerId !== "string" ||
      !timerId ||
      timerId.length > 100 ||
      !subscription ||
      typeof subscription.endpoint !== "string"
    ) {
      return NextResponse.json(
        { success: false, error: "Missing or invalid required fields" },
        { status: 400 }
      );
    }

    let parsedEndpoint: URL;
    try {
      parsedEndpoint = new URL(subscription.endpoint);
      if (parsedEndpoint.protocol !== "https:") {
        throw new Error("Non-HTTPS endpoint");
      }
    } catch {
      return NextResponse.json(
        { success: false, error: "Invalid push subscription endpoint" },
        { status: 400 }
      );
    }

    const parsedDelay = Number(delaySeconds);
    if (!Number.isFinite(parsedDelay) || parsedDelay < 1) {
      return NextResponse.json(
        { success: false, error: "Invalid delaySeconds" },
        { status: 400 }
      );
    }
    const clampedDelaySeconds = Math.min(1800, Math.round(parsedDelay));

    // 1. Upsert subscription in DB bound to authenticated user
    await prisma.pushSubscription.upsert({
      where: { endpoint: subscription.endpoint },
      create: {
        userId: user.id,
        endpoint: subscription.endpoint,
        p256dh: String(subscription.keys?.p256dh || ""),
        auth: String(subscription.keys?.auth || ""),
      },
      update: {
        userId: user.id,
        p256dh: String(subscription.keys?.p256dh || ""),
        auth: String(subscription.keys?.auth || ""),
      },
    });

    const targetTimestamp = Date.now() + clampedDelaySeconds * 1000;
    const safeTitle =
      typeof title === "string" && title.trim()
        ? title.trim().slice(0, 100)
        : "Rest Timer Done! 🔔";
    const safeBody =
      typeof notifBody === "string" && notifBody.trim()
        ? notifBody.trim().slice(0, 200)
        : "Your rest period is over. Time for your next set!";

    // 2. Cancel any previous pending timers for this endpoint to prevent duplicates
    await prisma.scheduledTimer.updateMany({
      where: {
        endpoint: subscription.endpoint,
        isSent: false,
        isCancelled: false,
      },
      data: { isCancelled: true },
    });

    // 3. Upsert this scheduled timer
    await prisma.scheduledTimer.upsert({
      where: { timerId },
      create: {
        timerId,
        endpoint: subscription.endpoint,
        targetTimestamp,
        title: safeTitle,
        body: safeBody,
        isCancelled: false,
        isSent: false,
      },
      update: {
        endpoint: subscription.endpoint,
        targetTimestamp,
        title: safeTitle,
        body: safeBody,
        isCancelled: false,
        isSent: false,
      },
    });

    const baseUrl = getTrustedBaseUrl(request);

    // 4. Prefer native Vercel Queues on Vercel, then QStash if configured, then after() locally
    let provider: "vercel-queue" | "qstash" | "after" = "after";

    const queuedVercel = await scheduleViaVercelQueue({
      timerId,
      delaySeconds: clampedDelaySeconds,
    });

    if (queuedVercel) {
      provider = "vercel-queue";
    } else {
      const queuedQStash = await scheduleViaQStash({
        timerId,
        delaySeconds: clampedDelaySeconds,
        baseUrl,
      });

      if (queuedQStash) {
        provider = "qstash";
      } else {
        after(async () => {
          await scheduleOrDispatchTimerHop({ timerId, targetTimestamp, baseUrl });
        });
      }
    }

    return NextResponse.json({
      success: true,
      timerId,
      scheduled: true,
      provider,
    });
  } catch (error) {
    console.error("Timer schedule error:", error);
    return NextResponse.json(
      { success: false, error: "Failed to schedule timer" },
      { status: 500 }
    );
  }
}
