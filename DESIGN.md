# Design System: CloveCOM Workbench
**Project ID:** `982161140612655739`
**Stitch Design System:** `assets/d8d7e9a4ed6f43cd85badc93cd7aba8a` (*Precision Embedded Studio*)
**Reference Screen:** `projects/982161140612655739/screens/5235799884f44518a8f3c13ae49f68ee` (CloveCOM - Interface Comm Workbench)

## 1. Visual Theme & Atmosphere
CloveCOM is a modern, minimalist, desktop-first embedded engineering workbench. Its atmosphere is **calm, precise, utilitarian, and low-fatigue**, designed for long debugging sessions across serial/network interfaces, binary tools, CH34x I2C registers, and Lua protocol editors.

- **Flat IDE Split-Pane Architecture:** Rejects heavy drop shadows and inconsistent floating rounded cards. Workspaces are partitioned cleanly using **hairline 1px dividers (`border-subtle`)** and subtle surface luminance steps between chrome (`bg-sidebar`) and active workspaces (`bg-panel`). Lightweight rounded containers (`radius-lg: 8px`) are reserved strictly for form groups, parameter inspection blocks, and floating overlays/dialogs.
- **Multi-Theme Ready (Zero Hardcoded Colors):** Supports dynamic switching between Light, Dark, and System modes across 16 built-in Winc themes (8 light + 8 dark) plus custom JSON themes, with **zero-duration switching** via `FluentTheme` (`InheritedWidget`). Every widget consumes semantic design tokens (`FluentDesignTokens` via `context.fluentTokens` / `context.tokens`) rather than raw Hex/RGB values.
- **Zero-Material Fluent 2 & Native Win11 Mica:** Built directly on pure `flutter/widgets.dart` (`FluentApp` wrapping `WidgetsApp`) with MIT-licensed `fluentui_system_icons` — zero `material_ui` / `flutter/material.dart` dependency. Windows 11 22H2+ renders native system Mica (`clovecom/window_backdrop` DWM channel) under mandatory **Windows Impeller** (`ImpellerSwitch::Enabled`), with safe opaque layered fallback on Windows 10 (retaining 1px window focus/maximize border) and test environments.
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
- **Monospace Font Family:** `MapleMonoCN` (fallback: `Consolas`, `Menlo`, `Courier New`, `Microsoft YaHei`) for hex dumps, register offsets, serial logs, and Lua code.
- **Icon Library:** `fluentui_system_icons` semantic mappings in `lib/shared/fluent/theme/fluent_icons.dart` (`FluentAppIcons`), consistent across Windows 10 and Windows 11.
- **Default Text Isolation:** `fluentText` and `fluentMono` default to `decoration: TextDecoration.none`, and `FluentApp` passes the default `TextStyle` directly to `WidgetsApp(textStyle: ...)`.
- **Scale:**
  - Page / Dialog Title: `15px`–`16px` SemiBold (`w600`)
  - Section Title: `13px` SemiBold (`w600`)
  - Body / Controls / Tabs: `12px` Regular (`w400`) / Medium (`w500`)
  - Captions / Metadata / Group Headers: `11px` Regular (`w400`) / Medium (`w500`)
  - Compact Badges (`R`, `RW`, `HEX`): `10px` SemiBold (`w600`)

## 4. Component Stylings (`lib/shared/fluent/`)
All self-owned components live under `lib/shared/fluent/` and use the `Fluent*` prefix (formerly `Ds*` under `lib/shared/design_system/`). Interactive states (hover / pressed / selected / disabled / focus ring) use outer `MouseRegion` + `FocusableActionDetector` for consistent mouse hover and keyboard accessibility across desktop environments.

