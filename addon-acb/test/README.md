# Tests

- `UISim/` - headless UI simulator: `lua test/UISim/run.lua [scenario]` (see `UISim/README.md`).
  State logic (who shows, hides, anchors, saves) is verified here, never handed to the
  maintainer as "please check in game". In-game checks are for visuals and engine facts the
  mock cannot model (draw order, hit-testing against native UI, scenes) - see `docs/design.md`.
