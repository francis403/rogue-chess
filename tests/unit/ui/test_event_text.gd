extends GutTest
## EventText: square names, match-end reasons and one log line per event type.

const H := preload("res://tests/unit/match/match_helper.gd")
const NAMES := ["You", "Rex"]


func test_square_names_cover_the_board_corners() -> void:
	assert_eq(EventText.square_name(Vector2i(0, 0)), "a1")
	assert_eq(EventText.square_name(Vector2i(5, 5)), "f6")
	assert_eq(EventText.square_name(Vector2i(2, 3)), "c4")


func test_reason_text_for_both_sides() -> void:
	for reason in ["king", "score", "no_moves", "turn_limit"]:
		var won := EventText.reason_text(reason, true)
		var lost := EventText.reason_text(reason, false)
		assert_ne(won, reason, "%s has a sentence" % reason)
		assert_ne(won, lost, "%s reads differently for a win and a loss" % reason)
	assert_eq(EventText.reason_text("mystery", true), "mystery", "unknown reasons pass through")


func test_turn_start_and_card_played() -> void:
	assert_eq(EventText.describe({"type": "turn_start", "side": 0, "round": 3}, NAMES), "— Round 3 · Your turn —")
	assert_eq(EventText.describe({"type": "turn_start", "side": 1, "round": 3}, NAMES), "— Round 3 · Rex's turn —")
	assert_eq(EventText.describe({"type": "card_played", "side": 1, "card_type": "rook", "cost": 2}, NAMES), "Rex played Rook (2)")


func test_capture_explosion_and_shield() -> void:
	var capture := {"type": "capture", "side": 0, "piece_type": "bishop", "square": Vector2i(2, 4), "points": 3, "cause": "move"}
	assert_eq(EventText.describe(capture, NAMES), "Bishop captured on c5 (+3)")
	capture["cause"] = "explosion"
	assert_eq(EventText.describe(capture, NAMES), "Bishop exploded on c5 (+3)")
	var king := {"type": "capture", "side": 1, "piece_type": "king", "square": Vector2i(2, 5), "points": 0, "cause": "move"}
	assert_eq(EventText.describe(king, NAMES), "King captured on c6", "no \"(+0)\" on a king capture")
	assert_eq(EventText.describe({"type": "shield_block", "square": Vector2i(1, 1), "cause": "move"}, NAMES), "Shield on b2 blocked the capture")
	assert_eq(EventText.describe({"type": "shield_block", "square": Vector2i(1, 1), "cause": "explosion"}, NAMES), "Shield on b2 blocked the blast")
	assert_eq(EventText.describe({"type": "explosion", "square": Vector2i(5, 4)}, NAMES), "Powder Keg explodes at f5")


func test_fire_promotion_redraw_and_shuffle() -> void:
	assert_eq(EventText.describe({"type": "ignite", "square": Vector2i(0, 2), "turns_left": 2}, NAMES), "Piece on a3 ignites (2 turns)")
	var burn := {"type": "burn_out", "piece_type": "pawn", "square": Vector2i(3, 3), "points": 1, "by_side": 0}
	assert_eq(EventText.describe(burn, NAMES), "Pawn on d4 burned out (+1 to You)")
	assert_eq(EventText.describe({"type": "promotion", "square": Vector2i(4, 5)}, NAMES), "Pawn promoted to Queen on e6")
	assert_eq(EventText.describe({"type": "redraw", "side": 0}, NAMES), "You redrew the hand")
	assert_eq(EventText.describe({"type": "shuffle", "side": 1, "count": 7}, NAMES), "Rex shuffled 7 cards into the draw pile")


func test_check_without_escape_and_own_king() -> void:
	var check := {"type": "check", "side": 0, "king_square": Vector2i(2, 0), "can_escape": false}
	assert_eq(EventText.describe(check, NAMES), "Check! Your king on c1 is attacked (no escape)")


func test_energy_lines_only_with_an_escape_penalty() -> void:
	assert_eq(EventText.describe({"type": "energy", "side": 1, "energy": 3}, NAMES), "")
	var penalised := {"type": "energy", "side": 1, "energy": 2, "escape_penalty": 1}
	assert_eq(EventText.describe(penalised, NAMES), "Rex starts with 2 energy (−1 from escapes)")


func test_match_over_and_unknown_events() -> void:
	assert_eq(EventText.describe({"type": "match_over", "winner": 0}, NAMES), "Match over — you win")
	assert_eq(EventText.describe({"type": "match_over", "winner": 1}, NAMES), "Match over — Rex wins")
	assert_eq(EventText.describe({"type": "something_new"}, NAMES), "", "unknown events are not logged")


