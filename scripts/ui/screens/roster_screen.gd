extends Control
## Match setup: pick pieces from this match's random pool (RunSession.deploy_pool()) within the budget and place them on your two back ranks.
## All validity comes from RunSession: validate_roster(), and allowed_deploy_squares()
## / deploy_square_error() for where each piece may start (D71–D77). Only legal
## free squares are highlighted; a click or drop anywhere else in the deploy zone
## is refused with the core's reason. Unupgraded pawns share one "Pawns ×N" stack
## row (D76). The king is locked on its square unless you own the Travel Throne.
## The coming match's holes (Sinkholes) are drawn before placement.
## Sound: picking a piece up (piece_pickup), setting it down (piece_land_* by weight),
## benching (ui_cancel), Auto (card_shuffle). Keyboard: Tab / arrows move through
## the collection; Enter on a benched piece (or the king) picks it up and puts a
## dashed square cursor on the board (SquareCursor, drawn above the BoardView):
## arrows walk the deploy squares, Enter sets the piece down, Esc puts it back.
## Enter on a placed piece benches it; Esc drops the current selection. The cursor
## stops only on squares legal for the carried piece.

var _roster: Array[Dictionary] = []
var _selected: PieceData
var _board: BoardView
var _list: VBoxContainer
var _meter: PipMeter
var _cost_label: Label
var _message: Label
var _start: Button
var _opponent: Dictionary
var _opponent_id: String = ""
var _is_starting: bool = false
var _cursor: SquareCursor
var _list_scroll: ScrollContainer

const OPPONENT_CARD := Vector2(56, 78)
## Gap between collection rows, and the room kept around them for the focus ring.
const LIST_GAP := 6
## Board tokens (and the keyboard cursor's ghost).
const ROSTER_TOKEN := 48
const RING_ROOM := 6


func _ready() -> void:
	var run := Game.run
	var info := run.current_node_info()
	_opponent_id = info["opponent"]
	_opponent = GameConfig.data("opponents")[_opponent_id]
	var body := Ui.frame(self, "Floor %d · match setup" % info["floor"], "Deploy your pieces",
		"Pawns start on %s, other pieces on rank %d. Click a piece, then a highlighted square, or drag it. Click a placed piece to bench it." % [
			_pawn_ranks_text(), int(GameConfig.value("match", "piece_rank")) + 1])
	var row := Ui.hbox(24)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(row)
	row.add_child(_collection_panel())
	row.add_child(_board_column())
	row.add_child(_opponent_panel())
	_roster = run.default_roster()
	_refresh()
	A11y.focus_all(self)
	A11y.focus_first([_start])


## Esc drops the selection; with nothing selected it falls through (main opens settings).
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and _selected != null:
		get_viewport().set_input_as_handled()
		_selected = null
		Sfx.play("ui_cancel")
		_refresh()


func _collection_panel() -> PanelContainer:
	var panel := Ui.panel("RaisedPanel")
	panel.custom_minimum_size = Vector2(280, 0)
	var column := Ui.vbox(12)
	panel.add_child(column)
	column.add_child(Ui.label("COLLECTION", "Eyebrow"))
	column.add_child(Ui.wrapped(_pool_line(), "Caption", 210))
	column.add_child(_king_legend())
	# The list scrolls, and its window is cut to whole rows (no row cut in half;
	# the scroll bar says there are more).
	var holder := Control.new()
	holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var scroll := ScrollContainer.new()
	_list_scroll = scroll
	scroll.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	# Keyboard focus on a row below the window (the pawn stack, near the end) scrolls to it.
	scroll.follow_focus = true
	_list = Ui.vbox(LIST_GAP)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# Room for the keyboard focus ring, which is drawn outside each row (the scroll clips).
	var ring_room := MarginContainer.new()
	ring_room.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side in ["left", "right", "top", "bottom"]:
		ring_room.add_theme_constant_override("margin_" + side, RING_ROOM)
	ring_room.add_child(_list)
	scroll.add_child(ring_room)
	holder.add_child(scroll)
	# Re-cut whenever the room or the rows change size (Large text, a theme
	# rebuild, a new window size): the rows' real height sets the window.
	holder.resized.connect(_fit_list)
	_list.resized.connect(_fit_list)
	column.add_child(holder)
	return panel


