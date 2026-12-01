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


func test_pawn_stack_counts_placed_and_benched_pawns() -> void:
	await _to_setup()
	var stack := _stack()
	assert_not_null(stack, "unupgraded pawns share one stack row")
	assert_has(_texts(stack), "Pawns ×8")
	assert_has(_texts(stack), "2 of 8 left to place", "Auto puts 6 of the 8 pawns on the board")
	var pawn_rows := ui.find_all(ui.screen(), RosterRow).filter(func(row: RosterRow) -> bool: return not row.is_stack and row.piece.type == "pawn")
	assert_eq(pawn_rows.size(), 0, "no row per unupgraded pawn")
	await _bench_all()
	assert_has(_texts(_stack()), "8 of 8 left to place")
	var pawn := _stack().piece
	ui.click(_stack())
	await ui.frames(1)
	assert_eq(ui.screen()._selected, pawn, "a click takes the next benched pawn")
	assert_true(_stack().is_selected, "the stack shows it is chosen")
	ui.click_square(Vector2i(0, 1))
	await ui.frames(1)
	assert_eq(ui.board().token_square(pawn.uid), Vector2i(0, 1), "a click on a lit square places it")
	assert_has(_texts(_stack()), "7 of 8 left to place")
	assert_ne(_stack().piece, pawn, "the stack now holds the next pawn")
	ui.click_square(Vector2i(0, 1))
	await ui.frames(1)
	assert_null(ui.board().token(pawn.uid), "clicking a placed pawn benches it")
	assert_has(_texts(_stack()), "8 of 8 left to place", "back in the stack")


func test_full_stack_refuses_to_give_a_pawn() -> void:
	await _to_setup(func(run: RunSession) -> void:
		for i in 2:
			for piece: PieceData in run.collection:
				if piece.type == "pawn":
					run.collection.erase(piece)
					break)
	var stack := _stack()
	assert_has(_texts(stack), "Pawns ×6")
	assert_has(_texts(stack), "All on the board")
	assert_null(stack.piece, "no benched pawn to take")
	ui.click(stack)
	await ui.frames(1)
	assert_eq(_message(), "All your pawns are on the board")
	assert_has(_heard, "ui_error")
	assert_null(ui.screen()._selected)
	_stack().grab_focus()
	await _send_action(&"ui_accept")
	assert_false(ui.screen()._cursor.has_focus(), "Enter refuses too")
	assert_eq(_message(), "All your pawns are on the board")


func test_an_upgraded_pawn_gets_its_own_row() -> void:
	var upgraded: Array[PieceData] = []
	await _to_setup(func(run: RunSession) -> void:
		for piece: PieceData in run.collection:
			if piece.type == "pawn":
				piece.upgrade = "range"
				upgraded.append(piece)
				return)
	assert_has(_texts(_stack()), "Pawns ×7", "the upgraded pawn left the stack")
	var row := _row_of(upgraded[0])
	assert_not_null(row, "the upgraded pawn has its own row")
	assert_true(_texts(row).any(func(text: String) -> bool: return text.begins_with("Range +1")), "named by its upgrade")
	await _bench_all()
	ui.click(_row_of(upgraded[0]))
	await ui.frames(1)
	assert_eq(_sorted(ui.board().targets), _sorted(_rank(1)), "an upgraded pawn also goes on rank 2")


func test_highlights_show_only_the_legal_free_squares() -> void:
	await _to_setup()
	await _bench_all()
	ui.click(_stack())
	await ui.frames(1)
	assert_eq(_sorted(ui.board().targets), _sorted(_rank(1)), "a pawn: the free rank-2 squares")
	ui.click_square(Vector2i(4, 1))
	await ui.frames(1)
	ui.click(_stack())
	await ui.frames(1)
	assert_eq(_sorted(ui.board().targets), _sorted(_rank(1, [Vector2i(4, 1)])), "taken squares are not lit")
	var knight_row: RosterRow = ui._benched_row("knight")
	ui.click(knight_row)
	await ui.frames(1)
	assert_eq(_sorted(ui.board().targets), _sorted(_rank(0, [Game.run.king_square()])), "a knight: the free rank-1 squares")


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


