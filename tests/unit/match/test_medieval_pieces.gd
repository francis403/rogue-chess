extends GutTest
## Medieval pieces in ChessMatch: Jester (D102), Rock (D104-D107), Seer
## movement, Cat (D110-D112), Bounty Hunter / Sapper movement, Range +1 (D109).

const H := preload("res://tests/unit/match/match_helper.gd")
const P := ChessMatch.PLAYER
const O := ChessMatch.OPPONENT
const CENTER := Vector2i(2, 2)
var _saved_moves_first: bool


func before_each() -> void:
	_saved_moves_first = GameConfig.data("match")["player_moves_first"]


func after_each() -> void:
	GameConfig.data("match")["player_moves_first"] = _saved_moves_first


func _cfg(type: String) -> Dictionary:
	return GameConfig.data("pieces")[type]


func _forms() -> Array:
	return _cfg("jester")["forms"]


func _rock_bonus() -> int:
	return int(_cfg("rock")["opponent_start_score"])


func _game(player_extra: Array, opponent_extra: Array = [], options: Dictionary = {},
		player_deck: Array = H.FIVE_MOVES, opponent_king := Vector2i(0, 5)) -> ChessMatch:
	var player_roster: Array = [H.piece("king", Vector2i(5, 0))] + player_extra
	var opponent_roster: Array = [H.piece("king", opponent_king)] + opponent_extra
	return H.make(player_roster, opponent_roster, player_deck, H.FIVE_MOVES, options)


func _moves_of(type: String, square: Vector2i, upgrade: String = "") -> Array:
	return H.sorted(_game([H.piece(type, square, "standard", upgrade)]).piece_moves(square))


## Ends turns until it is `side`'s turn in `round`.
func _advance_to(game: ChessMatch, side: int, round_number: int) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	while game.current_side() != side or game.current_round() != round_number:
		events = game.end_turn()
	return events


func test_king_movers_step_one_square_and_capture() -> void:
	for type in ["bounty_hunter", "sapper"]:
		var game := _game([H.piece(type, CENTER)], [H.piece("pawn", Vector2i(3, 3))])
		var moves := game.piece_moves(CENTER)
		assert_eq(moves.size(), 8, type)
		assert_true(moves.has(Vector2i(3, 3)), type + " captures")


func test_rock_moves_like_a_king_to_empty_squares_only() -> void:
	var game := _game([H.piece("rock", CENTER), H.piece("pawn", Vector2i(2, 3))], [H.piece("pawn", Vector2i(3, 3))])
	var expected := [Vector2i(1, 1), Vector2i(2, 1), Vector2i(3, 1), Vector2i(1, 2), Vector2i(3, 2), Vector2i(1, 3)]
	assert_eq(H.sorted(game.piece_moves(CENTER)), H.sorted(expected))
	assert_eq(H.play_type(game, "move", CENTER, Vector2i(3, 3))[0]["reason"], "illegal_move")


func test_seer_slides_diagonally_up_to_its_range() -> void:
	assert_eq(int(_cfg("seer")["range"]), 2, "test written for range 2")
	var expected := [Vector2i(3, 3), Vector2i(4, 4), Vector2i(1, 1), Vector2i(0, 0),
		Vector2i(3, 1), Vector2i(4, 0), Vector2i(1, 3), Vector2i(0, 4)]
	assert_eq(_moves_of("seer", CENTER), H.sorted(expected))


func test_cat_leaps_exactly_two_over_pieces_and_holes() -> void:
	assert_eq(int(_cfg("cat")["leap"]), 2, "test written for leap 2")
	var game := _game([H.piece("cat", CENTER), H.piece("pawn", Vector2i(2, 3)), H.piece("pawn", Vector2i(2, 0))],
		[H.piece("pawn", Vector2i(3, 3)), H.piece("pawn", Vector2i(4, 4))],
		{"holes": [Vector2i(1, 2), Vector2i(0, 0)] as Array[Vector2i]})
	var expected := [Vector2i(4, 2), Vector2i(0, 2), Vector2i(2, 4), Vector2i(4, 0), Vector2i(0, 4), Vector2i(4, 4)]
	assert_eq(H.sorted(game.piece_moves(CENTER)), H.sorted(expected),
		"jumps own/enemy pieces and a hole; not onto own piece (2,0) or hole (0,0)")


