import { NextResponse } from "next/server";
import { prisma } from "@/lib/prisma";
import { getSessionUser } from "@/lib/auth";
import { clampNonNegativeInt } from "@/lib/workout-helpers";

export async function GET(request: Request) {
  try {
    const user = await getSessionUser(request);
    if (!user) {
      return NextResponse.json({ success: true, routines: [] });
    }

    const routines = await prisma.routine.findMany({
      where: { userId: user.id },
      include: {
        exercises: {
          include: {
            exercise: true,
          },
          orderBy: {
            orderIndex: "asc",
          },
        },
      },
      orderBy: [
        { orderIndex: "asc" },
        { createdAt: "asc" },
      ],
    });

    return NextResponse.json({ success: true, routines });
  } catch (error) {
    console.error("Failed to fetch routines:", error);
    return NextResponse.json(
      { success: false, error: "Failed to fetch routines" },
      { status: 500 }
    );
  }
}

export async function POST(request: Request) {
  try {
    const user = await getSessionUser(request);
    if (!user) {
      return NextResponse.json(
        { success: false, error: "Please log in or create an account to create a routine." },
        { status: 401 }
      );
    }

    const body = await request.json();
    const name = typeof body.name === "string" ? body.name.trim().slice(0, 120) : "";
    const description =
      typeof body.description === "string" && body.description.trim()
        ? body.description.trim().slice(0, 500)
        : null;
    const exercises = Array.isArray(body.exercises) ? body.exercises : [];

    if (!name) {
      return NextResponse.json(
        { success: false, error: "Routine name is required" },
        { status: 400 }
      );
    }

    const existingCount = await prisma.routine.count({
      where: { userId: user.id },
    });

    interface RoutineExerciseInput {
      exerciseId?: unknown;
      targetSets?: unknown;
      targetReps?: unknown;
      notes?: unknown;
    }

    const routine = await prisma.routine.create({
      data: {
        name,
        description,
        userId: user.id,
        orderIndex: existingCount,
        exercises: {
          create: (exercises as RoutineExerciseInput[])
            .filter((item): item is RoutineExerciseInput & { exerciseId: string } =>
              Boolean(item && typeof item.exerciseId === "string" && item.exerciseId)
            )
            .map((item, idx) => ({
              exerciseId: item.exerciseId,
              orderIndex: idx,
              targetSets: Math.max(1, Math.min(50, clampNonNegativeInt(item.targetSets, 50) || 2)),
              targetReps: typeof item.targetReps === "string" ? item.targetReps.slice(0, 30) : "8-12",
              notes: typeof item.notes === "string" && item.notes.trim() ? item.notes.trim().slice(0, 500) : null,
            })),
        },
      },
      include: {
        exercises: {
          include: {
            exercise: true,
          },
          orderBy: {
            orderIndex: "asc",
          },
        },
      },
    });

    return NextResponse.json({ success: true, routine });
  } catch (error) {
    console.error("Failed to create routine:", error);
    return NextResponse.json(
      { success: false, error: "Failed to create routine" },
      { status: 500 }
    );
  }
}

export async function PATCH(request: Request) {
  try {
    const user = await getSessionUser(request);
    if (!user) {
      return NextResponse.json(
        { success: false, error: "Authentication required" },
        { status: 401 }
      );
    }

    const body = await request.json();
    const orderedIds: unknown = body.orderedIds;
    if (!Array.isArray(orderedIds) || orderedIds.length === 0) {
      return NextResponse.json(
        { success: false, error: "orderedIds array is required" },
        { status: 400 }
      );
    }

    const validIds = orderedIds.filter((id): id is string => typeof id === "string" && id.length > 0);
    await prisma.$transaction(
      validIds.map((id, idx) =>
        prisma.routine.updateMany({
          where: { id, userId: user.id },
          data: { orderIndex: idx },
        })
      )
    );

    return NextResponse.json({ success: true });
  } catch (error) {
    console.error("Failed to reorder routines:", error);
    return NextResponse.json(
      { success: false, error: "Failed to reorder routines" },
      { status: 500 }
    );
  }
}
