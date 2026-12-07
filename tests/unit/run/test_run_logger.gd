extends GutTest

const Helper := preload("res://tests/unit/run/run_test_helper.gd")

var dir: String
var _saved_pool_size: int


func before_each() -> void:
	dir = Helper.temp_dir("logger")
	_saved_pool_size = Helper.set_pool_size(100)  # the logged run deploys chosen pieces


func after_each() -> void:
	Helper.set_pool_size(_saved_pool_size)
	Helper.remove_dir(dir)


func _log_files() -> Array[String]:
	var files: Array[String] = []
	for file_name in DirAccess.get_files_at(dir + "logs/"):
		if file_name.begins_with("run_"):
			files.append(dir + "logs/" + file_name)
	return files


## A run: win M1 (take a reward), shop, win L3 with an upgraded knight, lose L4.
func _play_logged_run() -> RunSession:
	var session := Helper.started_session(dir, 4242)
	Helper.play_node(session, "M1", 0)
	session.take_reward(0)
	session.choose_node("L2")
	session.points = 10
	session.buy_card(0)
	session.buy_piece(0)
	session.remove_card(session.deck[0].uid)
	session.leave_shop()
	var king := Helper.find_piece(session, "king")
	var knight := Helper.find_piece(session, "knight")
	var rook := Helper.find_piece(session, "rook")
	var pawn := Helper.find_piece(session, "pawn")
	knight.upgrade = "range"
	rook.upgrade = "shield"
	session.choose_node("L3")
	session.build_match_setup([
		{"piece": king, "square": Vector2i(2, 0)}, {"piece": knight, "square": Vector2i(1, 0)},
		{"piece": rook, "square": Vector2i(3, 0)}, {"piece": pawn, "square": Vector2i(2, 1)},
	])
	session.finish_match(Helper.result(0, [rook.uid], [king.uid, knight.uid, rook.uid, pawn.uid], [knight.uid, rook.uid]))
	session.skip_reward()
	Helper.play_node(session, "L4", 1)
	return session


func test_one_file_per_run_with_seed_set_and_artifacts() -> void:
	_play_logged_run()
	var files := _log_files()
	assert_eq(files.size(), 1)
	assert_string_contains(files[0], "4242")
	var run_log: Dictionary = Helper.read_json(files[0])
	assert_eq(int(run_log["seed"]), 4242)
	assert_eq(run_log["piece_set"], "standard")
	assert_eq(run_log["artifacts"], [])


func test_every_match_is_logged() -> void:
	_play_logged_run()
	var run_log: Dictionary = Helper.read_json(_log_files()[0])
	var matches: Array = run_log["matches"]
	assert_eq(matches.size(), 3)
	assert_eq(matches.map(func(m: Dictionary) -> String: return m["result"]), ["win", "win", "loss"])
	assert_eq(matches.map(func(m: Dictionary) -> String: return m["node"]), ["M1", "L3", "L4"])
	assert_eq(matches[0]["opponent"], "easy")
	assert_eq(matches[1]["opponent"], "medium")
	assert_eq(matches[2]["opponent"], "medieval", "floor 4 (D121)")
	for match_entry in matches:
		for key in ["floor", "reason", "scores", "deck", "roster", "pieces_used", "pieces_moved", "shields_consumed", "points_after"]:
			assert_true(match_entry.has(key), key)
		assert_gt(match_entry["deck"].size(), 0)
		assert_true(match_entry["deck"][0].has("type"))
		assert_true(match_entry["deck"][0].has("upgrade"))
		assert_true(match_entry["roster"][0].has("square"))
	assert_eq(matches[0]["deck"].size(), 6, "deck at the first win, before the reward")
	assert_eq(matches[1]["deck"].size(), 7, "reward + bought card - removed card")


func test_corrupt_stats_file_is_replaced() -> void:
	DirAccess.make_dir_recursive_absolute(dir + "logs/")
	var file := FileAccess.open(dir + "logs/stats.json", FileAccess.WRITE)
	file.store_string("garbage")
	file.close()
	Helper.play_node(Helper.started_session(dir), "M1", 1)
	assert_eq(int(Helper.read_json(dir + "logs/stats.json")["runs"]), 1)