## Sizes the list's window to as many whole rows as its room holds, measured
## from a row's laid-out height (its minimum before the first layout).
func _fit_list() -> void:
	var holder := _list_scroll.get_parent() as Control
	var rows := _list.get_children().filter(func(row: Node) -> bool: return not row.is_queued_for_deletion())
	if rows.is_empty():
		_list_scroll.size.y = holder.size.y
		return
	var first := rows[0] as Control
	var step: float = maxf(first.size.y, first.get_combined_minimum_size().y) + LIST_GAP
	var count := clampi(floori((holder.size.y - RING_ROOM * 2 + LIST_GAP) / step), 1, rows.size())
	_list_scroll.offset_bottom = count * step - LIST_GAP + RING_ROOM * 2


## How many non-king pieces of the collection were drawn into this match's pool (D78).
func _pool_line() -> String:
	var not_king := func(p: PieceData) -> bool: return p.type != "king"
	return "Pool: %d of %d pieces drawn this match" % [
		Game.run.deploy_pool().filter(not_king).size(), Game.run.collection.filter(not_king).size()]


## Explains the star badge on the king and the dimmed tokens of placed pieces.
func _king_legend() -> HBoxContainer:
	var line := Ui.hbox(Metrics.S)
	line.tooltip_text = _king_hint()
	line.mouse_filter = Control.MOUSE_FILTER_PASS
	var star := Ui.label("★", "Strong", Palette.IVORY_FAINT)
	star.add_theme_font_override("font", UiFonts.symbols())
	star.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	line.add_child(star)
	var king_rule := "the Travel Throne lets you move it" if Game.run.has_free_king() else "it stays on %s" % _king_square_name()
	line.add_child(Ui.wrapped("Your king: free and always plays; %s. A dimmed token is already on the board." % king_rule, "Caption", 210))
	return line


## The ★ and king-row tooltip: where the king starts and whether it can move.
func _king_hint() -> String:
	if Game.run.has_free_king():
		return "★ marks your king: it costs nothing, always plays and can't be benched. With the Travel Throne, click it, then a highlighted square on ranks 1-%d, to move it." % _deploy_rows()
	return "★ marks your king: it costs nothing, always plays and starts on %s. The Travel Throne (shop) lets you move it." % _king_square_name()


func _king_square_name() -> String:
	var square := Game.run.king_square()
	return "%s%d" % [BoardView.FILES[square.x], square.y + 1]


## The king can't be picked up without the Travel Throne (D72).
func _is_locked(piece: PieceData) -> bool:
	return piece.type == "king" and not Game.run.has_free_king()


