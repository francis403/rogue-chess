extends GutTest
## Medieval piece pool option on the run side (docs/specs/medieval-pieces.md M2, M10, M12, M13;
## D101, D113, D117–D121). The match-side rules (added Mark / Sap cards, ...) are ChessMatch's.

const Helper := preload("res://tests/unit/run/run_test_helper.gd")
const Phase := RunSession.Phase
const MEDIEVAL_CARDS: Array[String] = ["seer", "jester", "bounty_hunter", "cat", "rock", "sapper"]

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


# --- Option and unlocks (D101, D99) -------------------------------------------------

func test_medieval_is_unlocked_by_default() -> void:
	var run := Helper.new_session(dir)
	var option: Dictionary = run.available_piece_pool_options().filter(func(o: Dictionary) -> bool: return o["id"] == "medieval")[0]
	assert_eq(option["name"], "Medieval")
	assert_false(option["locked"])
	assert_eq(option["deck_size"], 8)
	assert_eq(option["pawn_ranks"], [int(GameConfig.value("match", "pawn_rank"))] as Array[int], "as Default (M12)")


func test_old_save_without_medieval_still_unlocks_it() -> void:
	_write_meta({"unlocked_piece_sets": ["standard", "fire"], "unlocked_artifacts": [], "unlocked_piece_pool_options": ["default", "pawn_horde"]})
	var meta := MetaStore.new(dir + "meta.json")
	assert_true(meta.is_piece_pool_option_unlocked("medieval"), "defaults are merged in (D99, D101)")
	assert_true(meta.is_piece_pool_option_unlocked("pawn_horde"), "the save is kept")
	_write_meta({"unlocked_piece_sets": ["standard"], "unlocked_artifacts": []})
	assert_true(MetaStore.new(dir + "meta.json").is_piece_pool_option_unlocked("medieval"), "a save from before piece pools")
	assert_true(Helper.new_session(dir).choose_piece_pool_option("medieval")["ok"])


# --- Collection and deck (M2, M12) --------------------------------------------------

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


# --- Shop upgrades (M10, D117) -------------------------------------------------------

func test_upgrades_for_honours_only_for_and_not_for() -> void:
	var run := _medieval_session()
	var pool: Array = GameConfig.data("economy")["shop"]["upgrade_pool"]
	var expected := {
		"bounty_hunter": ["guaranteed", "extra_mark"],
		"sapper": ["guaranteed", "extra_sap"],
		"pawn": [],
		"seer": ["guaranteed"], "jester": ["guaranteed"], "cat": ["guaranteed"], "rock": ["guaranteed"],
		"knight": ["guaranteed"], "queen": ["guaranteed"],
	}
	for piece_type: String in expected:
		assert_eq(run._upgrades_for(PieceData.new(piece_type), pool), expected[piece_type], piece_type)


func test_shop_upgrade_offers_only_go_on_the_right_type() -> void:
	var seen := {}
	for seed_value in range(1, 41):
		var run := _in_shop(_medieval_session("standard", seed_value))
		var offers: Array = run.shop_offers()["upgrades"]
		assert_eq(offers.size(), 1, "seed %d: the Medieval collection always has a candidate" % seed_value)
		var offer: Dictionary = offers[0]
		var piece: PieceData = offer["piece"]
		assert_true(run.collection.has(piece))
		assert_eq(piece.upgrade, "")
		assert_false(piece.type in ["king", "pawn"], "seed %d: %s" % [seed_value, piece.type])
		match offer["upgrade"]:
			"extra_mark":
				assert_eq(piece.type, "bounty_hunter", "seed %d" % seed_value)
			"extra_sap":
				assert_eq(piece.type, "sapper", "seed %d" % seed_value)
			_:
				assert_eq(offer["upgrade"], "guaranteed", "seed %d" % seed_value)
		seen[offer["upgrade"]] = true
	assert_true(seen.has("guaranteed"), "Called Up is offered")


