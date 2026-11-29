extends GutTest
## D75: Sinkholes are rolled when the run enters match setup and the match gets exactly those.

const Helper := preload("res://tests/unit/run/run_test_helper.gd")

var dir: String
var _saved_pool: Array


func before_each() -> void:
	dir = Helper.temp_dir("setup_holes")
	_saved_pool = GameConfig.data("artifacts")["opponent_pool"].duplicate()


func after_each() -> void:
	GameConfig.data("artifacts")["opponent_pool"] = _saved_pool
	Helper.remove_dir(dir)


func _session_with_holes(seed_value: int = 1) -> RunSession:
	var session := Helper.started_session(dir, seed_value)
	session.artifacts.append("holes")
	return session


func _play_to_boss(session: RunSession) -> void:
	Helper.win_and_skip(session, "L1")
	session.choose_node("L2")
	session.leave_shop()
	Helper.win_and_skip(session, "L3")
	Helper.win_and_skip(session, "L4")
	session.choose_node("L5")
	session.leave_coaching()
	Helper.win_and_skip(session, "L6")
	session.choose_node("BOSS")


func _sorted(squares: Array) -> Array:
	var copy := squares.duplicate()
	copy.sort()
	return copy


func test_no_holes_without_sinkholes() -> void:
	var session := Helper.started_session(dir)
	session.choose_node("L1")
	assert_eq(session.match_holes(), [] as Array[Vector2i])
	var setup := session.build_match_setup(session.default_roster())
	assert_eq(setup["holes"], [] as Array[Vector2i], "always present")
	assert_eq(ChessMatch.new(setup).holes(), [] as Array[Vector2i])


func test_player_sinkholes_are_rolled_at_setup_and_reach_the_match() -> void:
	var hole_config: Dictionary = GameConfig.data("artifacts")["artifacts"]["holes"]
	var deploy_rows := int(GameConfig.value("match", "deploy_rows"))
	var board_size := int(GameConfig.value("match", "board_size"))
	var session := _session_with_holes()
	assert_eq(session.match_holes(), [] as Array[Vector2i], "nothing before match setup")
	session.choose_node("L1")
	var holes := session.match_holes()
	assert_between(holes.size(), int(hole_config["min"]), int(hole_config["max"]))
	var distinct := {}
	for hole in holes:
		assert_between(hole.y, deploy_rows, board_size - deploy_rows - 1, "ranks 3-4 only")
		distinct[hole] = true
	assert_eq(distinct.size(), holes.size(), "no square twice")
	var setup := session.build_match_setup(session.default_roster())
	assert_eq(setup["holes"], holes)
	assert_eq(_sorted(ChessMatch.new(setup).holes()), _sorted(holes), "the match has exactly the setup's holes")


func test_holes_are_deterministic_per_seed() -> void:
	var first := _session_with_holes(7)
	var second := _session_with_holes(7)
	first.choose_node("L1")
	second.choose_node("L1")
	assert_false(first.match_holes().is_empty())
	assert_eq(first.match_holes(), second.match_holes())


func test_boss_sinkholes_are_rolled_at_setup_and_deterministic() -> void:
	GameConfig.data("artifacts")["opponent_pool"] = ["holes"]
	var first := Helper.started_session(dir, 3)
	var second := Helper.started_session(dir, 3)
	_play_to_boss(first)
	_play_to_boss(second)
	var holes := first.match_holes()
	assert_false(holes.is_empty(), "only the boss has Sinkholes")
	assert_eq(holes, second.match_holes())
	var setup := first.build_match_setup(first.default_roster())
	assert_eq(setup["opponent"]["artifacts"], ["holes"] as Array[String], "the opponent picked at setup is the one that plays")
	assert_eq(setup["holes"], holes)
	assert_eq(_sorted(ChessMatch.new(setup).holes()), _sorted(holes))
