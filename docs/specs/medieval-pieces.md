# Medieval piece pool and six new piece types

Source: Miro board "MVP New Piece Set + Pieces" / "Set 1: Medival" and its "Clarifications 2026-12-04" sticky. Decisions D101–D126 in [../DECISIONS.md](../DECISIONS.md). Tasks and acceptance criteria (C1–C10) in [../PLAN.md](../PLAN.md).

## Goal
A third start-screen piece pool option, **Medieval**, unlocked by default, starts the run with six new piece types. Each type has its own rules and its own move card. One opponent fields them too. The piece set row (Standard / Fire) is unchanged.

## Pieces (all numbers in `config/pieces.json`)
| Type id | Name | Value = deploy cost | Symbol | Moves | Special |
|---|---|---|---|---|---|
| `jester` | Jester | 3 | J | as its current **form**: knight or bishop | Deployed as a knight; flips form at the start of each of its owner's turns except the owner's first (D102) |
| `rock` | Rock | 2 | O | like a king, **empty squares only** | Cannot capture, cannot be captured (D104); each deployed Rock gives the **opponent** +2 score at match start (`opponent_start_score`, D105); back rank only (D106) |
| `seer` | Seer | 3 | S | like a bishop, up to `range` = 2 squares | While alive its owner sees the top card of their draw pile (D108) |
| `cat` | Cat | 3 | C | exactly `leap` = 2 squares in any of the 8 directions, jumping the square in between (holes and pieces too); captures on landing | `lives` = 2: the first capture sends it back to its match start square; if that square is occupied it is lost (D110–D112) |
| `bounty_hunter` | Bounty Hunter | 3 | H | like a king | Deploying it adds `adds_card_count` = 1 **Mark** card to that match's deck (D113) |
| `sapper` | Sapper | 3 | X | like a king | Deploying it adds 1 **Sap** card to that match's deck (D113) |

Range +1 (D109): Rock, Bounty Hunter and Sapper get it like the king (up to 2 in a line); the Seer slides up to 3; a Jester in knight form gets the knight's extra leaps, in bishop form nothing; the Cat nothing.

