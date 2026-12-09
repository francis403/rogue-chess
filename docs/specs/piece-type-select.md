# Piece Type Select (Piece Pool MVP start screen) and Pawn Horde

Source: Miro board "Piece Pool MVP" (inlined in the brief, 2026-12-04). Decisions D89–D100.

## Goal
A new run starts on two screens that look like picking from a row of card decks (D100): step 1 picks the **piece pool option** (the piece type: which pieces you start with), step 2 picks the **piece set** (the deck modification: Standard, Fire). Then the run continues as today: artifacts (if any are unlocked) → map → match node → random pool (D78–D87) → place pieces → match. **Pawn Horde** is a second playable piece pool option: the king and 11 pawns.

Naming (D89): the top row is a **piece pool option** (`piece_pool_option` in code and config, "Piece pool" on screen; it decides the collection every match pool is drawn from) and the bottom row **piece set** (the existing `piece_set` ids stay). "Deck" already means the card deck in this game, so the UI never calls the bottom row a deck.

## Flow
1. New Game opens step 1 (phase `POOL_SELECT`, `piece_pool_select_screen`), Default preselected and focused. Picking an unlocked piece pool option moves on; a locked tile refuses with its reason.
2. Step 2 (phase `SET_SELECT`, `set_select_screen`), Standard preselected and focused. Picking an unlocked piece set starts the run with both choices (any combination, D95): artifact select (step 3) if any artifact is unlocked, else the map (D40). Back returns to step 1 with its choice kept.
4. Beating the boss unlocks Fire and Pawn Horde for later runs (D94).

