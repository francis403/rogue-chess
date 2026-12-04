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


func test_pick_play_prefers_typed_card_on_tie() -> void:
	var game := _game(["move", "knight", "pawn", "pawn", "pawn"], [H.piece("knight", Vector2i(1, 0))])
	var play := MatchUiLogic.pick_play(game, Vector2i(1, 0), Vector2i(2, 2))
	assert_eq(game.hand(P)[play["card_index"]].type, "knight")


func test_pick_play_prefers_cheaper_upgraded_card() -> void:
	var game := _game(["move", "knight:cheaper", "pawn", "pawn", "pawn"], [H.piece("knight", Vector2i(1, 0))])
	var play := MatchUiLogic.pick_play(game, Vector2i(1, 0), Vector2i(2, 2))
	assert_eq(game.hand(P)[play["card_index"]].upgrade, "cheaper")


func test_pick_play_is_empty_for_illegal_target() -> void:
	var game := _game(["knight", "pawn", "pawn", "pawn", "pawn"], [H.piece("knight", Vector2i(1, 0))])
	assert_eq(MatchUiLogic.pick_play(game, Vector2i(1, 0), Vector2i(1, 1)), {})


func test_targets_for_piece_merges_all_cards() -> void:
	var game := _game(["pawn", "pawn", "pawn", "pawn", "pawn"], [H.piece("pawn", Vector2i(2, 1))])
	assert_eq(MatchUiLogic.targets_for_piece(game, Vector2i(2, 1)), [Vector2i(2, 2)] as Array[Vector2i])
	assert_eq(MatchUiLogic.targets_for_piece(game, Vector2i(0, 0)), [] as Array[Vector2i], "no Move card, king can't move")


func test_movable_pieces_lists_each_piece_once() -> void:
	var game := _game(["move", "move", "move", "move", "move"], [H.piece("pawn", Vector2i(2, 1))])
	assert_eq(H.sorted(MatchUiLogic.movable_pieces(game)), [Vector2i(0, 0), Vector2i(2, 1)])


func test_unplayable_reason_names_missing_piece() -> void:
	var game := _game(["rook", "pawn", "pawn", "pawn", "pawn"], [H.piece("pawn", Vector2i(2, 1))])
	var rook_index := H.card_index(game, "rook")
	assert_string_contains(MatchUiLogic.unplayable_reason(game, rook_index), "No rook")
	assert_eq(MatchUiLogic.unplayable_reason(game, H.card_index(game, "pawn")), "")


func test_event_text_names_squares() -> void:
	var line := EventText.describe({"type": "move", "side": 0, "piece_type": "knight", "from": Vector2i(1, 0), "to": Vector2i(2, 2)}, ["You", "Rex"])
	assert_eq(line, "Knight b1 → c3")
	assert_eq(EventText.describe({"type": "energy", "side": 0, "energy": 3}, ["You", "Rex"]), "")


func test_redraw_leaves_a_play_compares_with_cheapest_deck_card() -> void:
	var deck := H.cards(["rook", "queen", "knight"])
	assert_true(MatchUiLogic.redraw_leaves_a_play(2, 1, deck, true), "1 energy left pays for the knight")
	assert_false(MatchUiLogic.redraw_leaves_a_play(1, 1, deck, true), "0 energy left pays for nothing")
	assert_true(MatchUiLogic.redraw_leaves_a_play(1, 1, H.cards(["pawn:cheaper"]), true), "a 0-cost card counts")
	assert_false(MatchUiLogic.redraw_leaves_a_play(3, 1, [], true))
	var scouts := H.cards(["scout:cheaper", "rook"])
	assert_true(MatchUiLogic.redraw_leaves_a_play(1, 1, scouts, true), "a 0-cost Scout counts while cards are hidden")
	assert_false(MatchUiLogic.redraw_leaves_a_play(1, 1, scouts, false), "not when nothing is hidden")


func _checking_game() -> ChessMatch:
	# The player's rook gives check along the file; the opponent king can step aside.
	var game := H.make([H.piece("king", Vector2i(0, 0)), H.piece("rook", Vector2i(3, 1))],
		[H.piece("king", Vector2i(2, 5))], ["rook", "rook", "rook", "rook", "rook"])
	game.play(H.card_index(game, "rook"), Vector2i(3, 1), Vector2i(2, 1))
	return game


func test_next_turn_energy_counts_pending_escapes() -> void:
	var game := _checking_game()
	assert_eq(game.pending_escape_side(), ChessMatch.OPPONENT)
	assert_eq(MatchUiLogic.next_turn_energy(game, ChessMatch.OPPONENT), 3)
	assert_eq(MatchUiLogic.next_turn_energy(game, ChessMatch.OPPONENT, 1), 2)
	game.escape(game.escape_squares()[0])
	assert_eq(MatchUiLogic.next_turn_energy(game, ChessMatch.OPPONENT), 2)


