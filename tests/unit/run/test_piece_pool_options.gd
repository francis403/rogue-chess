extends GutTest
## Piece pool options and Pawn Horde (docs/specs/piece-type-select.md, D89–D99).

const Helper := preload("res://tests/unit/run/run_test_helper.gd")
const Phase := RunSession.Phase

var dir: String
var _saved_pool_size: int


func before_each() -> void:
	dir = Helper.temp_dir("piece_pool_options")
	_saved_pool_size = int(GameConfig.data("economy")["deploy_pool"]["size"])


func after_each() -> void:
	Helper.set_pool_size(_saved_pool_size)
	Helper.remove_dir(dir)


func _unlock_all() -> void:
	var meta := MetaStore.new(dir + "meta.json")
	meta.unlock_piece_pool_option("pawn_horde")
	meta.unlock_piece_set("fire")


## A Pawn Horde run on the map (artifact step answered).
func _horde_session(set_id: String = "standard", seed_value: int = 1) -> RunSession:
	_unlock_all()
	var run := Helper.new_session(dir, seed_value)
	assert_true(run.choose_piece_set(set_id, "pawn_horde")["ok"])
	if run.phase == Phase.ARTIFACT_SELECT:
		run.choose_artifacts([])
	return run


func _types(items: Array) -> Array[String]:
	var types: Array[String] = []
	for item in items:
		types.append(item.type)
	return types


func _assert_auto_valid(run: RunSession, label: String) -> Array[Dictionary]:
	var roster := run.default_roster()
	var check := run.validate_roster(roster)
	assert_true(check["ok"], "%s: %s" % [label, check["error"]])
	return roster


func _pawn_squares(roster: Array[Dictionary]) -> Array[Vector2i]:
	var squares: Array[Vector2i] = []
	for entry in roster:
		if entry["piece"].type == "pawn":
			squares.append(entry["square"])
	return squares


func test_locked_piece_pool_option_is_refused_and_nothing_changes() -> void:
	var run := Helper.new_session(dir)
	var result := run.choose_piece_set("standard", "pawn_horde")
	assert_false(result["ok"])
	assert_eq(result["error"], "Piece pool pawn_horde is locked")
	assert_eq(run.phase, Phase.POOL_SELECT)
	assert_eq(run.piece_pool_option, "")
	assert_eq(run.piece_set, "")
	assert_eq(run.collection.size(), 0)
	assert_eq(run.deck.size(), 0)


func test_horde_collection_and_deck() -> void:
	var run := _horde_session()
	assert_eq(run.piece_pool_option, "pawn_horde")
	var expected: Array[String] = ["king"]
	for _i in 11:
		expected.append("pawn")
	assert_eq(_types(run.collection), expected)
	assert_eq(_types(run.deck), ["pawn", "move"] as Array[String])
	assert_eq(run.summary()["piece_pool_option"], "pawn_horde")
	assert_eq(Helper.read_json(run.logger.run_file_path)["piece_pool_option"], "pawn_horde")


func test_horde_pawns_may_start_on_ranks_one_and_two() -> void:
	var run := _horde_session()
	var pawn := Helper.find_piece(run, "pawn")
	var squares := run.allowed_deploy_squares(pawn)
	assert_eq(squares.size(), 12)
	assert_eq(squares[0], Vector2i(0, 1), "first pawn rank first")
	assert_eq(squares[6], Vector2i(0, 0))
	assert_eq(run.deploy_square_error(pawn, Vector2i(3, 0)), "")
	assert_eq(run.deploy_square_error(pawn, Vector2i(3, 2)), "Pawns can only start on ranks 1-2")


func test_horde_auto_is_valid_with_standard() -> void:
	var run := _horde_session()
	run.choose_node("M1")
	var roster := _assert_auto_valid(run, "standard")
	var pawn_squares := _pawn_squares(roster)
	assert_eq(pawn_squares.size(), _saved_pool_size, "every pooled pawn is placed")
	assert_false(pawn_squares.has(run.king_square()))
	for x in 6:
		assert_true(pawn_squares.has(Vector2i(x, 1)), "rank 2 fills first")


func test_step_one_picks_the_piece_pool_option_then_asks_for_the_set() -> void:
	MetaStore.new(dir + "meta.json").unlock_piece_pool_option("pawn_horde")
	var run := Helper.new_session(dir)
	assert_true(run.choose_piece_pool_option("pawn_horde")["ok"])
	assert_eq(run.phase, Phase.SET_SELECT)
	assert_eq(run.piece_pool_option, "pawn_horde")
	assert_eq(run.collection.size(), 0, "the run starts only with the piece set")
	assert_eq(run.pawn_ranks(), [1, 0] as Array[int], "placement already follows the pick")
	assert_true(run.choose_piece_set("standard")["ok"], "no option given: step 1's pick")
	assert_eq(run.piece_pool_option, "pawn_horde")
	assert_eq(run.collection.size(), 12)
	assert_eq(run.phase, Phase.MAP)


func test_back_returns_to_step_one_and_keeps_the_pick() -> void:
	MetaStore.new(dir + "meta.json").unlock_piece_pool_option("pawn_horde")
	var run := Helper.new_session(dir)
	run.choose_piece_pool_option("pawn_horde")
	assert_true(run.back_to_piece_pool_select()["ok"])
	assert_eq(run.phase, Phase.POOL_SELECT)
	assert_eq(run.piece_pool_option, "pawn_horde", "kept, so step 1 reopens on it")
	assert_true(run.choose_piece_pool_option("default")["ok"], "and can be changed")
	assert_true(run.choose_piece_set("standard")["ok"])
	assert_eq(run.collection.size(), 16)
