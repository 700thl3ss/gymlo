"use client";

import React, { useState, useEffect, useRef, useCallback } from "react";
import { Plus, Play, Trash2, Dumbbell, X, Layers, Search, GripVertical, Share2, Check } from "lucide-react";
import {
  MUSCLE_GROUPS,
  EXERCISE_CATEGORIES,
  CUSTOM_EXERCISE_CATEGORIES,
} from "@/lib/constants";
import { UserProfile } from "./AuthModal";
import { ExerciseItem, RoutineItem } from "@/lib/types";

interface RoutineManagerProps {
  onStartRoutine: (routineId: string) => void;
  onStartQuickWorkout: () => void;
  onRoutinesChanged?: () => void;
  currentUser?: UserProfile | null;
  refreshKey?: number;
  onOpenAuthModal?: () => void;
}

export function RoutineManager({
  onStartRoutine,
  onStartQuickWorkout,
  onRoutinesChanged,
  currentUser,
  refreshKey = 0,
  onOpenAuthModal,
}: RoutineManagerProps) {
  const [routines, setRoutines] = useState<RoutineItem[]>([]);
  const [loading, setLoading] = useState(true);
  const [showCreateModal, setShowCreateModal] = useState(false);
  const [editingRoutine, setEditingRoutine] = useState<RoutineItem | null>(null);
  const [availableExercises, setAvailableExercises] = useState<ExerciseItem[]>([]);

  const [routineName, setRoutineName] = useState("");
  const [routineDesc, setRoutineDesc] = useState("");
  const [exerciseSearch, setExerciseSearch] = useState("");
  const [filterCategory, setFilterCategory] = useState("All");
  const [selectedExercises, setSelectedExercises] = useState<
    Array<{ exerciseId: string; exerciseName: string; targetSets: number | string; targetReps: string; notes?: string }>
  >([]);
  const [isSubmitting, setIsSubmitting] = useState(false);
  const [routineError, setRoutineError] = useState<string | null>(null);
  const [editingExNoteId, setEditingExNoteId] = useState<string | null>(null);
  const [confirmDeleteRoutineId, setConfirmDeleteRoutineId] = useState<string | null>(null);

  // Routine-card pointer drag-to-reorder state
  const [routineDragIndex, setRoutineDragIndex] = useState<number | null>(null);
  const [routineDropIndex, setRoutineDropIndex] = useState<number | null>(null);
  const routineCardRefs = useRef<Array<HTMLDivElement | null>>([]);
  const routineDragIndexRef = useRef<number | null>(null);
  const routineDropIndexRef = useRef<number | null>(null);
  const holdTimerRef = useRef<ReturnType<typeof setTimeout> | null>(null);
  const holdStartPosRef = useRef<{ x: number; y: number } | null>(null);
  const justDraggedCardRef = useRef<boolean>(false);

  // Exercise-level pointer drag-to-reorder state inside modal
  const [draggedIndex, setDraggedIndex] = useState<number | null>(null);
  const [dropTarget, setDropTarget] = useState<{ index: number; position: "before" | "after" } | null>(null);
  const draggedIndexRef = useRef<number | null>(null);
  const dropTargetRef = useRef<{ index: number; position: "before" | "after" } | null>(null);
  const exRowRefs = useRef<Array<HTMLDivElement | null>>([]);
  const exerciseListRef = useRef<HTMLDivElement | null>(null);
  const modalFormRef = useRef<HTMLFormElement | null>(null);

  // Custom Exercise State inside Routine Modal
  const [showCustomModal, setShowCustomModal] = useState(false);
  const [customName, setCustomName] = useState("");
  const [customMuscle, setCustomMuscle] = useState("Chest");
  const [customCategory, setCustomCategory] = useState("Smith Machine");
  const [customEquipment, setCustomEquipment] = useState("");
  const [isCreatingCustom, setIsCreatingCustom] = useState(false);
  const [customError, setCustomError] = useState<string | null>(null);

  const [copiedRoutineId, setCopiedRoutineId] = useState<string | null>(null);

  const fetchRoutines = useCallback(async () => {
    if (!currentUser) {
      setRoutines([]);
      setLoading(false);
      return;
    }
    try {
      const res = await fetch("/api/routines");
      const data = await res.json();
      if (data.success) {
        setRoutines(data.routines || []);
      }
    } catch (err) {
      console.error(err);
    } finally {
      setLoading(false);
    }
  }, [currentUser]);

  useEffect(() => {
    let active = true;

    const load = async () => {
      if (!currentUser) {
        await Promise.resolve();
        if (!active) return;
        setRoutines([]);
        setLoading(false);
        return;
      }
      try {
        const res = await fetch("/api/routines");
        const data = await res.json();
        if (active && data.success) {
          setRoutines(data.routines || []);
        }
      } catch (err) {
        console.error(err);
      } finally {
        if (active) setLoading(false);
      }
    };

    load();
    return () => {
      active = false;
    };
  }, [currentUser, refreshKey]);

  useEffect(() => {
    if (showCreateModal && availableExercises.length === 0) {
      fetch("/api/exercises")
        .then((res) => res.json())
        .then((data) => {
          if (data.success) setAvailableExercises(data.exercises);
        })
        .catch(console.error);
    }
  }, [showCreateModal, availableExercises.length]);

  const handleShareRoutine = async (e: React.MouseEvent, routineId: string) => {
    e.stopPropagation();
    if (typeof window === "undefined") return;

    try {
      const res = await fetch(`/api/routines/${routineId}`, {
        method: "PATCH",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ ensureShareCode: true }),
      });
      const data = await res.json();
      const shareCode = data?.routine?.shareCode;
      if (!data.success || !shareCode) return;

      const url = `${window.location.origin}/?importRoutine=${shareCode}`;
      await navigator.clipboard.writeText(url);
      setCopiedRoutineId(routineId);
      setTimeout(() => setCopiedRoutineId(null), 2500);
    } catch (err) {
      console.error("Failed to copy share link:", err);
    }
  };

  const handleCreateCustomExercise = async (e?: React.FormEvent) => {
    if (e) e.preventDefault();
    if (!customName.trim()) return;
    if (!currentUser) {
      onOpenAuthModal?.();
      return;
    }

    setIsCreatingCustom(true);
    setCustomError(null);
    try {
      const res = await fetch("/api/exercises", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          name: customName.trim(),
          primaryMuscle: customMuscle,
          category: customCategory,
          equipment: customEquipment.trim() || customCategory,
        }),
      });
      const data = await res.json();
      if (data.success && data.exercise) {
        const newEx = data.exercise;
        setAvailableExercises((prev) => [newEx, ...prev]);
        setSelectedExercises((prev) => [
          ...prev,
          {
            exerciseId: newEx.id,
            exerciseName: newEx.name,
            targetSets: 2,
            targetReps: "8-12",
            notes: "",
          },
        ]);
        setCustomName("");
        setCustomEquipment("");
        setShowCustomModal(false);
      } else if (data.error) {
        setCustomError(data.error);
      }
    } catch (err) {
      console.error("Failed to create custom exercise:", err);
      setCustomError("Failed to create custom exercise.");
    } finally {
      setIsCreatingCustom(false);
    }
  };

  const openCreateRoutine = () => {
    if (!currentUser) {
      onOpenAuthModal?.();
      return;
    }
    setEditingRoutine(null);
    setRoutineName("");
    setRoutineDesc("");
    setSelectedExercises([]);
    setExerciseSearch("");
    setRoutineError(null);
    setShowCreateModal(true);
  };

  const openEditRoutine = (routine: RoutineItem) => {
    setEditingRoutine(routine);
    setRoutineName(routine.name || "");
    setRoutineDesc(routine.description || "");
    // Preserve full targetReps string silently in state (never displayed in UI)
    setSelectedExercises(
      (routine.exercises || []).map((re) => ({
        exerciseId: re.exerciseId || re.exercise?.id || "",
        exerciseName: re.exercise?.name || "Exercise",
        targetSets: re.targetSets || 2,
        targetReps: re.targetReps || "8-12",
        notes: re.notes || "",
      }))
    );
    setExerciseSearch("");
    setRoutineError(null);
    setShowCreateModal(true);
  };

  const handleAddExerciseToRoutine = (ex: ExerciseItem) => {
    if (selectedExercises.some((item) => item.exerciseId === ex.id)) return;
    setSelectedExercises((prev) => [
      ...prev,
      { exerciseId: ex.id, exerciseName: ex.name, targetSets: 2, targetReps: "8-12", notes: "" },
    ]);
  };

  const handleRemoveExerciseFromRoutine = (exId: string) => {
    setSelectedExercises((prev) => prev.filter((item) => item.exerciseId !== exId));
  };

  // --- Routine Card Pointer Hold-and-Drag Reordering (Desktop + Touch) ---
  const commitRoutineOrder = useCallback(
    (fromIdx: number, toIdx: number) => {
      if (fromIdx === toIdx) return;
      setRoutines((prev) => {
        const reordered = [...prev];
        const [moved] = reordered.splice(fromIdx, 1);
        if (!moved) return prev;
        reordered.splice(toIdx, 0, moved);

        fetch("/api/routines", {
          method: "PATCH",
          headers: { "Content-Type": "application/json" },
          body: JSON.stringify({ orderedIds: reordered.map((r) => r.id) }),
        })
          .then(() => onRoutinesChanged?.())
          .catch(console.error);

        return reordered;
      });
    },
    [onRoutinesChanged]
  );

  const startRoutineCardDrag = useCallback((idx: number) => {
    routineDragIndexRef.current = idx;
    routineDropIndexRef.current = idx;
    setRoutineDragIndex(idx);
    setRoutineDropIndex(idx);

    const onPointerMove = (ev: PointerEvent) => {
      if (routineDragIndexRef.current === null) return;
      for (let i = 0; i < routineCardRefs.current.length; i++) {
        const el = routineCardRefs.current[i];
        if (!el) continue;
        const rect = el.getBoundingClientRect();
        if (
          ev.clientX >= rect.left &&
          ev.clientX <= rect.right &&
          ev.clientY >= rect.top &&
          ev.clientY <= rect.bottom
        ) {
          routineDropIndexRef.current = i;
          setRoutineDropIndex(i);
          break;
        }
      }
    };

    const finishCardDrag = () => {
      window.removeEventListener("pointermove", onPointerMove);
      window.removeEventListener("pointerup", finishCardDrag);
      window.removeEventListener("pointercancel", finishCardDrag);

      const from = routineDragIndexRef.current;
      const to = routineDropIndexRef.current;
      routineDragIndexRef.current = null;
      routineDropIndexRef.current = null;
      setRoutineDragIndex(null);
      setRoutineDropIndex(null);

      if (from !== null && to !== null && from !== to) {
        justDraggedCardRef.current = true;
        setTimeout(() => {
          justDraggedCardRef.current = false;
        }, 150);
        commitRoutineOrder(from, to);
      }
    };

    window.addEventListener("pointermove", onPointerMove);
    window.addEventListener("pointerup", finishCardDrag);
    window.addEventListener("pointercancel", finishCardDrag);
  }, [commitRoutineOrder]);

  const handleCardPointerDown = (e: React.PointerEvent, idx: number) => {
    if (e.button !== 0 && e.pointerType === "mouse") return;
    const target = e.target as HTMLElement;
    if (target.closest("button")) return;

    holdStartPosRef.current = { x: e.clientX, y: e.clientY };
    if (holdTimerRef.current) clearTimeout(holdTimerRef.current);

    const cancelHold = () => {
      if (holdTimerRef.current) {
        clearTimeout(holdTimerRef.current);
        holdTimerRef.current = null;
      }
      window.removeEventListener("pointermove", checkMove);
      window.removeEventListener("pointerup", cancelHold);
      window.removeEventListener("pointercancel", cancelHold);
    };

    const checkMove = (ev: PointerEvent) => {
      if (!holdStartPosRef.current) return;
      const dx = ev.clientX - holdStartPosRef.current.x;
      const dy = ev.clientY - holdStartPosRef.current.y;
      if (Math.hypot(dx, dy) > 8) {
        cancelHold();
      }
    };

    window.addEventListener("pointermove", checkMove);
    window.addEventListener("pointerup", cancelHold);
    window.addEventListener("pointercancel", cancelHold);

    holdTimerRef.current = setTimeout(() => {
      window.removeEventListener("pointermove", checkMove);
      window.removeEventListener("pointerup", cancelHold);
      window.removeEventListener("pointercancel", cancelHold);
      justDraggedCardRef.current = true;
      startRoutineCardDrag(idx);
    }, 280);
  };

  // --- Exercise Grip Handle Pointer Drag Reordering (Desktop + iOS/Android Touch) ---
  const handleExerciseGripPointerDown = (e: React.PointerEvent, index: number) => {
    e.preventDefault();
    e.stopPropagation();

    draggedIndexRef.current = index;
    dropTargetRef.current = null;
    setDraggedIndex(index);
    setDropTarget(null);

    const onPointerMove = (ev: PointerEvent) => {
      const fromIdx = draggedIndexRef.current;
      if (fromIdx === null) return;

      // Auto-scroll exercise list near top/bottom edges
      const container = exerciseListRef.current;
      if (container) {
        const rect = container.getBoundingClientRect();
        const edgeThreshold = 50;
        if (ev.clientY - rect.top < edgeThreshold) {
          const factor = Math.max(1, (edgeThreshold - (ev.clientY - rect.top)) / 8);
          container.scrollTop -= factor * 5;
        } else if (rect.bottom - ev.clientY < edgeThreshold) {
          const factor = Math.max(1, (edgeThreshold - (rect.bottom - ev.clientY)) / 8);
          container.scrollTop += factor * 5;
        }
      }

      // Auto-scroll modal form near top/bottom edges
      const formContainer = modalFormRef.current;
      if (formContainer) {
        const formRect = formContainer.getBoundingClientRect();
        if (ev.clientY - formRect.top < 40) {
          formContainer.scrollTop -= 10;
        } else if (formRect.bottom - ev.clientY < 40) {
          formContainer.scrollTop += 10;
        }
      }

      // Find hovered exercise row by bounding rect
      let matchedIdx: number | null = null;
      let matchedPosition: "before" | "after" = "before";

      for (let i = 0; i < exRowRefs.current.length; i++) {
        const rowEl = exRowRefs.current[i];
        if (!rowEl) continue;
        const rect = rowEl.getBoundingClientRect();
        if (ev.clientY >= rect.top - 8 && ev.clientY <= rect.bottom + 8) {
          matchedIdx = i;
          matchedPosition = ev.clientY < rect.top + rect.height / 2 ? "before" : "after";
          break;
        }
      }

      if (matchedIdx === null || matchedIdx === fromIdx) {
        dropTargetRef.current = null;
        setDropTarget(null);
        return;
      }

      if (
        (matchedPosition === "before" && matchedIdx === fromIdx + 1) ||
        (matchedPosition === "after" && matchedIdx === fromIdx - 1)
      ) {
        dropTargetRef.current = null;
        setDropTarget(null);
        return;
      }

      const nextTarget = { index: matchedIdx, position: matchedPosition };
      dropTargetRef.current = nextTarget;
      setDropTarget(nextTarget);
    };

    const onPointerUp = () => {
      window.removeEventListener("pointermove", onPointerMove);
      window.removeEventListener("pointerup", onPointerUp);
      window.removeEventListener("pointercancel", onPointerUp);

      const fromIdx = draggedIndexRef.current;
      const target = dropTargetRef.current;

      if (fromIdx !== null && target !== null && fromIdx !== target.index) {
        const { index: targetIndex, position } = target;
        setSelectedExercises((prev) => {
          const updated = [...prev];
          const [draggedItem] = updated.splice(fromIdx, 1);
          if (!draggedItem) return prev;

          let insertionIndex = targetIndex;
          if (position === "after") {
            insertionIndex = fromIdx < targetIndex ? targetIndex : targetIndex + 1;
          } else {
            insertionIndex = fromIdx < targetIndex ? targetIndex - 1 : targetIndex;
          }

          updated.splice(Math.max(0, Math.min(updated.length, insertionIndex)), 0, draggedItem);
          return updated;
        });
      }

      draggedIndexRef.current = null;
      dropTargetRef.current = null;
      setDraggedIndex(null);
      setDropTarget(null);
    };

    window.addEventListener("pointermove", onPointerMove);
    window.addEventListener("pointerup", onPointerUp);
    window.addEventListener("pointercancel", onPointerUp);
  };

  const handleSaveRoutine = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!routineName.trim()) return;

    setIsSubmitting(true);
    setRoutineError(null);
    try {
      const normalizedExercises = selectedExercises.map((item) => ({
        ...item,
        targetSets: Math.max(1, parseInt(String(item.targetSets), 10) || 2),
        targetReps: String(item.targetReps || "8-12"),
      }));

      if (editingRoutine) {
        const res = await fetch(`/api/routines/${editingRoutine.id}`, {
          method: "PATCH",
          headers: { "Content-Type": "application/json" },
          body: JSON.stringify({
            name: routineName.trim(),
            description: routineDesc.trim(),
            exercises: normalizedExercises,
          }),
        });
        const data = await res.json();
        if (data.success) {
          setShowCreateModal(false);
          setEditingRoutine(null);
          setRoutineName("");
          setRoutineDesc("");
          setSelectedExercises([]);
          fetchRoutines();
          onRoutinesChanged?.();
        } else {
          setRoutineError(data.error || "Failed to update routine.");
        }
      } else {
        const res = await fetch("/api/routines", {
          method: "POST",
          headers: { "Content-Type": "application/json" },
          body: JSON.stringify({
            name: routineName.trim(),
            description: routineDesc.trim(),
            exercises: normalizedExercises,
          }),
        });
        const data = await res.json();
        if (data.success) {
          setShowCreateModal(false);
          setRoutineName("");
          setRoutineDesc("");
          setSelectedExercises([]);
          fetchRoutines();
          onRoutinesChanged?.();
        } else {
          setRoutineError(data.error || "Failed to create routine.");
        }
      }
    } catch (err) {
      console.error(err);
      setRoutineError("Failed to save routine.");
    } finally {
      setIsSubmitting(false);
    }
  };

  const handleDeleteRoutine = async (e: React.MouseEvent, id: string) => {
    e.stopPropagation();
    if (confirmDeleteRoutineId !== id) {
      setConfirmDeleteRoutineId(id);
      setTimeout(() => {
        setConfirmDeleteRoutineId((prev) => (prev === id ? null : prev));
      }, 3000);
      return;
    }
    setConfirmDeleteRoutineId(null);

    try {
      const res = await fetch(`/api/routines/${id}`, { method: "DELETE" });
      const data = await res.json();
      if (data.success) {
        setRoutines((prev) => prev.filter((r) => r.id !== id));
        onRoutinesChanged?.();
      }
    } catch (err) {
      console.error(err);
    }
  };

  const filteredExercises = availableExercises.filter((ex) => {
    const q = exerciseSearch.toLowerCase();
    const matchesSearch =
      ex.name.toLowerCase().includes(q) ||
      ex.primaryMuscle.toLowerCase().includes(q) ||
      (ex.equipment && ex.equipment.toLowerCase().includes(q));
    const matchesCat =
      filterCategory === "All" || ex.category === filterCategory;
    return matchesSearch && matchesCat;
  });

  return (
    <div className="space-y-6 pb-24">
      {/* Top Banner / Actions */}
      <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-4 bg-[var(--card)] border border-[var(--border)] p-5 rounded-2xl">
        <div>
          <h2 className="text-xl font-black text-[var(--foreground)] flex items-center gap-2">
            <Layers className="w-5 h-5 text-[var(--accent)]" /> Workout Routines
          </h2>
          <p className="text-xs text-[var(--muted-foreground)] mt-1">
            Pick a routine to launch your session with pre-filled sets, or build a custom program.
          </p>
        </div>

        <div className="flex items-center gap-2">
          <button
            onClick={onStartQuickWorkout}
            className="px-4 py-2.5 rounded-xl bg-[var(--secondary)] hover:opacity-90 text-[var(--foreground)] font-bold text-xs transition-colors border border-[var(--border)] flex items-center space-x-1.5"
          >
            <Play className="w-3.5 h-3.5 text-[var(--accent)] fill-[var(--accent)]" />
            <span>Quick Start</span>
          </button>
          <button
            onClick={openCreateRoutine}
            className="px-4 py-2.5 rounded-xl bg-[var(--accent)] hover:opacity-90 text-[var(--accent-foreground)] font-bold text-xs transition-colors flex items-center space-x-1.5"
          >
            <Plus className="w-4 h-4 stroke-[2.5]" />
            <span>New Routine</span>
          </button>
        </div>
      </div>

      {/* Routine Cards Grid */}
      {!currentUser ? (
        <div className="text-center py-12 bg-[var(--card)] border border-dashed border-[var(--border)] rounded-2xl p-8 space-y-3">
          <Dumbbell className="w-8 h-8 text-[var(--muted-foreground)] mx-auto" />
          <h3 className="text-sm font-bold text-[var(--foreground)]">Log in to manage your routines</h3>
          <p className="text-xs text-[var(--muted-foreground)]">
            Your custom splits and saved machine notes are synced to your account.
          </p>
          <button
            type="button"
            onClick={onOpenAuthModal}
            className="px-4 py-2 rounded-xl bg-[var(--accent)] text-[var(--accent-foreground)] font-bold text-xs"
          >
            Log In / Sign Up
          </button>
        </div>
      ) : loading ? (
        <div className="py-12 text-center text-[var(--muted-foreground)] text-sm">Loading routines...</div>
      ) : routines.length === 0 ? (
        <div className="text-center py-12 bg-[var(--card)] border border-dashed border-[var(--border)] rounded-2xl p-8">
          <Dumbbell className="w-8 h-8 text-[var(--muted-foreground)] mx-auto mb-2" />
          <h3 className="text-sm font-bold text-[var(--foreground)]">No routines yet</h3>
          <p className="text-xs text-[var(--muted-foreground)] mt-1">
            Create your first workout routine to easily track your sessions.
          </p>
        </div>
      ) : (
        <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
          {routines.map((routine, rIdx) => {
            const isDragging = routineDragIndex === rIdx;
            const isDropTarget = routineDropIndex === rIdx && routineDragIndex !== rIdx;
            return (
              <div
                key={routine.id}
                ref={(el) => {
                  routineCardRefs.current[rIdx] = el;
                }}
                onPointerDown={(e) => handleCardPointerDown(e, rIdx)}
                className={`bg-[var(--card)] border rounded-2xl p-5 flex flex-col justify-between transition-all select-none ${
                  isDragging
                    ? "opacity-40 scale-95 border-[var(--accent)]"
                    : isDropTarget
                    ? "border-[var(--accent)] border-dashed shadow-lg"
                    : "border-[var(--border)] hover:border-[var(--accent)]"
                }`}
              >
                {/* Clean Card Body (tapping opens editor; no Edit button, no pencil icon, no hint text) */}
                <div
                  onClick={() => {
                    if (justDraggedCardRef.current) return;
                    openEditRoutine(routine);
                  }}
                  className="cursor-pointer"
                >
                  <div className="flex items-start justify-between">
                    <div className="flex items-center gap-2 flex-1 min-w-0">
                      <button
                        type="button"
                        onPointerDown={(e) => {
                          e.stopPropagation();
                          e.preventDefault();
                          startRoutineCardDrag(rIdx);
                        }}
                        onClick={(e) => e.stopPropagation()}
                        className="cursor-grab active:cursor-grabbing text-[var(--muted-foreground)] hover:text-[var(--accent)] p-0.5 rounded touch-none shrink-0"
                        title="Hold or drag to reorder"
                      >
                        <GripVertical className="w-4 h-4" />
                      </button>
                      <h3 className="text-base font-bold text-[var(--foreground)] hover:text-[var(--accent)] transition-colors truncate">
                        {routine.name}
                      </h3>
                    </div>
                    <div className="flex items-center space-x-1 shrink-0">
                      <button
                        type="button"
                        onClick={(e) => handleShareRoutine(e, routine.id)}
                        className="text-[var(--muted-foreground)] hover:text-[var(--accent)] p-1 rounded-lg transition-colors"
                        title="Share routine with a friend"
                      >
                        {copiedRoutineId === routine.id ? (
                          <Check className="w-4 h-4 text-emerald-500" />
                        ) : (
                          <Share2 className="w-4 h-4" />
                        )}
                      </button>
                      <button
                        type="button"
                        onClick={(e) => handleDeleteRoutine(e, routine.id)}
                        className={`p-1 rounded-lg transition-colors text-[10px] font-bold ${
                          confirmDeleteRoutineId === routine.id
                            ? "bg-red-500/15 text-red-400 border border-red-500/30 px-2"
                            : "text-[var(--muted-foreground)] hover:text-red-500"
                        }`}
                        title="Delete routine"
                      >
                        {confirmDeleteRoutineId === routine.id ? (
                          "Delete?"
                        ) : (
                          <Trash2 className="w-4 h-4" />
                        )}
                      </button>
                    </div>
                  </div>

                  {routine.description && (
                    <p className="text-xs text-[var(--muted-foreground)] mt-1.5 line-clamp-2 ml-6">
                      {routine.description}
                    </p>
                  )}

                  {/* Exercises Preview — sets count only (no target reps) */}
                  <div className="mt-4 pt-3 border-t border-[var(--border)] space-y-1.5">
                    <span className="text-[10px] font-black uppercase tracking-wider text-[var(--muted-foreground)]">
                      {routine.exercises?.length || 0} Exercises:
                    </span>
                    <div className="flex flex-wrap gap-1.5">
                      {routine.exercises?.slice(0, 5).map((re) => (
                        <span
                          key={re.id}
                          className="text-[11px] font-medium bg-[var(--secondary)] text-[var(--foreground)] px-2 py-0.5 rounded border border-[var(--border)]"
                        >
                          {re.exercise?.name} ({re.targetSets} sets)
                        </span>
                      ))}
                      {(routine.exercises?.length || 0) > 5 && (
                        <span className="text-[11px] font-semibold text-[var(--muted-foreground)] py-0.5 px-1">
                          +{(routine.exercises?.length || 0) - 5} more
                        </span>
                      )}
                    </div>
                  </div>
                </div>

                {/* Full-Width Start Routine Button */}
                <button
                  type="button"
                  onClick={() => onStartRoutine(routine.id)}
                  className="mt-5 w-full py-3 rounded-xl bg-[var(--secondary)] hover:bg-[var(--accent)] hover:text-[var(--accent-foreground)] text-[var(--foreground)] font-bold text-sm border border-[var(--border)] transition-colors flex items-center justify-center space-x-1.5"
                >
                  <Play className="w-4 h-4 fill-current" />
                  <span>Start Routine</span>
                </button>
              </div>
            );
          })}
        </div>
      )}

      {/* Create / Edit Routine Modal */}
      {showCreateModal && (
        <div className="fixed inset-0 z-50 bg-black/80 flex items-center justify-center p-4">
          <div className="bg-[var(--card)] border border-[var(--border)] rounded-2xl w-full max-w-lg max-h-[90vh] flex flex-col shadow-2xl overflow-hidden">
            <div className="p-4 border-b border-[var(--border)] flex items-center justify-between">
              <div>
                <h3 className="font-bold text-base text-[var(--foreground)]">
                  {editingRoutine ? "Edit Routine" : "Create New Routine"}
                </h3>
                <p className="text-[11px] text-[var(--muted-foreground)]">
                  {editingRoutine
                    ? "Update routine name, notes, and exercises"
                    : "Build a program with target sets"}
                </p>
              </div>
              <button
                onClick={() => {
                  setShowCreateModal(false);
                  setEditingRoutine(null);
                }}
                className="text-[var(--muted-foreground)] hover:text-[var(--foreground)] p-1 rounded-lg hover:bg-[var(--secondary)]"
              >
                <X className="w-5 h-5" />
              </button>
            </div>

            <form ref={modalFormRef} onSubmit={handleSaveRoutine} className="flex-1 overflow-y-auto p-4 space-y-4">
              {routineError && (
                <div className="bg-red-500/10 border border-red-500/30 text-red-400 text-xs p-2.5 rounded-xl">
                  {routineError}
                </div>
              )}

              <div>
                <label className="text-xs font-bold uppercase text-[var(--muted-foreground)]">Routine Name *</label>
                <input
                  type="text"
                  required
                  value={routineName}
                  onChange={(e) => setRoutineName(e.target.value)}
                  placeholder="e.g. Upper Body Hypertrophy"
                  className="w-full mt-1.5 bg-[var(--background)] border border-[var(--border)] rounded-xl px-3 py-2 text-sm text-[var(--foreground)] placeholder-[var(--muted-foreground)] focus:outline-none focus:border-[var(--accent)]"
                />
              </div>

              <div>
                <label className="text-xs font-bold uppercase text-[var(--muted-foreground)]">Description</label>
                <textarea
                  rows={2}
                  value={routineDesc}
                  onChange={(e) => setRoutineDesc(e.target.value)}
                  placeholder="Brief notes or focus areas..."
                  className="w-full mt-1.5 bg-[var(--background)] border border-[var(--border)] rounded-xl px-3 py-2 text-sm text-[var(--foreground)] placeholder-[var(--muted-foreground)] focus:outline-none focus:border-[var(--accent)]"
                />
              </div>

              {/* Selected Routine Exercises (Grip-handle Pointer Drag Reordering, NO up/down arrows, NO target reps) */}
              <div>
                <label className="text-xs font-bold uppercase text-[var(--muted-foreground)] block mb-2">
                  Routine Exercises ({selectedExercises.length})
                </label>
                {selectedExercises.length === 0 ? (
                  <p className="text-xs text-[var(--muted-foreground)] italic bg-[var(--background)] p-3 rounded-xl border border-[var(--border)]">
                    No exercises added yet. Search and click an exercise below to add it.
                  </p>
                ) : (
                  <div
                    ref={exerciseListRef}
                    className="space-y-2 max-h-64 overflow-y-auto scroll-smooth p-0.5"
                  >
                    {selectedExercises.map((item, idx) => {
                      const isDragging = draggedIndex === idx;
                      const isDropTargetBefore = dropTarget?.index === idx && dropTarget?.position === "before";
                      const isDropTargetAfter = dropTarget?.index === idx && dropTarget?.position === "after";

                      return (
                        <div
                          key={item.exerciseId}
                          ref={(el) => {
                            exRowRefs.current[idx] = el;
                          }}
                          className="flex flex-col"
                        >
                          {isDropTargetBefore && (
                            <div className="h-9 my-1 rounded-xl border-2 border-dashed border-[var(--accent)] bg-[var(--accent)]/10 flex items-center justify-center transition-all duration-150">
                              <span className="text-[11px] font-bold text-[var(--accent)] tracking-wider uppercase">
                                Drop here
                              </span>
                            </div>
                          )}

                          <div
                            className={`bg-[var(--background)] border p-2.5 rounded-xl flex flex-col gap-1.5 transition-all duration-150 ease-out ${
                              isDragging
                                ? "opacity-30 scale-[0.97] border-dashed border-[var(--accent)] bg-[var(--accent)]/5"
                                : "border-[var(--border)] hover:border-[var(--muted-foreground)]"
                            }`}
                          >
                            <div className="flex items-center justify-between gap-2">
                              <div className="flex items-center space-x-2 flex-1 min-w-0">
                                <div
                                  onPointerDown={(e) => handleExerciseGripPointerDown(e, idx)}
                                  className="cursor-grab active:cursor-grabbing text-[var(--muted-foreground)] hover:text-[var(--accent)] p-1 rounded transition-colors touch-none shrink-0"
                                  title="Drag to reorder"
                                >
                                  <GripVertical className="w-4 h-4 stroke-[2.2]" />
                                </div>

                                <span className="font-mono text-xs font-bold text-[var(--accent)] w-4 shrink-0">
                                  {idx + 1}.
                                </span>
                                <span
                                  className="text-xs font-bold text-[var(--foreground)] truncate select-none cursor-pointer hover:text-[var(--accent)] transition-colors"
                                  title="Tap to add/edit note for this exercise"
                                  onClick={() =>
                                    setEditingExNoteId(
                                      editingExNoteId === item.exerciseId ? null : item.exerciseId
                                    )
                                  }
                                >
                                  {item.exerciseName}
                                  <span className="ml-1.5 text-[var(--muted-foreground)] text-[10px]">
                                    {item.notes ? "Note" : "+ note"}
                                  </span>
                                </span>
                              </div>

                              <div className="flex items-center space-x-2 text-xs shrink-0">
                                <input
                                  type="text"
                                  inputMode="numeric"
                                  pattern="[0-9]*"
                                  value={item.targetSets === undefined ? "" : item.targetSets}
                                  onFocus={(e) => e.currentTarget.select()}
                                  onChange={(e) => {
                                    const val = e.target.value.replace(/[^0-9]/g, "");
                                    setSelectedExercises((prev) =>
                                      prev.map((ex) =>
                                        ex.exerciseId === item.exerciseId ? { ...ex, targetSets: val } : ex
                                      )
                                    );
                                  }}
                                  onBlur={() => {
                                    setSelectedExercises((prev) =>
                                      prev.map((ex) => {
                                        if (ex.exerciseId !== item.exerciseId) return ex;
                                        const num = parseInt(String(ex.targetSets), 10);
                                        return { ...ex, targetSets: isNaN(num) || num < 1 ? 2 : num };
                                      })
                                    );
                                  }}
                                  placeholder="2"
                                  className="w-12 text-center bg-[var(--card)] border border-[var(--border)] rounded py-1 text-[var(--foreground)] font-mono focus:outline-none focus:border-[var(--accent)]"
                                  title="Target sets"
                                />
                                <span className="text-[var(--muted-foreground)]">sets</span>
                                <button
                                  type="button"
                                  onClick={() => handleRemoveExerciseFromRoutine(item.exerciseId)}
                                  className="text-[var(--muted-foreground)] hover:text-red-500 p-1 ml-1"
                                >
                                  <Trash2 className="w-3.5 h-3.5" />
                                </button>
                              </div>
                            </div>

                            {editingExNoteId === item.exerciseId && (
                              <div className="ml-7">
                                <textarea
                                  autoFocus
                                  rows={2}
                                  placeholder="Add a note for this exercise (e.g. settings, seat #)..."
                                  value={item.notes || ""}
                                  onChange={(e) =>
                                    setSelectedExercises((prev) =>
                                      prev.map((ex) =>
                                        ex.exerciseId === item.exerciseId
                                          ? { ...ex, notes: e.target.value }
                                          : ex
                                      )
                                    )
                                  }
                                  className="w-full bg-[var(--card)] border border-[var(--accent)] rounded-lg px-2.5 py-1.5 text-xs text-[var(--foreground)] placeholder-[var(--muted-foreground)] focus:outline-none resize-none"
                                />
                              </div>
                            )}
                          </div>

                          {isDropTargetAfter && (
                            <div className="h-9 my-1 rounded-xl border-2 border-dashed border-[var(--accent)] bg-[var(--accent)]/10 flex items-center justify-center transition-all duration-150">
                              <span className="text-[11px] font-bold text-[var(--accent)] tracking-wider uppercase">
                                Drop here
                              </span>
                            </div>
                          )}
                        </div>
                      );
                    })}
                  </div>
                )}
              </div>

              {/* SEARCH & ADD EXERCISE SECTION */}
              <div className="space-y-2 pt-2 border-t border-[var(--border)]">
                <div className="flex items-center justify-between">
                  <div className="flex items-center space-x-2">
                    <label className="text-xs font-bold uppercase text-[var(--muted-foreground)]">
                      Search & Add Exercises
                    </label>
                    <span className="text-[11px] text-[var(--muted-foreground)] font-mono">
                      ({filteredExercises.length} available)
                    </span>
                  </div>
                  <button
                    type="button"
                    onClick={() => {
                      if (!showCustomModal && exerciseSearch) {
                        setCustomName(exerciseSearch);
                      }
                      setCustomError(null);
                      setShowCustomModal(!showCustomModal);
                    }}
                    className="px-2.5 py-1 rounded-lg text-xs font-bold bg-[var(--secondary)] hover:bg-[var(--accent)] hover:text-[var(--accent-foreground)] text-[var(--accent)] border border-[var(--border)] transition-colors flex items-center space-x-1"
                    title="Add custom exercise"
                  >
                    <Plus className="w-3.5 h-3.5 stroke-[2.5]" />
                    <span>Add Custom Exercise</span>
                  </button>
                </div>

                {/* Inline Custom Exercise Creator */}
                {showCustomModal && (
                  <div className="bg-[var(--background)] border border-[var(--accent)] rounded-xl p-3.5 space-y-3">
                    <div className="flex items-center justify-between">
                      <div className="flex items-center space-x-1.5 text-xs font-bold text-[var(--accent)]">
                        <Dumbbell className="w-3.5 h-3.5" />
                        <span>Create Custom Exercise</span>
                      </div>
                      <button
                        type="button"
                        onClick={() => setShowCustomModal(false)}
                        className="text-[var(--muted-foreground)] hover:text-[var(--foreground)] p-1 rounded"
                      >
                        <X className="w-4 h-4" />
                      </button>
                    </div>

                    {customError && (
                      <div className="bg-red-500/10 border border-red-500/30 text-red-400 text-xs p-2 rounded-lg">
                        {customError}
                      </div>
                    )}

                    <div className="space-y-2">
                      <div>
                        <label className="text-[10px] font-bold uppercase text-[var(--muted-foreground)] block">
                          Exercise Name *
                        </label>
                        <input
                          type="text"
                          value={customName}
                          onChange={(e) => setCustomName(e.target.value)}
                          placeholder="e.g. Incline Smith Shrug, Belt Squat..."
                          className="w-full mt-1 bg-[var(--card)] border border-[var(--border)] rounded-lg px-2.5 py-1.5 text-xs text-[var(--foreground)] focus:outline-none focus:border-[var(--accent)]"
                        />
                      </div>

                      <div className="grid grid-cols-2 gap-2">
                        <div>
                          <label className="text-[10px] font-bold uppercase text-[var(--muted-foreground)] block">
                            Primary Muscle *
                          </label>
                          <select
                            value={customMuscle}
                            onChange={(e) => setCustomMuscle(e.target.value)}
                            className="w-full mt-1 bg-[var(--card)] border border-[var(--border)] rounded-lg px-2 py-1.5 text-xs text-[var(--foreground)] focus:outline-none focus:border-[var(--accent)] cursor-pointer"
                          >
                            {MUSCLE_GROUPS.filter((m) => m !== "All").map((m) => (
                              <option key={m} value={m}>
                                {m}
                              </option>
                            ))}
                          </select>
                        </div>

                        <div>
                          <label className="text-[10px] font-bold uppercase text-[var(--muted-foreground)] block">
                            Category
                          </label>
                          <select
                            value={customCategory}
                            onChange={(e) => setCustomCategory(e.target.value)}
                            className="w-full mt-1 bg-[var(--card)] border border-[var(--border)] rounded-lg px-2 py-1.5 text-xs text-[var(--foreground)] focus:outline-none focus:border-[var(--accent)] cursor-pointer"
                          >
                            {CUSTOM_EXERCISE_CATEGORIES.map((c) => (
                              <option key={c} value={c}>
                                {c}
                              </option>
                            ))}
                          </select>
                        </div>
                      </div>

                      <div>
                        <label className="text-[10px] font-bold uppercase text-[var(--muted-foreground)] block">
                          Equipment / Notes (optional)
                        </label>
                        <input
                          type="text"
                          value={customEquipment}
                          onChange={(e) => setCustomEquipment(e.target.value)}
                          placeholder="e.g. Lever Machine, Smith Machine, Cable..."
                          className="w-full mt-1 bg-[var(--card)] border border-[var(--border)] rounded-lg px-2.5 py-1.5 text-xs text-[var(--foreground)] focus:outline-none focus:border-[var(--accent)]"
                        />
                      </div>

                      <div className="flex items-center justify-end space-x-2 pt-1">
                        <button
                          type="button"
                          onClick={() => setShowCustomModal(false)}
                          className="px-3 py-1.5 rounded-lg text-xs text-[var(--muted-foreground)] hover:text-[var(--foreground)] hover:bg-[var(--secondary)]"
                        >
                          Cancel
                        </button>
                        <button
                          type="button"
                          onClick={handleCreateCustomExercise}
                          disabled={isCreatingCustom || !customName.trim()}
                          className="px-3 py-1.5 rounded-lg bg-[var(--accent)] text-[var(--accent-foreground)] font-bold text-xs disabled:opacity-50 transition-opacity flex items-center space-x-1"
                        >
                          <Plus className="w-3.5 h-3.5 stroke-[2.5]" />
                          <span>{isCreatingCustom ? "Creating..." : "Add to Routine"}</span>
                        </button>
                      </div>
                    </div>
                  </div>
                )}

                <div className="relative">
                  <Search className="w-4 h-4 absolute left-3 top-2.5 text-[var(--muted-foreground)]" />
                  <input
                    type="text"
                    value={exerciseSearch}
                    onChange={(e) => setExerciseSearch(e.target.value)}
                    placeholder="Search Smith machine, bench, curl, squat..."
                    className="w-full bg-[var(--background)] border border-[var(--border)] rounded-xl pl-9 pr-8 py-2 text-xs text-[var(--foreground)] placeholder-[var(--muted-foreground)] focus:outline-none focus:border-[var(--accent)]"
                  />
                  {exerciseSearch && (
                    <button
                      type="button"
                      onClick={() => setExerciseSearch("")}
                      className="absolute right-2.5 top-2.5 text-[var(--muted-foreground)] hover:text-[var(--foreground)]"
                    >
                      <X className="w-3.5 h-3.5" />
                    </button>
                  )}
                </div>

                {/* Category Pills */}
                <div className="flex gap-1.5 overflow-x-auto pb-1 text-[11px]">
                  {EXERCISE_CATEGORIES.map((cat) => (
                    <button
                      type="button"
                      key={cat}
                      onClick={() => setFilterCategory(cat)}
                      className={`px-2.5 py-1 rounded-md font-semibold whitespace-nowrap transition-colors border ${
                        filterCategory === cat
                          ? "bg-[var(--accent)] text-[var(--accent-foreground)] border-transparent"
                          : "bg-[var(--secondary)] text-[var(--muted-foreground)] hover:text-[var(--foreground)] border-[var(--border)]"
                      }`}
                    >
                      {cat}
                    </button>
                  ))}
                </div>

                {/* Available Exercise List */}
                <div className="max-h-44 overflow-y-auto divide-y divide-[var(--border)] border border-[var(--border)] rounded-xl bg-[var(--background)]">
                  {filteredExercises.length === 0 ? (
                    <div className="text-center py-5 px-3 text-xs text-[var(--muted-foreground)] space-y-2">
                      <p>No matching exercises found.</p>
                      <button
                        type="button"
                        onClick={() => {
                          setCustomName(exerciseSearch);
                          setShowCustomModal(true);
                        }}
                        className="px-3 py-1.5 rounded-lg bg-[var(--secondary)] hover:bg-[var(--accent)] hover:text-[var(--accent-foreground)] text-[var(--foreground)] font-bold text-xs border border-[var(--border)] transition-colors inline-flex items-center gap-1"
                      >
                        <Plus className="w-3.5 h-3.5" />
                        <span>Create &ldquo;{exerciseSearch || "Custom Exercise"}&rdquo;</span>
                      </button>
                    </div>
                  ) : (
                    filteredExercises.map((ex) => {
                      const isAdded = selectedExercises.some((s) => s.exerciseId === ex.id);
                      return (
                        <button
                          type="button"
                          key={ex.id}
                          disabled={isAdded}
                          onClick={() => handleAddExerciseToRoutine(ex)}
                          className={`w-full text-left px-3 py-2 text-xs flex items-center justify-between transition-colors ${
                            isAdded
                              ? "opacity-40 cursor-not-allowed bg-[var(--card)]"
                              : "hover:bg-[var(--secondary)] text-[var(--muted-foreground)] hover:text-[var(--foreground)]"
                          }`}
                        >
                          <div>
                            <span className="font-semibold text-[var(--foreground)]">{ex.name}</span>
                            <span className="text-[10px] text-[var(--muted-foreground)] ml-2">
                              {ex.primaryMuscle} • {ex.category}
                            </span>
                          </div>
                          <span className="text-xs font-bold text-[var(--accent)]">
                            {isAdded ? "Added" : "+ Add"}
                          </span>
                        </button>
                      );
                    })
                  )}
                </div>
              </div>

              <div className="pt-2">
                <button
                  type="submit"
                  disabled={isSubmitting || !routineName.trim()}
                  className="w-full py-3 rounded-xl bg-[var(--accent)] hover:opacity-90 text-[var(--accent-foreground)] font-bold text-sm transition-colors disabled:opacity-50"
                >
                  {isSubmitting ? "Saving..." : editingRoutine ? "Save Changes" : "Save Routine"}
                </button>
              </div>
            </form>
          </div>
        </div>
      )}
    </div>
  );
}
