extends GutTest
## SettingsPanel drives Settings: sliders, Mute, Reduced motion and the speed buttons
## change (and save) the values, and a "restart" (reload from the same file) keeps
## them, both in Settings and in a freshly opened panel. Slider saves are debounced
## (written after a rest, on release, on close). Temp file only.

const TestTmp := preload("res://tests/hooks/test_tmp.gd")
## This process's own temp folder (parallel test runs never share files).
var TMP_DIR := TestTmp.root()
var TMP_SETTINGS := TMP_DIR + "settings_panel_test.json"

var _old_path: String
var _host: Control


func before_each() -> void:
	DirAccess.make_dir_recursive_absolute(TMP_DIR)
	DirAccess.remove_absolute(TMP_SETTINGS)
	_old_path = Settings.path
	Settings.use_path(TMP_SETTINGS)
	_host = Control.new()
	_host.size = Vector2(1280, 720)
	add_child_autofree(_host)


func after_each() -> void:
	Settings.use_path(_old_path)
	DirAccess.remove_absolute(TMP_SETTINGS)


func _open_panel() -> SettingsPanel:
	var panel := SettingsPanel.new()
	_host.add_child(panel)
	await wait_process_frames(2)
	return panel


## The panel's sliders in VOLUMES order (master, music, effects, interface).
func _sliders(panel: SettingsPanel) -> Array:
	return panel.find_children("*", "HSlider", true, false)


func _press_key(keycode: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = keycode
		event.physical_keycode = keycode
		event.pressed = pressed
		get_viewport().push_input(event)


func _saved() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(TMP_SETTINGS))


func test_slider_changes_the_volume_and_saves() -> void:
	var panel: SettingsPanel = await _open_panel()
	var music: HSlider = _sliders(panel)[1]
	music.value = 0.2
	assert_almost_eq(float(Settings.get_value("music_volume")), 0.2, 0.001, "applies at once")
	assert_true(panel.find_children("*", "Label", true, false).any(func(label: Label) -> bool: return label.text == "20 %"), "the percent label follows")
	await wait_seconds(Settings.SAVE_DELAY + 0.2)
	assert_almost_eq(float(_saved()["music_volume"]), 0.2, 0.001, "saved once the slider rests")


func _key_button(panel: SettingsPanel, action: String) -> Button:
	return panel._key_buttons[action]


func test_click_a_key_then_press_one_to_rebind() -> void:
	var panel: SettingsPanel = await _open_panel()
	var button := _key_button(panel, "rc_redraw")
	assert_eq(button.text, "R")
	button.pressed.emit()
	assert_eq(button.text, SettingsPanel.CAPTURE_TEXT)
	_press_key(KEY_T)
	await wait_process_frames(1)
	assert_eq(button.text, "T")
	assert_eq(A11y.key_label(&"rc_redraw"), "T")
	assert_true(panel.is_inside_tree(), "the key went to the binding, not to the screen")
	# Esc cancels a capture and keeps the key (and the panel stays open).
	button.pressed.emit()
	_press_key(KEY_ESCAPE)
	await wait_process_frames(1)
	assert_eq(button.text, "T")
	assert_false(panel.is_queued_for_deletion(), "Esc only cancelled the capture")
	# Conflicts swap; Reset puts everything back.
	_key_button(panel, "rc_deck").pressed.emit()
	_press_key(KEY_C)
	await wait_process_frames(1)
	assert_eq(_key_button(panel, "rc_collection").text, "D", "swapped")
	for node: Button in panel.find_children("*", "Button", true, false):
		if node.text == "Reset keys":
			node.pressed.emit()
	assert_eq(_key_button(panel, "rc_redraw").text, "R")
	assert_eq(_key_button(panel, "rc_deck").text, "D")
