class_name MatchPiece
extends RefCounted
## A piece on the board during one match. Wraps a copy of the collection's
## PieceData, which is never mutated: match-only state lives here.
## Treat instances returned by ChessMatch queries as read-only.

var uid: int
var side: int
var type: String
var square: Vector2i
var data: PieceData
var shield_active: bool
var burn_turns_left: int = 0
var is_promoted: bool = false
var has_moved: bool = false
## Current form of a piece with `forms` in pieces.json (Jester: "knight" or
## "bishop", starts as forms[0], D102); "" for every other piece.
var form: String = ""
## Captures it can still survive by going back to start_square (Cat, D111).
var lives_left: int = 1
## Square it was placed on at match start (the Cat's respawn square, D111).
var start_square: Vector2i
## Marked by a Mark card (its capturer gets a bonus, D114).
var marked: bool = false


func _init(piece_uid: int, piece_side: int, piece_data: PieceData) -> void:
	uid = piece_uid
	side = piece_side
	data = piece_data
	type = data.type
	shield_active = data.upgrade == "shield"
	var piece_forms := forms()
	if not piece_forms.is_empty():
		form = String(piece_forms[0])
	lives_left = int(_piece_config().get("lives", 1))


## The type whose movement this piece uses: its form for a Jester, else its type.
func movement_type() -> String:
	return form if form != "" else type


## Forms this piece switches between (pieces.json `forms`), empty for most pieces.
func forms() -> Array:
	return _piece_config().get("forms", [])


## D102: switches to the other form. False (no change) for a piece without forms.
func switch_form() -> bool:
	var piece_forms := forms()
	if piece_forms.size() < 2:
		return false
	form = String(piece_forms[1]) if form == String(piece_forms[0]) else String(piece_forms[0])
	return true


## False for a piece that only moves to empty squares (Rock, D104).
func can_capture() -> bool:
	return bool(_piece_config().get("can_capture", true))


## False for a piece nothing can capture or explode (Rock, D104).
func is_capturable() -> bool:
	return bool(_piece_config().get("capturable", true))


## Points this piece gives the other side at match start (Rock, D105).
func opponent_start_score() -> int:
	return int(_piece_config().get("opponent_start_score", 0))


## Extra points its capturer gets while it is marked (cards.json mark `bonus`, D114).
func mark_bonus() -> int:
	return int(GameConfig.data("cards")["mark"]["bonus"]) if marked else 0


func is_burning() -> bool:
	return burn_turns_left > 0


## Burn duration of this piece's set, 0 if it never burns (standard set, Fire
## king, and a piece that can't be captured, D107).
func burn_turns() -> int:
	if not data.is_set_piece() or not is_capturable():
		return 0
	return int(_set_config().get("burn_turns", 0))


## Extra points this piece earns for every capture it makes (Fire: +2).
func capture_bonus() -> int:
	if not data.is_set_piece():
		return 0
	return int(_set_config().get("capture_bonus", 0))


## Capture points for the current type (a promoted pawn is worth a queen).
func value() -> int:
	var points := GameConfig.piece_value(type)
	if data.is_set_piece():
		points += int(_set_config()["value_modifier"])
	return maxi(points, 0)


func copy() -> MatchPiece:
	var piece := MatchPiece.new(uid, side, data)
	piece.type = type
	piece.square = square
	piece.shield_active = shield_active
	piece.burn_turns_left = burn_turns_left
	piece.is_promoted = is_promoted
	piece.has_moved = has_moved
	piece.form = form
	piece.lives_left = lives_left
	piece.start_square = start_square
	piece.marked = marked
	return piece


## This piece's current type entry in pieces.json.
func _piece_config() -> Dictionary:
	return GameConfig.data("pieces").get(type, {})


func _set_config() -> Dictionary:
	return GameConfig.data("piece_sets")["sets"][data.piece_set]
