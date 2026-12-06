# UISim - headless UI simulator

`lua test/UISim/run.lua [scenario ...]` loads the REAL addon sources (manifest order, tokens
substituted) against a mock ESO UI/engine and runs every scenario in `scenarios/` (or the named
ones). Exit code = number of failures. Run it after every edit batch.

- `harness.lua` - `H.*` API: `H.reset(opts)` rebuilds the world and reloads the addon
  (`persistSV = true` keeps saved variables across the reload, `w`/`h`/`uiScale` set the screen),
  `H.slash("/acb", "add")`, `H.menu(namePart)` / `H.menuSet(opt, value)` drive the LibAddonMenu-2.0
  mock, `H.ctrl/H.rect/H.anchor/H.localDims/H.hidden/H.onScreen` query controls, `H.sv()` is the
  saved-variables table, `H.expect.eq/ne/near/truthy/falsy` assert, `H.test(name, fn)` registers.
- `mock/control.lua` - controls (anchors, dims, scale, handlers, hidden, draw triple,
  `InsertChildBefore`), strict name registry; `mock/engine.lua` - events, ticks, timers,
  SavedVariables, LibAddonMenu-2.0 capture, slash commands, chat capture (`M.chat`), strict
  globals (an undefined global is an error). `mock/esoui_constants.lua` - anchor bitmasks and the
  few constants the generated defs leave nil.
- Real constants/events come from the LuaLS definitions (`ACB_SIM_DEFS`, default
  `C:/Users/Cloudor/git/eso-addons/luals-defs/esoapi/`); value-less constants get pseudo codes.
- `ACB_SIM_SRC=<addon dir>` runs the same scenarios against another revision - every state-logic
  fix ships with a scenario that fails there and passes here.

Known limits: no draw order, no textures, no hit-testing between overlapping controls, no
scenes (yet - extend the mock when a scenario needs them, and record the engine facts the mock
cannot model in `docs/design.md`).
