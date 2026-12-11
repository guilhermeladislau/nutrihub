---
name: "NutriHub"
description: "Painel tabular offline-first de nutrição brasileira e progressão em 9 Ranks com comunicação não-punitiva."
world: "signals-instruments-split-flap-concourse"
colors:
  concourse-amber: "#F59E0B"
  concourse-amber-light: "#92400E"
  on-amber-ink: "#14171A"
  balanced-emerald: "#10B981"
  balanced-emerald-light: "#065F46"
  hydration-cyan: "#38BDF8"
  hydration-cyan-light: "#075985"
  streak-violet: "#A78BFA"
  streak-violet-light: "#5B21B6"
  concourse-slate: "#14171A"
  panel-graphite: "#1C2026"
  recessed-flap: "#101215"
  flap-top-dark: "#191D23"
  flap-bottom-dark: "#0E1115"
  elevated-slate: "#242A32"
  steel-rule: "#2E3640"
  steel-rule-strong: "#424D5B"
  chalk-ink: "#F5F4EF"
  slate-muted: "#9AA4B2"
  daylight-aluminium: "#ECEBE6"
  light-panel: "#F7F6F2"
  light-recessed: "#E2E0D8"
  flap-top-light: "#ECEAE2"
  flap-bottom-light: "#DDDAD0"
  light-rule: "#CFCBC0"
  light-rule-strong: "#9E998C"
  light-ink: "#15181C"
  light-muted: "#4B535E"
  destructive-red: "#DC2626"
typography:
  display:
    fontFamily: "BarlowCondensed, Barlow, sans-serif"
    fontSize: "24px"
    fontWeight: 700
    lineHeight: 1
    letterSpacing: "0.4px"
    fontFeature: "tnum"
  headline:
    fontFamily: "BarlowCondensed, Barlow, sans-serif"
    fontSize: "22px"
    fontWeight: 700
    lineHeight: 1.2
    letterSpacing: "0.4px"
    fontFeature: "tnum"
  title:
    fontFamily: "BarlowCondensed, Barlow, sans-serif"
    fontSize: "17px"
    fontWeight: 700
    lineHeight: 1.25
    letterSpacing: "0.9px"
    fontFeature: "tnum"
  body:
    fontFamily: "Barlow, sans-serif"
    fontSize: "14px"
    fontWeight: 400
    lineHeight: 1.45
    letterSpacing: "0em"
  label:
    fontFamily: "Barlow, sans-serif"
    fontSize: "12px"
    fontWeight: 600
    lineHeight: 1.3
    letterSpacing: "0.02em"
    fontFeature: "tnum"
rounded:
  lamp: "2px"
  badge: "6px"
  control: "8px"
  panel: "10px"
spacing:
  xs: "6px"
  sm: "10px"
  md: "14px"
  lg: "16px"
  xl: "20px"
components:
  button-primary:
    backgroundColor: "{colors.concourse-amber}"
    textColor: "{colors.on-amber-ink}"
    typography: "{typography.body}"
    rounded: "{rounded.control}"
    height: "48px"
    padding: "12px 16px"
  button-secondary:
    backgroundColor: "{colors.panel-graphite}"
    textColor: "{colors.concourse-amber}"
    typography: "{typography.body}"
    rounded: "{rounded.control}"
    height: "48px"
    padding: "12px 16px"
  input-field:
    backgroundColor: "{colors.recessed-flap}"
    textColor: "{colors.chalk-ink}"
    typography: "{typography.body}"
    rounded: "{rounded.control}"
    padding: "14px 14px"
  concourse-panel:
    backgroundColor: "{colors.panel-graphite}"
    textColor: "{colors.chalk-ink}"
    rounded: "{rounded.panel}"
    padding: "16px"
  split-flap-cell:
    backgroundColor: "{colors.recessed-flap}"
    textColor: "{colors.chalk-ink}"
    typography: "{typography.display}"
    rounded: "{rounded.badge}"
    padding: "6px 10px"
  rank-plate:
    backgroundColor: "{colors.recessed-flap}"
    textColor: "{colors.chalk-ink}"
    typography: "{typography.title}"
    rounded: "{rounded.badge}"
    padding: "6px 10px"
---

# Design System: NutriHub

## Overview

**Creative North Star: "The Concourse Nutrition Board"**

NutriHub treats everyday Brazilian nutrition logging and 9-Rank progression with the legibility of a station departure board: high-contrast matte surfaces, hairline steel dividers, and tabular split-flap numeric cells designed to be read at arm's length in a dim gym or a bright kitchen counter.

