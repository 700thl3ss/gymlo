"use client";

import React, { useState, useEffect, useCallback } from "react";
import {
  Trophy,
  Activity,
  Calendar,
  Clock,
  Dumbbell,
  ChevronDown,
  ChevronUp,
  TrendingUp,
  Award,
  Trash2,
  Settings2,
  Eye,
  EyeOff,
  Pencil,
  Check,
  X,
} from "lucide-react";
import { formatTime, calculateEstimated1RM } from "@/lib/utils";
import { WorkoutCalendar } from "./WorkoutCalendar";
import { UserProfile } from "./AuthModal";
import {
  CardioSessionItem,
  ExerciseRecordGroup,
  WorkoutSessionItem,
  WorkoutSetItem,
} from "@/lib/types";

interface RecordsApiResponse {
  records: ExerciseRecordGroup[];
  stats: {
    totalWorkouts: number;
    totalLifetimeVolume: number;
    totalCompletedSets: number;
    totalHours: number;
  };
}

interface HistoryAndStatsProps {
  unit?: "lbs" | "kg";
  currentUser?: UserProfile | null;
  refreshKey?: number;
  onOpenAuthModal?: () => void;
}

export function HistoryAndStats({
  unit = "lbs",
  currentUser,
  refreshKey = 0,
  onOpenAuthModal,
}: HistoryAndStatsProps) {
  const [workouts, setWorkouts] = useState<WorkoutSessionItem[]>([]);
  const [cardioSessions, setCardioSessions] = useState<CardioSessionItem[]>([]);
  const [recordsData, setRecordsData] = useState<RecordsApiResponse | null>(null);
  const [loading, setLoading] = useState(true);
  const [expandedWorkoutId, setExpandedWorkoutId] = useState<string | null>(null);
  const [historyView, setHistoryView] = useState<"calendar" | "list">("calendar");

  // List-view edit & confirm state
  const [editingListWorkoutId, setEditingListWorkoutId] = useState<string | null>(null);
  const [editedListSets, setEditedListSets] = useState<WorkoutSetItem[]>([]);
  const [savingListEdit, setSavingListEdit] = useState(false);
  const [confirmDeleteListId, setConfirmDeleteListId] = useState<string | null>(null);

  // Customize PR Showcase state
  const [isEditingPrs, setIsEditingPrs] = useState(false);
  const [hiddenPrExercises, setHiddenPrExercises] = useState<string[]>(() => {
    if (typeof window !== "undefined") {
      try {
        const saved = localStorage.getItem("gymlo_hidden_prs");
        return saved ? JSON.parse(saved) : [];
      } catch {
        return [];
      }
    }
    return [];
  });

  const fetchData = useCallback(
    async (isInitial = false) => {
      if (!currentUser) {
        setWorkouts([]);
        setCardioSessions([]);
        setRecordsData(null);
        setLoading(false);
        return;
      }

      try {
        if (isInitial) setLoading(true);
        const [workoutsRes, recordsRes, cardioRes] = await Promise.all([
          fetch("/api/workouts"),
          fetch("/api/records"),
          fetch("/api/cardio"),
        ]);

        const [workoutsJson, recordsJson, cardioJson] = await Promise.all([
          workoutsRes.json(),
          recordsRes.json(),
          cardioRes.json(),
        ]);

        if (workoutsJson.success) setWorkouts(workoutsJson.workouts || []);
        if (recordsJson.success) setRecordsData(recordsJson);
        if (cardioJson.success) setCardioSessions(cardioJson.cardioSessions || []);
      } catch (err) {
        console.error(err);
      } finally {
        if (isInitial) setLoading(false);
      }
    },
    [currentUser]
  );

  useEffect(() => {
    let active = true;

    const load = async () => {
      if (!currentUser) {
        await Promise.resolve();
        if (!active) return;
        setWorkouts([]);
        setCardioSessions([]);
        setRecordsData(null);
        setLoading(false);
        return;
      }

      try {
        const [workoutsRes, recordsRes, cardioRes] = await Promise.all([
          fetch("/api/workouts"),
          fetch("/api/records"),
          fetch("/api/cardio"),
        ]);

        const [workoutsJson, recordsJson, cardioJson] = await Promise.all([
          workoutsRes.json(),
          recordsRes.json(),
          cardioRes.json(),
        ]);

        if (!active) return;
        if (workoutsJson.success) setWorkouts(workoutsJson.workouts || []);
        if (recordsJson.success) setRecordsData(recordsJson);
        if (cardioJson.success) setCardioSessions(cardioJson.cardioSessions || []);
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

  const handleDeleteWorkout = async (id: string) => {
    try {
      const res = await fetch(`/api/workouts/${id}`, { method: "DELETE" });
      const data = await res.json();
      if (data.success) {
        await fetchData(false);
      }
    } catch (err) {
      console.error("Failed to delete workout:", err);
    }
  };

  const handleDeleteCardio = async (id: string) => {
    try {
      const res = await fetch(`/api/cardio/${id}`, { method: "DELETE" });
      const data = await res.json();
      if (data.success) {
        await fetchData(false);
      }
    } catch (err) {
      console.error("Failed to delete cardio:", err);
    }
  };

  const handleUpdateWorkoutSets = async (workoutId: string, sets: WorkoutSetItem[]) => {
    const res = await fetch(`/api/workouts/${workoutId}`, {
      method: "PATCH",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ sets }),
    });
    const data = await res.json();
    if (data.success) {
      await fetchData(false);
    }
  };

  const toggleExpand = (id: string) => {
    setExpandedWorkoutId(expandedWorkoutId === id ? null : id);
  };

  const stats = recordsData?.stats || {
    totalWorkouts: 0,
    totalLifetimeVolume: 0,
    totalCompletedSets: 0,
    totalHours: 0,
  };

  const records = recordsData?.records || [];

  return (
    <div className="space-y-6 pb-24">
      {/* Sign In Prompt for Unauthenticated Visitors */}
      {!currentUser && (
        <div className="bg-[var(--secondary)] border border-[var(--border)] rounded-2xl p-5 flex flex-col sm:flex-row items-start sm:items-center justify-between gap-4">
          <div className="space-y-1">
            <h4 className="font-bold text-sm text-[var(--foreground)]">Log in to view your workouts &amp; PR calendar</h4>
            <p className="text-xs text-[var(--muted-foreground)]">
              Your personal training history, PR trophies, and calendar logs are private to your account.
            </p>
          </div>
          <button
            type="button"
            onClick={onOpenAuthModal}
            className="px-4 py-2.5 rounded-xl bg-[var(--accent)] text-[var(--accent-foreground)] font-bold text-xs shadow hover:opacity-90 transition-all shrink-0"
          >
            Log In / Sign Up
          </button>
        </div>
      )}

      {/* KPI Stats Overview Cards */}
      <div className="grid grid-cols-2 md:grid-cols-4 gap-3">
        <div className="bg-[var(--card)] border border-[var(--border)] rounded-2xl p-4">
          <div className="flex items-center space-x-2 text-[var(--muted-foreground)] text-xs font-bold uppercase tracking-wider">
            <Activity className="w-4 h-4 text-[var(--accent)]" />
            <span>Workouts</span>
          </div>
          <p className="font-mono text-2xl font-black text-[var(--foreground)] mt-2">
            {stats.totalWorkouts}
          </p>
          <span className="text-[11px] text-[var(--muted-foreground)]">Logged sessions</span>
        </div>

        <div className="bg-[var(--card)] border border-[var(--border)] rounded-2xl p-4">
          <div className="flex items-center space-x-2 text-[var(--muted-foreground)] text-xs font-bold uppercase tracking-wider">
            <TrendingUp className="w-4 h-4 text-[var(--accent)]" />
            <span>Lifetime Vol</span>
          </div>
          <p className="font-mono text-2xl font-black text-[var(--accent)] mt-2">
            {stats.totalLifetimeVolume > 1000
              ? `${(stats.totalLifetimeVolume / 1000).toFixed(1)}k`
              : stats.totalLifetimeVolume}{" "}
            <span className="text-xs font-normal text-[var(--muted-foreground)]">{unit}</span>
          </p>
          <span className="text-[11px] text-[var(--muted-foreground)]">Total weight moved</span>
        </div>

        <div className="bg-[var(--card)] border border-[var(--border)] rounded-2xl p-4">
          <div className="flex items-center space-x-2 text-[var(--muted-foreground)] text-xs font-bold uppercase tracking-wider">
            <Dumbbell className="w-4 h-4 text-[var(--accent)]" />
            <span>Sets Finished</span>
          </div>
          <p className="font-mono text-2xl font-black text-[var(--foreground)] mt-2">
            {stats.totalCompletedSets}
          </p>
          <span className="text-[11px] text-[var(--muted-foreground)]">Completed sets</span>
        </div>

        <div className="bg-[var(--card)] border border-[var(--border)] rounded-2xl p-4">
          <div className="flex items-center space-x-2 text-[var(--muted-foreground)] text-xs font-bold uppercase tracking-wider">
            <Clock className="w-4 h-4 text-[var(--accent)]" />
            <span>Gym Time</span>
          </div>
          <p className="font-mono text-2xl font-black text-[var(--foreground)] mt-2">
            {stats.totalHours} <span className="text-xs font-normal text-[var(--muted-foreground)]">hrs</span>
          </p>
          <span className="text-[11px] text-[var(--muted-foreground)]">Total active time</span>
        </div>
      </div>

      {/* Personal Records Showcase */}
      {records.length > 0 && (
        <div className="bg-[var(--card)] border border-[var(--border)] rounded-2xl p-5 space-y-4">
          <div className="flex items-center justify-between">
            <div className="flex items-center space-x-2">
              <Trophy className="w-5 h-5 text-[var(--accent)]" />
              <h3 className="font-bold text-base text-[var(--foreground)]">Personal Records (PRs)</h3>
              <span className="text-xs font-mono text-[var(--muted-foreground)]">
                ({records.filter((g) => !hiddenPrExercises.includes(g.exerciseName)).length}/{records.length})
              </span>
            </div>

            <button
              onClick={() => setIsEditingPrs(!isEditingPrs)}
              className={`px-3 py-1.5 rounded-xl text-xs font-bold border transition-colors flex items-center space-x-1.5 ${
                isEditingPrs
                  ? "bg-[var(--accent)] text-[var(--accent-foreground)] border-transparent"
                  : "bg-[var(--secondary)] text-[var(--muted-foreground)] hover:text-[var(--foreground)] border-[var(--border)]"
              }`}
            >
              <Settings2 className="w-3.5 h-3.5" />
              <span>{isEditingPrs ? "Done Editing" : "Customize"}</span>
            </button>
          </div>

          {isEditingPrs && (
            <div className="p-3 rounded-xl bg-[var(--background)] border border-[var(--border)] text-xs flex items-center justify-between gap-2">
              <span className="text-[var(--muted-foreground)]">
                Tap the eye icon on any exercise card to show or hide it from your PR showcase.
              </span>
              <div className="flex items-center gap-2 shrink-0">
                <button
                  onClick={() => {
                    setHiddenPrExercises([]);
                    try {
                      localStorage.removeItem("gymlo_hidden_prs");
                    } catch {}
                  }}
                  className="px-2.5 py-1 rounded-lg bg-[var(--secondary)] text-[var(--foreground)] font-semibold hover:border-[var(--accent)] border border-[var(--border)] text-[11px]"
                >
                  Show All
                </button>
              </div>
            </div>
          )}

          <div className="grid grid-cols-1 sm:grid-cols-2 md:grid-cols-3 gap-3">
            {records
              .filter((group) => isEditingPrs || !hiddenPrExercises.includes(group.exerciseName))
              .map((group) => {
                const isHidden = hiddenPrExercises.includes(group.exerciseName);
                const prWeight = group.maxWeight || 0;
                const prReps = group.repsAtMaxWeight || 0;
                const est1RM =
                  group.est1RM ||
                  (prWeight > 0 ? calculateEstimated1RM(prWeight, prReps || 1) : 0);

                const toggleVisibility = () => {
                  const updated = isHidden
                    ? hiddenPrExercises.filter((name) => name !== group.exerciseName)
                    : [...hiddenPrExercises, group.exerciseName];
                  setHiddenPrExercises(updated);
                  try {
                    localStorage.setItem("gymlo_hidden_prs", JSON.stringify(updated));
                  } catch {}
                };

                return (
                  <div
                    key={group.exerciseName}
                    className={`bg-[var(--background)] border rounded-xl p-3.5 space-y-2 transition-all ${
                      isHidden
                        ? "opacity-40 border-dashed border-[var(--border)]"
                        : "border-[var(--border)] hover:border-[var(--accent)]"
                    }`}
                  >
                    <div className="flex items-center justify-between gap-1">
                      <div className="flex items-center gap-1.5 min-w-0">
                        {isEditingPrs && (
                          <button
                            onClick={toggleVisibility}
                            className={`p-1 rounded-md transition-colors ${
                              isHidden
                                ? "text-[var(--muted-foreground)] hover:text-[var(--foreground)]"
                                : "text-[var(--accent)] bg-[var(--secondary)]"
                            }`}
                            title={isHidden ? "Click to show" : "Click to hide"}
                          >
                            {isHidden ? <EyeOff className="w-3.5 h-3.5" /> : <Eye className="w-3.5 h-3.5" />}
                          </button>
                        )}
                        <h4 className="text-xs font-bold text-[var(--foreground)] truncate max-w-[140px]">
                          {group.exerciseName}
                        </h4>
                      </div>
                      <span className="text-[10px] font-semibold text-[var(--foreground)] bg-[var(--secondary)] px-1.5 py-0.5 rounded border border-[var(--border)] shrink-0">
                        {group.primaryMuscle}
                      </span>
                    </div>

                    <div className="flex items-end justify-between pt-1 border-t border-[var(--border)]">
                      <div>
                        <span className="text-[10px] uppercase text-[var(--muted-foreground)] font-bold block">
                          PR (Highest Weight)
                        </span>
                        <div className="flex items-baseline gap-1">
                          <span className="text-base font-mono font-black text-[var(--accent)]">
                            {prWeight > 0 ? `${prWeight} ${unit}` : "—"}
                          </span>
                          {prReps > 0 && (
                            <span className="text-xs font-mono text-[var(--muted-foreground)]">
                              ({prReps} {prReps === 1 ? "rep" : "reps"})
                            </span>
                          )}
                        </div>
                      </div>

                      <div className="text-right">
                        <span className="text-[10px] uppercase text-[var(--muted-foreground)] font-bold block">
                          Est 1RM
                        </span>
                        <span className="text-sm font-mono font-bold text-[var(--foreground)]">
                          {est1RM > 0 ? `${est1RM} ${unit}` : "—"}
                        </span>
                      </div>
                    </div>
                  </div>
                );
              })}
          </div>
        </div>
      )}

      {/* Workout History Log with Calendar View (Default) */}
      <div className="space-y-3">
        <div className="flex items-center justify-between">
          <h3 className="font-bold text-base text-[var(--foreground)] flex items-center gap-2">
            <Calendar className="w-5 h-5 text-[var(--accent)]" /> Workout History Log
          </h3>

          <div className="flex items-center space-x-1 bg-[var(--secondary)] p-1 rounded-xl border border-[var(--border)] text-xs">
            <button
              onClick={() => setHistoryView("calendar")}
              className={`px-3 py-1 rounded-lg font-bold transition-colors ${
                historyView === "calendar"
                  ? "bg-[var(--accent)] text-[var(--accent-foreground)]"
                  : "text-[var(--muted-foreground)] hover:text-[var(--foreground)]"
              }`}
            >
              Calendar
            </button>
            <button
              onClick={() => setHistoryView("list")}
              className={`px-3 py-1 rounded-lg font-bold transition-colors ${
                historyView === "list"
                  ? "bg-[var(--accent)] text-[var(--accent-foreground)]"
                  : "text-[var(--muted-foreground)] hover:text-[var(--foreground)]"
              }`}
            >
              List
            </button>
          </div>
        </div>

        {loading ? (
          <div className="py-8 text-center text-[var(--muted-foreground)] text-sm">Loading history...</div>
        ) : workouts.length === 0 && cardioSessions.length === 0 ? (
          <div className="text-center py-12 bg-[var(--card)] border border-dashed border-[var(--border)] rounded-2xl p-8">
            <Award className="w-8 h-8 text-[var(--muted-foreground)] mx-auto mb-2" />
            <h4 className="text-sm font-bold text-[var(--foreground)]">No completed workouts yet</h4>
            <p className="text-xs text-[var(--muted-foreground)] mt-1">
              Start your first session from the Workout or Routines tab!
            </p>
          </div>
        ) : historyView === "calendar" ? (
          <WorkoutCalendar
            workouts={workouts}
            cardioSessions={cardioSessions}
            onDeleteWorkout={handleDeleteWorkout}
            onDeleteCardio={handleDeleteCardio}
            onUpdateWorkoutSets={handleUpdateWorkoutSets}
            unit={unit}
          />
        ) : (
          <div className="space-y-3">
            {workouts.map((w) => {
              const isExpanded = expandedWorkoutId === w.id;
              const isEditing = editingListWorkoutId === w.id;
              const setsToShow = isEditing ? editedListSets : w.sets || [];
              const completedDate = new Date(w.completedAt || w.startedAt).toLocaleDateString(
                undefined,
                {
                  weekday: "short",
                  month: "short",
                  day: "numeric",
                }
              );

              return (
                <div
                  key={w.id}
                  className="bg-[var(--card)] border border-[var(--border)] rounded-2xl overflow-hidden transition-colors"
                >
                  <div
                    onClick={() => toggleExpand(w.id)}
                    className="p-4 cursor-pointer hover:bg-[var(--secondary)] transition-colors flex items-center justify-between gap-2"
                  >
                    <div className="space-y-1 min-w-0">
                      <div className="flex items-center space-x-2">
                        <h4 className="text-sm font-bold text-[var(--foreground)] truncate">{w.name}</h4>
                        <span className="text-[10px] font-mono text-[var(--muted-foreground)] shrink-0">
                          {completedDate}
                        </span>
                      </div>

                      <div className="flex items-center gap-3 text-xs text-[var(--muted-foreground)]">
                        <span className="flex items-center gap-1">
                          <Clock className="w-3.5 h-3.5 text-[var(--muted-foreground)]" />
                          {formatTime(w.durationSeconds)}
                        </span>
                        <span>•</span>
                        <span className="text-[var(--accent)] font-mono font-bold">
                          {w.totalVolume} {unit}
                        </span>
                        <span>•</span>
                        <span>{w.completedSetsCount} sets</span>
                      </div>
                    </div>

                    <div className="flex items-center space-x-2 shrink-0">
                      {isExpanded && !isEditing && (
                        <button
                          onClick={(e) => {
                            e.stopPropagation();
                            setEditingListWorkoutId(w.id);
                            setEditedListSets((w.sets || []).map((s) => ({ ...s })));
                          }}
                          className="px-2.5 py-1.5 rounded-lg text-xs font-semibold text-[var(--muted-foreground)] hover:text-[var(--accent)] border border-[var(--border)] flex items-center space-x-1"
                          title="Edit sets"
                        >
                          <Pencil className="w-3 h-3" />
                          <span>Edit</span>
                        </button>
                      )}
                      <button
                        onClick={(e) => {
                          e.stopPropagation();
                          if (confirmDeleteListId !== w.id) {
                            setConfirmDeleteListId(w.id);
                            setTimeout(() => {
                              setConfirmDeleteListId((prev) => (prev === w.id ? null : prev));
                            }, 3000);
                            return;
                          }
                          setConfirmDeleteListId(null);
                          handleDeleteWorkout(w.id);
                        }}
                        className={`px-2.5 py-1.5 rounded-lg text-xs font-semibold transition-colors flex items-center space-x-1 border ${
                          confirmDeleteListId === w.id
                            ? "bg-red-500/15 text-red-400 border-red-500/30"
                            : "text-[var(--muted-foreground)] hover:text-red-500 hover:bg-red-500/10 border-transparent hover:border-red-500/20"
                        }`}
                        title="Discard this workout"
                      >
                        <Trash2 className="w-3.5 h-3.5" />
                        <span>{confirmDeleteListId === w.id ? "Confirm?" : "Discard"}</span>
                      </button>
                      {isExpanded ? (
                        <ChevronUp className="w-5 h-5 text-[var(--muted-foreground)]" />
                      ) : (
                        <ChevronDown className="w-5 h-5 text-[var(--muted-foreground)]" />
                      )}
                    </div>
                  </div>

                  {isExpanded && (
                    <div className="p-4 bg-[var(--background)] border-t border-[var(--border)] space-y-3 text-xs">
                      {w.notes && (
                        <p className="text-[var(--muted-foreground)] italic bg-[var(--card)] p-2.5 rounded-lg border border-[var(--border)]">
                          &ldquo;{w.notes}&rdquo;
                        </p>
                      )}

                      <div className="space-y-2">
                        {setsToShow.map((s) => (
                          <div
                            key={s.id}
                            className="flex items-center justify-between gap-2 py-1.5 px-3 bg-[var(--card)] rounded-lg border border-[var(--border)]"
                          >
                            <span className="font-semibold text-[var(--foreground)] truncate">
                              {s.exercise?.name} (Set {s.setNumber})
                            </span>
                            {isEditing ? (
                              <div className="flex items-center gap-1.5 shrink-0">
                                <input
                                  type="number"
                                  inputMode="decimal"
                                  min="0"
                                  step="0.5"
                                  value={s.weight}
                                  onChange={(e) => {
                                    const val = Math.max(0, parseFloat(e.target.value) || 0);
                                    setEditedListSets((prev) =>
                                      prev.map((es) => (es.id === s.id ? { ...es, weight: val } : es))
                                    );
                                  }}
                                  className="w-16 text-center font-mono bg-[var(--background)] border border-[var(--border)] rounded px-1.5 py-1 text-xs"
                                />
                                <span className="text-[var(--muted-foreground)]">{unit} ×</span>
                                <input
                                  type="number"
                                  inputMode="numeric"
                                  min="0"
                                  step="1"
                                  value={s.reps}
                                  onChange={(e) => {
                                    const val = Math.max(0, parseInt(e.target.value, 10) || 0);
                                    setEditedListSets((prev) =>
                                      prev.map((es) => (es.id === s.id ? { ...es, reps: val } : es))
                                    );
                                  }}
                                  className="w-12 text-center font-mono bg-[var(--background)] border border-[var(--border)] rounded px-1.5 py-1 text-xs"
                                />
                              </div>
                            ) : (
                              <div className="font-mono text-[var(--muted-foreground)] shrink-0">
                                <span className="text-[var(--accent)] font-bold">{s.weight} {unit}</span> ×{" "}
                                <span className="text-[var(--foreground)]">{s.reps} reps</span>
                                {s.rpe && <span className="text-[var(--muted-foreground)] ml-1">@RPE{s.rpe}</span>}
                              </div>
                            )}
                          </div>
                        ))}
                      </div>

                      {isEditing && (
                        <div className="flex items-center justify-end gap-2 pt-1">
                          <button
                            type="button"
                            onClick={() => setEditingListWorkoutId(null)}
                            className="px-3 py-1.5 rounded-lg text-xs font-bold text-[var(--muted-foreground)] hover:bg-[var(--secondary)] flex items-center gap-1"
                          >
                            <X className="w-3.5 h-3.5" /> Cancel
                          </button>
                          <button
                            type="button"
                            disabled={savingListEdit}
                            onClick={async () => {
                              setSavingListEdit(true);
                              try {
                                await handleUpdateWorkoutSets(w.id, editedListSets);
                                setEditingListWorkoutId(null);
                              } finally {
                                setSavingListEdit(false);
                              }
                            }}
                            className="px-3 py-1.5 rounded-lg text-xs font-bold bg-[var(--accent)] text-[var(--accent-foreground)] flex items-center gap-1 disabled:opacity-50"
                          >
                            <Check className="w-3.5 h-3.5" /> {savingListEdit ? "Saving..." : "Save Changes"}
                          </button>
                        </div>
                      )}
                    </div>
                  )}
                </div>
              );
            })}
          </div>
        )}
      </div>
    </div>
  );
}
