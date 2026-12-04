extends GutTest
## MatchAI with the Medieval pieces and cards (D122): Cat and Jester captures,
## Rock immunity, Mark bonus, Mark / Sap plays, Cat respawn in capture
## estimates, both sides, and a legality fuzz over random Medieval positions.
## Positions are written from the AI's side (its home rank is y = 0); for the
## opponent they are mirrored and the player's first turn is ended.

const H := preload("res://tests/unit/match/match_helper.gd")
const SimDriver := preload("res://tools/sim/sim_driver.gd")
const P := ChessMatch.PLAYER
const O := ChessMatch.OPPONENT
const SIDES: Array[int] = [P, O]
const FUZZ_MATCHES := 30
const MAX_ACTIONS_PER_MATCH := 5000
const DECISION_BUDGET_MSEC := 30.0
const BACK_TYPES: Array = ["jester", "rock", "seer", "cat", "bounty_hunter", "sapper", "knight", "bishop"]
const PIECE_UPGRADES: Array = ["", "range", "shield"]
const EXTRA_CARD_UPGRADES := {"bounty_hunter": "extra_mark", "sapper": "extra_sap"}
const CARD_TYPES: Array = ["jester", "rock", "seer", "cat", "bounty_hunter", "sapper", "pawn", "knight", "bishop", "move"]
const CARD_UPGRADES: Array = ["", "cheaper", "hold"]
const ARTIFACT_COMBOS: Array = [[], ["extra_energy"], ["capture_bonus"], ["exploding"], ["holes"]]
const AI_CONFIGS: Array = [[1, 0.0], [1, 0.3], [2, 0.0], [2, 0.15], [2, 1.0]]
const MAX_TURNS_TO_FLIP := 4

var _saved_moves_first: bool


func before_each() -> void:
	_saved_moves_first = GameConfig.data("match")["player_moves_first"]


func after_each() -> void:
	GameConfig.data("match")["player_moves_first"] = _saved_moves_first


