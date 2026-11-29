import { NextResponse } from "next/server";
import { prisma } from "@/lib/prisma";
import { getSessionUser } from "@/lib/auth";
import { VALID_SET_TYPES } from "@/lib/constants";
import {
  clampNonNegativeFloat,
  clampNonNegativeInt,
  sortSetsByRoutineOrder,
} from "@/lib/workout-helpers";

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
    const workout = await prisma.workoutSession.findFirst({
      where: { id, userId: user.id },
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
    });

    if (!workout) {
      return NextResponse.json(
        { success: false, error: "Workout not found" },
        { status: 404 }
      );
    }

    if (workout.routine?.exercises?.length) {
      workout.sets = sortSetsByRoutineOrder(workout.sets, workout.routine.exercises);
    }

    return NextResponse.json({ success: true, workout });
  } catch (error) {
    console.error("Failed to fetch workout:", error);
    return NextResponse.json(
      { success: false, error: "Failed to fetch workout" },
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
    const existing = await prisma.workoutSession.findFirst({
      where: { id, userId: user.id },
      include: { sets: true },
    });

    if (!existing) {
      return NextResponse.json(
        { success: false, error: "Workout not found" },
        { status: 404 }
      );
    }

    const body = await request.json();
    const {
      name,
      notes,
      finishWorkout,
      sets,
      addSetForExerciseId,
      removeSetId,
      addExerciseId,
      removeExerciseId,
      swapExercise,
      updateExerciseNotes,
    } = body;

    // 1. Add new exercise to active workout (scoped strictly to user's history)
    if (typeof addExerciseId === "string" && addExerciseId) {
      const existingSets = await prisma.workoutSet.findMany({
        where: { workoutSessionId: id, exerciseId: addExerciseId },
      });

      if (existingSets.length === 0) {
        const lastSet = await prisma.workoutSet.findFirst({
          where: {
            exerciseId: addExerciseId,
            isCompleted: true,
            workoutSession: {
              userId: user.id,
              ...(existing.routineId ? { routineId: existing.routineId } : {}),
            },
          },
          orderBy: { completedAt: "desc" },
        });

        await prisma.workoutSet.createMany({
          data: [
            {
              workoutSessionId: id,
              exerciseId: addExerciseId,
              setNumber: 1,
              setType: "NORMAL",
              weight: lastSet ? lastSet.weight : 0,
              reps: lastSet ? lastSet.reps : 10,
              notes: lastSet?.notes || null,
            },
            {
              workoutSessionId: id,
              exerciseId: addExerciseId,
              setNumber: 2,
              setType: "NORMAL",
              weight: lastSet ? lastSet.weight : 0,
              reps: lastSet ? lastSet.reps : 10,
              notes: lastSet?.notes || null,
            },
          ],
        });
      }
    }

    // 1b. Swap an exercise mid-workout
    if (
      swapExercise &&
      typeof swapExercise.fromExerciseId === "string" &&
      typeof swapExercise.toExerciseId === "string" &&
      swapExercise.fromExerciseId !== swapExercise.toExerciseId
    ) {
      const { fromExerciseId, toExerciseId } = swapExercise;
      const lastSet = await prisma.workoutSet.findFirst({
        where: {
          exerciseId: toExerciseId,
          isCompleted: true,
          workoutSession: {
            userId: user.id,
            ...(existing.routineId ? { routineId: existing.routineId } : {}),
          },
        },
        orderBy: { completedAt: "desc" },
      });

      await prisma.$transaction(async (tx) => {
        const fromSets = await tx.workoutSet.findMany({
          where: { workoutSessionId: id, exerciseId: fromExerciseId },
          orderBy: { setNumber: "asc" },
        });
        const count = Math.max(2, fromSets.length);
        await tx.workoutSet.deleteMany({
          where: { workoutSessionId: id, exerciseId: fromExerciseId },
        });

        const existingTarget = await tx.workoutSet.findMany({
          where: { workoutSessionId: id, exerciseId: toExerciseId },
        });
        if (existingTarget.length === 0) {
          const setsToCreate = Array.from({ length: count }, (_, idx) => ({
            workoutSessionId: id,
            exerciseId: toExerciseId,
            setNumber: idx + 1,
            setType: "NORMAL",
            weight: lastSet ? lastSet.weight : 0,
            reps: lastSet ? lastSet.reps : 10,
            notes: lastSet?.notes || null,
          }));
          await tx.workoutSet.createMany({ data: setsToCreate });
        }
      });
    }

    // 2. Remove exercise completely from active workout
    if (typeof removeExerciseId === "string" && removeExerciseId) {
      await prisma.workoutSet.deleteMany({
        where: { workoutSessionId: id, exerciseId: removeExerciseId },
      });
    }

    // 3. Add single set to an exercise in this workout
    if (typeof addSetForExerciseId === "string" && addSetForExerciseId) {
      const currentSets = await prisma.workoutSet.findMany({
        where: { workoutSessionId: id, exerciseId: addSetForExerciseId },
        orderBy: { setNumber: "desc" },
      });

      const nextNum = (currentSets[0]?.setNumber || 0) + 1;
      const lastWeight = currentSets[0]?.weight || 0;
      const lastReps = currentSets[0]?.reps || 10;

      await prisma.workoutSet.create({
        data: {
          workoutSessionId: id,
          exerciseId: addSetForExerciseId,
          setNumber: nextNum,
          setType: "NORMAL",
          weight: lastWeight,
          reps: lastReps,
          notes: currentSets[0]?.notes || null,
        },
      });
    }

    // 4. Remove a specific set atomically and renumber remaining sets
    if (typeof removeSetId === "string" && removeSetId) {
      await prisma.$transaction(async (tx) => {
        const setToDelete = await tx.workoutSet.findFirst({
          where: { id: removeSetId, workoutSessionId: id },
        });
        if (setToDelete) {
          await tx.workoutSet.delete({ where: { id: removeSetId } });
          const remaining = await tx.workoutSet.findMany({
            where: { workoutSessionId: id, exerciseId: setToDelete.exerciseId },
            orderBy: { setNumber: "asc" },
          });
          for (let i = 0; i < remaining.length; i++) {
            await tx.workoutSet.update({
              where: { id: remaining[i].id },
              data: { setNumber: i + 1 },
            });
          }
        }
      });
    }

    // 4b. Update notes across all sets for an exercise AND persist to RoutineExercise if linked
    if (updateExerciseNotes && typeof updateExerciseNotes.exerciseId === "string") {
      const exId = updateExerciseNotes.exerciseId;
      const trimmedNotes =
        typeof updateExerciseNotes.notes === "string" && updateExerciseNotes.notes.trim()
          ? updateExerciseNotes.notes.trim().slice(0, 500)
          : null;

      await prisma.workoutSet.updateMany({
        where: { workoutSessionId: id, exerciseId: exId },
        data: { notes: trimmedNotes },
      });

      if (existing.routineId) {
        await prisma.routineExercise.updateMany({
          where: { routineId: existing.routineId, exerciseId: exId },
          data: { notes: trimmedNotes },
        });
      }
    }

    interface WorkoutSetInput {
      id?: unknown;
      weight?: unknown;
      reps?: unknown;
      rpe?: unknown;
      setType?: unknown;
      isCompleted?: unknown;
      completedAt?: unknown;
      notes?: unknown;
    }

    // 5. Bulk update sets inside a transaction, scoped strictly to workoutSessionId: id
    if (Array.isArray(sets) && sets.length > 0) {
      await prisma.$transaction(
        (sets as WorkoutSetInput[])
          .filter((s): s is WorkoutSetInput & { id: string } =>
            Boolean(s && typeof s.id === "string" && s.id)
          )
          .map((s) => {
            const setType =
              typeof s.setType === "string" && (VALID_SET_TYPES as readonly string[]).includes(s.setType)
                ? s.setType
                : "NORMAL";
            const isCompleted = Boolean(s.isCompleted);
            return prisma.workoutSet.updateMany({
              where: { id: s.id, workoutSessionId: id },
              data: {
                weight: clampNonNegativeFloat(s.weight),
                reps: clampNonNegativeInt(s.reps),
                rpe:
                  s.rpe !== undefined && s.rpe !== null && s.rpe !== ""
                    ? clampNonNegativeFloat(s.rpe, 10)
                    : null,
                setType,
                isCompleted,
                completedAt: isCompleted
                  ? s.completedAt
                    ? new Date(String(s.completedAt))
                    : new Date()
                  : null,
                notes:
                  typeof s.notes === "string" && s.notes.trim()
                    ? s.notes.trim().slice(0, 500)
                    : null,
              },
            });
          })
      );
    }

    // 6. Basic info update
    const updateData: Record<string, unknown> = {};
    if (typeof name === "string" && name.trim()) {
      updateData.name = name.trim().slice(0, 120);
    }
    if (notes !== undefined) {
      updateData.notes =
        typeof notes === "string" && notes.trim() ? notes.trim().slice(0, 1000) : null;
    }

    // 7. Finish Workout logic & PR Calculation (idempotent)
    const newPRs: Array<Record<string, unknown>> = [];
    if (finishWorkout && !existing.completedAt) {
      const completedAt = new Date();
      const durationSeconds = Math.max(
        1,
        Math.floor((completedAt.getTime() - new Date(existing.startedAt).getTime()) / 1000)
      );

      updateData.completedAt = completedAt;
      updateData.durationSeconds = durationSeconds;

      const freshSets = await prisma.workoutSet.findMany({
        where: { workoutSessionId: id },
      });

      // PR = strictly highest actual weight on working sets (never warmups, never Est 1RM)
      const bestSetsInWorkout = new Map<string, (typeof freshSets)[0]>();
      for (const set of freshSets) {
        if (!set.isCompleted || set.setType === "WARMUP" || set.weight <= 0 || set.reps <= 0) {
          continue;
        }
        const currentBest = bestSetsInWorkout.get(set.exerciseId);
        if (
          !currentBest ||
          set.weight > currentBest.weight ||
          (set.weight === currentBest.weight && set.reps > currentBest.reps)
        ) {
          bestSetsInWorkout.set(set.exerciseId, set);
        }
      }

      const exerciseIds = Array.from(bestSetsInWorkout.keys());
      if (exerciseIds.length > 0) {
        // Compare against ALL prior completed working WorkoutSets for this user (and same routine if applicable? No, PersonalRecord is global, while in-workout PR badge is routine-scoped)
        const priorBestSets = await prisma.workoutSet.findMany({
          where: {
            exerciseId: { in: exerciseIds },
            isCompleted: true,
            setType: { not: "WARMUP" },
            workoutSession: {
              userId: user.id,
              completedAt: { not: null },
              id: { not: id },
            },
          },
          select: {
            exerciseId: true,
            weight: true,
          },
        });

        const priorMaxByExercise = new Map<string, number>();
        for (const ps of priorBestSets) {
          const prev = priorMaxByExercise.get(ps.exerciseId) ?? 0;
          if (ps.weight > prev) {
            priorMaxByExercise.set(ps.exerciseId, ps.weight);
          }
        }

        for (const [exerciseId, bestSet] of bestSetsInWorkout.entries()) {
          const prevMax = priorMaxByExercise.get(exerciseId) ?? 0;
          if (bestSet.weight > prevMax) {
            const pr = await prisma.personalRecord.create({
              data: {
                userId: user.id,
                exerciseId,
                recordType: "MAX_WEIGHT",
                value: bestSet.weight,
                workoutSetId: bestSet.id,
                achievedAt: completedAt,
              },
              include: { exercise: true, workoutSet: true },
            });
            newPRs.push(pr);
          }
        }
      }
    }

    const updatedWorkout = await prisma.workoutSession.update({
      where: { id },
      data: updateData,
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
    });

    if (updatedWorkout.routine?.exercises?.length) {
      updatedWorkout.sets = sortSetsByRoutineOrder(
        updatedWorkout.sets,
        updatedWorkout.routine.exercises
      );
    }

    return NextResponse.json({
      success: true,
      workout: updatedWorkout,
      newPRs,
    });
  } catch (error) {
    console.error("Failed to update workout:", error);
    return NextResponse.json(
      { success: false, error: "Failed to update workout" },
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
    const existing = await prisma.workoutSession.findFirst({
      where: { id, userId: user.id },
      include: { sets: { select: { id: true } } },
    });

    if (!existing) {
      return NextResponse.json({ success: false, error: "Workout not found" }, { status: 404 });
    }

    const setIds = existing.sets.map((s) => s.id);

    await prisma.$transaction(async (tx) => {
      if (setIds.length > 0) {
        await tx.personalRecord.deleteMany({
          where: {
            userId: user.id,
            workoutSetId: { in: setIds },
          },
        });
      }
      await tx.workoutSession.delete({
        where: { id },
      });
    });

    return NextResponse.json({ success: true });
  } catch (error) {
    console.error("Failed to delete workout:", error);
    return NextResponse.json(
      { success: false, error: "Failed to delete workout" },
      { status: 500 }
    );
  }
}