The dark **Concourse Slate** theme ships as the primary experience, paired with a first-class **Daylight Aluminium** light theme accessible from any top bar or navigation rail. Both appearances avoid soft drop-shadow cards, decorative gradients, and guilt-inducing red alerts on calories or offline queues.

**Key Characteristics:**
- Ruled `1px` matte panels (`ConcoursePanel`) with zero drop shadows and tight `6px`–`10px` structural radii.
- Hinged `SplitFlapCell` counters in condensed tabular numerals (`BarlowCondensed`) paired with `Barlow` UI copy.
- Strictly non-punitive signal lamps (`SignalLamp`) using emerald for balanced/online states and concourse amber for active prompts or pending sync items.
- Adaptive navigation switching seamlessly between a compact bottom `NavigationBar` (`< 720px`) and an extended left `NavigationRail` (`>= 720px`).

## Colors

A disciplined neutral-first palette anchored by matte graphite and warm daylight aluminium, with saturated emerald, amber, and cyan reserved strictly for primary actions and real state lamps.

### Primary
- **Concourse Amber** (`concourse-amber`, `#F59E0B` dark / `concourse-amber-light`, `#92400E` light): Primary filled action buttons, active navigation highlights, focused input borders, and gentle adjustment or pending-queue lamps.
- **On-Amber Charcoal Ink** (`on-amber-ink`, `#14171A`): High-contrast dark ink over `concourse-amber` buttons in dark mode; pure white serves the same role over `concourse-amber-light` in light mode.

### Secondary
- **Balanced Emerald** (`balanced-emerald`, `#10B981` dark / `balanced-emerald-light`, `#065F46` light): Online connectivity lamps, on-pace macro status pills, local SQLite latency confirmation, and positive LGPD consent state indicators.

### Tertiary
- **Hydration Cyan** (`hydration-cyan`, `#38BDF8` dark / `hydration-cyan-light`, `#075985` light): Secondary macro/hydration tracking indicators and clinical notice lamps.
- **Streak Violet** (`streak-violet`, `#A78BFA` dark / `streak-violet-light`, `#5B21B6` light): Reserved for high-tier progression highlights (`Campeão` tier and streak indicators).
- **Destructive Red** (`destructive-red`, `#DC2626`): Strictly reserved for irreversible account and local-data deletion (`delete_account_button` and confirmation dialog) plus form validation errors.

### Neutral
- **Concourse Slate & Daylight Aluminium Grounds** (`concourse-slate` `#14171A` dark / `daylight-aluminium` `#ECEBE6` light): Scaffold backgrounds across all routes.
- **Panel Surfaces** (`panel-graphite` `#1C2026` dark / `light-panel` `#F7F6F2` light): Primary ruled panel backgrounds (`ConcoursePanel`).
- **Recessed Flap Cells** (`recessed-flap` `#101215` dark / `light-recessed` `#E2E0D8` light): Recessed cavities for `SplitFlapCell`, `RankBadge`, inputs, and key-value status rows.
- **Hairline Steel Rules** (`steel-rule` `#2E3640` / `steel-rule-strong` `#424D5B` dark; `light-rule` `#CFCBC0` / `light-rule-strong` `#9E998C` light): `1px` borders and horizontal/vertical dividers separating sections and rows.
- **Primary & Secondary Ink** (`chalk-ink` `#F5F4EF` & `slate-muted` `#9AA4B2` dark; `light-ink` `#15181C` & `light-muted` `#4B535E` light).

### Named Rules
**The Non-Punitive Signal Rule.** Never apply red (`#DC2626`) to calorie totals, macro deficits/surpluses, or offline sync queues. Balanced states use emerald; pending or adjustment states use amber; destructive red appears only on irreversible account deletion.

**The Single-Line Lamp Rule.** Saturated accent hues live inside `8px`/`6px` `SignalLamp` squares, primary `FilledButton` CTAs, and active tab indicators—never across idle background cards.

## Typography

**Display Font:** `BarlowCondensed` (bundled static weights `600`, `700`)
**Body Font:** `Barlow` (bundled static weights `400`, `500`, `600`, `700`)
**Label/Tabular Font:** `BarlowCondensed` with `FontFeature.tabularFigures()`

**Character:** Condensed industrial numerals give calorie counts, macro targets, sync counts, and rank intervals unmistakable scannability without stealing horizontal width on `390px` screens, while clean `Barlow` handles forms, consent terms, and Brazilian meal notes effortlessly.

