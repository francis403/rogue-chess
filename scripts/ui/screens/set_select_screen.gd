extends Control
## The start screen (D89–D96): two rows of card-like tiles, the PIECE POOL (which pieces
## the run starts with) and the PIECE SET (how every piece plays). Each row holds
## `ux.json: start_select.tiles_per_row` tiles: the real choices, then locked
## placeholders (coming-soon piece pool options, "more to come" fillers). Default + Standard
## start selected; Start run begins the run with the chosen pair.
## Keyboard: Tab / arrows move, Enter or Space picks the focused tile, 1–4 pick an
## piece pool option, 5–8 a piece set, Enter on Start run starts.

const PIECE_ORDER: Array[String] = ["king", "queen", "rook", "bishop", "knight", "pawn"]
const BOSS_LOCK := "Locked · Beat the boss to unlock"
const SOON_LOCK := "Coming soon"
const MORE_LOCK := "Locked · More to come"
## The status line's refusal for each lock (%s is the tile's name).
const REFUSALS := {
	BOSS_LOCK: "%s is locked: beat the boss to unlock it",
	SOON_LOCK: "%s is coming soon: it can't be played yet",
	MORE_LOCK: "%s: this slot is locked until a later update",
}
## The set tiles' tooltip line about the worth strip.
const WORTH_TIP := "Under each piece: its worth, the pick cost and the points for capturing it."
## Locked tokens dim (the text keeps its contrast).
const LOCKED_TOKEN_ALPHA := 0.45
const PLACEHOLDER_TOKEN_ALPHA := 0.2

## One entry per tile and row: {"tile", "footer", "id" ("" for placeholders), "name", "refusal" ("" if pickable)}.
var _piece_pool_option_slots: Array[Dictionary] = []
var _set_slots: Array[Dictionary] = []
## Tiles per row (ux.json start_select): key caps, number keys and the key hint all use it.
var _per_row: int = 0
var _piece_pool_option_id: String = ""
var _set_id: String = ""
var _status: Label
var _start: Button
var _has_started: bool = false


func _ready() -> void:
	var run := Game.run
	_piece_pool_option_id = run.default_piece_pool_option()
	_set_id = String(GameConfig.value("piece_sets", "default_unlocked")[0])
	var body := Ui.frame(self, "New run · step 1", "Choose your piece pool and piece set")
	var block := Ui.centre_block(body, Metrics.M)
	_per_row = int(GameConfig.value("ux", "start_select")["tiles_per_row"])
	block.add_child(_row_heading("Piece pool", "the pieces you start the run with"))
	block.add_child(_tile_row(_piece_pool_option_entries(), _piece_pool_option_slots, 0))
	block.add_child(_row_heading("Piece set", "how every piece you own plays, including pieces you buy"))
	block.add_child(_tile_row(_set_entries(), _set_slots, _per_row))
	# Back | refusals and the key hint | Start run: one line under the tiles, so
	# both rows fit 1280x720 with Large text.
	var actions := Ui.hbox(Metrics.M)
	block.add_child(actions)
	var back := Ui.button("Back to title", "QuietButton")
	back.pressed.connect(func() -> void: Game.show_title())
	actions.add_child(back)
	_status = Ui.status_label()
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(_status)
	actions.add_child(Ui.label("1–%d piece pool · %d–%d piece set" % [_per_row, _per_row + 1, _per_row * 2], "Caption"))
	_start = Ui.button("Start run", "PrimaryButton")
	_start.custom_minimum_size = Vector2(Metrics.START_BUTTON_WIDTH, Metrics.BUTTON_HEIGHT_LARGE)
	_start.set_meta("sfx", "none")
	_start.pressed.connect(_start_run)
	actions.add_child(_start)
	_refresh()
	A11y.focus_all(self)
	A11y.focus_first([_start])


func _unhandled_input(event: InputEvent) -> void:
	var index := A11y.number_key(event)
	if index < 0:
		return
	if index < _per_row:
		get_viewport().set_input_as_handled()
		_pick(_piece_pool_option_slots, index)
	elif index < 2 * _per_row:
		get_viewport().set_input_as_handled()
		_pick(_set_slots, index - _per_row)


## "PIECE POOL  the pieces you start the run with", left-aligned over its row.
func _row_heading(title: String, hint: String) -> HBoxContainer:
	var row := Ui.hbox(Metrics.M)
	row.add_child(Ui.label(title.to_upper(), "Eyebrow"))
	row.add_child(Ui.label(hint, "Caption"))
	return row