## Rules
- T1. **Piece pool options** live in `config/piece_pool_options.json`: `default` (the default piece pool option id), `default_unlocked`, `boss_unlock` (list of piece pool option ids), `options.<id>` (`name`, `desc`, optional `collection`, `pawn_ranks`, `auto_pawns`), and `coming_soon` (locked placeholders, name + desc). Shipped: `default` (no `collection`: uses `economy.json: starting_collection`, so Default is exactly today's run) and `pawn_horde`.
- T2. **Pawn Horde** collection = `["king"]` + 11 `"pawn"` (config). Pool size (8), deploy budget (12), shop, coaching, opponents and the pool draw are unchanged (D97).
- T3. **Pawn ranks** (D91): `pawn_ranks` lists the ranks the piece pool option's pawns may start on, in Auto fill order. Default (no key) = `[match.json: pawn_rank]` = `[1]`. Pawn Horde = `[1, 0]` (board ranks 2 and 1). The king stays on `king_square` (c1) unless the player owns the Travel Throne (D72–D73); non-pawns keep `piece_rank` (D71).
- T4. **Auto** (D92): king on `king_square()`; pawns (upgraded first) on the first pawn rank centre-out up to the quota (`auto_pawns`, else `economy.json: default_roster.pawns`); then the most valuable non-pawns on the piece rank's free squares; then the rest of the pawn quota on the other pawn ranks' free squares centre-out (never c1). Budget applies throughout. With one pawn rank this is exactly D74. Auto always passes `validate_roster`.
- T5. **Starting card deck** follows the existing rule (one card per non-king piece type owned + one Move): Pawn Horde starts with Pawn + Move (D93). `min_deck_size` only stops card removal; a deck that starts below it is legal.
- T6. **Unlocks** (D94): a boss win unlocks `piece_sets.json: boss_unlock` (Fire, unchanged) and every id in `piece_pool_options.json: boss_unlock` (Pawn Horde; temporary trigger, kept in config). `MetaStore` saves `unlocked_piece_pool_options` in `meta.json` next to the sets and artifacts. An old save without the key loads the default piece pool options (D99).
- T7. **Placeholders** (D96): every `coming_soon` piece pool option (none at present) and filler tiles up to `ux.json: start_select.tiles_per_row` = 4 per row are locked and can't be picked. Their rules are not implemented.
- T8. Standard + Default behaves exactly as before: same collection, deck, Auto, validation, pool, logs (plus an `piece_pool_option` field).

## Godot design
- **Config**: new `config/piece_pool_options.json` (T1, T2, T6, T7). `config/ux.json` gets `start_select: {"tiles_per_row": 4}`. No other number moves.
- **RunSession** (`scripts/core/run/run_session.gd`):
  - `var piece_pool_option: String = ""` (read-only, set when the run starts).
  - `available_piece_pool_options() -> Array[Dictionary]` — `[{"id", "name", "desc", "locked", "pieces", "pawn_ranks", "deck_size"}]` in config order (playable piece pool options only, not `coming_soon`): `pieces` = the starting collection's piece types, `pawn_ranks` = T3, `deck_size` = the T5 starting deck size, from the same helpers the run uses, so the start screen never re-derives a rule.
  - `default_piece_pool_option() -> String` — `piece_pool_options.json: default`.
  - `choose_piece_set(set_id: String, piece_pool_option_id: String = "") -> Dictionary` — `""` means `default_piece_pool_option()`, so every existing caller is unchanged. Checks phase, set (unchanged messages), then piece pool option: `"Unknown piece pool: %s"`, `"Piece pool %s is locked"`. Sets `piece_pool_option`, builds the collection from the piece pool option (`collection`, else `starting_collection`), builds the deck (T5), `logger.start_run(run_seed, piece_set, artifacts, piece_pool_option)`. Nothing changes on a refusal.
  - `pawn_ranks() -> Array[int]` — the current piece pool option's pawn ranks (T3); default piece pool option before a run starts.
  - `allowed_deploy_squares(pawn)` = every square of `pawn_ranks()`. `deploy_square_error(pawn, square)`: one rank → "Pawns can only start on rank 2" (unchanged); several → "Pawns can only start on ranks 1-2" (board numbers, lowest-highest).
  - `default_roster()` follows T4.
  - `finish_match()` on a boss win unlocks T6. `unlock_result()` for a boss win: `{"kind": "piece_set", "id": <set id>, "is_new": <set or any piece_pool_option newly unlocked>, "set_is_new": bool, "piece_pool_options": [{"id", "name", "is_new"}], "text": <one line per unlock, joined by "\n">}`; e.g. "New piece set unlocked: Fire\nNew piece pool unlocked: Pawn Horde", or "Pawn Horde was already unlocked." Loss unlocks are unchanged.
  - `summary()["piece_pool_option"]`.
- **MetaStore**: `unlocked_piece_pool_options: Array[String]`, `is_piece_pool_option_unlocked(id)`, `unlock_piece_pool_option(id) -> bool` (true if newly unlocked; unknown or already unlocked → false; saves). Defaults from `piece_pool_options.json: default_unlocked`; load merges known ids from `"unlocked_piece_pool_options"`; save writes it.
- **RunLogger**: `start_run(run_seed, piece_set, artifacts, piece_pool_option)`; the run file gets `"piece_pool_option"`.
- **Start screens** (D100): `start_select_screen.gd` (`StartSelectScreen`) holds the shared row; `piece_pool_select_screen.gd` (step 1, "Choose your piece pool", Back to title) and `set_select_screen.gd` (step 2, "Choose your piece set", Back to step 1) give their tiles and RunSession action; the artifact screen becomes step 3. Each screen is one row of `tiles_per_row` card-like `SelectTile`s (name, number key cap, a small token strip, 2–3 short rule lines, a footer: "Selected" / "Pick" / the lock reason). Piece pool option tiles: playable piece pool options, then `coming_soon`, then fillers. Set tiles: sets, then fillers. Locked footers: Pawn Horde and Fire "Locked · Beat the boss to unlock"; `coming_soon` "Coming soon"; fillers "Locked · More to come". Tooltips repeat the reason. The current choice (Default or step 1's earlier pick; Standard) starts selected (`is_selected`) and focused, so Enter keeps it. Clicking / Enter / Space / keys 1–4 on an unlocked tile confirms it once (`choose_piece_pool_option` / `choose_piece_set`, double picks ignored), then `Game.show_phase()`; on a locked tile, `Feel.refuse` with the reason in the status line. Fits 1280×720 and Large text without clipping.
- **Roster screen**: its rank texts come from `Game.run.pawn_ranks()` (subtitle, pawn stack tooltip, "No free square left on rank N" refusal), so Pawn Horde reads "ranks 1-2". The pawn stack places the next pawn on the first free square of `allowed_deploy_squares` (rank order from `pawn_ranks()`).
- **Run end screen**: the unlock panel shows the new piece set (as today) and a line per newly unlocked piece pool option (pawn token + "New piece pool: Pawn Horde"); only a piece pool option new → just the piece pool option block.
- **Title screen**: a "Piece pools" progress line next to "Piece sets".
- **Sim bot**: picks a random unlocked piece pool option and set (Horde with `HORDE_CHANCE` once unlocked, counted in `horde_runs`), goes through both steps (`choose_piece_pool_option`, then `choose_piece_set`). Its deck invariant becomes "never below min(min_deck_size, starting deck size)". Its random roster already uses `allowed_deploy_squares`. Run-log check expects `"piece_pool_option"`.

## Acceptance criteria
See docs/PLAN.md (B1–B8).

## Key tests
- `tests/unit/run/test_piece_pool_options.gd` (new): available_piece pool options, choose with default / horde / locked / unknown piece pool option; Horde collection, deck (Pawn + Move), pawn ranks, validation messages, Auto passes validation (Standard, Fire, with Travel Throne, Deep Bench, with a bought rook, small pools); Default unchanged vs `starting_collection`.
- `tests/unit/run/test_meta_store.gd`: piece pool options default, unlock persists, old save without key, unknown ids ignored.
- `tests/unit/run/test_run_session_flow.gd`: boss win unlocks Fire and Pawn Horde, both persist, a next run can start Horde + Fire.
- `tests/integration/test_ui_start_select.gd` (new): four tiles a step, locked ones explained and refused, mouse, number keys, Enter / Space and arrows pick, Back keeps step 1's choice, the run starts with the pair and goes to artifacts or map.