func test_jester_flips_at_each_own_turn_from_round_two_for_both_sides() -> void:
	var opp_square := Vector2i(3, 4)
	var game := _game([H.piece("jester", CENTER)], [H.piece("jester", opp_square)])
	assert_eq(H.events_of(game.initial_events(), "jester_flip").size(), 0, "first turn: no flip")
	var events := game.end_turn()
	assert_eq(game.current_side(), O)
	assert_eq(H.events_of(events, "jester_flip").size(), 0, "opponent's first turn: no flip")
	assert_eq(game.piece_at(opp_square).form, _forms()[0], "opponent plays its first turn as a knight")
	events = game.end_turn()
	var flips := H.events_of(events, "jester_flip")
	assert_eq(flips.size(), 1)
	assert_eq(flips[0], {"type": "jester_flip", "side": P, "uid": game.piece_at(CENTER).uid, "square": CENTER, "form": _forms()[1]})
	var keys := events.map(func(event: Dictionary) -> String: return "%s:%s" % [event["type"], event.get("side", "")])
	assert_gt(keys.find("jester_flip:%d" % P), keys.find("energy:%d" % P), "after turn_start / energy")
	assert_lt(keys.find("jester_flip:%d" % P), keys.find("draw:%d" % P), "before the player's draw")
	assert_eq(H.sorted(game.piece_moves(CENTER)), _moves_of("bishop", CENTER))
	assert_eq(game.piece_at(opp_square).form, _forms()[0], "the other side's Jester does not flip")
	events = game.end_turn()
	assert_eq(H.side_events(events, "jester_flip", O).size(), 1)
	assert_eq(game.piece_at(opp_square).form, _forms()[1])
	game.end_turn()
	assert_eq(game.piece_at(CENTER).form, _forms()[0], "flips back")


func test_rock_and_attackers_cannot_capture_each_other() -> void:
	var rock := CENTER
	var game := _game([H.piece("rock", rock)], [H.piece("queen", Vector2i(2, 4)), H.piece("pawn", Vector2i(1, 3)),
		H.piece("cat", Vector2i(4, 4)), H.piece("knight", Vector2i(3, 4))],
		{}, H.FIVE_MOVES, Vector2i(3, 3))
	assert_false(game.piece_moves(rock).has(Vector2i(1, 3)), "a Rock can't capture")
	assert_false(game.piece_moves(rock).has(Vector2i(3, 3)), "not even a king")
	for square in [Vector2i(2, 4), Vector2i(1, 3), Vector2i(4, 4), Vector2i(3, 4)]:
		assert_false(game.piece_moves(square).has(rock), "%s can't capture the Rock" % game.piece_at(square).type)
	var queen_moves := game.piece_moves(Vector2i(2, 4))
	assert_true(queen_moves.has(Vector2i(2, 3)), "slider stops before the Rock")
	assert_false(queen_moves.has(Vector2i(2, 1)), "and does not pass it")


func test_one_rock_gives_the_opponent_its_start_bonus() -> void:
	var game := _game([H.piece("rock", Vector2i(0, 0))])
	assert_eq(game.score(O), _rock_bonus())
	assert_eq(game.score(P), 0)
	var initial := game.initial_events()
	var bonuses := H.events_of(initial, "start_bonus")
	assert_eq(bonuses, [{"type": "start_bonus", "side": O, "points": _rock_bonus(), "total": _rock_bonus(), "source": "rock"}])
	var types := initial.map(func(event: Dictionary) -> String: return event["type"])
	assert_lt(types.find("start_bonus"), types.find("turn_start"))


const CAT_START := Vector2i(3, 5)
const CAT_AWAY := Vector2i(3, 3)
const ROOK_START := Vector2i(3, 0)


