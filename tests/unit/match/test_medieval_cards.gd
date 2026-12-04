extends GutTest
## Medieval cards in ChessMatch: added cards (D113), Mark (D114), Sap (D123),
## effect plays and the redraw rule (D116), Seer preview (D108).

const H := preload("res://tests/unit/match/match_helper.gd")
const P := ChessMatch.PLAYER
const O := ChessMatch.OPPONENT
const NO_TARGET := ChessMatch.NO_TARGET
const PLAYER_KING := Vector2i(5, 0)
const ENEMY_KING := Vector2i(0, 5)
const FOUR_MOVES: Array = ["move", "move", "move", "move"]
const THREE_MOVES: Array = ["move", "move", "move"]


func _game(player_extra: Array, opponent_extra: Array = [], player_deck: Array = FOUR_MOVES,
		opponent_deck: Array = H.FIVE_MOVES, options: Dictionary = {}) -> ChessMatch:
	var player_roster: Array = [H.piece("king", PLAYER_KING)] + player_extra
	var opponent_roster: Array = [H.piece("king", ENEMY_KING)] + opponent_extra
	return H.make(player_roster, opponent_roster, player_deck, opponent_deck, options)


func _mark_bonus() -> int:
	return int(GameConfig.data("cards")["mark"]["bonus"])


func _sap_amount() -> int:
	return int(GameConfig.data("cards")["sap"]["amount"])


func _count(types: Array[String], type: String) -> int:
	return types.count(type)


func _mark(game: ChessMatch, target: Vector2i) -> Array[Dictionary]:
	return game.play_effect(H.card_index(game, "mark"), target)


func _sap(game: ChessMatch) -> Array[Dictionary]:
	return game.play_effect(H.card_index(game, "sap"))


# --- Added cards (D113) ----------------------------------------------------------

func test_deployed_hunter_and_sapper_add_their_cards() -> void:
	var game := _game([H.piece("bounty_hunter", Vector2i(0, 0)), H.piece("sapper", Vector2i(1, 0))], [], THREE_MOVES)
	assert_eq(game.deck_size(P), 5)
	var types := H.hand_types(game, P)
	assert_eq(_count(types, "mark"), 1)
	assert_eq(_count(types, "sap"), 1)
	assert_eq(_count(types, "move"), 3)


func test_extra_card_upgrades_add_one_more() -> void:
	var game := _game([H.piece("bounty_hunter", Vector2i(0, 0), "standard", "extra_mark"),
		H.piece("sapper", Vector2i(1, 0), "standard", "extra_sap")], [], ["move"])
	assert_eq(game.deck_size(P), 5)
	var types := H.hand_types(game, P)
	assert_eq(_count(types, "mark"), 2)
	assert_eq(_count(types, "sap"), 2)


func test_opponent_pieces_add_cards_too() -> void:
	var game := _game([], [H.piece("bounty_hunter", Vector2i(3, 5)), H.piece("sapper", Vector2i(4, 5))], FOUR_MOVES, THREE_MOVES)
	assert_eq(game.deck_size(O), 5)
	var types := H.hand_types(game, O)
	assert_eq(_count(types, "mark"), 1)
	assert_eq(_count(types, "sap"), 1)
	assert_eq(game.deck_size(P), 4, "the player's deck is unchanged")


func test_setup_deck_is_not_mutated() -> void:
	var setup := H.setup([H.piece("king", PLAYER_KING), H.piece("bounty_hunter", Vector2i(0, 0), "standard", "extra_mark")],
		[H.piece("king", ENEMY_KING), H.piece("sapper", Vector2i(3, 5))], FOUR_MOVES, FOUR_MOVES)
	var player_deck: Array = setup["player"]["deck"]
	var uids := player_deck.map(func(card: CardData) -> int: return card.uid)
	var game := ChessMatch.new(setup)
	assert_eq(game.deck_size(P), 6)
	assert_eq(player_deck.size(), 4)
	assert_eq(player_deck.map(func(card: CardData) -> int: return card.uid), uids)
	assert_eq(setup["opponent"]["deck"].size(), 4)


func test_no_hunter_means_no_mark() -> void:
	var game := _game([H.piece("rook", Vector2i(0, 0))])
	assert_eq(game.deck_size(P), 4)
	assert_eq(_count(H.hand_types(game, P), "mark"), 0)
	assert_eq(game.effect_plays(P), [] as Array[Dictionary])


# --- Mark (D114) -----------------------------------------------------------------

