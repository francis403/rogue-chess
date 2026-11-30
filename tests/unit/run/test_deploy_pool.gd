extends GutTest
## The random deploy pool (docs/specs/random-piece-pool.md, D78–D87).

const Helper := preload("res://tests/unit/run/run_test_helper.gd")

var dir: String
var session: RunSession
var _saved_pool_cfg: Dictionary
var _saved_upgrades: Dictionary
var _saved_artifacts: Dictionary


func before_each() -> void:
	dir = Helper.temp_dir("deploy_pool")
	session = Helper.started_session(dir)
	_saved_pool_cfg = GameConfig.data("economy")["deploy_pool"].duplicate(true)
	_saved_upgrades = GameConfig.data("upgrades")["piece"].duplicate(true)
	_saved_artifacts = GameConfig.data("artifacts")["artifacts"].duplicate(true)


func after_each() -> void:
	GameConfig.data("economy")["deploy_pool"] = _saved_pool_cfg
	GameConfig.data("upgrades")["piece"] = _saved_upgrades
	GameConfig.data("artifacts")["artifacts"] = _saved_artifacts
	Helper.remove_dir(dir)


## The pool without the king.
func _drawn(run: RunSession = session) -> Array[PieceData]:
	var drawn: Array[PieceData] = []
	drawn.assign(run.deploy_pool().filter(func(p: PieceData) -> bool: return p.type != "king"))
	return drawn


## Pool members as collection indices (uids differ between sessions).
func _pool_indices(run: RunSession) -> Array[int]:
	var indices: Array[int] = []
	for piece in _drawn(run):
		indices.append(run.collection.find(piece))
	return indices


## A started session whose collection gets `extra` more pawns, then enters L1.
func _big_deck_session(seed_value: int, extra: int = 20) -> RunSession:
	var run := Helper.started_session(dir, seed_value)
	for _i in extra:
		run.collection.append(PieceData.new("pawn"))
	return run


func _trim_collection_to(run: RunSession, non_king: int) -> void:
	var others := run.collection.filter(func(p: PieceData) -> bool: return p.type != "king")
	for piece in others.slice(non_king):
		run.collection.erase(piece)


func test_pool_size_comes_from_the_config() -> void:
	assert_eq(session.pool_size(), int(_saved_pool_cfg["size"]))
	assert_eq(session.pool_size(), 8, "8 pieces + the king (D79)")
	GameConfig.data("economy")["deploy_pool"]["size"] = 0
	assert_eq(session.pool_size(), 1, "a size below 1 counts as 1")


func test_match_setup_draws_n_distinct_collection_pieces_plus_the_king() -> void:
	var run := _big_deck_session(3)
	run.choose_node("L1")
	var pool := run.deploy_pool()
	assert_eq(pool[0].type, "king", "the king always plays")
	var drawn := _drawn(run)
	assert_eq(drawn.size(), run.pool_size(), "N pieces besides the king")
	for piece in pool:
		assert_true(run.collection.has(piece), "drawn from the run's collection")
	var uids := {}
	for piece in pool:
		uids[piece.uid] = true
	assert_eq(uids.size(), pool.size(), "without replacement")


func test_the_same_seed_gives_the_same_pool() -> void:
	var first := _big_deck_session(42)
	var second := _big_deck_session(42)
	first.choose_node("L1")
	second.choose_node("L1")
	assert_eq(_pool_indices(first), _pool_indices(second))


func test_different_seeds_give_different_pools() -> void:
	var pools := {}
	for seed_value in range(1, 9):
		var run := _big_deck_session(seed_value)
		run.choose_node("L1")
		pools[str(_pool_indices(run))] = true
	assert_gt(pools.size(), 1, "the pool is random")


func test_the_pool_does_not_change_the_runs_other_rolls() -> void:
	var with_pool := Helper.started_session(dir, 7)
	var big := _big_deck_session(7)
	with_pool.choose_node("L1")
	big.choose_node("L1")
	assert_eq(with_pool.match_holes(), big.match_holes())
	assert_eq(with_pool.build_match_setup(with_pool.default_roster())["seed"], big.build_match_setup(big.default_roster())["seed"],
		"a different pool draw leaves the run RNG alone (D80)")


