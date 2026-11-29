import { NextResponse } from "next/server";
import { prisma } from "@/lib/prisma";
import { getSessionUser } from "@/lib/auth";

export async function POST(request: Request) {
  try {
    const user = await getSessionUser(request);
    if (!user) {
      return NextResponse.json({ success: false, error: "Authentication required" }, { status: 401 });
    }

    const { timerId } = await request.json();

    if (typeof timerId !== "string" || !timerId) {
      return NextResponse.json({ success: false, error: "Missing timerId" }, { status: 400 });
    }

    const userSubs = await prisma.pushSubscription.findMany({
      where: { userId: user.id },
      select: { endpoint: true },
    });
    const endpoints = userSubs.map((s) => s.endpoint);

    if (endpoints.length > 0) {
      await prisma.scheduledTimer.updateMany({
        where: {
          timerId,
          endpoint: { in: endpoints },
        },
        data: { isCancelled: true },
      });
    }

    return NextResponse.json({ success: true, cancelled: true });
  } catch (error) {
    console.error("Timer cancel error:", error);
    return NextResponse.json(
      { success: false, error: "Failed to cancel timer" },
      { status: 500 }
    );
  }
}
