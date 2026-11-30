extends Control
## Coaching: each offer is one upgrade for one card or piece. Accept (pay) or decline each.
## A "Remove a piece" service takes one non-king piece out of the collection for good
## (D83), picked in an ItemOverlay like the shop's card removal. It is one row under
## the offers (a seventh panel would push Leave off a 720p window).
## Feel: accepting plays ui_confirm and the offer glows brass; declining plays
## ui_cancel and the offer sinks (darker face, faint border, the item art dims;
## its text keeps AA contrast); a refusal plays ui_error. Keyboard: Tab / arrows move, Enter presses,
## 1-9 jump to an offer's Accept button (the removal last).
## Hierarchy: Accept is a standard (outlined) button, Decline a quiet one, and
## "Leave coaching" the one filled primary action. Items show at full card size
## (names ≥ 12 px); a declined card sinks like an unplayable one (hollow coin,
## dim glyph) instead of fading, so its cost stays readable.

var _status: Label
var _grid: GridContainer
var _service: HBoxContainer
var _leave: Button
var _panels: Array[PanelContainer] = []
## First button of each offer (Accept while open), for the 1-9 keys and focus after a rebuild.
var _offer_buttons: Array[Button] = []


func _ready() -> void:
	var body := Ui.frame(self, "Floor %d · coaching" % int(Game.run.current_node_info()["floor"]), "Training with the coach",
		"Each offer upgrades one specific card or piece for the rest of the run. One upgrade per item.")
	# Offers, status and Leave sit together in the middle of the screen.
	var block := Ui.centre_block(body, Metrics.L)
	_grid = GridContainer.new()
	_grid.columns = 3
	_grid.add_theme_constant_override("h_separation", Metrics.L)
	_grid.add_theme_constant_override("v_separation", Metrics.L)
	block.add_child(Ui.centered(_grid))
	_service = Ui.hbox(Metrics.M)
	block.add_child(Ui.centered(_service))
	_status = Ui.status_label()
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	block.add_child(_status)
	_leave = Ui.button("Leave coaching", "PrimaryButton")
	_leave.custom_minimum_size.x = Metrics.SET_TILE_WIDTH / 2
	_leave.pressed.connect(func() -> void:
		if Game.run.leave_coaching()["ok"]:
			Game.show_phase())
	Ui.actions(block).add_child(_leave)
	_rebuild()
	_focus_offer(0)


func _unhandled_input(event: InputEvent) -> void:
	var index := A11y.number_key(event)
	if index >= 0 and index < _offer_buttons.size() and _offer_buttons[index] != null:
		get_viewport().set_input_as_handled()
		A11y.focus_first([_offer_buttons[index]])


func _rebuild() -> void:
	Ui.clear(_grid)
	_panels.clear()
	_offer_buttons.clear()
	var offers := Game.run.coaching_offers()
	if offers.is_empty():
		_grid.add_child(Ui.label("Everything you own is already upgraded. Nothing to train today.", "Body"))
	for index in offers.size():
		var panel := _offer_panel(offers[index], index)
		_grid.add_child(panel)
		_panels.append(panel)
	_fill_removal()
	A11y.focus_all(self)


## Focuses the first open offer from `index` on (then any, then Leave).
func _focus_offer(index: int) -> void:
	var order: Array = []
	order.append_array(_offer_buttons.slice(index))
	order.append_array(_offer_buttons.slice(0, index))
	order.append(_leave)
	A11y.focus_first(order)


