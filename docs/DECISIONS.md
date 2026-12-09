# Decisions

Choices made where [SPEC.md](SPEC.md) is silent or vague. Numbers live in `config/`.
Code cites these by number, so numbers are never reused. Removed decisions stay, marked **Removed**.

## Board
- D1. Squares are `Vector2i(x, y)`: x = file 0–5, y = rank 0–5. Player owns ranks 0–1 (pawns move +y), opponent ranks 4–5.
- D2. The player moves first (`match.json: player_moves_first`).
- D3. Opponent rosters and squares are fixed in `opponents.json`.

## Turns, cards, energy
- D4. A turn: refill energy, draw to hand size, play any number of cards (one card = one move), end the turn.
- D5. End of turn discards every card without Hold. Hold cards count toward the hand size.
- D6. Empty draw pile → shuffle the discard in. Both empty → stop drawing.
- D7. A card is playable if affordable and it has a legal move.
- D8. Redraw (`redraw_cost`) only when nothing is playable: discards the whole hand (Hold too), draws 5. Repeatable.
- D9. Skip turn ends the turn. The AI never skips with a playable card; it redraws only if it can still afford its cheapest card afterwards.
- D10. Each match starts with a fresh shuffled copy of the deck. The opening hand takes Book cards first.
- D11. Cost −1 can't go below 0.
- D12. Promoted pawns are queens for the rest of the match only.

## Winning a match
- D13. After a move: resolve capture (+ explosion), score, then check king captured, then target score. Both kings die → the mover loses. Both reach target → the mover wins.
- D14. A side with no legal piece move at its turn start loses (cards ignored).
- D15. After `max_rounds` rounds the higher score wins; a tie goes to the opponent.

## Movement
- D16. Standard moves; pawns step 1, capture diagonally, promote to queen. No castling, en passant or checkmate (see D56).
- D17. Range +1: king up to 2 in a line; pawn up to 2 forward; knight also leaps (±3,±1)/(±1,±3). No effect on rook, bishop, queen.
- D18. Holes block landing and sliding; knights jump over them.

## Upgrades
- D19. Upgrades stay on the card/piece for the run.
- D20. Shield: the attack fails, the attacker stays, the card is spent, the shield is gone for the run (slot freed). Explosions eat shields too.
- D21. Coaching offers only unupgraded items, upgrade picked at random, up to 3 offers.

## Piece sets
- D22. The chosen set applies to the whole collection, shop pieces included. Opponents use Standard.
- D23. Fire: the king is not Fire (`king_is_fire`). Fire pawns are worth 0.
- D24. Fire burn: a Fire piece ignites on its first move with `burn_turns`, loses 1 at the end of each of its owner's turns, and at 0 is removed and scored for the opponent. No reset.
- D25. Fire's +2 applies to any capture by a Fire piece.

## Artifacts
- D26. Artifacts and pools in `artifacts.json`. Pick up to `max_starting_artifacts` unlocked ones at run start.
- D27. Trophy Case: +1 for every capture credited to the owner, and +1 for every one of the owner's pieces credited to the opponent (normal, explosion or burn-out). Both sides own it → +2.
- D28. Sinkholes: 2–4 holes on empty squares of ranks 2–3 (rolled at setup, D75).
- D29. Powder Keg: when the owner captures, the 8 surrounding squares explode (both sides, not the attacker), no chains. Each victim scores for its owner's opponent.
- D30. The boss gets `artifact_count` = 3 distinct artifacts from `opponent_pool` (D69). Easy and Medium get none.

