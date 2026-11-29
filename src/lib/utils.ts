import { clsx, type ClassValue } from "clsx";
import { twMerge } from "tailwind-merge";

export function cn(...inputs: ClassValue[]) {
  return twMerge(clsx(inputs));
}

export function formatTime(seconds: number): string {
  const safe = Math.max(0, Math.floor(seconds || 0));
  const mins = Math.floor(safe / 60);
  const secs = safe % 60;
  return `${mins}:${secs.toString().padStart(2, "0")}`;
}

export function calculateEstimated1RM(weight: number, reps: number): number {
  if (reps <= 0 || weight <= 0) return 0;
  if (reps === 1) return weight;
  // Brzycki formula: Weight × (36 / (37 - Reps))
  if (reps < 37) {
    return Math.round(weight * (36 / (37 - reps)) * 10) / 10;
  }
  // Epley formula fallback for high reps
  return Math.round(weight * (1 + reps / 30) * 10) / 10;
}

/**
 * Calculates plate breakdown per side.
 * Default lbs: standard gym plates (45, 35, 25, 10, 5, 2.5 lbs) with 45 lb barbell deduction.
 * When unit === "kg": standard kg plates (25, 20, 15, 10, 5, 2.5, 1.25 kg) with 20 kg barbell deduction.
 * For plate-loaded machines (e.g. Leg Press, Smith Machine), weight is divided equally per side (0 bar weight).
 */
export function formatPlateBreakdown(
  totalWeight: number,
  isBarbell: boolean = false,
  unit: "lbs" | "kg" = "lbs"
): string {
  if (totalWeight <= 0) return "—";

  const barWeight = unit === "kg" ? 20 : 45;
  let weightToDistribute = totalWeight;

  if (isBarbell) {
    if (totalWeight < barWeight) return "Bar only";
    if (totalWeight === barWeight) return "Empty bar";
    weightToDistribute = totalWeight - barWeight;
  }

  const perSide = weightToDistribute / 2;
  if (perSide <= 0) return "—";

  const availablePlates =
    unit === "kg" ? [25, 20, 15, 10, 5, 2.5, 1.25] : [45, 35, 25, 10, 5, 2.5];

  let remaining = perSide;
  const platesUsed: Record<number, number> = {};

  for (const plate of availablePlates) {
    const count = Math.floor(remaining / plate + 1e-9);
    if (count > 0) {
      platesUsed[plate] = count;
      remaining = Math.round((remaining - count * plate) * 100) / 100;
    }
  }

  const parts: string[] = [];
  if (unit === "lbs" && platesUsed[45]) {
    parts.push(platesUsed[45] === 1 ? "1 plate" : `${platesUsed[45]} plates`);
  }

  const secondaryPlates =
    unit === "kg" ? [25, 20, 15, 10, 5, 2.5, 1.25] : [35, 25, 10, 5, 2.5];

  for (const plate of secondaryPlates) {
    if (platesUsed[plate]) {
      if (unit === "lbs") {
        parts.push(platesUsed[plate] > 1 ? `${platesUsed[plate]}×${plate}s` : `${plate}s`);
      } else {
        parts.push(platesUsed[plate] > 1 ? `${platesUsed[plate]}×${plate}` : `${plate}`);
      }
    }
  }

  if (remaining >= 0.5) {
    parts.push(`+${remaining}`);
  }

  if (parts.length === 0) {
    return `${perSide} /side`;
  }

  return parts.join(" + ");
}
