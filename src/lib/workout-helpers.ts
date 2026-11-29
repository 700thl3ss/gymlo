import { prisma } from "./prisma";

export function clampNonNegativeFloat(val: unknown, max = 50_000): number {
  const num = typeof val === "number" ? val : parseFloat(String(val ?? ""));
  if (!Number.isFinite(num) || num < 0) return 0;
  return Math.min(num, max);
}

export function clampNonNegativeInt(val: unknown, max = 10_000): number {
  const num = typeof val === "number" ? val : parseInt(String(val ?? ""), 10);
  if (!Number.isFinite(num) || num < 0) return 0;
  return Math.min(Math.floor(num), max);
}

export function sortSetsByRoutineOrder<
  T extends { exerciseId: string; setNumber: number }
>(
  sets: T[],
  routineExercises?: Array<{ exerciseId?: string; exercise?: { id?: string } | null; orderIndex?: number | null }> | null
): T[] {
  if (!routineExercises || routineExercises.length === 0) {
    return [...sets].sort((a, b) => a.setNumber - b.setNumber);
  }

  const orderMap = new Map<string, number>();
  routineExercises.forEach((re, idx) => {
    const exId = re.exerciseId || re.exercise?.id;
    if (exId && !orderMap.has(exId)) {
      orderMap.set(exId, re.orderIndex ?? idx);
    }
  });

  return [...sets].sort((a, b) => {
    const orderA = orderMap.has(a.exerciseId) ? (orderMap.get(a.exerciseId) as number) : 9999;
    const orderB = orderMap.has(b.exerciseId) ? (orderMap.get(b.exerciseId) as number) : 9999;
    if (orderA !== orderB) return orderA - orderB;
    return a.setNumber - b.setNumber;
  });
}

export interface PreviousSetSummary {
  exerciseId: string;
  workoutSessionId: string;
  setNumber: number;
  weight: number;
  reps: number;
  setType: string;
  rpe: number | null;
  notes: string | null;
}

/**
 * Fetches sets from the single most recent completed workout session per exercise,
 * scoped to the user (and routineId if provided), ordered by setNumber ascending.
 */
export async function getLastSessionSetsByExercise(
  userId: string,
  exerciseIds: string[],
  opts: { routineId?: string | null; excludeWorkoutId?: string } = {}
): Promise<Record<string, PreviousSetSummary[]>> {
  const result: Record<string, PreviousSetSummary[]> = {};
  if (exerciseIds.length === 0) return result;

  const recentSets = await prisma.workoutSet.findMany({
    where: {
      exerciseId: { in: exerciseIds },
      isCompleted: true,
      workoutSession: {
        userId,
        completedAt: { not: null },
        ...(opts.excludeWorkoutId ? { id: { not: opts.excludeWorkoutId } } : {}),
        ...(opts.routineId ? { routineId: opts.routineId } : {}),
      },
    },
    orderBy: [
      { workoutSession: { completedAt: "desc" } },
      { setNumber: "asc" },
    ],
    select: {
      exerciseId: true,
      workoutSessionId: true,
      setNumber: true,
      weight: true,
      reps: true,
      setType: true,
      rpe: true,
      notes: true,
    },
  });

  const latestSessionByExercise = new Map<string, string>();

  for (const s of recentSets) {
    const latestSessionId = latestSessionByExercise.get(s.exerciseId);
    if (!latestSessionId) {
      latestSessionByExercise.set(s.exerciseId, s.workoutSessionId);
      result[s.exerciseId] = [s];
    } else if (latestSessionId === s.workoutSessionId) {
      result[s.exerciseId].push(s);
    }
  }

  for (const exId of exerciseIds) {
    if (!result[exId]) {
      result[exId] = [];
    } else {
      result[exId].sort((a, b) => a.setNumber - b.setNumber);
    }
  }

  return result;
}
