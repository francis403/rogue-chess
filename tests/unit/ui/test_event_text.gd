extends GutTest
## EventText: square names, match-end reasons and one log line per event type.

const H := preload("res://tests/unit/match/match_helper.gd")
const NAMES := ["You", "Rex"]


func test_match_over_and_unknown_events() -> void:
	assert_eq(EventText.describe({"type": "match_over", "winner": 0}, NAMES), "Match over — you win")
	assert_eq(EventText.describe({"type": "match_over", "winner": 1}, NAMES), "Match over — Rex wins")
	assert_eq(EventText.describe({"type": "something_new"}, NAMES), "", "unknown events are not logged")


func test_every_new_engine_event_has_text() -> void:
	# A real match: a Rock on each side (start bonuses), then Sap and Mark.
	var game := H.make([H.piece("king", Vector2i(0, 0)), H.piece("rock", Vector2i(1, 0)), H.piece("jester", Vector2i(2, 0))],
		[H.piece("king", Vector2i(5, 5)), H.piece("rock", Vector2i(4, 5))], ["mark", "sap", "move", "move", "move"])
	var events: Array[Dictionary] = game.initial_events()
	events.append_array(game.play_effect(H.card_index(game, "sap")))
	events.append_array(game.play_effect(H.card_index(game, "mark"), Vector2i(5, 5)))
	for type in ["start_bonus", "sap", "mark"]:
		var found := H.events_of(events, type)
		assert_false(found.is_empty(), "%s happened" % type)
		for event in found:
			assert_ne(EventText.describe(event, NAMES), "", "%s has a log line" % type)
