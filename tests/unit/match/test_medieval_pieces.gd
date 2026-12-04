extends GutTest
## Medieval pieces in ChessMatch: Jester (D102), Rock (D104-D107), Seer
## movement, Cat (D110-D112), Bounty Hunter / Sapper movement, Range +1 (D109).

const H := preload("res://tests/unit/match/match_helper.gd")
const P := ChessMatch.PLAYER
const O := ChessMatch.OPPONENT
const CENTER := Vector2i(2, 2)
const KING_TYPES: Array[String] = ["rock", "bounty_hunter", "sapper"]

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


# --- Movement -----------------------------------------------------------------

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


func test_seer_is_blocked_by_holes_and_pieces_and_captures() -> void:
	var game := _game([H.piece("seer", CENTER), H.piece("pawn", Vector2i(1, 1))], [H.piece("pawn", Vector2i(3, 1))],
		{"holes": [Vector2i(3, 3)] as Array[Vector2i]})
	assert_eq(H.sorted(game.piece_moves(CENTER)), H.sorted([Vector2i(1, 3), Vector2i(0, 4), Vector2i(3, 1)]))


func test_cat_leaps_exactly_two_over_pieces_and_holes() -> void:
	assert_eq(int(_cfg("cat")["leap"]), 2, "test written for leap 2")
	var game := _game([H.piece("cat", CENTER), H.piece("pawn", Vector2i(2, 3)), H.piece("pawn", Vector2i(2, 0))],
		[H.piece("pawn", Vector2i(3, 3)), H.piece("pawn", Vector2i(4, 4))],
		{"holes": [Vector2i(1, 2), Vector2i(0, 0)] as Array[Vector2i]})
	var expected := [Vector2i(4, 2), Vector2i(0, 2), Vector2i(2, 4), Vector2i(4, 0), Vector2i(0, 4), Vector2i(4, 4)]
	assert_eq(H.sorted(game.piece_moves(CENTER)), H.sorted(expected),
		"jumps own/enemy pieces and a hole; not onto own piece (2,0) or hole (0,0)")


func test_cat_in_corner() -> void:
	assert_eq(_moves_of("cat", Vector2i(0, 0)), H.sorted([Vector2i(2, 0), Vector2i(0, 2), Vector2i(2, 2)]))


# --- Jester -------------------------------------------------------------------

func test_jester_starts_as_its_first_form() -> void:
	var game := _game([H.piece("jester", CENTER)])
	var jester := game.piece_at(CENTER)
	assert_eq(jester.form, _forms()[0])
	assert_eq(jester.movement_type(), "knight")
	assert_eq(H.sorted(game.piece_moves(CENTER)), _moves_of("knight", CENTER))
	assert_eq(game.piece_at(Vector2i(5, 0)).form, "", "other pieces have no form")
	assert_eq(game.piece_at(Vector2i(5, 0)).movement_type(), "king")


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


func test_jester_of_the_side_moving_second_is_a_knight_on_its_first_turn() -> void:
	GameConfig.data("match")["player_moves_first"] = false
	var game := _game([H.piece("jester", CENTER)], [H.piece("jester", Vector2i(3, 4))])
	assert_eq(game.current_side(), O)
	assert_eq(game.piece_at(Vector2i(3, 4)).form, _forms()[0])
	var events := game.end_turn()
	assert_eq(game.current_side(), P)
	assert_eq(H.events_of(events, "jester_flip").size(), 0, "player's first turn")
	assert_eq(game.piece_at(CENTER).form, _forms()[0])
	events = game.end_turn()
	assert_eq(H.side_events(events, "jester_flip", O).size(), 1, "opponent's second turn")
	assert_eq(game.piece_at(Vector2i(3, 4)).form, _forms()[1])
	assert_eq(game.piece_at(CENTER).form, _forms()[0])


