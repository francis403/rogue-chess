extends GutTest

const Helper := preload("res://tests/unit/run/run_test_helper.gd")

var dir: String
var session: RunSession
var _saved_easy: Dictionary
var _saved_pool_size: int


func before_each() -> void:
	dir = Helper.temp_dir("roster")
	session = Helper.started_session(dir)
	_saved_easy = GameConfig.data("opponents")["easy"].duplicate()
	_saved_pool_size = int(GameConfig.data("economy")["deploy_pool"]["size"])


func after_each() -> void:
	GameConfig.data("opponents")["easy"] = _saved_easy
	Helper.set_pool_size(_saved_pool_size)
	Helper.remove_dir(dir)


func _pieces_of(piece_type: String) -> Array[PieceData]:
	var found: Array[PieceData] = []
	for piece in session.collection:
		if piece.type == piece_type:
			found.append(piece)
	return found


## Each piece on the first free square it may start on (king c1, pawns rank 2, others rank 1).
func _roster(pieces: Array, run: RunSession = session) -> Array[Dictionary]:
	var roster: Array[Dictionary] = []
	var taken: Array[Vector2i] = []
	for piece: PieceData in pieces:
		for square in run.allowed_deploy_squares(piece):
			if not taken.has(square):
				taken.append(square)
				roster.append({"piece": piece, "square": square})
				break
	return roster


func _error(roster: Array[Dictionary]) -> String:
	return session.validate_roster(roster)["error"]


func _with_king(entries: Array[Dictionary]) -> Array[Dictionary]:
	var roster: Array[Dictionary] = [{"piece": _king(), "square": session.king_square()}]
	roster.append_array(entries)
	return roster


func _assert_auto_valid(run: RunSession, label: String) -> Array[Dictionary]:
	var roster := run.default_roster()
	var check := run.validate_roster(roster)
	assert_true(check["ok"], "%s: %s" % [label, check["error"]])
	return roster


func _king() -> PieceData:
	return _pieces_of("king")[0]


func test_default_roster_is_valid_and_includes_the_king() -> void:
	var roster := session.default_roster()
	var check := session.validate_roster(roster)
	assert_true(check["ok"], check["error"])
	assert_lte(check["cost"], 12)
	assert_true(roster.any(func(e: Dictionary) -> bool: return e["piece"].type == "king"))
	var pawn_files := roster.filter(func(e: Dictionary) -> bool: return e["piece"].type == "pawn").map(func(e: Dictionary) -> int: return e["square"].x)
	pawn_files.sort()
	assert_eq(pawn_files, [0, 1, 2, 3, 4, 5], "a full pawn wall closes every file (no open-file king snipe)")


func test_default_roster_puts_pawns_in_front() -> void:
	for entry in session.default_roster():
		var expected_row := 1 if entry["piece"].type == "pawn" else 0
		assert_eq(entry["square"].y, expected_row, entry["piece"].type)


func test_default_roster_valid_for_fire_with_free_pawns() -> void:
	var meta := MetaStore.new(dir + "meta.json")
	meta.unlock_piece_set("fire")
	var fire := RunSession.new(5, meta, RunLogger.new(dir + "logs/"))
	fire.choose_piece_set("fire")
	var roster := fire.default_roster()
	var check := fire.validate_roster(roster)
	assert_true(check["ok"], check["error"])
	assert_lte(roster.size(), 12, "fits on the two back ranks")


func test_default_roster_prefers_upgraded_pieces_at_equal_cost() -> void:
	var rooks := _pieces_of("rook")
	rooks[1].upgrade = "shield"
	session.collection.erase(_pieces_of("queen")[0])
	var picked := session.default_roster().map(func(e: Dictionary) -> PieceData: return e["piece"])
	assert_true(picked.has(rooks[1]))


