import { NextResponse } from "next/server";
import { prisma } from "@/lib/prisma";
import { getSessionUser } from "@/lib/auth";
import { sortSetsByRoutineOrder } from "@/lib/workout-helpers";

export async function GET(request: Request) {
  try {
    const user = await getSessionUser(request);
    if (!user) {
      return NextResponse.json({ success: true, workouts: [] });
    }
    const userId = user.id;

    const { searchParams } = new URL(request.url);
    const rawLimit = parseInt(searchParams.get("limit") || "120", 10);
    const take = Number.isFinite(rawLimit) ? Math.max(1, Math.min(500, rawLimit)) : 120;

    const workouts = await prisma.workoutSession.findMany({
      where: {
        userId,
        completedAt: { not: null },
      },
      include: {
        routine: {
          include: {
            exercises: {
              select: { exerciseId: true, orderIndex: true },
              orderBy: { orderIndex: "asc" },
            },
          },
        },
        sets: {
          include: {
            exercise: true,
          },
          orderBy: {
            setNumber: "asc",
          },
        },
      },
      orderBy: {
        startedAt: "desc",
      },
      take,
    });

    const enhancedWorkouts = workouts.map((w) => {
      const sortedSets = w.routine?.exercises?.length
        ? sortSetsByRoutineOrder(w.sets, w.routine.exercises)
        : w.sets;

      let totalVolume = 0;
      let completedSetsCount = 0;
      const exerciseSet = new Set<string>();

      for (const set of sortedSets) {
        if (set.isCompleted) {
          completedSetsCount++;
          totalVolume += set.weight * set.reps;
        }
        exerciseSet.add(set.exercise.name);
      }

      return {
        ...w,
        sets: sortedSets,
        totalVolume,
        completedSetsCount,
        exerciseNames: Array.from(exerciseSet),
      };
    });

    return NextResponse.json({ success: true, workouts: enhancedWorkouts });
  } catch (error) {
    console.error("Failed to fetch workouts:", error);
    return NextResponse.json(
      { success: false, error: "Failed to fetch workouts" },
      { status: 500 }
    );
  }
}