func _board_column() -> VBoxContainer:
	var column := Ui.vbox(12)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var budget := Ui.hbox(12)
	budget.alignment = BoxContainer.ALIGNMENT_CENTER
	budget.add_child(Ui.label("BUDGET", "Eyebrow"))
	_meter = PipMeter.new()
	_meter.total = Game.run.deploy_budget()
	_meter.is_round = false
	_meter.pip_size = Vector2(18, 12)
	_meter.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	budget.add_child(_meter)
	_cost_label = Ui.label("", "Strong")
	_cost_label.custom_minimum_size.x = 64
	budget.add_child(_cost_label)
	column.add_child(budget)
	_board = BoardView.new()
	_board.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_board.custom_minimum_size = Vector2(360, 360)
	_board.square_clicked.connect(_on_square_clicked)
	_board.piece_dropped.connect(_on_dropped)
	# The coming match's holes (R6), drawn before anything is placed.
	_board.holes = Game.run.match_holes()
	column.add_child(_board)
	if not _board.holes.is_empty():
		var legend := BoardLegend.new()
		legend.holes_only = true
		legend.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		column.add_child(legend)
		# The legend's row comes out of the board's minimum, so the column is no
		# taller than without it (720p with Large text has no room to spare).
		_board.custom_minimum_size.y -= BoardLegend.ROW + column.get_theme_constant("separation")
	_cursor = SquareCursor.new()
	_cursor.board = _board
	_cursor.rows = _deploy_rows()
	_cursor.can_take = _cursor_can_take
	_cursor.moved.connect(func() -> void: _show_cursor_hint())
	_cursor.confirmed.connect(_on_cursor_confirmed)
	_cursor.cancelled.connect(_on_cursor_cancelled)
	_board.add_child(_cursor)
	_message = Ui.label("", "Body")
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_message)
	var buttons := Ui.hbox(8)
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	var auto := Ui.button("Auto")
	auto.tooltip_text = "Fill a sensible default roster"
	auto.set_meta("sfx", "card_shuffle")
	auto.pressed.connect(func() -> void:
		_roster = Game.run.default_roster()
		_selected = null
		_refresh())
	buttons.add_child(auto)
	var clear := Ui.button("Bench all")
	clear.tooltip_text = "Take every piece but the king off the board"
	clear.set_meta("sfx", "ui_cancel")
	clear.pressed.connect(_bench_all)
	buttons.add_child(clear)
	_start = Ui.button("Start match", "PrimaryButton")
	_start.set_meta("sfx", "none")
	_start.tooltip_text = "Start the match with the pieces on the board"
	_start.custom_minimum_size.x = 180
	_start.pressed.connect(_start_match)
	buttons.add_child(_start)
	column.add_child(buttons)
	return column


func _opponent_panel() -> PanelContainer:
	var panel := Ui.panel("RaisedPanel")
	panel.custom_minimum_size = Vector2(280, 0)
	# Tighter than the other columns, so the boss's longer column still fits 720p with Large text.
	var column := Ui.vbox(Metrics.S)
	panel.add_child(column)
	column.add_child(Ui.label("YOUR OPPONENT", "Eyebrow"))
	column.add_child(Ui.label(_opponent["name"], "H2"))
	var difficulty_color := Palette.OXBLOOD_INK if Ui.is_boss(_opponent_id) else Palette.IVORY_SOFT
	var tags := Ui.hbox(4)
	tags.add_child(Ui.chip(_opponent["difficulty"], difficulty_color))
	tags.add_child(Ui.chip("Looks %d ahead" % int(_opponent["search_depth"]), Palette.IVORY_SOFT, "Search depth of the opponent's move planning"))
	column.add_child(tags)
	column.add_child(Ui.label("PIECES", "Eyebrow"))
	var pieces := HFlowContainer.new()
	pieces.add_theme_constant_override("h_separation", 4)
	pieces.add_theme_constant_override("v_separation", 4)
	var worth := 0
	for entry in _opponent["pieces"]:
		var token := PieceToken.create(30, PieceData.new(entry["type"]), 1)
		pieces.add_child(token)
		token.mouse_filter = Control.MOUSE_FILTER_PASS  # after _ready, so the tooltip shows
		worth += GameConfig.piece_value(entry["type"])
	column.add_child(pieces)
	var material := Ui.label("%d points of material on the board" % worth, "Caption")
	material.tooltip_text = "Capturing a piece scores its value; first to %d points (or to take the king) wins" % int(GameConfig.value("match", "target_score"))
	material.mouse_filter = Control.MOUSE_FILTER_PASS
	column.add_child(material)
	column.add_child(Ui.label("DECK", "Eyebrow"))
	var deck := HFlowContainer.new()
	deck.add_theme_constant_override("h_separation", Metrics.XS + 2)
	deck.add_theme_constant_override("v_separation", Metrics.XS + 2)
	for card_type: String in _opponent["deck"]:
		var view := CardView.create(CardData.new(card_type), OPPONENT_CARD)
		view.is_interactive = false
		view.is_inspectable = true
		# Too small for a ≥ 12 px cost figure: the cost is in the tooltip.
		view.show_cost = false
		deck.add_child(view)
	column.add_child(deck)
	column.add_child(Ui.label("ARTIFACTS", "Eyebrow"))
	var count := int(_opponent["artifact_count"])
	var artifact_text := "None" if count == 0 else "%d random artifact%s, revealed when the match starts" % [count, "" if count == 1 else "s"]
	column.add_child(Ui.wrapped(artifact_text, "Body" if count == 0 else "Strong", 240))
	# The stakes close the column at the bottom (like the map's legend), so it
	# ends on something you need instead of empty space.
	column.add_child(Ui.spacer())
	var stakes := Ui.wrapped("To win: reach %d points first, or take their king. A win pays +%d training points and a card." % [
		int(GameConfig.value("match", "target_score")), int(GameConfig.value("economy", "win_points"))], "Caption", 240)
	column.add_child(stakes)
	return panel