func test_mark_targets_are_capturable_unmarked_enemy_pieces() -> void:
	var game := _game([H.piece("bounty_hunter", Vector2i(0, 0))],
		[H.piece("pawn", Vector2i(1, 4)), H.piece("rock", Vector2i(3, 5))])
	var mark_index := H.card_index(game, "mark")
	var expected := H.sorted([ENEMY_KING, Vector2i(1, 4)])
	assert_eq(H.sorted(game.effect_targets(mark_index)), expected, "king yes, Rock and own pieces no")
	var targets := game.effect_plays(P).map(func(play: Dictionary) -> Vector2i:
		assert_eq(play["card_index"], mark_index)
		return play["target"])
	assert_eq(H.sorted(targets), expected)
	assert_true(game.is_card_playable(mark_index))
	assert_eq(game.effect_targets(H.card_index(game, "move")), [] as Array[Vector2i], "not a Mark")
	assert_eq(game.legal_plays(P).filter(func(play: Dictionary) -> bool: return play["card_index"] == mark_index), [],
		"legal_plays stays move-only")


func test_play_mark_marks_the_piece() -> void:
	var game := _game([H.piece("bounty_hunter", Vector2i(0, 0))], [H.piece("pawn", Vector2i(1, 4))])
	var mark_index := H.card_index(game, "mark")
	var card: CardData = game.hand(P)[mark_index]
	var pawn := game.piece_at(Vector2i(1, 4))
	var events := game.play_effect(mark_index, Vector2i(1, 4))
	var energy := game.max_energy(P) - card.cost()
	assert_eq(events, [
		{"type": "card_played", "side": P, "card_index": mark_index, "card_uid": card.uid,
			"card_type": "mark", "cost": card.cost(), "energy": energy},
		{"type": "mark", "side": P, "uid": pawn.uid, "square": Vector2i(1, 4), "bonus": _mark_bonus()},
	] as Array[Dictionary])
	assert_true(game.piece_at(Vector2i(1, 4)).marked)
	assert_eq(game.piece_at(Vector2i(1, 4)).mark_bonus(), _mark_bonus())
	assert_eq(game.energy(P), energy)
	assert_eq(game.discard_size(P), 1)
	assert_false(game.piece_at(ENEMY_KING).marked)


func test_mark_refusals() -> void:
	var game := _game([H.piece("bounty_hunter", Vector2i(0, 0), "standard", "extra_mark")],
		[H.piece("pawn", Vector2i(1, 4)), H.piece("rock", Vector2i(3, 5))], THREE_MOVES)
	_mark(game, Vector2i(1, 4))
	var before := H.snapshot(game)
	assert_eq(_mark(game, Vector2i(1, 4))[0]["reason"], "bad_target", "already marked")
	assert_eq(_mark(game, Vector2i(0, 0))[0]["reason"], "bad_target", "own piece")
	assert_eq(_mark(game, Vector2i(3, 5))[0]["reason"], "bad_target", "Rock")
	assert_eq(_mark(game, Vector2i(2, 2))[0]["reason"], "bad_target", "empty square")
	assert_eq(_mark(game, NO_TARGET)[0]["reason"], "bad_target", "no target")
	assert_eq(game.play_effect(H.card_index(game, "move"), ENEMY_KING)[0]["reason"], "wrong_card", "move card")
	assert_eq(game.play_effect(99, ENEMY_KING)[0]["reason"], "bad_card_index")
	assert_eq(game.play(H.card_index(game, "mark"), Vector2i(0, 0), Vector2i(0, 1))[0]["reason"], "wrong_card", "Mark via play()")
	assert_eq(H.snapshot(game), before, "refusals change nothing")
	assert_eq(game.effect_targets(H.card_index(game, "mark")), [ENEMY_KING] as Array[Vector2i])


func test_unaffordable_mark() -> void:
	var game := _game([H.piece("bounty_hunter", Vector2i(0, 0))])
	var king_steps: Array[Vector2i] = [PLAYER_KING, Vector2i(5, 1), PLAYER_KING, Vector2i(5, 1)]
	for i in 3:
		H.play_type(game, "move", king_steps[i], king_steps[i + 1])
	assert_eq(game.energy(P), 0)
	var mark_index := H.card_index(game, "mark")
	assert_eq(game.effect_targets(mark_index), [] as Array[Vector2i])
	assert_eq(game.effect_plays(P), [] as Array[Dictionary])
	assert_false(game.is_card_playable(mark_index))
	assert_eq(_mark(game, ENEMY_KING)[0]["reason"], "not_enough_energy")


