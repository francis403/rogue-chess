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


func test_available_piece_pool_options_lists_playable_piece_pool_options_with_lock_flags() -> void:
	var run := Helper.new_session(dir)
	assert_eq(run.default_piece_pool_option(), "default")
	var piece_pool_options := run.available_piece_pool_options()
	assert_eq(piece_pool_options.size(), 3, "coming_soon placeholders are not listed")
	assert_eq(piece_pool_options[0]["id"], "default")
	assert_eq(piece_pool_options[0]["name"], "Default")
	assert_false(piece_pool_options[0]["locked"])
	assert_eq(piece_pool_options[1]["id"], "pawn_horde")
	assert_eq(piece_pool_options[1]["name"], "Pawn Horde")
	assert_true(piece_pool_options[1]["locked"])
	assert_eq(piece_pool_options[2]["id"], "medieval")
	assert_eq(piece_pool_options[2]["name"], "Medieval")
	assert_false(piece_pool_options[2]["locked"], "unlocked by default (D101)")
	_unlock_all()
	assert_false(Helper.new_session(dir).available_piece_pool_options()[1]["locked"])


func test_available_piece_pool_options_give_what_a_run_starts_with() -> void:
	var run := Helper.new_session(dir)
	var piece_pool_options := run.available_piece_pool_options()
	var default_pieces: Array[String] = []
	default_pieces.assign(GameConfig.value("economy", "starting_collection"))
	assert_eq(piece_pool_options[0]["pieces"], default_pieces)
	assert_eq(piece_pool_options[0]["pieces"].size(), 16)
	assert_eq(piece_pool_options[0]["pawn_ranks"], [1] as Array[int])
	assert_eq(piece_pool_options[0]["deck_size"], 6)
	assert_eq(piece_pool_options[1]["pieces"].size(), 12)
	assert_eq(piece_pool_options[1]["pieces"].count("pawn"), 11)
	assert_eq(piece_pool_options[1]["pawn_ranks"], [1, 0] as Array[int])
	assert_eq(piece_pool_options[1]["deck_size"], 2)
	_unlock_all()
	for piece_pool_option in piece_pool_options:
		var started := Helper.new_session(dir)
		started.choose_piece_set("standard", piece_pool_option["id"])
		var types: Array = started.collection.map(func(piece: PieceData) -> String: return piece.type)
		assert_eq(types, Array(piece_pool_option["pieces"]), "%s: the run's collection" % piece_pool_option["id"])
		assert_eq(started.deck.size(), piece_pool_option["deck_size"], "%s: the run's deck" % piece_pool_option["id"])
		assert_eq(started.pawn_ranks(), piece_pool_option["pawn_ranks"], "%s: the run's pawn ranks" % piece_pool_option["id"])


func test_choose_without_piece_pool_option_uses_the_default() -> void:
	var run := Helper.started_session(dir)
	assert_eq(run.piece_pool_option, "default")
	assert_eq(run.summary()["piece_pool_option"], "default")
	assert_eq(Helper.read_json(run.logger.run_file_path)["piece_pool_option"], "default")


func test_choose_with_explicit_default_piece_pool_option() -> void:
	var run := Helper.new_session(dir)
	assert_true(run.choose_piece_set("standard", "default")["ok"])
	assert_eq(run.piece_pool_option, "default")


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


func test_unknown_piece_pool_option_is_refused_and_nothing_changes() -> void:
	var run := Helper.new_session(dir)
	var result := run.choose_piece_set("standard", "communist")
	assert_false(result["ok"])
	assert_eq(result["error"], "Unknown piece pool: communist")
	assert_eq(run.phase, Phase.POOL_SELECT)
	assert_eq(run.piece_pool_option, "")
	assert_eq(run.collection.size(), 0)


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


func test_horde_works_with_fire() -> void:
	var run := _horde_session("fire")
	for piece in run.collection:
		assert_eq(piece.piece_set, "fire")
	assert_eq(_types(run.deck), ["pawn", "move"] as Array[String])


func test_pawn_ranks() -> void:
	assert_eq(Helper.new_session(dir).pawn_ranks(), [1] as Array[int], "default piece pool option before a run starts")
	assert_eq(Helper.started_session(dir).pawn_ranks(), [1] as Array[int])
	assert_eq(_horde_session().pawn_ranks(), [1, 0] as Array[int])


func test_horde_pawns_may_start_on_ranks_one_and_two() -> void:
	var run := _horde_session()
	var pawn := Helper.find_piece(run, "pawn")
	var squares := run.allowed_deploy_squares(pawn)
	assert_eq(squares.size(), 12)
	assert_eq(squares[0], Vector2i(0, 1), "first pawn rank first")
	assert_eq(squares[6], Vector2i(0, 0))
	assert_eq(run.deploy_square_error(pawn, Vector2i(3, 0)), "")
	assert_eq(run.deploy_square_error(pawn, Vector2i(3, 2)), "Pawns can only start on ranks 1-2")


func test_default_pawn_message_is_unchanged() -> void:
	var run := Helper.started_session(dir)
	assert_eq(run.deploy_square_error(Helper.find_piece(run, "pawn"), Vector2i(3, 0)), "Pawns can only start on rank 2")


