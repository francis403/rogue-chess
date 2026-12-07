extends GutTest
## MatchAI: legal-action contract, tactics, depth-2 safety, determinism, strength and speed.

const H := preload("res://tests/unit/match/match_helper.gd")
const SimDriver := preload("res://tools/sim/sim_driver.gd")
const P := ChessMatch.PLAYER
const O := ChessMatch.OPPONENT
const FUZZ_MATCHES := 40
const MAX_ACTIONS_PER_MATCH := 5000
const ARTIFACT_COMBOS: Array = [[], ["extra_energy"], ["capture_bonus"], ["holes"], ["exploding"], ["exploding", "capture_bonus"]]
const PIECE_UPGRADES: Array = ["", "range", "deploy", "shield"]
const CARD_TYPES: Array = ["pawn", "knight", "bishop", "rook", "queen", "move"]
const CARD_UPGRADES: Array = ["", "cheaper", "hold", "book"]
const AI_CONFIGS: Array = [[1, 0.0], [1, 0.3], [2, 0.0], [2, 0.15], [2, 1.0]]


func _rng(seed_value: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng


## A random full position: either set, upgrades, shields, artifacts, random decks.
func _random_setup(seed_value: int) -> Dictionary:
	var rng := _rng(seed_value)
	var piece_set := "fire" if rng.randf() < 0.4 else "standard"
	var back_rank := ["rook", "knight", "bishop", "king", "queen", "bishop"]
	var player_roster := []
	var opponent_roster := [H.piece("king", Vector2i(2, 5)), H.piece("queen", Vector2i(3, 5)), H.piece("knight", Vector2i(1, 5))]
	for x in 6:
		player_roster.append(H.piece(back_rank[x], Vector2i(x, 0), piece_set, PIECE_UPGRADES[rng.randi_range(0, PIECE_UPGRADES.size() - 1)]))
		if rng.randf() < 0.7:
			player_roster.append(H.piece("pawn", Vector2i(x, 1), piece_set, PIECE_UPGRADES[rng.randi_range(0, PIECE_UPGRADES.size() - 1)]))
		if rng.randf() < 0.7:
			opponent_roster.append(H.piece("pawn", Vector2i(x, 4)))
	var player_deck := []
	for _i in rng.randi_range(4, 12):
		player_deck.append(CARD_TYPES[rng.randi_range(0, CARD_TYPES.size() - 1)] + ":" + CARD_UPGRADES[rng.randi_range(0, CARD_UPGRADES.size() - 1)])
	return H.setup(player_roster, opponent_roster, player_deck, ["pawn", "knight", "queen", "move", "move"], {
		"seed": seed_value,
		"player_artifacts": ARTIFACT_COMBOS[rng.randi_range(0, ARTIFACT_COMBOS.size() - 1)],
		"opponent_artifacts": ARTIFACT_COMBOS[rng.randi_range(0, ARTIFACT_COMBOS.size() - 1)],
	})


## The side that must act now: the checked side while an escape is pending (D57).
func _acting_side(game: ChessMatch) -> int:
	return game.pending_escape_side() if game.pending_escape_side() != -1 else game.current_side()


func _ai_pair(seed_value: int, player_config: Array, opponent_config: Array) -> Array[MatchAI]:
	var rng := _rng(seed_value)
	return [MatchAI.new(P, player_config[0], player_config[1], rng), MatchAI.new(O, opponent_config[0], opponent_config[1], rng)]


## Plays to the end; returns the action list. Fails the test on any contract break.
## Escape answers (escape / decline_escape) are part of the list.
func _play_out(game: ChessMatch, ais: Array[MatchAI], context: String) -> Array[Dictionary]:
	var actions: Array[Dictionary] = []
	while not game.is_over() and actions.size() < MAX_ACTIONS_PER_MATCH:
		var action := ais[_acting_side(game)].choose_action(game)
		var contract_error := SimDriver.action_error(game, action)
		if contract_error != "":
			fail_test("%s: %s" % [context, contract_error])
			return actions
		var events := MatchAI.apply_action(game, action)
		if events[0]["type"] == "error":
			fail_test("%s: engine rejected %s" % [context, action])
			return actions
		actions.append(action)
	return actions


func test_actions_are_always_legal_over_random_positions() -> void:
	var decisions := 0
	var escape_answers := 0
	for seed_value in range(1, FUZZ_MATCHES + 1):
		var game := ChessMatch.new(_random_setup(seed_value))
		var configs: Array = [AI_CONFIGS[seed_value % AI_CONFIGS.size()], AI_CONFIGS[(seed_value / AI_CONFIGS.size()) % AI_CONFIGS.size()]]
		var actions := _play_out(game, _ai_pair(seed_value, configs[0], configs[1]), "seed %d" % seed_value)
		decisions += actions.size()
		escape_answers += actions.filter(func(action: Dictionary) -> bool: return action["kind"] in ["escape", "decline_escape"]).size()
		assert_true(game.is_over(), "seed %d terminates" % seed_value)
	assert_gt(decisions, 300)
	assert_gt(escape_answers, 0, "the fuzz exercises check escapes")
	gut.p("legal fuzz: %d decisions, %d escape answers" % [decisions, escape_answers])


func test_choose_action_never_mutates_the_match() -> void:
	for seed_value in [5, 6]:
		var game := ChessMatch.new(_random_setup(seed_value))
		var ais := _ai_pair(seed_value, [2, 0.0], [2, 0.0])
		while not game.is_over():
			var before := H.snapshot(game)
			var action := ais[_acting_side(game)].choose_action(game)
			assert_eq(H.snapshot(game), before, "seed %d" % seed_value)
			MatchAI.apply_action(game, action)


func test_takes_a_free_king_capture() -> void:
	for depth in [1, 2]:
		var game := H.make([H.piece("king", Vector2i(5, 0)), H.piece("rook", Vector2i(0, 0)), H.piece("queen", Vector2i(3, 0))],
			[H.piece("king", Vector2i(0, 5)), H.piece("rook", Vector2i(3, 4))])
		var action := MatchAI.new(P, depth, 0.0, _rng(1)).choose_action(game)
		assert_eq([action["from"], action["to"]], [Vector2i(0, 0), Vector2i(0, 5)], "depth %d" % depth)


func test_depth_two_does_not_hang_the_king() -> void:
	var game := H.make([H.piece("king", Vector2i(2, 0)), H.piece("knight", Vector2i(5, 0))],
		[H.piece("king", Vector2i(5, 5)), H.piece("pawn", Vector2i(2, 1)), H.piece("rook", Vector2i(2, 5))])
	var action := MatchAI.new(P, 2, 0.0, _rng(1)).choose_action(game)
	assert_ne(action["to"], Vector2i(2, 1), "king must not take the defended pawn")
	MatchAI.apply_action(game, action)
	assert_false(_enemy_can_capture(game, P, "king"), "king is safe after %s" % action)


## P's rook checks the opponent's king along rank 5 (after `quiet_moves_first`
## Move cards spent on pawns); the AI under test plays O and must answer.
func _checked_opponent(king_upgrade: String, quiet_moves_first: int) -> ChessMatch:
	var game := H.make([H.piece("king", Vector2i(5, 0)), H.piece("rook", Vector2i(0, 0)), H.piece("pawn", Vector2i(5, 1)), H.piece("pawn", Vector2i(4, 1))],
		[H.piece("king", Vector2i(2, 5), "standard", king_upgrade), H.piece("pawn", Vector2i(4, 4))])
	var quiet: Array[Array] = [[Vector2i(5, 1), Vector2i(5, 2)], [Vector2i(4, 1), Vector2i(4, 2)]]
	for i in quiet_moves_first:
		game.play(0, quiet[i][0], quiet[i][1])
	game.play(0, Vector2i(0, 0), Vector2i(0, 5))
	assert_eq(game.pending_escape_side(), O, "rook on (0, 5) checks the king on (2, 5)")
	return game


func test_escapes_a_real_check() -> void:
	var game := _checked_opponent("", 0)
	var action := MatchAI.new(O, 2, 0.0, _rng(1)).choose_action(game)
	assert_eq(action["kind"], "escape")
	assert_true(game.escape_squares().has(action["to"]))
	assert_eq(SimDriver.action_error(game, action), "")
	var events := MatchAI.apply_action(game, action)
	assert_eq(events[0]["type"], "escape")
	assert_false(game.in_check(O))


func test_never_ends_the_turn_with_a_playable_card() -> void:
	for seed_value in range(200, 215):
		var game := ChessMatch.new(_random_setup(seed_value))
		var ais := _ai_pair(seed_value, [2, 0.0], [1, 0.3])
		while not game.is_over():
			var action := ais[_acting_side(game)].choose_action(game)
			if action["kind"] == "end_turn":
				assert_true(game.legal_plays(game.current_side()).is_empty(), "seed %d" % seed_value)
			MatchAI.apply_action(game, action)


func test_same_seed_gives_the_same_decisions() -> void:
	for seed_value in [7, 8, 9]:
		var first := _play_out(ChessMatch.new(_random_setup(seed_value)), _ai_pair(seed_value, [2, 0.15], [1, 0.3]), "first")
		var second := _play_out(ChessMatch.new(_random_setup(seed_value)), _ai_pair(seed_value, [2, 0.15], [1, 0.3]), "second")
		assert_eq(second, first, "seed %d" % seed_value)


func _enemy_can_capture(game: ChessMatch, victim_side: int, piece_type: String) -> bool:
	for attacker in game.pieces(1 - victim_side):
		for to in game.piece_moves(attacker.square):
			var victim := game.piece_at(to)
			if victim != null and victim.type == piece_type:
				return true
	return false