func test_jester_card_and_move_card_fit_either_form() -> void:
	var game := _game([H.piece("jester", CENTER)], [], {}, ["jester", "move", "move", "move", "move"])
	for form_index in 2:
		var expected := _moves_of(_forms()[form_index], CENTER)
		assert_eq(game.piece_at(CENTER).form, _forms()[form_index])
		assert_eq(H.sorted(game.targets(H.card_index(game, "jester"), CENTER)), expected, "jester card")
		assert_eq(H.sorted(game.targets(H.card_index(game, "move"), CENTER)), expected, "move card")
		_advance_to(game, P, 2)
	var to := Vector2i(4, 4)
	var events := H.play_type(game, "jester", CENTER, to)
	assert_eq(H.events_of(events, "move").size(), 1, "bishop-form Jester moved by its card")
	assert_eq(game.piece_at(to).type, "jester")


func test_no_move_check_uses_the_flipped_form() -> void:
	# King boxed in by holes; the Jester has knight moves but no bishop moves.
	var holes: Array[Vector2i] = [Vector2i(1, 0), Vector2i(1, 1), Vector2i(1, 2)]
	var game := H.make([H.piece("king", Vector2i(0, 0)), H.piece("jester", Vector2i(0, 1))],
		[H.piece("king", Vector2i(5, 5))], H.FIVE_MOVES, H.FIVE_MOVES, {"holes": holes})
	assert_false(game.is_over(), "knight form has moves")
	game.end_turn()
	game.end_turn()
	assert_true(game.is_over(), "bishop form has none (D14)")
	assert_eq(game.result()["winner"], O)
	assert_eq(game.result()["reason"], "no_moves")


# --- Rock ---------------------------------------------------------------------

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


func test_rock_is_immune_to_explosions() -> void:
	var game := H.make([H.piece("king", Vector2i(5, 0)), H.piece("rook", Vector2i(2, 0)), H.piece("rock", Vector2i(3, 3))],
		[H.piece("king", Vector2i(0, 5)), H.piece("pawn", Vector2i(2, 3)), H.piece("rock", Vector2i(1, 3))],
		H.FIVE_MOVES, H.FIVE_MOVES, {"player_artifacts": ["exploding"]})
	var events := game.play(0, Vector2i(2, 0), Vector2i(2, 3))
	assert_eq(H.events_of(events, "explosion").size(), 1)
	assert_eq(H.events_of(events, "capture").size(), 1, "only the pawn")
	assert_eq(game.piece_at(Vector2i(3, 3)).type, "rock")
	assert_eq(game.piece_at(Vector2i(1, 3)).type, "rock")
	assert_eq(game.score(P), _rock_bonus() + GameConfig.piece_value("pawn"))


func test_a_rock_never_gives_check() -> void:
	var game := _game([H.piece("rock", Vector2i(1, 3))])
	var events := H.play_type(game, "move", Vector2i(1, 3), Vector2i(1, 4))
	assert_eq(H.events_of(events, "move").size(), 1)
	assert_eq(H.events_of(events, "check").size(), 0)
	assert_false(game.in_check(O))
	assert_eq(game.pending_escape_side(), -1)


func test_escape_squares_ignore_a_rock() -> void:
	# The rook checks along rank 5; the king can't take the Rock on (5,4), and
	# the Rock does not attack (4,4).
	var game := H.make([H.piece("king", Vector2i(2, 0)), H.piece("rook", Vector2i(0, 1)), H.piece("rock", Vector2i(5, 4))],
		[H.piece("king", Vector2i(5, 5))])
	var events := game.play(0, Vector2i(0, 1), Vector2i(0, 5))
	var check := H.events_of(events, "check")
	assert_eq(check.size(), 1)
	assert_eq(check[0]["checkers"], [Vector2i(0, 5)])
	assert_eq(game.escape_squares(), [Vector2i(4, 4)] as Array[Vector2i])


func test_rock_never_ignites() -> void:
	var game := _game([H.piece("rock", CENTER, "fire")])
	assert_eq(game.piece_at(CENTER).burn_turns(), 0)
	var events := H.play_type(game, "move", CENTER, Vector2i(2, 3))
	assert_eq(H.events_of(events, "ignite").size(), 0)
	assert_false(game.piece_at(Vector2i(2, 3)).is_burning())


func test_one_rock_gives_the_opponent_its_start_bonus() -> void:
	var game := _game([H.piece("rock", Vector2i(0, 0))])
	assert_eq(game.score(O), _rock_bonus())
	assert_eq(game.score(P), 0)
	var initial := game.initial_events()
	var bonuses := H.events_of(initial, "start_bonus")
	assert_eq(bonuses, [{"type": "start_bonus", "side": O, "points": _rock_bonus(), "total": _rock_bonus(), "source": "rock"}])
	var types := initial.map(func(event: Dictionary) -> String: return event["type"])
	assert_lt(types.find("start_bonus"), types.find("turn_start"))


