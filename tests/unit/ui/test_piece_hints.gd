extends GutTest
## Piece hints (D127): hovering a piece with rules text shows its name and text,
## on the board and in piece tooltips, unless Settings "piece_hints" is off.

const TestTmp := preload("res://tests/hooks/test_tmp.gd")
var TMP_DIR := TestTmp.root()
var TMP_SETTINGS := TMP_DIR + "piece_hints_test.json"

var _old_path: String


func before_each() -> void:
	DirAccess.make_dir_recursive_absolute(TMP_DIR)
	DirAccess.remove_absolute(TMP_SETTINGS)
	_old_path = Settings.path
	Settings.use_path(TMP_SETTINGS)


func after_each() -> void:
	Settings.use_path(_old_path)
	DirAccess.remove_absolute(TMP_SETTINGS)


func _board_with(piece_type: String, square: Vector2i) -> BoardView:
	var board := BoardView.new()
	board.size = Vector2(600, 600)
	add_child_autofree(board)
	var token := PieceToken.create(board.cell())
	token.piece_type = piece_type
	board.set_token(piece_type, token, square)
	return board


func test_on_by_default() -> void:
	assert_true(Settings.piece_hints())


func test_new_piece_hint_has_its_name_and_rules() -> void:
	for piece_type in ["jester", "rock", "seer", "cat", "bounty_hunter", "sapper"]:
		var hint := Ui.piece_hint(piece_type)
		assert_string_contains(hint, Ui.piece_name(piece_type))
		assert_string_contains(hint, Ui.piece_desc(piece_type))


func test_classic_pieces_have_no_hint() -> void:
	assert_eq(Ui.piece_hint("knight"), "")
	assert_eq(Ui.piece_hint("king"), "")


func test_board_shows_the_hovered_piece_hint() -> void:
	var board := _board_with("cat", Vector2i(2, 3))
	assert_eq(board._get_tooltip(board.square_centre(Vector2i(2, 3))), Ui.piece_hint("cat"))
	assert_eq(board._get_tooltip(board.square_centre(Vector2i(0, 0))), "", "empty square")


func test_turning_hints_off_hides_them_everywhere() -> void:
	Settings.set_value("piece_hints", false)
	var board := _board_with("rock", Vector2i(1, 0))
	assert_eq(board._get_tooltip(board.square_centre(Vector2i(1, 0))), "")
	assert_eq(Ui.piece_hint("rock"), "")
	var data := PieceData.new("rock")
	assert_false(Ui.piece_tooltip(data).contains(Ui.piece_desc("rock")), "roster and shop tooltips drop the rules text")
	Settings.set_value("piece_hints", true)
	assert_true(Ui.piece_tooltip(data).contains(Ui.piece_desc("rock")))
