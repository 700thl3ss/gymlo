import { NextResponse } from "next/server";
import { prisma } from "@/lib/prisma";
import { getSessionUser } from "@/lib/auth";
import { calculateEstimated1RM } from "@/lib/utils";

export async function GET(request: Request) {
  try {
    const user = await getSessionUser(request);
    if (!user) {
      return NextResponse.json({
        success: true,
        records: [],
        stats: {
          totalWorkouts: 0,
          totalLifetimeVolume: 0,
          totalCompletedSets: 0,
          totalHours: 0,
        },
      });
    }
    const userId = user.id;

    // 1. Fetch completed workouts and completed sets to compute authoritative PRs & stats
    const workouts = await prisma.workoutSession.findMany({
      where: {
        userId,
        completedAt: { not: null },
      },
      select: {
        durationSeconds: true,
        sets: {
          where: { isCompleted: true },
          select: {
            exerciseId: true,
            setType: true,
            weight: true,
            reps: true,
            exercise: {
              select: {
                name: true,
                primaryMuscle: true,
              },
            },
          },
        },
      },
    });

    const recordsByExercise: Record<
      string,
      {
        exerciseName: string;
        primaryMuscle: string;
        maxWeight: number;
        repsAtMaxWeight: number;
        est1RM: number;
      }
    > = {};

    let totalLifetimeVolume = 0;
    let totalCompletedSets = 0;
    let totalSeconds = 0;

    for (const w of workouts) {
      totalCompletedSets += w.sets.length;
      totalSeconds += w.durationSeconds;

      for (const s of w.sets) {
        totalLifetimeVolume += s.weight * s.reps;

        if (!s.exercise || s.setType === "WARMUP" || s.weight <= 0 || s.reps <= 0) {
          continue;
        }

        if (!recordsByExercise[s.exerciseId]) {
          recordsByExercise[s.exerciseId] = {
            exerciseName: s.exercise.name,
            primaryMuscle: s.exercise.primaryMuscle,
            maxWeight: 0,
            repsAtMaxWeight: 0,
            est1RM: 0,
          };
        }

        const group = recordsByExercise[s.exerciseId];
        if (s.weight > group.maxWeight) {
          group.maxWeight = s.weight;
          group.repsAtMaxWeight = s.reps;
        } else if (s.weight === group.maxWeight && s.reps > group.repsAtMaxWeight) {
          group.repsAtMaxWeight = s.reps;
        }

        const est = calculateEstimated1RM(s.weight, s.reps);
        if (est > group.est1RM) {
          group.est1RM = est;
        }
      }
    }

    // 2. Fallback for any unlinked PersonalRecord entries (workoutSetId === null)
    const legacyRecords = await prisma.personalRecord.findMany({
      where: {
        userId,
        workoutSetId: null,
      },
      include: {
        exercise: {
          select: {
            name: true,
            primaryMuscle: true,
          },
        },
      },
    });

    for (const rec of legacyRecords) {
      if (!rec.exercise) continue;
      if (!recordsByExercise[rec.exerciseId]) {
        recordsByExercise[rec.exerciseId] = {
          exerciseName: rec.exercise.name,
          primaryMuscle: rec.exercise.primaryMuscle,
          maxWeight: 0,
          repsAtMaxWeight: 0,
          est1RM: 0,
        };
      }
      const group = recordsByExercise[rec.exerciseId];
      if (rec.recordType === "MAX_WEIGHT" && rec.value > group.maxWeight) {
        group.maxWeight = rec.value;
      }
      if (rec.recordType === "ESTIMATED_1RM" && rec.value > group.est1RM) {
        group.est1RM = rec.value;
      }
    }

    for (const group of Object.values(recordsByExercise)) {
      if (group.est1RM === 0 && group.maxWeight > 0) {
        group.est1RM = calculateEstimated1RM(group.maxWeight, group.repsAtMaxWeight || 1);
      }
    }

    const sortedRecords = Object.values(recordsByExercise).sort((a, b) =>
      a.exerciseName.localeCompare(b.exerciseName)
    );

    return NextResponse.json({
      success: true,
      records: sortedRecords,
      stats: {
        totalWorkouts: workouts.length,
        totalLifetimeVolume: Math.round(totalLifetimeVolume),
        totalCompletedSets,
        totalHours: Math.round((totalSeconds / 3600) * 10) / 10,
      },
    });
  } catch (error) {
    console.error("Failed to fetch records & stats:", error);
    return NextResponse.json(
      { success: false, error: "Failed to fetch stats" },
      { status: 500 }
    );
  }
}
