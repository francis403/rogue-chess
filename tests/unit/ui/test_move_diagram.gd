extends GutTest
## MoveDiagram (Compendium piece details) reads its squares from MoveGenerator:
## moves on an empty board, captures on a board full of enemies, player side up.

const C := MoveDiagram.CENTRE


func _sorted(squares: Array) -> Array:
	var copy := squares.duplicate()
	copy.sort()
	return copy


func test_pawn_moves_forward_and_captures_diagonally() -> void:
	var reach := MoveDiagram.reach("pawn")
	assert_eq(reach["moves"], [C + Vector2i(0, 1)] as Array[Vector2i], "one square forward (up)")
	assert_eq(_sorted(reach["captures"]), _sorted([C + Vector2i(-1, 1), C + Vector2i(1, 1)]), "diagonal captures only")


func test_rook_slides_to_the_edge_and_captures_the_first_piece() -> void:
	var reach := MoveDiagram.reach("rook")
	assert_eq(reach["moves"].size(), 2 * (MoveDiagram.SIZE - 1))
	assert_eq(_sorted(reach["captures"]), _sorted([C + Vector2i(1, 0), C + Vector2i(-1, 0), C + Vector2i(0, 1), C + Vector2i(0, -1)]))


func test_rock_never_captures() -> void:
	var reach := MoveDiagram.reach("rock")
	assert_eq(reach["moves"].size(), 8)
	assert_eq(reach["captures"], [] as Array[Vector2i])


func test_jester_forms_and_cat_leap() -> void:
	assert_eq(MoveDiagram.reach("jester", "knight")["moves"].size(), 8)
	assert_true(MoveDiagram.reach("jester", "bishop")["moves"].has(C + Vector2i(3, 3)), "bishop form slides")
	var cat := MoveDiagram.reach("cat")
	assert_true(cat["moves"].has(C + Vector2i(2, 2)))
	assert_false(cat["moves"].has(C + Vector2i(1, 1)), "it pounces exactly 2")
	assert_eq(_sorted(cat["captures"]), _sorted(cat["moves"]), "jumps the square between")


func test_every_piece_has_a_diagram_and_rules_text() -> void:
	const Screen := preload("res://scripts/ui/screens/compendium_screen.gd")
	for piece_type in MetaStore.known_ids("pieces"):
		var diagram := MoveDiagram.create(piece_type)
		assert_false(diagram._moves.is_empty(), "%s moves somewhere" % piece_type)
		assert_eq(diagram.has_capture_only(), piece_type == "pawn", "%s: only the pawn needs the ring key" % piece_type)
		diagram.free()
		assert_true(Ui.piece_desc(piece_type) != "" or Screen.CLASSIC_RULES.has(piece_type), "%s has rules text" % piece_type)
	assert_eq(Screen.played_with("king"), "Moved only by a Move card.")
	assert_eq(Screen.played_with("rook"), "Moved by a Rook card or a Move card.")