func test_effect_plays_only_for_the_side_to_move() -> void:
	var game := _game([H.piece("bounty_hunter", Vector2i(0, 0))], [H.piece("bounty_hunter", Vector2i(3, 5))], FOUR_MOVES, FOUR_MOVES)
	assert_false(game.effect_plays(P).is_empty())
	assert_eq(game.effect_plays(O), [] as Array[Dictionary], "not the opponent's turn")
	game.end_turn()
	assert_eq(game.effect_plays(P), [] as Array[Dictionary], "not the player's turn")
	assert_false(game.effect_plays(O).is_empty())
	var events := _mark(game, PLAYER_KING)
	assert_eq(events[1]["side"], O, "play_effect acts for the side to move")
	assert_true(game.piece_at(PLAYER_KING).marked)


func test_mark_bonus_on_a_normal_capture() -> void:
	var game := _game([H.piece("bounty_hunter", Vector2i(0, 0)), H.piece("rook", Vector2i(2, 0))], [H.piece("pawn", Vector2i(2, 4))])
	_mark(game, Vector2i(2, 4))
	var events := H.play_type(game, "move", Vector2i(2, 0), Vector2i(2, 4))
	var points := GameConfig.piece_value("pawn") + _mark_bonus()
	assert_eq(H.events_of(events, "capture")[0]["points"], points)
	assert_eq(game.score(P), points)
	assert_eq(game.result(), {})


func test_mark_bonus_on_an_explosion_victim() -> void:
	var game := _game([H.piece("bounty_hunter", Vector2i(0, 0)), H.piece("rook", Vector2i(2, 0))],
		[H.piece("pawn", Vector2i(2, 4)), H.piece("pawn", Vector2i(3, 4))], FOUR_MOVES, H.FIVE_MOVES,
		{"player_artifacts": ["exploding"]})
	_mark(game, Vector2i(3, 4))
	var events := H.play_type(game, "move", Vector2i(2, 0), Vector2i(2, 4))
	var explosion_capture := H.events_of(events, "capture").filter(func(event: Dictionary) -> bool: return event["cause"] == "explosion")
	assert_eq(explosion_capture.size(), 1)
	assert_eq(explosion_capture[0]["points"], GameConfig.piece_value("pawn") + _mark_bonus())
	assert_eq(game.score(P), 2 * GameConfig.piece_value("pawn") + _mark_bonus())


func test_mark_bonus_on_a_burn_out_credit() -> void:
	var game := H.make([H.piece("king", PLAYER_KING), H.piece("rook", Vector2i(0, 0), "fire")],
		[H.piece("king", Vector2i(4, 5)), H.piece("bounty_hunter", Vector2i(3, 5))], H.FIVE_MOVES, FOUR_MOVES)
	game.play(0, Vector2i(0, 0), Vector2i(0, 2))
	var rook := game.piece_at(Vector2i(0, 2))
	var value := rook.value()
	game.end_turn()
	_mark(game, Vector2i(0, 2))
	assert_true(rook.marked)
	var burn_out: Array[Dictionary] = []
	for _i in 20:
		burn_out = H.events_of(game.end_turn(), "burn_out")
		if not burn_out.is_empty():
			break
	assert_eq(burn_out.size(), 1)
	assert_eq(burn_out[0]["points"], value + _mark_bonus())
	assert_eq(game.score(O), value + _mark_bonus())


func test_mark_bonus_stacks_with_trophy_case() -> void:
	var game := _game([H.piece("bounty_hunter", Vector2i(0, 0)), H.piece("rook", Vector2i(2, 0))], [H.piece("pawn", Vector2i(2, 4))],
		FOUR_MOVES, H.FIVE_MOVES, {"player_artifacts": ["capture_bonus"]})
	_mark(game, Vector2i(2, 4))
	H.play_type(game, "move", Vector2i(2, 0), Vector2i(2, 4))
	var trophy := int(GameConfig.data("artifacts")["artifacts"]["capture_bonus"]["amount"])
	assert_eq(game.score(P), GameConfig.piece_value("pawn") + _mark_bonus() + trophy)


func test_marked_cat_keeps_its_mark_after_respawn() -> void:
	var cat_start := Vector2i(3, 5)
	var cat_away := Vector2i(3, 3)
	var game := _game([H.piece("bounty_hunter", Vector2i(0, 0)), H.piece("rook", Vector2i(3, 0))], [H.piece("cat", cat_start)])
	_mark(game, cat_start)
	game.end_turn()
	H.play_type(game, "move", cat_start, cat_away)
	game.end_turn()
	var points := GameConfig.piece_value("cat") + _mark_bonus()
	var events := H.play_type(game, "move", Vector2i(3, 0), cat_away)
	assert_eq(H.events_of(events, "capture")[0]["points"], points)
	assert_eq(H.events_of(events, "respawn").size(), 1)
	assert_true(game.piece_at(cat_start).marked, "D124: the Mark stays")
	events = H.play_type(game, "move", cat_away, cat_start)
	assert_eq(H.events_of(events, "capture")[0]["points"], points, "pays the bonus again")
	assert_eq(game.score(P), 2 * points)


