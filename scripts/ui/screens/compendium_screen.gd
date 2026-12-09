extends Control
## The Compendium (docs/specs/compendium.md): a hub with three sub-menus (Cards
## Seen, Artifacts Seen, Pieces Seen). A sub-menu lists every entry of its kind
## in config order: seen ones with their art and name, the rest as locked "?"
## slots. Focusing or clicking a tile shows it in the detail panel on the right.
## Piece details add a movement diagram (MoveDiagram) beside the text. Long
## details scroll (mouse wheel, PgUp / PgDn).
## Esc or Back: list → hub → title; on the hub, keys 1-3 open a sub-menu.
## Reads MetaStore.seen only; never starts a run.

const KINDS := ["cards", "artifacts", "pieces"]
const KIND_TITLES := {"cards": "Cards Seen", "artifacts": "Artifacts Seen", "pieces": "Pieces Seen"}
const KIND_BLURBS := {"cards": "Costs, rules and card upgrades", "artifacts": "Passive effects that last a run",
	"pieces": "Movement, worth and piece upgrades"}
## Tall enough for a two-line name ("Bounty Hunter") with Large text, so rows stay even.
const TILE := Vector2(112, 132)
## Wide enough for a piece's text beside its movement diagram; the grid keeps 5
## columns, so every list still fits in 3 rows.
const DETAIL_WIDTH := 520
const HUB_TILE := Vector2(300, 156)
## Rules lines for the classic pieces, which have no `pieces.json: desc`.
const CLASSIC_RULES := {
	"pawn": "Moves one square forward and captures one square diagonally forward. Becomes a queen on the far rank.",
	"knight": "Jumps in an L: two squares one way, then one to the side. Leaps over pieces and holes.",
	"bishop": "Slides any distance diagonally.",
	"rook": "Slides any distance in a straight line.",
	"queen": "Slides any distance in a straight line or diagonally.",
	"king": "Moves one square in any direction. Lose it and you lose the match.",
}

## "" on the hub, else the kind whose list is shown.
var kind: String = ""
## Tile per entry id in the shown list.
var tiles: Dictionary = {}
## The detail panel's content (the shown entry).
var detail_box: VBoxContainer
## Scrolls the details when they run long (Large text); PgUp / PgDn too.
var detail_scroll: ScrollContainer
var _has_left: bool = false


func _ready() -> void:
	show_hub()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		back()
		return
	if kind != "" and (event.is_action_pressed("ui_page_down", true) or event.is_action_pressed("ui_page_up", true)):
		get_viewport().set_input_as_handled()
		var page := detail_scroll.size.y * 0.8
		detail_scroll.scroll_vertical += int(page if event.is_action_pressed("ui_page_down", true) else -page)
		return
	var index := A11y.number_key(event)
	if kind == "" and index >= 0 and index < KINDS.size():
		get_viewport().set_input_as_handled()
		_open(KINDS[index])


func _open(list_kind: String) -> void:
	Sfx.play("ui_click")
	show_list(list_kind)


## One level up: a list goes to the hub, the hub to the title.
func back() -> void:
	if kind != "":
		Sfx.play("ui_cancel")
		show_hub(kind)
	elif not _has_left:
		_has_left = true
		Game.show_title()


## The three sub-menus; `focus_kind` is focused (the one just left), else the first.
func show_hub(focus_kind: String = "") -> void:
	kind = ""
	tiles.clear()
	Ui.clear(self)
	var body := Ui.frame(self, "Compendium", "Compendium", "Everything you have come across in your runs.")
	var block := Ui.centre_block(body)
	var row := Ui.hbox(Metrics.XL)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	block.add_child(row)
	var hub_tiles := {}
	for each_kind: String in KINDS:
		var tile := _hub_tile(each_kind)
		row.add_child(tile)
		hub_tiles[each_kind] = tile
	var back_button := _back_button("Back to the title")
	Ui.footer(body).add_child(back_button)
	A11y.focus_all(self)
	A11y.focus_first([hub_tiles.get(focus_kind if focus_kind != "" else KINDS[0])])


