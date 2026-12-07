extends GutTest
## Menu-screen behaviour through the real main scene: leaving a run from the
## settings panel (with its confirm step, also mid-match) and the HUD's points
## feedback (a sound whenever the run's points change).

const UiDriver := preload("res://tests/integration/ui_helpers/ui_driver.gd")
const RunHelper := preload("res://tests/unit/run/run_test_helper.gd")

var ui: UiDriver
var _heard: Array[String] = []
var _saved_pool_size: int


func before_each() -> void:
	ui = UiDriver.new(self, "menus")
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


func _settings() -> SettingsPanel:
	for overlay: Node in ui.overlays():
		if overlay is SettingsPanel:
			return overlay
	return null


func test_leave_run_mid_match_asks_first_then_returns_to_the_title() -> void:
	Game.new_run(6)
	Game.run.choose_piece_set("standard")
	assert_true(await ui.show_crafted_match(
		[["king", 2, 0], ["pawn", 0, 1], ["knight", 1, 0]],
		[["king", 2, 5], ["pawn", 4, 4]],
		["pawn", "knight", "move", "move", "pawn"], ["move", "move", "move", "move", "move"]))
	ui.press_key(KEY_F1)
	await ui.frames(2)
	var panel := _settings()
	assert_not_null(panel)
	var ask := ui.button("Leave run…", panel)
	assert_not_null(ask, "a run is active: leaving is offered")
	assert_true(ui.press(ask))
	await ui.frames(2)
	assert_eq(ui.screen_name(), "MATCH", "the first press only asks")
	assert_not_null(Game.run)
	assert_true(ui.press(ui.button("Stay", panel)), "Stay takes the question back")
	await ui.frames(2)
	assert_eq(ui.screen_name(), "MATCH")
	assert_true(ui.press(ui.button("Leave run…", panel)))
	await ui.frames(1)
	var confirm: Button = null
	for node: Button in ui.buttons("Leave run", panel):
		if node.text == "Leave run":
			confirm = node
	assert_not_null(confirm, "the confirm button")
	assert_true(ui.press(confirm))
	ui.force_press(confirm)  # a double press is ignored
	assert_true(await ui.wait_screen("TITLE"), "back to the title")
	assert_null(Game.run, "the run is dropped")
	assert_true(ui.overlays().is_empty(), "the panel closed")
	await ui.frames(10)  # the freed match must not resume anything
	assert_true(ui.press(ui.button("New Game")), "a new run can start")
	assert_true(await ui.wait_screen("POOL_SELECT"))


func _send_action(action: StringName) -> void:
	for pressed in [true, false]:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = pressed
		Input.parse_input_event(event)
	await ui.frames(2)
