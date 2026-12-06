# AGENTS.md

This file provides guidance to AI coding agents when working with code in this repository.

## Project Overview

Add Custom Backdrops (ACB) is an Elder Scrolls Online (ESO) addon: the player places solid
colour rectangles ("blocks") that render UNDER the game's HUD, so faint UI elements get a
readable background. Blocks are created from `/acb add` or the settings menu, moved and
resized through a hover panel (a CraftStore-style backing window around the block), coloured
with the settings menu's colour picker and an alpha slider, and saved automatically
(account-wide).

- Design contract, verification spikes and the phased plan: `docs/design.md` (read first).
- Handoff for the implementation session (current phase, next steps, working rules): read
  `docs/handoff_prompt.md` right after this file.

## Layout

- `AddCustomBackdrops/` - the addon folder (what ships)
  - `AddCustomBackdrops.txt` - manifest, the truth for load order:
    `ACB.lua` -> `i18n/en.lua` -> `i18n/$(language).lua`
  - `ACB.lua` - the whole addon; the sections, in load order, are listed at the top of the file.
    The only intended Lua global is `_G.ACB`. Named controls are engine-registered globals by nature - prefix
    every control name with `ACB` (children via `"$(parent)Suffix"`) so they stay namespaced.
  - `i18n/` - language packs: `put(englishText, translation)`; English is the base pack, the
    client-language pack overrides it; every user-facing string in the code is its English key.
- `docs/` - `design.md` and `handoff_prompt.md` are tracked; everything else under `docs/` is
  ignored (local notes).
- `test/UISim/` - headless UI simulator (real sources + mock ESO UI/engine).

## Build Commands

There is no Gradle wrapper; use the system `gradle` command. Never pipe gradle output through
tail/head/cat on Windows (the daemon inherits the pipe and the command hangs) - redirect to a
file instead.

```bash
gradle distZip        # build the distribution zip (version = first line of changelog)
gradle installToLive  # install to the ESO Live addons dir (needs ESO_LIVE_ADDONS_DIR in gradle.properties)
gradle installToPTS   # install to the ESO PTS addons dir
gradle upload         # upload to esoui.com - refuses until ext.addonId in build.gradle is set
```

`gradle.properties` lives at user level (`~/.gradle/gradle.properties`): `ESO_LIVE_ADDONS_DIR`,
`ESO_PTS_ADDONS_DIR`, `com.esoui.apiToken`.

MEASURED 2025-12-06: from this machine the esoui API (`api.esoui.com`, used by `addonInfo`,
`updateChangelog`, `upload`) answers curl with Cloudflare's "Just a moment" challenge page, and the gradle
task still reports SUCCESS - the request did NOT go through. Do not trust the exit code; check the log for
`<!DOCTYPE html>` / `Just a moment`. Until that changes, the esoui page (description, changelog) is
maintained through the website forms; the draft lives in `docs/esoui_description.txt`.

## Type check

Headless LuaLS (reads `.luarc.json`: ESO API defs + esoui source). Run after every edit batch,
before handing over; the baseline is 0 problems - keep it there. `luac -p` is not a substitute
(it cannot see a non-existent API name):

```
"$HOME/AppData/Local/nvim-data/mason/packages/lua-language-server/bin/lua-language-server.exe" --check=. --configpath=.luarc.json --checklevel=Warning --logpath=build/lslog --metapath=build/lsmeta > build/lscheck.txt 2>&1
```

(~20s warm; strip ANSI with `sed -E 's/\x1b\[[0-9;]*[A-Za-z]//g'`). grep/find locate, they never
verify an API name or receiver type - use the checker or the type definitions and say which.

## Simulator

`lua test/UISim/run.lua [scenario]` - loads the real sources against a mock ESO UI/engine
(mock controls, anchors, scenes/fragments, SavedVariables, LibAddonMenu-2.0, slash commands, strict globals: an
undefined global is an error). Run it after every edit batch. Every state-logic fix (who shows,
hides, anchors, saves) ships with a scenario that fails on the previous revision
(`ACB_SIM_SRC=<old addon dir> lua test/UISim/run.lua`). Scenarios live in
`test/UISim/scenarios/*.lua` and use the `H.*` API in `harness.lua`. In-game verification is
reserved for visuals and for engine facts the mock cannot model (draw order, hit-testing against
native UI, scenes) - stop round-tripping state bugs through the maintainer. Extend the mock when
a scenario needs an engine feature it lacks (dialogs, cursor over native UI...). The mock's `GetChild`
mirrors the engine (MEASURED): 1-based, and it never returns a nil-named child.

## Rules

- i18n: every user-facing string goes through `t("English text")`; add the zh translation in
  the same change; the other six packs are stubs (empty = English).
- No `pcall`/`xpcall` anywhere: a known failure condition becomes an explicit guard; an unknown
  one stays unguarded so the error surfaces with its stack.
- Engine/UI behaviour is measured, never modelled: take the dump/screenshot and MEASURE before
  theorising (positions, sizes, what moved and by how much); design experiments that change one
  variable. Quote the user's observation back verbatim before building on it.
- Evidence discipline for anything public (changelog, esoui replies): tag every conclusion
  MEASURED / DOCUMENTED / INFERRED; only the first two may be written as fact.
- State ownership: every place we override or fight native UI state needs a written contract -
  what we change, when the native system re-applies it, when we re-assert, when we stand down.
  A state that needs constant re-assertion is a design smell; the fix is structural.
