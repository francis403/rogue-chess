# Feature plan — random piece pool (deck-based deployment), 2026-11-29

Source: Miro board "TODO: IDEA FOR new Piece POOL" + its "Clarifications 2026-11-29" sticky. Spec: [specs/random-piece-pool.md](specs/random-piece-pool.md). Decisions D78–D87 in [DECISIONS.md](DECISIONS.md).

## Conventions and related code (explored once)
- Godot 4.7, GDScript, tabs, typed vars, `##` doc comments. Pure logic in `scripts/core/` (RefCounted, no nodes); UI in `scripts/ui/` + `scenes/`. Every number lives in `config/*.json` (read via `GameConfig.value/data`), never hard-coded.
- `RunSession` (`scripts/core/run/run_session.gd`) is the run state machine and the one source of rules for the UI and the sim bot. Actions return `{"ok", "error"}` (`_ok()`/`_fail()`), check the phase with `_phase_error()`, log with `logger.log_event()`. Randomness only from seeded RNGs.
- The run's **piece deck already exists**: `RunSession.collection` (`Array[PieceData]`), built from `economy.json: starting_collection`, grown by `buy_piece()` in the shop. The card `deck` is a different thing and is untouched. The deploy cost is `PieceData.deploy_cost()` against `match.json: deploy_budget` (12).
- Match setup: `choose_node()` → MATCH_SETUP fixes the opponent and holes; `default_roster()`, `validate_roster()`, `build_match_setup()`; UI in `roster_screen.gd`; bot in `tools/sim/sim_driver.gd`.
- Shop: `_generate_shop()`/`shop_offers()`/`buy_*()`, UI `shop_screen.gd`. Coaching: `_generate_coaching()`/`accept_coaching()`, UI `coaching_screen.gd`. Piece upgrades in `upgrades.json: piece` (one per piece, `PieceData.upgrade`).
- Tests: GUT, `tests/unit/run/` (helper `run_test_helper.gd`), UI-driven `tests/integration/` (driver `ui_helpers/ui_driver.gd`). Tests tweak config by editing the `GameConfig.data()` cache and restoring it in `after_each`.
- Docs to keep in step: `docs/API.md` (RunSession section), `docs/DECISIONS.md`, a spec in `docs/specs/`.

## Tasks
| # | Task | Owner | Depends on | Owned files |
|---|------|-------|------------|-------------|
| T1 | Pool core: config, draw (seeded, weighted, without replacement, guarantee), pool-limited roster/validation, shop "guaranteed" upgrade offer, coaching piece removal, weighting hook, unit tests, API/DECISIONS/spec | PM | – | `config/economy.json`, `config/upgrades.json`, `scripts/core/run/run_session.gd`, `tests/unit/run/test_deploy_pool.gd`, `docs/API.md`, `docs/DECISIONS.md`, `docs/specs/random-piece-pool.md` |
| T2 | UI: setup screen lists only the pool; shop shows the guarantee offer; coaching offers piece removal; integration test of map → match → pool → deploy → win → map | UI implementer | T1 | `scripts/ui/screens/roster_screen.gd`, `shop_screen.gd`, `coaching_screen.gd`, `tests/integration/test_ui_deploy_pool.gd` (+ existing integration tests only if the pool breaks an assumption) |
| T3 | Sim bot + screenshot tool use the pool; bot buys the guarantee and removes pieces at coaching; 100-run sim clean | Sim implementer | T1 | `tools/sim/sim_driver.gd`, `tools/screenshots/take_screenshots.gd` |
| T4 | Independent review of the diff against the criteria below | Reviewer | T1–T3 | none (read only) |

## Acceptance criteria
- A1. At MATCH_SETUP the player gets a pool: the king + N non-king pieces drawn from `collection` without replacement, N = `economy.json: deploy_pool.size` = 8, + 3 with the Deep Bench artifact (≥ 1; changed on request from "deploy points + buffer", so N is no longer above the 12 deploy points). Same seed → same pool.
- A2. Only pool pieces can be deployed (`validate_roster`, `default_roster`, setup UI, sim bot). Deploy costs unchanged; the match plays as before.
- A3. Collection changes (shop buy, coaching removal) show up in later pools.
- A4. A piece with the shop's "guaranteed" upgrade is in every pool while it holds it (even beyond N). Coaching removal takes a piece out of the collection (never the king, never below the minimum).
- A5. One hook, `RunSession.draw_weight(piece)`, combines upgrade and artifact weights from config; default 1.0 (uniform).
- A6. Collection smaller than N → the pool is the whole collection (tested). A pool may lack piece types (tested). Seeded RNG gives deterministic tests.
- A7. All existing tests pass; new tests cover draw, N > points, guarantee, removal, weighting. 100-run sim: 0 failures. Scripted playthrough map → match → pool → deploy → win → map passes.