### Hierarchy
- **Display** (`700`, `22px–24px`, `lineHeight: 1.0`, `tnum`): Split-flap cell numbers (`840 KCAL`, `360 / 1000`) and auth brand heading.
- **Headline** (`700`, `22px`, `lineHeight: 1.2`): AppBar screen titles (`Olá, ...`, `Sistema de 9 Ranks`, `Privacidade & LGPD`) and modal headers.
- **Title** (`700`, `17px`, `letterSpacing: 0.9px`, uppercase): Section panel headers inside `ConcourseSectionHeader` (`QUADRO DO DIA`, `REGISTRO RÁPIDO`).
- **Body** (`400–600`, `14px`, `lineHeight: 1.45`): Meal titles, LGPD policy bullets, form field values, and helper copy.
- **Label** (`600`, `11px–13px`, `tnum`): Column headers (`INDICADOR`, `REGISTRO`, `REFERÊNCIA`), timestamps, latency telemetry, and status pills.

### Named Rules
**The Tabular Figures Rule.** All numeric metrics, timestamps, FTS5 latencies, and rank boundaries enforce `FontFeature.tabularFigures()` so updating a meal never causes horizontal layout jitter.

## Layout

NutriHub uses an adaptive structural shell (`AppShellScreen`):
- **Compact (`< 720px`):** Full-width body with a `68px` bottom `NavigationBar` separated by a `1px` top hairline rule (`Hoje`, `Diário`, `Metas`, `Corpo`, `Privacidade`), `16px` outer screen padding, and `14px` vertical spacing between panels.
- **Expanded (`>= 720px`):** Persistent left `NavigationRail` (`80px` compact, `216px` extended at `>= 1040px`) on `railSurface` separated by a `1px` `VerticalDivider`. `/home` switches to an asymmetric two-column workspace at `>= 900px` (`flex: 5` for the calorie ring + `Refeições de Hoje` on the left; `flex: 6` for `SplitFlapMetricBoard`, `Média do Período`, `Constância`, and collapsed technical diagnostics on the right), capped at `1180px` max width. On compact widths the order is ring → macros → meals → period → constância → diagnostics. `/diary` caps its column at `820px`.
- **Auth & Focused Flows:** `/auth` scales from a centered single column (`<= 480px`) to a balanced two-column arrival layout (`>= 840px`, max `940px`).

## Elevation & Depth

Zero drop shadows (`elevation: 0` across `CardThemeData`, `AppBarTheme`, and `NavigationBarThemeData`). Depth is strictly recessed and tonal:
- Level 0: Scaffold ground (`#14171A` / `#ECEBE6`).
- Level +1: Ruled `ConcoursePanel` (`#1C2026` / `#F7F6F2`) enclosed by a crisp `1px` `ruleColor` border.
- Level -1 (Recessed): Cavity containers (`#101215` / `#E2E0D8`) bordered by `strongRuleColor` with an optional `1px` horizontal center hinge line (`hingeLine`) for `SplitFlapCell`.

### Named Rules
**The Zero-Shadow Rule.** Never add `BoxShadow` or blurred glow halos to panels or badges; convey hierarchy strictly via recessed cavity contrast and `1px` hairline rules.

## Shapes

Technical, tightly controlled radii across the whole system:
- `2px`: Square `SignalLamp` indicators and hairline progress bars (`LinearProgressIndicator`).
- `6px`: `SplitFlapCell`, `RankBadge`, status metric pills, and timestamp chips.
- `8px`: Buttons (`FilledButton`, `OutlinedButton`), inputs, `SegmentedButton`, and theme toggle buttons.
- `10px`: Major `ConcoursePanel` containers.

## Components

Every component inherits `ConcourseThemeTokens` via `ThemeExtension` and exposes clear default, disabled, active, and reduced-motion states.

### Buttons
- **Shape:** `8px` radius, `48dp` minimum height (`minimumSize: Size(0, 48)`).
- **Primary (`FilledButton`):** Solid `concourse-amber` (`#F59E0B` dark / `#92400E` light) with `on-amber-ink` (`#14171A`) or white text, `700` weight. Disabled state falls back to standard Material muted container (`consent_accept_button` before checkboxes are checked).
- **Secondary (`OutlinedButton`):** Transparent background, `1px` `strongRuleColor` border, `600` weight text.
- **Segmented Controls:** `recessedCell` unselected fill, `primaryContainer` selected highlight with `1px` border.

### Cards / Containers
- **Corner Style:** `10px` radius (`ConcoursePanel`).
- **Material & Border:** Wraps content in `Material` (`clipBehavior: Clip.antiAlias`) with `1px` `ruleColor` `RoundedRectangleBorder` so inner `CheckboxListTile`, `SwitchListTile`, and `ExpansionTile` ripples render cleanly.
- **Internal Padding:** `16px` (`14px` on compact `SyncStatusBanner`).

