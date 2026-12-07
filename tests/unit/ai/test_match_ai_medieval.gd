extends GutTest
## MatchAI with the Medieval pieces and cards (D122): Cat and Jester captures,
## Rock immunity, Mark bonus, Mark / Sap plays, Cat respawn in capture
## estimates, both sides, and a legality fuzz over random Medieval positions.
## Positions are written from the AI's side (its home rank is y = 0); for the
## opponent they are mirrored and the player's first turn is ended.

const H := preload("res://tests/unit/match/match_helper.gd")
const SimDriver := preload("res://tools/sim/sim_driver.gd")
const P := ChessMatch.PLAYER
const O := ChessMatch.OPPONENT
const SIDES: Array[int] = [P, O]
const FUZZ_MATCHES := 30
const MAX_ACTIONS_PER_MATCH := 5000
const BACK_TYPES: Array = ["jester", "rock", "seer", "cat", "bounty_hunter", "sapper", "knight", "bishop"]
const PIECE_UPGRADES: Array = ["", "range", "shield"]
const EXTRA_CARD_UPGRADES := {"bounty_hunter": "extra_mark", "sapper": "extra_sap"}
const CARD_TYPES: Array = ["jester", "rock", "seer", "cat", "bounty_hunter", "sapper", "pawn", "knight", "bishop", "move"]
const CARD_UPGRADES: Array = ["", "cheaper", "hold"]
const ARTIFACT_COMBOS: Array = [[], ["extra_energy"], ["capture_bonus"], ["exploding"], ["holes"]]
const AI_CONFIGS: Array = [[1, 0.0], [1, 0.3], [2, 0.0], [2, 0.15], [2, 1.0]]
var _saved_moves_first: bool


func before_each() -> void:
	_saved_moves_first = GameConfig.data("match")["player_moves_first"]


func after_each() -> void:
	GameConfig.data("match")["player_moves_first"] = _saved_moves_first