func _refresh() -> void:
	# The cursor only takes focus while it carries the selection.
	if _selected == null or not _cursor.has_focus():
		_cursor.put_down()
	_refresh_list()
	_refresh_board()
	var cost := 0
	for entry in _roster:
		cost += (entry["piece"] as PieceData).deploy_cost()
	_meter.value = cost
	_cost_label.text = "%d / %d" % [cost, Game.run.deploy_budget()]
	var validation := Game.run.validate_roster(_roster)
	_start.disabled = not validation["ok"]
	if not validation["ok"]:
		_message.text = validation["error"]
		_message.add_theme_color_override("font_color", Palette.OXBLOOD_INK)
	elif _selected != null and _cursor.has_focus():
		_show_cursor_hint()
	elif _selected != null:
		_message.text = "Place your %s on a highlighted square" % Ui.piece_name(_selected.type).to_lower()
		_message.add_theme_color_override("font_color", Palette.BRASS)
	else:
		_message.text = "%d pieces ready · %d budget left" % [_roster.size(), Game.run.deploy_budget() - cost]
		_message.add_theme_color_override("font_color", Palette.IVORY_SOFT)


func _refresh_list() -> void:
	_fit_list.call_deferred()
	# Rows are rebuilt: keep keyboard focus on the same piece's row (or on the
	# stack, whose piece changes with every placement).
	var focused := (get_viewport().gui_get_focus_owner() if is_inside_tree() else null) as RosterRow
	var focus_visible := focused != null and focused.has_focus(true)
	Ui.clear(_list)
	var pieces := Game.run.deploy_pool()
	pieces.sort_custom(func(a: PieceData, b: PieceData) -> bool: return a.deploy_cost() > b.deploy_cost())
	var has_stack := false
	for piece: PieceData in pieces:
		var row: RosterRow
		if _is_stack_pawn(piece):
			if has_stack:
				continue
			has_stack = true
			row = _stack_row()
		else:
			row = _piece_row(piece)
		_list.add_child(row)
		if focused != null and (row.is_stack if focused.is_stack else row.piece == focused.piece):
			row.grab_focus(not focus_visible)


func _piece_row(piece: PieceData) -> RosterRow:
	var row := _row(piece)
	row.is_locked = _is_locked(piece)
	row.tooltip_text = Ui.piece_tooltip(piece) + ("\n" + _king_hint() if piece.type == "king" else "")
	var on_board := _square_of(piece) != BoardView.NO_SQUARE
	var detail := "Always plays" if piece.type == "king" else ("On the board" if on_board else "Benched")
	if piece.upgrade != "":
		detail = "%s · %s" % [Ui.upgrade_name("piece", piece.upgrade), detail]
	_fill_row(row, piece, Ui.piece_name(piece.type), detail, "free" if piece.type == "king" else str(piece.deploy_cost()),
		on_board and piece != _selected)
	return row


