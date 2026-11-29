import crypto from "crypto";
import { NextResponse } from "next/server";
import { prisma } from "@/lib/prisma";
import { getSessionUser } from "@/lib/auth";
import { clampNonNegativeInt } from "@/lib/workout-helpers";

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
    const routine = await prisma.routine.findFirst({
      where: { id, userId: user.id },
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

    if (!routine) {
      return NextResponse.json(
        { success: false, error: "Routine not found" },
        { status: 404 }
      );
    }

    return NextResponse.json({ success: true, routine });
  } catch (error) {
    console.error("Failed to fetch routine:", error);
    return NextResponse.json(
      { success: false, error: "Failed to fetch routine" },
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
    const body = await request.json();
    const { name, description, exercises, ensureShareCode } = body;

    const existing = await prisma.routine.findFirst({
      where: { id, userId: user.id },
    });

    if (!existing) {
      return NextResponse.json(
        { success: false, error: "Routine not found" },
        { status: 404 }
      );
    }

    const updateData: Record<string, unknown> = {};
    if (typeof name === "string") {
      const trimmed = name.trim().slice(0, 120);
      if (!trimmed) {
        return NextResponse.json(
          { success: false, error: "Routine name cannot be empty" },
          { status: 400 }
        );
      }
      updateData.name = trimmed;
    }
    if (typeof description === "string") {
      updateData.description = description.trim() ? description.trim().slice(0, 500) : null;
    }
    if (typeof body.orderIndex === "number" && Number.isFinite(body.orderIndex)) {
      updateData.orderIndex = Math.max(0, Math.floor(body.orderIndex));
    }
    if (ensureShareCode) {
      updateData.shareCode = existing.shareCode || crypto.randomBytes(8).toString("hex");
    }

    interface RoutineExercisePatch {
      exerciseId?: unknown;
      targetSets?: unknown;
      targetReps?: unknown;
      notes?: unknown;
    }

    const updated = await prisma.$transaction(async (tx) => {
      if (Array.isArray(exercises)) {
        await tx.routineExercise.deleteMany({
          where: { routineId: id },
        });

        const validExercises = (exercises as RoutineExercisePatch[]).filter(
          (item): item is RoutineExercisePatch & { exerciseId: string } =>
            Boolean(item && typeof item.exerciseId === "string" && item.exerciseId)
        );

        if (validExercises.length > 0) {
          await tx.routineExercise.createMany({
            data: validExercises.map((item, idx) => ({
              routineId: id,
              exerciseId: item.exerciseId,
              orderIndex: idx,
              targetSets: Math.max(1, Math.min(50, clampNonNegativeInt(item.targetSets, 50) || 2)),
              targetReps: typeof item.targetReps === "string" ? item.targetReps.slice(0, 30) : "8-12",
              notes:
                typeof item.notes === "string" && item.notes.trim()
                  ? item.notes.trim().slice(0, 500)
                  : null,
            })),
          });
        }
      }

      return tx.routine.update({
        where: { id },
        data: updateData,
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
    });

    return NextResponse.json({ success: true, routine: updated });
  } catch (error) {
    console.error("Failed to update routine:", error);
    return NextResponse.json(
      { success: false, error: "Failed to update routine" },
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
    const deleted = await prisma.routine.deleteMany({
      where: { id, userId: user.id },
    });

    if (deleted.count === 0) {
      return NextResponse.json(
        { success: false, error: "Routine not found" },
        { status: 404 }
      );
    }

    return NextResponse.json({ success: true });
  } catch (error) {
    console.error("Failed to delete routine:", error);
    return NextResponse.json(
      { success: false, error: "Failed to delete routine" },
      { status: 500 }
    );
  }
}
