extends GutTest
## Artifacts: Espresso, Trophy Case (D27), Sinkholes (D28), Powder Keg (D29).

const H := preload("res://tests/unit/match/match_helper.gd")
const P := ChessMatch.PLAYER
const O := ChessMatch.OPPONENT


func _artifact_config(artifact_id: String) -> Dictionary:
	return GameConfig.data("artifacts")["artifacts"][artifact_id]


func _standard_rosters() -> Array:
	var player := [H.piece("king", Vector2i(2, 0))]
	var opponent := [H.piece("king", Vector2i(2, 5))]
	for x in 6:
		player.append(H.piece("pawn", Vector2i(x, 1)))
		opponent.append(H.piece("pawn", Vector2i(x, 4)))
	return [player, opponent]


func test_extra_energy_gives_one_more_energy_every_turn() -> void:
	var game := H.make([H.piece("king", Vector2i(0, 0))], [H.piece("king", Vector2i(5, 5))], H.FIVE_MOVES, H.FIVE_MOVES,
		{"player_artifacts": ["extra_energy"]})
	var expected := int(GameConfig.value("match", "energy_per_turn")) + int(_artifact_config("extra_energy")["amount"])
	assert_eq(game.max_energy(P), expected)
	assert_eq(game.energy(P), expected)
	game.end_turn()
	assert_eq(game.energy(O), 3, "only the owner")
	game.end_turn()
	assert_eq(game.energy(P), expected)


func test_capture_bonus_for_owner_captures_and_owner_losses() -> void:
	var game := H.make([H.piece("king", Vector2i(5, 0)), H.piece("rook", Vector2i(0, 0)), H.piece("pawn", Vector2i(3, 1))],
		[H.piece("king", Vector2i(5, 5)), H.piece("pawn", Vector2i(0, 4)), H.piece("bishop", Vector2i(1, 3))], H.FIVE_MOVES, H.FIVE_MOVES,
		{"player_artifacts": ["capture_bonus"]})
	game.play(0, Vector2i(0, 0), Vector2i(0, 4))
	assert_eq(game.score(P), 2, "pawn 1 + trophy 1")
	game.end_turn()
	game.play(0, Vector2i(1, 3), Vector2i(3, 1))
	assert_eq(game.score(O), 2, "owner's pawn 1 + trophy 1")


func test_no_legal_play_lands_on_a_hole() -> void:
	var holes: Array[Vector2i] = [Vector2i(0, 2), Vector2i(2, 2), Vector2i(4, 3)]
	var rosters := _standard_rosters()
	rosters[0].append(H.piece("knight", Vector2i(1, 0)))
	var game := H.make(rosters[0], rosters[1], H.FIVE_MOVES, H.FIVE_MOVES, {"holes": holes})
	for play in game.legal_plays(P):
		assert_false(holes.has(play["to"]))


func _exploding_game(player_extra: Array, opponent_extra: Array, player_king := Vector2i(5, 0), opponent_king := Vector2i(5, 5)) -> ChessMatch:
	return H.make([H.piece("king", player_king), H.piece("rook", Vector2i(2, 0))] + player_extra,
		[H.piece("king", opponent_king)] + opponent_extra, H.FIVE_MOVES, H.FIVE_MOVES, {"player_artifacts": ["exploding"]})


func test_explosion_captures_adjacent_pieces_of_both_sides() -> void:
	var game := _exploding_game([H.piece("knight", Vector2i(1, 3))],
		[H.piece("pawn", Vector2i(2, 3)), H.piece("bishop", Vector2i(3, 4)), H.piece("pawn", Vector2i(1, 2))])
	var events := game.play(0, Vector2i(2, 0), Vector2i(2, 3))
	var explosion := H.events_of(events, "explosion")
	assert_eq(explosion.size(), 1)
	assert_eq(explosion[0]["square"], Vector2i(2, 3))
	assert_eq(explosion[0]["squares"].size(), 8)
	assert_eq(game.piece_at(Vector2i(2, 3)).type, "rook", "attacker survives on the centre")
	for square in [Vector2i(1, 3), Vector2i(3, 4), Vector2i(1, 2)]:
		assert_null(game.piece_at(square), str(square))
	assert_eq(game.score(P), 1 + 3 + 1)
	assert_eq(game.score(O), 3, "own exploded knight scores for the opponent")
	var causes := H.events_of(events, "capture").map(func(event: Dictionary) -> String: return event["cause"])
	assert_eq(causes, ["capture", "explosion", "explosion", "explosion"])
