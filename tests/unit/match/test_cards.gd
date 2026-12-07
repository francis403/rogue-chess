extends GutTest
## Cards, costs, energy, hand and deck cycle, Hold, Book, redraw (D4-D11).

const H := preload("res://tests/unit/match/match_helper.gd")
const P := ChessMatch.PLAYER
const O := ChessMatch.OPPONENT
const PLAYER_KING := Vector2i(0, 0)
const OPPONENT_KING := Vector2i(5, 5)


func _game(player_deck: Array, player_extra: Array = [], options: Dictionary = {}, opponent_deck: Array = H.FIVE_MOVES) -> ChessMatch:
	var player_roster: Array = [H.piece("king", PLAYER_KING)] + player_extra
	return H.make(player_roster, [H.piece("king", OPPONENT_KING)], player_deck, opponent_deck, options)


func _from_squares(plays: Array[Dictionary]) -> Array:
	var squares := []
	for play in plays:
		if not squares.has(play["from"]):
			squares.append(play["from"])
	return H.sorted(squares)


func test_typed_card_moves_only_pieces_of_its_type() -> void:
	var game := _game(["knight", "knight", "knight", "knight", "knight"],
		[H.piece("knight", Vector2i(1, 0)), H.piece("bishop", Vector2i(2, 0)), H.piece("pawn", Vector2i(3, 1))])
	assert_eq(_from_squares(game.legal_plays(P)), [Vector2i(1, 0)])


func test_king_can_only_move_with_a_move_card() -> void:
	var game := _game(["pawn", "knight", "bishop", "rook", "queen"],
		[H.piece("pawn", Vector2i(3, 1)), H.piece("knight", Vector2i(1, 0)), H.piece("bishop", Vector2i(2, 0)),
		H.piece("rook", Vector2i(5, 0)), H.piece("queen", Vector2i(4, 0))])
	assert_false(_from_squares(game.legal_plays(P)).has(PLAYER_KING))
	for card_index in game.hand(P).size():
		assert_eq(game.targets(card_index, PLAYER_KING), [] as Array[Vector2i])
	var events := H.play_type(game, "knight", PLAYER_KING, Vector2i(0, 1))
	assert_eq(events[0]["reason"], "wrong_card")


func test_playing_a_card_spends_energy_and_discards_it() -> void:
	var game := _game(["rook", "move", "move", "move", "move"], [H.piece("rook", Vector2i(5, 0))])
	assert_eq(game.energy(P), 3)
	var events := H.play_type(game, "rook", Vector2i(5, 0), Vector2i(5, 3))
	assert_eq(events[0]["type"], "card_played")
	assert_eq(events[0]["cost"], 2)
	assert_eq(game.energy(P), 1)
	assert_eq(game.hand(P).size(), 4)
	assert_eq(game.discard_size(P), 1)
	assert_eq(game.piece_at(Vector2i(5, 3)).type, "rook")


func test_end_turn_discards_unplayed_cards_and_passes_the_turn() -> void:
	var game := _game(H.FIVE_MOVES)
	var events := game.end_turn()
	assert_eq(game.hand(P).size(), 0)
	assert_eq(game.discard_size(P), 5)
	assert_eq(game.current_side(), O)
	assert_eq(H.events_of(events, "discard")[0]["card_uids"].size(), 5)
	assert_eq(H.events_of(events, "turn_end").size(), 1)
	assert_eq(H.events_of(events, "turn_start")[0]["side"], O)


func test_empty_draw_pile_reshuffles_the_discard() -> void:
	var game := _game(["move", "move", "move", "move", "move", "move", "move"])
	assert_eq(game.draw_pile_size(P), 2)
	game.end_turn()
	var events := game.end_turn()
	assert_eq(H.side_events(events, "shuffle", P).size(), 1)
	assert_eq(H.side_events(events, "shuffle", P)[0]["count"], 5)
	assert_eq(H.side_events(events, "draw", P).size(), 5)
	assert_eq(game.hand(P).size(), 5)
	assert_eq(game.draw_pile_size(P), 2)
	assert_eq(game.discard_size(P), 0)


func test_hold_card_stays_in_hand_and_counts_toward_hand_size() -> void:
	var deck := ["move:hold", "knight", "knight", "knight", "knight", "knight", "knight"]
	var game: ChessMatch = null
	for seed_value in range(1, 50):
		var candidate := _game(deck, [], {"seed": seed_value})
		if H.card_index(candidate, "move", "hold") >= 0:
			game = candidate
			break
	assert_not_null(game, "some seed puts the Hold card in the opening hand")
	if game == null:
		return
	game.end_turn()
	assert_eq(game.hand(P).size(), 1)
	assert_eq(game.hand(P)[0].upgrade, "hold")
	var events := game.end_turn()
	assert_eq(game.hand(P).size(), 5)
	assert_eq(H.side_events(events, "draw", P).size(), 4, "Hold card counts toward the hand size")
	assert_true(H.card_index(game, "move", "hold") >= 0)


func test_book_cards_are_always_in_the_opening_hand() -> void:
	var deck := ["knight:book", "bishop:book", "move", "move", "move", "move", "move", "move", "move", "move"]
	for seed_value in range(1, 30):
		var game := _game(deck, [], {"seed": seed_value})
		var types := H.hand_types(game, P)
		assert_true(types.has("knight") and types.has("bishop"), "seed %d" % seed_value)


func test_redraw_only_when_no_card_is_playable() -> void:
	var game := _game(H.FIVE_MOVES)
	assert_false(game.can_redraw())
	var before := H.snapshot(game)
	assert_eq(game.redraw()[0]["reason"], "redraw_not_allowed")
	assert_eq(H.snapshot(game), before)


func test_redraw_costs_energy_discards_and_draws_back_up() -> void:
	var game := _game(["rook", "rook", "rook", "rook", "rook", "rook", "rook"])
	assert_true(game.can_redraw(), "no rook on the board")
	var events := game.redraw()
	assert_eq(events[0]["type"], "redraw")
	assert_eq(game.energy(P), 2)
	assert_eq(H.events_of(events, "discard")[0]["card_uids"].size(), 5)
	assert_eq(H.events_of(events, "draw").size(), 5)
	assert_eq(game.hand(P).size(), 5)
	assert_eq(game.deck_size(P), 7)