### Inputs / Fields
- **Style:** `recessedCell` fill (`#101215` / `#E2E0D8`), `1px` `ruleColor` enabled border, `8px` radius, `14px` padding.
- **Focus:** `1.5px` `colorScheme.primary` amber border (`#F59E0B` / `#92400E`).

### Navigation
- **Mobile (`< 720px`):** 5-destination `NavigationBar` (`Hoje`, `Diário`, `Metas`, `Corpo`, `Privacidade`); the ranks ladder opens from the Home Constância panel with `primaryContainer` indicator pill and crisp `1px` top border.
- **Tablet / Web (`>= 720px`):** Left `NavigationRail` on `railSurface` with NutriHub emblem + `OFFLINE-FIRST` lamp and bottom theme switcher.

### Calorie Ring (`CalorieRingPanel`)
- **Behavior:** `196px` ring with a `16px` butt-capped stroke over a `recessedCell` track and a `1px` outer `ruleColor` hairline. The center shows the remaining kcal in tabular figures (`RESTANTES`), or `+N` with `ACIMA DA META` once the goal is passed. Overflow beyond 100% draws as a thin `4px` inner second lap in `signalAmber`.
- **Status colors:** `strongRuleColor` em aberto, `signalCyan` em andamento, `signalEmerald` equilibrado (±10%), `signalAmber` acima. Never red; above-goal days show a neutral line about the weekly average.
- **Macro pills on the board:** short labels (`EM ABERTO`, `NO RITMO`, `EQUILIBRADO`, `ACIMA`) so they fit the `REFERÊNCIA` column at `390px`.

### Diary (`DiaryScreen`, `AddFoodScreen`)
- **Week strip:** 7 day cells (`SEG`…`DOM` condensed header + tabular day number), `primaryContainer` fill for the selected day, `primary` border for today, and a `5px` `signalEmerald` lamp on days with entries.
- **Meal cards:** `ConcoursePanel` per enabled slot with uppercase condensed name, `N itens · X kcal` summary, an outlined add button and an overflow menu; entry rows are separated by `1px` rules with kcal in tabular figures and an amber lamp for estimated entries.
- **Tray:** bottom bar with removable `InputChip`s, `N itens · X kcal` plus `em <refeição>`, and a single `Salvar` filled button.

### Voice Logging (`VoiceCaptureSheet`, `VoiceConfirmScreen`)
- **Capture sheet:** opens on the root navigator (covers the shell bar). A `92px` circular mic on `recessedCell` with a `2px` `strongRuleColor` ring; while recording it grows to `104px`, fills with `primary` and shows a stop glyph, an amber lamp and a tabular `0:07` timer. Label below in condensed header (`Segure para falar` / `Solte para enviar`). Errors and the AI-consent request appear as a recessed note with an amber lamp, never red. A hairline `ou digite` divider leads to the text field that works offline.
- **Confirm screen:** slot dropdown + day `ActionChip` header, italic transcript, then one `ConcoursePanel` per item: food name (bold) + kcal in tabular figures, `Você disse: “…”`, status badges (amber `Quantidade estimada — confira` / `Não encontrado no banco`, emerald `Como da última vez`), `ChoiceChip` alternatives for 1-tap preparation swaps, and a −/portion/+ row with a tune button for the full portion sheet. Bottom bar mirrors the diary tray: `N itens · X kcal`, P/C/G line, single `Salvar`.

### Body Tracking (`BodyScreen`)
- **Headline:** three `SplitFlapCell`s (Tendência in `primary`, Balança neutral, Ritmo kg/sem colored by goal: emerald on track, amber too fast or wrong way, cyan when moving while maintaining) plus a lamp + one-line reading. No red, even for gains during a cut.
- **Trend chart:** scale weigh-ins as small `onSurfaceVariant` dots, the 7-day EMA as a `3px` curved `primary` line, hairline horizontal grid only, tabular axis labels; `ChoiceChip` range filters above it. Fewer than 2 weigh-ins shows a plain hint instead of an empty chart.
- **Measurements:** two date dropdowns (antes → depois) and rows of site · before · after · delta in tabular figures; deltas in `signalCyan` (direction is information, not judgement).
- **Photos:** horizontal strip of `88px` thumbnails (pose + date), pose-guide sheet (segmented Frente/Perfil/Costas + framing tips) before the camera/gallery, and a full-screen before/after with matching pose and per-side date dropdowns.