func test_travel_throne_lets_the_king_move() -> void:
	await _to_setup(func(run: RunSession) -> void: run.artifacts.append("free_king"))
	var king := _king()
	assert_false(_row_of(king).is_locked)
	await _bench_all()
	ui.click(_row_of(king))
	await ui.frames(1)
	assert_eq(ui.screen()._selected, king)
	assert_eq(_sorted(ui.board().targets), _sorted(_rank(0, [Game.run.king_square()]) + _rank(1)), "any free square of ranks 1-2")
	ui.click_square(Vector2i(1, 0))
	await ui.frames(1)
	assert_eq(ui.board().token_square(king.uid), Vector2i(1, 0), "the king moves off c1")
	# A swap (dropping a placed piece on another) only when both end on legal squares.
	ui.click(_stack())
	await ui.frames(1)
	ui.click_square(Vector2i(3, 1))
	await ui.frames(1)
	var pawn: PieceData = ui.screen()._piece_on(Vector2i(3, 1))
	var board := ui.board()
	board._drop_data(board.square_centre(Vector2i(3, 1)), {"roster_piece": king})
	await ui.frames(1)
	assert_eq(_message(), "Pawns can only start on rank 2", "the pawn can't take the king's rank-1 square")
	assert_eq(board.token_square(king.uid), Vector2i(1, 0))
	assert_eq(board.token_square(pawn.uid), Vector2i(3, 1))
	var knight: PieceData = ui._benched_row("knight").piece
	board._drop_data(board.square_centre(Vector2i(4, 0)), {"roster_piece": knight})
	await ui.frames(1)
	board._drop_data(board.square_centre(Vector2i(4, 0)), {"roster_piece": king})
	await ui.frames(1)
	assert_eq(board.token_square(king.uid), Vector2i(4, 0), "a legal swap")
	assert_eq(board.token_square(knight.uid), Vector2i(1, 0))
	ui.click(_row_of(king))
	await ui.frames(1)
	ui.click_square(Vector2i(0, 1))
	await ui.frames(1)
	assert_eq(board.token_square(king.uid), Vector2i(0, 1), "and onto rank 2")
	assert_true(ui.press(ui.button("Start match")))
	assert_true(await ui.wait_screen("MATCH"))
	var placed: Array = Game.match_setup["player"]["roster"].filter(func(entry: Dictionary) -> bool: return entry["piece"].type == "king")
	assert_eq(placed[0]["square"], Vector2i(0, 1), "the match starts with the king there")


func test_sinkholes_are_drawn_on_the_setup_board() -> void:
	await _to_setup(func(run: RunSession) -> void: run.artifacts.append("holes"))
	var holes := Game.run.match_holes()
	assert_false(holes.is_empty(), "Sinkholes rolls the holes at setup")
	assert_eq(_sorted(ui.board().holes), _sorted(holes), "the setup board shows them")
	var legends := ui.find_all(ui.screen(), BoardLegend)
	assert_eq(legends.size(), 1, "with a hole legend")
	assert_true(legends[0].holes_only)
	assert_true(ui.press(ui.button("Start match")))
	assert_true(await ui.wait_screen("MATCH"))
	assert_eq(_sorted(ui.game().holes()), _sorted(holes), "the match has exactly those holes")


func test_no_hole_legend_without_sinkholes() -> void:
	# The first seed whose first opponent has no Sinkholes (the player has none either).
	var found := false
	for run_seed in range(1, 40):
		Game.new_run(run_seed)
		Game.run.choose_piece_set("standard")
		if Game.run.phase_name() == "ARTIFACT_SELECT":
			Game.run.choose_artifacts([])
		Game.run.choose_node(Game.run.available_nodes()[0])
		if Game.run.match_holes().is_empty():
			found = true
			break
	assert_true(found, "some seed has a match without Sinkholes")
	assert_does_not_have(Game.run.artifacts, "holes")
	Game.show_phase()
	assert_true(await ui.wait_screen("MATCH_SETUP"))
	assert_eq(ui.board().holes, [] as Array[Vector2i])
	assert_eq(ui.find_all(ui.screen(), BoardLegend).size(), 0)


## Seed 11 to the L2 shop with `points` training points.
func _to_shop(points: int) -> void:
	Game.new_run(11)
	Game.run.choose_piece_set("standard")
	Game.run.choose_node("M1")
	Game.run.build_match_setup(Game.run.default_roster())
	Game.run.finish_match({"winner": 0, "reason": "score", "scores": [10, 4]})
	Game.run.skip_reward()
	Game.run.choose_node("L2")
	Game.run.points = points
	Game.show_phase()
	assert_true(await ui.wait_screen("SHOP"))