func _rng(seed_value: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng


## `square` seen from `ai_side` (y = 0 is its home rank).
func _sq(ai_side: int, square: Vector2i) -> Vector2i:
	return square if ai_side == P else Vector2i(square.x, int(GameConfig.value("match", "board_size")) - 1 - square.y)


## [type, square] or [type, square, upgrade] entries for one side, mirrored for `ai_side`.
func _roster(ai_side: int, entries: Array) -> Array:
	var roster := []
	for entry: Array in entries:
		roster.append(H.piece(entry[0], _sq(ai_side, entry[1]), "standard", entry[2] if entry.size() > 2 else ""))
	return roster


## A match where it is `ai_side`'s first turn (round 1).
func _game(ai_side: int, ai_entries: Array, enemy_entries: Array, ai_deck: Array = H.FIVE_MOVES,
		enemy_deck: Array = H.FIVE_MOVES) -> ChessMatch:
	var game: ChessMatch
	if ai_side == P:
		game = H.make(_roster(P, ai_entries), _roster(P, enemy_entries), ai_deck, enemy_deck)
	else:
		game = H.make(_roster(O, enemy_entries), _roster(O, ai_entries), enemy_deck, ai_deck)
		game.end_turn()
	assert_eq(game.current_side(), ai_side)
	return game


func _choose(game: ChessMatch, ai_side: int, depth: int) -> Dictionary:
	var action := MatchAI.new(ai_side, depth, 0.0, _rng(1)).choose_action(game)
	assert_eq(SimDriver.action_error(game, action), "", "legal: %s" % action)
	return action


func _move_of(action: Dictionary) -> Array:
	return [action.get("from"), action.get("to")]


# --- Cat and Jester captures ------------------------------------------------------

func test_captures_with_a_cat_pounce() -> void:
	for ai_side in SIDES:
		for depth in [1, 2]:
			var game := _game(ai_side, [["king", Vector2i(5, 0)], ["cat", Vector2i(2, 1)]],
				[["king", Vector2i(0, 5)], ["pawn", Vector2i(2, 2)], ["rook", Vector2i(2, 3)]], ["cat", "cat", "cat", "move", "move"])
			var action := _choose(game, ai_side, depth)
			assert_eq(_move_of(action), [_sq(ai_side, Vector2i(2, 1)), _sq(ai_side, Vector2i(2, 3))], "side %d depth %d: leaps the pawn onto the rook" % [ai_side, depth])


## A Jester card moves it in its current form (D102): knight on its first turn,
## bishop on its next one.
func test_captures_with_a_jester_in_its_current_form() -> void:
	for ai_side in SIDES:
		var knight_target := _sq(ai_side, Vector2i(2, 2))
		var bishop_target := _sq(ai_side, Vector2i(3, 2))
		var jester_square := _sq(ai_side, Vector2i(1, 0))
		var game := _game(ai_side, [["king", Vector2i(5, 0)], ["jester", Vector2i(1, 0)]],
			[["king", Vector2i(5, 5)], ["pawn", Vector2i(2, 2)], ["pawn", Vector2i(3, 2)]], ["jester", "jester", "jester", "jester", "jester"])
		assert_eq(game.piece_at(jester_square).form, "knight")
		assert_eq(_move_of(_choose(game, ai_side, 2)), [jester_square, knight_target], "side %d knight form" % ai_side)
		var later := _game(ai_side, [["king", Vector2i(5, 0)], ["jester", Vector2i(1, 0)]],
			[["king", Vector2i(5, 5)], ["pawn", Vector2i(2, 2)], ["pawn", Vector2i(3, 2)]], ["jester", "jester", "jester", "jester", "jester"])
		later.end_turn()
		later.end_turn()
		assert_eq(later.piece_at(jester_square).form, "bishop")
		assert_eq(_move_of(_choose(later, ai_side, 2)), [jester_square, bishop_target], "side %d bishop form" % ai_side)


## D102: the enemy's Jesters have switched form by the enemy's next turn (from round 2 on).
func test_enemy_threats_use_the_jester_form_of_the_enemy_next_turn() -> void:
	var game := _game(P, [["king", Vector2i(5, 0)]], [["king", Vector2i(0, 5)], ["jester", Vector2i(2, 4)]])
	var ai := MatchAI.new(P, 2, 0.0, _rng(1))
	var jester := game.piece_at(Vector2i(2, 4))
	var knight_moves := game.piece_moves(jester.square)
	var round_one := _jester_entry(ai._enemy_moves(game, ai._board_copy(game)))
	assert_eq(H.sorted(round_one[1]), H.sorted(knight_moves), "the enemy's first turn is still in round 1: knight")
	game.end_turn()
	game.end_turn()
	assert_eq(game.piece_at(Vector2i(2, 4)).form, "knight", "the enemy Jester flips at its own turn start")
	var round_two := _jester_entry(ai._enemy_moves(game, ai._board_copy(game)))
	var bishop := jester.copy()
	bishop.form = "bishop"
	assert_eq(round_two[0].form, "bishop")
	assert_eq(H.sorted(round_two[1]), H.sorted(MoveGenerator.moves(ai._board_copy(game), bishop)))


func _jester_entry(enemy_moves: Array[Array]) -> Array:
	for entry in enemy_moves:
		if entry[0].type == "jester":
			return entry
	return []


# --- Rock (D104) ------------------------------------------------------------------

func test_a_rock_is_never_an_attacker_or_a_threat_to_the_king() -> void:
	for ai_side in SIDES:
		var game := _game(ai_side, [["king", Vector2i(0, 0)], ["knight", Vector2i(5, 0)]],
			[["king", Vector2i(5, 5)], ["rock", Vector2i(1, 1)]])
		var ai := MatchAI.new(ai_side, 2, 0.0, _rng(1))
		var board: MatchBoard = ai._board_copy(game)
		var king := game.piece_at(_sq(ai_side, Vector2i(0, 0)))
		var rock := game.piece_at(_sq(ai_side, Vector2i(1, 1)))
		assert_eq(ai._attack_squares({}, board, rock, rock.movement_type(), king.square), [] as Array[Vector2i])
		var enemy_moves: Array[Array] = ai._enemy_moves(game, board)
		assert_eq(ai._capture_distance(game, board, king, enemy_moves, 2), 3, "side %d: no capture within 2 moves" % ai_side)
		assert_lt(ai._multi_move_threat(game, board, enemy_moves), float(GameConfig.value("ai", "king_threat_penalty")))


## Four enemy Rocks give the AI 8 points (D105): a Rock (value 2) would be worth
## the missing points, but it can't be taken, so it is no winning capture.
func test_never_tries_to_capture_a_rock() -> void:
	for ai_side in SIDES:
		var game := _game(ai_side, [["king", Vector2i(5, 0)], ["queen", Vector2i(0, 0)], ["bounty_hunter", Vector2i(2, 2)]],
			[["king", Vector2i(5, 5)], ["rock", Vector2i(0, 4)], ["rock", Vector2i(2, 3)], ["rock", Vector2i(3, 5)], ["rock", Vector2i(4, 5)]])
		assert_eq(game.score(ai_side), game.target_score() - GameConfig.piece_value("rock"))
		var ai := MatchAI.new(ai_side, 2, 0.0, _rng(1))
		assert_false(ai._has_winning_follow_up(game, ai._board_copy(game)))
		var action := _choose(game, ai_side, 2)
		if action["kind"] == "play":
			assert_null(game.piece_at(action["to"]), "side %d: %s lands on an empty square" % [ai_side, action])


# --- Mark (D114) ------------------------------------------------------------------

## Without a Mark the AI takes one pawn; marking the other one makes it take that.
func test_prefers_capturing_a_marked_piece() -> void:
	for ai_side in SIDES:
		var targets: Array[Vector2i] = [_sq(ai_side, Vector2i(0, 3)), _sq(ai_side, Vector2i(4, 3))]
		var unmarked := _mark_game(ai_side)
		var first: Vector2i = _choose(unmarked, ai_side, 2)["to"]
		assert_true(targets.has(first))
		var other: Vector2i = targets[1] if first == targets[0] else targets[0]
		var marked := _mark_game(ai_side)
		assert_eq(marked.play_effect(H.card_index(marked, "mark"), other)[0]["type"], "card_played")
		assert_eq(_choose(marked, ai_side, 2)["to"], other, "side %d takes the marked pawn" % ai_side)


func _mark_game(ai_side: int) -> ChessMatch:
	return _game(ai_side, [["king", Vector2i(2, 0)], ["rook", Vector2i(2, 3)], ["bounty_hunter", Vector2i(2, 1)]],
		[["king", Vector2i(5, 5)], ["pawn", Vector2i(0, 3)], ["pawn", Vector2i(4, 3)]], ["move", "move", "move", "move"])


func test_reply_loss_counts_the_mark_bonus() -> void:
	var game := _game(P, [["king", Vector2i(5, 0)], ["knight", Vector2i(0, 2)]],
		[["king", Vector2i(5, 5)], ["rook", Vector2i(0, 5)], ["bounty_hunter", Vector2i(3, 5)]], H.FIVE_MOVES, ["move", "move", "move", "move"])
	var ai := MatchAI.new(P, 2, 0.0, _rng(1))
	var before: float = ai._reply_loss(game, game.piece_at(Vector2i(0, 5)), game.piece_at(Vector2i(0, 2)))
	game.end_turn()
	game.play_effect(H.card_index(game, "mark"), Vector2i(0, 2))
	var after: float = ai._reply_loss(game, game.piece_at(Vector2i(0, 5)), game.piece_at(Vector2i(0, 2)))
	var bonus := float(GameConfig.data("cards")["mark"]["bonus"])
	assert_almost_eq(after - before, float(GameConfig.value("ai", "score_weight")) * bonus, 0.001)


# --- Mark / Sap plays (D116) ------------------------------------------------------

## No card fits a piece: the effect is the only play, so the AI plays it (no redraw
## while it is playable, D116) instead of ending the turn with energy left.
func test_plays_sap_or_mark_when_nothing_else_is_playable() -> void:
	for ai_side in SIDES:
		for adder in ["sapper", "bounty_hunter"]:
			var game := _game(ai_side, [["king", Vector2i(5, 0)], [adder, Vector2i(0, 0)]],
				[["king", Vector2i(5, 5)], ["rock", Vector2i(0, 5)], ["knight", Vector2i(2, 5)]], ["queen", "queen", "queen", "queen"])
			assert_true(game.legal_plays(ai_side).is_empty())
			var action := _choose(game, ai_side, 2)
			assert_eq(action["kind"], "effect", "side %d %s" % [ai_side, adder])
			if adder == "sapper":
				assert_eq(action["target"], ChessMatch.NO_TARGET)
			else:
				assert_eq(action["target"], _sq(ai_side, Vector2i(2, 5)), "marks the knight, not the king or the Rock")
			var events := MatchAI.apply_action(game, action)
			assert_eq(events[0]["type"], "card_played")
			var next := _choose(game, ai_side, 2)
			assert_true(next["kind"] in ["redraw", "end_turn"], "then the turn goes on as before: %s" % next)


func test_takes_a_free_capture_before_playing_mark_or_sap() -> void:
	for ai_side in SIDES:
		var game := _game(ai_side, [["king", Vector2i(5, 0)], ["rook", Vector2i(0, 0)], ["bounty_hunter", Vector2i(4, 1)], ["sapper", Vector2i(3, 1)]],
			[["king", Vector2i(5, 5)], ["rook", Vector2i(0, 4)]], ["move", "move", "move"])
		assert_false(game.effect_plays(ai_side).is_empty())
		var action := _choose(game, ai_side, 2)
		assert_eq(_move_of(action), [_sq(ai_side, Vector2i(0, 0)), _sq(ai_side, Vector2i(0, 4))], "side %d" % ai_side)


## Queen (8) + Mark bonus (2) reaches the target (10): at depth 2 the AI marks the
## queen first, because a card left in hand then wins on the spot.
func test_marks_first_when_the_bonus_wins_the_score_race() -> void:
	for ai_side in SIDES:
		var game := _game(ai_side, [["king", Vector2i(5, 0)], ["rook", Vector2i(0, 0)], ["bounty_hunter", Vector2i(4, 1)]],
			[["king", Vector2i(5, 5)], ["queen", Vector2i(0, 4)]], ["move", "move", "move", "move"])
		var ai := MatchAI.new(ai_side, 2, 0.0, _rng(1))
		var action := ai.choose_action(game)
		assert_eq(action, {"kind": "effect", "card_index": H.card_index(game, "mark"), "target": _sq(ai_side, Vector2i(0, 4))}, "side %d" % ai_side)
		MatchAI.apply_action(game, action)
		MatchAI.apply_action(game, ai.choose_action(game))
		assert_eq(game.result().get("reason", ""), "score", "side %d wins on points" % ai_side)
		assert_eq(game.result().get("winner", -1), ai_side)


func test_evaluation_counts_marks_and_saps() -> void:
	var game := _game(P, [["king", Vector2i(5, 0)], ["bounty_hunter", Vector2i(0, 0)], ["sapper", Vector2i(1, 0)]],
		[["king", Vector2i(5, 5)], ["knight", Vector2i(2, 5)]], ["move", "move", "move"])
	var ai := MatchAI.new(P, 2, 0.0, _rng(1))
	var enemy_ai := MatchAI.new(O, 2, 0.0, _rng(1))
	var base: float = ai.evaluate(game)
	game.play_effect(H.card_index(game, "mark"), Vector2i(2, 5))
	var bonus := float(GameConfig.data("cards")["mark"]["bonus"])
	assert_almost_eq(ai.evaluate(game) - base, float(GameConfig.value("ai", "mark_weight")) * bonus, 0.001)
	var marked: float = ai.evaluate(game)
	var enemy_marked: float = enemy_ai.evaluate(game)
	game.play_effect(H.card_index(game, "sap"))
	var sap := float(GameConfig.value("ai", "sap_weight")) * float(GameConfig.data("cards")["sap"]["amount"])
	assert_almost_eq(ai.evaluate(game) - marked, sap, 0.001)
	assert_almost_eq(enemy_ai.evaluate(game) - enemy_marked, -sap, 0.001)


# --- Cat lives (D111) -------------------------------------------------------------

## A Cat taken on its own start square is lost (the capturer blocks it); one that
## left it respawns, so only the points are lost.
func test_reply_loss_keeps_the_material_of_a_cat_that_respawns() -> void:
	var game := _game(P, [["king", Vector2i(5, 0)], ["cat", Vector2i(1, 2)], ["cat", Vector2i(4, 0)]],
		[["king", Vector2i(2, 5)], ["rook", Vector2i(1, 5)], ["rook", Vector2i(4, 5)]])
	H.play_type(game, "move", Vector2i(4, 0), Vector2i(4, 2))
	var ai := MatchAI.new(P, 2, 0.0, _rng(1))
	var lost: float = ai._reply_loss(game, game.piece_at(Vector2i(1, 5)), game.piece_at(Vector2i(1, 2)))
	var respawning: float = ai._reply_loss(game, game.piece_at(Vector2i(4, 5)), game.piece_at(Vector2i(4, 2)))
	var material := float(GameConfig.value("ai", "material_weight")) * GameConfig.piece_value("cat")
	assert_almost_eq(lost - respawning, material, 0.001)
	var engine := game.clone()
	engine.end_turn()
	var events := H.play_type(engine, "move", Vector2i(4, 5), Vector2i(4, 2))
	assert_eq(H.events_of(events, "respawn").size(), 1, "the engine agrees: it respawns")


func test_prefers_capturing_a_cat_that_will_not_respawn() -> void:
	for ai_side in SIDES:
		for depth in [1, 2]:
			var game := _cat_race(ai_side)
			var action := _choose(game, ai_side, depth)
			assert_eq(_move_of(action), [_sq(ai_side, Vector2i(1, 0)), _sq(ai_side, Vector2i(1, 3))], "side %d depth %d" % [ai_side, depth])


## Enemy Cat A sits on its start square (1, 3); Cat B left (4, 5) for (4, 3).
## Two rooks can take either.
func _cat_race(ai_side: int) -> ChessMatch:
	var ai_entries := [["king", Vector2i(5, 0)], ["rook", Vector2i(1, 0)], ["rook", Vector2i(4, 0)]]
	var enemy_entries := [["king", Vector2i(2, 5)], ["cat", Vector2i(1, 3)], ["cat", Vector2i(4, 5)]]
	var game: ChessMatch
	if ai_side == P:
		game = H.make(_roster(P, ai_entries), _roster(P, enemy_entries))
		game.end_turn()
		H.play_type(game, "move", Vector2i(4, 5), Vector2i(4, 3))
		game.end_turn()
	else:
		game = H.make(_roster(O, enemy_entries), _roster(O, ai_entries))
		H.play_type(game, "move", _sq(O, Vector2i(4, 5)), _sq(O, Vector2i(4, 3)))
		game.end_turn()
	assert_eq(game.current_side(), ai_side)
	return game


# --- Jester flip checks (D126) and first side -------------------------------------

## The enemy Jester (knight on (2, 3)) flips to bishop at its round-2 turn start and
## so checks the king on (5, 0): the escape is pending right after end_turn(), and
## the AI answers it although it is not its turn.
func test_answers_a_flip_check_right_after_end_turn() -> void:
	for ai_side in SIDES:
		var game := _game(ai_side, [["king", Vector2i(5, 0)], ["knight", Vector2i(0, 0)]],
			[["king", Vector2i(0, 5)], ["jester", Vector2i(2, 3)]])
		var checks: Array[Dictionary] = []
		for _turn in MAX_TURNS_TO_FLIP:
			checks = H.events_of(game.end_turn(), "check")
			if game.pending_escape_side() != -1:
				break
		assert_eq(game.pending_escape_side(), ai_side, "side %d is checked by the flip" % ai_side)
		assert_eq(checks.size(), 1)
		assert_eq(game.current_side(), 1 - ai_side, "the flipping side's turn")
		var action := MatchAI.new(ai_side, 2, 0.0, _rng(1)).choose_action(game)
		assert_eq(SimDriver.action_error(game, action), "")
		assert_eq(action["kind"], "escape", "an unshielded king escapes")
		assert_eq(MatchAI.apply_action(game, action)[0]["type"], "escape")
		assert_eq(game.pending_escape_side(), -1)
		assert_false(game.in_check(ai_side))


## The AI follows the match's first side (ChessMatch.first_side()), not match.json.
func test_jester_flip_timing_follows_the_match_first_side() -> void:
	GameConfig.data("match")["player_moves_first"] = false
	var game := H.make([H.piece("king", Vector2i(5, 0))], [H.piece("king", Vector2i(0, 5)), H.piece("jester", Vector2i(2, 4))])
	assert_eq(game.first_side(), O)
	GameConfig.data("match")["player_moves_first"] = true
	var opponent_ai := MatchAI.new(O, 2, 0.0, _rng(1))
	assert_false(opponent_ai._enemy_flips_next(game), "O moves first: P's next turn is still in round 1")
	game.end_turn()
	var player_ai := MatchAI.new(P, 2, 0.0, _rng(1))
	assert_true(player_ai._enemy_flips_next(game), "P moves second: O's next turn is in round 2")


## Reviewer's case: a rook attacks the king, the enemy's unrelated Jester will flip.
## Only a flipped Jester that attacks the king gives the turn-start check (D126), so
## this attack is a real loss: full threat, and the reply takes the king.
func test_a_rook_attack_stays_a_full_loss_despite_an_unrelated_jester_flip() -> void:
	var game := _round_two([H.piece("king", Vector2i(5, 0)), H.piece("knight", Vector2i(0, 0))],
		[H.piece("king", Vector2i(2, 5)), H.piece("rook", Vector2i(5, 4)), H.piece("jester", Vector2i(1, 5))])
	var ai := MatchAI.new(P, 2, 0.0, _rng(1))
	assert_gte(_threat(ai, game), _king_penalty())
	assert_eq(_reply(ai, game), float(GameConfig.value("ai", "win_score")))


## The enemy Jester (knight on (2, 3)) will be a bishop on the king's diagonal at its
## turn start: the engine offers the escape (safe squares exist), so the attack counts
## as escapable: scaled threat, no lost king in the reply search.
func test_a_jester_flip_attack_with_a_safe_square_is_escapable() -> void:
	var game := _round_two([H.piece("king", Vector2i(5, 0)), H.piece("knight", Vector2i(0, 0))],
		[H.piece("king", Vector2i(5, 5)), H.piece("jester", Vector2i(2, 3))])
	var ai := MatchAI.new(P, 2, 0.0, _rng(1))
	var threat := _threat(ai, game)
	assert_lt(threat, _king_penalty())
	assert_gte(threat, _king_penalty() * float(GameConfig.value("ai", "escapable_threat_factor")))
	assert_lt(_reply(ai, game), float(GameConfig.value("ai", "win_score")))


## Same flip, but the king is boxed in by its own knights ((4, 1) is on the bishop's
## diagonal): no escape is offered, so the attack is a full loss.
func test_a_jester_flip_attack_without_a_safe_square_is_a_full_loss() -> void:
	var game := _round_two([H.piece("king", Vector2i(5, 0)), H.piece("knight", Vector2i(4, 0)), H.piece("knight", Vector2i(5, 1))],
		[H.piece("king", Vector2i(2, 5)), H.piece("jester", Vector2i(2, 3))])
	var ai := MatchAI.new(P, 2, 0.0, _rng(1))
	assert_gte(_threat(ai, game), _king_penalty())
	assert_eq(_reply(ai, game), float(GameConfig.value("ai", "win_score")))


## P to move in round 2, so the enemy's next turn starts with its Jester flips.
func _round_two(player: Array, opponent: Array) -> ChessMatch:
	var game := H.make(player, opponent)
	game.end_turn()
	game.end_turn()
	assert_eq([game.current_side(), game.current_round()], [P, 2])
	return game


func _king_penalty() -> float:
	return float(GameConfig.value("ai", "king_threat_penalty"))


func _reply(ai: MatchAI, game: ChessMatch) -> float:
	var board: MatchBoard = ai._board_copy(game)
	return ai._worst_reply_loss(game, ai._enemy_moves(game, board))


func _threat(ai: MatchAI, game: ChessMatch) -> float:
	var board: MatchBoard = ai._board_copy(game)
	return ai._multi_move_threat(game, board, ai._enemy_moves(game, board))


# --- Legality fuzz ----------------------------------------------------------------

## A random Medieval position for both sides: new pieces (upgrades, shields),
## random decks with the new move cards, Mark / Sap from deployed pieces, artifacts.
func _random_setup(seed_value: int) -> Dictionary:
	var rng := _rng(seed_value)
	var piece_set := "fire" if rng.randf() < 0.3 else "standard"
	var rosters := [[], []]
	for side in SIDES:
		var home := 0 if side == P else 5
		var pawn_rank := 1 if side == P else 4
		var king_x := rng.randi_range(0, 5)
		rosters[side].append(H.piece("king", Vector2i(king_x, home), piece_set))
		for x in 6:
			if x != king_x and rng.randf() < 0.75:
				var type: String = BACK_TYPES[rng.randi_range(0, BACK_TYPES.size() - 1)]
				var upgrade: String = PIECE_UPGRADES[rng.randi_range(0, PIECE_UPGRADES.size() - 1)]
				if EXTRA_CARD_UPGRADES.has(type) and rng.randf() < 0.5:
					upgrade = EXTRA_CARD_UPGRADES[type]
				rosters[side].append(H.piece(type, Vector2i(x, home), piece_set, upgrade))
			if rng.randf() < 0.5:
				rosters[side].append(H.piece("pawn", Vector2i(x, pawn_rank), piece_set))
	var decks := [[], []]
	for side in SIDES:
		for _i in rng.randi_range(4, 10):
			decks[side].append(CARD_TYPES[rng.randi_range(0, CARD_TYPES.size() - 1)] + ":" + CARD_UPGRADES[rng.randi_range(0, CARD_UPGRADES.size() - 1)])
	return H.setup(rosters[P], rosters[O], decks[P], decks[O], {
		"seed": seed_value,
		"player_artifacts": ARTIFACT_COMBOS[rng.randi_range(0, ARTIFACT_COMBOS.size() - 1)],
		"opponent_artifacts": ARTIFACT_COMBOS[rng.randi_range(0, ARTIFACT_COMBOS.size() - 1)],
	})


func _acting_side(game: ChessMatch) -> int:
	return game.pending_escape_side() if game.pending_escape_side() != -1 else game.current_side()


func test_actions_are_always_legal_over_random_medieval_positions() -> void:
	var kinds := {}
	var events_seen := {}
	var total_usec := 0
	var max_usec := 0
	var decisions := 0
	for seed_value in range(1, FUZZ_MATCHES + 1):
		var game := ChessMatch.new(_random_setup(seed_value))
		var rng := _rng(seed_value)
		var configs: Array = [AI_CONFIGS[seed_value % AI_CONFIGS.size()], AI_CONFIGS[(seed_value / AI_CONFIGS.size()) % AI_CONFIGS.size()]]
		var ais: Array[MatchAI] = [MatchAI.new(P, configs[0][0], configs[0][1], rng), MatchAI.new(O, configs[1][0], configs[1][1], rng)]
		var actions := 0
		while not game.is_over() and actions < MAX_ACTIONS_PER_MATCH:
			var before := H.snapshot(game) if seed_value <= 3 else {}
			var started := Time.get_ticks_usec()
			var action := ais[_acting_side(game)].choose_action(game)
			var elapsed := Time.get_ticks_usec() - started
			total_usec += elapsed
			max_usec = maxi(max_usec, elapsed)
			decisions += 1
			if seed_value <= 3:
				assert_eq(H.snapshot(game), before, "seed %d: choose_action never mutates the match" % seed_value)
			var contract_error := SimDriver.action_error(game, action)
			if contract_error != "":
				fail_test("seed %d: %s" % [seed_value, contract_error])
				return
			var events := MatchAI.apply_action(game, action)
			if events[0]["type"] == "error":
				fail_test("seed %d: engine rejected %s: %s" % [seed_value, action, events[0]])
				return
			kinds[action["kind"]] = int(kinds.get(action["kind"], 0)) + 1
			for event in events:
				events_seen[event["type"]] = int(events_seen.get(event["type"], 0)) + 1
			actions += 1
		assert_true(game.is_over(), "seed %d terminates" % seed_value)
	gut.p("medieval fuzz: %d decisions %s, avg %.2f ms, max %.2f ms, events mark %d sap %d respawn %d jester_flip %d" % [
		decisions, kinds, total_usec / 1000.0 / decisions, max_usec / 1000.0, events_seen.get("mark", 0),
		events_seen.get("sap", 0), events_seen.get("respawn", 0), events_seen.get("jester_flip", 0)])
	assert_gt(int(kinds.get("effect", 0)), 0, "the fuzz plays Mark / Sap")
	assert_gt(int(events_seen.get("jester_flip", 0)), 0, "and flips Jesters")
	assert_lt(max_usec / 1000.0, DECISION_BUDGET_MSEC * 2.0, "no runaway decision")
