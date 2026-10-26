// Tailwind theme mapping for the Permute 3 clone design system.
// Components write `bg-surface text-muted border-input`, never raw hex.
// Source of truth is tokens.json — regenerate this file after a token change.
// (The shipped app is SwiftUI; this mapping serves the /design preview page
//  and any web surfaces — the landing page from /replica-launch.)

/** @type {import('tailwindcss').Config} */
module.exports = {
  theme: {
    extend: {
      colors: {
        bg: "var(--color-bg)",
        surface: {
          DEFAULT: "var(--color-surface)",
          header: "var(--color-surface-header)",
        },
        border: {
          DEFAULT: "var(--color-border)",
          input: "var(--color-border-input)",
        },
        text: {
          DEFAULT: "var(--color-text)",
          muted: "var(--color-text-muted)",
        },
        accent: {
          DEFAULT: "var(--color-accent)",
          fg: "var(--color-on-accent)",
        },
        danger: "var(--color-danger)",
        success: "var(--color-success)",
        warning: "var(--color-warning)",
      },
      fontFamily: {
        sans: ["-apple-system", "system-ui", "SF Pro Text", "Inter", "sans-serif"],
        mono: ["ui-monospace", "SF Mono", "Menlo", "monospace"],
      },
      fontSize: {
        xs: ["11px", { lineHeight: "14px", fontWeight: "500" }],
        sm: ["13px", { lineHeight: "17px" }],
        base: ["15px", { lineHeight: "20px" }],
        lg: ["17px", { lineHeight: "22px", fontWeight: "600" }],
        xl: ["22px", { lineHeight: "27px", fontWeight: "700" }],
        display: ["32px", { lineHeight: "38px", fontWeight: "700" }],
      },
      spacing: {
        1: "4px", 2: "8px", 3: "12px", 4: "16px",
        6: "24px", 8: "32px", 12: "48px", 16: "64px",
      },
      borderRadius: {
        sm: "5px", md: "8px", lg: "14px", pill: "999px",
      },
      boxShadow: {
        card: "0 1px 2px rgba(0,0,0,.40)",
        pop: "0 12px 32px rgba(0,0,0,.55)",
      },
      transitionDuration: {
        fast: "120ms",
        base: "200ms",
      },
      transitionTimingFunction: {
        permute: "cubic-bezier(.2,.8,.2,1)",
      },
    },
  },
};