## Economy and run
- D31. Start with 0 points. Win = +2. Reward: pick 1 of 3 card types, or skip for +1.
- D32. Rook and Queen cards are rare (3 in the shop), others normal (2).
- D33. Shop per visit: 3 cards, 2 pieces, 1 card removal, each bought once. Deck never below `min_deck_size`.
- D34. Buying a piece adds no card.
- D35. Map: 7 floors, 3 lanes, in `map.json`. Every path has 4 matches, 1 shop, 1 coaching and the boss (unit-tested). Floors 1–2 Easy, 3–6 Medium.
- D36. **Removed** (pawns on either back rank): replaced by D71–D72.
- D37. Losing unlocks one random locked artifact. Beating the boss unlocks Fire. Both end on the summary screen.
- D38. Unlocks persist in `user://meta.json`. Mid-run state is not saved.
- D39. Run logs: `user://logs/run_<timestamp>_<seed>.json` plus `stats.json` (wins per piece set and deck).
- D40. Piece-set step always shown (Fire locked until unlocked). Artifact step skipped when nothing is unlocked.

## AI
- D41. The AI picks one card play at a time, searching `search_depth` plies against any legal reply (it can't see the player's hand). `random_chance` plays a random move. Weights in `ai.json`.
- D42. The same AI plays the player side in the sim bot.

## Implementation details
- D43. A Fire piece blocked by a Shield didn't move, so it doesn't ignite.
- D44. Fire's +2 applies only to the direct capture, not explosion victims.
- D45. A burn-out ignores Shields and Powder Keg but counts for either side's Trophy Case (D27).
- D46. Trophy Case also counts 0-value captures.
- D47. A promoted pawn keeps its set and burn timer.
- D48. Match results list deployed (`player_pieces_used`) and moved (`player_pieces_moved`) pieces.
- D49. Used shields are removed after the match, won or lost.
- D50. **Removed** (old default roster): replaced by D74.
- D51. Shop and reward offers in one visit are distinct types. Shop pieces use the run's set.
- D52. Coaching may offer the king any upgrade.
- D53. The shop can't remove the last Move card.
- D54. Invalid squares passed straight to ChessMatch assert; RunSession validates first.
- D55. AI king safety: the evaluation penalises pieces (king most) capturable within 2 moves, plus king exposure; at depth 2 a card in hand that takes the king or reaches the target counts as a win.

## Check escape
- D56. Check: after a card play, if a piece of the mover could capture the enemy king, it is in check. A shielded king can still be in check.
- D57. Escape: the checked king may move once, out of turn, no card, to a square not attacked by the enemy (capturing is allowed). It resolves like any move. Then the checking side continues.
- D58. The escape is optional.
- D59. Cost: `check_escape_cost` = 1 energy off the escaping side's next turn, only while that budget covers it.
- D60. Each check in a turn offers its own escape.
- D61. A square with a shielded enemy is never an escape square.
- D62. "Safe" = no enemy can capture the king there after the move. Explosions are ignored.

## Opponent card visibility
Spec: [specs/opponent-card-visibility.md](specs/opponent-card-visibility.md).
- D63. The opponent draws at match start and at the end of its own turn, so its next hand exists during the player's turn.
- D64. On each new opponent hand the last N cards are hidden, N = clamp(`hidden_cards` − foresight `amount`, 0, hand size). Marks don't move when cards are played. The UI reads only `visible_opponent_hand()` / `hidden_card_count()`.
- D65. `opponent_hidden_cards` = 1 is the default; per-opponent `hidden_cards` overrides it (negative → 0).
- D66. Scout (cost 1, `reveal` 2): reveals the next hidden cards; refused when nothing is hidden. Not a move: never in `legal_plays`, doesn't block redraw, never played by the AI or opponent.
- D67. Reveals last for the current opponent hand only.
- D68. Deep Vision (`foresight`): +1 visible card per opponent hand; every player piece credited to the opponent gives it +`penalty` (0-value pieces too).
- D69. Deep Vision is in `unlock_pool`, not `opponent_pool`.
- D70. Scout is shop-only.

