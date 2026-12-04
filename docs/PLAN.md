# Feature plan — Medieval piece pool + six new piece types, 2026-12-04

Source: Miro board "MVP New Piece Set + Pieces" / "Set 1: Medival" + "Clarifications 2026-12-04". Spec: [specs/medieval-pieces.md](specs/medieval-pieces.md). Decisions D101–D126 in [DECISIONS.md](DECISIONS.md).

## Conventions (explored once)
- Godot 4.7, GDScript, tabs, typed vars, `##` doc comments citing D-numbers, KISS. Pure logic in `scripts/core/` (RefCounted, no nodes); UI in `scripts/ui/` + `scenes/`. Every number in `config/*.json` (`GameConfig.data(name)` / `GameConfig.value(name, key)`); tests edit the config cache and restore it in `after_each`.
- Engine: `ChessMatch` (actions return event dictionaries; errors are `{"type": "error", "reason"}` events), `MoveGenerator` (raw moves, dispatch on piece type), `MatchPiece` (match-only state, `copy()` for AI clones), `MatchSide` (deck piles, energy, score). Every new piece state must survive `clone()`.
- `RunSession` is the one source of rules for UI and sim: `_ok()` / `_fail(msg)`, `_phase_error()`, `logger.log_event()`. Shop upgrades: `upgrades.json: piece.<id>` + `economy.json: shop.upgrade_pool`, filtered by `_upgrades_for()` (`not_for`).
- AI: `MatchAI.choose_action()` / `apply_action()`; the sim bot (`tools/sim/sim_driver.gd`) drives both sides through them and checks invariants (`action_error`, `state_error`).
- Tests: GUT, `tests/unit/<area>/` (helpers `match_helper.gd`, `run_test_helper.gd`), UI-driven `tests/integration/` (`ui_helpers/ui_driver.gd`). Docs to keep in step: `docs/API.md`, `docs/DECISIONS.md`, the spec, README controls.
- Shared config (PM, written before delegation): `pieces.json`, `cards.json`, `upgrades.json`, `economy.json: shop.upgrade_pool`, `piece_pool_options.json: medieval`. Implementers may add keys, never change these numbers.
- Baseline (2026-12-04, before any change): GUT 573/573; 100-run sim seed 1 PASS, 0 failures.

## Tasks
| # | Task | Owner | Depends on | Owned files |
|---|------|-------|------------|-------------|
| E1 | Engine pieces: MatchPiece state, MoveGenerator for the six types, Rock immunity + start bonus, Jester flip, Cat lives, Range +1, unit tests | Engine implementer | – | `scripts/core/match/match_piece.gd`, `move_generator.gd`, `chess_match.gd`, `scripts/core/data/piece_data.gd` (doc only), `tests/unit/match/test_medieval_pieces.gd` (new), `docs/API.md` (ChessMatch section) |
| E2 | Cards and effects: added cards, Mark, Sap, effect plays, redraw rule, Seer preview, unit tests | Cards implementer | E1 | `scripts/core/match/chess_match.gd`, `match_side.gd`, `scripts/core/data/card_data.gd`, `tests/unit/match/test_medieval_cards.gd` (new), `docs/API.md` (ChessMatch section) |
| R1 | Run: Medieval option, `only_for`, extra_cards pools, shop upgrades, opponent `medieval` + map floor 4, unit tests, existing run tests updated | Run implementer | – (parallel with E1/E2) | `scripts/core/run/run_session.gd`, `scripts/core/meta/meta_store.gd` (only if needed), `config/opponents.json`, `config/map.json`, `tests/unit/run/test_medieval_run.gd` (new), existing `tests/unit/run/*`, `docs/API.md` (RunSession section) |
| A1 | AI on both sides + sim: new moves/captures/effects in MatchAI, sim invariants and summary, unit tests | AI implementer | E2, R1 | `scripts/core/ai/match_ai.gd`, `config/ai.json`, `tools/sim/sim_driver.gd`, `tools/sim/run_sim.gd`, `tests/unit/ai/test_match_ai_medieval.gd` (new), `tests/unit/ai/test_match_ai.gd`, `tests/integration/test_sim_smoke.gd`, `docs/API.md` (MatchAI section) |
| U1 | UI: start tile, tokens, cards, Mark targeting, Sap, Seer preview, event text, shop row, integration test, README controls | UI implementer | E2, R1 | `scripts/ui/**`, `scenes/**`, `tests/integration/test_ui_medieval.gd` (new), existing `tests/integration/*` and `tests/unit/ui/*` only where the change breaks them, `tools/screenshots/*` only if broken, `README.md`, `docs/UX_DECISIONS.md` |
| V1 | Independent review of the diff against C1–C10 | Reviewer | E1–U1 | none (read only) |
| PM | Spec, plan, decisions, shared config, verification | PM | – | `docs/specs/medieval-pieces.md`, `docs/PLAN.md`, `docs/DECISIONS.md`, shared config above |

