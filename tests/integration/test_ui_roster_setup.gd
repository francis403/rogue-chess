extends GutTest
## The match setup rules on the real roster screen (docs/specs/match-setup-rules.md,
## D71–D77): the "Pawns ×N" stack, legal highlights, refusals with the core's
## reason, click / drag / keyboard placement, the locked king and the Travel
## Throne, Sinkholes drawn before placement, and the Travel Throne in the shop.

const UiDriver := preload("res://tests/integration/ui_helpers/ui_driver.gd")
const RunHelper := preload("res://tests/unit/run/run_test_helper.gd")

var ui: UiDriver
var _heard: Array[String] = []
var _saved_pool_size: int


func before_each() -> void:
	ui = UiDriver.new(self, "roster_setup")
	# These tests script placements of specific starting pieces: every pool is the
	# whole collection here (the 7-piece pool is covered by test_ui_deploy_pool.gd).
	_saved_pool_size = RunHelper.set_pool_size(100)
	await ui.start()
	_heard.clear()
	Sfx.played.connect(_on_played)


func after_each() -> void:
	Sfx.played.disconnect(_on_played)
	await ui.stop()
	RunHelper.set_pool_size(_saved_pool_size)


func _on_played(id: String) -> void:
	_heard.append(id)


## A fresh seed-6 run on its first match's setup screen. `prepare` runs on the run
## just before the node is chosen (artifacts, collection changes).
func _to_setup(prepare: Callable = func(_run: RunSession) -> void: pass) -> void:
	Game.new_run(6)
	Game.run.choose_piece_set("standard")
	if Game.run.phase_name() == "ARTIFACT_SELECT":
		Game.run.choose_artifacts([])
	prepare.call(Game.run)
	assert_true(Game.run.choose_node(Game.run.available_nodes()[0])["ok"])
	Game.show_phase()
	assert_true(await ui.wait_screen("MATCH_SETUP"))


func _send_action(action: StringName) -> void:
	for pressed in [true, false]:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = pressed
		Input.parse_input_event(event)
	await ui.frames(2)


func _bench_all() -> void:
	assert_true(ui.press(ui.button("Bench all", ui.screen())))
	await ui.frames(1)


func _stack() -> RosterRow:
	for row: RosterRow in ui.find_all(ui.screen(), RosterRow):
		if row.is_stack and not row.is_queued_for_deletion():
			return row
	return null


func _row_of(piece: PieceData) -> RosterRow:
	for row: RosterRow in ui.find_all(ui.screen(), RosterRow):
		if row.piece == piece and not row.is_stack and not row.is_queued_for_deletion():
			return row
	return null


func _texts(root: Node) -> Array:
	return ui.find_all(root, Label).map(func(label: Label) -> String: return label.text)


func _message() -> String:
	return (ui.screen()._message as Label).text


func _king() -> PieceData:
	for piece: PieceData in Game.run.collection:
		if piece.type == "king":
			return piece
	return null


func _sorted(squares: Array) -> Array:
	var copy := squares.duplicate()
	copy.sort()
	return copy


func _rank(rank: int, without: Array = []) -> Array:
	var squares := []
	for x in 6:
		if not without.has(Vector2i(x, rank)):
			squares.append(Vector2i(x, rank))
	return squares


func test_illegal_click_and_drop_are_refused_with_the_reason() -> void:
	await _to_setup()
	await _bench_all()
	var roster_before: Array = ui.screen()._roster.duplicate()
	var pawn := _stack().piece
	ui.click(_stack())
	await ui.frames(1)
	_heard.clear()
	ui.click_square(Vector2i(0, 0))
	await ui.frames(1)
	assert_eq(_message(), "Pawns can only start on rank 2", "the core's reason")
	assert_has(_heard, "ui_error")
	assert_eq(ui.screen()._roster, roster_before, "nothing placed")
	assert_eq(ui.screen()._selected, pawn, "still holding the pawn")
	var board := ui.board()
	var at := board.square_centre(Vector2i(1, 0))
	assert_true(board._can_drop_data(at, {"roster_piece": pawn}), "drops on the whole deploy zone arrive")
	board._drop_data(at, {"roster_piece": pawn})
	await ui.frames(1)
	assert_eq(_message(), "Pawns can only start on rank 2")
	assert_eq(ui.screen()._roster, roster_before, "nothing dropped")
	var knight: PieceData = ui._benched_row("knight").piece
	board._drop_data(board.square_centre(Vector2i(0, 1)), {"roster_piece": knight})
	await ui.frames(1)
	assert_eq(_message(), "Your knight can only start on rank 1")
	assert_null(board.token(knight.uid))


