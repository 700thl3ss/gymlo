import { NextResponse } from "next/server";
import { prisma } from "@/lib/prisma";
import { getSessionUser } from "@/lib/auth";

export async function GET(request: Request) {
  try {
    const user = await getSessionUser(request);
    const { searchParams } = new URL(request.url);
    const search = (searchParams.get("search") || "").trim();
    const muscle = (searchParams.get("muscle") || "").trim();
    const category = (searchParams.get("category") || "").trim();

    const andConditions: Record<string, unknown>[] = [
      {
        OR: [
          { isCustom: false },
          ...(user ? [{ userId: user.id }] : []),
        ],
      },
    ];

    if (search) {
      andConditions.push({
        OR: [
          { name: { contains: search, mode: "insensitive" } },
          { primaryMuscle: { contains: search, mode: "insensitive" } },
          { equipment: { contains: search, mode: "insensitive" } },
        ],
      });
    }

    if (muscle && muscle !== "All") {
      andConditions.push({ primaryMuscle: muscle });
    }

    if (category && category !== "All") {
      andConditions.push({ category });
    }

    const exercises = await prisma.exercise.findMany({
      where: { AND: andConditions },
      orderBy: { name: "asc" },
    });

    return NextResponse.json({ success: true, exercises });
  } catch (error) {
    console.error("Failed to fetch exercises:", error);
    return NextResponse.json(
      { success: false, error: "Failed to fetch exercises" },
      { status: 500 }
    );
  }
}

export async function POST(request: Request) {
  try {
    const user = await getSessionUser(request);
    if (!user) {
      return NextResponse.json(
        { success: false, error: "Please log in or create an account to add custom exercises." },
        { status: 401 }
      );
    }

    const body = await request.json();
    const name = typeof body.name === "string" ? body.name.trim().slice(0, 100) : "";
    const primaryMuscle = typeof body.primaryMuscle === "string" ? body.primaryMuscle.trim().slice(0, 40) : "";
    const category = typeof body.category === "string" ? body.category.trim().slice(0, 40) : "Other";
    const equipment = typeof body.equipment === "string" ? body.equipment.trim().slice(0, 80) : "None";
    const instructions = typeof body.instructions === "string" ? body.instructions.trim().slice(0, 1000) : "";

    if (!name || !primaryMuscle) {
      return NextResponse.json(
        { success: false, error: "Name and primary muscle are required" },
        { status: 400 }
      );
    }

    const slugBase = name.toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-|-$/g, "") || "exercise";
    const slug = `${slugBase}-${Date.now()}-${Math.random().toString(36).slice(2, 6)}`;

    const exercise = await prisma.exercise.create({
      data: {
        name,
        slug,
        category: category || "Other",
        primaryMuscle,
        equipment: equipment || "None",
        instructions,
        isCustom: true,
        userId: user.id,
      },
    });

    return NextResponse.json({ success: true, exercise });
  } catch (error) {
    console.error("Failed to create exercise:", error);
    return NextResponse.json(
      { success: false, error: "Failed to create exercise" },
      { status: 500 }
    );
  }
}