func test_budget_exactly_twelve_is_valid() -> void:
	var pieces: Array[PieceData] = [_king(), _pieces_of("rook")[0], _pieces_of("knight")[0], _pieces_of("bishop")[0], _pieces_of("pawn")[0]]
	assert_true(session.validate_roster(_roster(pieces))["ok"])


func test_over_budget_is_refused() -> void:
	var pieces: Array[PieceData] = [_king(), _pieces_of("queen")[0], _pieces_of("rook")[0]]
	var check := session.validate_roster(_roster(pieces))
	assert_false(check["ok"])
	assert_string_contains(check["error"], "budget")


func test_deploy_upgrade_lowers_the_cost_by_one() -> void:
	var queen := _pieces_of("queen")[0]
	var pieces: Array[PieceData] = [_king(), queen, _pieces_of("bishop")[0], _pieces_of("pawn")[0], _pieces_of("pawn")[1]]
	assert_false(session.validate_roster(_roster(pieces))["ok"], "8 + 3 + 1 + 1 = 13")
	queen.upgrade = "deploy"
	assert_eq(session.validate_roster(_roster(pieces))["cost"], 12)


func test_fire_values_are_one_lower() -> void:
	var meta := MetaStore.new(dir + "meta.json")
	meta.unlock_piece_set("fire")
	var fire := RunSession.new(5, meta, RunLogger.new(dir + "logs/"))
	fire.choose_piece_set("fire")
	var pieces: Array[PieceData] = []
	var types := ["king", "queen", "rook", "pawn", "pawn"]
	for piece in fire.collection:
		if types.has(piece.type):
			types.erase(piece.type)
			pieces.append(piece)
	assert_eq(fire.validate_roster(_roster(pieces, fire))["cost"], 7 + 4 + 0 + 0)


func test_king_is_required_and_free() -> void:
	var without_king: Array[PieceData] = [_pieces_of("pawn")[0]]
	assert_false(session.validate_roster(_roster(without_king))["ok"])
	var only_king: Array[PieceData] = [_king()]
	assert_eq(session.validate_roster(_roster(only_king))["cost"], 0)


func test_squares_must_be_unique_and_in_the_back_two_rows() -> void:
	var king := _king()
	var pawn := _pieces_of("pawn")[0]
	var bad_squares := [Vector2i(0, 2), Vector2i(6, 0), Vector2i(-1, 1), Vector2i(0, 5)]
	for square in bad_squares:
		var roster: Array[Dictionary] = [{"piece": king, "square": Vector2i(2, 0)}, {"piece": pawn, "square": square}]
		assert_eq(_error(roster), "Pawns can only start on rank 2", str(square))
	var shared: Array[Dictionary] = [{"piece": king, "square": Vector2i(2, 0)}, {"piece": pawn, "square": Vector2i(1, 1)},
		{"piece": _pieces_of("pawn")[1], "square": Vector2i(1, 1)}]
	assert_eq(_error(shared), "Two pieces on square b2")
	var corner: Array[Dictionary] = [{"piece": king, "square": Vector2i(2, 0)}, {"piece": pawn, "square": Vector2i(5, 1)}]
	assert_true(session.validate_roster(corner)["ok"])


func test_pieces_must_come_from_the_collection_once() -> void:
	var king := _king()
	var stranger: Array[Dictionary] = [{"piece": king, "square": Vector2i(2, 0)}, {"piece": PieceData.new("pawn"), "square": Vector2i(1, 1)}]
	assert_false(session.validate_roster(stranger)["ok"])
	var twice: Array[Dictionary] = [{"piece": king, "square": Vector2i(2, 0)}, {"piece": king, "square": Vector2i(3, 0)}]
	assert_false(session.validate_roster(twice)["ok"])


func test_malformed_entries_are_refused() -> void:
	assert_false(session.validate_roster([])["ok"])
	assert_false(session.validate_roster([{"piece": _king()}])["ok"])
	assert_false(session.validate_roster([{"piece": "king", "square": Vector2i.ZERO}])["ok"])
	assert_false(session.validate_roster([{"piece": _king(), "square": [0, 0]}])["ok"])
	assert_false(session.validate_roster([42])["ok"])


