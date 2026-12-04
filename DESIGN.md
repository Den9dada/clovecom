# Design System: CloveCOM Workbench
**Project ID:** `982161140612655739`
**Stitch Design System:** `assets/d8d7e9a4ed6f43cd85badc93cd7aba8a` (*Precision Embedded Studio*)
**Reference Screen:** `projects/982161140612655739/screens/5235799884f44518a8f3c13ae49f68ee` (CloveCOM - Interface Comm Workbench)

## 1. Visual Theme & Atmosphere
CloveCOM is a modern, minimalist, desktop-first embedded engineering workbench. Its atmosphere is **calm, precise, utilitarian, and low-fatigue**, designed for long debugging sessions across serial/network interfaces, binary tools, CH34x I2C registers, and Lua protocol editors.

- **Flat IDE Split-Pane Architecture:** Rejects heavy drop shadows and inconsistent floating rounded cards. Workspaces are partitioned cleanly using **hairline 1px dividers (`border-subtle`)** and subtle surface luminance steps between chrome (`bg-sidebar`) and active workspaces (`bg-panel`). Lightweight rounded containers (`radius-lg: 8px`) are reserved strictly for form groups, parameter inspection blocks, and floating overlays/dialogs.
- **Multi-Theme Ready (Zero Hardcoded Colors):** Supports dynamic switching between Light and Dark modes and multiple curated accent themes. Every widget consumes semantic design tokens (`AppDesignTokens`) rather than raw Hex/RGB values.
- **Strict Semantic Decoupling:** UI accent colors, semantic status colors (`success / warning / error / info`), terminal RX/TX log colors, and Lua code syntax highlighting are completely decoupled so switching UI accent themes never confuses connection states or degrades log/code legibility.

## 2. Color Palette & Roles

### A. Surface & Neutral Hierarchy (Reference Light / Reference Dark)
- **Window Canvas (`bg-canvas`):** Soft Neutral Cloud (`#F3F4F6`) in Light / Deep Obsidian (`#121417`) in Dark — Outer window base and recessed regions.
- **Sidebar & Chrome (`bg-sidebar`):** Cool Alabaster (`#F8F9FA`) in Light / Slate Charcoal (`#181B20`) in Dark — Desktop title bar, left navigation rail, right inspector sidebar, and bottom status bar.
- **Main Workspace Panel (`bg-panel`):** Crisp Pure White (`#FFFFFF`) in Light / Deep Graphite (`#1E2228`) in Dark — Primary split-pane content, register details, binary viewers, and editor surfaces.
- **Elevated Control & Popover (`bg-elevated`):** Pure White (`#FFFFFF`) in Light / Raised Charcoal (`#252A32`) in Dark — Input fields, dropdown triggers, secondary buttons, popovers, and dialogs.
- **Interactive Hover (`bg-hover`):** Whisper Mist (`#EBECEF`) in Light / Soft Charcoal Lift (`#2E343E`) in Dark — Hover feedback for ghost buttons, icon buttons, and list items.

### B. Border Hierarchy
- **Subtle Structural Divider (`border-subtle`):** Hairline Cool Gray (`#E5E7EB`) in Light / Muted Slate Line (`#2C323B`) in Dark — 1px structural split-pane borders, toolbar bottom borders, and list separators.
- **Interactive Control Stroke (`border-default`):** Delicate Slate Border (`#D0D7DE`) in Light / Crisp Graphite Stroke (`#3D4552`) in Dark — 1px outlines for inputs, dropdowns, secondary buttons, and toggle pills.

### C. Typography Hierarchy
- **Primary Text (`text-primary`):** Deep Ink Charcoal (`#1F2328`) in Light / Crisp Snow (`#E6EDF3`) in Dark — Headings, active labels, primary body copy.
- **Secondary Text (`text-secondary`):** Muted Slate (`#57606A`) in Light / Cool Ash (`#9DA7B3`) in Dark — Form labels, secondary descriptions, inactive tabs.
- **Muted Text (`text-muted`):** Soft Pewter (`#8B949E`) in Light / Dim Slate (`#6E7681`) in Dark — Timestamps, placeholders, section group headers, metadata, and empty-state hints.

