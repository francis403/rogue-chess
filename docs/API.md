## ChessMatch

Rules engine: `scripts/core/match/` — `ChessMatch` (the match), `MatchPiece` (a piece on the board), `MatchBoard` (grid + holes), `MoveGenerator` (raw piece movement), `MatchSide` (one side's cards/energy/score). Pure logic (`RefCounted`, no nodes), deterministic for a given `setup["seed"]` (one `RandomNumberGenerator` drives deck shuffles and hole placement). Rules: SPEC "Match rules" + DECISIONS D1–D30, D56–D62 (check escape), D63–D70 (opponent card visibility), D101–D112 (Medieval pieces), D113–D116 and D123 (Medieval cards: added cards, Mark, Sap, effect plays).

### Setup

```gdscript
var game := ChessMatch.new({
  "seed": int,
  "player":   {"roster": [{"piece": PieceData, "square": Vector2i}], "deck": Array[CardData], "artifacts": Array[String]},
  "opponent": {"id": String, "roster": [...same...], "deck": Array[CardData], "artifacts": Array[String],
               "hidden_cards": int},  # optional: missing → match.json opponent_hidden_cards (1); negative → 0
  # optional: fixed holes instead of the random Sinkholes placement. RunSession always passes
  # the ones it rolled at match setup (D75); crafted matches and tests may leave it out.
  "holes": Array[Vector2i],
})
```
- Constants `ChessMatch.PLAYER = 0`, `ChessMatch.OPPONENT = 1`, `ChessMatch.NO_TARGET = Vector2i(-1, -1)` (the target of an effect play that needs none: Sap). Squares are `Vector2i(file, rank)` (D1); player pawns move +y.
- Every `PieceData` and `CardData` is **copied**; the match never mutates what you pass in (a used shield is reported in `result()` instead, D20). Extra keys in `opponent` (name, search_depth, ...) are ignored.
- Added cards (D113): for every placed roster piece whose `pieces.json` type has `adds_card` (Bounty Hunter → `mark`, Sapper → `sap`), `adds_card_count` + its upgrade's `upgrades.json: piece.<upgrade>.extra_cards` (0 if none) new cards of that type join that side's match deck before the shuffle. Both sides. The `deck` array passed in is never changed (the run deck stays as it is); `deck_size()` includes the added cards.
- The constructor shuffles both decks (Book cards on top, D10), places holes (D28), credits each Rock's `opponent_start_score` to the other side (`start_bonus` events, D105), draws the opponent's first hand (it holds its next hand during the player's turn, D63), and **starts the first turn** (`match.json: player_moves_first`, D2). Its events are in `initial_events()`. A side with no legal piece move at the start of its turn loses immediately (D14) — this can happen in the constructor.
- An invalid roster square (off-board or taken) fails an `assert` (D54); release builds skip that entry.
- `ChessMatch.roll_holes(rng: RandomNumberGenerator, board_size: int, deploy_rows: int) -> Array[Vector2i]` (static) — the D28 roll: `artifacts.json: holes` min..max distinct squares on ranks `deploy_rows`..`board_size - deploy_rows - 1`. The constructor uses it (after the deck shuffles, with the match RNG) when either side has Sinkholes and the setup has no `"holes"`; RunSession uses it with the run RNG at match setup.

### Queries (never change state)

| call | returns |
|---|---|
| `initial_events()` | `Array[Dictionary]` from starting the first turn |
| `current_side()` | 0/1 — whose turn it is |
| `current_round()` | int, starts at 1; +1 when the first side starts a turn |
| `first_side()` | 0/1 — the side that moves first each round (`match.json: player_moves_first`, D2) |
| `max_rounds()` | int (`match.json: max_rounds`, D15) |
| `opponent_id()` | String from setup |
| `artifacts(side)` | `Array[String]` |
| `energy(side)`, `max_energy(side)` | int (3, or 4 with `extra_energy`) |
| `hand(side)` | `Array[CardData]` (a new array; the cards themselves are read-only). The opponent's includes its hidden cards: AI and tests only, never display it |
| `visible_opponent_hand()` | `Array[CardData]` the opponent's cards the player may see, in hand order (D64) |
| `hidden_card_count()` | int — how many of the opponent's cards in hand are hidden |
| `draw_pile_size(side)`, `discard_size(side)`, `deck_size(side)` | int (`deck_size` = hand + draw + discard) |
| `score(side)`, `target_score()` | int |
| `board_size()` | int (6) |
| `pieces(side)` | `Array[MatchPiece]`, live objects — **read only** |
| `piece_at(square)` | `MatchPiece` or null (null off-board too) |
| `holes()`, `is_hole(square)` | `Array[Vector2i]`, bool |
| `is_over()`, `result()` | bool, Dictionary (`{}` until over) |
| `piece_moves(from)` | `Array[Vector2i]` raw movement of the piece on `from` (either side), ignoring cards/turn — AI lookahead and the D14 rule |
| `has_any_piece_move(side)` | bool |
| `legal_plays(side)` | `Array[Dictionary]` of `{"card_index", "from", "to"}` — **every** legal, affordable card play right now; empty if it isn't `side`'s turn or the match is over. Single source of truth for UI highlights, AI and bots. Two identical cards produce duplicate entries with different `card_index`. |
| `effect_plays(side)` | `Array[Dictionary]` of `{"card_index", "target": Vector2i}` — every affordable effect play (D116): one per valid Mark target, one `{"card_index", "target": NO_TARGET}` per Sap. Empty if it isn't `side`'s turn, an escape is pending or the match is over. Never mixed into `legal_plays` (that stays move-only) |
| `effect_targets(card_index)` | `Array[Vector2i]` — squares the current side may Mark with that card now: unmarked enemy pieces with `is_capturable()` (the king included, never a Rock, D114). Empty if the card is not a Mark or is unaffordable (UI highlights) |
| `is_card_playable(card_index)` | bool — current side; affordable and moves at least one piece (D7). For a Scout: `can_reveal(card_index)`. For an effect card: it has an entry in `effect_plays()` (a Mark with no target is not playable; Sap always is when affordable, D116) |
| `can_reveal(card_index)` | bool — `reveal(card_index)` would succeed: player's turn, no escape pending, the card is a Scout, affordable, and an opponent card is hidden (D66) |
| `pieces_for_card(card_index)` | `Array[Vector2i]` squares of current-side pieces the card can move now (empty if unaffordable) |
| `targets(card_index, from)` | `Array[Vector2i]` destinations for that card on that piece (empty if not allowed/affordable) |
| `can_redraw()` | bool — not over, no escape pending, energy ≥ `redraw_cost`, and both `legal_plays` and `effect_plays` are empty (D8, D116; a Scout never counts, D66) |
| `pending_escape_side()` | 0/1 — the side that must answer a check now (escape or decline), **-1** if none (D57) |
| `escape_squares()` | `Array[Vector2i]` safe king destinations for the pending escape (`[]` if none pending) |
| `escape_penalty(side)` | int — energy that will come off `side`'s next turn for escapes made so far (D59) |
| `sap_penalty(side)` | int — energy that will come off `side`'s next turn for Sap cards played on it (D123) |
| `next_draw(side)` | `CardData` or null — the top of `side`'s draw pile (the card its next draw takes) while `side` has a Seer on the board; null without a Seer or with an empty draw pile (after the next reshuffle the new top shows, D108). Read only |
| `in_check(side)` | bool — an enemy piece could capture `side`'s king with its raw movement right now |

`MatchPiece` fields: `uid` (match-local, unique, stable for the match), `side`, `type` (current type — a promoted pawn is `"queen"`), `square`, `data` (`PieceData` copy: `data.uid` is the collection uid, `data.upgrade`, `data.piece_set`), `shield_active`, `burn_turns_left` (0 = not burning), `is_promoted`, `has_moved`, `form` (a Jester's current form, `pieces.json: forms[0]` at start, flips per D102; `""` for other pieces), `lives_left` (`pieces.json: lives`, default 1; a Cat's respawns, D111), `start_square` (where it was placed at match start), `marked` (Mark card, D114); `is_burning()`, `value()` (current capture points), `burn_turns()` (0 for an uncapturable piece, D107), `capture_bonus()`, `movement_type()` (the form for a Jester, else `type`: what `MoveGenerator` moves it as), `forms()`, `switch_form()`, `can_capture()` / `is_capturable()` (`pieces.json: can_capture` / `capturable`, default true; false for a Rock, D104), `opponent_start_score()` (default 0), `mark_bonus()` (`cards.json: mark.bonus` while marked, else 0). `copy()` copies every field.

Movement (`MoveGenerator.moves(board, piece)`, dispatch on `movement_type()`): Rock / Bounty Hunter / Sapper move like the king (1 + Range bonus); the Seer slides diagonally up to `pieces.json: range` (+ Range bonus); the Cat lands exactly `leap` squares away in the 8 directions, jumping pieces and holes (no Range bonus); a Jester moves as its form (knight form gets the knight's Range bonus, D109). An uncapturable piece is never a destination of any piece (sliders stop before it, pawns, Cats and escaping kings can't take it), and a piece that can't capture only gets empty squares — so a Rock never gives check (D104).

Card rules: a card moves one piece of its type; `"move"` moves any piece and is the only way to move a king. `"scout"` moves nothing: it is played with `reveal()` and never appears in `legal_plays` (D66). `CardData.cost()` (Cheaper included, min 0); `CardData.is_reveal()` / `reveal_amount()` (`cards.json: reveal`). Effect cards (`cards.json: effect`; `CardData.effect()` → `"mark"` / `"sap"`, `""` otherwise; `is_effect()`) move nothing: they are played with `play_effect()`, refused by `play()` (`wrong_card`), and never count for D14 (D116).

### Actions (current side only)

Each returns `Array[Dictionary]` of events. An illegal call changes nothing and returns exactly `[{"type": "error", "reason": String}]`; reasons: `match_over`, `escape_pending`, `no_escape_pending`, `bad_card_index`, `no_own_piece`, `wrong_card`, `not_enough_energy`, `illegal_move`, `redraw_not_allowed`, `player_only`, `nothing_hidden`, `bad_target`. Nothing ever crashes on bad input.

**Driver loop (UI, AI, sim):** always check `pending_escape_side()` first. If it is not -1, that side must call `escape(to)` or `decline_escape()`; every other action from either side returns `escape_pending`, and `legal_plays()` is `[]` for both sides. `current_side()` stays the side that gave check, which then continues its turn. An escape can also be pending right after `end_turn()` (a Jester that just flipped at the new turn's start attacks the enemy king, D126): answer it before the new side acts.

- `play(card_index, from, to)` — spends the card's cost, discards the card, resolves the move (D13 order): shield block **or** capture → points → explosion → Cat respawns → ignite → promotion → win check. A captured piece with `lives_left > 1` (Cat) goes back to its `start_square` with one life less if that square is empty once the capture and its explosion resolved (the capturer standing there blocks it); otherwise it is lost. Explosions skip uncapturable pieces (Rock, D104). Burn-outs never respawn (D110–D112). A Scout is refused with `wrong_card`.
- `reveal(card_index)` — plays a Scout (player only): spends its cost, discards it, and reveals the next `min(reveal, hidden)` hidden opponent cards in hand order. Events: `card_played`, `reveal`. Errors (in this order): `match_over`, `escape_pending`, `player_only`, `bad_card_index`, `wrong_card` (not a Scout), `not_enough_energy`, `nothing_hidden` (D66).
- `play_effect(card_index, target := NO_TARGET)` — plays an effect card for the current side: spends its cost, discards it, moves nothing. **Mark** (`target` ∈ `effect_targets(card_index)`): the piece is marked for the rest of the match; whoever is credited with it (capture, explosion or burn-out) gets +`bonus` on top of every other bonus (D114); a respawned Cat stays marked (D124). **Sap** (`target` = `NO_TARGET`): adds `cards.json: sap.amount` to the enemy's `sap_penalty` (Saps stack, D123). Events: `card_played`, then `mark` or `sap`. Errors (in this order): `match_over`, `escape_pending`, `bad_card_index`, `wrong_card` (not an effect card), `not_enough_energy`, `bad_target`.
- `escape(to: Vector2i)` — only while an escape is pending, `to` ∈ `escape_squares()`. The checked king moves there out of turn, with no card. The move resolves like any move: capture, points (+ Trophy Case), the escaping side's Powder Keg, win check. Adds `check_escape_cost` to `escape_penalty(side)`. No check is looked for afterwards (D56).
- `decline_escape()` — only while an escape is pending; the king stays in check (D58).
- `redraw()` — only when `can_redraw()`. Costs `redraw_cost`, discards the **whole** hand (Hold cards included, D8), draws a fresh hand (an opponent redraw hides cards again, D64). Repeatable while affordable.
- `end_turn()` — also the player's "skip". Burn ticks for this side's burning pieces (D24), discard non-Hold cards (D5), turn limit check (after the second side's turn of round `max_rounds`); when the opponent's turn ends and the match goes on, the opponent draws its next hand right away with new hidden cards (D63, D64); then the other side's turn starts: energy refill (minus escape and Sap penalties, floor 0; both then clear), from round 2 every Jester of that side switches form (D102); if a Jester that just flipped could now capture the enemy king, the check is offered exactly as after a card play (`check` event, pending escape for the defender, same budget, D126); draw to 5 (reshuffle when needed, D6; the opponent's hand is already full), no-move check (D14, with the flipped forms).
- `clone() -> ChessMatch` — deep copy (board, pieces with form / lives / start square / mark, decks, RNG state, pending escape, escape and Sap penalties, hidden opponent cards) for AI search; the copy plays out exactly like the original. Cards and `PieceData` are shared (immutable here). Cost ≈ 0.15 ms per clone and ≈ 0.25 ms of move generation per side (debug build) — for depth 2, clone once per own play and evaluate replies with `piece_moves()` / `piece_at()` on that clone rather than cloning per reply.

### Result (`result()` once `is_over()`)

```
{"winner": 0|1, "reason": "king"|"score"|"no_moves"|"turn_limit",
 "scores": [player, opponent], "rounds": int, "opponent_id": String,
 "shields_consumed": [PieceData uids of player pieces whose shield was used (capture or explosion)],
 "player_pieces_used": [PieceData uids of every deployed player piece],
 "player_pieces_moved": [PieceData uids of player pieces that moved at least once],
 "captured": [{"uid": PieceData uid, "side": owner, "type": String (type at capture), "by_side": credited side,
			   "points": int, "cause": "capture"|"explosion"|"burn_out"}]}
```
Turn limit: higher score wins, tie → opponent (D15). Both kings lost at once → the side that acted loses; both sides at target at once → the side that acted wins (D13).

### Events

Every event has `"type"`; most have `"side"` (the side it concerns). `uid` is the `MatchPiece.uid`.

| type | keys | when |
|---|---|---|
| `start_bonus` | side (credited), points, total, source ("rock") | in `initial_events()` before the first `turn_start`: the sum of the other side's `opponent_start_score` (one event per credited side, D105) |
| `turn_start` | side, round, escape_penalty | a side's turn begins |
| `energy` | side, energy, escape_penalty, sap_penalty | energy refilled at turn start: `energy = max(max_energy − escape_penalty − sap_penalty, 0)`; both penalties then reset to 0 |
| `jester_flip` | side, uid, square, form (new) | from round 2, after `turn_start` / `energy` and before the draw, for each Jester of the side starting its turn (D102) |
| `shuffle` | side, count | discard shuffled into the empty draw pile |
| `draw` | side, card_uid, card_type | one card drawn. The opponent's `draw` events have **no** `card_type` (D64) |
| `card_played` | side, card_index, card_uid, card_type, cost, energy (left) | first event of every legal `play`, `reveal` and `play_effect` |
| `mark` | side (player of the card), uid, square, bonus | after a Mark's `card_played`: the piece on `square` is marked (D114) |
| `sap` | side (player of the card), target_side, amount, penalty (target's total pending) | after a Sap's `card_played` (D123) |
| `reveal` | side, count (cards revealed), hidden (still hidden) | after the Scout's `card_played` |
| `move` | side, uid, piece_type, from, to, is_capture | the piece moved (not emitted when a shield blocks) |
| `shield_block` | side (defender), uid, square, cause ("capture"\|"explosion"), attacker_uid (-1 for explosions), attacker_square | a shield absorbed a capture; the attacker stays on `attacker_square` |
| `capture` | side (victim owner), uid, piece_type, square, by_side, points, cause ("capture"\|"explosion") | a piece was removed by a capture or an explosion. `points` include Trophy Case, the Mark bonus (D114) and, for a player piece, foresight's penalty (D68) |
| `explosion` | side (exploder), square (centre), squares (in-board neighbours) | Powder Keg goes off, before its `capture`/`shield_block` events |
| `score` | side, points, total | points credited (only when points > 0) |
| `respawn` | side (owner), uid, from (capture square), square (its start square), lives_left | after the capture's `capture` / `score` events (and the whole explosion): a Cat with a life left went back to its start square (D111) |
| `ignite` | side, uid, square, turns_left | a Fire piece moved for the first time (never an uncapturable piece, D107) |
| `burn_tick` | side, uid, square, turns_left | end of the owner's turn |
| `burn_out` | side (owner), uid, piece_type, square, by_side, points, cause "burn_out" | burned piece removed, credited to the opponent |
| `promotion` | side, uid, square, piece_type ("queen") | pawn reached the far rank |
| `check` | side (checked side), king_square, checkers (`Array[Vector2i]`), escape_squares (`Array[Vector2i]`), can_escape (bool), cost, budget | after a `play()` that leaves the match running, when the mover attacks the enemy king; also at a turn start after the `jester_flip` events (before the draw) when a Jester that just flipped could capture the enemy king (D126; other attackers never trigger it, a king left en prise stays so; `checkers` lists every attacker). `can_escape` false (no pending state) if no safe square or `budget` = max_energy − escape_penalty − sap_penalty < cost (D59, D123) |
| `escape` | side, uid, from, to, cost, penalty (total so far) | first event of `escape()`, followed by its `move` / `capture` / `explosion` / `score` / `match_over` events |
| `escape_declined` | side | the only event of `decline_escape()` |
| `redraw` | side, energy (left) | start of a `redraw()` |
| `discard` | side, card_uids | hand discarded (end of turn: Hold cards stay; redraw: whole hand) |
| `turn_end` | side, round | after the discard |
| `match_over` | winner, reason, scores, rounds | last event of the action that ended the match |
| `error` | reason | the only event of a rejected action |

### Rules resolved beyond DECISIONS.md

- A Fire piece whose attack is blocked by a Shield did not move, so it does **not** ignite.
- Fire's +2 applies only to the piece the Fire piece captures directly, not to pieces caught in its explosion.
- Burn-out is not a capture attempt: it ignores Shields and does not trigger Powder Keg. It does get the Trophy Case +1 from either side's Trophy Case (D27).
- Trophy Case: +1 per capture for each Trophy Case held by the capturer or the victim's owner (so +2 when both have it). Also applies to 0-value pieces (king, Fire pawn).
- Promoted pawns keep their piece set (a Fire pawn becomes a Fire queen worth 7) and their burn timer.
- Turn limit and round counting follow the side that moves first.
- Check escape: a square holding a shielded enemy piece is never an escape square (the shield would block the capture and the king would not move). Safe = no enemy piece could capture the king there with raw movement on the board after the move (Powder Keg blasts are not considered). A captured Cat that would respawn (`lives_left > 1` and its start square empty after the king moved; the king landing there blocks it) counts as back on its start square (D124). Checks are evaluated after every card play, so after a decline any further play by the checking side offers a new escape while the king stays attacked (D60).
- Cat respawn waits for the whole capture, explosion included: a Cat caught in a blast respawns after the blast, so it is never blown up twice by one move, and a start square the blast emptied counts as empty. A respawned Cat keeps its other state (burn timer, Mark, used Shield). Escape safety counts a Cat the escaping king captures as back on its start square when it would respawn there (D124); other blasts and respawns are not considered.
- Start bonuses (D105) are not checked against the target score until the first move's win check (D13).

## RunSession

Run layer: `scripts/core/run/` (`RunSession`, `MapGraph`) and `scripts/core/meta/` (`MetaStore`, `RunLogger`). Pure logic (`RefCounted`, no nodes), deterministic for a given seed (one `RandomNumberGenerator` per run). Used the same way by the UI and the sim bot. It never plays a match: it builds a setup for `ChessMatch.new(setup)` and consumes the result.

### Lifecycle

```gdscript
var meta := MetaStore.new()                 # user://meta.json (tests/sim: MetaStore.new("user://sim/meta.json"))
var logger := RunLogger.new()               # user://logs/      (tests/sim: RunLogger.new("user://sim/logs/"))
var run := RunSession.new(seed, meta, logger)   # meta/logger default to the above when null
# ... drive the phases below until run.is_over() ...
var next_run := RunSession.new(new_seed, meta, logger)   # one RunSession per run; unlocks live in meta
```

### Phases (`RunSession.Phase`)

```
POOL_SELECT -> SET_SELECT (back_to_piece_pool_select() returns, D100) -> ARTIFACT_SELECT (skipped when no artifact is unlocked, D40) -> MAP
MAP -> choose_node(): match/boss node -> MATCH_SETUP -> MATCH -> REWARD -> MAP
					  shop node       -> SHOP     -> MAP
					  coaching node   -> COACHING -> MAP
finish_match(): loss (any node)  -> RUN_END (+1 random artifact unlocked, D37)
				boss win         -> RUN_END (Fire and Pawn Horde unlocked, D94)
```

`run.phase` (enum), `run.phase_name()` ("MAP", ...), `run.is_over()` (phase == RUN_END).

### Results

Every action returns `{"ok": bool, "error": String}` (`error` is "" on success, a player-readable reason otherwise). An action called in the wrong phase, with a bad index, or that the player can't afford is refused and changes nothing. Queries never fail (they return empty values outside their phase).

### State (read only — change it through the actions)

| var | type | |
|---|---|---|
| `run_seed` | int | |
| `phase` | `Phase` | |
| `piece_set` | String | "" until chosen |
| `piece_pool_option` | String | "" until chosen (D89) |
| `artifacts` | `Array[String]` | chosen at run start, plus any bought in the shop |
| `collection` | `Array[PieceData]` | every piece owned, all in `piece_set`; upgrades live on the pieces |
| `deck` | `Array[CardData]` | the run deck |
| `points` | int | training points, never negative |
| `current_node` | String | "" before the first node |
| `visited` | `Array[String]` | node ids in order |
| `wins` | int | matches won |
| `map` | `MapGraph` | for drawing the map |
| `meta` | `MetaStore` | unlock store |
| `logger` | `RunLogger` | run log |

Starting collection = the piece pool option's `piece_pool_options.json: collection` (Pawn Horde: king + 11 pawns), else `economy.json: starting_collection`, in the chosen set (D90). Starting deck = one card per non-king piece type owned + one Move (Default: 6 cards, Pawn Horde: Pawn + Move, D93). Points start at `starting_points`.

### Piece set and artifacts

| call | returns | phase |
|---|---|---|
| `available_piece_sets()` | `[{id, name, desc, locked: bool}]` (all sets, Fire locked until unlocked) | any |
| `available_piece_pool_options()` | `[{id, name, desc, locked: bool, pieces: Array[String], pawn_ranks: Array[int], deck_size: int}]` playable piece pool options in config order (not `coming_soon`): Default, Pawn Horde, Medieval (D101). `pieces`: the starting collection's piece types in config order (D90); `pawn_ranks`: as `pawn_ranks()` for that piece pool option (D91); `deck_size`: the starting card deck's size (one card per non-king type + Move, D93). The same helpers build the real run | any |
| `default_piece_pool_option()` | String, `piece_pool_options.json: default` ("default") | any |
| `choose_piece_pool_option(id)` | result; step 1 (D100): sets `piece_pool_option`, goes to SET_SELECT. Refused (nothing changes): "Unknown piece pool: <id>", "Piece pool <id> is locked" | POOL_SELECT |
| `back_to_piece_pool_select()` | result; step 2's Back: returns to POOL_SELECT, `piece_pool_option` kept | SET_SELECT |
| `choose_piece_set(id, piece_pool_option_id = "")` | result; `""` = step 1's pick, else `default_piece_pool_option()`. Refused (nothing changes): unknown/locked set, unknown/locked piece pool option. Sets `piece_pool_option`, builds collection + deck, starts the run log (D95). Medieval's deck: Seer, Jester, Bounty Hunter, Cat, Pawn, Rock, Sapper, Move (M2). In POOL_SELECT it picks both at once (tests, tools) | POOL_SELECT, SET_SELECT |
| `available_artifacts()` | `[{id, name, desc}]` unlocked ones | any |
| `max_starting_artifacts()` | int (2) | any |
| `choose_artifacts(ids: Array)` | result; 0..max distinct unlocked ids | ARTIFACT_SELECT |

### Map

| call | returns |
|---|---|
| `available_nodes()` | `Array[String]` node ids selectable now (start nodes first; [] outside MAP) |
| `choose_node(id)` | result; moves to MATCH_SETUP / SHOP / COACHING. Into MATCH_SETUP it fixes the opponent setup (artifacts included) and rolls the holes (D75) |
| `current_node_info()` | `{id, floor, lane, type, opponent, next}` or {} |

`MapGraph` (from `config/map.json`): `floors()`, `start_nodes()`, `node_ids()`, `has_node(id)`, `node(id) -> {id, floor, lane, type: "match"|"shop"|"coaching"|"boss", opponent: String ("" for shop/coaching), next: Array[String]}`, `available_nodes(current_id)` ("" → start nodes), `nodes_on_floor(n)`.

### Roster and match (MATCH_SETUP → MATCH)

A roster is `Array` of `{"piece": PieceData, "square": Vector2i}`.

- `deploy_budget() -> int` (12).
- `deploy_pool() -> Array[PieceData]` — the pieces that may be deployed (D78, spec [random-piece-pool](specs/random-piece-pool.md)). In MATCH_SETUP: the king + the pool `choose_node()` drew (real collection pieces, collection order); in other phases the whole collection.
- `pool_size() -> int` — N = `economy.json: deploy_pool.size` (8) + each owned artifact's `pool_bonus` (Deep Bench +3, D87), ≥ 1), non-king pieces per pool (D79). Draw: guaranteed pieces, then weighted draws without replacement with the pool RNG (seeded from the run seed, D80) until N; a smaller deck gives all of it.
- `draw_weight(piece) -> float` — the one draw-weight hook (D82): 1.0 × the upgrade's `draw_weight` × each owned artifact's `draw_weights[type]`; ≤ 0 never drawn. `is_guaranteed(piece) -> bool` — holds `guaranteed` (Called Up, D81).
- `king_square() -> Vector2i` — `match.json: king_square` ((2, 0) = c1), where the king starts without the Travel Throne (D72).
- `has_free_king() -> bool` — `artifacts` has `free_king` (Travel Throne, D73).
- `pawn_ranks() -> Array[int]` — the run's piece pool option's `pawn_ranks` (Auto fill order), else `[match.json: pawn_rank]` = `[1]`; the default piece pool option's before a run starts (D91). Pawn Horde: `[1, 0]`.
- `allowed_deploy_squares(piece: PieceData) -> Array[Vector2i]` — the squares the piece may start on, ignoring occupancy (D71–D73, D91): a pawn (upgraded or not) every square of each `pawn_ranks()` rank, in that order, any other non-king piece every square of rank `piece_rank` (0), the king `[king_square()]`, or every square of ranks 0..`deploy_rows - 1` with the Travel Throne.
- `deploy_square_error(piece: PieceData, square: Vector2i) -> String` — "" if `allowed_deploy_squares(piece)` has the square, else the player-facing reason in board ranks 1–6 (D77): "Pawns can only start on rank 2" (several pawn ranks: "Pawns can only start on ranks 1-2"), "Your rook can only start on rank 1", "Your king starts on c1. The Travel Throne (shop) lets you move it", with the artifact "Your king can only start on ranks 1-2".
- `default_roster() -> Array[Dictionary]` — the "Auto" button (D74, D92), from `deploy_pool()` only: the king on `king_square()` (also with the Travel Throne), up to the pawn quota (the piece pool option's `auto_pawns`, else `economy.json: default_roster.pawns`) pawns (upgraded first) on the first pawn rank centre-out, then the highest `deploy_cost()` pieces that still fit the budget (upgraded first on ties) on the piece rank's free squares centre-out, then the rest of the quota on the other pawn ranks' free squares centre-out (never `king_square()`). With one pawn rank nothing overflows. Always valid.
- `validate_roster(roster) -> {ok, error, cost}` — pieces must be in the collection (matched by uid) and in `deploy_pool()` ("Your knight is not in this match's pool"), no duplicates, squares with x 0..5 and y 0..1, each on a square `deploy_square_error()` allows (its text is the error), squares unique, king present (free), total `deploy_cost()` ≤ budget (Deploy −1 and Fire −1 included). `cost` only on success.
- `match_holes() -> Array[Vector2i]` — the holes rolled by `choose_node()` for the coming match ([] without Sinkholes on either side, and outside MATCH_SETUP), for drawing on the setup board.
- `build_match_setup(roster) -> Dictionary` (MATCH_SETUP only; moves to MATCH). On failure returns `{"ok": false, "error": ...}` and stays in MATCH_SETUP; on success (no `ok` key):

```
{"seed": int,
 "player":   {"roster": [{"piece": PieceData, "square": Vector2i}], "deck": Array[CardData], "artifacts": Array[String]},
 "opponent": {"id": "easy"|"medium"|"medieval"|"boss", "name": String, "difficulty": String, "search_depth": int, "random_chance": float,
			  "hidden_cards": int, "roster": [{"piece": PieceData (standard), "square": Vector2i}], "deck": Array[CardData], "artifacts": Array[String]},
 "holes": Array[Vector2i]}   # match_holes(), always present, possibly empty
```
Player pieces and cards are **copies** (same uid) so the match can never change the run. Opponent squares come from `opponents.json` ([x, y], y = 4..5); opponent artifacts are `artifact_count` distinct random ids from `artifacts.json: opponent_pool` (D30, D69), picked by `choose_node()`; `hidden_cards` comes from `opponents.json` (missing → `match.json: opponent_hidden_cards`). Floor 4 (L4, M4, R4) is `medieval`, "Lord Brannoc" (D120, D121). The setup never adds Mark / Sap cards: a deployed Bounty Hunter / Sapper (and its `extra_mark` / `extra_sap` upgrade) adds them in `ChessMatch` (D113), so the player deck is the run deck.

- `finish_match(result) -> result` (MATCH only). `result`:
```
{"winner": 0|1 (0 = player), "reason": String, "scores": [player, opponent],
 "shields_consumed": [player PieceData uids], "player_pieces_used": [player PieceData uids],
 "player_pieces_moved": [player PieceData uids]}
```
Only `winner` is required. Effects: pieces in `shields_consumed` that still have "shield" lose it (D20, win or loss); win → +`win_points` (2), `wins` + 1; the match is logged; then non-boss win → REWARD, boss win → unlock `piece_sets.json: boss_unlock` (Fire) and every `piece_pool_options.json: boss_unlock` id (Pawn Horde) → RUN_END (D94), loss → unlock one random artifact → RUN_END.

### Reward (REWARD → MAP)

- `reward_offers() -> Array[CardData]` — `reward_choices` (3) distinct random card types from `reward_card_pool` plus the run's piece pool option `extra_cards` (Medieval: the six new move cards; D118), no upgrade.
- `take_reward(index)` — adds that card to the deck.
- `skip_reward()` — +`reward_skip_points` (1).

### Shop (SHOP → MAP)

- `shop_offers() -> {"cards": [{"card": CardData, "price": int, "sold": bool}], "pieces": [{"piece": PieceData, "price": int, "sold": bool}], "artifacts": [{"id": String, "price": int, "sold": bool}], "upgrades": [{"piece": PieceData, "upgrade": String, "upgrade_name": String, "price": int, "sold": bool}], "remove_price": int, "removes_left": int}` — generated once on entering the shop (3 distinct cards from `shop.card_pool` plus the run's piece pool option `extra_cards` (D118), priced by rarity — the only source of Scout cards, D70 — 2 distinct pieces in the run's set priced from `piece_prices`, every `shop.artifact_pool` id the player doesn't own, priced from `artifact_prices`: the Travel Throne, 3, D73, and Deep Bench, 4, D87, and `shop.upgrade_offers` (1) shop-only piece upgrades from `shop.upgrade_pool` on distinct random unupgraded non-king collection pieces that can take at least one of them, then a random one they can take: the type is not in the upgrade's `not_for` (Called Up skips pawns, D86) and, if it has `only_for`, is in it (+1 Mark card `extra_mark` only on a Bounty Hunter, +1 Sap card `extra_sap` only on a Sapper, D117); priced from `upgrades.json`: Called Up, +1 Mark, +1 Sap, 3 each, D81, D117).
- `buy_card(index)`, `buy_piece(index)`, `buy_artifact(index)` — each offer once; refused with "Not enough points ..." when short. A bought piece does not add a card (D34). A bought artifact joins `artifacts` for the rest of the run (refused with "You already own the ..." if it is owned); logged as `purchase_artifact` `{node, artifact, price}`.
- `buy_upgrade(index)` — puts the offer's upgrade on its (real) collection piece; refused when sold, short of points, or the piece already has an upgrade or left the collection. Logged as `purchase_upgrade` `{node, piece, price}`.
- `remove_card(card_uid)` — `removes_per_visit` (1) per shop, price `remove_price`, refused when the deck would drop below `min_deck_size` (4) or the card is the last Move card (D53).
- `leave_shop()`.

### Coaching (COACHING → MAP)

- `coaching_offers() -> [{"kind": "card"|"piece", "item": CardData|PieceData (the real deck card / collection piece), "upgrade": String, "upgrade_name": String, "price": int, "state": "open"|"accepted"|"declined"}]` — generated once on entering: up to 3 deck cards then up to 3 collection pieces that have no upgrade (fewer if fewer are eligible, D21), each with a uniformly random upgrade of its kind (never a `shop_only` one: Called Up, +1 Mark, +1 Sap, D81, D117); price from `upgrades.json`.
- `accept_coaching(index)` — pays and applies the upgrade; refused if not open, not affordable, or the item already has an upgrade (max one per item).
- `decline_coaching(index)` — closes that offer.
- `coaching_removal() -> {"price": int, "removes_left": int, "min_pieces": int}` (`{}` outside COACHING) — `coaching.piece_remove_price` (1), `piece_removes_per_visit` (1), `deploy_pool.min_pieces` (4).
- `remove_piece(piece_uid)` — takes the piece out of the collection for good (D83); refused for the king, below `min_pieces` non-king pieces, with no removals left or short of points. Closes an open coaching offer for that piece. Logged as `remove_piece` `{node, piece, price}`.
- `leave_coaching()` — open offers may be left undecided.

### Run end (RUN_END)

- `unlock_result() -> {"kind": "artifact"|"piece_set", "id": String ("" if nothing new was left), "is_new": bool, "text": String}` ({} before the run ends). A boss win (`kind` "piece_set") adds `"set_is_new": bool` and `"piece_pool_options": [{"id", "name", "is_new"}]`; `is_new` is true if the set or any piece pool option is new, `text` has one line per unlock joined by "\n" ("New piece set unlocked: Fire\nNew piece pool unlocked: Pawn Horde", "Pawn Horde was already unlocked.") (D94).
- `summary() -> {"result": "won"|"lost", "boss_defeated": bool, "floors_cleared": int, "floors_total": int, "wins": int, "points": int, "piece_set": String, "piece_pool_option": String, "artifacts": [..], "visited": [..], "deck": [CardData.to_dict()], "collection": [PieceData.to_dict()], "upgraded_pieces": [PieceData.to_dict()], "unlock": unlock_result()}`.

### MetaStore (`scripts/core/meta/meta_store.gd`)

`MetaStore.new(path = "user://meta.json")` loads immediately; missing/corrupt file or unknown ids → defaults (`piece_sets.json: default_unlocked`, no artifacts). Vars `unlocked_piece_sets`, `unlocked_artifacts`, `unlocked_piece_pool_options` (`Array[String]`; piece pool options default to `piece_pool_options.json: default_unlocked`, a save without `unlocked_piece_pool_options` keeps them, D99). `is_piece_set_unlocked(id)`, `is_artifact_unlocked(id)`, `is_piece_pool_option_unlocked(id)`, `unlock_piece_set(id) -> bool` (true if new), `unlock_piece_pool_option(id) -> bool` (true if new; unknown or already unlocked → false), `unlock_random_artifact(rng) -> String` ("" if all unlocked), `load_from_disk()`, `save() -> bool`, `reset_to_defaults()` (memory only). Unlocks save immediately.

### RunLogger (`scripts/core/meta/run_logger.gd`)

`RunLogger.new(directory = "user://logs/")`. RunSession calls it (`start_run(run_seed, piece_set, artifacts, piece_pool_option)`); other code only reads. One file per run, `run_<yyyymmddThhmmss>_<seed>.json` (suffix `_2`, ... if taken), rewritten after every entry:
```
{"seed", "started_at", "finished_at", "piece_set", "piece_pool_option", "artifacts",
 "matches": [{"node", "floor", "opponent", "result": "win"|"loss", "reason", "scores",
			  "deck": [card dicts at the win/loss], "roster": [piece dicts + "square": [x, y]],
			  "pieces_used": [roster piece dicts, pre-match upgrades], "pieces_moved": [roster piece dicts, pre-match upgrades],
			  "shields_consumed": [uids], "points_after"}],
 "events": [{"kind": "reward"|"reward_skip"|"purchase_card"|"purchase_piece"|"purchase_artifact"|"remove_card"|"upgrade", "node", "card"|"piece"|"artifact", "price"|"points"}],
 "summary": RunSession.summary()}
```
`stats.json` in the same folder: `{"runs", "boss_wins", "runs_per_piece_set", "boss_wins_per_piece_set", "match_wins_per_piece_set", "match_losses_per_piece_set", "match_wins_per_deck_size"}`. `run_file_path`, `run_data()`, `load_stats()`, `stats_path()` for reading.

## MatchAI

`scripts/core/ai/match_ai.gd` — plays one side of a `ChessMatch` (D41, D9, D42). Pure logic (`RefCounted`); never mutates the match it is given (it searches on `clone()`s). Deterministic for a given match and RNG seed. The sim bot (`tools/sim/`) uses it for both sides.

```gdscript
var ai := MatchAI.new(ChessMatch.OPPONENT, setup["opponent"]["search_depth"], setup["opponent"]["random_chance"], rng, setup["opponent"]["deck"])
# the AI acts on its own turn, and out of turn whenever it must answer a check (D57)
while not game.is_over() and (game.pending_escape_side() == ChessMatch.OPPONENT
		or (game.pending_escape_side() == -1 and game.current_side() == ChessMatch.OPPONENT)):
	var action := ai.choose_action(game)        # decide (a few ms)
	var events := MatchAI.apply_action(game, action)   # perform it; animate the events
```

| call | returns |
|---|---|
| `MatchAI.new(side, search_depth, random_chance, rng: RandomNumberGenerator, deck: Array = [])` | the RNG is used for random plays and tie-breaks (share one per match or per sim) |
| `choose_action(match)` | When `match.pending_escape_side() == side` (whoever's turn it is): `{"kind": "escape", "to": Vector2i}` (`to` ∈ `escape_squares()`) or `{"kind": "decline_escape"}`. Otherwise, on this side's turn: `{"kind": "play", "card_index", "from", "to"}`, `{"kind": "effect", "card_index", "target": Vector2i}` (Mark / Sap, D116; `target` is `ChessMatch.NO_TARGET` for Sap), `{"kind": "redraw"}` or `{"kind": "end_turn"}`. Always legal right now: a play is an entry of `legal_plays(side)`, an effect an entry of `effect_plays(side)`, redraw only when `can_redraw()`, end_turn only when no move or effect play exists. Called when this side can't act (match over, the other side's turn or escape) it `push_error`s and returns end_turn. |
| `MatchAI.apply_action(match, action)` (static) | the events of `play` / `play_effect` (kind `"effect"`) / `redraw` / `end_turn` / `escape` / `decline_escape` |
| `evaluate(match)` | float, static score of the position from this side's view |
| `side`, `search_depth`, `random_chance` | read-only vars |

Behaviour:
- One card per call (the caller loops until the turn ends; every play, effects included, spends a card, so a turn always ends). Never ends the turn or redraws while a move or effect play exists (D116: `can_redraw()` is false then anyway). When nothing is playable it redraws only if `can_redraw()` and the energy left after the redraw still pays for the cheapest card in its deck (a 0-cost card counts); otherwise it ends the turn. Pass the side's match deck as the optional 5th constructor argument `deck` (e.g. `setup["opponent"]["deck"]`); without it the AI judges by the cheapest card in its hand.
- **Check escape** (D56–D62): escapes to the safe square with the best `evaluate` minus king safety, unless the king is shielded (the capture only costs the shield, `shield_bonus`): then it declines. An unshielded king always escapes, even from a checker with 0 energy left (Cheaper cards can cost 0). `random_chance` does not apply to escapes.
- With probability `random_chance`: a uniformly random entry of `legal_plays` + `effect_plays`.
- Otherwise every distinct (from, to) is simulated once with the cheapest card that can make it (a specific card before Move on ties), via `clone()` + `play()` — so Fire, shields, Powder Keg, holes, promotion, Jester forms, Rocks, Cat respawns, Mark bonuses and wins are exactly the engine's. Every distinct effect (card type, target) is simulated the same way with `play_effect()` and scored by the same terms below (D122), so Mark / Sap win only when no move is better — or when they set up a win (e.g. Mark, then a capture whose bonus reaches `target_score`).
- If its play gives a check the enemy can escape, the clone resolves it with a cheap model of the defender (decline if its king is shielded, else escape onto the most valuable capture, first square on ties) before anything is evaluated — so a check is never mistaken for a won king.
- Every depth: value = `evaluate` after its play − `energy_weight` × card cost − **king safety** (below). Ties within `tie_epsilon` are broken with the RNG.
- Depth 2 adds:
  - **Follow-up win**: if, still on its own turn, a card left in hand can then take the enemy king or a piece that reaches `target_score` (confirmed by playing it on a clone), the play is worth `follow_up_win_factor` × `win_score` (a sure win: the enemy can't answer in between). This lets it play 2-card combos.
  - **Best single reply**: subtracts the opponent's best reply, where a reply is **any** raw piece move (`piece_moves`, the AI can't see the hand); only captures count, computed statically (shield, Fire/Trophy Case points, Mark bonus, the opponent's Powder Keg blast — Rocks skipped —, a pawn capture that promotes, D13 king/score wins). A Cat that will respawn (a life left and its start square empty after the capture; the capturer landing there blocks it, D111) costs only the points, not its material.
- New pieces in the static estimates (D122): attack probes use the attacker's `movement_type()` (a Jester's form), the Seer's range and the Cat's leap; a piece that can't capture (Rock) never attacks, and an uncapturable one is never a victim and blocks lines like any piece. The enemy's raw moves are taken with its Jesters already switched when its next move starts a new turn of its own from round 2 on (D102, timing from `first_side()`); after our escape (the enemy continues its turn) they keep their form. When our king is attacked and the enemy's next turn starts with a Jester flip, the AI ends the turn on a clone: only if the engine then offers us an escape (a just-flipped Jester gives check, a safe square exists, the budget covers it, D126) is the attack escapable — scaled by `escapable_threat_factor` and not counted as a lost king in the best-reply search. Any other attack on the king stays a full loss.
- An escape can be pending right after `end_turn()` (a flip check, D126): the caller then asks the checked side's AI, as for any pending escape.
- King safety (D4: the enemy plays several cards per turn, which one reply can't see), on a static board:
  - `king_threat_penalty` if some enemy piece can capture the king within min(`threat_horizon_moves`, enemy max energy ÷ cheapest card cost) raw moves (1: it already attacks; 2: one move onto a square attacking it — capturing a blocker included — then the capture; a pawn reaching the last rank attacks as a queen). A 2-move threat passes through a check, so it is scaled by `escapable_threat_factor` while this side's escape budget (max energy − `escape_penalty` − `sap_penalty`, D123) still covers `check_escape_cost`.
  - Its `threat_targets` pieces (queen, rook) that an enemy piece can take right now: `piece_threat_factor` × (`score_weight` + `material_weight`) × value each. Shielded pieces are ignored.
  - `king_exposure_weight` per square a queen standing on the king's square could reach (open lines around the king).
- `evaluate`: ±`win_score` once the match is over; else `score_weight` × score difference + per side (own − enemy): `material_weight` × `value()`, `shield_bonus` per active shield, `advance_weight` × ranks advanced (non-king pieces), `escape_energy_weight` × the other side's `escape_penalty` (energy it loses next turn; so making the enemy escape is worth something and escaping costs), `sap_weight` × the other side's `sap_penalty` (D123, the same idea for Sap), − `mark_weight` × `mark_bonus()` per own marked non-king piece (a Mark on a king is worth nothing: its capture wins anyway), and a burning piece costs `burn_pending_factor` × (`score_weight` + `material_weight`) × its value (it will burn out into enemy points).
- Weights: `config/ai.json` (`move_delay_seconds` is for the UI only).
- Speed (debug build, measured by the sim and `test_depth_two_decisions_are_fast`): depth 2 ≈ 2.0–2.3 ms average, ≈ 20–25 ms worst case per decision over 100 simulated runs incl. Medieval runs (engine `clone()` + `play()` is about half of it).

### Sim bot

`/Applications/Godot.app/Contents/MacOS/Godot --headless -s tools/sim/run_sim.gd -- --runs=100 --seed=1` — plays full runs with random-but-valid run choices (piece set incl. Fire once unlocked, artifacts, map, rewards, shop buys/removes, coaching, default or random rosters) and `MatchAI` on both sides (the player bot cycles depth 2 / depth 2 + 10 % random / depth 1 + 20 % random). Writes only under `user://sim/cli/` (wiped at start; meta persists across the runs of one invocation). Answers every pending check through the checked side's AI (15 % of the time with a random escape/decline instead). Checks every action (no error results, AI contract — while an escape is pending only escape to an offered square or decline is accepted, match invariants incl. escape penalties never negative, turn-start energy = max(max energy − escape penalty − sap penalty, 0), one king per side, no unpromoted pawn on the far rank, deck sizes equal to the setup deck plus the D113 added cards counted from the rosters (`expected_deck_size()`) and scores equal to the summed `score` + `start_bonus` events (initial events included), termination, no engine/script errors), every run reaching RUN_END within a step cap, and the run logs. Prints a summary (incl. checks, checks with no escape, checks from Jester flips (D126), escapes, declines, runs per piece pool option with "medieval runs: N", upgrades bought by id, Medieval event counts, matches per opponent); exit code 0 only with zero failures. The driver is `tools/sim/sim_driver.gd` (also used by `tests/integration/test_sim_smoke.gd`).