## Rules
- M1. **Cards.** Each new type has a move card in `config/cards.json` (`jester`, `rock`, `seer`, `cat`, `bounty_hunter`, `sapper`; cost 1, normal, D115). A card of a type moves any one piece of that type, whatever a Jester's form. Move moves any piece, as before.
- M2. **Starting deck** (SPEC, D93): one card per non-king type in collection order, plus Move. Medieval: Seer, Jester, Bounty Hunter, Cat, Pawn, Rock, Sapper, Move (8 cards).
- M3. **Rock.** No piece's moves include a Rock's square (sliders stop before it), so it is never captured by a move, a pawn, a Cat or an escaping king. Explosions skip it (D104). It never ignites (Fire, D107). Mark refuses it (M8). Each Rock on a side at match start adds `opponent_start_score` to the other side's score before the first turn; a `start_bonus` event reports it.
- M4. **Jester.** `MatchPiece.form` starts at `pieces.json: jester.forms[0]` ("knight"). At each `turn_start` of its owner from round 2 on, every Jester of that side switches to the other form and a `jester_flip` event is emitted. Promotion, check, escape squares and the AI all use the current form.
- M5. **Seer.** `ChessMatch.next_draw(side)` returns the top card of `side`'s draw pile while `side` has a Seer on the board, else null. An empty draw pile shows nothing until the next draw reshuffles it; then the new top shows (D108). Only the player's preview is shown; the AI ignores it.
- M6. **Cat.** `MatchPiece.lives_left` starts at `lives`, `start_square` is its match start square. When a Cat is captured (by a move or an explosion, after any Shield): the capturer scores it as usual (its value + every bonus, D110); then, if `lives_left > 1` and its start square is empty after the capture resolved (the capturer included), it goes back there with `lives_left - 1` and a `respawn` event; otherwise it is gone. A burn-out (Fire) removes it for good (D112). Its Mark stays after a respawn.
- M7. **Added cards** (Bounty Hunter, Sapper). When a match is built, every roster piece whose type has `adds_card` adds `adds_card_count` cards of that type, plus the `extra_cards` of its upgrade (M10), to its side's match deck before shuffling. Opponent pieces too. The run deck is never changed (D113).
- M8. **Mark** (`cards.json: mark`, cost 1, `effect: "mark"`, `bonus` = 2). Played on the current side's turn on an unmarked, capturable enemy piece (king included, Rock never). That piece is marked for the rest of the match; whenever it is captured (move, explosion or burn-out credit) its capturer gets +`bonus` on top of the usual points (D114).
- M9. **Sap** (`cards.json: sap`, cost 1, `effect: "sap"`, `amount` = 1). No target. Adds `amount` to the enemy's `sap_penalty`: its next turn starts with that much less energy (never below 0), then the penalty clears. Saps stack. The check-escape budget (D59) also subtracts the pending sap penalty.
- M10. **Shop upgrades** (`config/upgrades.json: piece.extra_mark`, `piece.extra_sap`): "+1 Mark card" / "+1 Sap card", `shop_only`, `only_for` ["bounty_hunter"] / ["sapper"], `extra_cards` 1, price 3 (D117). In `economy.json: shop.upgrade_pool` next to Called Up. They take the piece's single upgrade slot. Coaching never offers them.
- M11. **Effect cards are plays** (D116). An effect card is playable when affordable and it has a target (Sap always has one). Effect cards count for D7/D8: redraw is allowed only when no move play **and** no effect play exists. They never count for D14 (a side with no piece move still loses). Scout keeps its own action (D66).
- M12. **Medieval option** (`config/piece_pool_options.json: options.medieval`): collection king, seer, jester, jester, bounty_hunter, cat, cat, pawn, pawn, pawn, rock, sapper (11 + king), in `default_unlocked`. Pawn ranks, pool size, budget, shop and coaching as Default (D97). Its `extra_cards` (the six new move cards) join the reward and shop card pools in Medieval runs only (D118). Rewards then drop move cards of piece types the collection lacks (D128). The shop's piece pool is unchanged (D119).
- M13. **Opponent** `medieval` ("Lord Brannoc", Medium, depth 2, 15% random, D120): king, jester, cat, bounty_hunter, rock + 3 pawns, deck pawn, jester, cat, bounty_hunter, rock, move. It is the opponent of the three floor-4 match nodes (L4, M4, R4), so every run that reaches floor 4 meets it (D121).
- M14. **AI** (D122). Plays and evaluates the new pieces on both sides: generated moves (form, leap, Rock immunity), capture points including the Mark bonus, a Cat that respawns keeps its material, a Rock never attacks or is attacked, start bonuses are already in the score. It weighs Mark and Sap plays against moves with `ai.json` weights (`mark_weight`, `sap_weight`).

## API
### Config
- `pieces.json`: new entries with `value`, `symbol`, `desc`; optional keys `forms` (jester), `range` (seer), `leap` + `lives` (cat), `can_capture: false` + `capturable: false` + `opponent_start_score` (rock), `adds_card` + `adds_card_count` (bounty_hunter, sapper).
- `cards.json`: six move cards; `mark` (`effect`, `bonus`, `desc`), `sap` (`effect`, `amount`, `desc`).
- `upgrades.json`: `extra_mark`, `extra_sap` (M10). `only_for` is a new optional key (allowed types), next to `not_for`.