## The list of one kind with its detail panel.
func show_list(list_kind: String) -> void:
	kind = list_kind
	tiles.clear()
	Ui.clear(self)
	var ids := MetaStore.known_ids(kind)
	var body := Ui.frame(self, "Compendium", KIND_TITLES[kind],
		"%s · select an entry to read more (PgUp / PgDn scroll it)" % seen_text(kind))
	var row := Ui.hbox(Metrics.XL)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(row)
	var grid := GridContainer.new()
	grid.add_theme_constant_override("h_separation", Metrics.S)
	grid.add_theme_constant_override("v_separation", Metrics.S)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var margin := MarginContainer.new()
	# Room for the focus ring, drawn outside each tile (the scroll clips).
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, Metrics.S)
	margin.add_child(grid)
	scroll.add_child(margin)
	row.add_child(scroll)
	# As many columns as fit beside the detail panel.
	scroll.resized.connect(func() -> void:
		grid.columns = maxi(1, int((scroll.size.x - 2 * Metrics.S - Metrics.M) / (TILE.x + Metrics.S))))
	grid.columns = 5
	for id in ids:
		var tile := _entry_tile(id)
		grid.add_child(tile)
		tiles[id] = tile
	var panel := Ui.panel("RaisedPanel")
	panel.custom_minimum_size.x = DETAIL_WIDTH
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	# Long entries (a piece's diagram and upgrades with Large text) scroll.
	detail_scroll = ScrollContainer.new()
	detail_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(detail_scroll)
	# A gutter so the content never touches the scroll bar.
	var gutter := MarginContainer.new()
	gutter.add_theme_constant_override("margin_right", Metrics.M)
	gutter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_scroll.add_child(gutter)
	detail_box = Ui.vbox(Metrics.M)
	gutter.add_child(detail_box)
	row.add_child(panel)
	Ui.footer(body).add_child(_back_button("Back"))
	A11y.focus_all(self)
	var first: Variant = null
	for id in ids:
		if is_seen(id):
			first = tiles[id]
			break
	A11y.focus_first([first if first != null else tiles.get(ids[0])])
	select(ids[0] if first == null else _id_of(first))


func is_seen(id: String) -> bool:
	return Game.unlocks().is_seen(kind, id)


static func seen_text(of_kind: String) -> String:
	var meta := Game.unlocks()
	return "%d / %d seen" % [meta.seen[of_kind].size(), MetaStore.known_ids(of_kind).size()]


## Shows entry `id` of the current list in the detail panel.
func select(id: String) -> void:
	for tile_id: String in tiles:
		tiles[tile_id].is_selected = tile_id == id
	Ui.clear(detail_box)
	detail_scroll.scroll_vertical = 0
	if not is_seen(id):
		var mark := Ui.label("?", "Display", Palette.IVORY_MUTED)
		mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		detail_box.add_child(mark)
		detail_box.add_child(_text("Not seen yet. Come across it in a run to read about it here.", "Body", Palette.IVORY_FAINT))
		return
	match kind:
		"cards":
			_card_detail(id)
		"artifacts":
			_artifact_detail(id)
		"pieces":
			_piece_detail(id)