func test_build_match_setup_shape() -> void:
	session.choose_node("L1")
	var roster := session.default_roster()
	var setup := session.build_match_setup(roster)
	assert_eq(session.phase, RunSession.Phase.MATCH)
	assert_true(setup["seed"] is int)
	var player: Dictionary = setup["player"]
	assert_eq(player["roster"].size(), roster.size())
	for i in roster.size():
		var entry: Dictionary = player["roster"][i]
		assert_true(entry["piece"] is PieceData)
		assert_eq(entry["piece"].uid, roster[i]["piece"].uid)
		assert_ne(entry["piece"], roster[i]["piece"], "a copy, the match can't change the collection")
		assert_eq(entry["square"], roster[i]["square"])
	assert_eq(player["deck"].size(), session.deck.size())
	assert_true(player["deck"][0] is CardData)
	assert_eq(player["artifacts"], [] as Array[String])


func test_build_match_setup_opponent() -> void:
	session.choose_node("L1")
	var opponent: Dictionary = session.build_match_setup(session.default_roster())["opponent"]
	var cfg: Dictionary = GameConfig.data("opponents")["easy"]
	assert_eq(opponent["id"], "easy")
	assert_eq(opponent["name"], cfg["name"])
	assert_eq(opponent["difficulty"], cfg["difficulty"])
	assert_eq(opponent["search_depth"], 1)
	assert_almost_eq(opponent["random_chance"], 0.30, 0.0001)
	assert_eq(opponent["roster"].size(), cfg["pieces"].size())
	for i in cfg["pieces"].size():
		var entry: Dictionary = opponent["roster"][i]
		assert_eq(entry["piece"].type, cfg["pieces"][i]["type"])
		assert_eq(entry["piece"].piece_set, "standard")
		assert_eq(entry["square"], Vector2i(int(cfg["pieces"][i]["square"][0]), int(cfg["pieces"][i]["square"][1])))
		assert_between(entry["square"].y, 4, 5)
	assert_eq(opponent["deck"].map(func(c: CardData) -> String: return c.type), cfg["deck"])
	assert_eq(opponent["artifacts"], [] as Array[String], "easy has no artifacts")


func test_build_match_setup_passes_the_run_artifacts() -> void:
	var meta := MetaStore.new(dir + "meta.json")
	meta.unlock_random_artifact(RandomNumberGenerator.new())
	var with_artifact := RunSession.new(3, meta, RunLogger.new(dir + "logs/"))
	with_artifact.choose_piece_set("standard")
	with_artifact.choose_artifacts([meta.unlocked_artifacts[0]])
	with_artifact.choose_node("M1")
	var setup := with_artifact.build_match_setup(with_artifact.default_roster())
	assert_eq(setup["player"]["artifacts"], [meta.unlocked_artifacts[0]] as Array[String])


func test_invalid_roster_keeps_match_setup_phase() -> void:
	session.choose_node("L1")
	var setup := session.build_match_setup([])
	assert_false(setup["ok"])
	assert_eq(session.phase, RunSession.Phase.MATCH_SETUP)


func test_roster_can_change_between_matches_and_upgrades_stay() -> void:
	Helper.set_pool_size(100)  # deploys chosen pieces; after_each restores it
	var knight := _pieces_of("knight")[0]
	knight.upgrade = "range"
	session.choose_node("L1")
	var first: Array[PieceData] = [_king(), knight]
	var setup := session.build_match_setup(_roster(first))
	assert_eq(setup["player"]["roster"][1]["piece"].upgrade, "range")
	session.finish_match(Helper.result(0))
	session.skip_reward()
	session.choose_node("M2")
	var second: Array[PieceData] = [_king(), _pieces_of("rook")[0]]
	assert_eq(session.build_match_setup(_roster(second))["player"]["roster"].size(), 2)
	assert_eq(knight.upgrade, "range")