## The tile entries of the piece pool option row: playable piece pool options, coming_soon, then fillers (D96).
func _piece_pool_option_entries() -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	for piece_pool_option in Game.run.available_piece_pool_options():
		entries.append({"id": piece_pool_option["id"], "name": piece_pool_option["name"], "desc": piece_pool_option["desc"], "is_locked": piece_pool_option["locked"],
			"lock": BOSS_LOCK, "tokens": _piece_pool_option_tokens(piece_pool_option["pieces"]), "lines": _piece_pool_option_lines(piece_pool_option)})
	for piece_pool_option: Dictionary in GameConfig.data("piece_pool_options")["coming_soon"]:
		entries.append({"id": "", "name": piece_pool_option["name"], "desc": piece_pool_option["desc"], "is_locked": true,
			"lock": SOON_LOCK, "tokens": _placeholder_tokens(), "lines": Array(String(piece_pool_option["desc"]).split(". ", false))})
	while entries.size() < _per_row:
		entries.append(_filler("piece_pool_option"))
	return entries.slice(0, _per_row)


## The tile entries of the piece set row: the sets, then fillers.
func _set_entries() -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	for piece_set in Game.run.available_piece_sets():
		entries.append({"id": piece_set["id"], "name": piece_set["name"], "desc": "%s\n%s" % [piece_set["desc"], WORTH_TIP], "is_locked": piece_set["locked"],
			"lock": BOSS_LOCK, "tokens": _worth_tokens(piece_set["id"]), "lines": _set_lines(piece_set["id"])})
	while entries.size() < _per_row:
		entries.append(_filler("piece set"))
	return entries.slice(0, _per_row)


## A locked "More to come" placeholder entry for a row of `kind` (D96).
func _filler(kind: String) -> Dictionary:
	return {"id": "", "name": "More to come", "desc": "Another %s will join this row in a later update." % kind,
		"is_locked": true, "lock": MORE_LOCK, "tokens": _placeholder_tokens(), "lines": ["Not playable yet."]}


## A row of tiles; key caps count from key_offset + 1.
func _tile_row(entries: Array[Dictionary], slots: Array[Dictionary], key_offset: int) -> HBoxContainer:
	var row := Ui.hbox(Metrics.M)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	for index in entries.size():
		var slot := _tile(entries[index], key_offset + index + 1)
		slot["tile"].pressed.connect(_pick.bind(slots, index))
		slots.append(slot)
		row.add_child(slot["tile"])
	return row


## A card-like tile: name and key cap, a token strip, short rule lines, a footer
## ("Selected", "Pick", or why it is locked). Tiles of a row stretch to the tallest.
func _tile(entry: Dictionary, key: int) -> Dictionary:
	var tile := SelectTile.new()
	tile.custom_minimum_size.x = Metrics.START_TILE_WIDTH
	tile.padding = Metrics.M
	tile.is_locked = entry["is_locked"]
	var refusal := ""
	if entry["is_locked"]:
		refusal = String(REFUSALS[entry["lock"]]) % entry["name"]
		tile.tooltip_text = "%s\n%s" % [entry["desc"], entry["lock"]]
	else:
		tile.tooltip_text = "%s\nClick, Enter or %d to pick" % [entry["desc"], key]
	var column := Ui.vbox(Metrics.XS)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tile.add_child(column)
	var title := Ui.hbox(Metrics.S)
	title.add_child(Ui.label(entry["name"], "H2"))
	title.add_child(Ui.spacer())
	title.add_child(Ui.key_cap(str(key)))
	column.add_child(title)
	var strip: HBoxContainer = entry["tokens"]
	if entry["is_locked"] and entry["id"] != "":
		strip.modulate.a = LOCKED_TOKEN_ALPHA
	column.add_child(strip)
	column.add_child(Ui.gap(Metrics.XS))
	column.add_child(_rule_lines(entry["lines"]))
	column.add_child(Ui.spacer())
	column.add_child(Ui.rule(Palette.RULE_SOFT))
	var footer := Ui.label(entry["lock"] if entry["is_locked"] else "Pick", "Strong", Palette.OXBLOOD_INK if entry["is_locked"] else Palette.IVORY_SOFT)
	column.add_child(footer)
	return {"tile": tile, "footer": footer, "id": entry["id"], "name": entry["name"], "refusal": refusal}


## One short line per rule, with a brass bullet.
func _rule_lines(lines: Array) -> VBoxContainer:
	var column := Ui.vbox(0)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for line: String in lines:
		var row := Ui.hbox(Metrics.S)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var bullet := Ui.label("·", "Strong", Palette.BRASS)
		bullet.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		row.add_child(bullet)
		row.add_child(Ui.wrapped(line.trim_suffix(".") + ".", "Body", Metrics.START_TILE_WIDTH - 2 * Metrics.M - Metrics.L))
		column.add_child(row)
	return column