func _throne_button() -> Button:
	for button: Button in ui.find_all(ui.screen(), Button):
		if button.tooltip_text.begins_with("Travel Throne"):
			return button
	return null


func test_shop_sells_the_travel_throne() -> void:
	await _to_shop(5)
	assert_has(_texts(ui.screen()), "ARTIFACTS")
	assert_has(_texts(ui.screen()), "Travel Throne")
	var buy := _throne_button()
	assert_not_null(buy)
	assert_eq(buy.text, "Buy · 3 pt")
	var keys: Array = ui.screen()._offer_buttons
	var offers := Game.run.shop_offers()
	# Upgrade offers (Called Up, random-piece-pool spec) sit between pieces and artifacts.
	assert_eq(keys.find(buy), offers["cards"].size() + offers["pieces"].size() + offers["upgrades"].size(),
		"the artifact's number key comes after the cards, pieces and upgrades")
	assert_true(keys[-1].text.begins_with("Choose a card"), "card removal stays the last offer key")
	assert_true(ui.press(buy))
	await ui.frames(2)
	assert_has(Game.run.artifacts, "free_king")
	assert_eq(Game.run.points, 2)
	assert_eq(_throne_button().text, "Sold")
	assert_true(_throne_button().disabled)
	var hud: RunHud = ui.find_all(ui.main, RunHud)[0]
	assert_has(_texts(hud), "Travel Throne", "the run bar lists it")


func test_shop_travel_throne_needs_the_points() -> void:
	await _to_shop(2)
	var buy := _throne_button()
	assert_true(buy.disabled)
	assert_eq(buy.text, Ui.need_points(3))
	assert_does_not_have(Game.run.artifacts, "free_king")


func _cursor() -> Control:
	return ui.screen()._cursor


## Tab moves keyboard focus around the whole screen; the cursor is never on that
## path unless it carries a piece, and keys meant for it do nothing harmful when it doesn't.
func test_the_cursor_takes_focus_only_while_carrying() -> void:
	await _to_setup()
	await _bench_all()
	var knight: RosterRow = ui._benched_row("knight")
	knight.grab_focus()
	await _send_action(&"ui_accept")
	assert_true(_cursor().has_focus(), "Enter carries the knight")
	await _send_action(&"ui_cancel")
	assert_false(_cursor().has_focus(), "Esc puts it back")
	assert_eq(_cursor().focus_mode, Control.FOCUS_NONE, "the cursor can't be focused with nothing carried")
	_stack().grab_focus()
	for i in 40:
		await _send_action(&"ui_focus_next")
		assert_false(_cursor().has_focus(), "Tab never lands on the cursor (step %d)" % i)
	# Keys sent straight to the idle cursor: no error, nothing moves.
	var square: Vector2i = _cursor().square
	for action: StringName in [&"ui_left", &"ui_up", &"ui_accept", &"ui_cancel"]:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = true
		_cursor()._gui_input(event)
	await ui.frames(1)
	assert_eq(_cursor().square, square)
	assert_null(ui.screen()._selected)


func test_a_carried_stack_pawn_keeps_the_stack_chosen() -> void:
	await _to_setup()
	await _bench_all()
	var first := _stack().piece
	ui.click(_stack())
	await ui.frames(1)
	ui.click_square(Vector2i(0, 1))
	await ui.frames(1)
	var second := _stack().piece
	ui.click(_stack())
	await ui.frames(1)
	assert_eq(ui.screen()._selected, second)
	ui.click_square(Vector2i(0, 1))  # benches the first pawn while the second is carried
	await ui.frames(1)
	assert_null(ui.board().token(first.uid))
	assert_eq(ui.screen()._selected, second, "still carrying the second pawn")
	assert_eq(_stack().piece, second, "the stack holds the carried pawn")
	assert_true(_stack().is_selected, "and stays chosen")
	ui.click(_stack())
	await ui.frames(1)
	assert_null(ui.screen()._selected, "a click on the stack puts the carried pawn back")


