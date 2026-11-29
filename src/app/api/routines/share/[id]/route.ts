import { NextResponse } from "next/server";
import { prisma } from "@/lib/prisma";
import { getSessionUser } from "@/lib/auth";

// GET: Preview a routine via its opt-in shareCode
export async function GET(
  _request: Request,
  { params }: { params: Promise<{ id: string }> }
) {
  try {
    const { id } = await params;
    const routine = await prisma.routine.findUnique({
      where: { shareCode: id },
      include: {
        exercises: {
          include: {
            exercise: true,
          },
          orderBy: {
            orderIndex: "asc",
          },
        },
        user: {
          select: { name: true },
        },
      },
    });

    if (!routine) {
      return NextResponse.json(
        { success: false, error: "Shared routine not found or sharing is disabled" },
        { status: 404 }
      );
    }

    return NextResponse.json({
      success: true,
      routine: {
        id: routine.id,
        shareCode: routine.shareCode,
        name: routine.name,
        description: routine.description,
        creatorName: routine.user?.name || "Gymlo Athlete",
        exercises: routine.exercises.map((re) => ({
          exerciseId: re.exerciseId,
          name: re.exercise.name,
          category: re.exercise.category,
          primaryMuscle: re.exercise.primaryMuscle,
          targetSets: re.targetSets,
          targetReps: re.targetReps,
          notes: re.notes,
        })),
      },
    });
  } catch (error) {
    console.error("Failed to fetch share routine:", error);
    return NextResponse.json(
      { success: false, error: "Failed to preview routine" },
      { status: 500 }
    );
  }
}

// POST: Clone routine by shareCode into authenticated user's library
export async function POST(
  request: Request,
  { params }: { params: Promise<{ id: string }> }
) {
  try {
    const user = await getSessionUser(request);
    if (!user) {
      return NextResponse.json(
        { success: false, error: "Please log in or create an account to import routines." },
        { status: 401 }
      );
    }

    const { id } = await params;
    const original = await prisma.routine.findUnique({
      where: { shareCode: id },
      include: {
        exercises: {
          orderBy: { orderIndex: "asc" },
        },
      },
    });

    if (!original) {
      return NextResponse.json(
        { success: false, error: "Shared routine not found" },
        { status: 404 }
      );
    }

    const userRoutinesCount = await prisma.routine.count({
      where: { userId: user.id },
    });

    const newRoutine = await prisma.routine.create({
      data: {
        name: original.name,
        description: original.description,
        userId: user.id,
        orderIndex: userRoutinesCount,
        exercises: {
          create: original.exercises.map((re, idx) => ({
            exerciseId: re.exerciseId,
            orderIndex: idx,
            targetSets: re.targetSets,
            targetReps: re.targetReps,
            notes: re.notes,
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

    return NextResponse.json({ success: true, routine: newRoutine });
  } catch (error) {
    console.error("Failed to clone shared routine:", error);
    return NextResponse.json(
      { success: false, error: "Failed to import routine" },
      { status: 500 }
    );
  }
}