func test_a_lone_hunter_or_sapper_gets_its_card_upgrade_or_called_up() -> void:
	var cases := {"bounty_hunter": "extra_mark", "sapper": "extra_sap"}
	for piece_type: String in cases:
		var seen := {}
		for seed_value in range(1, 21):
			var run := _medieval_session("standard", seed_value)
			run.collection = run.collection.filter(func(p: PieceData) -> bool: return p.type in ["king", "pawn", piece_type])
			_in_shop(run)
			var offer: Dictionary = run.shop_offers()["upgrades"][0]
			assert_eq(offer["piece"].type, piece_type, "only it can take an upgrade")
			assert_true(offer["upgrade"] in ["guaranteed", cases[piece_type]], "%s seed %d: %s" % [piece_type, seed_value, offer["upgrade"]])
			seen[offer["upgrade"]] = true
		assert_true(seen.has(cases[piece_type]), "%s: %s is offered" % [piece_type, cases[piece_type]])
		assert_true(seen.has("guaranteed"), "%s: Called Up is offered" % piece_type)


func test_pawns_only_get_no_upgrade_offer() -> void:
	var run := _medieval_session()
	run.collection = run.collection.filter(func(p: PieceData) -> bool: return p.type in ["king", "pawn"])
	_in_shop(run)
	assert_eq(run.shop_offers()["upgrades"], [])


func test_buying_plus_one_mark_fills_the_single_slot() -> void:
	GameConfig.data("economy")["shop"]["upgrade_pool"] = ["extra_mark"]
	Helper.set_pool_size(99)
	var run := _in_shop(_medieval_session())
	var offer: Dictionary = run.shop_offers()["upgrades"][0]
	var hunter: PieceData = offer["piece"]
	assert_eq(hunter.type, "bounty_hunter")
	assert_eq(offer["upgrade_name"], "+1 Mark card")
	var price := int(GameConfig.data("upgrades")["piece"]["extra_mark"]["price"])
	assert_eq(offer["price"], price)
	assert_eq(price, 3)
	run.points = 10
	assert_true(run.buy_upgrade(0)["ok"])
	assert_eq(hunter.upgrade, "extra_mark")
	assert_eq(run.points, 10 - price)
	assert_false(run.buy_upgrade(0)["ok"], "sold")
	assert_eq(run.points, 10 - price)
	run.leave_shop()
	run.choose_node("L3")
	var setup := run.build_match_setup([{"piece": Helper.find_piece(run, "king"), "square": run.king_square()},
		{"piece": hunter, "square": Vector2i(0, int(GameConfig.value("match", "piece_rank")))}])
	var deployed: Array = setup["player"]["roster"].filter(func(e: Dictionary) -> bool: return e["piece"].uid == hunter.uid)
	assert_eq(deployed[0]["piece"].upgrade, "extra_mark", "the match gets the upgrade (ChessMatch adds the cards, M7)")
	assert_eq(_types(setup["player"]["deck"]), _types(run.deck), "the run deck is never changed (D113)")


func test_plus_one_sap_is_refused_on_an_upgraded_piece() -> void:
	GameConfig.data("economy")["shop"]["upgrade_pool"] = ["extra_sap"]
	var run := _in_shop(_medieval_session())
	var sapper: PieceData = run.shop_offers()["upgrades"][0]["piece"]
	assert_eq(sapper.type, "sapper")
	run.points = 10
	sapper.upgrade = "shield"
	var result := run.buy_upgrade(0)
	assert_false(result["ok"])
	assert_eq(result["error"], "This piece already has an upgrade")
	assert_eq(sapper.upgrade, "shield")
	assert_eq(run.points, 10)


func test_coaching_never_offers_shop_only_upgrades() -> void:
	for seed_value in range(1, 16):
		var run := _medieval_session("standard", seed_value)
		Helper.win_and_skip(run, "M1")
		Helper.win_and_skip(run, "R2")
		run.choose_node("R3")
		assert_eq(run.phase, Phase.COACHING)
		for offer in run.coaching_offers():
			assert_false(offer["upgrade"] in ["guaranteed", "extra_mark", "extra_sap"], "seed %d: %s" % [seed_value, offer["upgrade"]])


# --- Card pools (D118) ---------------------------------------------------------------

func _reward_types(run: RunSession) -> Array[String]:
	Helper.play_node(run, "M1", 0)
	return _types(run.reward_offers())


