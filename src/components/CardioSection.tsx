"use client";

import React, { useState, useEffect, useRef, useCallback } from "react";
import {
  Flame,
  Play,
  Pause,
  RotateCcw,
  Check,
  Trash2,
  Plus,
  ChevronDown,
  ChevronUp,
} from "lucide-react";
import { formatTime } from "@/lib/utils";
import { UserProfile } from "./AuthModal";
import { CardioSessionItem } from "@/lib/types";

export type CardioActivityType = "walk" | "run" | "jog" | "cycle" | "swim";
export type CardioIntensity = "Low" | "Moderate" | "High" | "HIIT";

interface CardioSectionProps {
  workoutSessionId?: string;
  onSessionLogged?: () => void;
  currentUser?: UserProfile | null;
  onOpenAuthModal?: () => void;
  refreshKey?: number;
}

interface StoredCardioState {
  id: string | null;
  userId: string | null;
  activityType: CardioActivityType;
  startedAtMs: number | null;
  accumulatedMs: number;
  isRunning: boolean;
  distance: string;
  distanceUnit: "miles" | "km";
  intensity: CardioIntensity;
  notes: string;
}

const STORAGE_KEY = "gymlo_active_cardio";

const ACTIVITIES: { type: CardioActivityType; label: string; icon: string }[] = [
  { type: "walk", label: "Walk", icon: "🚶" },
  { type: "jog", label: "Jog", icon: "🏃" },
  { type: "run", label: "Run", icon: "⚡" },
  { type: "cycle", label: "Cycle", icon: "🚴" },
  { type: "swim", label: "Swim", icon: "🏊" },
];

const INTENSITIES: CardioIntensity[] = ["Low", "Moderate", "High", "HIIT"];