## Acceptance criteria
- C1. Start screen: a Medieval tile (unlocked) is picked with the mouse and with the keyboard (1–4 / arrows + Enter); with any set it starts a run whose collection is the Medieval list and whose deck is Seer, Jester, Bounty Hunter, Cat, Pawn, Rock, Sapper, Move.
- C2. Every piece rule (spec M3–M6, D102–D112) works in `ChessMatch` and has a unit test, including: Cat's start square occupied (by the capturer and by another piece) → lost; Rock next to an attacker (neither can capture; slider blocked; explosion skips it; no check from a Rock); Jester flips (form per turn, both sides, first-turn knight, card fits either form); start bonus per Rock.
- C3. Mark and Sap (M7–M9, M11): cards added at match start (incl. upgrade, both sides), Mark targets/refusals/bonus, Sap penalty/stacking/floor/escape budget, effect plays block redraw; Seer preview shows the top card and disappears when the Seer is captured (and after a reshuffle shows the new top). Unit tests for each.
- C4. Shop: "+1 Mark card" / "+1 Sap card" offered only on an unupgraded Bounty Hunter / Sapper, bought with points into the single upgrade slot, never coached; the next match deck holds 2 Mark / 2 Sap cards. Unit tests.
- C5. Opponent `medieval` fields the new pieces on floor 4; the AI plays and evaluates the new pieces and Mark/Sap on both sides (unit tests; no `MatchAI: legal play rejected` errors in the sim).
- C6. UI: tokens show type, Jester form, Cat lives, Mark, Rock; Mark is played by card → target click (Esc cancels); Sap plays at once; Seer preview appears and disappears; every new event has text; the shop row shows the new upgrades; existing layout checks (1280×720, Large text) pass.
- C7. `tests/integration/test_ui_medieval.gd`: Medieval picked by mouse and by keyboard; a run plays map → match → reward through the UI with the new pieces.
- C8. `Godot --headless -s addons/gut/gut_cmdln.gd -gconfig=res://.gutconfig.json`: all tests pass (baseline 573).
- C9. `Godot --headless -s tools/sim/run_sim.gd -- --runs=100 --seed=1`: exit 0, 0 failures; the summary shows Medieval runs > 0 and matches vs `medieval` > 0.
- C10. Conventions: typed GDScript, `##` docs citing D-numbers, `_ok/_fail`, no magic numbers outside config, Default / Pawn Horde / Standard / Fire unchanged, no unrelated edits; API.md, README controls, spec and DECISIONS in step.

## Status
Verification (2026-12-04, PM ran it): GUT 697/697 (baseline 573); 100-run sim seed 1 exit 0, 0 failures, 26 Medieval runs, 62 matches vs `medieval`, no rejected AI plays (A1 also ran seeds 2 and 3: clean).

| # | Status |
|---|--------|
| E1 | done, 1 loop; verified by PM (unit 529/529) |
| E2 | done, 3 loops (loop 2: escape safety models the Cat respawn D124, Jester-flip check D126, `first_side()`; loop 3: D126 limited to a flipped Jester) |
| R1 | done, 1 loop (+ PM: readable type names in deploy messages, D125) |
| A1 | done, 3 loops (loop 2: `first_side()`, answers flip checks, sim deck baseline; loop 3: flip-check escapability simulated on a clone) |
| U1 | done, 2 loops (loop 2: flip-check prompt both ways, Sap and Seer-hide UI tests, +1 Mark/Sap badge, redraw hint) |
| V1 | done: 3 rounds. R1: 0 blockers, 2 majors, 4 minors (all fixed except floor 4 for every run, intended per D121); R2: 1 major (fixed); R3: clean. Left: 2 optional perf nits (`_flip_gives_check` early return, shared probe in the AI) |