## Opponent Cat on CAT_START, player rook below it; the Cat leaps to CAT_AWAY
## in the opponent's first turn. Returns with the player to move in round 2.
func _cat_game(cat_upgrade: String = "", opponent_extra: Array = [], player_extra: Array = [], options: Dictionary = {}) -> ChessMatch:
	var game := H.make([H.piece("king", Vector2i(5, 0)), H.piece("rook", ROOK_START)] + player_extra,
		[H.piece("king", Vector2i(5, 4)), H.piece("cat", CAT_START, "standard", cat_upgrade)] + opponent_extra,
		H.FIVE_MOVES, H.FIVE_MOVES, options)
	game.end_turn()
	assert_eq(H.events_of(H.play_type(game, "move", CAT_START, CAT_AWAY), "move").size(), 1, "cat leaps away")
	return game


func test_captured_cat_respawns_on_its_start_square() -> void:
	var game := _cat_game()
	game.end_turn()
	var events := game.play(0, ROOK_START, CAT_AWAY)
	var capture := H.events_of(events, "capture")
	assert_eq(capture.size(), 1)
	assert_eq(game.score(P), GameConfig.piece_value("cat"), "scored as usual (D110)")
	var respawn := H.events_of(events, "respawn")
	var cat_uid: int = capture[0]["uid"]
	assert_eq(respawn, [{"type": "respawn", "side": O, "uid": cat_uid, "from": CAT_AWAY, "square": CAT_START,
		"lives_left": int(_cfg("cat")["lives"]) - 1}])
	var types := events.map(func(event: Dictionary) -> String: return event["type"])
	assert_gt(types.find("respawn"), types.find("score"), "after the capture and score events")
	assert_eq(game.piece_at(CAT_AWAY).type, "rook")
	assert_eq(game.piece_at(CAT_START).uid, cat_uid)
	assert_eq(game.piece_at(CAT_START).lives_left, 1)


func test_cat_second_capture_is_final() -> void:
	var game := _cat_game()
	game.end_turn()
	game.play(0, ROOK_START, CAT_AWAY)
	var events := game.play(0, CAT_AWAY, CAT_START)
	assert_eq(H.events_of(events, "capture").size(), 1)
	assert_eq(H.events_of(events, "respawn").size(), 0)
	assert_eq(game.piece_at(CAT_START).type, "rook")
	assert_eq(game.score(P), 2 * GameConfig.piece_value("cat"), "scored on each capture")
	assert_true(game.pieces(O).all(func(piece: MatchPiece) -> bool: return piece.type != "cat"))


## The player's knight-form Jester on (2, 2) checks the enemy king on (4, 4)
## once it flips to a bishop at its round-2 turn start.
func _flip_check_game() -> ChessMatch:
	return _game([H.piece("jester", CENTER)], [], {}, H.FIVE_MOVES, Vector2i(4, 4))


func test_a_flip_that_gives_check_offers_the_escape() -> void:
	var game := _flip_check_game()
	assert_false(game.in_check(O))
	var events := _advance_to(game, P, 2)
	var checks := H.events_of(events, "check")
	assert_eq(checks.size(), 1)
	assert_eq(checks[0]["side"], O)
	assert_eq(checks[0]["checkers"], [CENTER])
	assert_true(checks[0]["can_escape"])
	assert_eq(game.pending_escape_side(), O)
	var types := events.map(func(event: Dictionary) -> String: return event["type"])
	assert_gt(types.find("check"), types.find("jester_flip"), "after the flip")
	var player_draw := events.find(H.side_events(events, "draw", P)[0])
	assert_lt(types.find("check"), player_draw, "before the turn's draw")
	assert_eq(game.hand(P).size(), int(GameConfig.value("match", "hand_size")), "the draw still happens")
	assert_eq(game.legal_plays(P), [] as Array[Dictionary], "plays wait for the answer")
	assert_eq(H.play_type(game, "move", CENTER, Vector2i(3, 3))[0]["reason"], "escape_pending")
