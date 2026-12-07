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


func test_deployed_hunter_and_sapper_add_their_cards() -> void:
	var game := _game([H.piece("bounty_hunter", Vector2i(0, 0)), H.piece("sapper", Vector2i(1, 0))], [], THREE_MOVES)
	assert_eq(game.deck_size(P), 5)
	var types := H.hand_types(game, P)
	assert_eq(_count(types, "mark"), 1)
	assert_eq(_count(types, "sap"), 1)
	assert_eq(_count(types, "move"), 3)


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


func test_mark_bonus_on_a_normal_capture() -> void:
	var game := _game([H.piece("bounty_hunter", Vector2i(0, 0)), H.piece("rook", Vector2i(2, 0))], [H.piece("pawn", Vector2i(2, 4))])
	_mark(game, Vector2i(2, 4))
	var events := H.play_type(game, "move", Vector2i(2, 0), Vector2i(2, 4))
	var points := GameConfig.piece_value("pawn") + _mark_bonus()
	assert_eq(H.events_of(events, "capture")[0]["points"], points)
	assert_eq(game.score(P), points)
	assert_eq(game.result(), {})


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
