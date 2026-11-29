import type { Metadata, Viewport } from "next";
import { Geist, Geist_Mono } from "next/font/google";
import "./globals.css";

const geistSans = Geist({
  variable: "--font-geist-sans",
  subsets: ["latin"],
});

const geistMono = Geist_Mono({
  variable: "--font-geist-mono",
  subsets: ["latin"],
});

export const metadata: Metadata = {
  title: "Gymlo",
  description: "Workout and routine tracking app.",
  manifest: "/manifest.json",
  appleWebApp: {
    capable: true,
    statusBarStyle: "black-translucent",
    title: "Gymlo",
  },
  icons: {
    apple: [{ url: "/apple-touch-icon.png", sizes: "180x180", type: "image/png" }],
    icon: "/corgi-icon.svg",
  },
};

export const viewport: Viewport = {
  themeColor: "#24201E",
  width: "device-width",
  initialScale: 1,
  viewportFit: "cover",
};

const THEME_INIT_SCRIPT = `
(function() {
  try {
    var raw = localStorage.getItem("gymlo_settings");
    if (!raw) return;
    var parsed = JSON.parse(raw);
    var t = parsed && parsed.theme;
    var effective = t;
    if (t === "system") {
      effective = window.matchMedia && window.matchMedia("(prefers-color-scheme: dark)").matches ? "dark" : "light";
    }
    if (effective === "marlo" || effective === "dark" || effective === "light") {
      document.documentElement.setAttribute("data-theme", effective);
      var colors = { marlo: "#24201E", dark: "#09090B", light: "#F8FAFC" };
      var meta = document.querySelector('meta[name="theme-color"]');
      if (meta && colors[effective]) meta.setAttribute("content", colors[effective]);
    }
  } catch (e) {}
})();
`;

export default function RootLayout({
  children,
}: {
  children: React.ReactNode;
}) {
  return (
    <html
      lang="en"
      suppressHydrationWarning
      data-theme="marlo"
      className={`${geistSans.variable} ${geistMono.variable} h-full antialiased`}
    >
      <head>
        <script dangerouslySetInnerHTML={{ __html: THEME_INIT_SCRIPT }} />
      </head>
      <body
        suppressHydrationWarning
        className="min-h-full flex flex-col bg-[var(--background)] text-[var(--foreground)]"
      >
        {children}
      </body>
    </html>
  );
}