func test_start_bonus_sums_rocks_for_both_sides() -> void:
	var game := _game([H.piece("rock", Vector2i(0, 0)), H.piece("rock", Vector2i(1, 0))], [H.piece("rock", Vector2i(1, 5))])
	assert_eq(game.score(O), 2 * _rock_bonus())
	assert_eq(game.score(P), _rock_bonus())
	var bonuses := H.events_of(game.initial_events(), "start_bonus")
	assert_eq(bonuses.size(), 2, "one event per credited side")
	assert_eq(H.side_events(bonuses, "start_bonus", O)[0]["points"], 2 * _rock_bonus())
	assert_eq(H.side_events(bonuses, "start_bonus", P)[0]["points"], _rock_bonus())


func test_no_rock_no_start_bonus() -> void:
	var game := _game([H.piece("rook", Vector2i(0, 0))])
	assert_eq(H.events_of(game.initial_events(), "start_bonus").size(), 0)
	assert_eq(game.score(O), 0)


# --- Cat ----------------------------------------------------------------------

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


func test_cat_starts_with_its_lives_and_start_square() -> void:
	var game := _game([H.piece("cat", CENTER)])
	assert_eq(game.piece_at(CENTER).lives_left, int(_cfg("cat")["lives"]))
	assert_eq(game.piece_at(CENTER).start_square, CENTER)
	assert_eq(game.piece_at(Vector2i(5, 0)).lives_left, 1, "other pieces have one life")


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


func test_cat_is_lost_when_the_capturer_stands_on_its_start_square() -> void:
	var game := _game([H.piece("rook", Vector2i(2, 0))], [H.piece("cat", Vector2i(2, 4))])
	var events := game.play(0, Vector2i(2, 0), Vector2i(2, 4))
	assert_eq(H.events_of(events, "capture").size(), 1)
	assert_eq(H.events_of(events, "respawn").size(), 0)
	assert_eq(game.piece_at(Vector2i(2, 4)).type, "rook")
	assert_eq(game.pieces(O).size(), 1, "only the king is left")


func test_cat_is_lost_when_another_piece_took_its_start_square() -> void:
	var game := _cat_game("", [H.piece("knight", Vector2i(1, 4))])
	H.play_type(game, "move", Vector2i(1, 4), CAT_START)
	game.end_turn()
	var events := game.play(0, ROOK_START, CAT_AWAY)
	assert_eq(H.events_of(events, "capture").size(), 1)
	assert_eq(H.events_of(events, "respawn").size(), 0)
	assert_eq(game.piece_at(CAT_START).type, "knight")
	assert_true(game.pieces(O).all(func(piece: MatchPiece) -> bool: return piece.type != "cat"))


func test_shield_blocks_before_a_life_is_used() -> void:
	var game := _cat_game("shield")
	game.end_turn()
	var events := game.play(0, ROOK_START, CAT_AWAY)
	assert_eq(H.events_of(events, "shield_block").size(), 1)
	assert_eq(H.events_of(events, "respawn").size(), 0)
	assert_eq(game.piece_at(CAT_AWAY).lives_left, int(_cfg("cat")["lives"]))
	events = game.play(0, ROOK_START, CAT_AWAY)
	assert_eq(H.events_of(events, "respawn").size(), 1, "the next capture uses a life")
	assert_eq(game.piece_at(CAT_START).type, "cat")
	assert_false(game.piece_at(CAT_START).shield_active)


func test_cat_captured_in_an_explosion_respawns() -> void:
	var game := _cat_game("", [H.piece("pawn", Vector2i(2, 3))], [H.piece("rook", Vector2i(2, 0))],
		{"player_artifacts": ["exploding"]})
	game.end_turn()
	var events := game.play(0, Vector2i(2, 0), Vector2i(2, 3))
	var captures := H.events_of(events, "capture")
	assert_eq(captures.size(), 2)
	assert_eq(captures[1]["cause"], "explosion")
	assert_eq(captures[1]["piece_type"], "cat")
	var respawn := H.events_of(events, "respawn")
	assert_eq(respawn.size(), 1)
	assert_eq(respawn[0]["from"], CAT_AWAY)
	assert_eq(game.piece_at(CAT_START).type, "cat")
	assert_eq(game.score(P), GameConfig.piece_value("pawn") + GameConfig.piece_value("cat"))


