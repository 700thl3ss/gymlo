import { NextResponse } from "next/server";
import { prisma } from "@/lib/prisma";
import { getSessionUser } from "@/lib/auth";
import { VALID_CARDIO_ACTIVITIES, VALID_CARDIO_INTENSITIES } from "@/lib/constants";
import { clampNonNegativeFloat, clampNonNegativeInt } from "@/lib/workout-helpers";

export async function GET(request: Request) {
  try {
    const user = await getSessionUser(request);
    if (!user) {
      return NextResponse.json({ success: true, cardio: null, cardioSessions: [] });
    }
    const userId = user.id;

    const { searchParams } = new URL(request.url);
    const active = searchParams.get("active");

    if (active === "true") {
      const activeCardio = await prisma.cardioSession.findFirst({
        where: { userId, completedAt: null },
        orderBy: { startedAt: "desc" },
      });
      return NextResponse.json({ success: true, cardio: activeCardio });
    }

    // Only return completed cardio sessions in history/calendar views
    const cardioSessions = await prisma.cardioSession.findMany({
      where: { userId, completedAt: { not: null } },
      orderBy: { startedAt: "desc" },
      take: 200,
    });

    return NextResponse.json({ success: true, cardioSessions });
  } catch (error) {
    console.error("Failed to fetch cardio sessions:", error);
    return NextResponse.json(
      { success: false, error: "Failed to fetch cardio sessions" },
      { status: 500 }
    );
  }
}

export async function POST(request: Request) {
  try {
    const user = await getSessionUser(request);
    if (!user) {
      return NextResponse.json(
        { success: false, error: "Please log in or create an account to log cardio." },
        { status: 401 }
      );
    }

    const body = await request.json();
    const rawActivity = typeof body.activityType === "string" ? body.activityType.toLowerCase() : "run";
    const activityType = (VALID_CARDIO_ACTIVITIES as readonly string[]).includes(rawActivity)
      ? rawActivity
      : "run";

    const rawIntensity = typeof body.intensity === "string" ? body.intensity : "Moderate";
    const intensity = (VALID_CARDIO_INTENSITIES as readonly string[]).includes(rawIntensity)
      ? rawIntensity
      : "Moderate";

    const distanceUnit = body.distanceUnit === "km" ? "km" : "miles";
    const notes = typeof body.notes === "string" && body.notes.trim() ? body.notes.trim().slice(0, 500) : null;
    const isLive = Boolean(body.isLive);

    let workoutSessionId: string | null = null;
    if (typeof body.workoutSessionId === "string" && body.workoutSessionId) {
      const ownedWorkout = await prisma.workoutSession.findFirst({
        where: { id: body.workoutSessionId, userId: user.id },
        select: { id: true },
      });
      if (ownedWorkout) {
        workoutSessionId = ownedWorkout.id;
      }
    }

    const session = await prisma.cardioSession.create({
      data: {
        userId: user.id,
        activityType,
        durationMinutes: clampNonNegativeInt(body.durationMinutes, 1440),
        durationSeconds: clampNonNegativeInt(body.durationSeconds, 86400),
        distance: clampNonNegativeFloat(body.distance, 500),
        distanceUnit,
        intensity,
        notes,
        workoutSessionId,
        startedAt: new Date(),
        completedAt: isLive ? null : new Date(),
      },
    });

    return NextResponse.json({ success: true, cardio: session });
  } catch (error) {
    console.error("Failed to create cardio session:", error);
    return NextResponse.json(
      { success: false, error: "Failed to create cardio session" },
      { status: 500 }
    );
  }
}