### Custom Foods (`CustomFoodFormScreen`, `MyFoodsScreen`)
- **Quick fill panel first:** `Foto do rótulo` and `Ditar` outlined buttons side by side (Ditar turns into a filled `Parar` with an amber lamp while recording), then a multi-line "Ou escreva a frase" field with a magic-wand apply button. Progress is a thin `primary` linear bar on `recessedCell`; errors and the AI-consent request are a lamp + sentence (amber, never red) with an inline `Autorizar IA efêmera` text button; after a fill a cyan lamp reads "confira com o rótulo antes de salvar".
- **Form:** three `ConcoursePanel`s (Alimento, Porção, Valores por porção) with 2-column numeric fields and unit suffixes (`g`, `mg`, `kcal`). The energy check is a lamp line (emerald "Bate com o informado" / amber "diferença de N kcal. Confira." + `Usar N`), and a recessed tabular line previews the values per 100 g. Single full-width `Salvar alimento` in the bottom bar.
- **Lists:** "Meus" segment in the add-food screen and `/my-foods` share one panel of rows (name, brand · `fatia (50 g) · 125 kcal` in small tabular figures) under a tonal `Cadastrar alimento` button; search results end with an outlined `Não achou? Cadastrar "…"` (tonal when nothing matched).

### Gamification (`GamificationPanel`, `XpGainBanner`, `ProgressScreen`)
- **Home panel (Constância):** compact `RankBadge` in the header; `NÍVEL` + tabular level and `x/y XP`, an `8px` rounded `primary` bar on `recessedCell`; streak row with an amber flame, tabular day count, one-line hint and two shield glyphs (`signalCyan` filled = available, outlined = empty); `DESAFIOS DE HOJE n/3` with check rows (emerald check when done, thin progress bar while partial, `+20` in tabular figures).
- **XP banner:** slides in above the bottom bar (or at the foot of the content on rail layouts) for ~4 s: emerald lamp, `+N XP` in `primary` tabular figures, one-line reason, `NÍV. N`, and a `6px` bar animating from the previous to the new progress (from 0 after a level-up). Tap opens `/progress`. Light haptic on gain.
- **Celebrations:** level-up and rank-up are modal dialogs with a condensed uppercase kicker, a large `SplitFlapCell` (level) or `RankBadge` (rank) scaling in with `easeOutBack`, one supportive sentence and a single `Continuar` button; heavy haptic. Reduce-motion skips the scale.
- **Copy rule:** progress language only — never shame for missed days or eating; shields and the golden rule are explained in plain pt-BR.

### Split-Flap Metric Board (`SplitFlapMetricBoard` & `SplitFlapCell`)
- **Behavior:** Displays fixed tabular columns (`INDICADOR`, `REGISTRO`, `REFERÊNCIA`). Each `SplitFlapCell` renders a two-half tonal split (`#191D23` over `#0E1115` in dark mode; `#ECEAE2` over `#DDDAD0` in light mode) separated by a `1.5px` horizontal center hinge line (`#060708` / `#8C877A`) and side hinge notches, animating numeric transitions over `180ms` (`Curves.easeOutCubic` + shallow X-axis tilt) and falling back cleanly when reduced motion is active.
- **Dual-Track Macro Progress:** Tracks calories, protein, carbs, and dual-bar fat + fiber progress side-by-side without red punitive alerts.

### Rank Plate Badge (`RankBadge`)
- **Style:** `recessedCell` plate (`6px` radius) framed by a full `1px` border tinted by the active `RankTier` (`Madeira` through `Olímpico` using non-destructive emerald laurel `#15803D` + Olympic gold `#FDE047` at the top tier), a leading square tier icon block (`tier.primaryColor`), uppercase `BarlowCondensed` label, and tabular `1–1000` score chip visible across both compact mobile and expanded viewports.

## Do's and Don'ts

### Do:
- **Do** use `ConcourseThemeTokens.of(context)` and `Theme.of(context).colorScheme` so every screen adapts seamlessly between Concourse Slate (Dark) and Daylight Aluminium (Light).
- **Do** preserve `FontFeature.tabularFigures()` and concise single-line labels inside `SplitFlapMetricBoard` and `RanksShowcaseScreen` rows so `390px` viewports stay truncation-free.
- **Do** wrap `ListTile` / `CheckboxListTile` / `ExpansionTile` children directly inside `Material`-backed `ConcoursePanel` surfaces.

### Don't:
- **Don't** place eyebrows or kickers above screen headings (`craft-floor` refusal) or use `01/02/03` numbering on non-sequential dashboard cards.
- **Don't** paint a one-sided vertical stripe down a rounded box or badge; use a full `1px` border and a leading square emblem instead.
- **Don't** use red (`#DC2626`) for calories, macro imbalances, or offline queue badges—reserve it strictly for irreversible account deletion and form validation errors.