- **Root Shell (`FluentApp`):** Pure `WidgetsApp` root providing `FluentTheme`, `DefaultTextStyle`, `IconTheme`, `FluentScrollBehavior`, `ResponsiveScope`, and `FluentToastHost` (see ADR-0003).
- **Top Sub-Navigation (`FluentSubTabBar`):** Single unified sub-tab bar across Toolbox, CH34x Debug, and Protocol Editor. Full-width 36px strip on `bg-panel` with 1px `border-subtle` bottom divider and a 2px `accent-primary` underline indicator on the active tab.
- **Buttons (`FluentButton` / `FluentAction`):** Variants `accent`, `standard`, `subtle`, `hyperlink`, `danger`; unified 28px height (`sm: 24px`, `md: 28px`, `lg: 32px`), `control: 4px` radius:
  - **Accent:** Solid `accentFill` + `accentFillFg` text with 1px beveled bottom stroke (`controlStrokeAccentBottom`).
  - **Standard:** `controlFillDefault` + 1px `controlStrokeDefault` stroke with subtle bottom bevel.
  - **Subtle:** Transparent rest, reveals `bgHover` on hover and `bgActive` on press.
  - **Icon Button (`FluentButton.icon`):** Fixed square (`28x28` or `24x24`), `4px` radius, transparent rest, `bgHover` hover.
- **Text Inputs (`FluentTextBox`):** Pure `EditableText` with `4px` radius, `bgInput` fill, `1px` border, signature `2px` bottom accent focus bar, and Fluent right-click context menu.
- **Menus & Combos (`FluentMenuButton` / `FluentComboBox` / `openFluentContextMenu`):** Independent `OverlayEntry` menus avoiding Windows `ui::AXTree` issues, supporting multi-level submenus, dynamic `entriesBuilder`, `closeOnActivate: false`, non-focus-stealing `Escape` handling, and unified foreground hover/pressed/open/focus overlay states on custom triggers.
- **Dialogs & Toasts (`FluentDialog` / `FluentToast`):** `showFluentDialog` wraps overlays with smoke fill and focus isolation. `showFluentToast` provides bottom-left 3s countdown alerts with deduplication and exception-prefix stripping (ADR-0003; no `SnackBar`).
- **Selectable List Items (`FluentListItem`):** Unified across Left Navigation, CH34x Register List, and Protocol Script List. Subtly rounded (`radius-md: 6px`), consistent horizontal padding (`10px–12px`), and signature `3x16` rounded `accent-primary` left indicator bar when selected.
- **Status Badges (`FluentTag`):** Gently rounded (`radius-sm: 4px`), soft low-saturation tinted background (`status-*-bg` or `accent-subtle`) paired with crisp high-contrast foreground text (e.g., `R` in warning tint, `RW` in info tint).
- **Toggle Pills (`FluentTogglePill`):** Interactive option switches (e.g., Text / Protocol Frame / No EOL / Loop). Active state renders `accent-subtle` fill + 1px `accentBorder` + `accent-primary` text with hover/pressed/focus feedback.
- **Active Split-Pane Focus:** Multi-pane workspaces (e.g., side-by-side serial sessions) clearly indicate the active pane with a crisp `2px` `accent-primary` top highlight bar and active header typography, while inactive panes recede with `border-subtle`.
- **Empty State (`FluentEmptyState`):** Unified across all modules: muted line icon (`32px–40px`, `text-muted`), concise title (`text-secondary`), brief guidance hint (`text-muted`), and optional action button.

## 5. Layout Principles
- **4px Base Grid:** All padding, gaps, and margins follow multiples of 4px (`4, 8, 12, 16, 20, 24`).
- **Corner Radii (`FluentRadius`):** `sm: 4px` (badges/tags), `control: 4px` (buttons/inputs/comboboxes/checkboxes), `md: 6px` (selected list rows/toggle pills), `overlay: 8px` (floating popovers/dialogs/cards), `full: 999px` (pills/dots).
- **Unified Control Height (`FluentControlHeight`):** `sm: 24px`, `md: 28px`, `lg: 32px`, `bar: 36px`.
- **Structural Separation:** Prefer 1px `border-subtle` dividers and `bg-sidebar` vs `bg-panel` contrast over nested rounded cards.
