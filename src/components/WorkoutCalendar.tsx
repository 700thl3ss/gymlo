"use client";

import React, { useState } from "react";
import { ChevronLeft, ChevronRight, ChevronDown, ChevronUp, Clock, Flame, Trash2, Pencil, Check, X } from "lucide-react";
import { formatTime } from "@/lib/utils";
import { CardioSessionItem, WorkoutSessionItem, WorkoutSetItem } from "@/lib/types";

interface WorkoutCalendarProps {
  workouts: WorkoutSessionItem[];
  cardioSessions?: CardioSessionItem[];
  onDeleteWorkout?: (id: string) => Promise<void> | void;
  onDeleteCardio?: (id: string) => Promise<void> | void;
  onUpdateWorkoutSets?: (workoutId: string, sets: WorkoutSetItem[]) => Promise<void>;
  unit?: "lbs" | "kg";
}

function toLocalDateStr(d: Date): string {
  return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, "0")}-${String(d.getDate()).padStart(2, "0")}`;
}

export function WorkoutCalendar({
  workouts,
  cardioSessions = [],
  onDeleteWorkout,
  onDeleteCardio,
  onUpdateWorkoutSets,
  unit = "lbs",
}: WorkoutCalendarProps) {
  const [currentDate, setCurrentDate] = useState(() => new Date());
  const [selectedDateStr, setSelectedDateStr] = useState<string>(() => toLocalDateStr(new Date()));
  // Sets breakdown minimized by default
  const [expandedWorkoutIds, setExpandedWorkoutIds] = useState<Set<string>>(new Set());
  const [editingWorkoutId, setEditingWorkoutId] = useState<string | null>(null);
  const [editedSets, setEditedSets] = useState<WorkoutSetItem[]>([]);
  const [savingEdit, setSavingEdit] = useState(false);

  const [confirmDeleteWorkoutId, setConfirmDeleteWorkoutId] = useState<string | null>(null);
  const [confirmDeleteCardioId, setConfirmDeleteCardioId] = useState<string | null>(null);

  const toggleWorkoutExpand = (id: string) => {
    setExpandedWorkoutIds((prev) => {
      const next = new Set(prev);
      if (next.has(id)) next.delete(id);
      else next.add(id);
      return next;
    });
  };

  const startEditingWorkout = (w: WorkoutSessionItem) => {
    setEditingWorkoutId(w.id);
    setEditedSets((w.sets || []).map((s) => ({ ...s })));
    setExpandedWorkoutIds((prev) => new Set(prev).add(w.id));
  };

  const handleSaveEditedSets = async (workoutId: string) => {
    if (!onUpdateWorkoutSets) return;
    setSavingEdit(true);
    try {
      await onUpdateWorkoutSets(workoutId, editedSets);
      setEditingWorkoutId(null);
    } finally {
      setSavingEdit(false);
    }
  };

  const workoutsByDate: Record<string, WorkoutSessionItem[]> = {};
  for (const w of workouts) {
    const d = new Date(w.completedAt || w.startedAt);
    const dateKey = toLocalDateStr(d);
    if (!workoutsByDate[dateKey]) {
      workoutsByDate[dateKey] = [];
    }
    workoutsByDate[dateKey].push(w);
  }

  const cardioByDate: Record<string, CardioSessionItem[]> = {};
  for (const c of cardioSessions) {
    const d = new Date(c.completedAt || c.startedAt);
    const dateKey = toLocalDateStr(d);
    if (!cardioByDate[dateKey]) {
      cardioByDate[dateKey] = [];
    }
    cardioByDate[dateKey].push(c);
  }

  const year = currentDate.getFullYear();
  const month = currentDate.getMonth();

  const monthNames = [
    "January", "February", "March", "April", "May", "June",
    "July", "August", "September", "October", "November", "December",
  ];

  const prevMonth = () => setCurrentDate(new Date(year, month - 1, 1));
  const nextMonth = () => setCurrentDate(new Date(year, month + 1, 1));

  const goToToday = () => {
    const now = new Date();
    setCurrentDate(new Date(now.getFullYear(), now.getMonth(), 1));
    setSelectedDateStr(toLocalDateStr(now));
  };

  const firstDayOfWeek = new Date(year, month, 1).getDay();
  const daysInMonth = new Date(year, month + 1, 0).getDate();

  const days: Array<{ dayNum: number; dateStr: string; isCurrentMonth: boolean }> = [];

  const prevMonthDays = new Date(year, month, 0).getDate();
  for (let i = firstDayOfWeek - 1; i >= 0; i--) {
    const dayNum = prevMonthDays - i;
    const prevDate = new Date(year, month - 1, dayNum);
    days.push({ dayNum, dateStr: toLocalDateStr(prevDate), isCurrentMonth: false });
  }

  for (let d = 1; d <= daysInMonth; d++) {
    const dateStr = `${year}-${String(month + 1).padStart(2, "0")}-${String(d).padStart(2, "0")}`;
    days.push({ dayNum: d, dateStr, isCurrentMonth: true });
  }

  const remainingCells = (7 - (days.length % 7)) % 7;
  for (let i = 1; i <= remainingCells; i++) {
    const nextDate = new Date(year, month + 1, i);
    days.push({ dayNum: i, dateStr: toLocalDateStr(nextDate), isCurrentMonth: false });
  }

  const selectedWorkouts = workoutsByDate[selectedDateStr] || [];
  const selectedCardio = cardioByDate[selectedDateStr] || [];
  const todayStr = toLocalDateStr(new Date());

  const CARDIO_ICONS: Record<string, string> = {
    walk: "🚶",
    run: "⚡",
    jog: "🏃",
    cycle: "🚴",
    swim: "🏊",
  };

  return (
    <div className="space-y-4">
      {/* Calendar Controls */}
      <div className="bg-[var(--card)] border border-[var(--border)] rounded-2xl p-4 sm:p-5 shadow-sm">
        <div className="flex items-center justify-between pb-3 mb-3 border-b border-[var(--border)]">
          <div className="flex items-center space-x-3">
            <h4 className="font-bold text-base text-[var(--foreground)]">
              {monthNames[month]} {year}
            </h4>
            <button
              onClick={goToToday}
              className="px-2.5 py-1 text-[11px] font-bold rounded-md bg-[var(--secondary)] text-[var(--foreground)] hover:border-[var(--accent)] border border-[var(--border)] transition-colors"
            >
              Today
            </button>
          </div>

          <div className="flex items-center space-x-1">
            <button
              onClick={prevMonth}
              className="p-1.5 rounded-lg text-[var(--muted-foreground)] hover:text-[var(--foreground)] hover:bg-[var(--secondary)] transition-colors"
              title="Previous Month"
            >
              <ChevronLeft className="w-5 h-5" />
            </button>
            <button
              onClick={nextMonth}
              className="p-1.5 rounded-lg text-[var(--muted-foreground)] hover:text-[var(--foreground)] hover:bg-[var(--secondary)] transition-colors"
              title="Next Month"
            >
              <ChevronRight className="w-5 h-5" />
            </button>
          </div>
        </div>

        {/* Days of Week Header */}
        <div className="grid grid-cols-7 gap-1 text-center text-[11px] font-bold text-[var(--muted-foreground)] mb-2 uppercase tracking-wider">
          <div>Sun</div>
          <div>Mon</div>
          <div>Tue</div>
          <div>Wed</div>
          <div>Thu</div>
          <div>Fri</div>
          <div>Sat</div>
        </div>

        {/* Calendar Grid */}
        <div className="grid grid-cols-7 gap-1.5">
          {days.map((item, idx) => {
            const dayWorkouts = workoutsByDate[item.dateStr] || [];
            const dayCardio = cardioByDate[item.dateStr] || [];
            const hasWorkout = dayWorkouts.length > 0;
            const hasCardio = dayCardio.length > 0;
            const hasActivity = hasWorkout || hasCardio;
            const isSelected = selectedDateStr === item.dateStr;
            const isToday = todayStr === item.dateStr;

            return (
              <div
                key={`${item.dateStr}-${idx}`}
                onClick={() => setSelectedDateStr(item.dateStr)}
                className={`min-h-[64px] sm:min-h-[76px] p-1.5 rounded-xl border flex flex-col justify-between cursor-pointer transition-colors ${
                  isSelected
                    ? "bg-[var(--secondary)] border-[var(--accent)]"
                    : hasActivity
                    ? "bg-[var(--card)] border-[var(--border)] hover:border-[var(--accent)]"
                    : item.isCurrentMonth
                    ? "bg-[var(--background)]/60 border-[var(--border)] hover:bg-[var(--secondary)]/40"
                    : "opacity-40 bg-[var(--background)]/30 border-transparent"
                }`}
              >
                <div className="flex items-center justify-between">
                  <span
                    className={`text-xs font-mono font-bold ${
                      isToday
                        ? "w-5 h-5 rounded-full bg-[var(--accent)] text-[var(--accent-foreground)] flex items-center justify-center text-[10px]"
                        : isSelected
                        ? "text-[var(--accent)]"
                        : item.isCurrentMonth
                        ? "text-[var(--foreground)]"
                        : "text-[var(--muted-foreground)]"
                    }`}
                  >
                    {item.dayNum}
                  </span>
                  <div className="flex items-center space-x-1">
                    {hasWorkout && (
                      <span className="w-2 h-2 rounded-full bg-[var(--accent)]" title="Workout logged" />
                    )}
                    {hasCardio && (
                      <span className="w-2 h-2 rounded-full bg-amber-500" title="Cardio logged" />
                    )}
                  </div>
                </div>

                {hasActivity && (
                  <div className="mt-1 space-y-0.5 overflow-hidden">
                    {dayWorkouts.slice(0, 1).map((w) => (
                      <div
                        key={w.id}
                        className="text-[10px] font-semibold text-[var(--foreground)] truncate bg-[var(--background)] px-1 py-0.5 rounded border border-[var(--border)]"
                      >
                        {w.name}
                      </div>
                    ))}
                    {dayCardio.slice(0, 1).map((c) => (
                      <div
                        key={c.id}
                        className="text-[10px] font-semibold text-[var(--foreground)] truncate bg-[var(--background)] px-1 py-0.5 rounded border border-amber-500/30 flex items-center gap-1"
                      >
                        <span>{CARDIO_ICONS[c.activityType] || "⚡"}</span>
                        <span className="capitalize">{c.activityType}</span>
                      </div>
                    ))}
                    {dayWorkouts.length + dayCardio.length > 2 && (
                      <div className="text-[9px] text-[var(--accent)] font-bold">
                        +{dayWorkouts.length + dayCardio.length - 2} more
                      </div>
                    )}
                  </div>
                )}
              </div>
            );
          })}
        </div>
      </div>

      {/* Selected Day Workout Details */}
      <div className="bg-[var(--card)] border border-[var(--border)] rounded-2xl p-5">
        <div className="flex items-center justify-between pb-3 border-b border-[var(--border)] mb-4">
          <div>
            <h4 className="font-bold text-sm text-[var(--foreground)]">
              Workouts on {selectedDateStr}
            </h4>
            <span className="text-xs text-[var(--muted-foreground)]">
              {selectedWorkouts.length === 0
                ? "No workout logged on this date."
                : `${selectedWorkouts.length} session(s) completed`}
            </span>
          </div>
          {selectedWorkouts.length > 0 && (
            <span className="px-2.5 py-1 rounded-md text-xs font-bold bg-[var(--secondary)] text-[var(--accent)] border border-[var(--border)]">
              {selectedWorkouts.reduce((sum, w) => sum + (w.totalVolume || 0), 0)} {unit} Total Vol
            </span>
          )}
        </div>

        {selectedWorkouts.length === 0 && selectedCardio.length === 0 ? (
          <div className="text-center py-6 text-xs text-[var(--muted-foreground)] italic">
            Select any day with an accent dot on the calendar to view its workout and cardio breakdown.
          </div>
        ) : (
          <div className="space-y-4">
            {selectedWorkouts.map((w) => {
              const isExpanded = expandedWorkoutIds.has(w.id);
              const isEditing = editingWorkoutId === w.id;
              const setsToShow = isEditing ? editedSets : w.sets || [];

              return (
                <div
                  key={w.id}
                  className="bg-[var(--background)] border border-[var(--border)] rounded-xl p-4 space-y-3"
                >
                  <div className="flex flex-wrap items-center justify-between gap-2">
                    <div>
                      <h5 className="font-bold text-sm text-[var(--foreground)]">{w.name}</h5>
                      <div className="flex items-center gap-2 text-xs text-[var(--muted-foreground)] mt-0.5">
                        <span className="flex items-center gap-1">
                          <Clock className="w-3.5 h-3.5" />
                          {formatTime(w.durationSeconds)}
                        </span>
                        <span>•</span>
                        <span className="font-mono font-bold text-[var(--accent)]">
                          {w.totalVolume} {unit}
                        </span>
                        <span>•</span>
                        <span>{w.completedSetsCount} sets</span>
                      </div>
                    </div>

                    <div className="flex items-center space-x-2">
                      <button
                        onClick={() => toggleWorkoutExpand(w.id)}
                        className="px-2.5 py-1.5 rounded-lg text-xs font-semibold text-[var(--muted-foreground)] hover:text-[var(--foreground)] hover:bg-[var(--secondary)] transition-colors flex items-center space-x-1 border border-[var(--border)]"
                      >
                        <span>{isExpanded ? "Hide Sets" : `View Sets (${w.sets?.length || 0})`}</span>
                        {isExpanded ? (
                          <ChevronUp className="w-3.5 h-3.5" />
                        ) : (
                          <ChevronDown className="w-3.5 h-3.5" />
                        )}
                      </button>

                      {onUpdateWorkoutSets && isExpanded && !isEditing && (
                        <button
                          onClick={() => startEditingWorkout(w)}
                          className="px-2.5 py-1.5 rounded-lg text-xs font-semibold text-[var(--muted-foreground)] hover:text-[var(--accent)] hover:bg-[var(--secondary)] transition-colors flex items-center space-x-1 border border-[var(--border)]"
                          title="Edit logged sets"
                        >
                          <Pencil className="w-3 h-3" />
                          <span>Edit</span>
                        </button>
                      )}

                      {onDeleteWorkout && (
                        <button
                          onClick={(e) => {
                            e.stopPropagation();
                            if (confirmDeleteWorkoutId !== w.id) {
                              setConfirmDeleteWorkoutId(w.id);
                              setTimeout(() => {
                                setConfirmDeleteWorkoutId((prev) => (prev === w.id ? null : prev));
                              }, 3000);
                              return;
                            }
                            setConfirmDeleteWorkoutId(null);
                            onDeleteWorkout(w.id);
                          }}
                          className={`px-2.5 py-1.5 rounded-lg text-xs font-semibold transition-colors flex items-center space-x-1 border ${
                            confirmDeleteWorkoutId === w.id
                              ? "bg-red-500/15 text-red-400 border-red-500/30"
                              : "text-[var(--muted-foreground)] hover:text-red-500 hover:bg-red-500/10 border-transparent hover:border-red-500/20"
                          }`}
                          title="Discard this workout"
                        >
                          <Trash2 className="w-3.5 h-3.5" />
                          <span>{confirmDeleteWorkoutId === w.id ? "Confirm?" : "Discard"}</span>
                        </button>
                      )}
                    </div>
                  </div>

                  {w.notes && (
                    <p className="text-xs text-[var(--muted-foreground)] italic bg-[var(--card)] p-2.5 rounded-lg border border-[var(--border)]">
                      &ldquo;{w.notes}&rdquo;
                    </p>
                  )}

                  {isExpanded && (
                    <div className="space-y-1.5 pt-2 border-t border-[var(--border)]">
                      {setsToShow.map((s) => (
                        <div
                          key={s.id}
                          className="flex items-center justify-between gap-2 py-1.5 px-2.5 bg-[var(--card)] rounded-lg text-xs border border-[var(--border)]"
                        >
                          <div className="flex items-center space-x-2 min-w-0">
                            <span className="font-semibold text-[var(--foreground)] truncate">
                              {s.exercise?.name}
                            </span>
                            <span className="text-[10px] text-[var(--muted-foreground)] shrink-0">
                              Set {s.setNumber}
                            </span>
                          </div>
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
                                  setEditedSets((prev) =>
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
                                  setEditedSets((prev) =>
                                    prev.map((es) => (es.id === s.id ? { ...es, reps: val } : es))
                                  );
                                }}
                                className="w-12 text-center font-mono bg-[var(--background)] border border-[var(--border)] rounded px-1.5 py-1 text-xs"
                              />
                            </div>
                          ) : (
                            <div className="font-mono text-[var(--foreground)] shrink-0">
                              <span className="text-[var(--accent)] font-bold">{s.weight} {unit}</span> × {s.reps} reps
                              {s.rpe && <span className="text-[var(--muted-foreground)] ml-1">@RPE{s.rpe}</span>}
                            </div>
                          )}
                        </div>
                      ))}

                      {isEditing && (
                        <div className="flex items-center justify-end gap-2 pt-2">
                          <button
                            type="button"
                            onClick={() => setEditingWorkoutId(null)}
                            className="px-3 py-1.5 rounded-lg text-xs font-bold text-[var(--muted-foreground)] hover:bg-[var(--secondary)] flex items-center gap-1"
                          >
                            <X className="w-3.5 h-3.5" /> Cancel
                          </button>
                          <button
                            type="button"
                            disabled={savingEdit}
                            onClick={() => handleSaveEditedSets(w.id)}
                            className="px-3 py-1.5 rounded-lg text-xs font-bold bg-[var(--accent)] text-[var(--accent-foreground)] flex items-center gap-1 disabled:opacity-50"
                          >
                            <Check className="w-3.5 h-3.5" /> {savingEdit ? "Saving..." : "Save Changes"}
                          </button>
                        </div>
                      )}
                    </div>
                  )}
                </div>
              );
            })}

            {selectedCardio.length > 0 && (
              <div className="space-y-2 pt-2">
                <span className="text-[11px] font-bold uppercase tracking-wider text-[var(--muted-foreground)] flex items-center gap-1.5">
                  <Flame className="w-3.5 h-3.5 text-amber-500" />
                  <span>Cardio Sessions ({selectedCardio.length})</span>
                </span>
                {selectedCardio.map((c) => (
                  <div
                    key={c.id}
                    className="bg-[var(--background)] border border-[var(--border)] rounded-xl p-3.5 flex items-center justify-between gap-3 text-xs"
                  >
                    <div className="flex items-center space-x-3">
                      <span className="text-xl shrink-0">
                        {CARDIO_ICONS[c.activityType] || "⚡"}
                      </span>
                      <div>
                        <div className="font-bold text-[var(--foreground)] capitalize flex items-center gap-2">
                          <span>{c.activityType}</span>
                          <span className="text-[10px] px-1.5 py-0.5 rounded bg-[var(--secondary)] text-[var(--accent)] border border-[var(--border)] uppercase font-semibold">
                            {c.intensity}
                          </span>
                        </div>
                        <div className="text-[11px] text-[var(--muted-foreground)] font-mono mt-0.5 flex items-center gap-2">
                          {c.distance > 0 && (
                            <span>
                              {c.distance} {c.distanceUnit}
                            </span>
                          )}
                          {c.distance > 0 && c.durationMinutes > 0 && <span>•</span>}
                          {c.durationMinutes > 0 && (
                            <span>
                              {c.durationMinutes} min
                              {c.durationSeconds > 0 && ` (${formatTime(c.durationSeconds)})`}
                            </span>
                          )}
                        </div>
                        {c.notes && (
                          <p className="text-[11px] text-[var(--muted-foreground)] italic mt-0.5">
                            &ldquo;{c.notes}&rdquo;
                          </p>
                        )}
                      </div>
                    </div>

                    {onDeleteCardio && (
                      <button
                        onClick={() => {
                          if (confirmDeleteCardioId !== c.id) {
                            setConfirmDeleteCardioId(c.id);
                            setTimeout(() => {
                              setConfirmDeleteCardioId((prev) => (prev === c.id ? null : prev));
                            }, 3000);
                            return;
                          }
                          setConfirmDeleteCardioId(null);
                          onDeleteCardio(c.id);
                        }}
                        className={`px-2.5 py-1.5 rounded-lg text-xs font-semibold transition-colors flex items-center space-x-1 border ${
                          confirmDeleteCardioId === c.id
                            ? "bg-red-500/15 text-red-400 border-red-500/30"
                            : "text-[var(--muted-foreground)] hover:text-red-500 hover:bg-red-500/10 border-transparent hover:border-red-500/20"
                        }`}
                        title="Delete cardio session"
                      >
                        <Trash2 className="w-3.5 h-3.5" />
                        <span>{confirmDeleteCardioId === c.id ? "Confirm?" : "Discard"}</span>
                      </button>
                    )}
                  </div>
                ))}
              </div>
            )}
          </div>
        )}
      </div>
    </div>
  );
}