## Every unupgraded pawn in one row (D76). Its piece is the next benched one, so a
## click, a drag or Enter takes that pawn; null once they are all on the board.
func _stack_row() -> RosterRow:
	var pawns := Game.run.deploy_pool().filter(_is_stack_pawn)
	var benched := pawns.filter(func(pawn: PieceData) -> bool: return _square_of(pawn) == BoardView.NO_SQUARE)
	# A carried stack pawn stays the stack's piece (so the row stays chosen and a
	# click puts it back), else the next benched one.
	var next: PieceData = null
	if _selected != null and _is_stack_pawn(_selected):
		next = _selected
	elif not benched.is_empty():
		next = benched[0]
	var row := _row(next)
	row.is_stack = true
	row.tooltip_text = Ui.piece_tooltip(pawns[0]) + "\nClick, drag or press Enter to take the next pawn. Pawns start on %s." % _pawn_ranks_text()
	var detail := "All on the board" if benched.is_empty() else "%d of %d left to place" % [benched.size(), pawns.size()]
	_fill_row(row, pawns[0], "%s ×%d" % [Ui.piece_name("pawn") + "s", pawns.size()], detail, str(pawns[0].deploy_cost()), benched.is_empty())
	return row


## A bare collection row for `piece` (may be null: the empty pawn stack), wired
## to click, drag and Enter.
func _row(piece: PieceData) -> RosterRow:
	var row := RosterRow.new()
	row.padding = 8
	row.piece = piece
	row.is_selected = piece != null and piece == _selected
	row.pressed.connect(_on_row_pressed.bind(piece))
	# Deferred: the pick-up rebuilds the list, and this row is the drag's source.
	row.drag_started.connect(_pick.bind(piece), CONNECT_DEFERRED)
	row.gui_input.connect(func(event: InputEvent) -> void:
		if event.is_action_pressed("ui_accept"):
			row.accept_event()
			_on_row_key(piece))
	return row


## Token, name, detail caption and cost. Placed pieces dim their token only; the
## text keeps full contrast.
func _fill_row(row: RosterRow, shown: PieceData, title: String, detail: String, cost: String, is_dimmed: bool) -> void:
	var content := Ui.hbox(8)
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(content)
	var token := PieceToken.create(30, shown)
	token.is_locked = shown.type == "king"
	token.modulate.a = 0.5 if is_dimmed else 1.0
	content.add_child(token)
	var text := Ui.vbox(0)
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.add_child(Ui.label(title, "Strong"))
	text.add_child(Ui.label(detail, "Caption", Palette.BRASS if shown.upgrade != "" else Palette.IVORY_FAINT))
	content.add_child(text)
	content.add_child(Ui.label(cost, "Strong", Palette.BRASS))


## Unupgraded pawns are interchangeable: they share the stack row.
static func _is_stack_pawn(piece: PieceData) -> bool:
	return piece.type == "pawn" and piece.upgrade == ""


## Enter on a collection row: pick up a benched piece (or the king) and choose
## its square with the board cursor; bench a placed piece.
func _on_row_key(piece: PieceData) -> void:
	var refusal := _pick_refusal(piece)
	if not refusal.is_empty():
		Feel.refuse(_message, _message, refusal)
		return
	if piece.type != "king" and _square_of(piece) != BoardView.NO_SQUARE:
		_bench(piece)
		return
	var square := _square_of(piece) if piece.type == "king" else _first_free_square(piece)
	if square == BoardView.NO_SQUARE:
		var ranks := _pawn_ranks_text() if piece.type == "pawn" else "rank %d" % (int(GameConfig.value("match", "piece_rank")) + 1)
		Feel.refuse(_message, _message, "No free square left on %s: bench a %s first" % [ranks, "pawn" if piece.type == "pawn" else "piece"])
		return
	_selected = piece
	Sfx.play("piece_pickup")
	_cursor.carry(piece, square)
	_cursor.grab_focus()
	_refresh()


## The cursor stops only where Enter can do something: a free legal square, the
## carried piece's own square, or (for a piece already on the board, like the
## king) a placed piece to swap with when both end on legal squares.
func _cursor_can_take(square: Vector2i) -> bool:
	return _selected != null and _move_error(_selected, square).is_empty()


## Why `piece` can't be picked up from the list ("" if it can): the locked king,
## or the pawn stack with every pawn on the board.
func _pick_refusal(piece: PieceData) -> String:
	if piece == null:
		return "All your pawns are on the board"
	if _is_locked(piece):
		# Any square but its own gives the core's reason (D77).
		return Game.run.deploy_square_error(piece, BoardView.NO_SQUARE)
	return ""