func test_escape_targets_split_moves_and_captures() -> void:
	var game := _checking_game()
	var targets := MatchUiLogic.escape_targets(game)
	assert_eq(targets["captures"], [] as Array[Vector2i])
	assert_eq(H.sorted(targets["moves"]), H.sorted(game.escape_squares()))
	assert_false(targets["moves"].is_empty())


func test_event_text_for_check_and_escape() -> void:
	var names := ["You", "Rex"]
	var check := {"type": "check", "side": 1, "king_square": Vector2i(2, 5), "can_escape": true}
	assert_eq(EventText.describe(check, names), "Check! Rex's king on c6 is attacked")
	var escape := {"type": "escape", "side": 1, "from": Vector2i(2, 5), "to": Vector2i(3, 5), "cost": 1}
	assert_string_contains(EventText.describe(escape, names), "c6 → d6")
	assert_eq(EventText.describe({"type": "escape_declined", "side": 0}, names), "You stayed in check")


func test_unplayable_reason_for_energy_and_move_cards() -> void:
	var game := _game(["queen", "rook", "move", "pawn", "pawn"], [H.piece("queen", Vector2i(2, 1)), H.piece("rook", Vector2i(4, 0))])
	game.play(H.card_index(game, "rook"), Vector2i(4, 0), Vector2i(4, 3))
	# 3 energy - 2 for the rook leaves 1: the queen (3) is too dear.
	assert_string_contains(MatchUiLogic.unplayable_reason(game, H.card_index(game, "queen")), "Not enough energy")
	assert_eq(MatchUiLogic.unplayable_reason(game, H.card_index(game, "move")), "", "Move is still playable")


func test_escape_cost_comes_from_config() -> void:
	assert_eq(MatchUiLogic.escape_cost(), int(GameConfig.value("match", "check_escape_cost")))
	assert_gt(MatchUiLogic.escape_cost(), 0)


# --- Mark and Sap (D114, D116, D123) ------------------------------------------------

func _effect_game(deck: Array) -> ChessMatch:
	return H.make([H.piece("king", Vector2i(0, 0))], [H.piece("king", Vector2i(5, 5)), H.piece("rock", Vector2i(4, 5))], deck)


func test_playable_non_moves_lists_mark_and_sap_once_and_counts_as_a_play() -> void:
	var game := _effect_game(["mark", "sap", "sap", "pawn", "pawn"])
	assert_eq(game.legal_plays(P), [] as Array[Dictionary], "no Move card: nothing moves")
	var types := MatchUiLogic.playable_non_moves(game)
	types.sort()
	assert_eq(types, ["mark", "sap"] as Array[String], "each once, in hand order")
	assert_true(MatchUiLogic.has_play(game), "an effect play is a play (D116)")


func test_plays_at_once_and_needs_target() -> void:
	assert_true(MatchUiLogic.plays_at_once(CardData.new("sap")))
	assert_true(MatchUiLogic.plays_at_once(CardData.new("scout")))
	assert_false(MatchUiLogic.plays_at_once(CardData.new("mark")))
	assert_true(MatchUiLogic.needs_target(CardData.new("mark")))
	assert_false(MatchUiLogic.needs_target(CardData.new("jester")))


func test_unplayable_mark_without_target_says_so() -> void:
	# Only the opponent's Rock and king: the king can be marked, so mark it first.
	var game := _effect_game(["mark", "mark", "pawn", "pawn", "pawn"])
	var first := H.card_index(game, "mark")
	game.play_effect(first, Vector2i(5, 5))
	var second := H.card_index(game, "mark")
	assert_eq(game.effect_targets(second), [] as Array[Vector2i], "the Rock can't be marked, the king already is")
	assert_eq(MatchUiLogic.unplayable_reason(game, second), "No enemy piece can be marked")
	assert_false(MatchUiLogic.playable_non_moves(game).has("mark"))


func test_next_turn_penalty_adds_sap_to_escapes() -> void:
	var game := _effect_game(["sap", "sap", "pawn", "pawn", "pawn"])
	game.play_effect(H.card_index(game, "sap"))
	game.play_effect(H.card_index(game, "sap"))
	var amount := int(GameConfig.data("cards")["sap"]["amount"])
	assert_eq(MatchUiLogic.next_turn_penalty(game, ChessMatch.OPPONENT), 2 * amount)
	assert_eq(MatchUiLogic.next_turn_energy(game, ChessMatch.OPPONENT), maxi(game.max_energy(ChessMatch.OPPONENT) - 2 * amount, 0))
	assert_eq(MatchUiLogic.next_turn_penalty(game, P), 0)


func test_unplayable_reason_names_new_piece_types_in_words() -> void:
	var game := _game(["bounty_hunter", "pawn", "pawn", "pawn", "pawn"], [H.piece("pawn", Vector2i(2, 1))])
	assert_string_contains(MatchUiLogic.unplayable_reason(game, H.card_index(game, "bounty_hunter")), "No bounty hunter")