func _rng(seed_value: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng


## `square` seen from `ai_side` (y = 0 is its home rank).
func _sq(ai_side: int, square: Vector2i) -> Vector2i:
	return square if ai_side == P else Vector2i(square.x, int(GameConfig.value("match", "board_size")) - 1 - square.y)


## [type, square] or [type, square, upgrade] entries for one side, mirrored for `ai_side`.
func _roster(ai_side: int, entries: Array) -> Array:
	var roster := []
	for entry: Array in entries:
		roster.append(H.piece(entry[0], _sq(ai_side, entry[1]), "standard", entry[2] if entry.size() > 2 else ""))
	return roster


## A match where it is `ai_side`'s first turn (round 1).
func _game(ai_side: int, ai_entries: Array, enemy_entries: Array, ai_deck: Array = H.FIVE_MOVES,
		enemy_deck: Array = H.FIVE_MOVES) -> ChessMatch:
	var game: ChessMatch
	if ai_side == P:
		game = H.make(_roster(P, ai_entries), _roster(P, enemy_entries), ai_deck, enemy_deck)
	else:
		game = H.make(_roster(O, enemy_entries), _roster(O, ai_entries), enemy_deck, ai_deck)
		game.end_turn()
	assert_eq(game.current_side(), ai_side)
	return game


func _choose(game: ChessMatch, ai_side: int, depth: int) -> Dictionary:
	var action := MatchAI.new(ai_side, depth, 0.0, _rng(1)).choose_action(game)
	assert_eq(SimDriver.action_error(game, action), "", "legal: %s" % action)
	return action


func _move_of(action: Dictionary) -> Array:
	return [action.get("from"), action.get("to")]


## A Jester card moves it in its current form (D102): knight on its first turn,
## bishop on its next one.
func test_captures_with_a_jester_in_its_current_form() -> void:
	for ai_side in SIDES:
		var knight_target := _sq(ai_side, Vector2i(2, 2))
		var bishop_target := _sq(ai_side, Vector2i(3, 2))
		var jester_square := _sq(ai_side, Vector2i(1, 0))
		var game := _game(ai_side, [["king", Vector2i(5, 0)], ["jester", Vector2i(1, 0)]],
			[["king", Vector2i(5, 5)], ["pawn", Vector2i(2, 2)], ["pawn", Vector2i(3, 2)]], ["jester", "jester", "jester", "jester", "jester"])
		assert_eq(game.piece_at(jester_square).form, "knight")
		assert_eq(_move_of(_choose(game, ai_side, 2)), [jester_square, knight_target], "side %d knight form" % ai_side)
		var later := _game(ai_side, [["king", Vector2i(5, 0)], ["jester", Vector2i(1, 0)]],
			[["king", Vector2i(5, 5)], ["pawn", Vector2i(2, 2)], ["pawn", Vector2i(3, 2)]], ["jester", "jester", "jester", "jester", "jester"])
		later.end_turn()
		later.end_turn()
		assert_eq(later.piece_at(jester_square).form, "bishop")
		assert_eq(_move_of(_choose(later, ai_side, 2)), [jester_square, bishop_target], "side %d bishop form" % ai_side)


## Four enemy Rocks give the AI 8 points (D105): a Rock (value 2) would be worth
## the missing points, but it can't be taken, so it is no winning capture.
func test_never_tries_to_capture_a_rock() -> void:
	for ai_side in SIDES:
		var game := _game(ai_side, [["king", Vector2i(5, 0)], ["queen", Vector2i(0, 0)], ["bounty_hunter", Vector2i(2, 2)]],
			[["king", Vector2i(5, 5)], ["rock", Vector2i(0, 4)], ["rock", Vector2i(2, 3)], ["rock", Vector2i(3, 5)], ["rock", Vector2i(4, 5)]])
		assert_eq(game.score(ai_side), game.target_score() - GameConfig.piece_value("rock"))
		var ai := MatchAI.new(ai_side, 2, 0.0, _rng(1))
		assert_false(ai._has_winning_follow_up(game, ai._board_copy(game)))
		var action := _choose(game, ai_side, 2)
		if action["kind"] == "play":
			assert_null(game.piece_at(action["to"]), "side %d: %s lands on an empty square" % [ai_side, action])


## A random Medieval position for both sides: new pieces (upgrades, shields),
## random decks with the new move cards, Mark / Sap from deployed pieces, artifacts.
func _random_setup(seed_value: int) -> Dictionary:
	var rng := _rng(seed_value)
	var piece_set := "fire" if rng.randf() < 0.3 else "standard"
	var rosters := [[], []]
	for side in SIDES:
		var home := 0 if side == P else 5
		var pawn_rank := 1 if side == P else 4
		var king_x := rng.randi_range(0, 5)
		rosters[side].append(H.piece("king", Vector2i(king_x, home), piece_set))
		for x in 6:
			if x != king_x and rng.randf() < 0.75:
				var type: String = BACK_TYPES[rng.randi_range(0, BACK_TYPES.size() - 1)]
				var upgrade: String = PIECE_UPGRADES[rng.randi_range(0, PIECE_UPGRADES.size() - 1)]
				if EXTRA_CARD_UPGRADES.has(type) and rng.randf() < 0.5:
					upgrade = EXTRA_CARD_UPGRADES[type]
				rosters[side].append(H.piece(type, Vector2i(x, home), piece_set, upgrade))
			if rng.randf() < 0.5:
				rosters[side].append(H.piece("pawn", Vector2i(x, pawn_rank), piece_set))
	var decks := [[], []]
	for side in SIDES:
		for _i in rng.randi_range(4, 10):
			decks[side].append(CARD_TYPES[rng.randi_range(0, CARD_TYPES.size() - 1)] + ":" + CARD_UPGRADES[rng.randi_range(0, CARD_UPGRADES.size() - 1)])
	return H.setup(rosters[P], rosters[O], decks[P], decks[O], {
		"seed": seed_value,
		"player_artifacts": ARTIFACT_COMBOS[rng.randi_range(0, ARTIFACT_COMBOS.size() - 1)],
		"opponent_artifacts": ARTIFACT_COMBOS[rng.randi_range(0, ARTIFACT_COMBOS.size() - 1)],
	})


func _acting_side(game: ChessMatch) -> int:
	return game.pending_escape_side() if game.pending_escape_side() != -1 else game.current_side()


func test_actions_are_always_legal_over_random_medieval_positions() -> void:
	var kinds := {}
	var events_seen := {}
	var total_usec := 0
	var max_usec := 0
	var decisions := 0
	for seed_value in range(1, FUZZ_MATCHES + 1):
		var game := ChessMatch.new(_random_setup(seed_value))
		var rng := _rng(seed_value)
		var configs: Array = [AI_CONFIGS[seed_value % AI_CONFIGS.size()], AI_CONFIGS[(seed_value / AI_CONFIGS.size()) % AI_CONFIGS.size()]]
		var ais: Array[MatchAI] = [MatchAI.new(P, configs[0][0], configs[0][1], rng), MatchAI.new(O, configs[1][0], configs[1][1], rng)]
		var actions := 0
		while not game.is_over() and actions < MAX_ACTIONS_PER_MATCH:
			var before := H.snapshot(game) if seed_value <= 3 else {}
			var started := Time.get_ticks_usec()
			var action := ais[_acting_side(game)].choose_action(game)
			var elapsed := Time.get_ticks_usec() - started
			total_usec += elapsed
			max_usec = maxi(max_usec, elapsed)
			decisions += 1
			if seed_value <= 3:
				assert_eq(H.snapshot(game), before, "seed %d: choose_action never mutates the match" % seed_value)
			var contract_error := SimDriver.action_error(game, action)
			if contract_error != "":
				fail_test("seed %d: %s" % [seed_value, contract_error])
				return
			var events := MatchAI.apply_action(game, action)
			if events[0]["type"] == "error":
				fail_test("seed %d: engine rejected %s: %s" % [seed_value, action, events[0]])
				return
			kinds[action["kind"]] = int(kinds.get(action["kind"], 0)) + 1
			for event in events:
				events_seen[event["type"]] = int(events_seen.get(event["type"], 0)) + 1
			actions += 1
		assert_true(game.is_over(), "seed %d terminates" % seed_value)
	gut.p("medieval fuzz: %d decisions %s, avg %.2f ms, max %.2f ms, events mark %d sap %d respawn %d jester_flip %d" % [
		decisions, kinds, total_usec / 1000.0 / decisions, max_usec / 1000.0, events_seen.get("mark", 0),
		events_seen.get("sap", 0), events_seen.get("respawn", 0), events_seen.get("jester_flip", 0)])
	assert_gt(int(kinds.get("effect", 0)), 0, "the fuzz plays Mark / Sap")
	assert_gt(int(events_seen.get("jester_flip", 0)), 0, "and flips Jesters")
