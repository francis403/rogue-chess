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


func test_over_budget_is_refused() -> void:
	var pieces: Array[PieceData] = [_king(), _pieces_of("queen")[0], _pieces_of("rook")[0]]
	var check := session.validate_roster(_roster(pieces))
	assert_false(check["ok"])
	assert_string_contains(check["error"], "budget")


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


func test_build_match_setup_shape() -> void:
	session.choose_node("M1")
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


func test_used_shield_is_removed_after_the_match() -> void:
	var rook := _pieces_of("rook")[0]
	var bishop := _pieces_of("bishop")[0]
	rook.upgrade = "shield"
	bishop.upgrade = "shield"
	session.choose_node("M1")
	session.build_match_setup(session.default_roster())
	session.finish_match(Helper.result(0, [rook.uid]))
	assert_eq(rook.upgrade, "", "used shield is gone for good")
	assert_eq(bishop.upgrade, "shield", "unused shield stays")


func _sorted(items: Array) -> Array:
	var copy := items.duplicate()
	copy.sort()
	return copy


func test_pawns_start_only_on_the_pawn_rank() -> void:
	var pawn := _pieces_of("pawn")[0]
	var upgraded := _pieces_of("pawn")[1]
	upgraded.upgrade = "shield"
	assert_eq(_error(_with_king([{"piece": pawn, "square": Vector2i(0, 0)}])), "Pawns can only start on rank 2")
	assert_string_contains(_error(_with_king([{"piece": upgraded, "square": Vector2i(4, 0)}])), "rank 2", "upgraded pawns too")
	assert_true(session.validate_roster(_with_king([{"piece": pawn, "square": Vector2i(0, 1)}, {"piece": upgraded, "square": Vector2i(5, 1)}]))["ok"])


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
