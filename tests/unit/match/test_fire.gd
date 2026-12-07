extends GutTest
## Fire piece set (D22-D25).

const H := preload("res://tests/unit/match/match_helper.gd")
const P := ChessMatch.PLAYER
const O := ChessMatch.OPPONENT
const FIRE := "fire"


func _burn_turns() -> int:
	return int(GameConfig.data("piece_sets")["sets"]["fire"]["burn_turns"])


func _fire_game(player_extra: Array, opponent_extra: Array = [], options: Dictionary = {}) -> ChessMatch:
	var player_roster: Array = [H.piece("king", Vector2i(5, 0), FIRE)] + player_extra
	var opponent_roster: Array = [H.piece("king", Vector2i(5, 5))] + opponent_extra
	return H.make(player_roster, opponent_roster, H.FIVE_MOVES, H.FIVE_MOVES, options)


func test_fire_piece_ignites_the_first_time_it_moves() -> void:
	var game := _fire_game([H.piece("rook", Vector2i(0, 0), FIRE)])
	assert_false(game.piece_at(Vector2i(0, 0)).is_burning())
	var events := game.play(0, Vector2i(0, 0), Vector2i(0, 2))
	var ignite := H.events_of(events, "ignite")
	assert_eq(ignite.size(), 1)
	assert_eq(ignite[0]["turns_left"], _burn_turns())
	assert_eq(game.piece_at(Vector2i(0, 2)).burn_turns_left, _burn_turns())
	events = game.play(0, Vector2i(0, 2), Vector2i(0, 3))
	assert_eq(H.events_of(events, "ignite").size(), 0, "moving again does not reset")


func test_burn_ticks_at_end_of_owner_turn_and_burns_out() -> void:
	var game := _fire_game([H.piece("rook", Vector2i(0, 0), FIRE)])
	game.play(0, Vector2i(0, 0), Vector2i(0, 2))
	var events := game.end_turn()
	assert_eq(H.events_of(events, "burn_tick")[0]["turns_left"], _burn_turns() - 1, "ignition turn counts")
	game.end_turn()
	assert_eq(game.piece_at(Vector2i(0, 2)).burn_turns_left, _burn_turns() - 1, "opponent turn does not tick")
	game.end_turn()
	game.end_turn()
	assert_eq(game.piece_at(Vector2i(0, 2)).burn_turns_left, 1)
	events = game.end_turn()
	assert_null(game.piece_at(Vector2i(0, 2)), "burned out")
	var burn_out := H.events_of(events, "burn_out")
	assert_eq(burn_out.size(), 1)
	assert_eq(burn_out[0]["by_side"], O)
	assert_eq(burn_out[0]["points"], 4, "fire rook worth 5 - 1")
	assert_eq(game.score(O), 4)
	assert_eq(game.result(), {})


func test_fire_capture_bonus() -> void:
	var game := _fire_game([H.piece("knight", Vector2i(0, 0), FIRE)], [H.piece("pawn", Vector2i(1, 2))])
	var events := game.play(0, Vector2i(0, 0), Vector2i(1, 2))
	assert_eq(game.score(P), 3, "pawn 1 + fire bonus 2")
	assert_eq(H.events_of(events, "capture")[0]["points"], 3)


func test_fire_pieces_are_worth_one_less_and_fire_pawns_zero() -> void:
	var game := _fire_game([H.piece("pawn", Vector2i(0, 1), FIRE), H.piece("rook", Vector2i(1, 1), FIRE)],
		[H.piece("rook", Vector2i(0, 5)), H.piece("bishop", Vector2i(3, 3))])
	game.end_turn()
	game.play(0, Vector2i(0, 5), Vector2i(0, 1))
	assert_eq(game.score(O), 0, "fire pawn worth 0")
	game.play(0, Vector2i(3, 3), Vector2i(1, 1))
	assert_eq(game.score(O), 4, "fire rook worth 4")