## "" if `piece` may go to `square` (placing it, keeping it there, or swapping
## with the piece there), else the reason (the core's placement rules, D77).
func _move_error(piece: PieceData, square: Vector2i) -> String:
	var occupant := _piece_on(square)
	if occupant == piece:
		return ""
	var error := Game.run.deploy_square_error(piece, square)
	if not error.is_empty() or occupant == null:
		return error
	var origin := _square_of(piece)
	if origin == BoardView.NO_SQUARE:
		return "Square taken: click that piece to bench it first"
	return Game.run.deploy_square_error(occupant, origin)


## The message line says what Enter will do on the cursor's square.
func _show_cursor_hint() -> void:
	if _selected == null:
		return
	var occupant := _piece_on(_cursor.square)
	var carried := Ui.piece_name(_selected.type).to_lower()
	var action := "Enter places your %s" % carried
	if occupant == _selected:
		action = "Enter keeps your %s here" % carried
	elif occupant != null:
		action = "Enter swaps your %s with the %s" % [carried, Ui.piece_name(occupant.type).to_lower()]
	_message.text = "Arrows choose a square · %s · Esc puts it back" % action
	_message.add_theme_color_override("font_color", Palette.BRASS)


func _on_cursor_confirmed(square: Vector2i) -> void:
	var piece := _selected
	if piece == null:
		return
	# Same rules as dropping a dragged piece: place, put back, or swap.
	_on_dropped(square, {"roster_piece": piece})
	_focus_row(piece)


func _on_cursor_cancelled() -> void:
	var piece := _selected
	_selected = null
	Sfx.play("ui_cancel")
	_refresh()
	_focus_row(piece)


## Gives keyboard focus back to `piece`'s collection row (the stack for an unupgraded pawn).
func _focus_row(piece: PieceData) -> void:
	if piece == null:
		return
	for row: RosterRow in _list.get_children():
		if (row.is_stack if _is_stack_pawn(piece) else row.piece == piece) and not row.is_queued_for_deletion():
			row.grab_focus()
			return


## The free squares `piece` may start on (its own square aside).
func _free_legal_squares(piece: PieceData) -> Array[Vector2i]:
	var squares: Array[Vector2i] = []
	for square in Game.run.allowed_deploy_squares(piece):
		if _piece_on(square) == null:
			squares.append(square)
	return squares


## "rank 2" or, for a piece pool option with several pawn ranks (D91), "ranks 1-2".
func _pawn_ranks_text() -> String:
	return RunSession.pawn_ranks_text(Game.run.pawn_ranks())


## The first free square `piece` may start on: ranks in RunSession's order (a Pawn
## Horde fills rank 2, then rank 1, D91), centre files first.
func _first_free_square(piece: PieceData) -> Vector2i:
	var centre := (_board.board_size - 1) / 2.0
	var rank_order: Array[int] = []
	for square in Game.run.allowed_deploy_squares(piece):
		if not rank_order.has(square.y):
			rank_order.append(square.y)
	var squares := _free_legal_squares(piece)
	squares.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		if a.y != b.y:
			return rank_order.find(a.y) < rank_order.find(b.y)
		if absf(a.x - centre) != absf(b.x - centre):
			return absf(a.x - centre) < absf(b.x - centre)
		return a.x < b.x)
	return squares[0] if not squares.is_empty() else BoardView.NO_SQUARE


func _refresh_board() -> void:
	_board.clear_tokens()
	var zone: Array[Vector2i] = []
	for y in int(GameConfig.value("match", "deploy_rows")):
		for x in _board.board_size:
			zone.append(Vector2i(x, y))
	_board.zone = zone
	for entry in _opponent["pieces"]:
		var token := PieceToken.create(ROSTER_TOKEN, PieceData.new(entry["type"]), 1)
		token.modulate.a = 0.85
		_board.set_token("opponent_%d_%d" % [entry["square"][0], entry["square"][1]], token, Vector2i(int(entry["square"][0]), int(entry["square"][1])))
	for entry in _roster:
		var piece: PieceData = entry["piece"]
		var token := PieceToken.create(ROSTER_TOKEN, piece)
		token.is_locked = piece.type == "king"
		if piece == _selected:
			token.modulate.a = 0.5
		_board.set_token(piece.uid, token, entry["square"])
	# Only the legal free squares light up; drops anywhere in the zone still arrive
	# (and an illegal one is refused with the reason).
	var free: Array[Vector2i] = []
	if _selected != null:
		free = _free_legal_squares(_selected)
	_board.drop_squares = zone
	_board.set_highlights([], free, [], _square_of(_selected) if _selected != null else BoardView.NO_SQUARE)