func test_used_shield_is_removed_after_the_match() -> void:
	var rook := _pieces_of("rook")[0]
	var bishop := _pieces_of("bishop")[0]
	rook.upgrade = "shield"
	bishop.upgrade = "shield"
	session.choose_node("L1")
	session.build_match_setup(session.default_roster())
	session.finish_match(Helper.result(0, [rook.uid]))
	assert_eq(rook.upgrade, "", "used shield is gone for good")
	assert_eq(bishop.upgrade, "shield", "unused shield stays")


func test_shield_list_never_removes_other_upgrades() -> void:
	var knight := _pieces_of("knight")[0]
	knight.upgrade = "range"
	session.choose_node("L1")
	session.build_match_setup(session.default_roster())
	session.finish_match(Helper.result(0, [knight.uid, 999999]))
	assert_eq(knight.upgrade, "range")


func test_shield_removed_on_a_loss_too() -> void:
	var rook := _pieces_of("rook")[0]
	rook.upgrade = "shield"
	session.choose_node("L1")
	session.build_match_setup(session.default_roster())
	session.finish_match(Helper.result(1, [rook.uid]))
	assert_eq(rook.upgrade, "")
	assert_eq(session.summary()["upgraded_pieces"], [])


func test_medium_opponent_has_no_artifacts() -> void:
	Helper.win_and_skip(session, "R1")
	Helper.win_and_skip(session, "R2")
	session.choose_node("R3")
	session.leave_coaching()
	session.choose_node("R4")
	var opponent: Dictionary = session.build_match_setup(session.default_roster())["opponent"]
	assert_eq(opponent["id"], "medium")
	assert_eq(opponent["search_depth"], 2)
	assert_eq(opponent["artifacts"], [] as Array[String])


func test_every_opponent_passes_its_hidden_cards() -> void:
	for opponent_id: String in GameConfig.data("opponents"):
		var cfg: Dictionary = GameConfig.data("opponents")[opponent_id]
		assert_eq(session._opponent_setup(opponent_id)["hidden_cards"], int(cfg["hidden_cards"]), opponent_id)


func test_hidden_cards_reach_the_match_and_default_when_missing() -> void:
	GameConfig.data("opponents")["easy"]["hidden_cards"] = 3
	session.choose_node("L1")
	var setup := session.build_match_setup(session.default_roster())
	assert_eq(setup["opponent"]["hidden_cards"], 3)
	assert_eq(ChessMatch.new(setup).hidden_card_count(), 3)
	GameConfig.data("opponents")["easy"].erase("hidden_cards")
	assert_eq(session._opponent_setup("easy")["hidden_cards"], int(GameConfig.value("match", "opponent_hidden_cards")))


func test_opponent_artifacts_never_include_foresight() -> void:
	var artifacts_cfg: Dictionary = GameConfig.data("artifacts")
	var pool: Array = artifacts_cfg["opponent_pool"]
	var expected: Array = artifacts_cfg["artifacts"].keys().filter(func(id: String) -> bool: return not id in ["foresight", "free_king", "deep_bench"])
	assert_eq(_sorted(pool), _sorted(expected), "every artifact except foresight and the shop-only Travel Throne and Deep Bench")
	var count := int(GameConfig.data("opponents")["boss"]["artifact_count"])
	var seen := {}
	for _i in 50:
		var picked: Array = session._opponent_setup("boss")["artifacts"]
		assert_eq(picked.size(), count)
		assert_false(picked.has("foresight"))
		for id in picked:
			assert_true(pool.has(id))
			seen[id] = true
	assert_eq(_sorted(seen.keys()), _sorted(pool), "the whole pool is still used")


func _sorted(items: Array) -> Array:
	var copy := items.duplicate()
	copy.sort()
	return copy