func test_artifact_points_in_a_capture_are_named() -> void:
	# Both sides hold Trophy Case, so every capture gets +2 (D27); Deep Vision's
	# penalty when the opponent takes a player piece.
	var mine := {"type": "capture", "side": 1, "piece_type": "pawn", "square": Vector2i(2, 4), "by_side": 0, "points": 3, "cause": "capture"}
	var artifacts := [["capture_bonus", "foresight"], ["capture_bonus"]]
	assert_eq(EventText.bonuses(mine, artifacts), [{"id": "capture_bonus", "points": 2}] as Array[Dictionary])
	assert_eq(EventText.trophy_owners(mine, artifacts), [0, 1] as Array[int])
	assert_eq(EventText.describe(mine, NAMES, artifacts), "Pawn captured on c5 (+3, incl. +2 Trophy Case)")
	var theirs := {"type": "capture", "side": 0, "piece_type": "pawn", "square": Vector2i(2, 1), "by_side": 1, "points": 4, "cause": "capture"}
	assert_eq(EventText.describe(theirs, NAMES, artifacts), "Pawn captured on c2 (+4, incl. +2 Trophy Case, +1 Deep Vision)")
	# Only the victim's owner holds it: still +1 for the capturer (D27).
	var against_owner := {"type": "capture", "side": 1, "piece_type": "pawn", "square": Vector2i(2, 4), "by_side": 0, "points": 2, "cause": "capture"}
	assert_eq(EventText.trophy_owners(against_owner, [[], ["capture_bonus"]]), [1] as Array[int])
	assert_eq(EventText.describe(against_owner, NAMES, [[], ["capture_bonus"]]), "Pawn captured on c5 (+2, incl. +1 Trophy Case)")
	var burn := {"type": "burn_out", "side": 0, "piece_type": "pawn", "square": Vector2i(3, 3), "points": 2, "by_side": 1}
	assert_eq(EventText.describe(burn, NAMES, [["foresight"], []]), "Pawn on d4 burned out (+2 to Rex, incl. +1 Deep Vision)")
	var plain := {"type": "capture", "side": 1, "piece_type": "pawn", "square": Vector2i(2, 4), "by_side": 0, "points": 1, "cause": "capture"}
	assert_eq(EventText.describe(plain, NAMES, [["foresight"], []]), "Pawn captured on c5 (+1)", "Deep Vision costs only on the player's pieces")
	assert_eq(EventText.bonuses({"type": "move"}, artifacts), [] as Array[Dictionary])


# --- EventText.bonuses against the engine's scoring (ChessMatch._credit_capture) ---
# The float and log split a capture's points into the piece's value and its
# artifact points. If the engine's rule changes, these fail instead of the UI
# silently showing a wrong split.

func test_bonuses_match_the_engine_for_captures() -> void:
	var game := H.make([H.piece("king", Vector2i(5, 0)), H.piece("rook", Vector2i(0, 0)), H.piece("pawn", Vector2i(3, 1))],
		[H.piece("king", Vector2i(5, 5)), H.piece("pawn", Vector2i(0, 4)), H.piece("bishop", Vector2i(1, 3))], H.FIVE_MOVES, H.FIVE_MOVES,
		{"player_artifacts": ["capture_bonus", "foresight"], "opponent_artifacts": ["capture_bonus"]})
	assert_eq(_check_credits(game, func() -> Array[Dictionary]: return game.play(0, Vector2i(0, 0), Vector2i(0, 4))), 1, "the player's rook takes a pawn")
	game.end_turn()
	assert_eq(_check_credits(game, func() -> Array[Dictionary]: return game.play(0, Vector2i(1, 3), Vector2i(3, 1))), 1, "the opponent's bishop takes a player pawn")


func test_bonuses_match_the_engine_for_explosions() -> void:
	var game := H.make([H.piece("king", Vector2i(5, 0)), H.piece("rook", Vector2i(2, 0)), H.piece("knight", Vector2i(1, 3))],
		[H.piece("king", Vector2i(5, 5)), H.piece("pawn", Vector2i(2, 3)), H.piece("bishop", Vector2i(3, 4)), H.piece("pawn", Vector2i(1, 2))],
		H.FIVE_MOVES, H.FIVE_MOVES,
		{"player_artifacts": ["capture_bonus", "exploding", "foresight"], "opponent_artifacts": ["capture_bonus"]})
	assert_eq(_check_credits(game, func() -> Array[Dictionary]: return game.play(0, Vector2i(2, 0), Vector2i(2, 3))), 4,
		"the capture and three blast victims, one of them the player's own knight")


