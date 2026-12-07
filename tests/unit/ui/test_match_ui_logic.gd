extends GutTest
## Piece-first card choice and the other legal-play filters used by the match screen.

const H := preload("res://tests/unit/match/match_helper.gd")
const P := ChessMatch.PLAYER


func _game(deck: Array, extra: Array) -> ChessMatch:
	var roster: Array = [H.piece("king", Vector2i(0, 0))] + extra
	return H.make(roster, [H.piece("king", Vector2i(5, 5))], deck)


func test_pick_play_prefers_cheapest_card() -> void:
	var game := _game(["rook", "move", "pawn", "pawn", "pawn"], [H.piece("rook", Vector2i(3, 0))])
	var play := MatchUiLogic.pick_play(game, Vector2i(3, 0), Vector2i(3, 3))
	assert_eq(game.hand(P)[play["card_index"]].type, "move")


func test_pick_play_is_empty_for_illegal_target() -> void:
	var game := _game(["knight", "pawn", "pawn", "pawn", "pawn"], [H.piece("knight", Vector2i(1, 0))])
	assert_eq(MatchUiLogic.pick_play(game, Vector2i(1, 0), Vector2i(1, 1)), {})


func test_targets_for_piece_merges_all_cards() -> void:
	var game := _game(["pawn", "pawn", "pawn", "pawn", "pawn"], [H.piece("pawn", Vector2i(2, 1))])
	assert_eq(MatchUiLogic.targets_for_piece(game, Vector2i(2, 1)), [Vector2i(2, 2)] as Array[Vector2i])
	assert_eq(MatchUiLogic.targets_for_piece(game, Vector2i(0, 0)), [] as Array[Vector2i], "no Move card, king can't move")


func _checking_game() -> ChessMatch:
	# The player's rook gives check along the file; the opponent king can step aside.
	var game := H.make([H.piece("king", Vector2i(0, 0)), H.piece("rook", Vector2i(3, 1))],
		[H.piece("king", Vector2i(2, 5))], ["rook", "rook", "rook", "rook", "rook"])
	game.play(H.card_index(game, "rook"), Vector2i(3, 1), Vector2i(2, 1))
	return game


func test_escape_targets_split_moves_and_captures() -> void:
	var game := _checking_game()
	var targets := MatchUiLogic.escape_targets(game)
	assert_eq(targets["captures"], [] as Array[Vector2i])
	assert_eq(H.sorted(targets["moves"]), H.sorted(game.escape_squares()))
	assert_false(targets["moves"].is_empty())
