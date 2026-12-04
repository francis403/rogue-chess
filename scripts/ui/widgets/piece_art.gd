class_name PieceArt
extends RefCounted
## Piece icons drawn with shapes where no symbol font has a fitting glyph (D103,
## UX_DECISIONS "Medieval pieces"): the Rock's stone and the Cat's paw, plus the
## Mark's crosshair. Shared by PieceToken and CardView, so a card shows the same
## icon as its piece. Sizes are given as the icon's half extent (about the half
## height of a chess glyph in the same place).

const DRAWN: Array[String] = ["rock", "cat"]
## The stone's outline: radius share per corner, going round from the top.
const STONE_CORNERS: Array[float] = [0.95, 0.8, 1.0, 0.88, 0.97, 0.84, 1.0]

## Reused by every draw (tokens redraw each frame while they move).
static var _points: PackedVector2Array = PackedVector2Array()


static func is_drawn(piece_type: String) -> bool:
	return DRAWN.has(piece_type)


## Draws `piece_type`'s icon centred on `centre`. `ground` is the colour under it
## (the stone's facet lines are cut in it).
static func draw(canvas: CanvasItem, piece_type: String, centre: Vector2, half: float, ink: Color, ground: Color) -> void:
	match piece_type:
		"rock":
			_stone(canvas, centre, half, ink, ground)
		"cat":
			_paw(canvas, centre, half, ink)


## A rough, wide stone with two facet lines.
static func _stone(canvas: CanvasItem, centre: Vector2, half: float, ink: Color, ground: Color) -> void:
	var count := STONE_CORNERS.size()
	_points.resize(count)
	for i in count:
		var angle := -PI / 2.0 + TAU * i / count
		_points[i] = centre + Vector2(cos(angle) * 1.15, sin(angle) * 0.85) * half * STONE_CORNERS[i]
	canvas.draw_colored_polygon(_points, ink)
	var facet := Color(ground, 0.55)
	var width := maxf(half * 0.08, 1.0)
	canvas.draw_line(_points[0], centre + Vector2(-half * 0.15, half * 0.1), facet, width, true)
	canvas.draw_line(centre + Vector2(-half * 0.15, half * 0.1), _points[2], facet, width, true)
	canvas.draw_line(centre + Vector2(-half * 0.15, half * 0.1), _points[5], facet, width, true)


## A paw print: a wide heel pad under four toes.
static func _paw(canvas: CanvasItem, centre: Vector2, half: float, ink: Color) -> void:
	var steps := 16
	_points.resize(steps)
	var pad := centre + Vector2(0, half * 0.38)
	for i in steps:
		var angle := TAU * i / steps
		_points[i] = pad + Vector2(cos(angle) * half * 0.55, sin(angle) * half * 0.45)
	canvas.draw_colored_polygon(_points, ink)
	for toe: Vector2 in [Vector2(-0.68, -0.2), Vector2(-0.25, -0.62), Vector2(0.25, -0.62), Vector2(0.68, -0.2)]:
		canvas.draw_circle(centre + toe * half, half * 0.22, ink)


## The Mark (D114): a reticle, a ring with four ticks crossing it.
static func crosshair(canvas: CanvasItem, centre: Vector2, radius: float, color: Color, width: float) -> void:
	canvas.draw_arc(centre, radius, 0, TAU, 32, color, width, true)
	for direction: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		canvas.draw_line(centre + direction * radius * 0.78, centre + direction * radius * 1.22, color, width, true)
