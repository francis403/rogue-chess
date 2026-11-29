# Match Setup Rules

Source: Miro board "MVP Match Rules Updates" stickies and its "Clarifications 2026-11-29" frame. Rank 0 = the player's back row, rank 1 = the player's second row (drawn as ranks 1 and 2 on the board).

## Goal
Setting up before a match gets faster and more like chess. Pawns and other pieces get fixed rows, and the king starts on a fixed centre square unless the player buys a shop artifact. Unupgraded pawns are picked from one stack instead of one row per pawn, and Sinkholes are visible on the setup board before any piece is placed.

## Setup flow
1. The player picks a match node on the map. The run decides the opponent's artifacts and, if either side has Sinkholes, rolls the holes.
2. The setup screen opens with the default roster (Auto) on the board and the holes drawn.
3. The player picks pieces: pawns go on rank 1, other pieces on rank 0. The king stays on c1 unless the player owns the Travel Throne.
4. Start match: the match begins with exactly the holes shown.

## Rules
- R1. Pawns, upgraded or not, may only be placed on rank `match.json: pawn_rank` = 1.
- R2. All non-pawn pieces may only be placed on rank `match.json: piece_rank` = 0.
- R3. The king is fixed on `match.json: king_square` = [2, 0] (c1), mirroring the opponents' (2, 5). Without the artifact the player cannot move or bench it during setup.
- R4. The **Travel Throne** artifact (`artifacts.json: free_king`) is sold in the shop for `economy.json: shop.artifact_prices.free_king` = 3 points. It is offered at every shop visit until the player buys it, so it can be bought once per run, and it lasts for the rest of the run. While the player owns it, the king may stand on any free square of ranks 0 and 1, an exception to R2 and to "pawns only" on rank 1. It changes only setup, not play. It is not in `unlock_pool` or `opponent_pool`.
- R5. In the setup collection, all unupgraded pawns show as one **"Pawns ×N"** stack row (N owned, with how many are left to place). Clicking it, pressing Enter on it or dragging from it picks up the next benched pawn, which goes on a free rank-1 square. Each upgraded pawn keeps its own row. A pawn benched from the board goes back to the stack.
- R6. If either side has Sinkholes, the holes are rolled with the run's RNG when the run enters match setup (`choose_node`), using the same rule as D28. They are drawn on the setup board with a hole legend entry and passed to the match unchanged through `setup["holes"]`. The same seed gives the same holes.
- R7. The rules are enforced for the player only. Opponent rosters in `opponents.json` already comply (ranks mirrored to 5/4), and a test keeps them compliant.

## Godot design
- **Config**: `match.json` gets `pawn_rank`, `piece_rank`, `king_square`. `artifacts.json` gets the `free_king` entry (name, desc). `economy.json: shop` gets `artifact_pool: ["free_king"]` and `artifact_prices: {"free_king": 3}`.
- **RunSession** (`scripts/core/run/run_session.gd`), the one source of placement rules:
  - `king_square() -> Vector2i` and `has_free_king() -> bool` (true when `artifacts` has `free_king`).
  - `allowed_deploy_squares(piece: PieceData) -> Array[Vector2i]`: the squares that piece may stand on, ignoring occupancy. A pawn gets rank 1, any other non-king piece gets rank 0, and the king gets `[king_square()]`, or both ranks with the artifact.
  - `deploy_square_error(piece: PieceData, square: Vector2i) -> String`: `""` if allowed, otherwise the player-facing reason (for example "Pawns can only start on rank 2", "Your rook can only start on rank 1", "Your king starts on c1. The Travel Throne (shop) lets you move it"). `validate_roster()` uses it for every entry.
  - `default_roster()` follows R1–R3. The king goes on `king_square()`, even with the artifact. Up to `default_roster.pawns` pawns (upgraded first) fill rank 1 centre-out, then the most valuable non-pawns that fit fill rank 0's free squares. Nothing overflows to the other rank.
  - `choose_node()` into MATCH_SETUP builds the opponent setup once, including its artifacts, and rolls `_holes`. `match_holes() -> Array[Vector2i]` returns them. `build_match_setup()` reuses that opponent setup and adds `"holes"` (always present, possibly empty).
  - Shop: `shop_offers()["artifacts"]` = `[{"id", "price", "sold"}]` for every `artifact_pool` id the player doesn't own when the shop is generated. `buy_artifact(index)` checks phase, index, sold, already owned and points, appends to `artifacts`, calls `logger.set_artifacts(artifacts)` and logs `purchase_artifact`.
- **ChessMatch**: `static func roll_holes(rng, board_size, deploy_rows) -> Array[Vector2i]` holds the D28 roll. `_place_random_holes()` calls it when the setup has no `"holes"` (crafted matches and tests).
- **Setup screen** (`roster_screen.gd`): highlights only the selected piece's legal free squares (`allowed_deploy_squares` minus occupied). Drops and clicks on other deploy squares refuse with `deploy_square_error`'s reason (`Feel.refuse`). The king row and token are locked without the artifact; clicking the king explains why. A swap by drag is allowed only when both pieces land on legal squares. The keyboard cursor stops only on legal squares. The pawn stack is a `RosterRow` whose `piece` is the next benched unupgraded pawn. Holes come from `Game.run.match_holes()` into `BoardView.holes`, with a hole-only `BoardLegend` under the board when there are any.
- **Shop screen**: an ARTIFACTS section with the Travel Throne's emblem, name, description and a Buy button (same states as the other offers: price, can't afford, Sold).
- **ArtifactEmblem**: a `free_king` drawing (a crown over a two-way arrow). HUD and match chips show it like any owned artifact.
- **Sim bot**: may buy the artifact like any offer. Its random roster follows R1–R4.

## Acceptance criteria
- AC1. `validate_roster` rejects a pawn off rank 1, a non-pawn off rank 0, the king off c1 without the artifact, and the king outside ranks 0–1 with it, each with a clear message.
- AC2. With the artifact, the king may stand on any free rank-0 or rank-1 square, both in validation and in the UI.
- AC3. Auto always passes validation: with and without the artifact, with few or many pawns, with upgraded pawns, Standard and Fire.
- AC4. Setup screen: one "Pawns ×N" stack with a correct count, and upgraded pawns listed individually. Only legal squares are highlighted for the selected piece. Mouse, drag and keyboard all work, and an illegal drop or click refuses with the reason.
- AC5. Sinkholes: the holes are on the setup board before placement whenever either side has the artifact, the match starts with exactly those holes, and they are deterministic per seed.
- AC6. Shop: the Travel Throne is offered until bought and costs 3 (config). It can't be bought without enough points or twice, and it shows in the player's artifacts afterwards.
- AC7. Every opponent roster in `opponents.json` follows R1–R3 mirrored to ranks 5/4.
- AC8. All existing tests pass. The 100-run sim finishes with no crashes, illegal states or softlocks.

## Key tests
- `tests/unit/run/test_roster_and_setup.gd`: R1–R4 validation cases and messages, `allowed_deploy_squares`, and Auto in every case.
- `tests/unit/run/test_setup_holes.gd`: holes rolled at setup only with Sinkholes on either side (the boss's included), deterministic per seed, and equal to the started match's holes.
- `tests/unit/run/test_shop.gd`: artifact offer, price, points, once per run, ownership.
- `tests/unit/run/test_opponent_rosters.gd`: `opponents.json` follows mirrored R1–R3.
- `tests/integration/test_ui_roster_setup.gd`: the pawn stack count, legal highlights, click, drag and keyboard placement, refusals, king locked or free, and holes drawn.
