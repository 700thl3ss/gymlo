"use client";

import React, { useState, useEffect, useRef, useCallback } from "react";
import {
  Check,
  Plus,
  Trash2,
  Clock,
  Dumbbell,
  Trophy,
  X,
  Search,
  Timer,
  ArrowLeftRight,
} from "lucide-react";
import confetti from "canvas-confetti";
import { formatTime, formatPlateBreakdown } from "@/lib/utils";
import { CorgiLogo } from "./CorgiLogo";
import { CardioSection } from "./CardioSection";
import { getSavedSettings } from "@/lib/settings";
import {
  MUSCLE_GROUPS,
  EXERCISE_CATEGORIES,
  PLATE_QUICK_ADDERS_LBS,
  SetType,
  isBarbellExercise,
  isPlateLoadedExercise,
} from "@/lib/constants";
import { UserProfile } from "./AuthModal";
import {
  ExerciseItem,
  PersonalRecordItem,
  PreviousSetItem,
  WorkoutSessionItem,
  WorkoutSetItem,
} from "@/lib/types";

interface ActiveWorkoutViewProps {
  workout: WorkoutSessionItem;
  previousPerformances: Record<string, PreviousSetItem[]>;
  recordsToBeat?: Record<string, { maxWeight: number; maxReps: number }>;
  onWorkoutUpdated: () => void;
  onWorkoutFinished: () => void;
  unit?: "lbs" | "kg";
  onStartRestTimer?: (seconds?: number) => void;
  currentUser?: UserProfile | null;
  onOpenAuthModal?: () => void;
  onCardioLogged?: () => void;
}

const SET_TYPE_CYCLE: SetType[] = ["NORMAL", "WARMUP", "DROPSET", "FAILURE"];
const SET_TYPE_BADGE: Record<SetType, { label: string; cls: string }> = {
  NORMAL: { label: "", cls: "" },
  WARMUP: { label: "W", cls: "bg-sky-500/15 text-sky-400 border-sky-500/30" },
  DROPSET: { label: "D", cls: "bg-purple-500/15 text-purple-400 border-purple-500/30" },
  FAILURE: { label: "F", cls: "bg-red-500/15 text-red-400 border-red-500/30" },
};