func test_finish_match_restores_the_collection_except_used_shields() -> void:
	var rook := _pieces_of("rook")[0]
	var knight := _pieces_of("knight")[0]
	rook.upgrade = "shield"
	knight.upgrade = "range"
	var before := session.collection.map(func(p: PieceData) -> Dictionary: return p.to_dict())
	session.choose_node("L1")
	var setup := session.build_match_setup(session.default_roster())
	for entry in setup["player"]["roster"]:
		entry["piece"].upgrade = "deploy"
		entry["piece"].type = "queen"
	session.finish_match(Helper.result(0, [rook.uid], [], []))
	var after := session.collection.map(func(p: PieceData) -> Dictionary: return p.to_dict())
	assert_eq(after.size(), before.size(), "captured pieces are back")
	for i in before.size():
		var expected: Dictionary = before[i]
		if expected["uid"] == rook.uid:
			expected["upgrade"] = ""
		assert_eq(after[i], expected)


func _fire_session() -> RunSession:
	var meta := MetaStore.new(dir + "meta.json")
	meta.unlock_piece_set("fire")
	var fire := RunSession.new(5, meta, RunLogger.new(dir + "logs/"))
	fire.choose_piece_set("fire")
	return fire


func test_pawns_start_only_on_the_pawn_rank() -> void:
	var pawn := _pieces_of("pawn")[0]
	var upgraded := _pieces_of("pawn")[1]
	upgraded.upgrade = "shield"
	assert_eq(_error(_with_king([{"piece": pawn, "square": Vector2i(0, 0)}])), "Pawns can only start on rank 2")
	assert_string_contains(_error(_with_king([{"piece": upgraded, "square": Vector2i(4, 0)}])), "rank 2", "upgraded pawns too")
	assert_true(session.validate_roster(_with_king([{"piece": pawn, "square": Vector2i(0, 1)}, {"piece": upgraded, "square": Vector2i(5, 1)}]))["ok"])


func test_other_pieces_start_only_on_the_piece_rank() -> void:
	for piece_type in ["knight", "bishop", "rook", "queen"]:
		var piece := _pieces_of(piece_type)[0]
		assert_eq(_error(_with_king([{"piece": piece, "square": Vector2i(1, 1)}])), "Your %s can only start on rank 1" % piece_type)
		assert_true(session.validate_roster(_with_king([{"piece": piece, "square": Vector2i(1, 0)}]))["ok"], piece_type)


func test_king_is_fixed_without_the_travel_throne() -> void:
	assert_eq(session.king_square(), Vector2i(2, 0))
	assert_false(session.has_free_king())
	for square in [Vector2i(3, 0), Vector2i(0, 1)]:
		var error := _error([{"piece": _king(), "square": square}])
		assert_string_contains(error, "c1", str(square))
		assert_string_contains(error, "Travel Throne", str(square))


func test_travel_throne_frees_the_king_on_the_back_rows() -> void:
	session.artifacts.append("free_king")
	assert_true(session.has_free_king())
	var pawn := _pieces_of("pawn")[0]
	for square in [Vector2i(0, 1), Vector2i(5, 0)]:
		assert_true(session.validate_roster([{"piece": _king(), "square": square}, {"piece": pawn, "square": Vector2i(3, 1)}])["ok"], str(square))
	var shared: Array[Dictionary] = [{"piece": pawn, "square": Vector2i(3, 1)}, {"piece": _king(), "square": Vector2i(3, 1)}]
	assert_string_contains(_error(shared), "Two pieces")
	assert_eq(_error([{"piece": _king(), "square": Vector2i(0, 2)}]), "Your king can only start on ranks 1-2", "validate_roster gives the rule, not a raw square")
	assert_eq(session.deploy_square_error(_king(), Vector2i(0, 2)), "Your king can only start on ranks 1-2")
	assert_eq(session.deploy_square_error(pawn, Vector2i(0, 0)), "Pawns can only start on rank 2", "only the king is freed")


