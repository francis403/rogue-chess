class_name MoveDiagram
extends Control
## A small board showing how a piece type moves, for the Compendium. The squares
## come from MoveGenerator itself (never a hand-drawn table), so the diagram can't
## drift from the rules: the piece stands in the middle of an empty SIZE board for
## its moves, then of a board full of enemies for its captures. Drawn with the
## board's own marks (BoardView, BoardLegend): a brass dot where it can move, an
## oxblood ring where it can only capture (a pawn's diagonals). The player's side,
## so "forward" is up. A Jester gets one diagram per form (see `form`).

const SIZE := 7
const CENTRE := Vector2i(3, 3)
const CELL := 24.0
## For pieces with several forms, whose diagrams stack (a Jester's two).
const CELL_SMALL := 17.0

var piece_type: String = "pawn"
## The movement form to show ("" = the piece's own first form, if it has any).
var form: String = ""
var cell: float = CELL
var _moves: Array[Vector2i] = []
var _captures: Array[Vector2i] = []


static func create(type: String, form_type: String = "", cell_size: float = CELL) -> MoveDiagram:
	var diagram := MoveDiagram.new()
	diagram.piece_type = type
	diagram.form = form_type
	diagram.cell = cell_size
	var squares := reach(type, form_type)
	diagram._moves = squares["moves"]
	diagram._captures = squares["captures"]
	diagram.custom_minimum_size = Vector2.ONE * cell_size * SIZE
	diagram.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var token := PieceToken.create(cell_size - 2, PieceData.new(type, "standard"))
	diagram.add_child(token)
	token.position = diagram._cell_rect(CENTRE).position + Vector2.ONE
	return diagram


## {"moves": squares it can move to on an empty board, "captures": squares it
## can capture on when every other square holds an enemy}, around CENTRE.
static func reach(type: String, form_type: String = "") -> Dictionary:
	var empty := MatchBoard.new(SIZE)
	var piece := _piece(type, form_type)
	empty.place(piece, CENTRE)
	var full := MatchBoard.new(SIZE)
	var same := _piece(type, form_type)
	full.place(same, CENTRE)
	for x in SIZE:
		for y in SIZE:
			var square := Vector2i(x, y)
			if square != CENTRE:
				full.place(MatchPiece.new(0, ChessMatch.OPPONENT, PieceData.new("pawn", "standard")), square)
	return {"moves": MoveGenerator.moves(empty, piece), "captures": MoveGenerator.moves(full, same)}


static func _piece(type: String, form_type: String) -> MatchPiece:
	var piece := MatchPiece.new(0, ChessMatch.PLAYER, PieceData.new(type, "standard"))
	if form_type != "":
		piece.form = form_type
	piece.square = CENTRE
	return piece


## True if some square is a capture but not a move (a pawn's diagonals): the
## diagram then shows rings, and its key needs to explain them.
func has_capture_only() -> bool:
	return _captures.any(func(square: Vector2i) -> bool: return not _moves.has(square))


## Rank 0 at the bottom, like the match board seen from the player's side.
func _cell_rect(square: Vector2i) -> Rect2:
	return Rect2(Vector2(square.x, SIZE - 1 - square.y) * cell, Vector2.ONE * cell)


func _draw() -> void:
	for x in SIZE:
		for y in SIZE:
			var square := Vector2i(x, y)
			var rect := _cell_rect(square)
			var is_light := (x + y) % 2 == 1
			draw_rect(rect, Palette.MAPLE if is_light else Palette.BOARD_WALNUT)
			if _moves.has(square):
				draw_circle(rect.get_center(), cell * 0.17, Color(Palette.WALNUT_DEEP, 0.45))
				draw_circle(rect.get_center(), cell * 0.13, Palette.BRASS)
			elif _captures.has(square):
				draw_arc(rect.get_center(), cell * 0.3, 0, TAU, 24, Color(Palette.WALNUT_DEEP, 0.5), cell * 0.12, true)
				draw_arc(rect.get_center(), cell * 0.3, 0, TAU, 24, Palette.OXBLOOD, cell * 0.07, true)
	draw_rect(Rect2(Vector2.ZERO, custom_minimum_size), Palette.RULE_STRONG, false, 1.0)