## Match setup
Spec: [specs/match-setup-rules.md](specs/match-setup-rules.md).
- D71. Player pawns start only on rank `pawn_rank` = 1, other pieces only on `piece_rank` = 0. Opponents mirror this (config test only).
- D72. The king starts fixed on `king_square` = (2, 0).
- D73. Travel Throne (`free_king`): shop artifact, price 3, offered until owned; the king may start on any free square of ranks 0–1.
- D74. Default roster ("Auto"): king on `king_square`, up to `default_roster.pawns` pawns on rank 1 centre-out (upgraded first), then the most valuable non-pawns on rank 0.
- D75. Entering match setup fixes the opponent's setup and rolls holes (D28) with the run RNG; the match uses exactly those. ChessMatch rolls its own only if a setup has no `"holes"`.
- D76. Unupgraded pawns show as one "Pawns ×N" row; upgraded pawns keep their own rows.
- D77. Placement errors state the rule using board rank numbers (1–6), from `RunSession.deploy_square_error()`.

## Random piece pool
Spec: [specs/random-piece-pool.md](specs/random-piece-pool.md).
- D78. Entering a match node draws a pool from the `collection`; only pool pieces (plus the king) can be deployed. Outside MATCH_SETUP the pool is the whole collection.
- D79. N = `deploy_pool.size` = 8 non-king pieces (+ D87), at least 1. A deck of N or fewer gives all of it.
- D80. Pools use their own RNG seeded from the run seed.
- D81. Called Up (`guaranteed`, shop-only, price 3): its piece is always in the pool, even past N. Uses the upgrade slot; never offered by coaching.
- D82. `RunSession.draw_weight(piece)`: 1.0 × the upgrade's and artifacts' weights; ≤ 0 never drawn.
- D83. Coaching can remove 1 piece per visit for 1 point: never the king, never below `min_pieces` non-king pieces.
- D84. The starting deck is unchanged `starting_collection`.
- D85. Pool draws are not logged.
- D86. Called Up is never offered on pawns (`not_for` in `upgrades.json`).
- D87. Deep Bench (`deep_bench`): shop-only artifact, price 4, `pool_bonus` +3 to N.

## Map
- D88. One start node: the centre node `M1`, which leads to all three floor-2 nodes.