---|--------|
| E1 | done, verified by PM: unit 529/529 |
| E2 | done, verified by PM: unit 556/556 |
| R1 | done: tests/unit/run 200/200 |
| A1 | done (loop 1), verified by PM: GUT 677/677, sim seed 1 PASS (22 Medieval runs, 57 matches vs medieval) |
| U1 | done (loop 1), verified by PM (same run); screenshots checked |
| V1 | round 1: 0 blockers, 2 majors (escape vs Cat respawn D124, Jester-flip check D126), 4 minors; loop 2 in progress |

---

# Feature plan — Piece Pool MVP start screen + Pawn Horde, 2026-12-04

Source: Miro board "Piece Pool MVP" (inlined in the brief). Spec: [specs/piece-type-select.md](specs/piece-type-select.md). Decisions D89–D100 in [DECISIONS.md](DECISIONS.md).

## Conventions and related code (explored once)
- Godot 4.7, GDScript, tabs, typed vars, `##` doc comments citing decision numbers. Pure logic in `scripts/core/` (RefCounted, no nodes); UI in `scripts/ui/` + `scenes/`. Every number in `config/*.json`, read with `GameConfig.data(name)` / `GameConfig.value(name, key)` (any `config/<name>.json` loads by name; tests edit the cache and restore it in `after_each`).
- `RunSession` is the one source of rules for UI and sim. Actions return `_ok()` / `_fail(msg)`, check `_phase_error()`, log via `logger`. Phase `SET_SELECT` → `choose_piece_set(set_id)` builds `collection` (`economy.json: starting_collection`) and the card `deck` (one card per non-king type + Move), calls `logger.start_run`, goes to ARTIFACT_SELECT or MAP. `choose_piece_set("standard")` is called by ~30 tests and the screenshot tool, so it keeps working unchanged (new optional `piece_pool_option_id`).
- Placement rules: `allowed_deploy_squares()` / `deploy_square_error()` / `default_roster()` (D71–D77) use `match.json: pawn_rank`/`piece_rank`/`king_square`. The roster screen (`roster_screen.gd`) hard-codes `pawn_rank` in three texts; the sim's random roster uses `allowed_deploy_squares`.
- Unlocks: `MetaStore` (`unlocked_piece_sets`, `unlocked_artifacts`, `meta.json`, unknown ids dropped on load). Boss win → `piece_sets.json: boss_unlock` ("fire") in `finish_match`; `unlock_result()` is shown by `run_end_screen.gd` (`kind`, `id`, `is_new`, `text`). Title screen shows unlock progress.
- Start screen today: `set_select_screen.gd` (2 `SelectTile`s, click = start, 1–9 keys), `SelectTile` widget (selected / locked / focus states), `A11y.focus_all` / `focus_first` / `number_key`, `Feel.refuse`, `Ui.frame/centre_block/actions/button`. Integration tests reach it via `ui.select_tiles()` (`test_ui_full_run`, `test_ui_unlocks_and_loss`).
- Sim: `tools/sim/sim_driver.gd` `_pick_piece_set`, invariant "deck ≥ min_deck_size" (must allow a smaller starting deck), `RUN_LOG_KEYS`.
- Baseline (2026-12-04, before any change): GUT 530/533 — 3 **pre-existing** Trophy Case failures (`test_artifacts.gd` ×2, `test_fire.gd` ×1; out of scope, untouched). 100-run sim seed 1: PASS, 0 failures, 18 boss wins (Fire unlocked early, so Horde will be exercised).

