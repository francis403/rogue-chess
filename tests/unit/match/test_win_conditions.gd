extends GutTest
## Win/loss reasons (king, score, no_moves, turn_limit), D13 order and promotion (D12).

const H := preload("res://tests/unit/match/match_helper.gd")
const P := ChessMatch.PLAYER
const O := ChessMatch.OPPONENT

var _saved_moves_first: Variant


func before_each() -> void:
	_saved_moves_first = GameConfig.data("match")["player_moves_first"]


func after_each() -> void:
	GameConfig.data("match")["player_moves_first"] = _saved_moves_first


func _assert_actions_rejected(game: ChessMatch) -> void:
	var before := H.snapshot(game)
	assert_eq(game.play(0, Vector2i(0, 0), Vector2i(0, 1))[0]["type"], "error")
	assert_eq(game.end_turn()[0]["reason"], "match_over")
	assert_eq(game.redraw()[0]["type"], "error")
	assert_false(game.can_redraw())
	assert_eq(game.legal_plays(game.current_side()), [] as Array[Dictionary])
	assert_eq(H.snapshot(game), before)


func test_capturing_the_enemy_king_wins() -> void:
	var game := H.make([H.piece("king", Vector2i(5, 0)), H.piece("rook", Vector2i(0, 2))], [H.piece("king", Vector2i(0, 5))])
	var events := game.play(0, Vector2i(0, 2), Vector2i(0, 5))
	assert_true(game.is_over())
	var result := game.result()
	assert_eq(result["winner"], P)
	assert_eq(result["reason"], "king")
	assert_eq(H.events_of(events, "match_over")[0]["winner"], P)
	assert_eq(H.events_of(events, "capture")[0]["piece_type"], "king")
	assert_eq(game.score(P), 0, "king is worth 0")
	_assert_actions_rejected(game)


func test_losing_your_king_loses() -> void:
	var game := H.make([H.piece("king", Vector2i(0, 0))], [H.piece("king", Vector2i(5, 5)), H.piece("rook", Vector2i(0, 5))])
	game.end_turn()
	game.play(0, Vector2i(0, 5), Vector2i(0, 0))
	assert_eq(game.result()["winner"], O)
	assert_eq(game.result()["reason"], "king")


func test_first_to_target_score_wins() -> void:
	assert_eq(GameConfig.value("match", "target_score"), 10.0)
	var game := H.make([H.piece("king", Vector2i(5, 0)), H.piece("rook", Vector2i(3, 2))],
		[H.piece("king", Vector2i(0, 5)), H.piece("queen", Vector2i(3, 5)), H.piece("knight", Vector2i(4, 5))])
	game.play(0, Vector2i(3, 2), Vector2i(3, 5))
	game.decline_escape()
	assert_eq(game.score(P), 8)
	assert_false(game.is_over())
	var events := game.play(0, Vector2i(3, 5), Vector2i(4, 5))
	assert_eq(game.score(P), 11)
	assert_eq(game.result()["reason"], "score")
	assert_eq(game.result()["winner"], P)
	assert_eq(game.result()["scores"], [11, 0])
	var score_events := H.events_of(events, "score")
	assert_eq(score_events[0]["points"], 3)
	assert_eq(score_events[0]["total"], 11)


func test_side_without_any_piece_move_at_turn_start_loses() -> void:
	var game := H.make([H.piece("pawn", Vector2i(0, 4))], [H.piece("king", Vector2i(0, 5))])
	assert_true(game.is_over(), "player is stuck before playing")
	assert_eq(game.result()["winner"], O)
	assert_eq(game.result()["reason"], "no_moves")
	assert_eq(H.events_of(game.initial_events(), "match_over").size(), 1)


func test_bad_hand_is_not_a_loss() -> void:
	var game := H.make([H.piece("king", Vector2i(5, 0))], [H.piece("king", Vector2i(0, 5))], ["rook", "rook", "rook", "rook", "rook"])
	assert_false(game.is_over())
	assert_eq(game.legal_plays(P), [] as Array[Dictionary])


func _run_to_turn_limit(game: ChessMatch) -> int:
	var turns := 0
	while not game.is_over() and turns < 1000:
		game.end_turn()
		turns += 1
	return turns


func test_turn_limit_tie_goes_to_the_opponent() -> void:
	var game := H.make([H.piece("king", Vector2i(5, 0))], [H.piece("king", Vector2i(0, 5))])
	var max_rounds := int(GameConfig.value("match", "max_rounds"))
	assert_eq(game.max_rounds(), max_rounds)
	assert_eq(_run_to_turn_limit(game), max_rounds * 2)
	assert_eq(game.result()["reason"], "turn_limit")
	assert_eq(game.result()["winner"], O)
	assert_eq(game.result()["rounds"], max_rounds)
	assert_eq(game.current_round(), max_rounds)


func test_player_pawn_promotes_to_queen_on_the_far_rank() -> void:
	var data := PieceData.new("pawn")
	var roster := [{"piece": data, "square": Vector2i(1, 4)}, H.piece("king", Vector2i(5, 0))]
	var game := H.make(roster, [H.piece("king", Vector2i(5, 3))], ["pawn", "pawn", "move", "move", "move"])
	var events := H.play_type(game, "pawn", Vector2i(1, 4), Vector2i(1, 5))
	var promotion := H.events_of(events, "promotion")
	assert_eq(promotion.size(), 1)
	assert_eq(promotion[0]["piece_type"], "queen")
	var queen := game.piece_at(Vector2i(1, 5))
	assert_eq(queen.type, "queen")
	assert_true(queen.is_promoted)
	assert_eq(game.piece_moves(Vector2i(1, 5)).size(), 15, "moves like a queen")
	assert_eq(game.targets(H.card_index(game, "pawn"), Vector2i(1, 5)), [] as Array[Vector2i], "pawn card no longer moves it")
	assert_gt(game.targets(H.card_index(game, "move"), Vector2i(1, 5)).size(), 0)
	assert_eq(data.type, "pawn", "collection piece untouched")