- Lua 5.1: no `\x` escapes; never use `#`/numeric-for on non-sequential tables.
- Indices are 1-based throughout the Lua ecosystem, including ESO's `Control:GetChild(i)` (ZOS iterates
  `for i = 1, control:GetNumChildren()`). 0 is never a valid index. A nil at index 1 means the child does
  not exist - check `GetNumChildren()` before theorising about the base, and never label such a guess
  MEASURED. (Burned: the S1 spike was written with `GetChild(0)`; the owner had to correct it twice.)
  Name every child you must look up (or keep its Lua reference): a child made with `c:CreateControl(nil, ...)`
  was visible but `GetChild(1)` returned nil in-game, while `c:CreateControl('_bd', ...)` was found at
  index 1 (MEASURED 2026-12-06).
  Control naming follows ZOS (`zo_charactercreatebucket_keyboard.lua:114`): `parent:CreateControl("$(parent)Suffix", CT_...)`
  resolves to `<ParentName>Suffix`, which is also its global name - reference it by that name or by the Lua
  reference, never by index. A nil-named child counts in `GetNumChildren()` but `GetChild` cannot return it
  (MEASURED 2026-12-06). A bare name registers as a bare global (`c:CreateControl('_bd', ...)` → `_G._bd`,
  `d(_bd)` prints it - MEASURED 2026-12-06), so children always go through `$(parent)`.
- SavedVariables: a structure/version change resets user data - ship a migration routine or do
  not change it.
- Release compliance (esoui.com): `## DependsOn` uses `>=` with the library's `## AddOnVersion`
  integer; no global leakage (grep top-level assignments before release); credits for borrowed
  code OR ideas go into the esoui description; AI use is disclosed there too; changelog goes to
  the esoui Changelog tab (via `gradle upload`), newest first; zip only, no executables, no
  nested zips; unfiltered high-frequency events are flagged (use `AddFilterForEvent`).
- Scale semantics (measured in ADR, applies here too): child controls inherit the parent's
  scale; `GetDimensions/GetWidth/GetHeight` return scale-INCLUDED values; anchor offsets inside
  a scaled parent scale with it. Normalise with `dims / GetScale()` before mixing units.
- Draw triples: pin EVERY control we create with `lowest()` (DL_BACKGROUND, DT_LOW, 0). MEASURED
  2026-12-06 (`/acb debug`): a never-set CT_CONTROL reads 1/0/0, and a never-set backdrop reading
  0/0/0 still rendered ABOVE another addon's 0/0/0 frames - an unset control renders at its
  parent's effective triple; `GetDraw*` reports 0 for "unset". S1 passed only because the chat
  window sits higher (1/1/30). The simulator's CT_CONTROL defaults to layer 1 for the same reason.
- GuiRoot child order: the engine puts a top-level window back at its CREATION position as soon as
  the window is CLICKED (hover and SetDraw* do nothing - MEASURED 2026-12-06: #1 after load, #58 after
  the first click on a block). `InsertChildBefore` is therefore not a one-time placement: re-assert
  it right after our own clicks (`l.ensureFirst()` in zone mouse-up / button clicks) and once per
  hud show. The simulator models the rule (`mock/control.lua` M.normalizeTop).
- Method receivers: `CreateControlFromVirtual` exists on WindowManager only (defs `_widgets.lua`),
  NOT on Control (burned: the editor's first open errored after creating its window, the second hit
  "Duplicate name"). Untyped control values mean LuaLS will not catch a wrong receiver - check the
  defs for the receiver before calling a method on a control, and keep the mock free of methods the
  engine lacks.
- Anchor semantics (MEASURED 2026-12-06, in-game probes): every `SetAnchor` constrains BOTH axes -
  explicitly on the axes its point names, implicitly CENTRED on the others (ZOS idiom:
  `thumb:SetAnchor(LEFT, color, LEFT, 4, 0)` is vertically centred). Two single-axis anchors on one
  control fight: the later one's implicit centring overrides the earlier one's edge (a LEFT -200 +
  TOP 600 probe landed at x = centre). Use ONE combined-point anchor per control (`TOPLEFT`, `RIGHT`,
  `CENTER`, ...) with both offsets, or a fill pair (`TOPLEFT` + `BOTTOMRIGHT`). The simulator's
  `resolveRect` models exactly this; `scenarios/p2_core.lua` locks it to the measured numbers.
- Chat output timing: never print inside the PLAYER_ACTIVATED dispatch - the chat system creates
  its containers in its own handler and the router drops earlier messages. Defer one frame with
  `zo_callLater(fn, 0)` (LUIE: `ChatOutput:OnChatSystemPlayerActivatedDeferred`).
- Custom fields on controls: never reuse names the mock (or any API) gives a meaning - `alpha`,
  `hidden`, `scale`, `handlers`, `text`... The simulator's Control stores `alpha` as a value, so a
  button stored as `handle.alpha` crashed `GetAlpha()` (burned). Prefix intent: `btnAlpha`, `fadeIn`.
- Mouse tracking: ESO controls have no OnMouseMove (esoui never uses it) and a control's OnMouseExit
  fires when the mouse moves onto its child. Prefer event-driven hover: transparent mouse-enabled
  zone children with OnMouseEnter (cursor + show) / OnMouseExit (check `GetUIMousePosition()` against
  the parent rect; still inside = sibling's enter follows). OnUpdate only while a button is held
  (drag), never for hover (owner's rule; burned: a hover tick, a stuck cursor, a vanishing handle).
- Overlapping controls: never decide "the mouse left me" from geometry alone (the mouse can be
  inside my rect and over ANOTHER control that overlaps it). Keep an invariant instead - at most one
  handle shown; a new hover hides the previous one (burned: the first block's handle stayed when the
  mouse crossed an overlap into the second block).