func _shop_card_types(run: RunSession) -> Array[String]:
	_in_shop(run)
	var cards: Array = run.shop_offers()["cards"].map(func(o: Dictionary) -> CardData: return o["card"])
	return _types(cards)


func _expected_pool(base: Array, with_extra: bool) -> Array[String]:
	var pool: Array[String] = []
	pool.assign(base)
	if with_extra:
		pool.append_array(MEDIEVAL_CARDS)
	pool.sort()
	return pool


func _sorted(types: Array[String]) -> Array[String]:
	types.sort()
	return types


## D128: rewards only offer move cards of piece types the run owns (plus Move).
func _owned_base(types: Array) -> Array:
	return GameConfig.value("economy", "reward_card_pool").filter(func(t: String) -> bool: return t == "move" or types.has(t))


func test_reward_pool_adds_the_medieval_cards_in_medieval_runs_only() -> void:
	GameConfig.data("economy")["reward_choices"] = 99
	var base: Array = GameConfig.value("economy", "reward_card_pool")
	assert_eq(_sorted(_reward_types(_medieval_session())), _expected_pool(_owned_base(["pawn"]), true), "every offer is distinct (D51); no knight, bishop, rook or queen (D128)")
	assert_eq(_sorted(_reward_types(Helper.started_session(dir))), _expected_pool(base, false), "Default owns every base type")


func test_reward_offers_only_cards_of_owned_piece_types() -> void:
	GameConfig.data("economy")["reward_choices"] = 99
	for seed_value in 5:
		var run := _medieval_session("standard", seed_value)
		for card_type in _reward_types(run):
			var owned := run.collection.any(func(p: PieceData) -> bool: return p.type == card_type)
			assert_true(card_type == "move" or owned, "seed %d: %s" % [seed_value, card_type])


func test_a_piece_gained_during_the_run_adds_its_card_to_rewards() -> void:
	GameConfig.data("economy")["reward_choices"] = 99
	var run := _medieval_session()
	run.collection.append(PieceData.new("queen"))
	assert_true(_reward_types(run).has("queen"))


func test_shop_card_pool_adds_the_medieval_cards_in_medieval_runs_only() -> void:
	GameConfig.data("economy")["shop"]["card_offers"] = 99
	var base: Array = GameConfig.data("economy")["shop"]["card_pool"]
	assert_eq(_sorted(_shop_card_types(_medieval_session())), _expected_pool(base, true), "every offer is distinct (D51)")
	assert_eq(_sorted(_shop_card_types(Helper.started_session(dir))), _expected_pool(base, false), "Default is unchanged")
	for offer: Dictionary in _in_shop(_medieval_session("standard", 2)).shop_offers()["cards"]:
		var rarity := "rare" if offer["card"].is_rare() else "normal"
		assert_eq(offer["price"], int(GameConfig.data("economy")["shop"]["card_prices"][rarity]), offer["card"].type)


func test_pawn_horde_rewards_offer_only_pawn_and_move() -> void:
	MetaStore.new(dir + "meta.json").unlock_piece_pool_option("pawn_horde")
	GameConfig.data("economy")["reward_choices"] = 99
	var run := Helper.new_session(dir)
	run.choose_piece_set("standard", "pawn_horde")
	if run.phase == Phase.ARTIFACT_SELECT:
		run.choose_artifacts([])
	assert_eq(_sorted(_reward_types(run)), _expected_pool(_owned_base(["pawn"]), false), "only Pawn and Move (D128)")


func test_mark_and_sap_are_never_offered() -> void:
	GameConfig.data("economy")["reward_choices"] = 99
	GameConfig.data("economy")["shop"]["card_offers"] = 99
	for types in [_reward_types(_medieval_session()), _shop_card_types(_medieval_session())]:
		assert_false(types.has("mark"), "D115")
		assert_false(types.has("sap"), "D115")


# --- Opponent (M13, D120, D121) ------------------------------------------------------

func test_floor_four_nodes_meet_lord_brannoc() -> void:
	var map := MapGraph.new()
	assert_eq(map.nodes_on_floor(4), ["L4", "M4", "R4"] as Array[String])
	for id in map.nodes_on_floor(4):
		assert_eq(map.node(id)["opponent"], "medieval", id)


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