func test_dragging_from_the_stack_places_the_next_pawn() -> void:
	await _to_setup()
	await _bench_all()
	var stack := _stack()
	var pawn := stack.piece
	var board := ui.board()
	var viewport := ui.main.get_viewport()
	# What the viewport does when a drag leaves the row (headless runs get no
	# mouse): a drag is in progress while the row hands over its data and preview.
	stack.force_drag({}, null)
	var data: Variant = stack._get_drag_data(Vector2.ZERO)
	assert_eq(data, {"roster_piece": pawn}, "the stack hands over the next benched pawn")
	await ui.frames(2)
	assert_eq(ui.screen()._selected, pawn, "a drag picks it up")
	assert_eq(_sorted(board.targets), _sorted(_rank(1)), "its legal squares stay lit while it is carried")
	var at := board.square_centre(Vector2i(3, 1))
	assert_true(board._can_drop_data(at, data))
	board._drop_data(at, data)
	viewport.gui_cancel_drag()
	await ui.frames(1)
	assert_eq(board.token_square(pawn.uid), Vector2i(3, 1), "dropped on its square")
	assert_has(_texts(_stack()), "7 of 8 left to place")


func test_keyboard_places_a_pawn_from_the_stack() -> void:
	await _to_setup()
	await _bench_all()
	var pawn := _stack().piece
	_stack().grab_focus()
	await _send_action(&"ui_accept")
	var cursor: Control = ui.screen()._cursor
	assert_true(cursor.has_focus(), "Enter on the stack puts the cursor on the board")
	assert_eq(cursor.square.y, 1, "on a free rank-2 square")
	var start: Vector2i = cursor.square
	await _send_action(&"ui_down")
	assert_eq(cursor.square, start, "rank 1 is not a pawn's: the cursor stays")
	await _send_action(&"ui_right")
	assert_eq(cursor.square, start + Vector2i(1, 0), "arrows walk the pawn rank")
	await _send_action(&"ui_accept")
	assert_eq(ui.board().token_square(pawn.uid), start + Vector2i(1, 0), "Enter places it")
	var focused := ui.main.get_viewport().gui_get_focus_owner() as RosterRow
	assert_true(focused != null and focused.is_stack, "focus goes back to the stack")
	assert_has(_texts(_stack()), "7 of 8 left to place")
	# The next pawn skips the taken square.
	await _send_action(&"ui_accept")
	assert_true(cursor.has_focus())
	assert_true(ui.board().targets.has(cursor.square), "starts on a free legal square")


func test_king_is_locked_without_the_travel_throne() -> void:
	await _to_setup()
	var king := _king()
	var reason := "Your king starts on c1. The Travel Throne (shop) lets you move it"
	assert_true(_row_of(king).is_locked, "the king's row is locked")
	assert_null(_row_of(king)._get_drag_data(Vector2.ZERO), "and can't be dragged")
	ui.click(_row_of(king))
	await ui.frames(1)
	assert_eq(_message(), reason)
	assert_null(ui.screen()._selected)
	ui.click_square(Game.run.king_square())
	await ui.frames(1)
	assert_eq(_message(), reason, "clicking its token explains too")
	assert_null(ui.screen()._selected)
	_row_of(king).grab_focus()
	await _send_action(&"ui_accept")
	assert_false(ui.screen()._cursor.has_focus(), "Enter refuses")
	assert_eq(ui.board().token_square(king.uid), Game.run.king_square())


func _cursor() -> Control:
	return ui.screen()._cursor