### D. Dynamic Theme Accent Tokens
Each theme calibrates its `accent-primary` for comfortable saturation and luminance (never glaring in Dark mode, crisp in Light mode):
- **Primary Accent (`accent-primary`):** Calm Engineering Indigo (`#3B5BDB`) default Light / Soft Luminous Indigo (`#748FFC`) default Dark — Primary CTAs (max 1–2 per view), active tab underline, active pane focus bar, and focus rings.
- **Accent Hover (`accent-hover`):** Deeper Indigo (`#324EC2`) Light / Brighter Indigo (`#91A7FF`) Dark — Hover state for primary buttons.
- **Accent Subtle (`accent-subtle`):** Translucent Accent Wash (`accent-primary` at 12% alpha in Light, 15% alpha in Dark) — Automatic harmonious fill for active navigation items, selected list rows, and active toggle pills across all themes.
- **Accent Foreground (`accent-fg`):** Crisp White (`#FFFFFF`) or Deep Ink (`#111827`), automatically guaranteed ≥ 4.5:1 WCAG AA contrast on `accent-primary`.

### E. Decoupled Semantic Status Colors
Never derived from the active UI accent:
- **Success (`status-success` / `status-success-bg`):** Emerald Success (`#1A7F37`) on Soft Mint (`#DAFBE1`) in Light / Luminous Mint (`#3FB950`) on Deep Pine Wash (`rgba(63,185,80,0.16)`) in Dark — Connected indicators, read registers, passed checks.
- **Warning (`status-warning` / `status-warning-bg`):** Amber Ochre (`#9A6700`) on Soft Cream (`#FFF8C5`) in Light / Warm Amber (`#D29922`) on Deep Amber Wash (`rgba(210,153,34,0.16)`) in Dark — Read-only `R` badges, warnings, pending states.
- **Error (`status-error` / `status-error-bg`):** Crimson Red (`#CF222E`) on Soft Rose (`#FFEBE9`) in Light / Soft Coral Red (`#F85149`) on Deep Crimson Wash (`rgba(248,81,73,0.16)`) in Dark — Errors, conflicts, destructive actions.
- **Info (`status-info` / `status-info-bg`):** Cobalt Info (`#0969DA`) on Soft Sky (`#DDF4FF`) in Light / Sky Blue (`#58A6FF`) on Deep Cobalt Wash (`rgba(88,166,255,0.16)`) in Dark — `RW` permission badges, modified states, informational notices.

### F. Decoupled Code & Terminal Log Tokens
- **Terminal Session Logs:** Driven by independent `TerminalColorScheme` (RX Emerald, TX Amethyst, Hex Cobalt, Notice Crimson, Warning Amber, Timestamp Pewter) — preserved intact regardless of UI accent changes.
- **Lua Protocol Code Editor (`CodeSyntaxTokens`):** Dedicated light/dark syntax palette (`keyword`, `string`, `number`, `comment`, `function`, `operator`, `plain`, `lineNumber`, `editorBg`) ensuring crisp code readability in all themes.
- **Data Visualization Palette (`dataPalette`):** 8 calibrated categorical tones for BIN-link segments and protocol length-coverage markers, decoupled from UI accent themes and tuned separately for Light and Dark readability.
- **Transient Overlay Shadow (`shadowColor`):** Used exclusively for floating popovers, find/replace overlays, and API panels (`rgba(31, 35, 40, 0.10)` Light / `rgba(0, 0, 0, 0.32)` Dark); zero drop shadows on structural panes.

