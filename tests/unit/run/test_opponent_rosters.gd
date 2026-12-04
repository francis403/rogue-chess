extends GutTest
## R7 / D71: every opponent roster follows the player's placement rows, mirrored.


func test_every_opponent_follows_the_mirrored_placement_rows() -> void:
	var match_cfg: Dictionary = GameConfig.data("match")
	var last := int(match_cfg["board_size"]) - 1
	var king_square := Vector2i(int(match_cfg["king_square"][0]), last - int(match_cfg["king_square"][1]))
	var pawn_rank := last - int(match_cfg["pawn_rank"])
	var piece_rank := last - int(match_cfg["piece_rank"])
	for opponent_id: String in GameConfig.data("opponents"):
		var kings := 0
		var used := {}
		for entry: Dictionary in GameConfig.data("opponents")[opponent_id]["pieces"]:
			var square := Vector2i(int(entry["square"][0]), int(entry["square"][1]))
			var label := "%s %s on %s" % [opponent_id, entry["type"], square]
			assert_false(used.has(square), label + ": square used twice")
			used[square] = true
			match entry["type"]:
				"king":
					kings += 1
					assert_eq(square, king_square, label)
				"pawn":
					assert_eq(square.y, pawn_rank, label)
				_:
					assert_eq(square.y, piece_rank, label)
		assert_eq(kings, 1, opponent_id + ": exactly one king")