func _hub_tile(of_kind: String) -> SelectTile:
	var tile := SelectTile.new()
	tile.custom_minimum_size = HUB_TILE
	var column := Ui.vbox(Metrics.S)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tile.add_child(column)
	var title := Ui.label(KIND_TITLES[of_kind], "H2")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	var meter := PipMeter.new()
	meter.is_round = false
	meter.pip_size = Vector2(10, 6)
	meter.gap = 2
	meter.total = MetaStore.known_ids(of_kind).size()
	meter.value = Game.unlocks().seen[of_kind].size()
	meter.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(meter)
	var caption := Ui.label(seen_text(of_kind), "Caption")
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(caption)
	var blurb := Ui.label(KIND_BLURBS[of_kind], "Caption", Palette.IVORY_FAINT)
	blurb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(blurb)
	# Keeps the text clear of the key cap pinned to the bottom-right corner.
	column.add_child(Ui.gap(Metrics.KEY_CAP))
	# The number key, bottom-right like the other select screens' tiles.
	var key := Ui.key_cap(str(KINDS.find(of_kind) + 1))
	key.size_flags_horizontal = Control.SIZE_SHRINK_END
	key.size_flags_vertical = Control.SIZE_SHRINK_END
	tile.add_child(key)
	tile.tooltip_text = "Open %s (Enter, click or %d)" % [KIND_TITLES[of_kind], KINDS.find(of_kind) + 1]
	tile.pressed.connect(_open.bind(of_kind))
	return tile