func test_cat_burn_out_is_final() -> void:
	var cat_square := Vector2i(0, 0)
	var game := _game([H.piece("cat", cat_square, "fire")])
	H.play_type(game, "move", cat_square, Vector2i(0, 2))
	var burned := false
	while not burned and not game.is_over():
		var events := game.end_turn()
		burned = not H.events_of(events, "burn_out").is_empty()
		assert_eq(H.events_of(events, "respawn").size(), 0)
	assert_true(burned)
	assert_null(game.piece_at(cat_square), "start square stays empty")
	assert_true(game.pieces(P).all(func(piece: MatchPiece) -> bool: return piece.type != "cat"))


# --- Escape safety with a Cat (D124) ------------------------------------------

const ESCAPE_KING := Vector2i(4, 5)
const CAT_LEAP_FROM := Vector2i(1, 2)
const CAT_NEXT_TO_KING := Vector2i(3, 4)


## Player Cat next to the enemy king, then a rook check along rank 5.
func _cat_escape_game(cat_start: Vector2i, block_start: bool) -> ChessMatch:
	var game := H.make([H.piece("king", Vector2i(5, 0)), H.piece("rook", Vector2i(0, 0)),
		H.piece("cat", cat_start), H.piece("pawn", Vector2i(1, 1))], [H.piece("king", ESCAPE_KING)])
	if cat_start != CAT_NEXT_TO_KING:
		H.play_type(game, "move", cat_start, CAT_NEXT_TO_KING)
	if block_start:
		H.play_type(game, "move", Vector2i(1, 1), CAT_LEAP_FROM)
	assert_eq(H.events_of(H.play_type(game, "move", Vector2i(0, 0), Vector2i(0, 5)), "check").size(), 1)
	return game


func test_capturing_a_cat_that_respawns_onto_the_king_is_not_an_escape() -> void:
	var game := _cat_escape_game(CAT_LEAP_FROM, false)
	assert_eq(game.escape_squares(), [Vector2i(4, 4)] as Array[Vector2i], "the Cat would respawn and attack the king")


func test_capturing_a_cat_whose_start_square_is_blocked_is_an_escape() -> void:
	var game := _cat_escape_game(CAT_LEAP_FROM, true)
	assert_eq(H.sorted(game.escape_squares()), H.sorted([Vector2i(4, 4), CAT_NEXT_TO_KING]), "another piece blocks the respawn")


func test_capturing_a_cat_on_its_start_square_is_an_escape() -> void:
	var game := _cat_escape_game(CAT_NEXT_TO_KING, false)
	assert_eq(H.sorted(game.escape_squares()), H.sorted([Vector2i(4, 4), CAT_NEXT_TO_KING]), "the king landing there blocks the respawn")


# --- Check from a Jester flip (D126) -------------------------------------------

func test_first_side_follows_the_config() -> void:
	assert_eq(_game([]).first_side(), P)
	GameConfig.data("match")["player_moves_first"] = false
	assert_eq(_game([]).first_side(), O)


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


func test_turn_continues_after_declining_a_flip_check() -> void:
	var game := _flip_check_game()
	_advance_to(game, P, 2)
	game.decline_escape()
	assert_eq(game.current_side(), P)
	assert_eq(game.energy(P), game.max_energy(P))
	assert_false(game.legal_plays(P).is_empty())


func test_turn_continues_after_escaping_a_flip_check() -> void:
	var game := _flip_check_game()
	_advance_to(game, P, 2)
	var to: Vector2i = game.escape_squares()[0]
	assert_eq(game.escape(to)[0]["type"], "escape")
	assert_eq(game.escape_penalty(O), int(GameConfig.value("match", "check_escape_cost")))
	assert_eq(game.current_side(), P)
	assert_false(game.legal_plays(P).is_empty())


