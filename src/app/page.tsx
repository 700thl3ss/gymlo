"use client";

import React, { useState, useEffect, useCallback } from "react";
import { Navbar, TabType } from "@/components/Navbar";
import { ActiveWorkoutView } from "@/components/ActiveWorkoutView";
import { RoutineManager } from "@/components/RoutineManager";
import { ExerciseLibrary } from "@/components/ExerciseLibrary";
import { HistoryAndStats } from "@/components/HistoryAndStats";
import {
  Play,
  Layers,
  ChevronRight,
  ArrowRight,
  AlertCircle,
} from "lucide-react";
import { CorgiLogo } from "@/components/CorgiLogo";
import { CardioSection } from "@/components/CardioSection";
import { RestTimer } from "@/components/RestTimer";
import { AuthModal, UserProfile } from "@/components/AuthModal";
import { ImportRoutineModal } from "@/components/ImportRoutineModal";
import { getSavedSettings, applyTheme } from "@/lib/settings";
import { cancelServerTimerPush } from "@/lib/notifications";
import {
  PreviousSetItem,
  RoutineItem,
  WorkoutSessionItem,
} from "@/lib/types";

export default function Home() {
  const [activeTab, setActiveTab] = useState<TabType>("workout");
  const [activeWorkout, setActiveWorkout] = useState<WorkoutSessionItem | null>(null);
  const [previousPerformances, setPreviousPerformances] = useState<Record<string, PreviousSetItem[]>>({});
  const [recordsToBeat, setRecordsToBeat] = useState<Record<string, { maxWeight: number; maxReps: number }>>({});
  const [loadingActiveWorkout, setLoadingActiveWorkout] = useState(true);
  const [routines, setRoutines] = useState<RoutineItem[]>([]);
  const [settings, setSettings] = useState(() => getSavedSettings());
  const [bannerError, setBannerError] = useState<string | null>(null);

  // Version counter to refresh History, Routines & Library silently on auth/workout/routine changes
  const [dataVersion, setDataVersion] = useState(0);

  // User Authentication & Session State
  const [currentUser, setCurrentUser] = useState<UserProfile | null>(null);
  const [isFirstSetup, setIsFirstSetup] = useState(true);
  const [showAuthModal, setShowAuthModal] = useState(false);

  // Routine Import from Share Link (?importRoutine=...)
  const [importRoutineId, setImportRoutineId] = useState<string | null>(() => {
    if (typeof window !== "undefined") {
      return new URLSearchParams(window.location.search).get("importRoutine");
    }
    return null;
  });

  // Global Rest Timer state across all tabs with localStorage persistence
  const [showRestTimer, setShowRestTimer] = useState<boolean>(() => {
    if (typeof window !== "undefined") {
      try {
        const saved = localStorage.getItem("gymlo_active_timer");
        if (saved) {
          const parsed = JSON.parse(saved);
          if (parsed.targetEndTime && parsed.targetEndTime > Date.now()) {
            return true;
          }
        }
      } catch {}
    }
    return false;
  });
  const [restTimerSeconds, setRestTimerSeconds] = useState<number | undefined>(() => {
    if (typeof window !== "undefined") {
      try {
        const saved = localStorage.getItem("gymlo_active_timer");
        if (saved) {
          const parsed = JSON.parse(saved);
          if (parsed.targetEndTime && parsed.targetEndTime > Date.now()) {
            return Math.ceil((parsed.targetEndTime - Date.now()) / 1000);
          }
        }
      } catch {}
    }
    return undefined;
  });
  const [restTimerKey, setRestTimerKey] = useState(0);

  const handleStartRestTimer = (seconds?: number) => {
    if (typeof window !== "undefined") {
      try {
        const saved = localStorage.getItem("gymlo_active_timer");
        if (saved) {
          const parsed = JSON.parse(saved);
          if (parsed?.timerId) {
            cancelServerTimerPush(parsed.timerId);
          }
        }
        localStorage.removeItem("gymlo_active_timer");
      } catch {}
    }
    setRestTimerSeconds(seconds);
    setRestTimerKey((k) => k + 1);
    setShowRestTimer(true);
  };

  const handleCloseRestTimer = () => {
    setShowRestTimer(false);
    if (typeof window !== "undefined") {
      try {
        localStorage.removeItem("gymlo_active_timer");
      } catch {}
    }
  };

  // Apply theme on initial load & fetch current user session
  useEffect(() => {
    applyTheme(settings.theme);

    fetch("/api/auth/me")
      .then((res) => res.json())
      .then((data) => {
        if (data.success) {
          setCurrentUser(data.user);
          setIsFirstSetup(Boolean(data.isFirstSetup));
        }
      })
      .catch(console.error);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  useEffect(() => {
    if (typeof window === "undefined" || settings.theme !== "system") return;
    const mq = window.matchMedia("(prefers-color-scheme: dark)");
    const onChange = () => applyTheme("system");
    mq.addEventListener("change", onChange);
    return () => mq.removeEventListener("change", onChange);
  }, [settings.theme]);

  const fetchActiveWorkout = useCallback(async () => {
    try {
      const res = await fetch("/api/workouts/active");
      const data = await res.json();
      if (data.success && data.workout) {
        setActiveWorkout(data.workout);
        setPreviousPerformances(data.previousPerformances || {});
        setRecordsToBeat(data.recordsToBeat || {});
      } else {
        setActiveWorkout(null);
        setPreviousPerformances({});
        setRecordsToBeat({});
      }
    } catch (err) {
      console.error("Failed to check active workout:", err);
    } finally {
      setLoadingActiveWorkout(false);
    }
  }, []);

  const fetchRoutines = useCallback(async () => {
    try {
      const res = await fetch("/api/routines");
      const data = await res.json();
      if (data.success) {
        setRoutines(data.routines || []);
      }
    } catch (err) {
      console.error(err);
    }
  }, []);

  useEffect(() => {
    let active = true;
    Promise.all([
      fetch("/api/workouts/active").then((r) => r.json()),
      fetch("/api/routines").then((r) => r.json()),
    ])
      .then(([activeData, routinesData]) => {
        if (!active) return;
        if (activeData.success && activeData.workout) {
          setActiveWorkout(activeData.workout);
          setPreviousPerformances(activeData.previousPerformances || {});
          setRecordsToBeat(activeData.recordsToBeat || {});
        } else {
          setActiveWorkout(null);
          setPreviousPerformances({});
          setRecordsToBeat({});
        }
        if (routinesData.success) {
          setRoutines(routinesData.routines || []);
        }
      })
      .catch(console.error)
      .finally(() => {
        if (active) setLoadingActiveWorkout(false);
      });
    return () => {
      active = false;
    };
  }, []);

  const startRoutineWorkout = async (routineId: string) => {
    if (!currentUser) {
      setShowAuthModal(true);
      return;
    }

    setBannerError(null);
    try {
      const res = await fetch("/api/workouts/start", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ routineId }),
      });
      const data = await res.json();
      if (data.success) {
        setActiveWorkout(data.workout);
        setActiveTab("workout");
        fetchActiveWorkout();
      } else if (data.error) {
        setBannerError(data.error);
        if (data.activeWorkoutId) {
          fetchActiveWorkout();
          setActiveTab("workout");
        }
      }
    } catch (err) {
      console.error(err);
      setBannerError("Could not start routine workout.");
    }
  };

  const startQuickWorkout = async () => {
    if (!currentUser) {
      setShowAuthModal(true);
      return;
    }

    setBannerError(null);
    try {
      const res = await fetch("/api/workouts/start", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ name: "Quick Workout" }),
      });
      const data = await res.json();
      if (data.success) {
        setActiveWorkout(data.workout);
        setActiveTab("workout");
        fetchActiveWorkout();
      } else if (data.error) {
        setBannerError(data.error);
        if (data.activeWorkoutId) {
          fetchActiveWorkout();
          setActiveTab("workout");
        }
      }
    } catch (err) {
      console.error(err);
      setBannerError("Could not start quick workout.");
    }
  };

  const handleAuthSuccess = (user: UserProfile) => {
    setCurrentUser(user);
    setIsFirstSetup(false);
    setBannerError(null);
    fetchActiveWorkout();
    fetchRoutines();
    setDataVersion((v) => v + 1);
  };

  const handleLogout = async () => {
    try {
      await fetch("/api/auth/logout", { method: "POST" });
      setCurrentUser(null);
      setActiveWorkout(null);
      setPreviousPerformances({});
      setRecordsToBeat({});
      setRoutines([]);
      setBannerError(null);
      setDataVersion((v) => v + 1);
    } catch (err) {
      console.error(err);
    }
  };

  return (
    <div className="min-h-screen bg-[var(--background)] text-[var(--foreground)] flex flex-col font-sans selection:bg-[var(--accent)] selection:text-[var(--accent-foreground)]">
      {/* Top Header */}
      <Navbar
        activeTab={activeTab}
        setActiveTab={setActiveTab}
        hasActiveWorkout={Boolean(activeWorkout)}
        onSettingsChanged={(newSettings) => {
          setSettings(newSettings);
          applyTheme(newSettings.theme);
        }}
        currentUser={currentUser}
        onOpenAuthModal={() => setShowAuthModal(true)}
      />

      {/* Persistent Active Workout Banner */}
      {activeWorkout && activeTab !== "workout" && (
        <div
          onClick={() => setActiveTab("workout")}
          className="bg-[var(--accent)] text-[var(--accent-foreground)] font-black text-xs px-4 py-2.5 flex items-center justify-between cursor-pointer border-b border-[var(--border)] transition-opacity hover:opacity-90"
        >
          <div className="flex items-center space-x-2">
            <span className="w-2 h-2 rounded-full bg-[var(--accent-foreground)]" />
            <span>SESSION IN PROGRESS: {activeWorkout.name}</span>
          </div>
          <span className="flex items-center gap-1 font-mono uppercase tracking-wider text-[11px]">
            Resume <ArrowRight className="w-3.5 h-3.5 stroke-[3]" />
          </span>
        </div>
      )}

      {/* Global Rest Timer Widget */}
      {showRestTimer && (
        <RestTimer
          key={restTimerKey}
          initialSeconds={restTimerSeconds}
          onClose={handleCloseRestTimer}
        />
      )}

      {/* Main Content Area */}
      <main className="flex-1 max-w-5xl w-full mx-auto px-4 py-6">
        {bannerError && (
          <div className="mb-4 bg-red-500/10 border border-red-500/30 text-red-400 text-xs p-3 rounded-xl flex items-center justify-between gap-2">
            <div className="flex items-center gap-2">
              <AlertCircle className="w-4 h-4 shrink-0" />
              <span>{bannerError}</span>
            </div>
            <button
              type="button"
              onClick={() => setBannerError(null)}
              className="font-bold underline shrink-0"
            >
              Dismiss
            </button>
          </div>
        )}

        <div className={activeTab === "workout" ? "block" : "hidden"}>
          {loadingActiveWorkout ? (
            <div className="py-20 text-center text-[var(--muted-foreground)] text-sm">
              Checking active session...
            </div>
          ) : activeWorkout ? (
            <ActiveWorkoutView
              workout={activeWorkout}
              previousPerformances={previousPerformances}
              recordsToBeat={recordsToBeat}
              onWorkoutUpdated={fetchActiveWorkout}
              onWorkoutFinished={() => {
                fetchActiveWorkout();
                setDataVersion((v) => v + 1);
                setActiveTab("history");
              }}
              unit={settings.weightUnit}
              onStartRestTimer={handleStartRestTimer}
              currentUser={currentUser}
              onOpenAuthModal={() => setShowAuthModal(true)}
              onCardioLogged={() => setDataVersion((v) => v + 1)}
            />
          ) : (
            <div className="space-y-6 pb-20">
              {/* Hero Card */}
              <div className="bg-[var(--card)] border border-[var(--border)] rounded-2xl p-6 sm:p-8">
                <div className="max-w-xl space-y-4">
                  <div className="inline-flex items-center gap-2 px-3 py-1 rounded-lg text-xs font-bold uppercase tracking-wider bg-[var(--secondary)] text-[var(--foreground)] border border-[var(--border)]">
                    <CorgiLogo size={18} className="text-[var(--accent)]" />
                    <span>Ready to Lift</span>
                  </div>

                  <h1 className="text-3xl sm:text-4xl font-black text-[var(--foreground)] tracking-tight">
                    Log your workout. Beat your numbers.
                  </h1>

                  <p className="text-sm text-[var(--muted-foreground)] leading-relaxed">
                    Track sets, reps, weight in {settings.weightUnit}, and rest intervals.
                    Select a routine below or jump straight into an empty workout.
                  </p>

                  <div className="pt-2 flex flex-wrap gap-3">
                    <button
                      onClick={startQuickWorkout}
                      className="px-6 py-3 rounded-xl bg-[var(--accent)] hover:opacity-90 text-[var(--accent-foreground)] font-bold text-sm transition-opacity flex items-center space-x-2"
                    >
                      <Play className="w-4 h-4 fill-current" />
                      <span>Quick Empty Workout</span>
                    </button>

                    <button
                      onClick={() => setActiveTab("routines")}
                      className="px-5 py-3 rounded-xl bg-[var(--secondary)] hover:opacity-90 text-[var(--foreground)] font-bold text-sm border border-[var(--border)] transition-colors flex items-center space-x-2"
                    >
                      <Layers className="w-4 h-4 text-[var(--accent)]" />
                      <span>Explore Routines</span>
                    </button>
                  </div>
                </div>
              </div>

              {/* Quick Start from Routine Section */}
              <div className="space-y-3">
                <div className="flex items-center justify-between">
                  <h2 className="text-base font-bold text-[var(--foreground)] flex items-center gap-2">
                    <Layers className="w-4 h-4 text-[var(--accent)]" /> Quick Start from Routine
                  </h2>
                  <button
                    onClick={() => setActiveTab("routines")}
                    className="text-xs font-semibold text-[var(--muted-foreground)] hover:text-[var(--foreground)] flex items-center gap-0.5"
                  >
                    View All <ChevronRight className="w-3.5 h-3.5" />
                  </button>
                </div>

                <div className="grid grid-cols-1 sm:grid-cols-3 gap-3">
                  {routines.slice(0, 3).map((rt) => (
                    <div
                      key={rt.id}
                      onClick={() => startRoutineWorkout(rt.id)}
                      className="bg-[var(--card)] border border-[var(--border)] hover:border-[var(--accent)] p-4 rounded-xl cursor-pointer transition-colors group flex flex-col justify-between"
                    >
                      <div>
                        <h3 className="font-bold text-sm text-[var(--foreground)] group-hover:text-[var(--accent)] transition-colors">
                          {rt.name}
                        </h3>
                        <span className="text-[11px] text-[var(--muted-foreground)] mt-1 block">
                          {rt.exercises?.length || 0} exercises
                        </span>
                      </div>
                      <div className="mt-4 flex items-center justify-between text-xs font-bold text-[var(--accent)] pt-2 border-t border-[var(--border)]">
                        <span>Start Routine</span>
                        <Play className="w-3 h-3 fill-current" />
                      </div>
                    </div>
                  ))}
                </div>
              </div>

              {/* Cardio Section on Workout Dashboard */}
              <div className="pt-2">
                <CardioSection
                  currentUser={currentUser}
                  onOpenAuthModal={() => setShowAuthModal(true)}
                  onSessionLogged={() => setDataVersion((v) => v + 1)}
                  refreshKey={dataVersion}
                />
              </div>
            </div>
          )}
        </div>

        <div className={activeTab === "routines" ? "block" : "hidden"}>
          <RoutineManager
            onStartRoutine={startRoutineWorkout}
            onStartQuickWorkout={startQuickWorkout}
            onRoutinesChanged={fetchRoutines}
            currentUser={currentUser}
            refreshKey={dataVersion}
            onOpenAuthModal={() => setShowAuthModal(true)}
          />
        </div>

        <div className={activeTab === "exercises" ? "block" : "hidden"}>
          <ExerciseLibrary
            currentUser={currentUser}
            refreshKey={dataVersion}
            onOpenAuthModal={() => setShowAuthModal(true)}
          />
        </div>

        <div className={activeTab === "history" ? "block" : "hidden"}>
          <HistoryAndStats
            unit={settings.weightUnit}
            currentUser={currentUser}
            refreshKey={dataVersion}
            onOpenAuthModal={() => setShowAuthModal(true)}
          />
        </div>
      </main>

      {/* Authentication Modal */}
      <AuthModal
        isOpen={showAuthModal}
        onClose={() => setShowAuthModal(false)}
        currentUser={currentUser}
        isFirstSetup={isFirstSetup}
        onAuthSuccess={handleAuthSuccess}
        onLogout={handleLogout}
      />

      {/* Routine Import Modal */}
      {importRoutineId && (
        <ImportRoutineModal
          key={importRoutineId}
          routineId={importRoutineId}
          currentUser={currentUser}
          onOpenAuthModal={() => setShowAuthModal(true)}
          onClose={() => {
            setImportRoutineId(null);
            if (typeof window !== "undefined") {
              const url = new URL(window.location.href);
              url.searchParams.delete("importRoutine");
              window.history.replaceState({}, "", url.pathname);
            }
          }}
          onRoutineImported={() => {
            fetchRoutines();
            setDataVersion((v) => v + 1);
            setActiveTab("routines");
          }}
        />
      )}
    </div>
  );
}
