import { NextResponse } from "next/server";
import { prisma } from "@/lib/prisma";
import { getSessionUser } from "@/lib/auth";
import {
  getLastSessionSetsByExercise,
  sortSetsByRoutineOrder,
} from "@/lib/workout-helpers";

export async function GET(request: Request) {
  try {
    const user = await getSessionUser(request);
    if (!user) {
      return NextResponse.json({ success: true, workout: null });
    }
    const userId = user.id;

    const activeSession = await prisma.workoutSession.findFirst({
      where: {
        userId,
        completedAt: null,
      },
      include: {
        routine: {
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
        },
        sets: {
          include: {
            exercise: true,
          },
          orderBy: [{ setNumber: "asc" }],
        },
      },
      orderBy: {
        startedAt: "desc",
      },
    });

    if (!activeSession) {
      return NextResponse.json({ success: true, workout: null });
    }

    if (activeSession.routine?.exercises?.length) {
      activeSession.sets = sortSetsByRoutineOrder(
        activeSession.sets,
        activeSession.routine.exercises
      );
    }

    const exerciseIds = Array.from(new Set(activeSession.sets.map((s) => s.exerciseId)));
    const routineId = activeSession.routineId;

    // Batch query 1: completed working sets for PR ("PR" badge), scoped to same routineId when present
    const allTimeSets = await prisma.workoutSet.findMany({
      where: {
        exerciseId: { in: exerciseIds },
        isCompleted: true,
        setType: { not: "WARMUP" },
        workoutSession: {
          userId,
          completedAt: { not: null },
          id: { not: activeSession.id },
          ...(routineId ? { routineId } : {}),
        },
      },
      select: {
        exerciseId: true,
        weight: true,
        reps: true,
      },
    });

    // Batch query 2: sets from the single most recent completed same-routine session, in setNumber asc order
    const previousPerformances = await getLastSessionSetsByExercise(userId, exerciseIds, {
      routineId,
      excludeWorkoutId: activeSession.id,
    });

    const recordsToBeat: Record<string, { maxWeight: number; maxReps: number }> = {};

    for (const exId of exerciseIds) {
      let highestWeight = 0;
      let repsAtHighestWeight = 0;
      for (const s of allTimeSets) {
        if (s.exerciseId !== exId) continue;
        if (s.weight > highestWeight) {
          highestWeight = s.weight;
          repsAtHighestWeight = s.reps;
        } else if (s.weight === highestWeight && s.reps > repsAtHighestWeight) {
          repsAtHighestWeight = s.reps;
        }
      }
      recordsToBeat[exId] = { maxWeight: highestWeight, maxReps: repsAtHighestWeight };
    }

    return NextResponse.json({
      success: true,
      workout: activeSession,
      previousPerformances,
      recordsToBeat,
    });
  } catch (error) {
    console.error("Failed to fetch active workout:", error);
    return NextResponse.json(
      { success: false, error: "Failed to fetch active workout" },
      { status: 500 }
    );
  }
}