# --- Sap (D123) ------------------------------------------------------------------

func test_sap_reduces_the_enemy_next_turn_then_clears() -> void:
	var game := _game([H.piece("sapper", Vector2i(0, 0))])
	var sap_index := H.card_index(game, "sap")
	var card: CardData = game.hand(P)[sap_index]
	assert_eq(game.effect_plays(P), [{"card_index": sap_index, "target": NO_TARGET}] as Array[Dictionary])
	assert_eq(game.effect_targets(sap_index), [] as Array[Vector2i], "Sap has no square targets")
	assert_true(game.is_card_playable(sap_index))
	var events := _sap(game)
	assert_eq(events, [
		{"type": "card_played", "side": P, "card_index": sap_index, "card_uid": card.uid,
			"card_type": "sap", "cost": card.cost(), "energy": game.max_energy(P) - card.cost()},
		{"type": "sap", "side": P, "target_side": O, "amount": _sap_amount(), "penalty": _sap_amount()},
	] as Array[Dictionary])
	assert_eq(game.sap_penalty(O), _sap_amount())
	assert_eq(game.sap_penalty(P), 0)
	events = game.end_turn()
	assert_eq(game.energy(O), game.max_energy(O) - _sap_amount())
	assert_eq(H.side_events(events, "energy", O)[0]["sap_penalty"], _sap_amount())
	assert_eq(game.sap_penalty(O), 0, "cleared")
	game.end_turn()
	events = game.end_turn()
	assert_eq(game.energy(O), game.max_energy(O), "one turn only")
	assert_eq(H.side_events(events, "energy", O)[0]["sap_penalty"], 0)


func test_saps_stack() -> void:
	var game := _game([H.piece("sapper", Vector2i(0, 0), "standard", "extra_sap")], [], THREE_MOVES)
	_sap(game)
	var events := _sap(game)
	assert_eq(events[1]["penalty"], 2 * _sap_amount())
	assert_eq(game.sap_penalty(O), 2 * _sap_amount())
	game.end_turn()
	assert_eq(game.energy(O), game.max_energy(O) - 2 * _sap_amount())


func test_sap_energy_floor_is_zero() -> void:
	var game := _game([H.piece("sapper", Vector2i(0, 0), "standard", "extra_sap"), H.piece("sapper", Vector2i(1, 0), "standard", "extra_sap")],
		[], ["move"], H.FIVE_MOVES, {"player_artifacts": ["extra_energy"]})
	while H.card_index(game, "sap") != -1:
		assert_eq(_sap(game)[0]["type"], "card_played")
	assert_gt(game.sap_penalty(O), game.max_energy(O), "test needs a penalty above the enemy's energy")
	var events := game.end_turn()
	assert_eq(game.energy(O), 0)
	assert_eq(H.side_events(events, "energy", O)[0]["energy"], 0)


func test_sap_reduces_the_escape_budget() -> void:
	var setup_pieces: Array = [H.piece("king", Vector2i(0, 0)), H.piece("rook", Vector2i(1, 0)),
		H.piece("sapper", Vector2i(2, 0), "standard", "extra_sap"), H.piece("sapper", Vector2i(3, 0))]
	var options := {"player_artifacts": ["extra_energy"]}
	var control := H.make(setup_pieces, [H.piece("king", Vector2i(5, 5))], ["move", "move"], H.FIVE_MOVES, options)
	var check := H.events_of(H.play_type(control, "move", Vector2i(1, 0), Vector2i(1, 5)), "check")[0]
	assert_true(check["can_escape"], "without Sap the king escapes")
	var game := H.make(setup_pieces, [H.piece("king", Vector2i(5, 5))], ["move", "move"], H.FIVE_MOVES, options)
	for _i in 3:
		_sap(game)
	assert_eq(game.sap_penalty(O), 3 * _sap_amount())
	check = H.events_of(H.play_type(game, "move", Vector2i(1, 0), Vector2i(1, 5)), "check")[0]
	assert_eq(check["budget"], game.max_energy(O) - 3 * _sap_amount())
	assert_false(check["can_escape"], "budget used up by Sap")
	assert_eq(game.pending_escape_side(), -1)