export function CardioSection({
  workoutSessionId,
  onSessionLogged,
  currentUser,
  onOpenAuthModal,
  refreshKey = 0,
}: CardioSectionProps) {
  const [selectedActivity, setSelectedActivity] = useState<CardioActivityType>("run");
  const [distance, setDistance] = useState<string>("");
  const [distanceUnit, setDistanceUnit] = useState<"miles" | "km">("miles");
  const [intensity, setIntensity] = useState<CardioIntensity>("Moderate");
  const [notes, setNotes] = useState<string>("");

  // Wall-clock Live Timer state
  const [isTimerRunning, setIsTimerRunning] = useState<boolean>(false);
  const [elapsedSeconds, setElapsedSeconds] = useState<number>(0);
  const [activeSessionId, setActiveSessionId] = useState<string | null>(null);
  const startedAtMsRef = useRef<number | null>(null);
  const accumulatedMsRef = useRef<number>(0);

  // Manual Time input (in minutes) if not using live timer
  const [manualMinutes, setManualMinutes] = useState<string>("");

  // History & inline UI feedback
  const [sessions, setSessions] = useState<CardioSessionItem[]>([]);
  const [isLoading, setIsLoading] = useState<boolean>(false);
  const [showHistory, setShowHistory] = useState<boolean>(false);
  const [errorMsg, setErrorMsg] = useState<string | null>(null);
  const [confirmDeleteId, setConfirmDeleteId] = useState<string | null>(null);

  const userId = currentUser?.id || null;

  const persistLocalTimer = useCallback(
    (overrides?: Partial<StoredCardioState>) => {
      if (typeof window === "undefined") return;
      try {
        const state: StoredCardioState = {
          id: overrides?.id !== undefined ? overrides.id : activeSessionId,
          userId,
          activityType: overrides?.activityType ?? selectedActivity,
          startedAtMs:
            overrides?.startedAtMs !== undefined
              ? overrides.startedAtMs
              : startedAtMsRef.current,
          accumulatedMs:
            overrides?.accumulatedMs !== undefined
              ? overrides.accumulatedMs
              : accumulatedMsRef.current,
          isRunning:
            overrides?.isRunning !== undefined ? overrides.isRunning : isTimerRunning,
          distance: overrides?.distance !== undefined ? overrides.distance : distance,
          distanceUnit: overrides?.distanceUnit ?? distanceUnit,
          intensity: overrides?.intensity ?? intensity,
          notes: overrides?.notes !== undefined ? overrides.notes : notes,
        };
        if (!state.isRunning && state.accumulatedMs === 0 && !state.id) {
          localStorage.removeItem(STORAGE_KEY);
        } else {
          localStorage.setItem(STORAGE_KEY, JSON.stringify(state));
        }
      } catch {}
    },
    [
      activeSessionId,
      userId,
      distance,
      distanceUnit,
      intensity,
      isTimerRunning,
      notes,
      selectedActivity,
    ]
  );

  const computeElapsedSeconds = useCallback(() => {
    const runningMs =
      isTimerRunning && startedAtMsRef.current
        ? Math.max(0, Date.now() - startedAtMsRef.current)
        : 0;
    return Math.floor((accumulatedMsRef.current + runningMs) / 1000);
  }, [isTimerRunning]);

  const fetchSessions = useCallback(async () => {
    if (!userId) {
      setSessions([]);
      return;
    }
    try {
      const res = await fetch("/api/cardio");
      const data = await res.json();
      if (data.success) {
        setSessions(data.cardioSessions || []);
      }
    } catch (err) {
      console.error("Failed to load cardio sessions:", err);
    }
  }, [userId]);

  // Hydrate history & any in-progress stopwatch asynchronously
  useEffect(() => {
    let active = true;

    const hydrate = async () => {
      if (!userId) {
        startedAtMsRef.current = null;
        accumulatedMsRef.current = 0;
        if (!active) return;
        setSessions([]);
        setIsTimerRunning(false);
        setElapsedSeconds(0);
        setActiveSessionId(null);
        return;
      }

      try {
        const res = await fetch("/api/cardio");
        const data = await res.json();
        if (active && data.success) {
          setSessions(data.cardioSessions || []);
        }
      } catch (err) {
        console.error("Failed to load cardio sessions:", err);
      }

      let restoredFromLocal = false;
      if (typeof window !== "undefined") {
        try {
          const raw = localStorage.getItem(STORAGE_KEY);
          if (raw) {
            const parsed: StoredCardioState = JSON.parse(raw);
            if ((!parsed.userId || parsed.userId === userId) && active) {
              restoredFromLocal = true;
              setActiveSessionId(parsed.id || null);
              setSelectedActivity(parsed.activityType || "run");
              setDistance(parsed.distance || "");
              setDistanceUnit(parsed.distanceUnit === "km" ? "km" : "miles");
              setIntensity(parsed.intensity || "Moderate");
              setNotes(parsed.notes || "");
              startedAtMsRef.current = parsed.startedAtMs || null;
              accumulatedMsRef.current = parsed.accumulatedMs || 0;
              setIsTimerRunning(Boolean(parsed.isRunning));
              const runningMs =
                parsed.isRunning && parsed.startedAtMs
                  ? Math.max(0, Date.now() - parsed.startedAtMs)
                  : 0;
              setElapsedSeconds(Math.floor(((parsed.accumulatedMs || 0) + runningMs) / 1000));
            }
          }
        } catch {}
      }

      if (!restoredFromLocal && active) {
        try {
          const activeRes = await fetch("/api/cardio?active=true");
          const activeData = await activeRes.json();
          if (active && activeData.success && activeData.cardio) {
            const c = activeData.cardio;
            const startedMs = new Date(c.startedAt).getTime();
            setActiveSessionId(c.id);
            setSelectedActivity((c.activityType as CardioActivityType) || "run");
            if (c.distance > 0) setDistance(String(c.distance));
            setDistanceUnit(c.distanceUnit === "km" ? "km" : "miles");
            setIntensity((c.intensity as CardioIntensity) || "Moderate");
            setNotes(c.notes || "");
            startedAtMsRef.current = startedMs;
            accumulatedMsRef.current = 0;
            setIsTimerRunning(true);
            setElapsedSeconds(Math.max(0, Math.floor((Date.now() - startedMs) / 1000)));
          }
        } catch {}
      }
    };

    hydrate();
    return () => {
      active = false;
    };
  }, [userId, refreshKey]);

  // Wall-clock stopwatch interval + wake-up recalculation
  useEffect(() => {
    if (!isTimerRunning) return;

    const syncElapsed = () => {
      setElapsedSeconds(computeElapsedSeconds());
    };
    syncElapsed();
    const interval = setInterval(syncElapsed, 250);

    document.addEventListener("visibilitychange", syncElapsed);
    window.addEventListener("focus", syncElapsed);
    window.addEventListener("pageshow", syncElapsed);

    return () => {
      clearInterval(interval);
      document.removeEventListener("visibilitychange", syncElapsed);
      window.removeEventListener("focus", syncElapsed);
      window.removeEventListener("pageshow", syncElapsed);
    };
  }, [isTimerRunning, computeElapsedSeconds]);

  const handleStartTimer = async () => {
    if (!currentUser) {
      onOpenAuthModal?.();
      return;
    }
    setErrorMsg(null);

    if (isTimerRunning) {
      // Pause: freeze accumulated wall-clock time
      const extra = startedAtMsRef.current ? Math.max(0, Date.now() - startedAtMsRef.current) : 0;
      accumulatedMsRef.current += extra;
      startedAtMsRef.current = null;
      setIsTimerRunning(false);
      setElapsedSeconds(Math.floor(accumulatedMsRef.current / 1000));
      persistLocalTimer({
        isRunning: false,
        startedAtMs: null,
        accumulatedMs: accumulatedMsRef.current,
      });
      return;
    }

    const nowMs = Date.now();
    startedAtMsRef.current = nowMs;
    setIsTimerRunning(true);

    let createdId = activeSessionId;
    if (!createdId) {
      try {
        const res = await fetch("/api/cardio", {
          method: "POST",
          headers: { "Content-Type": "application/json" },
          body: JSON.stringify({
            activityType: selectedActivity,
            distance: parseFloat(distance) || 0,
            distanceUnit,
            intensity,
            notes,
            workoutSessionId: workoutSessionId || null,
            isLive: true,
          }),
        });
        const data = await res.json();
        if (data.success && data.cardio) {
          createdId = data.cardio.id;
          setActiveSessionId(createdId);
        }
      } catch (err) {
        console.error("Failed to start live cardio:", err);
      }
    }

    persistLocalTimer({
      id: createdId,
      isRunning: true,
      startedAtMs: nowMs,
      accumulatedMs: accumulatedMsRef.current,
    });
  };

  const handleResetTimer = async () => {
    if (activeSessionId) {
      try {
        await fetch(`/api/cardio/${activeSessionId}`, { method: "DELETE" });
      } catch (err) {
        console.error("Failed to discard cardio:", err);
      }
    }
    startedAtMsRef.current = null;
    accumulatedMsRef.current = 0;
    setIsTimerRunning(false);
    setElapsedSeconds(0);
    setActiveSessionId(null);
    if (typeof window !== "undefined") {
      try {
        localStorage.removeItem(STORAGE_KEY);
      } catch {}
    }
  };

  const handleFinishTimer = async () => {
    if (!currentUser) {
      onOpenAuthModal?.();
      return;
    }
    setIsLoading(true);
    setErrorMsg(null);
    try {
      const totalSeconds = computeElapsedSeconds();
      const totalMinutes = Math.round(totalSeconds / 60);

      if (activeSessionId) {
        await fetch(`/api/cardio/${activeSessionId}`, {
          method: "PATCH",
          headers: { "Content-Type": "application/json" },
          body: JSON.stringify({
            activityType: selectedActivity,
            durationSeconds: totalSeconds,
            durationMinutes: totalMinutes,
            distance: parseFloat(distance) || 0,
            distanceUnit,
            intensity,
            notes,
            finish: true,
          }),
        });
      } else {
        await fetch("/api/cardio", {
          method: "POST",
          headers: { "Content-Type": "application/json" },
          body: JSON.stringify({
            activityType: selectedActivity,
            durationSeconds: totalSeconds,
            durationMinutes: totalMinutes,
            distance: parseFloat(distance) || 0,
            distanceUnit,
            intensity,
            notes,
            workoutSessionId: workoutSessionId || null,
            isLive: false,
          }),
        });
      }

      startedAtMsRef.current = null;
      accumulatedMsRef.current = 0;
      setIsTimerRunning(false);
      setElapsedSeconds(0);
      setActiveSessionId(null);
      setDistance("");
      setNotes("");
      if (typeof window !== "undefined") {
        try {
          localStorage.removeItem(STORAGE_KEY);
        } catch {}
      }
      fetchSessions();
      onSessionLogged?.();
    } catch (err) {
      console.error("Failed to save cardio session:", err);
      setErrorMsg("Failed to save cardio session.");
    } finally {
      setIsLoading(false);
    }
  };

  const handleLogManual = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!currentUser) {
      onOpenAuthModal?.();
      return;
    }

    const mins = Math.max(0, parseInt(manualMinutes, 10) || 0);
    const dist = Math.max(0, parseFloat(distance) || 0);
    if (mins <= 0 && dist <= 0) {
      setErrorMsg("Enter either a duration or distance to log cardio.");
      return;
    }

    setErrorMsg(null);
    setIsLoading(true);
    try {
      const res = await fetch("/api/cardio", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          activityType: selectedActivity,
          durationMinutes: mins,
          durationSeconds: mins * 60,
          distance: dist,
          distanceUnit,
          intensity,
          notes,
          workoutSessionId: workoutSessionId || null,
          isLive: false,
        }),
      });
      const data = await res.json();
      if (!data.success) {
        setErrorMsg(data.error || "Failed to log cardio.");
        return;
      }

      setManualMinutes("");
      setDistance("");
      setNotes("");
      fetchSessions();
      onSessionLogged?.();
    } catch (err) {
      console.error("Failed to log cardio:", err);
      setErrorMsg("Failed to log cardio.");
    } finally {
      setIsLoading(false);
    }
  };

  const handleDeleteCardio = async (id: string) => {
    if (confirmDeleteId !== id) {
      setConfirmDeleteId(id);
      setTimeout(() => {
        setConfirmDeleteId((prev) => (prev === id ? null : prev));
      }, 3000);
      return;
    }
    setConfirmDeleteId(null);
    try {
      await fetch(`/api/cardio/${id}`, { method: "DELETE" });
      setSessions((prev) => prev.filter((s) => s.id !== id));
      onSessionLogged?.();
    } catch (err) {
      console.error("Failed to delete cardio:", err);
    }
  };

  return (
    <div className="bg-[var(--card)] border border-[var(--border)] rounded-2xl p-5 sm:p-6 space-y-5">
      {/* Header */}
      <div className="flex items-center justify-between pb-3 border-b border-[var(--border)]">
        <div className="flex items-center space-x-2.5">
          <div className="p-2 rounded-xl bg-[var(--secondary)] text-[var(--accent)] border border-[var(--border)]">
            <Flame className="w-5 h-5 text-[var(--accent)]" />
          </div>
          <div>
            <h3 className="text-base font-black text-[var(--foreground)] tracking-tight">Cardio Session</h3>
            <p className="text-xs text-[var(--muted-foreground)]">
              Track walk, run, jog, cycle, or swim with live timer or manual entry.
            </p>
          </div>
        </div>

        {sessions.length > 0 && (
          <button
            type="button"
            onClick={() => setShowHistory(!showHistory)}
            className="text-xs font-bold text-[var(--accent)] hover:opacity-80 flex items-center space-x-1"
          >
            <span>{showHistory ? "Hide History" : `History (${sessions.length})`}</span>
            {showHistory ? <ChevronUp className="w-3.5 h-3.5" /> : <ChevronDown className="w-3.5 h-3.5" />}
          </button>
        )}
      </div>

      {errorMsg && (
        <div className="bg-red-500/10 border border-red-500/30 text-red-400 text-xs p-2.5 rounded-xl">
          {errorMsg}
        </div>
      )}

      {/* Activity Selector */}
      <div className="space-y-2">
        <label className="text-[11px] font-bold uppercase tracking-wider text-[var(--muted-foreground)] block">
          Activity Type
        </label>
        <div className="grid grid-cols-5 gap-2">
          {ACTIVITIES.map((act) => (
            <button
              key={act.type}
              type="button"
              onClick={() => setSelectedActivity(act.type)}
              className={`flex flex-col items-center justify-center p-2.5 sm:p-3 rounded-xl border font-bold text-xs transition-all ${
                selectedActivity === act.type
                  ? "bg-[var(--accent)] text-[var(--accent-foreground)] border-transparent shadow-sm scale-[1.02]"
                  : "bg-[var(--background)] text-[var(--muted-foreground)] hover:text-[var(--foreground)] border-[var(--border)] hover:bg-[var(--secondary)]"
              }`}
            >
              <span className="text-lg sm:text-xl mb-1">{act.icon}</span>
              <span className="truncate">{act.label}</span>
            </button>
          ))}
        </div>
      </div>

      {/* Live Timer or Manual Mode Controls */}
      <div className="bg-[var(--background)] border border-[var(--border)] rounded-2xl p-4 sm:p-5 space-y-4">
        <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-4 pb-4 border-b border-[var(--border)]">
          <div>
            <span className="text-[11px] font-bold uppercase tracking-wider text-[var(--muted-foreground)] block mb-1">
              Cardio Timer
            </span>
            <div className="font-mono text-3xl sm:text-4xl font-black text-[var(--foreground)] tracking-tight">
              {formatTime(elapsedSeconds)}
            </div>
          </div>

          <div className="flex items-center gap-2">
            <button
              type="button"
              onClick={handleStartTimer}
              className={`px-4 py-2.5 rounded-xl font-bold text-xs flex items-center space-x-1.5 transition-all shadow-sm ${
                isTimerRunning
                  ? "bg-amber-600 hover:bg-amber-700 text-white"
                  : "bg-[var(--accent)] hover:opacity-90 text-[var(--accent-foreground)]"
              }`}
            >
              {isTimerRunning ? (
                <>
                  <Pause className="w-4 h-4 fill-current" />
                  <span>Pause Timer</span>
                </>
              ) : (
                <>
                  <Play className="w-4 h-4 fill-current" />
                  <span>{elapsedSeconds > 0 ? "Resume Timer" : "Start Timer"}</span>
                </>
              )}
            </button>

            {(elapsedSeconds > 0 || activeSessionId) && (
              <>
                <button
                  type="button"
                  onClick={handleFinishTimer}
                  disabled={isLoading}
                  className="px-4 py-2.5 rounded-xl bg-emerald-600 hover:bg-emerald-700 text-white font-bold text-xs flex items-center space-x-1.5 transition-colors disabled:opacity-50"
                  title="Finish and log timer session"
                >
                  <Check className="w-4 h-4 stroke-[2.5]" />
                  <span>Finish & Save</span>
                </button>

                <button
                  type="button"
                  onClick={handleResetTimer}
                  className="p-2.5 rounded-xl text-[var(--muted-foreground)] hover:text-red-500 hover:bg-[var(--secondary)] transition-colors border border-[var(--border)]"
                  title="Reset timer"
                >
                  <RotateCcw className="w-4 h-4" />
                </button>
              </>
            )}
          </div>
        </div>

        {/* Inputs: Distance, Manual Time, Intensity */}
        <div className="grid grid-cols-1 sm:grid-cols-3 gap-3 pt-1">
          <div>
            <label className="text-[11px] font-bold uppercase tracking-wider text-[var(--muted-foreground)] flex items-center justify-between mb-1">
              <span>Distance</span>
              <button
                type="button"
                onClick={() => setDistanceUnit(distanceUnit === "miles" ? "km" : "miles")}
                className="text-[10px] text-[var(--accent)] font-mono lowercase hover:underline"
              >
                ({distanceUnit})
              </button>
            </label>
            <div className="relative">
              <input
                type="number"
                inputMode="decimal"
                step="0.01"
                min="0"
                onKeyDown={(e) => {
                  if (e.key === "-" || e.key === "e") e.preventDefault();
                }}
                value={distance}
                onChange={(e) => setDistance(e.target.value)}
                placeholder="0.00"
                className="w-full bg-[var(--card)] border border-[var(--border)] rounded-xl px-3 py-2 text-base sm:text-sm font-mono text-[var(--foreground)] placeholder-[var(--muted-foreground)] focus:outline-none focus:border-[var(--accent)]"
              />
              <span className="absolute right-3 top-2.5 text-xs text-[var(--muted-foreground)] uppercase font-mono">
                {distanceUnit}
              </span>
            </div>
          </div>

          <div>
            <label className="text-[11px] font-bold uppercase tracking-wider text-[var(--muted-foreground)] block mb-1">
              Time {elapsedSeconds > 0 ? "(from timer)" : "(Minutes)"}
            </label>
            {elapsedSeconds > 0 ? (
              <div className="bg-[var(--card)] border border-[var(--border)] rounded-xl px-3 py-2 text-sm font-mono text-[var(--accent)] font-bold">
                {Math.round(elapsedSeconds / 60)} min ({formatTime(elapsedSeconds)})
              </div>
            ) : (
              <input
                type="number"
                inputMode="numeric"
                min="0"
                onKeyDown={(e) => {
                  if (e.key === "-" || e.key === "e") e.preventDefault();
                }}
                value={manualMinutes}
                onChange={(e) => setManualMinutes(e.target.value)}
                placeholder="e.g. 20"
                className="w-full bg-[var(--card)] border border-[var(--border)] rounded-xl px-3 py-2 text-base sm:text-sm font-mono text-[var(--foreground)] placeholder-[var(--muted-foreground)] focus:outline-none focus:border-[var(--accent)]"
              />
            )}
          </div>

          <div>
            <label className="text-[11px] font-bold uppercase tracking-wider text-[var(--muted-foreground)] block mb-1">
              Intensity
            </label>
            <div className="grid grid-cols-4 gap-1">
              {INTENSITIES.map((lvl) => (
                <button
                  key={lvl}
                  type="button"
                  onClick={() => setIntensity(lvl)}
                  className={`py-2 px-1 text-center rounded-xl text-xs font-bold transition-all border ${
                    intensity === lvl
                      ? "bg-[var(--accent)] text-[var(--accent-foreground)] border-transparent"
                      : "bg-[var(--card)] text-[var(--muted-foreground)] hover:text-[var(--foreground)] border-[var(--border)]"
                  }`}
                >
                  {lvl}
                </button>
              ))}
            </div>
          </div>
        </div>

        <div>
          <input
            type="text"
            value={notes}
            onChange={(e) => setNotes(e.target.value)}
            placeholder="Notes (e.g. incline 4%, treadmill, outdoor park)..."
            className="w-full bg-[var(--card)] border border-[var(--border)] rounded-xl px-3 py-2 text-sm text-[var(--foreground)] placeholder-[var(--muted-foreground)] focus:outline-none focus:border-[var(--accent)]"
          />
        </div>

        {!isTimerRunning && elapsedSeconds === 0 && (
          <div className="pt-1 flex justify-end">
            <button
              type="button"
              onClick={handleLogManual}
              disabled={isLoading}
              className="px-4 py-2 rounded-xl bg-[var(--secondary)] hover:bg-[var(--accent)] hover:text-[var(--accent-foreground)] text-[var(--foreground)] font-bold text-xs border border-[var(--border)] transition-colors flex items-center space-x-1.5"
            >
              <Plus className="w-3.5 h-3.5 stroke-[2.5]" />
              <span>Log Completed Cardio</span>
            </button>
          </div>
        )}
      </div>

      {/* Cardio History List */}
      {showHistory && sessions.length > 0 && (
        <div className="space-y-2 pt-2 border-t border-[var(--border)]">
          <span className="text-[11px] font-bold uppercase tracking-wider text-[var(--muted-foreground)] block">
            Recent Cardio Sessions
          </span>
          <div className="space-y-2 max-h-60 overflow-y-auto">
            {sessions.map((sess) => (
              <div
                key={sess.id}
                className="bg-[var(--background)] border border-[var(--border)] rounded-xl p-3 flex items-center justify-between gap-3 text-xs"
              >
                <div className="flex items-center space-x-3 min-w-0">
                  <span className="text-xl shrink-0">
                    {ACTIVITIES.find((a) => a.type === sess.activityType)?.icon || "🏃"}
                  </span>
                  <div className="truncate">
                    <div className="font-bold text-[var(--foreground)] capitalize flex items-center gap-2">
                      <span>{sess.activityType}</span>
                      <span className="text-[10px] px-1.5 py-0.5 rounded bg-[var(--secondary)] text-[var(--accent)] border border-[var(--border)] uppercase font-semibold">
                        {sess.intensity}
                      </span>
                    </div>
                    <div className="text-[11px] text-[var(--muted-foreground)] font-mono mt-0.5 flex items-center gap-2">
                      {sess.distance > 0 && (
                        <span>
                          {sess.distance} {sess.distanceUnit}
                        </span>
                      )}
                      {sess.distance > 0 && sess.durationMinutes > 0 && <span>•</span>}
                      {sess.durationMinutes > 0 && (
                        <span>
                          {sess.durationMinutes} min
                          {sess.durationSeconds > 0 && ` (${formatTime(sess.durationSeconds)})`}
                        </span>
                      )}
                      <span>•</span>
                      <span>{new Date(sess.startedAt).toLocaleDateString()}</span>
                    </div>
                    {sess.notes && (
                      <p className="text-[11px] text-[var(--muted-foreground)] italic truncate mt-0.5">
                        &ldquo;{sess.notes}&rdquo;
                      </p>
                    )}
                  </div>
                </div>

                <button
                  type="button"
                  onClick={() => handleDeleteCardio(sess.id)}
                  className={`px-2 py-1.5 rounded-lg text-xs font-semibold transition-colors shrink-0 ${
                    confirmDeleteId === sess.id
                      ? "bg-red-500/15 text-red-400 border border-red-500/30"
                      : "text-[var(--muted-foreground)] hover:text-red-500"
                  }`}
                  title="Delete cardio session"
                >
                  {confirmDeleteId === sess.id ? "Confirm?" : <Trash2 className="w-3.5 h-3.5" />}
                </button>
              </div>
            ))}
          </div>
        </div>
      )}
    </div>
  );
}
