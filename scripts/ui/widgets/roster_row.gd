class_name RosterRow
extends SelectTile
## One collection piece in the roster list. Draggable onto the board.
## A mouse click acts on release inside the row, so a press can still start a drag
## (the list is rebuilt on every change, which would free the row under the mouse).

## Emitted when a drag from this row starts (the screen picks the piece up).
signal drag_started

## The piece it stands for. For the pawn stack: the next benched pawn (null when none is).
var piece: PieceData
## The "Pawns ×N" stack row (D76): its piece changes after every placement.
var is_stack: bool = false


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		if not event.pressed and Rect2(Vector2.ZERO, size).has_point(event.position):
			pressed.emit()
		return
	super(event)


func _get_drag_data(_at_position: Vector2) -> Variant:
	if is_locked or piece == null:
		return null
	var preview := PieceToken.create(56, piece)
	preview.position = -preview.size / 2.0
	var holder := Control.new()
	holder.add_child(preview)
	set_drag_preview(holder)
	drag_started.emit()
	return {"roster_piece": piece}
