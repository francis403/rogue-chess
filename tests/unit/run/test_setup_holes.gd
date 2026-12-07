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
	Helper.win_and_skip(session, "M1")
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


func test_player_sinkholes_are_rolled_at_setup_and_reach_the_match() -> void:
	var hole_config: Dictionary = GameConfig.data("artifacts")["artifacts"]["holes"]
	var deploy_rows := int(GameConfig.value("match", "deploy_rows"))
	var board_size := int(GameConfig.value("match", "board_size"))
	var session := _session_with_holes()
	assert_eq(session.match_holes(), [] as Array[Vector2i], "nothing before match setup")
	session.choose_node("M1")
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