func test_bonuses_match_the_engine_for_a_burn_out() -> void:
	var game := H.make([H.piece("king", Vector2i(5, 0), "fire"), H.piece("rook", Vector2i(0, 0), "fire")],
		[H.piece("king", Vector2i(5, 5))], H.FIVE_MOVES, H.FIVE_MOVES,
		{"player_artifacts": ["foresight"], "opponent_artifacts": ["capture_bonus"]})
	game.play(0, Vector2i(0, 0), Vector2i(0, 2))
	var checked := 0
	for _i in 10:
		checked += _check_credits(game, func() -> Array[Dictionary]: return game.end_turn())
	assert_eq(checked, 1, "the fire rook burns out")


## Runs `action` and checks each credited capture in its events: the victim's
## value + EventText.bonuses equals the event's points, and the points add up to
## each side's score change. Returns how many captures it checked.
func _check_credits(game: ChessMatch, action: Callable) -> int:
	var values := {}
	for side in [ChessMatch.PLAYER, ChessMatch.OPPONENT]:
		for piece: MatchPiece in game.pieces(side):
			values[piece.uid] = piece.value()
	var before := [game.score(ChessMatch.PLAYER), game.score(ChessMatch.OPPONENT)]
	var artifacts := [game.artifacts(ChessMatch.PLAYER), game.artifacts(ChessMatch.OPPONENT)]
	var events: Array[Dictionary] = action.call()
	var credited := [0, 0]
	var checked := 0
	for event in events:
		if not event["type"] in ["capture", "burn_out"]:
			continue
		var bonus := 0
		for part in EventText.bonuses(event, artifacts):
			bonus += int(part["points"])
		assert_eq(int(values[event["uid"]]) + bonus, int(event["points"]), "value + bonuses for %s (%s)" % [event["piece_type"], event["cause"]])
		credited[int(event["by_side"])] += int(event["points"])
		checked += 1
	assert_eq([game.score(ChessMatch.PLAYER) - before[0], game.score(ChessMatch.OPPONENT) - before[1]], credited, "points add up to the score change")
	return checked


# --- Medieval events (D102–D123) -----------------------------------------------------

func test_start_bonus_names_the_rock_owner() -> void:
	var per_rock := EventText.rock_bonus()
	assert_eq(EventText.describe({"type": "start_bonus", "side": 0, "points": per_rock, "total": per_rock, "source": "rock"}, NAMES),
		"You start with +%d (Rex's Rock)" % per_rock)
	assert_eq(EventText.describe({"type": "start_bonus", "side": 1, "points": per_rock * 2, "total": per_rock * 2, "source": "rock"}, NAMES),
		"Rex starts with +%d (your Rocks)" % (per_rock * 2))


func test_jester_flip_respawn_mark_and_sap() -> void:
	assert_eq(EventText.describe({"type": "jester_flip", "side": 1, "uid": 3, "square": Vector2i(1, 5), "form": "bishop"}, NAMES),
		"Jester on b6 turns into a bishop")
	assert_eq(EventText.describe({"type": "respawn", "side": 0, "uid": 4, "from": Vector2i(3, 3), "square": Vector2i(3, 0), "lives_left": 1}, NAMES),
		"Cat lands back on d1 (1 life left)")
	assert_eq(EventText.describe({"type": "mark", "side": 0, "uid": 9, "square": Vector2i(4, 5), "bonus": 2}, NAMES),
		"You marked the piece on e6 (+2 when captured)")
	assert_eq(EventText.describe({"type": "sap", "side": 1, "target_side": 0, "amount": 1, "penalty": 2}, NAMES),
		"Rex sapped you: −2 energy next turn")
	assert_eq(EventText.describe({"type": "sap", "side": 0, "target_side": 1, "amount": 1, "penalty": 1}, NAMES),
		"You sapped Rex: −1 energy next turn")


func test_energy_line_names_escape_and_sap_cuts() -> void:
	assert_eq(EventText.describe({"type": "energy", "side": 1, "energy": 2, "escape_penalty": 0, "sap_penalty": 1}, NAMES),
		"Rex starts with 2 energy (−1 from Sap)")
	assert_eq(EventText.describe({"type": "energy", "side": 0, "energy": 1, "escape_penalty": 1, "sap_penalty": 1}, NAMES),
		"You start with 1 energy (−1 from escapes, −1 from Sap)")
	assert_eq(EventText.describe({"type": "energy", "side": 0, "energy": 3, "escape_penalty": 0, "sap_penalty": 0}, NAMES), "")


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