func test_a_collection_smaller_than_n_gives_the_whole_collection() -> void:
	_trim_collection_to(session, 5)
	session.choose_node("L1")
	assert_eq(session.deploy_pool(), session.collection, "every piece, in collection order")
	assert_lt(_drawn().size(), session.pool_size())
	assert_true(session.validate_roster(session.default_roster())["ok"])


func test_a_collection_of_exactly_n_gives_all_of_it() -> void:
	_trim_collection_to(session, session.pool_size())
	session.choose_node("L1")
	assert_eq(session.deploy_pool(), session.collection)


func test_only_pool_pieces_can_be_deployed() -> void:
	var run := _big_deck_session(5)
	run.choose_node("L1")
	var outside: PieceData = null
	for piece in run.collection:
		if not run.deploy_pool().has(piece):
			outside = piece
			break
	assert_not_null(outside, "20 extra pawns can't all fit in the pool")
	var king := run.deploy_pool()[0]
	var roster: Array[Dictionary] = [{"piece": king, "square": run.king_square()},
		{"piece": outside, "square": run.allowed_deploy_squares(outside)[0]}]
	var check := run.validate_roster(roster)
	assert_false(check["ok"])
	assert_string_contains(check["error"], "pool")
	assert_false(run.build_match_setup(roster).has("seed"), "refused, still in setup")
	assert_eq(run.phase, RunSession.Phase.MATCH_SETUP)


func test_auto_roster_uses_only_the_pool_and_keeps_deploy_costs() -> void:
	for seed_value in range(1, 6):
		var run := _big_deck_session(seed_value, 10)
		run.collection.append(PieceData.new("queen"))
		run.choose_node("L1")
		var roster := run.default_roster()
		var check := run.validate_roster(roster)
		assert_true(check["ok"], check["error"])
		var cost := 0
		for entry in roster:
			assert_true(run.deploy_pool().has(entry["piece"]), "seed %d: Auto only takes pool pieces" % seed_value)
			cost += entry["piece"].deploy_cost()
		assert_eq(check["cost"], cost, "each piece costs its own deploy cost")
		var setup := run.build_match_setup(roster)
		assert_true(setup.has("seed"), "the match then starts as before")
		assert_eq(run.phase, RunSession.Phase.MATCH)


func test_a_pool_may_lack_a_piece_type() -> void:
	var lacked := 0
	for seed_value in range(1, 21):
		var run := Helper.started_session(dir, seed_value)
		_trim_collection_to(run, 0)
		run.collection.append(PieceData.new("bishop"))
		for _i in 30:
			run.collection.append(PieceData.new("pawn"))
		run.choose_node("L1")
		if not run.deploy_pool().any(func(p: PieceData) -> bool: return p.type == "bishop"):
			lacked += 1
			var check := run.validate_roster(run.default_roster())
			assert_true(check["ok"], "a pool without bishops still sets up: %s" % check["error"])
	assert_gt(lacked, 0, "some pools have no bishop at all")


func test_outside_match_setup_the_whole_collection_counts() -> void:
	assert_eq(session.deploy_pool(), session.collection, "on the map no pool is drawn")


func test_shop_purchases_show_up_in_later_pools() -> void:
	_trim_collection_to(session, 4)
	Helper.win_and_skip(session, "L1")
	session.points = 20
	session.choose_node("L2")
	assert_true(session.buy_piece(0)["ok"])
	var bought: PieceData = session.shop_offers()["pieces"][0]["piece"]
	session.leave_shop()
	session.choose_node("L3")
	assert_true(session.deploy_pool().has(bought), "a bought piece joins the deck the pools come from")


func test_shop_offers_the_guarantee_upgrade_on_a_collection_piece() -> void:
	Helper.win_and_skip(session, "L1")
	session.choose_node("L2")
	var offers: Array = session.shop_offers()["upgrades"]
	assert_eq(offers.size(), int(GameConfig.data("economy")["shop"]["upgrade_offers"]))
	var offer: Dictionary = offers[0]
	assert_eq(offer["upgrade"], "guaranteed")
	assert_eq(offer["price"], int(GameConfig.data("upgrades")["piece"]["guaranteed"]["price"]))
	assert_eq(offer["upgrade_name"], GameConfig.data("upgrades")["piece"]["guaranteed"]["name"])
	assert_true(session.collection.has(offer["piece"]))
	assert_ne(offer["piece"].type, "king")
	assert_eq(offer["piece"].upgrade, "")
	assert_false(offer["sold"])