## An piece pool option's rules as RunSession gives them (D91, D93): where its pawns start, its
## starting deck size (the strip shows its pieces).
func _piece_pool_option_lines(piece_pool_option: Dictionary) -> Array[String]:
	return ["Pawns start on %s" % RunSession.pawn_ranks_text(piece_pool_option["pawn_ranks"]), "Starting deck: %d cards" % piece_pool_option["deck_size"]]


## A piece set's rules, from config/piece_sets.json.
func _set_lines(set_id: String) -> Array[String]:
	var data: Dictionary = GameConfig.data("piece_sets")["sets"][set_id]
	var modifier := int(data.get("value_modifier", 0))
	var lines: Array[String] = ["Classic piece worth" if modifier == 0 else "Each piece is worth %d less" % -modifier]
	if data.has("burn_turns"):
		lines.append("Burns %d turns once moved" % int(data["burn_turns"]))
	else:
		lines.append("Nothing burns: the steady set")
	if data.has("capture_bonus"):
		lines.append("Burning captures: +%d points" % int(data["capture_bonus"]))
	return lines


## The piece pool option's pieces, each with how many it holds under it.
func _piece_pool_option_tokens(collection: Array) -> HBoxContainer:
	var row := _strip()
	for piece_type in PIECE_ORDER:
		var count := collection.count(piece_type)
		if count > 0:
			row.add_child(_token_cell(PieceData.new(piece_type), "×%d" % count))
	return row


## Each piece of the set with its capture worth under it.
func _worth_tokens(set_id: String) -> HBoxContainer:
	var row := _strip()
	for piece_type in PIECE_ORDER:
		var data := PieceData.new(piece_type, set_id)
		row.add_child(_token_cell(data, "king" if piece_type == "king" else str(data.value())))
	return row


## A faint pawn with a "?": the same height as a real strip, so rows stay even.
func _placeholder_tokens() -> HBoxContainer:
	var row := _strip()
	var cell := _token_cell(PieceData.new("pawn"), "?")
	cell.get_child(0).modulate.a = PLACEHOLDER_TOKEN_ALPHA
	row.add_child(cell)
	return row


## An empty token strip that leaves the mouse (and the tooltip) to its tile.
func _strip() -> HBoxContainer:
	var row := Ui.hbox(Metrics.XS)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return row


## A token with a caption centred under it (a count or a worth).
func _token_cell(data: PieceData, caption: String) -> VBoxContainer:
	var cell := Ui.vbox(0)
	cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cell.custom_minimum_size.x = Metrics.START_TOKEN
	cell.add_child(PieceToken.create(Metrics.START_TOKEN, data))
	var text := Ui.label(caption, "Caption")
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cell.add_child(text)
	return cell


## Selects the tile in its row (radio), or refuses a locked one with its reason.
func _pick(slots: Array[Dictionary], index: int) -> void:
	if _has_started:
		return
	var slot := slots[index]
	if slot["refusal"] != "":
		Feel.refuse(slot["tile"], _status, slot["refusal"])
		return
	if is_same(slots, _piece_pool_option_slots):
		_piece_pool_option_id = slot["id"]
	else:
		_set_id = slot["id"]
	_status.text = ""
	Sfx.play("ui_toggle")
	Feel.pop(slot["tile"], 1.03)
	_refresh()


func _refresh() -> void:
	for slots: Array[Dictionary] in [_piece_pool_option_slots, _set_slots]:
		var chosen := _piece_pool_option_id if is_same(slots, _piece_pool_option_slots) else _set_id
		for slot in slots:
			if slot["refusal"] != "":
				continue
			var is_chosen: bool = slot["id"] == chosen
			slot["tile"].is_selected = is_chosen
			slot["footer"].text = "Selected" if is_chosen else "Pick"
			slot["footer"].add_theme_color_override("font_color", Palette.BRASS if is_chosen else Palette.IVORY_SOFT)


func _start_run() -> void:
	if _has_started:
		return
	var result := Game.run.choose_piece_set(_set_id, _piece_pool_option_id)
	if not result["ok"]:
		Feel.refuse(_start, _status, result["error"])
		return
	_has_started = true
	Sfx.play("ui_confirm")
	for slot in _piece_pool_option_slots + _set_slots:
		if slot["tile"].is_selected:
			Feel.pop(slot["tile"], 1.03)
	create_tween().tween_callback(Game.show_phase).set_delay(Motion.time("chosen_pause"))