func test_a_flip_without_check_offers_nothing() -> void:
	var game := _game([H.piece("jester", CENTER)])
	var events := _advance_to(game, P, 2)
	assert_eq(H.events_of(events, "jester_flip").size(), 1)
	assert_eq(H.events_of(events, "check").size(), 0)
	assert_eq(game.pending_escape_side(), -1)


func test_an_unrelated_flip_does_not_offer_a_check_from_another_attacker() -> void:
	var game := _game([H.piece("jester", Vector2i(0, 0)), H.piece("rook", Vector2i(1, 1))], [], {}, H.FIVE_MOVES, Vector2i(2, 5))
	_advance_to(game, O, 1)
	assert_eq(H.play_type(game, "move", Vector2i(2, 5), Vector2i(1, 5))[0]["type"], "card_played", "the king walks into the rook's file")
	assert_true(game.in_check(O))
	var events := _advance_to(game, P, 2)
	assert_eq(H.events_of(events, "jester_flip").size(), 1)
	assert_eq(H.events_of(events, "check").size(), 0, "D126: only a flipped Jester triggers the offer")
	assert_eq(game.pending_escape_side(), -1)


func test_a_flip_check_when_the_opponent_moves_first() -> void:
	GameConfig.data("match")["player_moves_first"] = false
	var game := H.make([H.piece("king", Vector2i(4, 1))], [H.piece("king", Vector2i(0, 5)), H.piece("jester", Vector2i(2, 3))])
	assert_false(game.in_check(P))
	var events := _advance_to(game, O, 2)
	var checks := H.events_of(events, "check")
	assert_eq(checks.size(), 1)
	assert_eq(checks[0]["side"], P)
	assert_eq(game.pending_escape_side(), P)
	game.decline_escape()
	assert_eq(game.current_side(), O)
	assert_false(game.legal_plays(O).is_empty())


# --- Range +1 (D109) ----------------------------------------------------------

func test_range_on_king_movers_reaches_two_squares() -> void:
	for type in KING_TYPES:
		var moves := _moves_of(type, CENTER, "range")
		assert_eq(moves.size(), 16, type)
		assert_true(moves.has(Vector2i(4, 4)), type)


func test_range_on_seer_slides_one_further() -> void:
	var square := Vector2i(1, 1)
	assert_false(_moves_of("seer", square).has(Vector2i(4, 4)))
	var moves := _moves_of("seer", square, "range")
	assert_true(moves.has(Vector2i(4, 4)))
	assert_false(moves.has(Vector2i(5, 5)))


func test_range_does_nothing_for_the_cat() -> void:
	assert_eq(_moves_of("cat", CENTER, "range"), _moves_of("cat", CENTER))


func test_range_on_jester_only_in_knight_form() -> void:
	var game := _game([H.piece("jester", CENTER, "standard", "range")])
	assert_eq(H.sorted(game.piece_moves(CENTER)), _moves_of("knight", CENTER, "range"), "knight form: extra leaps")
	assert_ne(_moves_of("knight", CENTER, "range"), _moves_of("knight", CENTER))
	_advance_to(game, P, 2)
	assert_eq(H.sorted(game.piece_moves(CENTER)), _moves_of("bishop", CENTER), "bishop form: nothing")


# --- Clone --------------------------------------------------------------------

func test_clone_keeps_form_lives_start_square_and_mark() -> void:
	var game := _cat_game("", [H.piece("jester", Vector2i(0, 5))], [H.piece("jester", CENTER)])
	game.end_turn()
	game.play(0, ROOK_START, CAT_AWAY)
	game.piece_at(CENTER).marked = true
	var copy := game.clone()
	var jester := copy.piece_at(CENTER)
	assert_eq(jester.form, _forms()[1])
	assert_true(jester.marked)
	var cat := copy.piece_at(CAT_START)
	assert_eq(cat.lives_left, 1)
	assert_eq(cat.start_square, CAT_START)
	assert_eq(copy.piece_at(ROOK_START + Vector2i(0, 3)).start_square, ROOK_START)
	for _i in 2:
		copy.end_turn()
		if copy.pending_escape_side() != -1:
			copy.decline_escape()  # a flip may give check (D126)
	assert_eq(game.piece_at(CENTER).form, _forms()[1], "the original is untouched")
	assert_eq(copy.piece_at(CENTER).form, _forms()[0])
