import { NextResponse } from "next/server";
import { prisma } from "@/lib/prisma";
import { getSessionUser } from "@/lib/auth";
import {
  getLastSessionSetsByExercise,
  sortSetsByRoutineOrder,
} from "@/lib/workout-helpers";

export async function POST(request: Request) {
  try {
    const user = await getSessionUser(request);
    if (!user) {
      return NextResponse.json(
        { success: false, error: "Please log in or create an account to start a workout." },
        { status: 401 }
      );
    }
    const userId = user.id;

    const body = await request.json();
    const routineId = typeof body.routineId === "string" && body.routineId ? body.routineId : null;
    const rawName = typeof body.name === "string" ? body.name.trim().slice(0, 120) : "";

    let workoutName = rawName || "Quick Workout";
    const initialSetsData: Array<{
      exerciseId: string;
      setNumber: number;
      setType: string;
      weight: number;
      reps: number;
      notes?: string | null;
    }> = [];

    let validRoutineId: string | null = null;

    if (routineId) {
      const routine = await prisma.routine.findFirst({
        where: { id: routineId, userId },
        include: {
          exercises: {
            orderBy: { orderIndex: "asc" },
          },
        },
      });

      if (!routine) {
        return NextResponse.json(
          { success: false, error: "Routine not found." },
          { status: 404 }
        );
      }

      validRoutineId = routine.id;
      workoutName = routine.name;

      const exerciseIds = routine.exercises.map((re) => re.exerciseId);
      const lastSessionMap = await getLastSessionSetsByExercise(userId, exerciseIds, {
        routineId: routine.id,
      });

      for (const re of routine.exercises) {
        const prevSets = lastSessionMap[re.exerciseId] || [];
        const fallbackPrev = prevSets[prevSets.length - 1];

        let parsedNotesWeight = 0;
        if (prevSets.length === 0 && re.notes) {
          const parentheticalWeight = re.notes.match(/\((\d+(\.\d+)?)\s*lbs\)/i);
          if (parentheticalWeight) {
            parsedNotesWeight = parseFloat(parentheticalWeight[1]);
          } else {
            const atWeight = re.notes.match(/@\s*(\d+(\.\d+)?)\s*lbs/i);
            if (atWeight) {
              parsedNotesWeight = parseFloat(atWeight[1]);
            }
          }
        }

        let parsedTargetReps = 8;
        if (re.targetReps) {
          const repMatch = re.targetReps.match(/(\d+)/);
          if (repMatch) parsedTargetReps = parseInt(repMatch[1], 10);
        }

        const numSets = Math.max(1, re.targetSets || 2);
        for (let s = 1; s <= numSets; s++) {
          const matchedPrev = prevSets.find((ps) => ps.setNumber === s) || fallbackPrev;
          const defaultWeight = matchedPrev ? matchedPrev.weight : parsedNotesWeight;
          const defaultReps = matchedPrev ? matchedPrev.reps : parsedTargetReps;
          const defaultNotes = matchedPrev?.notes || re.notes || null;

          initialSetsData.push({
            exerciseId: re.exerciseId,
            setNumber: s,
            setType: "NORMAL",
            weight: defaultWeight,
            reps: defaultReps,
            notes: defaultNotes,
          });
        }
      }
    }

    const txResult = await prisma.$transaction(async (tx) => {
      const existingActive = await tx.workoutSession.findFirst({
        where: {
          userId,
          completedAt: null,
        },
        select: { id: true },
      });

      if (existingActive) {
        return { conflictId: existingActive.id, session: null };
      }

      const created = await tx.workoutSession.create({
        data: {
          name: workoutName,
          routineId: validRoutineId,
          userId,
          startedAt: new Date(),
          sets: {
            create: initialSetsData,
          },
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
            orderBy: {
              setNumber: "asc",
            },
          },
        },
      });

      return { conflictId: null, session: created };
    });

    if (txResult.conflictId) {
      return NextResponse.json(
        {
          success: false,
          error:
            "You already have an active workout session in progress. Please finish or discard it first.",
          activeWorkoutId: txResult.conflictId,
        },
        { status: 400 }
      );
    }

    const session = txResult.session!;
    if (session.routine?.exercises?.length) {
      session.sets = sortSetsByRoutineOrder(session.sets, session.routine.exercises);
    }

    return NextResponse.json({ success: true, workout: session });
  } catch (error) {
    console.error("Failed to start workout:", error);
    return NextResponse.json(
      { success: false, error: "Failed to start workout" },
      { status: 500 }
    );
  }
}