func test_buying_the_guarantee_keeps_the_piece_in_every_later_pool() -> void:
	for _i in 30:
		session.collection.append(PieceData.new("pawn"))
	Helper.win_and_skip(session, "L1")
	session.points = 10
	session.choose_node("L2")
	var piece: PieceData = session.shop_offers()["upgrades"][0]["piece"]
	assert_true(session.buy_upgrade(0)["ok"])
	assert_eq(piece.upgrade, "guaranteed")
	assert_true(session.is_guaranteed(piece))
	assert_eq(session.points, 10 - int(GameConfig.data("upgrades")["piece"]["guaranteed"]["price"]))
	assert_false(session.buy_upgrade(0)["ok"], "sold")
	session.leave_shop()
	for node_id in ["L3", "L4"]:
		session.choose_node(node_id)
		assert_true(session.deploy_pool().has(piece), "%s: guaranteed while the upgrade is held" % node_id)
		session.build_match_setup(session.default_roster())
		session.finish_match(Helper.result(0))
		session.skip_reward()


func test_guaranteed_pieces_are_in_the_pool_for_every_seed() -> void:
	for seed_value in range(1, 16):
		var run := _big_deck_session(seed_value, 30)
		var knight := Helper.find_piece(run, "knight")
		knight.upgrade = "guaranteed"
		run.choose_node("L1")
		assert_true(run.deploy_pool().has(knight), "seed %d" % seed_value)
		assert_eq(_drawn(run).size(), run.pool_size(), "the guarantee takes one of the N places")


func test_more_guaranteed_pieces_than_n_are_all_in_the_pool() -> void:
	for _i in 20:
		session.collection.append(PieceData.new("pawn", "standard", "guaranteed"))
	session.choose_node("L1")
	var guaranteed := session.collection.filter(func(p: PieceData) -> bool: return p.upgrade == "guaranteed")
	for piece in guaranteed:
		assert_true(session.deploy_pool().has(piece))
	assert_eq(_drawn().size(), guaranteed.size(), "only the guaranteed ones, past N")


func test_shop_never_offers_the_guarantee_on_a_pawn() -> void:
	var offered_types := {}
	for seed_value in range(1, 31):
		var run := _big_deck_session(seed_value)
		Helper.win_and_skip(run, "L1")
		run.choose_node("L2")
		var offers: Array = run.shop_offers()["upgrades"]
		assert_eq(offers.size(), 1, "seed %d: a non-pawn is always available" % seed_value)
		assert_ne(offers[0]["piece"].type, "pawn", "seed %d" % seed_value)
		offered_types[offers[0]["piece"].type] = true
	for piece_type in ["queen", "rook", "bishop", "knight"]:
		assert_true(offered_types.has(piece_type), "%s can be called up" % piece_type)


func test_a_deck_of_only_pawns_gets_no_guarantee_offer() -> void:
	session.collection = session.collection.filter(func(p: PieceData) -> bool: return p.type in ["king", "pawn"])
	Helper.win_and_skip(session, "L1")
	session.choose_node("L2")
	assert_eq(session.shop_offers()["upgrades"], [])


func test_deep_bench_adds_three_pieces_to_every_pool() -> void:
	var base := session.pool_size()
	session.artifacts.append("deep_bench")
	assert_eq(session.pool_size(), base + 3)
	session.choose_node("L1")
	assert_eq(_drawn().size(), base + 3, "11 pieces + the king")


func test_deep_bench_is_sold_in_the_shop() -> void:
	Helper.win_and_skip(session, "L1")
	session.choose_node("L2")
	var offers: Array = session.shop_offers()["artifacts"]
	var index := offers.find_custom(func(o: Dictionary) -> bool: return o["id"] == "deep_bench")
	assert_ne(index, -1)
	assert_eq(offers[index]["price"], int(GameConfig.data("economy")["shop"]["artifact_prices"]["deep_bench"]))
	session.points = 10
	var base := session.pool_size()
	assert_true(session.buy_artifact(index)["ok"])
	assert_has(session.artifacts, "deep_bench")
	assert_eq(session.pool_size(), base + 3)
	session.leave_shop()
	session.choose_node("L3")
	assert_eq(_drawn().size(), base + 3, "later pools are bigger")