func test_allowed_deploy_squares_per_piece_type() -> void:
	var rank_1: Array[Vector2i] = []
	var rank_2: Array[Vector2i] = []
	for x in 6:
		rank_1.append(Vector2i(x, 0))
		rank_2.append(Vector2i(x, 1))
	var upgraded := _pieces_of("pawn")[1]
	upgraded.upgrade = "deploy"
	assert_eq(session.allowed_deploy_squares(_pieces_of("pawn")[0]), rank_2)
	assert_eq(session.allowed_deploy_squares(upgraded), rank_2)
	for piece_type in ["knight", "bishop", "rook", "queen"]:
		assert_eq(session.allowed_deploy_squares(_pieces_of(piece_type)[0]), rank_1, piece_type)
	assert_eq(session.allowed_deploy_squares(_king()), [Vector2i(2, 0)] as Array[Vector2i])
	session.artifacts.append("free_king")
	var back_rows: Array[Vector2i] = []
	back_rows.assign(rank_1 + rank_2)
	assert_eq(session.allowed_deploy_squares(_king()), back_rows)
	assert_eq(session.allowed_deploy_squares(_pieces_of("rook")[0]), rank_1, "only the king changes")


func test_default_roster_keeps_the_king_on_its_square_with_the_travel_throne() -> void:
	session.artifacts.append("free_king")
	var roster := _assert_auto_valid(session, "free king")
	assert_eq(roster[0]["piece"], _king())
	assert_eq(roster[0]["square"], session.king_square())


func test_default_roster_with_few_pawns() -> void:
	for pawn in _pieces_of("pawn").slice(3):
		session.collection.erase(pawn)
	var roster := _assert_auto_valid(session, "3 pawns")
	var pawn_files := roster.filter(func(e: Dictionary) -> bool: return e["piece"].type == "pawn").map(func(e: Dictionary) -> int: return e["square"].x)
	assert_eq(pawn_files, [2, 3, 1], "centre-out")


func test_default_roster_with_more_pawns_than_files() -> void:
	for _i in 4:
		session.collection.append(PieceData.new("pawn"))
	var roster := _assert_auto_valid(session, "10 pawns")
	assert_eq(roster.filter(func(e: Dictionary) -> bool: return e["piece"].type == "pawn").size(), 6)


func test_default_roster_takes_upgraded_pawns_first() -> void:
	for _i in 2:
		session.collection.append(PieceData.new("pawn"))
	var pawns := _pieces_of("pawn")
	pawns[-1].upgrade = "deploy"
	pawns[-2].upgrade = "shield"
	var picked := _assert_auto_valid(session, "upgraded pawns").map(func(e: Dictionary) -> PieceData: return e["piece"])
	assert_true(picked.has(pawns[-1]), "Deploy pawn")
	assert_true(picked.has(pawns[-2]), "Shield pawn")


func test_default_roster_never_overflows_the_piece_rank() -> void:
	var fire := _fire_session()
	for piece in fire.collection.filter(func(p: PieceData) -> bool: return p.type in ["queen", "rook"]):
		fire.collection.erase(piece)
	for _i in 6:
		fire.collection.append(PieceData.new("knight", "fire", "deploy"))
	var roster := _assert_auto_valid(fire, "Fire with 10 cheap pieces")
	var back_rank := roster.filter(func(e: Dictionary) -> bool: return e["square"].y == 0)
	assert_eq(back_rank.size(), 6, "king + 5 pieces fill rank 1, the rest stay benched")
	assert_true(roster.all(func(e: Dictionary) -> bool: return e["square"].y == (1 if e["piece"].type == "pawn" else 0)))
	var standard := Helper.started_session(dir, 9)
	for piece_type in ["rook", "rook", "queen", "queen"]:
		standard.collection.append(PieceData.new(piece_type))
	_assert_auto_valid(standard, "Standard with bought rooks and queens")
	standard.artifacts.append("free_king")
	_assert_auto_valid(standard, "Standard with the Travel Throne")
