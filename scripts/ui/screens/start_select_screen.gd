class_name StartSelectScreen
extends Control
## One step of a new run (D100): a row of `ux.json: start_select.tiles_per_row`
## card-like tiles, the real choices then locked placeholders (D96). The current
## choice starts selected and focused; picking an unlocked tile confirms it and
## moves on, a locked one refuses with its reason. Subclasses give the step's
## texts, tiles and RunSession action.
## Keyboard: Tab / arrows move, Enter or Space picks the focused tile, 1–4 pick directly.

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
## Locked tokens dim (the text keeps its contrast).
const LOCKED_TOKEN_ALPHA := 0.45
const PLACEHOLDER_TOKEN_ALPHA := 0.2

## One entry per tile: {"tile", "footer", "id" ("" for placeholders), "name", "refusal" ("" if pickable)}.
var _slots: Array[Dictionary] = []
var _per_row: int = 0
var _selected_id: String = ""
var _status: Label
var _has_chosen: bool = false


func _ready() -> void:
	_per_row = int(GameConfig.value("ux", "start_select")["tiles_per_row"])
	_selected_id = _initial_id()
	var body := Ui.frame(self, _eyebrow(), _title(), _subtitle())
	var block := Ui.centre_block(body)
	block.add_child(_tile_row(_entries()))
	_status = Ui.status_label()
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	block.add_child(_status)
	var actions := Ui.actions(block)
	actions.add_child(Ui.label("Enter or 1–%d picks" % _per_row, "Caption"))
	var back := Ui.button(_back_text(), "QuietButton")
	back.pressed.connect(func() -> void:
		if not _has_chosen:
			_back())
	actions.add_child(back)
	_refresh()
	A11y.focus_all(self)
	A11y.focus_first(_slots.filter(func(slot: Dictionary) -> bool: return slot["id"] == _selected_id).map(func(slot: Dictionary) -> Control: return slot["tile"]))


func _unhandled_input(event: InputEvent) -> void:
	var index := A11y.number_key(event)
	if index >= 0 and index < _slots.size():
		get_viewport().set_input_as_handled()
		_pick(index)


# --- What a step provides ---------------------------------------------------------

func _eyebrow() -> String:
	return ""


func _title() -> String:
	return ""


func _subtitle() -> String:
	return ""


func _back_text() -> String:
	return "Back to title"


func _back() -> void:
	Game.show_title()


## The id selected when the screen opens.
func _initial_id() -> String:
	return ""


## The tiles' entries: {"id", "name", "desc", "is_locked", "lock", "tokens", "lines"}.
func _entries() -> Array[Dictionary]:
	return []


## The RunSession action for a picked id: {"ok", "error"}.
func _confirm(_id: String) -> Dictionary:
	return {"ok": false, "error": ""}


# --- Shared tile building -----------------------------------------------------------

## The real entries, then "More to come" fillers up to tiles_per_row (D96).
func _fill_row(entries: Array[Dictionary], kind: String) -> Array[Dictionary]:
	while entries.size() < _per_row:
		entries.append({"id": "", "name": "More to come", "desc": "Another %s will join this row in a later update." % kind,
			"is_locked": true, "lock": MORE_LOCK, "tokens": _placeholder_tokens(), "lines": ["Not playable yet."]})
	return entries.slice(0, _per_row)


func _tile_row(entries: Array[Dictionary]) -> HBoxContainer:
	var row := Ui.hbox(Metrics.M)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	for index in entries.size():
		var slot := _tile(entries[index], index + 1)
		slot["tile"].pressed.connect(_pick.bind(index))
		_slots.append(slot)
		row.add_child(slot["tile"])
	return row


## A card-like tile: name and key cap, a token strip, short rule lines, a footer
## ("Selected", "Pick", or why it is locked). Tiles of a row stretch to the tallest.
func _tile(entry: Dictionary, key: int) -> Dictionary:
	var tile := SelectTile.new()
	tile.custom_minimum_size.x = Metrics.START_TILE_WIDTH
	tile.size_flags_vertical = Control.SIZE_FILL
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


## A faint pawn with a "?": the same height as a real strip, so tiles stay even.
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


# --- Picking ------------------------------------------------------------------------

## Confirms an unlocked tile and moves on (once), or refuses a locked one with its reason.
func _pick(index: int) -> void:
	if _has_chosen:
		return
	var slot := _slots[index]
	if slot["refusal"] != "":
		Feel.refuse(slot["tile"], _status, slot["refusal"])
		return
	var result := _confirm(slot["id"])
	if not result["ok"]:
		Feel.refuse(slot["tile"], _status, result["error"])
		return
	_has_chosen = true
	_selected_id = slot["id"]
	_status.text = ""
	_refresh()
	Sfx.play("ui_confirm")
	Feel.pop(slot["tile"], 1.03)
	create_tween().tween_callback(Game.show_phase).set_delay(Motion.time("chosen_pause"))


func _refresh() -> void:
	for slot in _slots:
		if slot["refusal"] != "":
			continue
		var is_chosen: bool = slot["id"] == _selected_id
		slot["tile"].is_selected = is_chosen
		slot["footer"].text = "Selected" if is_chosen else "Pick"
		slot["footer"].add_theme_color_override("font_color", Palette.BRASS if is_chosen else Palette.IVORY_SOFT)