func test_buy_upgrade_refusals() -> void:
	assert_false(session.buy_upgrade(0)["ok"], "not in a shop")
	Helper.win_and_skip(session, "L1")
	session.choose_node("L2")
	session.points = 0
	assert_string_contains(session.buy_upgrade(0)["error"], "Not enough points")
	session.points = 10
	assert_false(session.buy_upgrade(5)["ok"], "bad index")
	session.shop_offers()["upgrades"][0]["piece"].upgrade = "shield"
	assert_string_contains(session.buy_upgrade(0)["error"], "already has an upgrade")


func test_coaching_never_offers_the_shop_only_guarantee() -> void:
	for seed_value in range(1, 11):
		var run := Helper.started_session(dir, seed_value)
		Helper.win_and_skip(run, "R1")
		Helper.win_and_skip(run, "R2")
		run.choose_node("R3")
		for offer in run.coaching_offers():
			assert_ne(offer["upgrade"], "guaranteed", "seed %d" % seed_value)


func _enter_coaching() -> void:
	Helper.win_and_skip(session, "R1")
	Helper.win_and_skip(session, "R2")
	session.choose_node("R3")


func test_coaching_removes_a_piece_from_the_deck() -> void:
	_enter_coaching()
	var removal := session.coaching_removal()
	assert_eq(removal["price"], int(GameConfig.data("economy")["coaching"]["piece_remove_price"]))
	assert_eq(removal["removes_left"], int(GameConfig.data("economy")["coaching"]["piece_removes_per_visit"]))
	var queen := Helper.find_piece(session, "queen")
	var points_before := session.points
	var size_before := session.collection.size()
	assert_true(session.remove_piece(queen.uid)["ok"])
	assert_false(session.collection.has(queen))
	assert_eq(session.collection.size(), size_before - 1)
	assert_eq(session.points, points_before - removal["price"])
	assert_eq(session.coaching_removal()["removes_left"], removal["removes_left"] - 1)
	session.leave_coaching()
	for _i in 3:
		session.choose_node(session.available_nodes()[0])
		if session.phase != RunSession.Phase.MATCH_SETUP:
			break
		assert_false(session.deploy_pool().has(queen), "a removed piece is never drawn again")
		assert_false(session.deploy_pool().any(func(p: PieceData) -> bool: return p.type == "queen"), "the only queen is gone")
		session.build_match_setup(session.default_roster())
		session.finish_match(Helper.result(0))
		session.skip_reward()


func test_coaching_removal_refusals() -> void:
	assert_false(session.remove_piece(Helper.find_piece(session, "pawn").uid)["ok"], "not in coaching")
	_enter_coaching()
	session.points = 10
	assert_string_contains(session.remove_piece(Helper.find_piece(session, "king").uid)["error"], "king")
	assert_string_contains(session.remove_piece(999999)["error"], "not in your collection")
	session.points = 0
	assert_string_contains(session.remove_piece(Helper.find_piece(session, "pawn").uid)["error"], "Not enough points")
	session.points = 10
	assert_true(session.remove_piece(Helper.find_piece(session, "pawn").uid)["ok"])
	assert_string_contains(session.remove_piece(Helper.find_piece(session, "pawn").uid)["error"], "No piece removals left")


func test_coaching_removal_keeps_the_minimum() -> void:
	_trim_collection_to(session, int(_saved_pool_cfg["min_pieces"]))
	_enter_coaching()
	session.points = 10
	var piece: PieceData = session.collection.filter(func(p: PieceData) -> bool: return p.type != "king")[0]
	var result := session.remove_piece(piece.uid)
	assert_false(result["ok"])
	assert_string_contains(result["error"], "fewer than %d" % int(_saved_pool_cfg["min_pieces"]))


func test_removing_a_coached_piece_closes_its_open_offer() -> void:
	_enter_coaching()
	session.points = 10
	var index := -1
	for i in session.coaching_offers().size():
		if session.coaching_offers()[i]["kind"] == "piece":
			index = i
			break
	var piece: PieceData = session.coaching_offers()[index]["item"]
	assert_true(session.remove_piece(piece.uid)["ok"])
	assert_eq(session.coaching_offers()[index]["state"], "declined")
	assert_false(session.accept_coaching(index)["ok"], "can't upgrade a removed piece")


