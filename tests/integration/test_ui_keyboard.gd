extends GutTest
## Match keyboard shortcuts through the real viewport: 1-5 pick (and unpick) a card,
## Esc cancels, R redraws, E ends the turn; with an overlay open (deck, settings)
## none of them reaches the match underneath.

const UiDriver := preload("res://tests/integration/ui_helpers/ui_driver.gd")
const P := ChessMatch.PLAYER
const NO_SQUARE := BoardView.NO_SQUARE

var ui: UiDriver


func before_each() -> void:
	ui = UiDriver.new(self, "keyboard")
	await ui.start()
	Game.new_run(6)
	Game.run.choose_piece_set("standard")
	# Every card has a legal play: king, pawn, knight, bishop and rook all have room.
	assert_true(await ui.show_crafted_match(
		[["king", 2, 0], ["pawn", 0, 1], ["knight", 1, 0], ["bishop", 3, 0], ["rook", 5, 0]],
		[["king", 2, 5], ["pawn", 4, 4]],
		["pawn", "knight", "bishop", "move", "rook", "pawn", "knight", "move"],
		["move", "move", "move", "move", "move", "move"]))


func after_each() -> void:
	Settings.reset_bindings()
	await ui.stop()


func _selected() -> Array:
	var views := ui.hand_views()
	var picked: Array = []
	for i in views.size():
		if (views[i] as CardView).is_selected:
			picked.append(i)
	return picked


func _key(keycode: Key) -> void:
	ui.press_key(keycode)
	await ui.frames(2)


func test_number_keys_pick_and_unpick_cards() -> void:
	assert_eq(_selected(), [], "nothing selected at the start")
	await _key(KEY_1)
	assert_eq(_selected(), [0], "1 picks the first card")
	await _key(KEY_3)
	assert_eq(_selected(), [2], "3 picks the third card instead")
	await _key(KEY_3)
	assert_eq(_selected(), [], "the same key again unpicks it")
	await _key(KEY_9)
	assert_eq(_selected(), [], "a key past the hand does nothing")
	assert_eq(ui.board().targets.size() > 0, false, "no targets without a selection")


func test_e_ends_the_turn() -> void:
	var game := ui.game()
	var round_before := game.current_round()
	await _key(KEY_E)
	assert_true(await ui.until(func() -> bool: return game.current_side() != P or game.current_round() > round_before), "E passed the turn")
	assert_true(await ui.wait_player_turn())
	if not game.is_over():
		assert_eq(game.current_round(), round_before + 1, "exactly one turn passed")


## Every match shortcut, pressed while `overlay_open` holds; nothing may change.
func _assert_shortcuts_blocked(what: String) -> void:
	var game := ui.game()
	var hand_before := ui.hand_uids()
	var energy_before := game.energy(P)
	var round_before := game.current_round()
	for keycode: Key in [KEY_1, KEY_2, KEY_R, KEY_E]:
		ui.press_key(keycode)
	await ui.frames(3)
	assert_eq(_selected(), [], "%s: number keys don't pick cards underneath" % what)
	assert_eq(ui.hand_uids(), hand_before, "%s: R doesn't redraw underneath" % what)
	assert_eq(game.energy(P), energy_before, "%s: no energy spent" % what)
	assert_eq(game.current_side(), P, "%s: E doesn't end the turn" % what)
	assert_eq(game.current_round(), round_before)
	assert_false(ui.screen().is_busy(), "%s: nothing started animating" % what)


func test_shortcuts_are_ignored_while_settings_are_open() -> void:
	await _key(KEY_F1)
	assert_eq(ui.overlays().size(), 1, "F1 opens settings in a match")
	assert_true(ui.overlays()[0] is SettingsPanel)
	await _assert_shortcuts_blocked("settings")
	await _key(KEY_F1)
	await ui.frames(2)
	assert_true(ui.overlays().is_empty(), "F1 toggles it closed")
	await _key(KEY_E)
	assert_true(await ui.until(func() -> bool: return ui.game().current_side() != P or ui.screen().is_busy()), "E works again")
	assert_true(await ui.wait_player_turn())