func _mouse(row: Control, pressed: bool, at: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	event.position = at
	row._gui_input(event)


func test_a_row_acts_on_release_inside_it() -> void:
	await _to_setup()
	await _bench_all()
	var row: RosterRow = ui._benched_row("knight")
	var knight := row.piece
	_mouse(row, true, row.size / 2.0)
	await ui.frames(1)
	assert_null(ui.screen()._selected, "a press alone does nothing (it may start a drag)")
	_mouse(row, false, row.size + Vector2(20, 20))
	await ui.frames(1)
	assert_null(ui.screen()._selected, "a release outside the row does nothing")
	_mouse(row, true, row.size / 2.0)
	_mouse(row, false, row.size / 2.0)
	await ui.frames(1)
	assert_eq(ui.screen()._selected, knight, "a release inside picks the piece up")


func test_dragging_a_chosen_piece_keeps_it_chosen() -> void:
	await _to_setup()
	await _bench_all()
	var row: RosterRow = ui._benched_row("knight")
	var knight := row.piece
	ui.click(row)
	await ui.frames(1)
	assert_eq(ui.screen()._selected, knight)
	row = _row_of(knight)
	row.force_drag({}, null)
	assert_eq(row._get_drag_data(Vector2.ZERO), {"roster_piece": knight})
	await ui.frames(2)
	ui.main.get_viewport().gui_cancel_drag()
	assert_eq(ui.screen()._selected, knight, "the drag did not toggle it off")


func test_travel_throne_king_by_drag_and_keyboard() -> void:
	await _to_setup(func(run: RunSession) -> void: run.artifacts.append("free_king"))
	await _bench_all()
	var king := _king()
	var board := ui.board()
	var row := _row_of(king)
	row.force_drag({}, null)
	var data: Variant = row._get_drag_data(Vector2.ZERO)
	assert_eq(data, {"roster_piece": king}, "the king's row drags")
	await ui.frames(2)
	board._drop_data(board.square_centre(Vector2i(5, 1)), data)
	ui.main.get_viewport().gui_cancel_drag()
	await ui.frames(1)
	assert_eq(board.token_square(king.uid), Vector2i(5, 1), "dropped on f2")
	_row_of(king).grab_focus()
	await _send_action(&"ui_accept")
	assert_true(_cursor().has_focus(), "Enter carries the king")
	assert_eq(_cursor().square, Vector2i(5, 1), "from its own square")
	await _send_action(&"ui_down")
	await _send_action(&"ui_left")
	await _send_action(&"ui_accept")
	assert_eq(board.token_square(king.uid), Vector2i(4, 0), "Enter sets it down on e1")


func test_board_clicks_swap_a_carried_placed_piece_like_a_drop() -> void:
	await _to_setup(func(run: RunSession) -> void: run.artifacts.append("free_king"))
	await _bench_all()
	var king := _king()
	var knight: PieceData = ui._benched_row("knight").piece
	ui.click(ui._benched_row("knight"))
	await ui.frames(1)
	ui.click_square(Vector2i(4, 0))
	await ui.frames(1)
	ui.click(_stack())
	await ui.frames(1)
	ui.click_square(Vector2i(3, 1))
	await ui.frames(1)
	var pawn: PieceData = ui.screen()._piece_on(Vector2i(3, 1))
	ui.click_square(Game.run.king_square())  # picks the king up
	await ui.frames(1)
	ui.click_square(Vector2i(3, 1))
	await ui.frames(1)
	assert_eq(_message(), "Pawns can only start on rank 2", "the pawn can't take c1")
	assert_eq(ui.board().token_square(pawn.uid), Vector2i(3, 1), "nothing benched or moved")
	assert_eq(ui.screen()._selected, king)
	ui.click_square(Vector2i(4, 0))
	await ui.frames(1)
	assert_eq(ui.board().token_square(king.uid), Vector2i(4, 0), "a legal swap")
	assert_eq(ui.board().token_square(knight.uid), Game.run.king_square())
	# With nothing carried, a click on a placed piece still benches it.
	ui.click_square(Vector2i(3, 1))
	await ui.frames(1)
	assert_null(ui.board().token(pawn.uid))


func test_keyboard_focus_scrolls_the_stack_into_view() -> void:
	await _to_setup()
	var scroll: ScrollContainer = ui.screen()._list_scroll
	_stack().grab_focus()
	await ui.frames(3)
	var window := scroll.get_global_rect()
	var rect := _stack().get_global_rect()
	assert_true(rect.position.y >= window.position.y - 0.5 and rect.end.y <= window.end.y + 0.5, "the focused stack row is in the list's window")
