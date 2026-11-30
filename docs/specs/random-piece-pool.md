# Random Piece Pool

Source: Miro board "TODO: IDEA FOR new Piece POOL" and its "Clarifications 2026-11-29" sticky. Decisions D78–D87.

## Goal
Each match the player no longer picks from every piece they own. Entering a match node draws a random **pool** from the run's piece deck (the collection), and only pool pieces can be deployed. The deck persists through the run: the shop adds pieces and can guarantee one in every pool, coaching can remove one.

## Flow
1. The player picks a match node on the map. The run fixes the opponent and holes (D75) and draws the pool.
2. The setup screen lists only the pool (king included) and Auto picks only from it.
3. The player deploys pool pieces at their usual deploy cost (budget 12). The match plays as before.
4. Win, reward, back to the map. Shop and coaching visits change the deck; later pools come from the changed deck.

## Rules
- P1. **Deck** = `RunSession.collection` (starting deck `economy.json: starting_collection`). The king is always in the pool and is not part of the draw.
- P2. **Pool size** N = `economy.json: deploy_pool.size` = 8 (clamped to ≥ 1), so a pool is 8 pieces + the king. N counts non-king pieces. Every owned artifact's `pool_bonus` adds to N: **Deep Bench** (shop artifact, price 4) gives +3, so 11 + the king. (Changed from "deploy points + buffer" on request: 8 pieces may cost less than the 12-point budget.)
- P3. **Draw**: when the run enters MATCH_SETUP: every guaranteed piece first, then weighted draws **without replacement** from the other non-king pieces until the pool has N pieces. The pool keeps collection order. A deck with N or fewer non-king pieces gives all of them. A pool may lack whole piece types.
- P4. **RNG**: draws use a dedicated RNG seeded from the run seed (`hash("deploy_pool:<seed>")`), so a seed always gives the same pools and the pool never shifts the run's other rolls (shops, holes, match seeds).
- P5. **Guarantee**: the shop sells the piece upgrade **Called Up** (`upgrades.json: piece.guaranteed`, price 3, `shop_only`) on a random unupgraded piece of the collection that is neither the king nor a pawn (`not_for: ["pawn"]`) (`economy.json: shop.upgrade_offers` = 1 per visit, ids from `shop.upgrade_pool`). While a piece holds it, it is in every pool, even past N. Like any upgrade it takes the piece's single upgrade slot. Coaching never offers it. A deck with only pawns gets no offer.
- P6. **Coaching removal**: coaching may take one piece out of the deck for good (`economy.json: coaching.piece_removes_per_visit` = 1, `piece_remove_price` = 1 point). Never the king, never leaving fewer than `deploy_pool.min_pieces` = 4 non-king pieces. An open coaching offer for the removed piece is closed.
- P7. **Draw weights**: one hook, `RunSession.draw_weight(piece) -> float`. 1.0 by default (uniform), times `upgrades.json: piece.<upgrade>.draw_weight` and, for every owned artifact, `artifacts.json: artifacts.<id>.draw_weights.<piece type>`. Weight ≤ 0 = never drawn (a guarantee still wins). No shipped upgrade or artifact sets a weight yet.
- P8. Outside MATCH_SETUP no pool exists and `deploy_pool()` is the whole collection, so rosters can still be checked ahead of a match.

## API (RunSession)
- `deploy_pool() -> Array[PieceData]` — MATCH_SETUP: the king + the drawn pieces (real collection pieces, collection order); otherwise the whole collection.
- `pool_size() -> int` — N.
- `draw_weight(piece) -> float`, `is_guaranteed(piece) -> bool`.
- `default_roster()` and `validate_roster()` use `deploy_pool()`; validation refuses a piece outside it: "Your knight is not in this match's pool".
- `shop_offers()["upgrades"] = [{"piece": PieceData, "upgrade": String, "upgrade_name": String, "price": int, "sold": bool}]`; `buy_upgrade(index)` (SHOP; refused when sold, unaffordable, or the piece already has an upgrade or left the collection). Logs `purchase_upgrade`.
- `coaching_removal() -> {"price", "removes_left", "min_pieces"}` (`{}` outside COACHING); `remove_piece(piece_uid)` (COACHING). Logs `remove_piece`.

## UI
- Setup screen: the list shows `deploy_pool()` only (the pawn stack counts pool pawns), with a line saying the pool size, e.g. "Pool: 14 of 16 pieces drawn this match".
- Shop: an UPGRADES offer row (piece token, "Called Up" on the piece, desc, Buy) with the usual price / can't afford / Sold states.
- Coaching: a "Remove a piece" service (price, removes left) that opens a piece chooser like the shop's card removal; king not offered.

## Acceptance criteria
See docs/PLAN.md (A1–A7).

## Key tests
- `tests/unit/run/test_deploy_pool.gd`: draw size and N > points, no replacement, seeded determinism, pool independent of other rolls, small deck, pool-only validation and Auto, missing types, shop guarantee offer and purchase, guarantee in every pool and past N, coaching removal and refusals, weighting hook.
- `tests/integration/test_ui_deploy_pool.gd`: map → match → pool → deploy → win → map through the UI.