### Engine (`scripts/core/`)
- `MatchPiece`: `form: String`, `lives_left: int`, `start_square: Vector2i`, `marked: bool`; `movement_type() -> String` (form for a Jester, else type), `can_capture() -> bool`, `is_capturable() -> bool`, `mark_bonus() -> int`. `copy()` copies all of them.
- `MoveGenerator.moves()` dispatches on `piece.movement_type()`; new cases for rock / bounty_hunter / sapper (king), seer (bishop, `range` + Range bonus), cat (leap). An uncapturable piece is never a capture target; a piece that can't capture never gets an occupied square.
- `CardData.effect() -> String` ("" for move cards), `is_effect() -> bool`.
- `ChessMatch`:
  - `next_draw(side) -> CardData` (M5).
  - `sap_penalty(side) -> int` (M9).
  - `effect_plays(side) -> Array[Dictionary]`: `{"card_index", "target": Vector2i}` per Mark target, `{"card_index", "target": NO_TARGET}` for Sap (`const NO_TARGET := Vector2i(-1, -1)`). Empty when not that side's turn, an escape is pending or the match is over.
  - `effect_targets(card_index) -> Array[Vector2i]` (Mark targets for the current side, for the UI).
  - `play_effect(card_index, target := NO_TARGET) -> Array[Dictionary]`: errors as events like `play()` (`wrong_card`, `not_enough_energy`, `bad_target`, ...). Events: `card_played`, then `{"type": "mark", "side", "uid", "square", "bonus"}` or `{"type": "sap", "side", "target_side", "amount", "penalty"}`.
  - `is_card_playable()` and `can_redraw()` follow M11.
  - New events: `start_bonus` `{"side" (credited), "points", "total", "source": "rock"}` in `initial_events()` before the first `turn_start`; `jester_flip` `{"side", "uid", "square", "form"}` after `turn_start`; `respawn` `{"side", "uid", "from", "square", "lives_left"}` after the capture's `capture`/`score` events. The `energy` event gains `"sap_penalty"`.
- `MatchAI.choose_action()` may return `{"kind": "effect", "card_index", "target"}`; `apply_action()` sends it to `play_effect()`.

### Run (`RunSession`)
- `choose_piece_pool_option("medieval")` works like the others; `_upgrades_for()` honours `only_for`; reward and shop card offers come from the pool plus the run option's `extra_cards`.

## UI
- Start screen: the Medieval tile (from config), mouse and keyboard.
- Board tokens: a glyph per new type (the token style), a small form badge on Jesters (knight/bishop glyph) that changes on `jester_flip`, a lives badge on Cats with 2 lives, a Mark badge on marked pieces, a stone look on Rocks. Tooltips from `pieces.json` `desc`.
- Cards: card art/labels for the new types; Mark and Sap show their effect text.
- Match: Mark is played like a move card: pick the card, the valid enemy targets highlight, click one (Esc / right-click cancels). Sap plays at once like Scout. The player's Seer preview ("Next draw: <card>") shows by the draw pile while it exists and disappears when the Seer is captured. A pending sap shows on the affected side's energy ("−1 next turn"). Event text for every new event.
- Shop: the +1 Mark / +1 Sap upgrade offers use the existing upgrade row.
- README controls list Mark targeting.

## Acceptance criteria
See [../PLAN.md](../PLAN.md) (C1–C10).

## Key tests
- `tests/unit/match/test_medieval_pieces.gd`: each move pattern (Jester both forms + flip timing, Rock king moves to empty only, Seer 2-square diagonal + holes/blocks, Cat leaps over pieces and holes), Rock next to an attacker (neither captures; slider stops; explosion skips; escape and check ignore it), Rock start bonus (one and two Rocks, both sides), Cat respawn, Cat lost when its square is occupied (by the capturer and by another piece), Cat second capture, Cat with Shield, Range +1 on each type, cloning keeps all new state.
- `tests/unit/match/test_medieval_cards.gd`: cards added by deployed Hunters/Sappers (+ upgrade extra card, opponent side), Mark targets and refusals (own piece, Rock, already marked), Mark bonus on capture/explosion/burn-out credit, Sap penalty and stacking and floor at 0, Sap and escape budget, effect plays block redraw, Seer preview shows the top card, disappears when the Seer is captured, after reshuffle shows the new top.
- `tests/unit/run/test_medieval_run.gd`: option unlocked by default and on old saves, collection and starting deck, Auto passes validation, shop upgrade offers only on the right type, buying adds the cards to the next match, coaching never offers them, Medieval extra cards in rewards/shop only for Medieval, the new opponent on floor 4.
- `tests/unit/ai/test_match_ai_medieval.gd`: the AI captures with a Cat/Jester, never tries to capture a Rock, values a marked piece, plays Mark/Sap when nothing better, prefers capturing a Cat that won't respawn, works as the player side.
- `tests/integration/test_ui_medieval.gd`: Medieval picked with mouse and with keyboard; a run plays map → match (new pieces shown, Mark played through the UI, Seer preview) → reward.