# --- Redraw (D116) ---------------------------------------------------------------

func test_effect_plays_block_redraw() -> void:
	var game := _game([H.piece("sapper", Vector2i(0, 0))], [], ["knight", "knight", "knight", "knight"])
	assert_eq(game.legal_plays(P), [] as Array[Dictionary], "no knight on the board")
	assert_false(game.can_redraw(), "Sap is playable")
	_sap(game)
	assert_true(game.can_redraw())


func test_mark_without_targets_allows_redraw() -> void:
	var game := _game([H.piece("bounty_hunter", Vector2i(0, 0), "standard", "extra_mark")], [H.piece("rock", Vector2i(3, 5))],
		["knight", "knight", "knight"])
	assert_false(game.can_redraw())
	_mark(game, ENEMY_KING)
	var mark_index := H.card_index(game, "mark")
	assert_ne(mark_index, -1)
	assert_false(game.is_card_playable(mark_index), "no target left")
	assert_eq(game.effect_plays(P), [] as Array[Dictionary])
	assert_true(game.can_redraw())
	assert_eq(game.redraw()[0]["type"], "redraw")


# --- Seer preview (D108) ---------------------------------------------------------

func _first_draw_uid(events: Array[Dictionary], side: int) -> int:
	return H.side_events(events, "draw", side)[0]["card_uid"]


func test_seer_preview_shows_the_top_card() -> void:
	var deck: Array = ["move", "move", "move", "move", "move", "pawn", "knight"]
	var game := _game([H.piece("seer", Vector2i(0, 0))], [], deck)
	var preview := game.next_draw(P)
	assert_not_null(preview)
	assert_null(game.next_draw(O), "the opponent has no Seer")
	game.end_turn()
	var events := game.end_turn()
	assert_eq(_first_draw_uid(events, P), preview.uid)


func test_no_seer_no_preview() -> void:
	var game := _game([H.piece("rook", Vector2i(0, 0))], [], ["move", "move", "move", "move", "move", "pawn"])
	assert_eq(game.draw_pile_size(P), 1)
	assert_null(game.next_draw(P))


func test_seer_preview_disappears_when_the_seer_is_captured() -> void:
	var game := _game([H.piece("seer", Vector2i(2, 1))], [H.piece("rook", Vector2i(2, 5))], ["move", "move", "move", "move", "move", "pawn"])
	assert_not_null(game.next_draw(P))
	game.end_turn()
	H.play_type(game, "move", Vector2i(2, 5), Vector2i(2, 1))
	assert_eq(game.piece_at(Vector2i(2, 1)).side, O, "the Seer was captured")
	assert_null(game.next_draw(P))


func test_seer_preview_null_with_an_empty_draw_pile() -> void:
	var game := _game([H.piece("seer", Vector2i(0, 0))], [], H.FIVE_MOVES)
	assert_eq(game.draw_pile_size(P), 0)
	assert_null(game.next_draw(P))


func test_seer_preview_shows_the_new_top_after_a_reshuffle() -> void:
	var game := _game([H.piece("seer", Vector2i(0, 0))], [], ["move", "move", "move", "move", "move", "pawn"])
	var preview := game.next_draw(P)
	game.end_turn()
	var events := game.end_turn()
	assert_eq(_first_draw_uid(events, P), preview.uid)
	assert_eq(H.side_events(events, "shuffle", P).size(), 1, "the draw reshuffled")
	preview = game.next_draw(P)
	assert_not_null(preview, "the reshuffled pile has a new top")
	game.end_turn()
	events = game.end_turn()
	assert_eq(_first_draw_uid(events, P), preview.uid)


# --- Clone -----------------------------------------------------------------------

func test_clone_keeps_sap_penalty_and_marks() -> void:
	var game := _game([H.piece("bounty_hunter", Vector2i(0, 0)), H.piece("sapper", Vector2i(1, 0))], [H.piece("pawn", Vector2i(1, 4))], THREE_MOVES)
	_sap(game)
	_mark(game, Vector2i(1, 4))
	var copy := game.clone()
	assert_eq(copy.sap_penalty(O), _sap_amount())
	assert_true(copy.piece_at(Vector2i(1, 4)).marked)
	copy.end_turn()
	assert_eq(copy.energy(O), copy.max_energy(O) - _sap_amount())
	assert_eq(game.sap_penalty(O), _sap_amount(), "original untouched")
	assert_eq(game.current_side(), P)