## Piece pool options (piece type select)
Spec: [specs/piece-type-select.md](specs/piece-type-select.md).
- D89. The start screen's top row (the brief's "piece type") is a **piece pool option** (`piece_pool_option` in code and config, "Piece pool" on screen): it decides the collection the match pools are drawn from; the bottom row (the brief's "deck modification") stays the **piece set** (`piece_set` ids), because "deck" is the card deck.
- D90. Piece pool options live in `piece_pool_options.json`. Default has no `collection` and uses `economy.json: starting_collection`; Pawn Horde's collection is the king + 11 pawns.
- D91. A piece pool option's `pawn_ranks` lists where its pawns may start (Auto fill order). Default: `[pawn_rank]`. Pawn Horde: `[1, 0]` (board ranks 2 and 1). King (D72–D73) and non-pawn (D71) rules are unchanged.
- D92. Auto: pawns on the first pawn rank up to the quota (`auto_pawns`, else `default_roster.pawns`), then non-pawns on the piece rank, then the rest of the pawn quota on the other pawn ranks' free squares. With one pawn rank this is D74. Pawn Horde's quota is 11.
- D93. The starting card deck keeps its rule (one card per non-king type + Move): Pawn Horde starts with Pawn + Move. `min_deck_size` only limits card removal.
- D94. A boss win unlocks `piece_sets.json: boss_unlock` (Fire) and every `piece_pool_options.json: boss_unlock` id (Pawn Horde). Temporary; the trigger stays in config. `unlock_result()` keeps the piece-set keys and adds `set_is_new` and `piece_pool_options`.
- D95. Any unlocked piece pool option goes with any unlocked piece set. Default and Standard are preselected (how the run starts: D100).
- D96. `coming_soon` piece pool options (`piece_pool_options.json`, empty since Communist was dropped) and filler tiles up to `ux.json: start_select.tiles_per_row` (4) are locked placeholders; nothing of their rules is implemented.
- D97. Every piece pool option uses the same pool size, deploy budget, shop, coaching and opponents. A Pawn Horde may buy other pieces in the shop; Called Up is never offered on pawns (D86), so a pawns-only Horde gets no upgrade offer.
- D98. The sim bot picks a random unlocked piece pool option and piece set.
- D99. `meta.json` gains `unlocked_piece_pool_options`; a save without it loads the default piece pool options.
- D100. The start is two screens: step 1 `POOL_SELECT` picks the piece pool option, step 2 `SET_SELECT` the piece set, artifacts become step 3. Picking a tile confirms it and moves on; the current choice is preselected and focused. Back on step 2 returns to step 1 with its choice kept. `choose_piece_set()` still works from step 1 and then picks both at once, so tests, tools and Default + Standard callers are unchanged.

## Medieval pieces
Spec: [specs/medieval-pieces.md](specs/medieval-pieces.md).
- D101. Medieval is a piece pool option (`piece_pool_options.json: options.medieval`) in `default_unlocked`: king, seer, 2 jesters, bounty hunter, 2 cats, 3 pawns, rock, sapper. A save without it still gets it (defaults are merged in, D99).
- D102. A Jester starts as a knight (`forms[0]`) and is a knight on its owner's first turn; from round 2 on it switches form at the start of each of its owner's turns (otherwise "deployed as a knight" would never matter for the side that moves first).
- D103. Symbols (`pieces.json: symbol`): Jester J, Rock O, Seer S, Cat C, Bounty Hunter H, Sapper X. The board and cards draw font glyphs (Jester ⚜, Seer ◉, Bounty Hunter ⚔, Sapper ⚒) and drawn icons (Rock stone, Cat paw); the letters are the fallback when a glyph is missing (UX_DECISIONS "Medieval pieces").
- D104. A Rock is never a capture target: moves, pawn captures, Cat pounces and king escapes skip its square (sliders stop before it); explosions skip it. It moves like a king to empty squares only and so never gives check.
- D105. Each Rock deployed gives the other side `opponent_start_score` (+2) before the first turn (`start_bonus` event). It counts toward the target like any score; the win check stays after moves (D13).
- D106. Rocks start on the back rank (`piece_rank`), the rule every non-pawn already follows (D71); a test pins it.
- D107. Fire: a Rock never ignites (it could never be credited as captured); the Fire value modifier still applies to its cost. The other new pieces follow Fire normally.
- D108. Seer preview = the top card of the owner's draw pile while a Seer of that side is on the board. An empty draw pile shows nothing until the next draw reshuffles it, then the new top. Only the player's preview is shown; the AI does not use it.
- D109. Range +1: Rock, Bounty Hunter, Sapper as the king (2 in a line); Seer slides up to 3; Jester in knight form as the knight, in bishop form nothing; Cat nothing.
- D110. A Cat's capturer scores its value (plus every bonus) on each capture.
- D111. Cat lives: after a capture by a move or an explosion (a Shield blocks first), the Cat goes back to its match start square with one life less if it has a life left and that square is empty once the capture resolved (a capturer standing there blocks it). Otherwise it is lost.
- D112. A Cat's burn-out (Fire) is final: lives only cover captures.
- D113. Bounty Hunter / Sapper cards are added per match to the deploying side's match deck (`adds_card` × (`adds_card_count` + upgrade `extra_cards`)), shuffled in. The run deck never changes. Opponent pieces add cards too.
- D114. Mark targets an unmarked enemy piece that can be captured (the king included, never a Rock). A marked piece gives +`bonus` (2) to whoever is credited with it (capture, explosion or burn-out), on top of every other bonus. A Cat keeps its Mark after respawning.
- D115. Costs and rarities: the six new move cards, Mark and Sap cost 1 and are normal. Mark and Sap only come from deployed pieces: never in shop or reward pools.
- D116. Mark and Sap are effect plays (`effect_plays()` / `play_effect()`), separate from move plays. They count as playable for D7/D8 (no redraw while one is playable) but not for D14. Scout keeps its own action (D66).
- D117. "+1 Mark card" / "+1 Sap card" (`extra_mark`, `extra_sap`): shop-only piece upgrades like Called Up, price 3, `only_for` the Bounty Hunter / Sapper, using the piece's single upgrade slot; in `shop.upgrade_pool`. `only_for` is the allow-list twin of `not_for`.
- D118. A piece pool option's `extra_cards` join the reward and shop card pools in its runs only (Medieval: the six new move cards), so Default runs never see them.
- D119. The shop's piece pool is unchanged: new piece types are not sold.
- D120. Opponent `medieval` ("Lord Brannoc", Medium, depth 2, 15% random, no artifacts, 1 hidden card): king c6, Rock a6, Jester b6, Cat d6, Bounty Hunter e6, pawns b5–d5; deck pawn, jester, cat, bounty_hunter, rock, move.
- D121. The three floor-4 match nodes (L4, M4, R4) use `medieval`, so every run that reaches floor 4 meets it (D35's "floors 3–6 Medium" now includes it).
- D122. AI: move generation and capture estimates use the new rules (form, leap, Rock immunity, Mark bonus, Cat respawn keeps material). Mark and Sap plays are scored against moves by the evaluation (`ai.json: mark_weight` 0.5, `sap_weight` 3 = `escape_energy_weight`); a Mark on a king is worth 0 to it (capturing the king wins anyway). Enemy Jester threats are estimated in the form the Jester will have on the enemy's next turn.
- D123. Sap: the target side's next turn starts with `amount` less energy per pending Sap (floor 0), then the penalty clears. The check-escape budget (D59) subtracts pending Sap too.
- D124. A respawned Cat keeps its match state: its burn timer (D24, no reset), a used Shield stays used, its Mark stays. Respawn waits until the whole capture (explosion included) has resolved. Escape safety (D62) counts a Cat the escaping king captures as back on its start square when it would respawn there.
- D125. Player-facing deploy messages write piece types in words ("bounty hunter", D77).
- D126. A Jester flip can give check: after the flips at a turn start, if a Jester that just flipped could capture the enemy king, that king is in check and may escape as in D56–D62 (before the turn's first card play). Other attackers don't trigger it (a king left en prise by its own side stays en prise). The check is offered after the flips and before D14's no-move check.
- D127. Piece hints: hovering a piece whose type has rules text (`pieces.json: desc`, the six Medieval types) shows its name and that text, on the match and roster board and in every piece tooltip (roster rows, shop, coaching, run end). Settings → Motion & hints → "Piece hints" (`piece_hints`, default on) turns the rules text off everywhere; prices, values and upgrade lines stay.
- D128. Match rewards only offer move cards for piece types in the run's collection at that moment (Move always stays). Medieval rewards have no Knight, Bishop, Rook or Queen; Pawn Horde rewards are only Pawn and Move, so they show 2 choices instead of `reward_choices` (3). A piece bought or gained later adds its card to later rewards. The shop card pool is unchanged.
- D129. CardView is built from nodes in `scenes/widgets/card_view.tscn`. Its parts are the Back (oxblood field, brass rule, crest) and the Face: Frame, inner rule, Glyph, Coin with Cost and Cheaper, Ribbon, EffectTag, and Bottom (KeyCap above Name) and Rare. Children are anchored in proportion to the 104×146 layout, so every card size keeps it. The script sets text sizes per card size (never under 12 px) and colours by state. `card_view_mini.tscn` inherits the scene, moves the glyph and coin, and hides the rest. Only the glyph art (piece symbols, Move arrows, Scout eye, Cheaper arrow) is still drawn, on its own node. Lift, flip, deal-in and sweep move the Face/Back node, not the card, so a row's layout never resets them. A long name wraps to two lines inside Bottom, which grows upward and carries the key cap up with it.