func _on_row_pressed(piece: PieceData) -> void:
	var refusal := _pick_refusal(piece)
	if not refusal.is_empty():
		Feel.refuse(_message, _message, refusal)
		return
	if piece != _selected and piece.type != "king" and _square_of(piece) != BoardView.NO_SQUARE:
		_bench(piece)
		return
	_selected = null if piece == _selected else piece
	Sfx.play("piece_pickup" if _selected != null else "ui_cancel")
	_refresh()


## A drag from the list picks its piece up (never toggles it off), so the legal
## squares stay lit while it is carried.
func _pick(piece: PieceData) -> void:
	if piece == _selected or not is_inside_tree():
		return
	_selected = piece
	Sfx.play("piece_pickup")
	_refresh()


func _on_square_clicked(square: Vector2i) -> void:
	var occupant := _piece_on(square)
	if occupant != null:
		if occupant == _selected:
			return
		if _selected != null and _square_of(_selected) != BoardView.NO_SQUARE:
			# A placed piece is carried: swap, by the same rules as a drop.
			_on_dropped(square, {"roster_piece": _selected})
		elif occupant.type == "king":
			var refusal := _pick_refusal(occupant)
			if not refusal.is_empty():
				Feel.refuse(_message, _message, refusal)
				return
			_selected = occupant
			Sfx.play("piece_pickup")
			_refresh()
		else:
			_bench(occupant)
		return
	if _selected == null:
		Feel.refuse(_message, _message, "Pick a piece from your collection first")
		return
	if square.y >= _deploy_rows():
		Feel.refuse(_message, _message, "Pieces go on your back %d ranks" % _deploy_rows())
		return
	var error := Game.run.deploy_square_error(_selected, square)
	if not error.is_empty():
		Feel.refuse(_message, _message, error)
		return
	_place(_selected, square)


## Dropping onto a placed piece swaps the two if the dragged piece was on the board
## and both end on legal squares. An illegal drop is refused with the reason.
func _on_dropped(square: Vector2i, data: Variant) -> void:
	var piece: PieceData = data["roster_piece"]
	var occupant := _piece_on(square)
	if occupant == piece:
		_selected = null
		_refresh()
		return
	var error := _move_error(piece, square)
	if not error.is_empty():
		Feel.refuse(_message, _message, error)
		return
	if occupant != null:
		var origin := _square_of(piece)
		_remove(occupant)
		_roster.append({"piece": occupant, "square": origin})
	_place(piece, square)


func _deploy_rows() -> int:
	return int(GameConfig.value("match", "deploy_rows"))


func _place(piece: PieceData, square: Vector2i) -> void:
	_remove(piece)
	_roster.append({"piece": piece, "square": square})
	_selected = null
	_refresh()
	Sfx.play(_land_sound(piece.type))
	Feel.pop(_board.token(piece.uid), 1.2)


## Heavier pieces land with a heavier knock (same mapping as the match).
static func _land_sound(piece_type: String) -> String:
	match piece_type:
		"pawn", "knight":
			return "piece_land_light"
		"bishop", "rook":
			return "piece_land_medium"
	return "piece_land_heavy"


func _bench(piece: PieceData) -> void:
	Sfx.play("ui_cancel")
	_remove(piece)
	if _selected == piece:
		_selected = null
	_refresh()


func _bench_all() -> void:
	_roster.assign(_roster.filter(func(entry: Dictionary) -> bool: return entry["piece"].type == "king"))
	_selected = null
	_refresh()


