export interface ExerciseItem {
  id: string;
  name: string;
  slug: string;
  category: string;
  primaryMuscle: string;
  secondaryMuscles?: string | null;
  equipment?: string | null;
  instructions?: string | null;
  isCustom?: boolean;
}

export interface RoutineExerciseItem {
  id: string;
  routineId: string;
  exerciseId: string;
  orderIndex: number;
  targetSets: number;
  targetReps: string;
  notes?: string | null;
  exercise?: ExerciseItem;
}

export interface RoutineItem {
  id: string;
  name: string;
  description?: string | null;
  shareCode?: string | null;
  orderIndex: number;
  exercises?: RoutineExerciseItem[];
}

export interface WorkoutSetItem {
  id: string;
  workoutSessionId?: string;
  exerciseId: string;
  setNumber: number;
  setType: string;
  weight: number | string;
  reps: number | string;
  rpe?: number | null;
  isCompleted: boolean;
  completedAt?: string | Date | null;
  notes?: string | null;
  exercise?: ExerciseItem;
}

export interface WorkoutSessionItem {
  id: string;
  name: string;
  routineId?: string | null;
  routine?: RoutineItem | null;
  startedAt: string | Date;
  completedAt?: string | Date | null;
  durationSeconds: number;
  notes?: string | null;
  sets: WorkoutSetItem[];
  totalVolume?: number;
  completedSetsCount?: number;
  exerciseNames?: string[];
}

export interface PreviousSetItem {
  exerciseId?: string;
  setNumber: number;
  weight: number;
  reps: number;
  setType?: string;
  rpe?: number | null;
  notes?: string | null;
}

export interface PersonalRecordItem {
  id: string;
  exerciseId: string;
  recordType: string;
  value: number;
  workoutSetId?: string | null;
  achievedAt?: string | Date;
  exercise?: ExerciseItem;
  workoutSet?: WorkoutSetItem | null;
}

export interface ExerciseRecordGroup {
  exerciseName: string;
  primaryMuscle: string;
  maxWeight: number;
  repsAtMaxWeight: number;
  est1RM: number;
}

export interface CardioSessionItem {
  id: string;
  activityType: string;
  durationMinutes: number;
  durationSeconds: number;
  distance: number;
  distanceUnit: string;
  intensity: string;
  notes?: string | null;
  startedAt: string | Date;
  completedAt?: string | Date | null;
}
