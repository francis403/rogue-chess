class_name DebugMenu
extends MarginContainer
## Developer menu in the top-right corner, toggled with Shift+P (debug builds only,
## see main.gd). Not modal: the screen under it keeps working.
## "Win match" ends the current match as a player win; "Log match events" prints
## the match events to the console (off by default).

const PANEL_WIDTH := 220.0

var win_button: Button
var status: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	add_theme_constant_override("margin_top", Metrics.XXXL + Metrics.S)
	add_theme_constant_override("margin_right", Metrics.L)
	var panel := Ui.panel("ModalPanel")
	panel.custom_minimum_size = Vector2(PANEL_WIDTH, 0)
	add_child(panel)
	var column := Ui.vbox(Metrics.S)
	panel.add_child(column)
	column.add_child(Ui.label("DEBUG · SHIFT+P", "Eyebrow"))
	win_button = Ui.button("Win match")
	win_button.pressed.connect(_on_win_pressed)
	column.add_child(win_button)
	var log_toggle := CheckButton.new()
	log_toggle.text = "Log match events"
	log_toggle.tooltip_text = "Print each match event to the console"
	log_toggle.button_pressed = MatchView.prints_log
	log_toggle.toggled.connect(func(is_on: bool) -> void: MatchView.prints_log = is_on)
	column.add_child(log_toggle)
	status = Ui.status_label()
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.visible = false
	column.add_child(status)
	visible = false


func toggle() -> void:
	visible = not visible
	_show_status("")
	if visible:
		refresh()


## The button works only on the match screen.
func refresh() -> void:
	win_button.disabled = _match_screen() == null


func _on_win_pressed() -> void:
	var screen := _match_screen()
	if screen == null:
		return
	var error: String = await screen.debug_win()
	if is_instance_valid(status):
		_show_status(error)


func _show_status(text: String) -> void:
	status.text = text
	status.visible = not text.is_empty()


func _match_screen() -> Control:
	var main := get_parent()
	if main == null or main.current_screen_name != "MATCH" or not is_instance_valid(main.current_screen):
		return null
	return main.current_screen
