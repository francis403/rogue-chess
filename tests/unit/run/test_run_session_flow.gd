extends GutTest

const Helper := preload("res://tests/unit/run/run_test_helper.gd")
const Phase := RunSession.Phase

var dir: String


func before_each() -> void:
	dir = Helper.temp_dir("session_flow")


func after_each() -> void:
	Helper.remove_dir(dir)


func _count_types(items: Array) -> Dictionary:
	var counts := {}
	for item in items:
		counts[item.type] = counts.get(item.type, 0) + 1
	return counts


func test_starts_in_pool_select_with_fire_locked() -> void:
	var session := Helper.new_session(dir)
	assert_eq(session.phase, Phase.POOL_SELECT)
	assert_eq(session.phase_name(), "POOL_SELECT")
	var sets := session.available_piece_sets()
	assert_eq(sets.size(), 2)
	for entry in sets:
		assert_eq(entry["locked"], entry["id"] == "fire", entry["id"])


func test_starting_collection_and_deck() -> void:
	var session := Helper.started_session(dir)
	assert_eq(_count_types(session.collection), {"king": 1, "queen": 1, "rook": 2, "bishop": 2, "knight": 2, "pawn": 8})
	assert_eq(_count_types(session.deck), {"queen": 1, "rook": 1, "bishop": 1, "knight": 1, "pawn": 1, "move": 1})
	for piece in session.collection:
		assert_eq(piece.piece_set, "standard")
		assert_eq(piece.upgrade, "")
	assert_eq(session.points, 0)
	assert_eq(session.wins, 0)


func test_map_node_choice() -> void:
	var session := Helper.started_session(dir)
	assert_eq(session.available_nodes(), ["M1"] as Array[String])
	assert_false(session.choose_node("L2")["ok"], "not reachable yet")
	assert_false(session.choose_node("NOPE")["ok"])
	assert_true(session.choose_node("M1")["ok"])
	assert_eq(session.phase, Phase.MATCH_SETUP)
	assert_eq(session.current_node, "M1")
	assert_eq(session.visited, ["M1"] as Array[String])
	assert_eq(session.available_nodes(), [] as Array[String], "no nodes outside the map phase")


func test_win_gives_points_and_reward_phase() -> void:
	var session := Helper.started_session(dir)
	assert_true(Helper.play_node(session, "M1", 0)["ok"])
	assert_eq(session.phase, Phase.REWARD)
	assert_eq(session.points, 2)
	assert_eq(session.wins, 1)


func test_take_reward_adds_card() -> void:
	var session := Helper.started_session(dir)
	Helper.play_node(session, "M1", 0)
	var offered := session.reward_offers()[1]
	assert_false(session.take_reward(3)["ok"])
	assert_false(session.take_reward(-1)["ok"])
	assert_true(session.take_reward(1)["ok"])
	assert_eq(session.deck.size(), 7)
	assert_true(session.deck.has(offered))
	assert_eq(session.points, 2, "no skip bonus")
	assert_eq(session.phase, Phase.MAP)
	assert_false(session.take_reward(0)["ok"], "reward is gone")
	assert_eq(session.reward_offers(), [] as Array[CardData])


func test_loss_ends_the_run_with_an_artifact_unlock() -> void:
	var session := Helper.started_session(dir)
	Helper.win_and_skip(session, "M1")
	Helper.play_node(session, "M2", 1)
	assert_eq(session.phase, Phase.RUN_END)
	assert_true(session.is_over())
	assert_eq(session.points, 3, "no points for a loss")
	var unlock := session.unlock_result()
	assert_eq(unlock["kind"], "artifact")
	assert_true(unlock["is_new"])
	assert_true(MetaStore.new(dir + "meta.json").is_artifact_unlocked(unlock["id"]), "persisted")
	var summary := session.summary()
	assert_eq(summary["result"], "lost")
	assert_false(summary["boss_defeated"])
	assert_eq(summary["floors_cleared"], 1)
	assert_eq(summary["wins"], 1)
	assert_eq(summary["points"], 3)
	assert_eq(summary["deck"].size(), 6)
	assert_eq(summary["collection"].size(), 16)
	assert_eq(summary["unlock"]["text"], unlock["text"])


