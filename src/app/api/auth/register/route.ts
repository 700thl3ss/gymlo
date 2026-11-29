import { NextResponse } from "next/server";
import { prisma } from "@/lib/prisma";
import {
  hashPassword,
  createSessionToken,
  SESSION_COOKIE_NAME,
} from "@/lib/auth";
import { checkRateLimit, getClientIp } from "@/lib/rate-limit";

const EMAIL_REGEX = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;

export async function POST(request: Request) {
  try {
    const ip = getClientIp(request);
    if (!checkRateLimit(`auth:register:${ip}`, 10, 15 * 60 * 1000)) {
      return NextResponse.json(
        { success: false, error: "Too many registration attempts. Please try again later." },
        { status: 429 }
      );
    }

    const body = await request.json();
    const { email, password, name } = body;

    if (!email || typeof email !== "string" || !EMAIL_REGEX.test(email.trim()) || email.length > 254) {
      return NextResponse.json(
        { success: false, error: "Please enter a valid email address." },
        { status: 400 }
      );
    }

    if (!password || typeof password !== "string" || password.length < 6 || password.length > 72) {
      return NextResponse.json(
        { success: false, error: "Password must be between 6 and 72 characters long." },
        { status: 400 }
      );
    }

    const normalizedEmail = email.trim().toLowerCase();
    const displayName =
      (name && typeof name === "string" ? name.trim().slice(0, 80) : "") ||
      normalizedEmail.split("@")[0].slice(0, 80);

    // Check if an existing real user with a password already has this email
    const existingUser = await prisma.user.findFirst({
      where: {
        email: normalizedEmail,
        passwordHash: { not: null },
      },
    });

    if (existingUser) {
      return NextResponse.json(
        { success: false, error: "An account with this email already exists. Please log in." },
        { status: 409 }
      );
    }

    // Check how many real registered users exist in the system
    const realUserCount = await prisma.user.count({
      where: { passwordHash: { not: null } },
    });

    const hashedPassword = await hashPassword(password);
    let finalUser: { id: string; email: string | null; name: string };

    if (realUserCount === 0) {
      // Original app owner claims guest-user progress
      const claimedUser = await prisma.user.upsert({
        where: { id: "guest-user" },
        update: {
          email: normalizedEmail,
          name: displayName,
          passwordHash: hashedPassword,
        },
        create: {
          id: "guest-user",
          email: normalizedEmail,
          name: displayName,
          passwordHash: hashedPassword,
        },
        select: { id: true, email: true, name: true },
      });

      finalUser = claimedUser;
    } else {
      const newUser = await prisma.user.create({
        data: {
          email: normalizedEmail,
          name: displayName,
          passwordHash: hashedPassword,
        },
        select: { id: true, email: true, name: true },
      });

      try {
        await seedStarterRoutinesForUser(newUser.id);
      } catch (err) {
        console.warn("Could not seed starter routines:", err);
      }

      finalUser = newUser;
    }

    const token = await createSessionToken({
      userId: finalUser.id,
      email: finalUser.email,
      name: finalUser.name,
    });

    const response = NextResponse.json({
      success: true,
      user: finalUser,
      isOwner: realUserCount === 0,
    });

    response.cookies.set({
      name: SESSION_COOKIE_NAME,
      value: token,
      httpOnly: true,
      secure: process.env.NODE_ENV === "production",
      sameSite: "lax",
      maxAge: 365 * 24 * 60 * 60, // 1 year
      path: "/",
    });

    return response;
  } catch (error) {
    console.error("Registration error:", error);
    return NextResponse.json(
      { success: false, error: "Failed to create account" },
      { status: 500 }
    );
  }
}

async function seedStarterRoutinesForUser(userId: string) {
  const allExercises = await prisma.exercise.findMany({
    where: { isCustom: false },
    select: { id: true, name: true, category: true, primaryMuscle: true },
  });

  const findEx = (query: string) =>
    allExercises.find((e) => e.name.toLowerCase().includes(query.toLowerCase()));

  const bench = findEx("Barbell Bench Press") || findEx("Bench Press");
  const incline = findEx("Incline Dumbbell") || findEx("Dumbbell Chest");
  const lateral = findEx("Delt Raise") || findEx("Lateral Raise");
  const tricep = findEx("Tricep Pushdown") || findEx("Tricep");
  const latPull = findEx("Lat Pulldown");
  const row = findEx("Row");
  const curl = findEx("Curl");
  const legPress = findEx("Leg Press") || findEx("Squat");
  const legExt = findEx("Leg Extension");
  const legCurl = findEx("Leg Curl");
  const calf = findEx("Calf Raise");

  const pushExList = [bench, incline, lateral, tricep].filter(Boolean);
  if (pushExList.length > 0) {
    await prisma.routine.create({
      data: {
        name: "Push Day",
        description: "Chest, Shoulders & Triceps",
        userId,
        orderIndex: 0,
        exercises: {
          create: pushExList.map((e, idx) => ({
            exerciseId: e!.id,
            orderIndex: idx,
            targetSets: 2,
            targetReps: "8-12",
          })),
        },
      },
    });
  }

  const pullExList = [latPull, row, curl].filter(Boolean);
  if (pullExList.length > 0) {
    await prisma.routine.create({
      data: {
        name: "Pull Day",
        description: "Back & Biceps",
        userId,
        orderIndex: 1,
        exercises: {
          create: pullExList.map((e, idx) => ({
            exerciseId: e!.id,
            orderIndex: idx,
            targetSets: 2,
            targetReps: "8-12",
          })),
        },
      },
    });
  }

  const legExList = [legPress, legExt, legCurl, calf].filter(Boolean);
  if (legExList.length > 0) {
    await prisma.routine.create({
      data: {
        name: "Leg Day",
        description: "Quads, Hamstrings & Calves",
        userId,
        orderIndex: 2,
        exercises: {
          create: legExList.map((e, idx) => ({
            exerciseId: e!.id,
            orderIndex: idx,
            targetSets: 2,
            targetReps: "10-15",
          })),
        },
      },
    });
  }
}
