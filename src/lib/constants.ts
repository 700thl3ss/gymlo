export const MUSCLE_GROUPS = [
  "All",
  "Chest",
  "Back",
  "Shoulders",
  "Quads",
  "Hamstrings",
  "Glutes",
  "Biceps",
  "Triceps",
  "Forearms",
  "Core",
  "Calves",
] as const;

export const EXERCISE_CATEGORIES = [
  "All",
  "Smith Machine",
  "Machine",
  "Barbell",
  "Dumbbell",
  "Cable",
  "Bodyweight",
] as const;

export const CUSTOM_EXERCISE_CATEGORIES = [
  "Smith Machine",
  "Machine",
  "Barbell",
  "Dumbbell",
  "Cable",
  "Bodyweight",
  "Other",
] as const;

export const PLATE_QUICK_ADDERS_LBS = [2.5, 5, 10, 25, 35, 45] as const;

export const VALID_SET_TYPES = ["WARMUP", "NORMAL", "DROPSET", "FAILURE"] as const;
export type SetType = (typeof VALID_SET_TYPES)[number];

export const VALID_CARDIO_ACTIVITIES = ["walk", "run", "jog", "cycle", "swim"] as const;
export const VALID_CARDIO_INTENSITIES = ["Low", "Moderate", "High", "HIIT"] as const;

export interface ExerciseDescriptor {
  name?: string | null;
  category?: string | null;
  equipment?: string | null;
}

export function isBarbellExercise(exercise?: ExerciseDescriptor | null): boolean {
  if (!exercise) return false;
  const nameLower = exercise.name?.toLowerCase() || "";
  const equipLower = exercise.equipment?.toLowerCase() || "";
  return (
    exercise.category === "Barbell" ||
    nameLower.includes("barbell") ||
    (equipLower.includes("barbell") && !nameLower.includes("smith"))
  );
}

export function isPlateLoadedExercise(exercise?: ExerciseDescriptor | null): boolean {
  if (!exercise) return false;
  if (isBarbellExercise(exercise)) return true;
  const nameLower = exercise.name?.toLowerCase() || "";
  const equipLower = exercise.equipment?.toLowerCase() || "";
  return (
    exercise.category === "Smith Machine" ||
    nameLower.includes("smith") ||
    nameLower.includes("leg press") ||
    nameLower.includes("hack squat") ||
    nameLower.includes("calf raise") ||
    equipLower.includes("smith") ||
    equipLower.includes("leg press") ||
    equipLower.includes("plate loaded")
  );
}