## 3. Typography Rules
- **UI Font Family:** `MiSans` (fallback: `Microsoft YaHei`, `Segoe UI`), clean geometric sans-serif for crisp CJK + Latin rendering.
- **Monospace Font Family:** `MapleMonoCN` / `Consolas` (fallback: `Menlo`, `Courier New`, `MiSans`) for hex dumps, register offsets, serial logs, and Lua code.
- **Scale:**
  - Page / Dialog Title: `15px`–`16px` SemiBold (`w600`)
  - Section Title: `13px` SemiBold (`w600`)
  - Body / Controls / Tabs: `12px` Regular (`w400`) / Medium (`w500`)
  - Captions / Metadata / Group Headers: `11px` Regular (`w400`) / Medium (`w500`)
  - Compact Badges (`R`, `RW`, `HEX`): `10px` SemiBold (`w600`)

## 4. Component Stylings
- **Top Sub-Navigation (`DsSubTabBar`):** Single unified sub-tab bar across Toolbox, CH34x Debug, and Protocol Editor. Full-width 36px strip on `bg-panel` with 1px `border-subtle` bottom divider and a 2px `accent-primary` underline indicator on the active tab.
- **Buttons (`DsButton` / `DesktopAction`):** Strictly four tiers (+ Danger), unified 28px height (`sm: 24px`, `md: 28px`, `lg: 32px`), subtly rounded (`radius-md: 6px`):
  - **Primary:** Solid `accent-primary` fill + `accent-fg` text, zero border. Max 1–2 per screen (e.g., Send, Save, Write, Import).
  - **Secondary:** `bg-elevated` fill + 1px `border-default` stroke + `text-primary`.
  - **Ghost:** Transparent background, zero border, reveals `bg-hover` on hover.
  - **Icon Button:** Fixed square (`28x28` or `24x24`), `radius-md: 6px`, transparent rest, `bg-hover` hover.
- **Selectable List Items (`DsListItem`):** Unified across Left Navigation, CH34x Register List, and Protocol Script List. Subtly rounded (`radius-md: 6px`), consistent horizontal padding (`10px–12px`), `accent-subtle` fill + `accent-primary` foreground when selected, **no solid outer border stroke**.
- **Status Badges (`DsBadge` / `DsTag`):** Gently rounded (`radius-sm: 4px`), soft low-saturation tinted background (`status-*-bg` or `accent-subtle`) paired with crisp high-contrast foreground text (e.g., `R` in warning tint, `RW` in info tint).
- **Toggle Pills (`DsTogglePill`):** Interactive option switches (e.g., Text / Protocol Frame / No EOL / Loop in the send composer). Active state renders `accent-subtle` fill + 1px `accent-primary` (at 40% alpha) border + `accent-primary` text; inactive state renders transparent/subtle fill + `text-secondary` with `bg-hover` on hover.
- **Active Split-Pane Focus:** Multi-pane workspaces (e.g., side-by-side serial sessions) clearly indicate the active pane with a crisp `2px` `accent-primary` top highlight bar and active header typography, while inactive panes recede with `border-subtle`.
- **Empty State (`DsEmptyState`):** Unified across all modules: muted line icon (`32px–40px`, `text-muted`), concise title (`text-secondary`), brief guidance hint (`text-muted`), and optional Secondary/Primary action button.

## 5. Layout Principles
- **4px Base Grid:** All padding, gaps, and margins follow multiples of 4px (`4, 8, 12, 16, 20, 24`).
- **Corner Radii:** `radius-sm: 4px` (badges/tags), `radius-md: 6px` (buttons/inputs/dropdowns/selected list rows/toggle pills), `radius-lg: 8px` (floating popovers/dialogs/form parameter groups).
- **Unified Control Height:** Standard interactive controls (buttons, inputs, dropdowns, segmented toggles) share `28px` height (`24px` compact inline, `32px` spacious form).
- **Structural Separation:** Prefer 1px `border-subtle` dividers and `bg-sidebar` vs `bg-panel` contrast over nested rounded cards.
