import { handleCallback } from "@vercel/queue";
import { prisma } from "@/lib/prisma";
import { deliverTimerPush } from "@/lib/timer-dispatch";

interface TimerQueuePayload {
  timerId: string;
}

export const maxDuration = 60;

export const POST = handleCallback<TimerQueuePayload>(
  async (message) => {
    const timerId = message?.timerId;
    if (typeof timerId !== "string" || !timerId) {
      return;
    }

    const timer = await prisma.scheduledTimer.findUnique({
      where: { timerId },
    });

    if (!timer || timer.isCancelled || timer.isSent) {
      return;
    }

    await deliverTimerPush(timerId, timer.targetTimestamp);
  },
  {
    retry: (_error, metadata) => {
      if (metadata.deliveryCount >= 3) {
        return { acknowledge: true };
      }
      return { afterSeconds: 10 };
    },
  }
);