func _remove(piece: PieceData) -> void:
	_roster.assign(_roster.filter(func(entry: Dictionary) -> bool: return entry["piece"] != piece))


func _square_of(piece: PieceData) -> Vector2i:
	for entry in _roster:
		if entry["piece"] == piece:
			return entry["square"]
	return BoardView.NO_SQUARE


func _piece_on(square: Vector2i) -> PieceData:
	for entry in _roster:
		if entry["square"] == square:
			return entry["piece"]
	return null


func _start_match() -> void:
	if _is_starting:
		return
	_is_starting = true
	var setup := Game.run.build_match_setup(_roster)
	if setup.has("ok"):
		_is_starting = false
		Feel.refuse(_message, _message, setup["error"])
		return
	Sfx.play("ui_confirm")
	Game.match_setup = setup
	Game.show_phase()


## The keyboard's square cursor over the roster board: a dashed ivory square (the
## same focus shape as the menu tiles) drawn above the BoardView's tokens. Arrows
## walk the deploy squares, Enter confirms, Esc cancels. Visible only while focused.
class SquareCursor extends Control:
	signal moved
	signal confirmed(square: Vector2i)
	signal cancelled

	const GHOST_ALPHA := 0.55

	var board: BoardView
	var rows: int = 2
	## square -> whether the cursor may stop there (set by the roster screen).
	var can_take: Callable = func(_square: Vector2i) -> bool: return true
	var square: Vector2i = BoardView.NO_SQUARE:
		set(value):
			square = value
			_place_ghost()
			queue_redraw()
	var _ghost: PieceToken

	## Starts carrying `piece` (shown as a translucent ghost token) from `start`;
	## only then can the cursor take focus.
	func carry(piece: PieceData, start: Vector2i) -> void:
		focus_mode = Control.FOCUS_ALL
		if is_instance_valid(_ghost):
			_ghost.queue_free()
		_ghost = PieceToken.create(ROSTER_TOKEN, piece)
		_ghost.modulate.a = GHOST_ALPHA
		_ghost.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_ghost)
		square = start

	## Nothing carried: drops focus and can't be reached with Tab.
	func put_down() -> void:
		if has_focus():
			release_focus()
		focus_mode = Control.FOCUS_NONE

	func _place_ghost() -> void:
		if not is_instance_valid(_ghost):
			return
		_ghost.visible = has_focus() and board.contains_square(square)
		if _ghost.visible:
			_ghost.position = board.square_centre(square) - _ghost.size / 2.0

	func _ready() -> void:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		focus_mode = Control.FOCUS_NONE
		z_index = 1
		for update: Signal in [focus_entered, focus_exited, board.resized]:
			update.connect(func() -> void:
				_place_ghost()
				queue_redraw())

	func _gui_input(event: InputEvent) -> void:
		var step := Vector2i.ZERO
		if event.is_action_pressed("ui_left"):
			step = Vector2i.LEFT
		elif event.is_action_pressed("ui_right"):
			step = Vector2i.RIGHT
		elif event.is_action_pressed("ui_up"):
			step = Vector2i(0, 1)  # up the screen is up the board (rank + 1)
		elif event.is_action_pressed("ui_down"):
			step = Vector2i(0, -1)
		elif event.is_action_pressed("ui_accept"):
			accept_event()
			confirmed.emit(square)
			return
		elif event.is_action_pressed("ui_cancel"):
			accept_event()
			cancelled.emit()
			return
		else:
			return
		accept_event()
		# Steps past squares it can't stop on (e.g. taken ones for a benched piece).
		var next := square + step
		while next.x >= 0 and next.x < board.board_size and next.y >= 0 and next.y < rows:
			if can_take.call(next):
				square = next
				Sfx.play("ui_hover")
				moved.emit()
				return
			next += step

	func _draw() -> void:
		if has_focus() and board.contains_square(square):
			# A dark under-stroke keeps the ivory dashes visible on the light squares.
			var rect := board.square_rect(square).grow(-3.0)
			draw_rect(rect, Palette.WALNUT_DEEP, false, 4.0)
			SelectTile.draw_dashed_ring(self, rect)
