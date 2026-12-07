extends GutTest
## Medieval piece pool option on the run side (docs/specs/medieval-pieces.md M2, M10, M12, M13;
## D101, D113, D117–D121). The match-side rules (added Mark / Sap cards, ...) are ChessMatch's.

const Helper := preload("res://tests/unit/run/run_test_helper.gd")
const Phase := RunSession.Phase
var dir: String
var _saved_shop: Dictionary
var _saved_reward_choices: int
var _saved_pool_size: int


func before_each() -> void:
	dir = Helper.temp_dir("medieval_run")
	_saved_shop = GameConfig.data("economy")["shop"].duplicate(true)
	_saved_reward_choices = int(GameConfig.value("economy", "reward_choices"))
	_saved_pool_size = int(GameConfig.data("economy")["deploy_pool"]["size"])


func after_each() -> void:
	var economy: Dictionary = GameConfig.data("economy")
	economy["shop"] = _saved_shop
	economy["reward_choices"] = _saved_reward_choices
	Helper.set_pool_size(_saved_pool_size)
	Helper.remove_dir(dir)


## A Medieval run on the map (artifact step answered).
func _medieval_session(set_id: String = "standard", seed_value: int = 1) -> RunSession:
	if set_id != "standard":
		MetaStore.new(dir + "meta.json").unlock_piece_set(set_id)
	var run := Helper.new_session(dir, seed_value)
	assert_true(run.choose_piece_pool_option("medieval")["ok"])
	assert_true(run.choose_piece_set(set_id)["ok"])
	if run.phase == Phase.ARTIFACT_SELECT:
		run.choose_artifacts([])
	return run


## A run in the floor-2 shop (L2) after winning M1.
func _in_shop(run: RunSession) -> RunSession:
	Helper.win_and_skip(run, "M1")
	run.choose_node("L2")
	return run


func _types(items: Array) -> Array[String]:
	var types: Array[String] = []
	for item in items:
		types.append(item.type)
	return types


func _write_meta(data: Dictionary) -> void:
	var file := FileAccess.open(dir + "meta.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()


func test_old_save_without_medieval_still_unlocks_it() -> void:
	_write_meta({"unlocked_piece_sets": ["standard", "fire"], "unlocked_artifacts": [], "unlocked_piece_pool_options": ["default", "pawn_horde"]})
	var meta := MetaStore.new(dir + "meta.json")
	assert_true(meta.is_piece_pool_option_unlocked("medieval"), "defaults are merged in (D99, D101)")
	assert_true(meta.is_piece_pool_option_unlocked("pawn_horde"), "the save is kept")
	_write_meta({"unlocked_piece_sets": ["standard"], "unlocked_artifacts": []})
	assert_true(MetaStore.new(dir + "meta.json").is_piece_pool_option_unlocked("medieval"), "a save from before piece pools")
	assert_true(Helper.new_session(dir).choose_piece_pool_option("medieval")["ok"])


func test_collection_and_starting_deck() -> void:
	for set_id in ["standard", "fire"]:
		var run := _medieval_session(set_id)
		assert_eq(run.piece_pool_option, "medieval")
		var expected: Array[String] = []
		expected.assign(GameConfig.data("piece_pool_options")["options"]["medieval"]["collection"])
		assert_eq(_types(run.collection), expected, set_id)
		assert_eq(_types(run.deck), ["seer", "jester", "bounty_hunter", "cat", "pawn", "rock", "sapper", "move"] as Array[String], set_id)
		for piece in run.collection:
			assert_eq(piece.piece_set, set_id)
		assert_eq(run.summary()["piece_pool_option"], "medieval")


func test_auto_is_always_valid() -> void:
	for set_id in ["standard", "fire"]:
		for seed_value in range(1, 13):
			var run := _medieval_session(set_id, seed_value)
			run.choose_node("M1")
			var roster := run.default_roster()
			var check := run.validate_roster(roster)
			assert_true(check["ok"], "%s seed %d: %s" % [set_id, seed_value, check["error"]])
			assert_gt(roster.size(), 1, "%s seed %d: more than the king" % [set_id, seed_value])


func test_rock_starts_on_the_back_rank_only() -> void:
	var run := _medieval_session()
	var rock := Helper.find_piece(run, "rock")
	var piece_rank := int(GameConfig.value("match", "piece_rank"))
	for square in run.allowed_deploy_squares(rock):
		assert_eq(square.y, piece_rank)
	assert_eq(run.deploy_square_error(rock, Vector2i(0, piece_rank)), "")
	assert_eq(run.deploy_square_error(rock, Vector2i(0, int(GameConfig.value("match", "pawn_rank")))),
		"Your rock can only start on rank %d" % (piece_rank + 1))


func _reward_types(run: RunSession) -> Array[String]:
	Helper.play_node(run, "M1", 0)
	return _types(run.reward_offers())


func _shop_card_types(run: RunSession) -> Array[String]:
	_in_shop(run)
	var cards: Array = run.shop_offers()["cards"].map(func(o: Dictionary) -> CardData: return o["card"])
	return _types(cards)


func _sorted(types: Array[String]) -> Array[String]:
	types.sort()
	return types


func test_mark_and_sap_are_never_offered() -> void:
	GameConfig.data("economy")["reward_choices"] = 99
	GameConfig.data("economy")["shop"]["card_offers"] = 99
	for types in [_reward_types(_medieval_session()), _shop_card_types(_medieval_session())]:
		assert_false(types.has("mark"), "D115")
		assert_false(types.has("sap"), "D115")


func test_medieval_opponent_setup_builds() -> void:
	var run := _medieval_session()
	Helper.win_and_skip(run, "M1")
	run.choose_node("L2")
	run.leave_shop()
	Helper.win_and_skip(run, "L3")
	run.choose_node("L4")
	var setup := run.build_match_setup(run.default_roster())
	assert_true(setup.has("opponent"), str(setup.get("error", "")))
	var opponent: Dictionary = setup["opponent"]
	assert_eq(opponent["id"], "medieval")
	assert_eq(opponent["name"], "Lord Brannoc")
	assert_eq(opponent["difficulty"], "Medium")
	assert_eq(opponent["search_depth"], 2)
	assert_almost_eq(opponent["random_chance"], 0.15, 0.0001)
	assert_eq(opponent["hidden_cards"], 1)
	assert_eq(opponent["artifacts"], [] as Array[String])
	var squares := {}
	for entry: Dictionary in opponent["roster"]:
		squares[entry["square"]] = entry["piece"].type
	assert_eq(squares, {
		Vector2i(2, 5): "king", Vector2i(0, 5): "rock", Vector2i(1, 5): "jester", Vector2i(3, 5): "cat",
		Vector2i(4, 5): "bounty_hunter", Vector2i(1, 4): "pawn", Vector2i(2, 4): "pawn", Vector2i(3, 4): "pawn",
	})
	assert_eq(_types(opponent["deck"]), ["pawn", "jester", "cat", "bounty_hunter", "rock", "move"] as Array[String],
		"the Mark card is added by ChessMatch, not the setup (D113)")