## Status
| # | Status |
|---|--------|
| T1 | done, reviewed |
| T2 | done, reviewed |
| T3 | done, reviewed |
| T4 | done: 1 review round, 0 blockers; fixed 4 findings (buffer restore in after_each, logger coverage on a real pool, Called Up token badge, removal button disabled at the minimum); left 3 nits (offer state "declined" on removal, literal layout sizes as in `_piece_offers`, `is_guaranteed` keyed on the upgrade id) |

Verification (2026-11-29): GUT 526/526 (baseline 493), 100-run sim exit 0 with 0 failures (291 pools, avg 14.0 pieces + king), UI playthrough `test_ui_deploy_pool` 6/6.

---

# Plan — Chess Roguelike Deckbuilder MVP

Spec: [SPEC.md](SPEC.md) · Assumptions: [DECISIONS.md](DECISIONS.md) · Engine/run API: [API.md](API.md) (written by the engine and run owners)

## Architecture

```
config/*.json              all numbers (PM owns; owners may add keys, never hard-code numbers)
scripts/core/data/         GameConfig, CardData, PieceData           (PM, shared, pure)
scripts/core/match/        rules engine: board, moves, deck, match   (Engine, pure, no nodes)
scripts/core/ai/           MatchAI                                   (AI, pure)
scripts/core/run/          run session, map, shop, coaching, rewards (Run, pure)
scripts/core/meta/         unlocks persistence, run logger           (Run, pure, file I/O only)
scenes/, scripts/ui/       every screen + game feel                  (UI / UX)
tools/sim/                 headless 100-run bot                      (Test engineer)
tests/unit/<area>/         GUT tests per area                        (each owner)
tests/integration/         full-run and cross-module tests           (Test engineer)
```

Key seams (keep them stable; changes must be noted in API.md):
- `ChessMatch.new(setup: Dictionary)` → actions `play(card_index, from, to)`, `redraw()`, `end_turn()`; queries for UI/AI; `result()` when over. Every action returns a list of event dictionaries the UI animates.
- `RunSession` owns the run state machine. It *builds* a match setup (`build_match_setup(roster)`) and *consumes* a match result (`finish_match(result)`); it never runs a match itself, so the UI and the sim bot drive matches the same way.
- `MatchAI.new(side, depth, random_chance, rng).choose_action(match) -> Dictionary` (`{"kind": "play", card_index, from, to}` / `{"kind": "redraw"}` / `{"kind": "end_turn"}`).

## Milestones

| # | Milestone | Owner | Depends on | Status |
|---|-----------|-------|------------|--------|
| M0 | Repo, GUT, config files, data classes, docs | PM | – | done |
| M1a | Rules engine + tests (every match rule, artifacts, Fire, shields, explosions, holes) | Engine agent | M0 | done, reviewed, fixed |
| M1b | Run layer: map, economy, rewards, shop, coaching, roster/budget, unlocks, persistence, logs + tests | Run agent | M0 | done, reviewed, fixed |
| M2a | AI opponent + sim bot + tests | AI agent | M1a | done, reviewed, fixed (king safety D55) |
| M2b | UI: all screens, match screen, game feel | UI agent | M1a, M1b | done, reviewed, fixed |
| M3 | Sim bot (100 runs), UI-driven integration tests, independent review, screenshots of every screen | Test engineer, Reviewer, PM | M2 | done |
| M4 | Fix loop until "Done" passes | owners | M3 | done: 3 review rounds, 0 open findings |

## Verification gate (after each milestone)
1. `godot --headless -s addons/gut/gut_cmdln.gd -gconfig=res://.gutconfig.json` — all green.
2. `godot --headless -s tools/sim/run_sim.gd -- --runs=100` — 0 crashes, 0 illegal states, 0 softlocks.
3. Reviewer (did not write the code) audits against SPEC + DECISIONS.
4. Screenshots of every screen (`tools/screenshots/`) reviewed by the PM.

## Commands
```
GODOT=/Applications/Godot.app/Contents/MacOS/Godot
$GODOT --headless --import                       # refresh class_name cache after adding classes
$GODOT --headless -s addons/gut/gut_cmdln.gd -gconfig=res://.gutconfig.json
$GODOT --headless -s addons/gut/gut_cmdln.gd -gdir=res://tests/unit/match -gexit
```
