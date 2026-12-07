extends GutTest
## Opponent card visibility: hidden cards, Scout, foresight (D63-D70,
## docs/specs/opponent-card-visibility.md R1-R6).

const H := preload("res://tests/unit/match/match_helper.gd")
const P := ChessMatch.PLAYER
const O := ChessMatch.OPPONENT
const PLAYER_KING := Vector2i(0, 0)
const OPPONENT_KING := Vector2i(5, 5)
## Ten distinct-enough cards: each opponent hand is drawn from fresh cards for two turns.
const OPPONENT_DECK: Array = ["pawn", "knight", "bishop", "rook", "queen", "move", "pawn", "knight", "bishop", "move"]
const SCOUT_AND_MOVES: Array = ["scout", "move", "move", "move", "move"]


func _hand_size() -> int:
	return int(GameConfig.value("match", "hand_size"))


func _default_hidden() -> int:
	return int(GameConfig.value("match", "opponent_hidden_cards"))


func _foresight_config() -> Dictionary:
	return GameConfig.data("artifacts")["artifacts"]["foresight"]


func _game(hidden_cards: int, player_deck: Array = SCOUT_AND_MOVES, options: Dictionary = {},
		opponent_deck: Array = OPPONENT_DECK) -> ChessMatch:
	var setup := H.setup([H.piece("king", PLAYER_KING)], [H.piece("king", OPPONENT_KING)], player_deck, opponent_deck, options)
	setup["opponent"]["hidden_cards"] = hidden_cards
	return ChessMatch.new(setup)


func _uids(cards: Array[CardData]) -> Array:
	return cards.map(func(card: CardData) -> int: return card.uid)


func _hidden_uids(game: ChessMatch) -> Array:
	var visible := _uids(game.visible_opponent_hand())
	return _uids(game.hand(O)).filter(func(uid: int) -> bool: return not visible.has(uid))


## uids of the last `count` cards the opponent drew in `events`.
func _last_drawn(events: Array[Dictionary], count: int) -> Array:
	var draws := H.side_events(events, "draw", O)
	return draws.slice(draws.size() - count).map(func(event: Dictionary) -> int: return event["card_uid"])


## The visible cards are the first ones in hand order; the hidden ones are the last drawn.
func _assert_hidden(game: ChessMatch, draw_events: Array[Dictionary], expected: int, label: String = "") -> void:
	var hand := game.hand(O)
	assert_eq(game.hidden_card_count(), expected, label)
	assert_eq(_uids(game.visible_opponent_hand()), _uids(hand.slice(0, hand.size() - expected)), label)
	assert_eq(_hidden_uids(game), _last_drawn(draw_events, expected), label)


func test_default_hides_the_last_card_drawn() -> void:
	var game := H.make([H.piece("king", PLAYER_KING)], [H.piece("king", OPPONENT_KING)], H.FIVE_MOVES, OPPONENT_DECK)
	assert_eq(_default_hidden(), 1)
	assert_eq(game.current_side(), P)
	assert_eq(game.hand(O).size(), _hand_size())
	_assert_hidden(game, game.initial_events(), _default_hidden(), "no hidden_cards key: match.json default")
	assert_eq(game.visible_opponent_hand().size() + game.hidden_card_count(), game.hand(O).size())


func test_opponent_draw_events_never_name_the_card() -> void:
	var game := _game(0)
	var events := game.initial_events()
	assert_eq(H.side_events(events, "draw", O).size(), _hand_size())
	for event in H.side_events(events, "draw", O):
		assert_eq(event.keys(), ["type", "side", "card_uid"], "even with nothing hidden")
	assert_eq(H.side_events(events, "draw", P).map(func(event: Dictionary) -> String: return event["card_type"]),
		H.hand_types(game, P), "the player's draw events still name the card")
	game.end_turn()
	events = game.end_turn()
	assert_eq(H.side_events(events, "draw", O).size(), _hand_size())
	for event in H.side_events(events, "draw", O):
		assert_false(event.has("card_type"))


func test_scout_reveals_two_hidden_cards_in_hand_order() -> void:
	var game := _game(3)
	var scout_index := H.card_index(game, "scout")
	var scout: CardData = game.hand(P)[scout_index]
	var opponent_hand := _uids(game.hand(O))
	var cost := int(GameConfig.data("cards")["scout"]["cost"])
	var events := game.reveal(scout_index)
	assert_eq(events, [
		{"type": "card_played", "side": P, "card_index": scout_index, "card_uid": scout.uid, "card_type": "scout",
			"cost": cost, "energy": game.max_energy(P) - cost},
		{"type": "reveal", "side": P, "count": 2, "hidden": 1},
	] as Array[Dictionary])
	assert_eq(game.energy(P), game.max_energy(P) - cost)
	assert_eq(_uids(game.visible_opponent_hand()), opponent_hand.slice(0, 4))
	assert_eq(_uids(game.hand(O)), opponent_hand, "the opponent's hand is unchanged")
	assert_eq(H.card_index(game, "scout"), -1)
	assert_eq(game.discard_size(P), 1)


func test_foresight_shows_one_more_card_per_hand() -> void:
	var amount := int(_foresight_config()["amount"])
	assert_eq(amount, 1)
	for hidden in [1, 3]:
		var game := _game(hidden, SCOUT_AND_MOVES, {"player_artifacts": ["foresight"]})
		_assert_hidden(game, game.initial_events(), hidden - amount, "hidden_cards %d" % hidden)
		game.end_turn()
		var events := game.end_turn()
		_assert_hidden(game, events, hidden - amount, "next hand, hidden_cards %d" % hidden)


## [artifacts option, penalty the opponent gets per player piece].
func _penalty_cases() -> Array:
	var penalty := int(_foresight_config()["penalty"])
	assert_eq(penalty, 1)
	return [[{}, 0], [{"player_artifacts": ["foresight"]}, penalty], [{"opponent_artifacts": ["foresight"]}, 0]]


func test_foresight_penalty_on_a_capture() -> void:
	for case in _penalty_cases():
		var game := H.make([H.piece("king", Vector2i(5, 0)), H.piece("rook", Vector2i(0, 0)), H.piece("pawn", Vector2i(3, 1))],
			[H.piece("king", OPPONENT_KING), H.piece("pawn", Vector2i(0, 4)), H.piece("bishop", Vector2i(1, 3))], H.FIVE_MOVES, H.FIVE_MOVES, case[0])
		game.play(0, Vector2i(0, 0), Vector2i(0, 4))
		assert_eq(game.score(P), 1, "the player's captures are unchanged: %s" % case[0])
		game.end_turn()
		var events := game.play(0, Vector2i(1, 3), Vector2i(3, 1))
		assert_eq(H.events_of(events, "capture")[0]["points"], 1 + case[1], str(case[0]))
		assert_eq(game.score(O), 1 + case[1], str(case[0]))