## Tasks
| # | Task | Owner | Depends on | Owned files |
|---|------|-------|------------|-------------|
| U1 | Core: `config/piece_pool_options.json`, `ux.json: start_select`, RunSession piece pool option API (T1–T6, T8), MetaStore piece pool options, RunLogger `piece_pool_option`, unit tests, API.md | Core implementer | – | `config/piece_pool_options.json`, `config/ux.json`, `scripts/core/run/run_session.gd`, `scripts/core/meta/meta_store.gd`, `scripts/core/meta/run_logger.gd`, `tests/unit/run/test_piece_pool_options.gd` (new), `tests/unit/run/test_meta_store.gd`, `tests/unit/run/test_run_session_flow.gd`, `tests/unit/run/test_run_logger.gd`, `tests/unit/run/test_run_simulation.gd` (deck invariant only), `docs/API.md` |
| U2 | UI: combined start screen, roster texts from `pawn_ranks()`, run-end unlock panel, title Piece pool options line, integration test, existing integration tests that use the old tiles, README controls | UI implementer | U1 | `scripts/ui/screens/set_select_screen.gd`, `scripts/ui/screens/roster_screen.gd`, `scripts/ui/screens/run_end_screen.gd`, `scripts/ui/screens/title_screen.gd`, `scripts/ui/theme/metrics.gd` (sizes only), `tests/integration/test_ui_start_select.gd` (new), `tests/integration/test_ui_full_run.gd`, `tests/integration/test_ui_unlocks_and_loss.gd`, `tools/screenshots/take_screenshots.gd` (only if broken), `README.md` |
| U3 | Sim bot picks piece pool options; deck invariant; log keys; 100-run sim clean | Sim implementer | U1 | `tools/sim/sim_driver.gd` |
| U4 | Independent review of the diff against B1–B8 | Reviewer | U1–U3 | none (read only) |
| PM | Spec, plan, DECISIONS D89–D99, verification | PM | – | `docs/specs/piece-type-select.md`, `docs/PLAN.md`, `docs/DECISIONS.md` |

## Acceptance criteria
- B1. One screen shows 4 piece pool option tiles (Default, Pawn Horde, Communist, filler) and 4 piece-set tiles (Standard, Fire, 2 fillers); every locked tile says why (footer + tooltip) and refuses a pick with the reason. Mouse (click) and keyboard (Tab/arrows + Enter/Space, 1–4 / 5–8, Enter on Start run) both work. Default + Standard preselected. Start run starts the run with the chosen pair, then goes to ARTIFACT_SELECT (artifacts unlocked) or MAP. Fits 1280×720 and Large text (existing layout checks pass).
- B2. Pawn Horde: collection = king + 11 pawns (config); deck = Pawn + Move; pawns valid on ranks 1–2 (code 0–1) with clear messages; king on c1 unless Travel Throne; non-pawns on rank 1 (code 0). Auto always passes validation (Standard/Fire, with/without Travel Throne, Deep Bench, bought non-pawns, small pools). Pool size 8, budget 12 unchanged.
- B3. Boss win unlocks Fire and Pawn Horde (trigger in config); both persist in `meta.json`; a next run can start Horde + Fire; old saves without `unlocked_piece_pool_options` load cleanly. The run-end screen shows both unlocks.
- B4. Any unlocked piece pool option works with any unlocked set; locked / unknown / placeholder piece pool options are refused by RunSession; Communist has no rules.
- B5. Standard + Default behaves exactly as before (collection, deck, Auto, validation, messages, pool); `choose_piece_set(id)` with one argument unchanged.
- B6. All existing tests pass (except the 3 pre-existing Trophy Case failures, untouched); new unit + integration tests cover B1–B4. 100-run sim: exit 0, 0 failures, Horde runs > 0.
- B7. Sim bot picks piece pool options (random among unlocked) and both sets.
- B8. Conventions followed (typed GDScript, `##` docs citing D-numbers, `_ok/_fail`), every number in config, no unrelated edits; API.md, README controls, spec, DECISIONS in step.

## Status
Verification (2026-12-04, PM ran it): GUT 568/568 (the 3 Trophy Case failures fixed afterwards: a merge had dropped e5e9030's two-sided Trophy Case from the engine, the AI estimate and D27/D45; restored, and the match log/float split in `event_text.gd` now counts both sides); integration 90/90. 100-run sim seeds 1/2/3: exit 0, 0 failures, Horde runs 41/54/52.

| # | Status |
|---|--------|
| U1 | done, verified by PM: GUT 554/557 (only the 3 pre-existing Trophy Case failures) |
| U2 | done, 3 loops (loop 2: test_ui_match_input + piece pool option rules moved into RunSession; loop 3: review findings) |
| U3 | done, 3 loops (boss-unlock ids from config, empty-list fallback) |
| U5 | done (follow-up): the start split into two screens, piece pool then piece set (D100); GUT 573/573, sim seeds 1–3 clean |
| U4 | done: 1 review round, 0 blockers / 0 major; fixed 6 minors (run-end piece pool option test + fit check, locked tooltip, key-cap offset, one pawn_ranks_text, refusal fit, keyboard nav test) and nits (desc, ## docs, sim guard). Left: `BOSS_LOCK` text is fixed copy, not derived from the config trigger (was already so) |

---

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