## Art + name for a seen entry, a sunk "?" slot otherwise.
func _entry_tile(id: String) -> SelectTile:
	var tile := SelectTile.new()
	tile.custom_minimum_size = TILE
	tile.padding = Metrics.S
	tile.set_meta("id", id)
	var column := Ui.vbox(Metrics.XS)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tile.add_child(column)
	if is_seen(id):
		var art := _art(id, 48)
		art.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		column.add_child(art)
		var name_label := Ui.label(entry_name(kind, id), "Caption", Palette.IVORY)
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		name_label.custom_minimum_size.x = TILE.x - 2 * Metrics.S
		column.add_child(name_label)
		tile.tooltip_text = entry_name(kind, id)
	else:
		tile.is_locked = true
		var mark := Ui.label("?", "H1", Palette.IVORY_MUTED)
		mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		column.add_child(mark)
		tile.tooltip_text = "Not seen yet"
	for node in column.find_children("*", "Control", true, false):
		(node as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	tile.focus_entered.connect(select.bind(id))
	tile.pressed.connect(func() -> void:
		Sfx.play("ui_click" if is_seen(id) else "ui_error")
		tile.grab_focus()
		select(id))
	return tile


func _id_of(tile: SelectTile) -> String:
	return String(tile.get_meta("id"))


static func entry_name(of_kind: String, id: String) -> String:
	match of_kind:
		"cards":
			return CardData.new(id).display_name()
		"artifacts":
			return Ui.artifact_name(id)
	return Ui.piece_name(id)


func _art(id: String, art_size: float) -> Control:
	match kind:
		"cards":
			var card := CardView.create_mini(CardData.new(id)) if art_size < 64 else CardView.create(CardData.new(id))
			card.is_inspectable = false
			card.is_interactive = false
			card.mouse_filter = Control.MOUSE_FILTER_IGNORE
			return card
		"artifacts":
			return ArtifactEmblem.create(id, art_size)
	return PieceToken.create(art_size, PieceData.new(id, "standard"))


func _card_detail(id: String) -> void:
	var card := CardData.new(id)
	_detail_header(id, "Cost %d · %s" % [card.cost(), "Rare" if card.is_rare() else "Normal"])
	var lines := Ui.card_tooltip(card).split("\n")
	detail_box.add_child(_text(lines[1] if lines.size() > 1 else "", "Body"))
	_upgrades("card", GameConfig.data("upgrades")["card"].keys())


func _piece_detail(id: String) -> void:
	var piece := PieceData.new(id, "standard")
	_detail_header(id, "Worth %d · deploy %d" % [piece.value(), piece.deploy_cost()])
	# Text on the left, the movement diagram(s) on the right.
	var columns := Ui.hbox(Metrics.L)
	detail_box.add_child(columns)
	var text := Ui.vbox(Metrics.M)
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(text)
	var rules := Ui.piece_desc(id)
	text.add_child(_text(rules if rules != "" else String(CLASSIC_RULES.get(id, "")), "Body"))
	text.add_child(_text(played_with(id), "Caption", Palette.IVORY_FAINT))
	_upgrades("piece", RunSession.upgrades_for_type(id, GameConfig.data("upgrades")["piece"].keys()), text)
	columns.add_child(_movement(id))


## Which cards move this piece type: its own card (if cards.json has one) or Move.
static func played_with(piece_type: String) -> String:
	if piece_type == "king":
		return "Moved only by a Move card."
	if GameConfig.data("cards").has(piece_type):
		return "Moved by a %s card or a Move card." % CardData.new(piece_type).display_name()
	return "Moved by a Move card."


## One diagram per movement form (a Jester's two, stacked), with a key under them.
func _movement(id: String) -> VBoxContainer:
	var column := Ui.vbox(Metrics.S)
	column.custom_minimum_size.x = MoveDiagram.SIZE * MoveDiagram.CELL
	column.add_child(Ui.label("MOVEMENT", "Eyebrow"))
	var forms: Array = GameConfig.data("pieces")[id].get("forms", [])
	var has_ring := false
	for form_type: String in (forms if not forms.is_empty() else [""]):
		if form_type != "":
			column.add_child(Ui.label("As a %s" % Ui.piece_name(form_type).to_lower(), "Caption", Palette.IVORY_SOFT))
		var diagram := MoveDiagram.create(id, form_type, MoveDiagram.CELL if forms.size() < 2 else MoveDiagram.CELL_SMALL)
		column.add_child(diagram)
		has_ring = has_ring or diagram.has_capture_only()
	var can_capture: bool = GameConfig.data("pieces")[id].get("can_capture", true)
	var key := "Dot: moves or captures there" if can_capture else "Dot: moves there (it can't capture)"
	if has_ring:
		key += "\nRing: captures only"
	column.add_child(_text(key, "Caption", Palette.IVORY_FAINT))
	return column


func _artifact_detail(id: String) -> void:
	var carried: bool = GameConfig.data("artifacts")["opponent_pool"].has(id)
	_detail_header(id, "Passive for the whole run")
	detail_box.add_child(_text(Ui.artifact_desc(id), "Body"))
	if carried:
		detail_box.add_child(_text("Opponents may carry this.", "Caption", Palette.OXBLOOD_INK))


## Art beside the name and a caption line.
func _detail_header(id: String, caption: String) -> void:
	var row := Ui.hbox(Metrics.L)
	var art := _art(id, 64)
	art.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(art)
	var column := Ui.vbox(Metrics.XS)
	column.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var name_label := _text(entry_name(kind, id), "H2")
	column.add_child(name_label)
	column.add_child(Ui.label(caption, "Caption", Palette.BRASS))
	row.add_child(column)
	detail_box.add_child(row)
	detail_box.add_child(Ui.rule(Palette.RULE_SOFT))


func _upgrades(upgrade_kind: String, upgrade_ids: Array, into: VBoxContainer = null) -> void:
	if into == null:
		into = detail_box
	into.add_child(Ui.label("UPGRADES", "Eyebrow"))
	if upgrade_ids.is_empty():
		into.add_child(_text("None.", "Caption", Palette.IVORY_FAINT))
	for upgrade_id: String in upgrade_ids:
		into.add_child(_text("%s · %s" % [Ui.upgrade_name(upgrade_kind, upgrade_id), Ui.upgrade_desc(upgrade_kind, upgrade_id)], "Caption", Palette.IVORY_SOFT))


func _text(text: String, variation: String, color: Variant = null) -> Label:
	var node := Ui.label(text, variation, color)
	node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	node.custom_minimum_size.x = 0
	node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return node


func _back_button(text: String) -> Button:
	var button := Ui.button(text, "QuietButton")
	button.tooltip_text = "%s (Esc)" % text
	button.set_meta("sfx", "none")
	button.pressed.connect(back)
	return button