func test_horde_king_stays_on_its_square_without_the_travel_throne() -> void:
	var run := _horde_session()
	var king := Helper.find_piece(run, "king")
	assert_eq(run.allowed_deploy_squares(king), [run.king_square()] as Array[Vector2i])
	assert_ne(run.deploy_square_error(king, Vector2i(0, 0)), "")


func test_horde_pool_size_is_unchanged() -> void:
	var run := _horde_session()
	run.choose_node("M1")
	assert_eq(run.pool_size(), _saved_pool_size)
	assert_eq(run.deploy_pool().size(), _saved_pool_size + 1, "the king + the pool")


func test_horde_auto_is_valid_with_standard() -> void:
	var run := _horde_session()
	run.choose_node("M1")
	var roster := _assert_auto_valid(run, "standard")
	var pawn_squares := _pawn_squares(roster)
	assert_eq(pawn_squares.size(), _saved_pool_size, "every pooled pawn is placed")
	assert_false(pawn_squares.has(run.king_square()))
	for x in 6:
		assert_true(pawn_squares.has(Vector2i(x, 1)), "rank 2 fills first")


func test_horde_auto_is_valid_with_fire() -> void:
	var run := _horde_session("fire")
	run.choose_node("M1")
	_assert_auto_valid(run, "fire")


func test_horde_auto_is_valid_with_the_travel_throne() -> void:
	var run := _horde_session()
	run.artifacts.append("free_king")
	run.choose_node("M1")
	_assert_auto_valid(run, "free_king")


func test_horde_auto_is_valid_with_deep_bench() -> void:
	var run := _horde_session()
	run.artifacts.append("deep_bench")
	run.choose_node("M1")
	var roster := _assert_auto_valid(run, "deep_bench")
	assert_eq(_pawn_squares(roster).size(), 11, "the whole quota")


func test_horde_auto_is_valid_with_bought_pieces() -> void:
	Helper.set_pool_size(99)
	var run := _horde_session()
	var rook := PieceData.new("rook")
	var knight := PieceData.new("knight")
	run.collection.append_array([rook, knight])
	run.choose_node("M1")
	var roster := _assert_auto_valid(run, "bought rook and knight")
	var rook_entry := roster.filter(func(e: Dictionary) -> bool: return e["piece"] == rook)
	assert_eq(rook_entry.size(), 1, "the rook is deployed")
	assert_eq(rook_entry[0]["square"].y, 0, "on the piece rank")


func test_horde_auto_is_valid_with_a_small_collection() -> void:
	var run := _horde_session()
	var pawns := run.collection.filter(func(p: PieceData) -> bool: return p.type == "pawn")
	for piece in pawns.slice(2):
		run.collection.erase(piece)
	run.choose_node("M1")
	var roster := _assert_auto_valid(run, "small")
	assert_eq(roster.size(), 3)


func test_default_piece_pool_option_matches_the_starting_collection() -> void:
	var run := Helper.started_session(dir)
	var expected: Array[String] = []
	expected.assign(GameConfig.value("economy", "starting_collection"))
	assert_eq(_types(run.collection), expected)
	assert_eq(_types(run.deck), ["queen", "rook", "bishop", "knight", "pawn", "move"] as Array[String])


func test_default_piece_pool_option_auto_is_unchanged() -> void:
	Helper.set_pool_size(99)
	var run := Helper.started_session(dir)
	run.choose_node("M1")
	var roster := _assert_auto_valid(run, "default")
	var pawn_squares := _pawn_squares(roster)
	assert_eq(pawn_squares, [Vector2i(2, 1), Vector2i(3, 1), Vector2i(1, 1), Vector2i(4, 1), Vector2i(0, 1), Vector2i(5, 1)] as Array[Vector2i],
		"the pawn quota on rank 2, centre-out (D74)")
	for entry in roster:
		if entry["piece"].type not in ["king", "pawn"]:
			assert_eq(entry["square"].y, 0)


# --- Two steps (D100): piece pool option, then piece set ---------------------------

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


func test_step_one_refuses_locked_unknown_and_placeholder_options() -> void:
	var run := Helper.new_session(dir)
	assert_eq(run.choose_piece_pool_option("pawn_horde")["error"], "Piece pool pawn_horde is locked")
	assert_eq(run.choose_piece_pool_option("communist")["error"], "Unknown piece pool: communist")
	assert_eq(run.choose_piece_pool_option("")["error"], "Unknown piece pool: ")
	assert_eq(run.phase, Phase.POOL_SELECT)
	assert_eq(run.piece_pool_option, "")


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


func test_steps_refuse_the_wrong_phase() -> void:
	var run := Helper.new_session(dir)
	assert_false(run.back_to_piece_pool_select()["ok"], "nothing to go back to in step 1")
	run.choose_piece_pool_option("default")
	assert_false(run.choose_piece_pool_option("default")["ok"], "step 1 is over")
	run.choose_piece_set("standard")
	assert_false(run.back_to_piece_pool_select()["ok"], "the run has started")
	assert_false(run.choose_piece_pool_option("default")["ok"])
	assert_eq(run.phase, Phase.MAP)
