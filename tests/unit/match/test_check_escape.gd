extends GutTest
## Check and check escape (D56-D60).

const H := preload("res://tests/unit/match/match_helper.gd")
const P := ChessMatch.PLAYER
const O := ChessMatch.OPPONENT
const ENEMY_KING := Vector2i(5, 5)


func _cost() -> int:
	return int(GameConfig.value("match", "check_escape_cost"))


func _game(player_pieces: Array, opponent_extra: Array = [], options: Dictionary = {}, king_upgrade: String = "") -> ChessMatch:
	var player_roster: Array = [H.piece("king", Vector2i(0, 0))] + player_pieces
	var opponent_roster: Array = [H.piece("king", ENEMY_KING, "standard", king_upgrade)] + opponent_extra
	return H.make(player_roster, opponent_roster, H.FIVE_MOVES, H.FIVE_MOVES, options)


func test_every_piece_type_can_give_check() -> void:
	var cases := [
		["rook", Vector2i(1, 0), Vector2i(1, 5)],
		["bishop", Vector2i(0, 2), Vector2i(1, 1)],
		["queen", Vector2i(2, 0), Vector2i(2, 5)],
		["knight", Vector2i(2, 2), Vector2i(3, 4)],
		["pawn", Vector2i(4, 3), Vector2i(4, 4)],
		["king", Vector2i(3, 3), Vector2i(4, 4)],
	]
	for case in cases:
		var game := _game([H.piece(case[0], case[1])])
		assert_false(game.in_check(O), case[0])
		var events := game.play(0, case[1], case[2])
		var checks := H.events_of(events, "check")
		assert_eq(checks.size(), 1, case[0])
		assert_true(game.in_check(O), case[0])
		assert_eq(checks[0]["side"], O)
		assert_eq(checks[0]["king_square"], ENEMY_KING)
		assert_eq(checks[0]["checkers"], [case[2]], case[0])
		assert_eq(game.pending_escape_side(), O, case[0])
		assert_eq(game.current_side(), P, "the mover keeps the turn")


func test_escape_squares_exclude_attacked_squares() -> void:
	var game := _game([H.piece("rook", Vector2i(1, 0))])
	var events := game.play(0, Vector2i(1, 0), Vector2i(1, 5))
	var expected := [Vector2i(4, 4), Vector2i(5, 4)]
	assert_eq(H.sorted(game.escape_squares()), expected)
	assert_eq(H.sorted(H.events_of(events, "check")[0]["escape_squares"]), expected)
	assert_true(H.events_of(events, "check")[0]["can_escape"])


func test_king_may_not_capture_a_defended_checker() -> void:
	var game := _game([H.piece("rook", Vector2i(4, 0)), H.piece("bishop", Vector2i(2, 3))])
	game.play(0, Vector2i(4, 0), Vector2i(4, 5))
	assert_eq(game.escape_squares(), [Vector2i(5, 4)] as Array[Vector2i])


func test_decline_leaves_the_king_in_check() -> void:
	var game := _game([H.piece("rook", Vector2i(1, 0))])
	game.play(0, Vector2i(1, 0), Vector2i(1, 5))
	var events := game.decline_escape()
	assert_eq(events, [{"type": "escape_declined", "side": O}] as Array[Dictionary])
	assert_eq(game.pending_escape_side(), -1)
	assert_eq(game.piece_at(ENEMY_KING).type, "king")
	assert_true(game.in_check(O))
	assert_eq(game.escape_penalty(O), 0)
	assert_gt(game.legal_plays(P).size(), 0, "the checking side continues")


func test_every_other_action_is_refused_while_an_escape_is_pending() -> void:
	var game := _game([H.piece("rook", Vector2i(1, 0))])
	game.play(0, Vector2i(1, 0), Vector2i(1, 5))
	var before := H.snapshot(game)
	assert_eq(game.play(0, Vector2i(1, 5), Vector2i(1, 4))[0]["reason"], "escape_pending")
	assert_eq(game.redraw()[0]["reason"], "escape_pending")
	assert_eq(game.end_turn()[0]["reason"], "escape_pending")
	assert_eq(game.escape(Vector2i(4, 5))[0]["reason"], "illegal_move", "attacked square")
	assert_eq(game.escape(Vector2i(3, 3))[0]["reason"], "illegal_move")
	assert_eq(game.legal_plays(P), [] as Array[Dictionary])
	assert_eq(game.legal_plays(O), [] as Array[Dictionary])
	assert_eq(game.targets(0, Vector2i(1, 5)), [] as Array[Vector2i])
	assert_false(game.is_card_playable(0))
	assert_false(game.can_redraw())
	assert_eq(H.snapshot(game), before)
	assert_eq(game.pending_escape_side(), O)


func test_escape_penalty_applies_at_next_turn_start_then_resets() -> void:
	var game := _game([H.piece("rook", Vector2i(1, 0))])
	game.play(0, Vector2i(1, 0), Vector2i(1, 5))
	var events := game.escape(Vector2i(5, 4))
	assert_eq(events[0]["cost"], _cost())
	assert_eq(events[0]["penalty"], _cost())
	assert_eq(game.escape_penalty(O), _cost())
	assert_eq(game.energy(O), 0, "nothing changes until the opponent's turn")
	events = game.end_turn()
	assert_eq(game.energy(O), game.max_energy(O) - _cost())
	assert_eq(H.events_of(events, "turn_start")[0]["escape_penalty"], _cost())
	assert_eq(H.events_of(events, "energy")[0]["escape_penalty"], _cost())
	assert_eq(game.escape_penalty(O), 0)
	game.end_turn()
	events = game.end_turn()
	assert_eq(game.energy(O), game.max_energy(O))
	assert_eq(H.events_of(events, "turn_start")[0]["escape_penalty"], 0)
