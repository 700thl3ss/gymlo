"use client";

export type AppTheme = "marlo" | "dark" | "light" | "system";
export type WeightUnit = "lbs" | "kg";

export interface AppSettings {
  theme: AppTheme;
  restPreset1: number; // in seconds
  restPreset2: number; // in seconds
  weightUnit: WeightUnit;
}

export const DEFAULT_SETTINGS: AppSettings = {
  theme: "marlo",
  restPreset1: 90,
  restPreset2: 180,
  weightUnit: "lbs",
};

const THEME_COLORS: Record<"marlo" | "dark" | "light", string> = {
  marlo: "#24201E",
  dark: "#09090B",
  light: "#F8FAFC",
};

export function resolveEffectiveTheme(theme: AppTheme): "marlo" | "dark" | "light" {
  if (theme === "system") {
    if (typeof window !== "undefined") {
      const prefersDark = window.matchMedia("(prefers-color-scheme: dark)").matches;
      return prefersDark ? "dark" : "light";
    }
    return "marlo";
  }
  return theme;
}

export function getSavedSettings(): AppSettings {
  if (typeof window === "undefined") return DEFAULT_SETTINGS;
  try {
    const raw = localStorage.getItem("gymlo_settings");
    if (!raw) return DEFAULT_SETTINGS;
    const parsed = JSON.parse(raw);
    const validThemes: AppTheme[] = ["marlo", "dark", "light", "system"];
    const theme: AppTheme = validThemes.includes(parsed.theme) ? parsed.theme : DEFAULT_SETTINGS.theme;
    return {
      theme,
      restPreset1: Math.max(10, Math.min(600, Number(parsed.restPreset1) || DEFAULT_SETTINGS.restPreset1)),
      restPreset2: Math.max(10, Math.min(600, Number(parsed.restPreset2) || DEFAULT_SETTINGS.restPreset2)),
      weightUnit: parsed.weightUnit === "kg" ? "kg" : "lbs",
    };
  } catch {
    return DEFAULT_SETTINGS;
  }
}

export function saveSettings(settings: AppSettings): void {
  if (typeof window === "undefined") return;
  try {
    localStorage.setItem("gymlo_settings", JSON.stringify(settings));
    applyTheme(settings.theme);
  } catch (e) {
    console.error("Failed to save settings", e);
  }
}

export function applyTheme(theme: AppTheme): void {
  if (typeof document === "undefined") return;

  const effectiveTheme = resolveEffectiveTheme(theme);
  document.documentElement.setAttribute("data-theme", effectiveTheme);

  const metaTheme = document.querySelector('meta[name="theme-color"]');
  if (metaTheme) {
    metaTheme.setAttribute("content", THEME_COLORS[effectiveTheme]);
  }
}