func _play_to_boss(session: RunSession) -> void:
	Helper.win_and_skip(session, "M1")
	session.choose_node("L2")
	session.leave_shop()
	Helper.win_and_skip(session, "L3")
	Helper.win_and_skip(session, "L4")
	session.choose_node("L5")
	session.leave_coaching()
	Helper.win_and_skip(session, "L6")


func test_beating_the_boss_unlocks_fire() -> void:
	var session := Helper.started_session(dir)
	_play_to_boss(session)
	assert_eq(session.available_nodes(), ["BOSS"] as Array[String])
	session.choose_node("BOSS")
	assert_eq(session.phase, Phase.MATCH_SETUP)
	var setup := session.build_match_setup(session.default_roster())
	assert_eq(setup["opponent"]["id"], "boss")
	var boss_artifacts: Array = setup["opponent"]["artifacts"]
	assert_eq(boss_artifacts.size(), int(GameConfig.data("opponents")["boss"]["artifact_count"]), "boss gets its configured artifacts")
	for id in boss_artifacts:
		assert_true(GameConfig.data("artifacts")["artifacts"].has(id), "a real artifact id")
	assert_eq(boss_artifacts.size(), _as_set(boss_artifacts).size(), "boss artifacts are distinct")
	session.finish_match(Helper.result(0))
	assert_eq(session.phase, Phase.RUN_END)
	assert_eq(session.wins, 5)
	assert_eq(session.points, 5 * 2 + 4)
	var unlock := session.unlock_result()
	assert_eq(unlock, {"kind": "piece_set", "id": "fire", "is_new": true, "set_is_new": true,
		"piece_pool_options": [{"id": "pawn_horde", "name": "Pawn Horde", "is_new": true}],
		"text": "New piece set unlocked: Fire\nNew piece pool unlocked: Pawn Horde"})
	assert_eq(session.summary()["result"], "won")
	assert_eq(session.summary()["floors_cleared"], 7)
	var meta := MetaStore.new(dir + "meta.json")
	assert_true(meta.is_piece_set_unlocked("fire"), "persists to the next run")
	assert_true(meta.is_piece_pool_option_unlocked("pawn_horde"), "persists to the next run")
	var saved: Dictionary = Helper.read_json(dir + "meta.json")
	assert_true(saved["unlocked_piece_sets"].has("fire"))
	assert_true(saved["unlocked_piece_pool_options"].has("pawn_horde"))
	var next_run := Helper.new_session(dir, 99)
	assert_true(next_run.choose_piece_set("fire", "pawn_horde")["ok"])
	assert_eq(next_run.piece_pool_option, "pawn_horde")
	assert_eq(next_run.piece_set, "fire")


func test_actions_in_the_wrong_phase_are_refused() -> void:
	var session := Helper.new_session(dir)
	var refusals := [
		session.choose_node("M1"), session.build_match_setup([]), session.finish_match(Helper.result(0)),
		session.take_reward(0), session.skip_reward(), session.buy_card(0), session.buy_piece(0),
		session.remove_card(1), session.leave_shop(), session.accept_coaching(0),
		session.decline_coaching(0), session.leave_coaching(), session.choose_artifacts([]),
		session.back_to_piece_pool_select(),
	]
	for refusal in refusals:
		assert_false(refusal["ok"])
		assert_ne(refusal["error"], "")
	assert_eq(session.phase, Phase.POOL_SELECT)
	assert_eq(session.shop_offers(), {})
	assert_eq(session.coaching_offers(), [] as Array[Dictionary])


func test_same_seed_gives_the_same_run() -> void:
	var first := Helper.started_session(dir, 1234)
	var second := Helper.started_session(dir, 1234)
	for session in [first, second]:
		Helper.play_node(session, "M1", 0)
	var first_types := first.reward_offers().map(func(c: CardData) -> String: return c.type)
	var second_types := second.reward_offers().map(func(c: CardData) -> String: return c.type)
	assert_eq(first_types, second_types)


func _as_set(items: Array) -> Dictionary:
	var d := {}
	for item in items:
		d[item] = true
	return d
