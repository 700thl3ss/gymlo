import { NextResponse } from "next/server";
import { prisma } from "@/lib/prisma";
import { getSessionUser } from "@/lib/auth";
import { VALID_CARDIO_ACTIVITIES, VALID_CARDIO_INTENSITIES } from "@/lib/constants";
import { clampNonNegativeFloat, clampNonNegativeInt } from "@/lib/workout-helpers";

export async function GET(
  request: Request,
  { params }: { params: Promise<{ id: string }> }
) {
  try {
    const user = await getSessionUser(request);
    if (!user) {
      return NextResponse.json({ success: false, error: "Authentication required" }, { status: 401 });
    }

    const { id } = await params;
    const cardio = await prisma.cardioSession.findFirst({
      where: { id, userId: user.id },
    });

    if (!cardio) {
      return NextResponse.json({ success: false, error: "Not found" }, { status: 404 });
    }

    return NextResponse.json({ success: true, cardio });
  } catch (error) {
    console.error("Failed to get cardio:", error);
    return NextResponse.json(
      { success: false, error: "Failed to get cardio" },
      { status: 500 }
    );
  }
}

export async function PATCH(
  request: Request,
  { params }: { params: Promise<{ id: string }> }
) {
  try {
    const user = await getSessionUser(request);
    if (!user) {
      return NextResponse.json({ success: false, error: "Authentication required" }, { status: 401 });
    }

    const { id } = await params;
    const existing = await prisma.cardioSession.findFirst({
      where: { id, userId: user.id },
      select: { id: true },
    });

    if (!existing) {
      return NextResponse.json({ success: false, error: "Not found" }, { status: 404 });
    }

    const body = await request.json();
    const updateData: Record<string, unknown> = {};

    if (typeof body.activityType === "string") {
      const lowered = body.activityType.toLowerCase();
      if ((VALID_CARDIO_ACTIVITIES as readonly string[]).includes(lowered)) {
        updateData.activityType = lowered;
      }
    }
    if (body.distance !== undefined) {
      updateData.distance = clampNonNegativeFloat(body.distance, 500);
    }
    if (body.distanceUnit !== undefined) {
      updateData.distanceUnit = body.distanceUnit === "km" ? "km" : "miles";
    }
    if (typeof body.intensity === "string") {
      if ((VALID_CARDIO_INTENSITIES as readonly string[]).includes(body.intensity)) {
        updateData.intensity = body.intensity;
      }
    }
    if (body.notes !== undefined) {
      updateData.notes =
        typeof body.notes === "string" && body.notes.trim() ? body.notes.trim().slice(0, 500) : null;
    }
    if (body.durationMinutes !== undefined) {
      updateData.durationMinutes = clampNonNegativeInt(body.durationMinutes, 1440);
    }
    if (body.durationSeconds !== undefined) {
      updateData.durationSeconds = clampNonNegativeInt(body.durationSeconds, 86400);
    }
    if (body.finish) {
      updateData.completedAt = new Date();
    }

    const cardio = await prisma.cardioSession.update({
      where: { id },
      data: updateData,
    });

    return NextResponse.json({ success: true, cardio });
  } catch (error) {
    console.error("Failed to update cardio:", error);
    return NextResponse.json(
      { success: false, error: "Failed to update cardio" },
      { status: 500 }
    );
  }
}

export async function DELETE(
  request: Request,
  { params }: { params: Promise<{ id: string }> }
) {
  try {
    const user = await getSessionUser(request);
    if (!user) {
      return NextResponse.json({ success: false, error: "Authentication required" }, { status: 401 });
    }

    const { id } = await params;
    const deleted = await prisma.cardioSession.deleteMany({
      where: { id, userId: user.id },
    });

    if (deleted.count === 0) {
      return NextResponse.json({ success: false, error: "Not found" }, { status: 404 });
    }

    return NextResponse.json({ success: true });
  } catch (error) {
    console.error("Failed to delete cardio:", error);
    return NextResponse.json(
      { success: false, error: "Failed to delete cardio" },
      { status: 500 }
    );
  }
}