export function ActiveWorkoutView({
  workout,
  previousPerformances,
  recordsToBeat = {},
  onWorkoutUpdated,
  onWorkoutFinished,
  unit = "lbs",
  onStartRestTimer,
  currentUser,
  onOpenAuthModal,
  onCardioLogged,
}: ActiveWorkoutViewProps) {
  const [elapsedSeconds, setElapsedSeconds] = useState(0);
  const [setsData, setSetsData] = useState<WorkoutSetItem[]>(workout.sets || []);
  const [workoutName, setWorkoutName] = useState(workout.name || "Workout");
  const [workoutNotes, setWorkoutNotes] = useState(workout.notes || "");
  const [showAddExerciseModal, setShowAddExerciseModal] = useState(false);
  const [swapFromExerciseId, setSwapFromExerciseId] = useState<string | null>(null);
  const [availableExercises, setAvailableExercises] = useState<ExerciseItem[]>([]);
  const [exerciseSearch, setExerciseSearch] = useState("");
  const [selectedMuscle, setSelectedMuscle] = useState("All");
  const [selectedCategory, setSelectedCategory] = useState("All");
  const [finishModalData, setFinishModalData] = useState<{
    open: boolean;
    duration: number;
    volume: number;
    completedSets: number;
    newPRs: PersonalRecordItem[];
  } | null>(null);
  const [isSaving, setIsSaving] = useState(false);
  const [actionError, setActionError] = useState<string | null>(null);

  // Inline 2-tap confirmations (replaces native confirm())
  const [confirmDiscardWorkout, setConfirmDiscardWorkout] = useState(false);
  const [confirmRemoveExerciseId, setConfirmRemoveExerciseId] = useState<string | null>(null);
  const [confirmDeleteSetId, setConfirmDeleteSetId] = useState<string | null>(null);

  const prevWorkoutIdRef = useRef<string | null>(null);
  const debounceTimerRef = useRef<ReturnType<typeof setTimeout> | null>(null);
  const abortControllerRef = useRef<AbortController | null>(null);

  const cancelPendingAutoSave = useCallback(() => {
    if (debounceTimerRef.current) {
      clearTimeout(debounceTimerRef.current);
      debounceTimerRef.current = null;
    }
    if (abortControllerRef.current) {
      abortControllerRef.current.abort();
      abortControllerRef.current = null;
    }
  }, []);

  useEffect(() => {
    const incoming = workout.sets || [];
    if (workout.id !== prevWorkoutIdRef.current) {
      prevWorkoutIdRef.current = workout.id;

      let initialSets = incoming;
      try {
        const savedSets = localStorage.getItem(`gymlo_active_sets_${workout.id}`);
        if (savedSets) {
          const parsed = JSON.parse(savedSets) as WorkoutSetItem[];
          if (Array.isArray(parsed) && parsed.length > 0) {
            const parsedMap = new Map(parsed.map((s) => [s.id, s]));
            initialSets = incoming.map((dbSet) => {
              const saved = parsedMap.get(dbSet.id);
              return saved !== undefined
                ? {
                    ...dbSet,
                    weight: saved.weight !== undefined ? saved.weight : dbSet.weight,
                    reps: saved.reps !== undefined ? saved.reps : dbSet.reps,
                    setType: saved.setType !== undefined ? saved.setType : dbSet.setType,
                    isCompleted: saved.isCompleted !== undefined ? saved.isCompleted : dbSet.isCompleted,
                    notes: saved.notes !== undefined ? saved.notes : dbSet.notes,
                  }
                : dbSet;
            });
          }
        }
      } catch {}
      setSetsData(initialSets);

      try {
        const savedInfo = localStorage.getItem(`gymlo_active_info_${workout.id}`);
        if (savedInfo) {
          const parsed = JSON.parse(savedInfo);
          setWorkoutName(parsed.name || workout.name || "Workout");
          setWorkoutNotes(parsed.notes !== undefined ? parsed.notes : (workout.notes || ""));
          return;
        }
      } catch {}

      setWorkoutName(workout.name || "Workout");
      setWorkoutNotes(workout.notes || "");
    } else {
      // Same workout re-fetched after structural change: merge in-flight edits
      setSetsData((prev) => {
        const localMap = new Map(prev.map((s) => [s.id, s]));
        return incoming.map((dbSet) => {
          const local = localMap.get(dbSet.id);
          return local !== undefined
            ? {
                ...dbSet,
                weight: local.weight !== undefined ? local.weight : dbSet.weight,
                reps: local.reps !== undefined ? local.reps : dbSet.reps,
                setType: local.setType !== undefined ? local.setType : dbSet.setType,
                isCompleted: local.isCompleted !== undefined ? local.isCompleted : dbSet.isCompleted,
                notes: local.notes !== undefined ? local.notes : dbSet.notes,
              }
            : dbSet;
        });
      });
    }
  }, [workout]);

  // Debounced auto-save to localStorage and database (works even on 0-set quick workouts)
  useEffect(() => {
    if (!workout?.id) return;
    try {
      localStorage.setItem(`gymlo_active_sets_${workout.id}`, JSON.stringify(setsData));
      localStorage.setItem(
        `gymlo_active_info_${workout.id}`,
        JSON.stringify({ name: workoutName, notes: workoutNotes })
      );
    } catch {}

    if (debounceTimerRef.current) {
      clearTimeout(debounceTimerRef.current);
    }

    debounceTimerRef.current = setTimeout(() => {
      if (abortControllerRef.current) {
        abortControllerRef.current.abort();
      }
      const controller = new AbortController();
      abortControllerRef.current = controller;

      fetch(`/api/workouts/${workout.id}`, {
        method: "PATCH",
        headers: { "Content-Type": "application/json" },
        signal: controller.signal,
        body: JSON.stringify({
          sets: setsData,
          name: workoutName,
          notes: workoutNotes,
        }),
      }).catch((err) => {
        if (err?.name !== "AbortError") {
          console.error(err);
        }
      });
    }, 600);

    return () => {
      if (debounceTimerRef.current) {
        clearTimeout(debounceTimerRef.current);
      }
    };
  }, [setsData, workoutName, workoutNotes, workout?.id]);

  useEffect(() => {
    const startTime = new Date(workout.startedAt).getTime();
    const updateElapsed = () => {
      setElapsedSeconds(Math.max(0, Math.floor((Date.now() - startTime) / 1000)));
    };
    updateElapsed();
    const interval = setInterval(updateElapsed, 1000);
    return () => clearInterval(interval);
  }, [workout.startedAt]);

  useEffect(() => {
    if (showAddExerciseModal && availableExercises.length === 0) {
      fetch("/api/exercises")
        .then((res) => res.json())
        .then((data) => {
          if (data.success) setAvailableExercises(data.exercises);
        })
        .catch(console.error);
    }
  }, [showAddExerciseModal, availableExercises.length]);

  const handleSetChange = (setId: string, field: "weight" | "reps", value: string | number) => {
    let sanitizedValue: string | number = value;
    if (field === "reps") {
      if (value === "") sanitizedValue = "";
      else sanitizedValue = Math.max(0, parseInt(String(value), 10) || 0);
    } else if (field === "weight") {
      if (value === "") sanitizedValue = "";
      else sanitizedValue = Math.max(0, parseFloat(String(value)) || 0);
    }

    setSetsData((prev) => {
      const target = prev.find((s) => s.id === setId);
      const shouldCascadeWeight =
        field === "weight" &&
        target &&
        target.setNumber === 1 &&
        !target.isCompleted;
      const oldWeight = target?.weight;

      return prev.map((s) => {
        if (s.id === setId) {
          return { ...s, [field]: sanitizedValue };
        }
        // Smart Set 1 weight cascade to uncompleted subsequent sets that still hold Set 1's old weight
        if (
          shouldCascadeWeight &&
          s.exerciseId === target.exerciseId &&
          s.setNumber > 1 &&
          !s.isCompleted &&
          s.weight === oldWeight
        ) {
          return { ...s, weight: sanitizedValue };
        }
        return s;
      });
    });
  };

  const addWeightToSet = (setId: string, increment: number) => {
    const currentSet = setsData.find((s) => s.id === setId);
    const currentWeight = parseFloat(String(currentSet?.weight ?? 0)) || 0;
    const nextWeight = Math.max(0, Math.round((currentWeight + increment) * 10) / 10);
    handleSetChange(setId, "weight", nextWeight);
  };

  const resetSetWeight = (setId: string) => {
    handleSetChange(setId, "weight", 0);
  };

  const cycleSetType = (setId: string) => {
    setSetsData((prev) =>
      prev.map((s) => {
        if (s.id !== setId) return s;
        const currIdx = SET_TYPE_CYCLE.indexOf((s.setType as SetType) || "NORMAL");
        const nextType = SET_TYPE_CYCLE[(currIdx + 1) % SET_TYPE_CYCLE.length];
        return { ...s, setType: nextType };
      })
    );
  };

  const handleUpdateExerciseNote = (exerciseId: string, noteValue: string) => {
    setSetsData((prev) =>
      prev.map((s) => (s.exerciseId === exerciseId ? { ...s, notes: noteValue } : s))
    );

    fetch(`/api/workouts/${workout.id}`, {
      method: "PATCH",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        updateExerciseNotes: { exerciseId, notes: noteValue },
      }),
    }).catch(console.error);
  };

  const toggleSetCompleted = async (setId: string) => {
    const targetSet = setsData.find((s) => s.id === setId);
    if (!targetSet) return;
    const nextCompleted = !targetSet.isCompleted;

    cancelPendingAutoSave();

    const updatedSets = setsData.map((s) =>
      s.id === setId ? { ...s, isCompleted: nextCompleted } : s
    );
    setSetsData(updatedSets);

    if (nextCompleted && onStartRestTimer) {
      const s = getSavedSettings();
      onStartRestTimer(s.restPreset1);
    }

    try {
      await fetch(`/api/workouts/${workout.id}`, {
        method: "PATCH",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          sets: [{ ...targetSet, isCompleted: nextCompleted }],
        }),
      });
    } catch (err) {
      console.error("Failed to sync set:", err);
    }
  };

  const addSetToExercise = async (exerciseId: string) => {
    cancelPendingAutoSave();
    try {
      const res = await fetch(`/api/workouts/${workout.id}`, {
        method: "PATCH",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ sets: setsData, addSetForExerciseId: exerciseId }),
      });
      const data = await res.json();
      if (data.success) {
        onWorkoutUpdated();
      }
    } catch (err) {
      console.error(err);
    }
  };

  const removeSet = async (setId: string) => {
    if (confirmDeleteSetId !== setId) {
      setConfirmDeleteSetId(setId);
      setTimeout(() => {
        setConfirmDeleteSetId((prev) => (prev === setId ? null : prev));
      }, 3000);
      return;
    }
    setConfirmDeleteSetId(null);
    cancelPendingAutoSave();

    // Remove locally immediately so debounce can't resurrect it
    const remainingSets = setsData.filter((s) => s.id !== setId);
    setSetsData(remainingSets);

    try {
      const res = await fetch(`/api/workouts/${workout.id}`, {
        method: "PATCH",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ removeSetId: setId }),
      });
      const data = await res.json();
      if (data.success) {
        onWorkoutUpdated();
      }
    } catch (err) {
      console.error(err);
    }
  };

  const handleSelectModalExercise = async (exerciseId: string) => {
    cancelPendingAutoSave();
    const swappingFrom = swapFromExerciseId;
    setShowAddExerciseModal(false);
    setSwapFromExerciseId(null);

    try {
      const payload = swappingFrom
        ? { sets: setsData, swapExercise: { fromExerciseId: swappingFrom, toExerciseId: exerciseId } }
        : { sets: setsData, addExerciseId: exerciseId };

      const res = await fetch(`/api/workouts/${workout.id}`, {
        method: "PATCH",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify(payload),
      });
      const data = await res.json();
      if (data.success) {
        onWorkoutUpdated();
      }
    } catch (err) {
      console.error(err);
    }
  };

  const removeExercise = async (exerciseId: string) => {
    if (confirmRemoveExerciseId !== exerciseId) {
      setConfirmRemoveExerciseId(exerciseId);
      setTimeout(() => {
        setConfirmRemoveExerciseId((prev) => (prev === exerciseId ? null : prev));
      }, 3000);
      return;
    }
    setConfirmRemoveExerciseId(null);
    cancelPendingAutoSave();

    try {
      const res = await fetch(`/api/workouts/${workout.id}`, {
        method: "PATCH",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ removeExerciseId: exerciseId }),
      });
      const data = await res.json();
      if (data.success) {
        onWorkoutUpdated();
      }
    } catch (err) {
      console.error(err);
    }
  };

  const finishWorkout = async () => {
    cancelPendingAutoSave();
    setIsSaving(true);
    setActionError(null);
    try {
      const res = await fetch(`/api/workouts/${workout.id}`, {
        method: "PATCH",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          name: workoutName,
          notes: workoutNotes,
          sets: setsData,
          finishWorkout: true,
        }),
      });
      const data = await res.json();
      if (data.success) {
        try {
          localStorage.removeItem(`gymlo_active_sets_${workout.id}`);
          localStorage.removeItem(`gymlo_active_info_${workout.id}`);
        } catch {}

        let vol = 0;
        let cSets = 0;
        for (const s of data.workout.sets) {
          if (s.isCompleted) {
            cSets++;
            vol += s.weight * s.reps;
          }
        }

        confetti({
          particleCount: 80,
          spread: 60,
          origin: { y: 0.6 },
          colors: ["#976232", "#c48a52", "#fdfbf7", "#4a423d"],
        });

        setFinishModalData({
          open: true,
          duration: data.workout.durationSeconds || elapsedSeconds,
          volume: Math.round(vol),
          completedSets: cSets,
          newPRs: data.newPRs || [],
        });
      } else {
        setActionError(data.error || "Failed to finish workout.");
      }
    } catch (err) {
      console.error("Failed to finish workout:", err);
      setActionError("Network error while saving workout.");
    } finally {
      setIsSaving(false);
    }
  };

  const discardWorkout = async () => {
    if (!confirmDiscardWorkout) {
      setConfirmDiscardWorkout(true);
      setTimeout(() => setConfirmDiscardWorkout(false), 3500);
      return;
    }
    setConfirmDiscardWorkout(false);
    cancelPendingAutoSave();

    try {
      const res = await fetch(`/api/workouts/${workout.id}`, { method: "DELETE" });
      const data = await res.json();
      if (data.success) {
        try {
          localStorage.removeItem(`gymlo_active_sets_${workout.id}`);
          localStorage.removeItem(`gymlo_active_info_${workout.id}`);
        } catch {}
        onWorkoutFinished();
      }
    } catch (err) {
      console.error(err);
    }
  };

  const exerciseMap: Record<string, { exercise: ExerciseItem | undefined; sets: WorkoutSetItem[] }> = {};
  for (const set of setsData) {
    if (!exerciseMap[set.exerciseId]) {
      exerciseMap[set.exerciseId] = {
        exercise: set.exercise,
        sets: [],
      };
    }
    exerciseMap[set.exerciseId].sets.push(set);
  }

  // Strictly preserve routine exercise order first, followed by dynamically added exercises
  const orderedExerciseIds: string[] = [];
  if (workout.routine?.exercises?.length) {
    const routineOrder = [...workout.routine.exercises]
      .sort((a, b) => (a.orderIndex ?? 0) - (b.orderIndex ?? 0))
      .map((re) => re.exerciseId || re.exercise?.id)
      .filter((id): id is string => Boolean(id));
    for (const exId of routineOrder) {
      if (exerciseMap[exId] && !orderedExerciseIds.includes(exId)) {
        orderedExerciseIds.push(exId);
      }
    }
  }
  for (const set of setsData) {
    if (set.exerciseId && !orderedExerciseIds.includes(set.exerciseId) && exerciseMap[set.exerciseId]) {
      orderedExerciseIds.push(set.exerciseId);
    }
  }
  const orderedExerciseGroups = orderedExerciseIds
    .map((id) => exerciseMap[id])
    .filter(Boolean);

  const filteredExercises = availableExercises.filter((ex) => {
    const q = exerciseSearch.toLowerCase();
    const matchesSearch =
      ex.name.toLowerCase().includes(q) ||
      ex.primaryMuscle.toLowerCase().includes(q) ||
      (ex.equipment && ex.equipment.toLowerCase().includes(q));
    const matchesMuscle =
      selectedMuscle === "All" || ex.primaryMuscle === selectedMuscle;
    const matchesCategory =
      selectedCategory === "All" || ex.category === selectedCategory;
    return matchesSearch && matchesMuscle && matchesCategory;
  });

  return (
    <div className="space-y-6 pb-28">
      {/* Sticky Top Session Bar (opaque, NO glow) */}
      <div className="sticky top-16 z-30 bg-[var(--card)] border border-[var(--border)] rounded-2xl p-4 sm:p-5 shadow-md">
        <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3">
          <div className="space-y-1 flex-1 min-w-0">
            <div className="flex items-center space-x-2">
              <span className="inline-flex items-center gap-1.5 px-2.5 py-0.5 rounded-md text-[11px] font-bold uppercase tracking-wider bg-[var(--secondary)] text-[var(--foreground)] border border-[var(--border)]">
                <span className="w-2 h-2 rounded-full bg-[var(--accent)]" />
                Live Session
              </span>
              <div className="flex items-center space-x-1 text-[var(--muted-foreground)] text-xs font-mono font-medium">
                <Clock className="w-3.5 h-3.5 text-[var(--accent)]" />
                <span>{formatTime(elapsedSeconds)}</span>
              </div>
            </div>

            <input
              type="text"
              value={workoutName}
              onChange={(e) => setWorkoutName(e.target.value)}
              className="text-xl sm:text-2xl font-black text-[var(--foreground)] bg-transparent border-b border-transparent hover:border-[var(--border)] focus:border-[var(--accent)] focus:outline-none transition-colors w-full"
              placeholder="Workout Name..."
            />
          </div>

          {/* Action buttons */}
          <div className="flex items-center space-x-2 flex-wrap gap-y-2">
            <button
              onClick={() => onStartRestTimer?.()}
              className="px-3.5 py-2.5 rounded-xl text-sm font-bold bg-[var(--secondary)] text-[var(--foreground)] hover:border-[var(--accent)] border border-[var(--border)] transition-colors flex items-center space-x-1.5"
              title="Open Rest Timer"
            >
              <Timer className="w-4 h-4 text-[var(--accent)]" />
              <span>Rest Timer</span>
            </button>

            <button
              onClick={discardWorkout}
              className={`px-3.5 py-2.5 rounded-xl text-sm font-bold transition-colors ${
                confirmDiscardWorkout
                  ? "bg-red-500/15 text-red-400 border border-red-500/30"
                  : "text-[var(--muted-foreground)] hover:text-red-500 hover:bg-[var(--secondary)]"
              }`}
            >
              {confirmDiscardWorkout ? "Tap to Discard" : "Discard"}
            </button>

            <button
              onClick={finishWorkout}
              disabled={isSaving}
              className="px-4 sm:px-5 py-2.5 rounded-xl bg-[var(--accent)] hover:opacity-90 text-[var(--accent-foreground)] font-bold text-sm transition-colors flex items-center space-x-2 active:scale-95 disabled:opacity-50 shadow-sm"
            >
              <Check className="w-4 h-4 stroke-[2.5]" />
              <span>{isSaving ? "Saving..." : "Finish Workout"}</span>
            </button>
          </div>
        </div>

        {actionError && (
          <div className="mt-3 bg-red-500/10 border border-red-500/30 text-red-400 text-xs p-2.5 rounded-xl">
            {actionError}
          </div>
        )}

        {/* Workout Notes */}
        <div className="mt-3 pt-3 border-t border-[var(--border)]">
          <input
            type="text"
            value={workoutNotes}
            onChange={(e) => setWorkoutNotes(e.target.value)}
            placeholder="Add general workout notes..."
            className="w-full text-sm text-[var(--foreground)] placeholder-[var(--muted-foreground)] bg-[var(--background)] rounded-xl px-3.5 py-2 border border-[var(--border)] focus:outline-none focus:border-[var(--accent)]"
          />
        </div>
      </div>

      {/* Exercises List */}
      <div className="space-y-4">
        {orderedExerciseGroups.map(({ exercise, sets }) => {
          if (!exercise) return null;
          const prevHistory = previousPerformances[exercise.id] || [];
          const serverBeat = recordsToBeat[exercise.id];

          let maxW = serverBeat ? serverBeat.maxWeight : 0;
          let maxR = serverBeat ? serverBeat.maxReps : 0;
          if (maxW === 0 && prevHistory.length > 0) {
            for (const s of prevHistory) {
              if (s.weight > maxW) {
                maxW = s.weight;
                maxR = s.reps;
              } else if (s.weight === maxW && s.reps > maxR) {
                maxR = s.reps;
              }
            }
          }
          const beatTarget = { maxWeight: maxW, maxReps: maxR };

          const isBarbell = isBarbellExercise(exercise);
          const isPlateLoaded = isPlateLoadedExercise(exercise);

          return (
            <div
              key={exercise.id}
              className="bg-[var(--card)] border border-[var(--border)] rounded-2xl p-4 sm:p-5"
            >
              {/* Exercise Header */}
              <div className="flex items-start justify-between pb-3 border-b border-[var(--border)] mb-3 gap-2">
                <div className="flex-1 min-w-0">
                  <h3 className="text-lg font-bold text-[var(--foreground)] flex items-center gap-2">
                    {exercise.name}
                  </h3>
                  <div className="flex flex-wrap items-center gap-2 mt-2">
                    <span className="text-xs font-semibold text-[var(--foreground)] bg-[var(--secondary)] px-2.5 py-1 rounded-md border border-[var(--border)]">
                      {exercise.primaryMuscle}
                    </span>
                    {exercise.category && (
                      <span className="text-xs font-semibold text-[var(--accent)] bg-[var(--secondary)] px-2.5 py-1 rounded-md border border-[var(--border)]">
                        {exercise.category}
                      </span>
                    )}
                    {exercise.equipment && (
                      <span className="text-xs font-medium text-[var(--muted-foreground)] bg-[var(--background)] px-2.5 py-1 rounded-md border border-[var(--border)]">
                        {exercise.equipment}
                      </span>
                    )}

                    {(beatTarget.maxWeight > 0 || beatTarget.maxReps > 0) && (
                      <span className="inline-flex items-center gap-1.5 text-xs font-bold text-amber-500 bg-amber-500/10 border border-amber-500/30 px-2.5 py-1 rounded-md">
                        <Trophy className="w-3.5 h-3.5 text-amber-500 stroke-[2.5]" />
                        <span>PR:</span>
                        {beatTarget.maxWeight > 0 && (
                          <span>{beatTarget.maxWeight} {unit}</span>
                        )}
                        {beatTarget.maxWeight > 0 && beatTarget.maxReps > 0 && <span>·</span>}
                        {beatTarget.maxReps > 0 && (
                          <span>{beatTarget.maxReps} reps</span>
                        )}
                      </span>
                    )}

                    {/* Inline Editable Settings / Notes */}
                    <div className="flex-1 min-w-[200px] max-w-lg mt-1 sm:mt-0">
                      <input
                        type="text"
                        value={sets[0]?.notes || ""}
                        onChange={(e) => handleUpdateExerciseNote(exercise.id, e.target.value)}
                        placeholder="Settings / notes (e.g. pin #6, seat 3)..."
                        className="w-full text-xs sm:text-sm text-[var(--foreground)] placeholder-[var(--muted-foreground)] bg-[var(--background)] px-3 py-1.5 rounded-lg border border-[var(--border)] focus:outline-none focus:border-[var(--accent)] transition-colors"
                      />
                    </div>
                  </div>
                </div>

                <div className="flex items-center gap-1 shrink-0">
                  <button
                    type="button"
                    onClick={() => {
                      setSwapFromExerciseId(exercise.id);
                      setShowAddExerciseModal(true);
                    }}
                    className="text-[var(--muted-foreground)] hover:text-[var(--accent)] p-2 rounded-xl hover:bg-[var(--secondary)] transition-colors"
                    title="Swap exercise"
                  >
                    <ArrowLeftRight className="w-4 h-4" />
                  </button>
                  <button
                    type="button"
                    onClick={() => removeExercise(exercise.id)}
                    className={`p-2 rounded-xl transition-colors text-xs font-bold ${
                      confirmRemoveExerciseId === exercise.id
                        ? "bg-red-500/15 text-red-400 border border-red-500/30 px-2.5"
                        : "text-[var(--muted-foreground)] hover:text-red-500 hover:bg-[var(--secondary)]"
                    }`}
                    title="Remove exercise"
                  >
                    {confirmRemoveExerciseId === exercise.id ? (
                      "Remove?"
                    ) : (
                      <Trash2 className="w-4 h-4" />
                    )}
                  </button>
                </div>
              </div>

              {/* Sets Table */}
              <div className="space-y-2">
                <div
                  className={`grid gap-2 text-[11px] font-bold text-[var(--muted-foreground)] px-2 uppercase tracking-wider ${
                    isPlateLoaded ? "grid-cols-12" : "grid-cols-10"
                  }`}
                >
                  <div className="col-span-1 text-center">Set</div>
                  {isPlateLoaded && (
                    <div
                      className="col-span-3 text-center truncate"
                      title={isBarbell ? "Plates per side (-45 bar)" : "Plates per side"}
                    >
                      Plates/Side
                    </div>
                  )}
                  <div
                    className={`${
                      isPlateLoaded ? "col-span-3" : "col-span-4"
                    } text-center flex flex-col items-center`}
                  >
                    <span>{unit.toUpperCase()}</span>
                    {prevHistory.length > 0 && prevHistory[0]?.weight > 0 && (
                      <span
                        className="text-[9px] font-semibold text-[var(--accent)] normal-case tracking-normal"
                        title={`Last session weight: ${prevHistory[0].weight} ${unit}`}
                      >
                        Prev: {prevHistory[0].weight}
                      </span>
                    )}
                  </div>
                  <div
                    className={`${
                      isPlateLoaded ? "col-span-3" : "col-span-3"
                    } text-center flex flex-col items-center`}
                  >
                    <span>Reps</span>
                    {prevHistory.length > 0 && prevHistory[0]?.reps > 0 && (
                      <span
                        className="text-[9px] font-semibold text-[var(--accent)] normal-case tracking-normal"
                        title={`Last session reps: ${prevHistory[0].reps} reps`}
                      >
                        Prev: {prevHistory[0].reps}
                      </span>
                    )}
                  </div>
                  <div className="col-span-2 text-center">Done</div>
                </div>

                {sets.map((set, sIdx) => {
                  const prevSet = prevHistory[sIdx];
                  const currentW = parseFloat(String(set.weight ?? 0)) || 0;
                  const currentR = parseInt(String(set.reps ?? 0), 10) || 0;
                  const isWarmup = set.setType === "WARMUP";
                  const beatsWeight =
                    !isWarmup &&
                    beatTarget.maxWeight > 0 &&
                    currentW > beatTarget.maxWeight;
                  const beatsReps =
                    !isWarmup &&
                    beatTarget.maxWeight > 0 &&
                    beatTarget.maxReps > 0 &&
                    currentW >= beatTarget.maxWeight &&
                    currentR > beatTarget.maxReps;

                  const plateDisplay = isPlateLoaded
                    ? currentW > 0
                      ? formatPlateBreakdown(currentW, isBarbell, unit)
                      : prevSet?.weight
                      ? formatPlateBreakdown(prevSet.weight, isBarbell, unit)
                      : "—"
                    : "";

                  const setTypeKey = (set.setType as SetType) || "NORMAL";
                  const typeBadge = SET_TYPE_BADGE[setTypeKey] || SET_TYPE_BADGE.NORMAL;

                  return (
                    <div
                      key={set.id}
                      className={`p-2.5 sm:p-3 rounded-xl border transition-colors space-y-2 ${
                        set.isCompleted
                          ? "bg-[var(--secondary)] border-[var(--accent)] text-[var(--foreground)]"
                          : "bg-[var(--background)] border-[var(--border)] hover:border-[var(--muted-foreground)]"
                      }`}
                    >
                      <div
                        className={`grid gap-2 items-center ${
                          isPlateLoaded ? "grid-cols-12" : "grid-cols-10"
                        }`}
                      >
                        {/* Tappable Set Number cycles NORMAL / WARMUP / DROPSET / FAILURE */}
                        <button
                          type="button"
                          onClick={() => cycleSetType(set.id)}
                          title="Tap to cycle set type (Normal / Warmup / Dropset / Failure)"
                          className="col-span-1 flex flex-col items-center justify-center font-bold text-base text-[var(--foreground)] rounded-lg hover:bg-[var(--secondary)] py-1"
                        >
                          <span>{set.setNumber}</span>
                          {typeBadge.label && (
                            <span
                              className={`text-[9px] font-black px-1 rounded border leading-tight ${typeBadge.cls}`}
                            >
                              {typeBadge.label}
                            </span>
                          )}
                        </button>

                        {isPlateLoaded && (
                          <div
                            className="col-span-3 text-xs sm:text-sm font-mono text-[var(--accent)] font-bold text-center truncate"
                            title={plateDisplay}
                          >
                            {plateDisplay}
                          </div>
                        )}

                        {/* Weight */}
                        <div className={`${isPlateLoaded ? "col-span-3" : "col-span-4"} relative`}>
                          <input
                            type="number"
                            inputMode="decimal"
                            step="0.5"
                            min="0"
                            onFocus={(e) => e.currentTarget.select()}
                            onKeyDown={(e) => {
                              if (e.key === "-" || e.key === "e") e.preventDefault();
                            }}
                            value={set.weight === "" ? "" : set.weight ?? ""}
                            onChange={(e) =>
                              handleSetChange(set.id, "weight", e.target.value)
                            }
                            placeholder={prevSet?.weight ? `${prevSet.weight}` : unit}
                            className={`w-full text-center text-base font-bold font-mono bg-[var(--card)] border rounded-xl py-2 focus:outline-none text-[var(--foreground)] transition-colors ${
                              beatsWeight
                                ? "border-amber-500/80 ring-1 ring-amber-500/50"
                                : "border-[var(--border)] focus:border-[var(--accent)]"
                            }`}
                          />
                          {beatsWeight && (
                            <span
                              className="absolute -top-1 -right-1 h-2.5 w-2.5 rounded-full bg-amber-500 border border-[var(--card)]"
                              title="New weight PR"
                            />
                          )}
                        </div>

                        {/* Reps */}
                        <div className="col-span-3 relative">
                          <input
                            type="number"
                            inputMode="numeric"
                            step="1"
                            min="0"
                            onFocus={(e) => e.currentTarget.select()}
                            onKeyDown={(e) => {
                              if (e.key === "-" || e.key === "e") e.preventDefault();
                            }}
                            value={set.reps === "" ? "" : set.reps ?? ""}
                            onChange={(e) =>
                              handleSetChange(set.id, "reps", e.target.value)
                            }
                            placeholder={prevSet?.reps ? `${prevSet.reps}` : "0"}
                            className={`w-full text-center text-base font-bold font-mono bg-[var(--card)] border rounded-xl py-2 focus:outline-none text-[var(--foreground)] transition-colors ${
                              beatsReps
                                ? "border-amber-500/80 ring-1 ring-amber-500/50"
                                : "border-[var(--border)] focus:border-[var(--accent)]"
                            }`}
                          />
                          {beatsReps && (
                            <span
                              className="absolute -top-1 -right-1 h-2.5 w-2.5 rounded-full bg-amber-500 border border-[var(--card)]"
                              title="Rep PR at max weight"
                            />
                          )}
                        </div>

                        <div className="col-span-2 flex items-center justify-center space-x-2">
                          <button
                            type="button"
                            onClick={() => toggleSetCompleted(set.id)}
                            className={`w-9 h-9 sm:w-10 sm:h-10 rounded-xl flex items-center justify-center transition-all shrink-0 ${
                              set.isCompleted
                                ? "bg-[var(--accent)] text-[var(--accent-foreground)] shadow-sm"
                                : "bg-[var(--secondary)] hover:opacity-90 text-[var(--muted-foreground)]"
                            }`}
                            title="Complete set"
                          >
                            <Check
                              className={`w-5 h-5 stroke-[2.5] ${
                                set.isCompleted
                                  ? "text-[var(--accent-foreground)]"
                                  : "text-[var(--muted-foreground)]"
                              }`}
                            />
                          </button>
                          <button
                            type="button"
                            onClick={() => removeSet(set.id)}
                            className={`rounded-lg transition-colors text-[10px] font-bold ${
                              confirmDeleteSetId === set.id
                                ? "bg-red-500/15 text-red-400 border border-red-500/30 px-1.5 py-1"
                                : "text-[var(--muted-foreground)] hover:text-red-500 p-1.5"
                            }`}
                            title="Delete set"
                          >
                            {confirmDeleteSetId === set.id ? "Del?" : <X className="w-4 h-4" />}
                          </button>
                        </div>
                      </div>

                      {/* Plate Quick Adders for Smith Machine, Barbell, Leg Press */}
                      {isPlateLoaded && (
                        <div className="flex flex-wrap items-center gap-1.5 pt-1.5 border-t border-[var(--border)]/60 text-xs">
                          <span className="text-[11px] uppercase font-bold tracking-wider text-[var(--muted-foreground)] mr-1">
                            Plates:
                          </span>
                          {PLATE_QUICK_ADDERS_LBS.map((val) => (
                            <button
                              key={val}
                              type="button"
                              onClick={() => addWeightToSet(set.id, val)}
                              title={`Add ${val} ${unit}`}
                              className="px-2.5 py-1 text-xs font-bold font-mono rounded-lg bg-[var(--secondary)] hover:bg-[var(--accent)] hover:text-[var(--accent-foreground)] text-[var(--foreground)] border border-[var(--border)] active:scale-95 transition-all shadow-sm"
                            >
                              +{val}
                            </button>
                          ))}
                          <button
                            type="button"
                            onClick={() => resetSetWeight(set.id)}
                            title="Reset weight to 0"
                            className="px-2 py-1 text-[11px] font-semibold font-mono rounded-lg bg-transparent hover:bg-red-500/10 text-[var(--muted-foreground)] hover:text-red-500 border border-[var(--border)] active:scale-95 transition-all ml-auto"
                          >
                            Clear
                          </button>
                        </div>
                      )}
                    </div>
                  );
                })}
              </div>

              {/* Add Set Button */}
              <div className="mt-3 pt-2">
                <button
                  onClick={() => addSetToExercise(exercise.id)}
                  className="flex items-center space-x-1.5 text-xs font-bold text-[var(--foreground)] hover:text-[var(--accent)] py-1.5 px-3 rounded-lg bg-[var(--secondary)] hover:opacity-90 border border-[var(--border)] transition-colors"
                >
                  <Plus className="w-3.5 h-3.5 stroke-[2.5]" />
                  <span>Add Set</span>
                </button>
              </div>
            </div>
          );
        })}

        {/* Add Exercise Button */}
        <button
          onClick={() => {
            setSwapFromExerciseId(null);
            setShowAddExerciseModal(true);
          }}
          className="w-full py-4 rounded-xl border border-dashed border-[var(--border)] hover:border-[var(--accent)] hover:bg-[var(--card)] text-[var(--muted-foreground)] hover:text-[var(--foreground)] font-bold text-sm transition-colors flex items-center justify-center space-x-2"
        >
          <Plus className="w-5 h-5 stroke-[2]" />
          <span>Add Exercise to Session</span>
        </button>

        {/* Dedicated Cardio Section */}
        <CardioSection
          workoutSessionId={workout.id}
          currentUser={currentUser}
          onOpenAuthModal={onOpenAuthModal}
          onSessionLogged={() => {
            onWorkoutUpdated();
            onCardioLogged?.();
          }}
        />
      </div>

      {/* Add / Swap Exercise Modal */}
      {showAddExerciseModal && (
        <div className="fixed inset-0 z-50 bg-black/80 flex items-center justify-center p-4">
          <div className="bg-[var(--card)] border border-[var(--border)] rounded-2xl w-full max-w-lg max-h-[85vh] flex flex-col shadow-2xl">
            <div className="p-4 border-b border-[var(--border)] flex items-center justify-between">
              <div className="flex items-center space-x-2">
                <Dumbbell className="w-5 h-5 text-[var(--accent)]" />
                <h3 className="font-bold text-base text-[var(--foreground)]">
                  {swapFromExerciseId ? "Swap Exercise" : "Select Exercise"}
                </h3>
              </div>
              <button
                onClick={() => {
                  setShowAddExerciseModal(false);
                  setSwapFromExerciseId(null);
                }}
                className="text-[var(--muted-foreground)] hover:text-[var(--foreground)] p-1 rounded-lg hover:bg-[var(--secondary)]"
              >
                <X className="w-5 h-5" />
              </button>
            </div>

            <div className="p-4 border-b border-[var(--border)] space-y-3">
              <div className="relative">
                <Search className="w-4 h-4 absolute left-3 top-3 text-[var(--muted-foreground)]" />
                <input
                  type="text"
                  value={exerciseSearch}
                  onChange={(e) => setExerciseSearch(e.target.value)}
                  placeholder="Search Smith machine, cable, dumbbells..."
                  className="w-full bg-[var(--background)] border border-[var(--border)] rounded-xl pl-9 pr-8 py-2 text-sm text-[var(--foreground)] placeholder-[var(--muted-foreground)] focus:outline-none focus:border-[var(--accent)]"
                />
                {exerciseSearch && (
                  <button
                    onClick={() => setExerciseSearch("")}
                    className="absolute right-2.5 top-2.5 text-[var(--muted-foreground)] hover:text-[var(--foreground)]"
                  >
                    <X className="w-4 h-4" />
                  </button>
                )}
              </div>

              <div className="flex gap-1.5 overflow-x-auto pb-1 text-xs">
                {EXERCISE_CATEGORIES.map((c) => (
                  <button
                    key={c}
                    onClick={() => setSelectedCategory(c)}
                    className={`px-2.5 py-1 rounded-lg font-semibold whitespace-nowrap transition-colors border ${
                      selectedCategory === c
                        ? "bg-[var(--accent)] text-[var(--accent-foreground)] border-transparent"
                        : "bg-[var(--secondary)] text-[var(--muted-foreground)] hover:text-[var(--foreground)] border-[var(--border)]"
                    }`}
                  >
                    {c}
                  </button>
                ))}
              </div>

              <div className="flex gap-1.5 overflow-x-auto pb-1 text-xs">
                {MUSCLE_GROUPS.map((m) => (
                  <button
                    key={m}
                    onClick={() => setSelectedMuscle(m)}
                    className={`px-2.5 py-1 rounded-lg font-semibold whitespace-nowrap transition-colors border ${
                      selectedMuscle === m
                        ? "bg-[var(--accent)] text-[var(--accent-foreground)] border-transparent"
                        : "bg-[var(--background)] text-[var(--muted-foreground)] hover:text-[var(--foreground)] border-[var(--border)]"
                    }`}
                  >
                    {m}
                  </button>
                ))}
              </div>
            </div>

            <div className="p-2 overflow-y-auto flex-1 divide-y divide-[var(--border)]">
              {filteredExercises.length === 0 ? (
                <div className="text-center py-8 text-[var(--muted-foreground)] text-sm">
                  No exercises matching your filter.
                </div>
              ) : (
                filteredExercises.map((ex) => (
                  <button
                    key={ex.id}
                    onClick={() => handleSelectModalExercise(ex.id)}
                    className="w-full text-left p-3 rounded-xl hover:bg-[var(--secondary)] transition-colors flex items-center justify-between group"
                  >
                    <div>
                      <div className="font-bold text-sm text-[var(--foreground)] group-hover:text-[var(--accent)] transition-colors">
                        {ex.name}
                      </div>
                      <div className="flex items-center gap-2 mt-0.5 text-xs text-[var(--muted-foreground)]">
                        <span className="font-medium text-[var(--foreground)]">{ex.primaryMuscle}</span>
                        <span>•</span>
                        <span>{ex.category}</span>
                        {ex.equipment && (
                          <>
                            <span>•</span>
                            <span>{ex.equipment}</span>
                          </>
                        )}
                      </div>
                    </div>
                    {swapFromExerciseId ? (
                      <ArrowLeftRight className="w-4 h-4 text-[var(--muted-foreground)] group-hover:text-[var(--accent)] transition-colors" />
                    ) : (
                      <Plus className="w-4 h-4 text-[var(--muted-foreground)] group-hover:text-[var(--foreground)] transition-colors" />
                    )}
                  </button>
                ))
              )}
            </div>
          </div>
        </div>
      )}

      {/* Workout Finished Celebration Modal */}
      {finishModalData?.open && (
        <div className="fixed inset-0 z-50 bg-black/80 flex items-center justify-center p-4">
          <div className="bg-[var(--card)] border border-[var(--border)] rounded-2xl w-full max-w-md p-6 text-center shadow-2xl">
            <div className="w-16 h-16 rounded-2xl bg-[var(--accent)] text-[var(--accent-foreground)] mx-auto flex items-center justify-center mb-4">
              <CorgiLogo size={36} className="text-[var(--accent-foreground)]" />
            </div>

            <h2 className="text-2xl font-black text-[var(--foreground)]">Workout Complete!</h2>
            <p className="text-xs text-[var(--muted-foreground)] mt-1">
              Solid session. Stats and personal records have been saved.
            </p>

            <div className="grid grid-cols-3 gap-3 my-6">
              <div className="bg-[var(--background)] border border-[var(--border)] rounded-xl p-3">
                <span className="text-[10px] uppercase font-bold text-[var(--muted-foreground)]">Duration</span>
                <p className="font-mono text-lg font-black text-[var(--foreground)] mt-1">
                  {formatTime(finishModalData.duration)}
                </p>
              </div>
              <div className="bg-[var(--background)] border border-[var(--border)] rounded-xl p-3">
                <span className="text-[10px] uppercase font-bold text-[var(--muted-foreground)]">Volume</span>
                <p className="font-mono text-lg font-black text-[var(--accent)] mt-1">
                  {finishModalData.volume} <span className="text-xs">{unit}</span>
                </p>
              </div>
              <div className="bg-[var(--background)] border border-[var(--border)] rounded-xl p-3">
                <span className="text-[10px] uppercase font-bold text-[var(--muted-foreground)]">Sets</span>
                <p className="font-mono text-lg font-black text-[var(--foreground)] mt-1">
                  {finishModalData.completedSets}
                </p>
              </div>
            </div>

            {finishModalData.newPRs.length > 0 && (
              <div className="bg-[var(--secondary)] border border-[var(--accent)]/50 rounded-xl p-3.5 mb-6 text-left">
                <div className="flex items-center space-x-1.5 text-[var(--accent)] font-bold text-xs mb-2">
                  <Trophy className="w-4 h-4" />
                  <span>NEW PERSONAL RECORDS!</span>
                </div>
                <div className="space-y-1">
                  {finishModalData.newPRs.map((pr) => (
                    <div key={pr.id} className="flex justify-between items-center text-xs">
                      <span className="text-[var(--foreground)] font-semibold">{pr.exercise?.name}</span>
                      <span className="font-mono font-bold text-[var(--accent)]">
                        {pr.value} {unit}
                        {pr.workoutSet?.reps ? ` · ${pr.workoutSet.reps} reps` : ""}
                      </span>
                    </div>
                  ))}
                </div>
              </div>
            )}

            <button
              onClick={() => {
                setFinishModalData(null);
                onWorkoutFinished();
              }}
              className="w-full py-3 rounded-xl bg-[var(--accent)] hover:opacity-90 text-[var(--accent-foreground)] font-bold text-sm transition-colors"
            >
              Done
            </button>
          </div>
        </div>
      )}
    </div>
  );
}