func _offer_panel(offer: Dictionary, index: int) -> PanelContainer:
	var panel := Ui.panel("RaisedPanel")
	panel.custom_minimum_size = Vector2(380, 0)
	var is_declined: bool = offer["state"] == "declined"
	if is_declined:
		panel.add_theme_stylebox_override("panel", UiTheme.box(Palette.WALNUT, Palette.RULE_SOFT, UiTheme.RADIUS, Metrics.L))
	var row := Ui.hbox(Metrics.L)
	panel.add_child(row)
	var art: Control
	if offer["kind"] == "card":
		art = CardView.create(offer["item"], CardView.SIZE)
		art.is_interactive = false
		art.is_playable = not is_declined
	else:
		# Centred in a card-wide slot, so card and piece offers line their text up.
		var token := PieceToken.create(Metrics.COACH_TOKEN, offer["item"])
		# Declined: only the (decorative) token dims; every text keeps its contrast.
		if is_declined:
			token.modulate.a = 0.45
		art = CenterContainer.new()
		art.custom_minimum_size.x = CardView.SIZE.x
		art.add_child(token)
	art.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(art)
	var column := Ui.vbox(Metrics.XS)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(column)
	var item_name: String = offer["item"].display_name() if offer["kind"] == "card" else Ui.piece_name(offer["item"].type)
	var item_tooltip: String = Ui.card_tooltip(offer["item"]) if offer["kind"] == "card" else Ui.piece_tooltip(offer["item"])
	panel.tooltip_text = "%s\nUpgrade: %s · %s" % [item_tooltip, offer["upgrade_name"], Ui.upgrade_desc(offer["kind"], offer["upgrade"])]
	column.add_child(Ui.label("%s %s" % [item_name, offer["kind"]], "Caption"))
	column.add_child(Ui.label(offer["upgrade_name"], "H2", Palette.IVORY_SOFT if is_declined else Palette.BRASS))
	column.add_child(Ui.wrapped(Ui.upgrade_desc(offer["kind"], offer["upgrade"]), "Body", 220))
	var buttons := Ui.hbox(Metrics.S)
	var first_button: Button = null
	match offer["state"]:
		"accepted":
			buttons.add_child(Ui.chip("Accepted · upgraded", Palette.FELT))
		"declined":
			buttons.add_child(Ui.chip("Declined", Palette.IVORY_FAINT))
		_:
			var accept := Ui.button("Accept · %d pt" % offer["price"], "Button")
			accept.set_meta("sfx", "none")
			Ui.fix_width(accept, [accept.text, Ui.need_points(offer["price"])])
			accept.tooltip_text = "Pay %d training points: %s gets %s for the rest of the run" % [offer["price"], item_name, offer["upgrade_name"]]
			accept.disabled = Game.run.points < offer["price"]
			if accept.disabled:
				accept.text = Ui.need_points(offer["price"])
				accept.tooltip_text = "Not enough points: you have %d, it costs %d" % [Game.run.points, offer["price"]]
			accept.pressed.connect(func() -> void:
				if _is_locked(accept):
					return
				_apply(Game.run.accept_coaching(index), "%s learned %s" % [item_name, offer["upgrade_name"]], index))
			buttons.add_child(accept)
			var decline := Ui.button("Decline", "QuietButton")
			decline.set_meta("sfx", "none")
			decline.tooltip_text = "Turn this offer down (it can't be taken later this visit)"
			decline.pressed.connect(func() -> void:
				if _is_locked(decline):
					return
				_apply(Game.run.decline_coaching(index), "", index, "ui_cancel"))
			buttons.add_child(decline)
			first_button = decline if accept.disabled else accept
	_offer_buttons.append(first_button)
	column.add_child(buttons)
	return panel


func _fill_removal() -> void:
	Ui.clear(_service)
	var removal := Game.run.coaching_removal()
	var price: int = removal["price"]
	_service.tooltip_text = "Take one piece out of your collection for good, so it is never drawn into a deploy pool again. Never your king; you keep at least %d other pieces." % removal["min_pieces"]
	var title := Ui.label("Remove a piece", "Strong", Palette.BRASS)
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_service.add_child(title)
	var detail := Ui.label("Never drawn again · %d left this visit" % removal["removes_left"], "Caption")
	detail.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_service.add_child(detail)
	var button := Ui.button("Choose a piece · %d pt" % price, "Button")
	Ui.fix_width(button, [button.text, "Done for this visit", "At the minimum", Ui.need_points(price)])
	var others := Game.run.collection.filter(func(p: PieceData) -> bool: return p.type != "king").size()
	button.tooltip_text = "Pick one piece to remove from your collection for good (%d pt). Esc cancels." % price
	if removal["removes_left"] <= 0:
		button.text = "Done for this visit"
		button.disabled = true
	elif others <= int(removal["min_pieces"]):
		button.text = "At the minimum"
		button.disabled = true
		button.tooltip_text = "You can't have fewer than %d pieces besides the king" % removal["min_pieces"]
	elif Game.run.points < price:
		button.text = Ui.need_points(price)
		button.disabled = true
		button.tooltip_text = "Not enough points: you have %d, it costs %d" % [Game.run.points, price]
	var index := _offer_buttons.size()
	button.pressed.connect(func() -> void: _open_removal(index))
	_service.add_child(button)
	_offer_buttons.append(button)


## The chooser of every non-king collection piece; `index` is the removal's slot in _offer_buttons.
func _open_removal(index: int) -> void:
	var overlay := ItemOverlay.new()
	add_child(overlay)
	var pieces := Game.run.collection.filter(func(p: PieceData) -> bool: return p.type != "king")
	overlay.show_pieces("Remove a piece", pieces, func(piece: PieceData) -> void:
		_apply(Game.run.remove_piece(piece.uid), "Removed a %s" % Ui.piece_name(piece.type).to_lower(), index),
		"Click a piece (or pick it with the arrows and Enter) to remove it from your collection · Esc cancels")


## One press per button: a second press in the same frame is ignored.
func _is_locked(button: Button) -> bool:
	if button.disabled:
		return true
	button.disabled = true
	return false


## Applies an accept / decline result. `index` is the offer (it glows when an
## upgrade was learned); `sound` plays on success.
## Every other offer stays open: the API allows one accept per offer (one
## upgrade per item), not one per visit. The spent points show under the run
## bar's points figure (RunHud.bump_points), so the card you just upgraded (its
## glyph, cost coin and new ribbon) stays in view.
func _apply(result: Dictionary, success_text: String, index: int = -1, sound: String = "ui_confirm") -> void:
	_rebuild()
	_focus_offer(maxi(index, 0))
	if not result["ok"]:
		Feel.refuse(null, _status, result["error"])
		return
	Sfx.play(sound)
	_status.text = success_text
	_status.add_theme_color_override("font_color", Palette.FELT)
	if sound == "ui_confirm" and index >= 0 and index < _panels.size():
		Feel.glow(_panels[index])
	Game.notify_changed()
