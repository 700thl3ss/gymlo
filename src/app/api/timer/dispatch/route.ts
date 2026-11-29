import { NextResponse, after } from "next/server";
import { prisma } from "@/lib/prisma";
import {
  deliverTimerPush,
  getTrustedBaseUrl,
  scheduleOrDispatchTimerHop,
  verifyDispatchToken,
} from "@/lib/timer-dispatch";

export const maxDuration = 60;

export async function POST(request: Request) {
  try {
    const { timerId } = await request.json();

    if (typeof timerId !== "string" || !timerId) {
      return NextResponse.json({ success: false, error: "Missing timerId" }, { status: 400 });
    }

    const token = request.headers.get("x-timer-dispatch-secret");
    if (!verifyDispatchToken(timerId, token)) {
      return NextResponse.json({ success: false, error: "Forbidden" }, { status: 403 });
    }

    const timer = await prisma.scheduledTimer.findUnique({
      where: { timerId },
    });

    if (!timer || timer.isCancelled || timer.isSent) {
      return NextResponse.json({ success: true, stopped: true });
    }

    const remainingMs = timer.targetTimestamp - Date.now();
    if (remainingMs <= 10_000) {
      // QStash or final hop arrived at targetTimestamp: deliver synchronously so serverless won't freeze mid-send
      await deliverTimerPush(timerId, timer.targetTimestamp);
      return NextResponse.json({ success: true, delivered: true });
    }

    const baseUrl = getTrustedBaseUrl(request);

    after(async () => {
      await scheduleOrDispatchTimerHop({
        timerId,
        targetTimestamp: timer.targetTimestamp,
        baseUrl,
      });
    });

    return NextResponse.json({ success: true, dispatched: true });
  } catch (error) {
    console.error("Timer dispatch error:", error);
    return NextResponse.json(
      { success: false, error: "Failed in timer dispatch" },
      { status: 500 }
    );
  }
}
