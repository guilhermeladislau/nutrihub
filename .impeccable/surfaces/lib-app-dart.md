---
version: 1
slug: "lib-app-dart"
primary_target: "lib/app.dart"
related_targets: ["lib/features/foundation_home/presentation/screens/foundation_home_screen.dart","lib/features/auth_privacy/presentation/screens/auth_screen.dart"]
---

# NutriHub App Shell & Core Surfaces

- **Scope:** Redesigned adaptive Flutter frontend (`/auth`, `/consent`, `/home`, `/ranks`, `/privacy`) + Flutter Web (Drift WASM) inspection target.
- **Mode:** Operate
- **Platform:** adaptive (Android, iOS, Linux, Flutter Web)
- **Key constraints:** Preserve all existing widget `Key(...)`s and visible test copy (`Olá, ...`, `Pendentes na fila: ...`, `Pão de queijo e Açaí com banana`, `consent_accept_button` as `FilledButton`); strictly non-punitive color semantics (no red for nutrition/offline states).

## Direction contract

THESIS: NutriHub treats daily Brazilian nutrition logging and 9-Rank progression as a precision concourse arrival board — immediate at arm's length in a bright kitchen or dim gym, zero calorie guilt, and <2ms offline SQLite feedback instead of generic pastel wellness cards.

OWN-WORLD: Concourse Slate (Dark default `#14171A` ground, `#1C2026` ruled panels, `#101215` recessed split-flap cells, `#2E3640` hairline steel rules, `#F5F4EF` chalk ink) paired with Daylight Aluminium (`#ECEBE6` ground, `#F7F6F2` panels, `#E2E0D8` recessed cells, `#15181C` ink); `BarlowCondensed` tabular numerals + `Barlow` UI body; emerald (`#10B981` / `#047857`) balanced lamps and amber (`#F59E0B` / `#B45309`) pending/focus lamps.

STORY: The user opens the app (even in airplane mode), authenticates/consents cleanly once, reads today's live macro balance and Rank `1–1000` plate in one glance, taps one button or searches TBCA without accents to log Brazilian meals in `<2ms`, and inspects LGPD portability or sync state without debug clutter blocking the task.

FIRST VIEWPORT: Adaptive shell (`NavigationBar` on phones <720px, left `NavigationRail` on tablet/web >=720px); `/home` leads with `Olá, <nome>` + tabular Rank Plate + theme toggle, compact `SyncStatusBanner` strip, the `SplitFlapMetricBoard` signature move (4 live ruled rows: Energia, Proteína, Carboidratos, Gordura/Fibras with hinged `SplitFlapCell` counters), primary Brazilian quick-log button + FTS5 search & live meal log below, and a collapsed technical diagnostics drawer at the bottom.

FORM: Painel Tabular de Embarque (`signals-instruments-split-flap-concourse`), chosen challenger from the direction roll (`seed:ccb3287360c3b1f2`), built code-led in `operate` mode using native Material 3 controls styled through theme tokens plus custom `SplitFlapCell` / `SplitFlapMetricBoard` widgets.

FINISH: unreviewed and undocumented is unfinished; this build ends with the finish review, the verdict, DESIGN.md, and every shipping raster carrying its provenance
