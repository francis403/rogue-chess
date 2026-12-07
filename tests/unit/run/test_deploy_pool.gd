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


## A started session whose collection gets `extra` more pawns, then enters M1.
func _big_deck_session(seed_value: int, extra: int = 20) -> RunSession:
	var run := Helper.started_session(dir, seed_value)
	for _i in extra:
		run.collection.append(PieceData.new("pawn"))
	return run


func _trim_collection_to(run: RunSession, non_king: int) -> void:
	var others := run.collection.filter(func(p: PieceData) -> bool: return p.type != "king")
	for piece in others.slice(non_king):
		run.collection.erase(piece)


func test_match_setup_draws_n_distinct_collection_pieces_plus_the_king() -> void:
	var run := _big_deck_session(3)
	run.choose_node("M1")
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
	first.choose_node("M1")
	second.choose_node("M1")
	assert_eq(_pool_indices(first), _pool_indices(second))


func test_only_pool_pieces_can_be_deployed() -> void:
	var run := _big_deck_session(5)
	run.choose_node("M1")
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


func test_buying_the_guarantee_keeps_the_piece_in_every_later_pool() -> void:
	for _i in 30:
		session.collection.append(PieceData.new("pawn"))
	Helper.win_and_skip(session, "M1")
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


func test_deep_bench_adds_three_pieces_to_every_pool() -> void:
	var base := session.pool_size()
	session.artifacts.append("deep_bench")
	assert_eq(session.pool_size(), base + 3)
	session.choose_node("M1")
	assert_eq(_drawn().size(), base + 3, "11 pieces + the king")


func _enter_coaching() -> void:
	Helper.win_and_skip(session, "M1")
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


func test_coaching_removal_keeps_the_minimum() -> void:
	_trim_collection_to(session, int(_saved_pool_cfg["min_pieces"]))
	_enter_coaching()
	session.points = 10
	var piece: PieceData = session.collection.filter(func(p: PieceData) -> bool: return p.type != "king")[0]
	var result := session.remove_piece(piece.uid)
	assert_false(result["ok"])
	assert_string_contains(result["error"], "fewer than %d" % int(_saved_pool_cfg["min_pieces"]))