func test_draw_weight_defaults_to_uniform() -> void:
	for piece in session.collection:
		assert_eq(session.draw_weight(piece), 1.0, piece.type)
	var shielded := Helper.find_piece(session, "rook")
	shielded.upgrade = "shield"
	assert_eq(session.draw_weight(shielded), 1.0, "upgrades without a draw_weight change nothing")


func test_draw_weight_combines_upgrades_and_artifacts() -> void:
	GameConfig.data("upgrades")["piece"]["shield"]["draw_weight"] = 2.0
	GameConfig.data("artifacts")["artifacts"]["extra_energy"]["draw_weights"] = {"rook": 3.0}
	var rook := Helper.find_piece(session, "rook")
	rook.upgrade = "shield"
	assert_eq(session.draw_weight(rook), 2.0, "upgrade only")
	session.artifacts.append("extra_energy")
	assert_eq(session.draw_weight(rook), 6.0, "upgrade x artifact")
	assert_eq(session.draw_weight(Helper.find_piece(session, "bishop")), 1.0, "other types untouched")


func test_heavy_weights_are_drawn_first_and_zero_weights_never() -> void:
	GameConfig.data("artifacts")["artifacts"]["extra_energy"]["draw_weights"] = {"knight": 1000000.0, "queen": 0.0}
	for seed_value in range(1, 11):
		var run := _big_deck_session(seed_value, 30)
		run.artifacts.append("extra_energy")
		run.choose_node("L1")
		var pool := run.deploy_pool()
		for knight in run.collection.filter(func(p: PieceData) -> bool: return p.type == "knight"):
			assert_true(pool.has(knight), "seed %d: a heavy weight makes the knights near-certain" % seed_value)
		assert_false(pool.any(func(p: PieceData) -> bool: return p.type == "queen"), "seed %d: weight 0 is never drawn" % seed_value)


func test_a_real_pool_run_logs_the_roster_upgrade_and_removal() -> void:
	for _i in 10:
		session.collection.append(PieceData.new("pawn"))
	session.choose_node("M1")
	var pool := session.deploy_pool()
	session.build_match_setup(session.default_roster())
	session.finish_match(Helper.result(0))
	session.skip_reward()
	session.choose_node("L2")
	session.points = 20
	assert_true(session.buy_upgrade(0)["ok"])
	session.leave_shop()
	Helper.win_and_skip(session, "L3")
	session.choose_node("L4")
	session.build_match_setup(session.default_roster())
	session.finish_match(Helper.result(1))
	var files := DirAccess.get_files_at(dir + "logs/")
	var run_file := ""
	for file_name in files:
		if file_name.begins_with("run_"):
			run_file = dir + "logs/" + file_name
	var run_log: Dictionary = Helper.read_json(run_file)
	var pool_uids := pool.map(func(p: PieceData) -> int: return p.uid)
	for entry: Dictionary in run_log["matches"][0]["roster"]:
		assert_true(pool_uids.has(int(entry["uid"])), "the logged roster holds only pool pieces")
	var kinds: Array = run_log["events"].map(func(e: Dictionary) -> String: return e["kind"])
	assert_true(kinds.has("purchase_upgrade"), str(kinds))
	var upgrade_event: Dictionary = run_log["events"][kinds.find("purchase_upgrade")]
	assert_eq(upgrade_event["piece"]["upgrade"], "guaranteed")


func test_coaching_removal_is_logged() -> void:
	_enter_coaching()
	session.points = 10
	var queen := Helper.find_piece(session, "queen")
	session.remove_piece(queen.uid)
	session.leave_coaching()
	Helper.play_node(session, "R4", 1)
	var run_file := ""
	for file_name in DirAccess.get_files_at(dir + "logs/"):
		if file_name.begins_with("run_"):
			run_file = dir + "logs/" + file_name
	var events: Array = Helper.read_json(run_file)["events"]
	var removed := events.filter(func(e: Dictionary) -> bool: return e["kind"] == "remove_piece")
	assert_eq(removed.size(), 1)
	assert_eq(removed[0]["piece"]["type"], "queen")
	assert_eq(int(removed[0]["price"]), int(GameConfig.data("economy")["coaching"]["piece_remove_price"]))

