extends GutTest
## The start screen through the real UI (D89–D96): two rows of four tiles (piece pool options,
## then piece sets), locked tiles explained and refused, mouse and keyboard picks,
## Start run with the chosen pair; and a Pawn Horde's roster screen.

const UiDriver := preload("res://tests/integration/ui_helpers/ui_driver.gd")

## Tile order: piece pool options 0-3 (Default, Pawn Horde, Communist, filler), sets 4-7 (Standard, Fire, filler, filler).
const DEFAULT_TILE := 0
const HORDE_TILE := 1
const COMMUNIST_TILE := 2
const STANDARD_TILE := 4
const FIRE_TILE := 5
const FRESH_LOCKS := [false, true, true, true, false, true, true, true]
const UNLOCKED_LOCKS := [false, false, true, true, false, false, true, true]

var ui: UiDriver


func after_each() -> void:
	await ui.stop()


## Starts the driver, optionally with Fire + Pawn Horde (and artifacts) unlocked, and opens the start screen.
func _open(unlock_horde_and_fire: bool, artifacts: Array = []) -> void:
	ui = UiDriver.new(self, "start_select")
	await ui.start(["fire"] if unlock_horde_and_fire else [], artifacts)
	if unlock_horde_and_fire:
		Game.unlocks().unlock_piece_pool_option("pawn_horde")
	Game.new_run(4)
	assert_true(await ui.wait_screen("SET_SELECT"))


func _locks() -> Array:
	return ui.select_tiles().map(func(tile: SelectTile) -> bool: return tile.is_locked)


func _selected() -> Array:
	var tiles := ui.select_tiles()
	return range(tiles.size()).filter(func(i: int) -> bool: return tiles[i].is_selected)


func _has_label(root: Node, text: String) -> bool:
	for node: Label in UiDriver.find_all(root, Label):
		if node.text == text:
			return true
	return false


func test_fresh_meta_shows_eight_tiles_and_explains_every_lock() -> void:
	await _open(false)
	var tiles := ui.select_tiles()
	assert_eq(tiles.size(), 8)
	assert_eq(_locks(), FRESH_LOCKS)
	assert_eq(_selected(), [DEFAULT_TILE, STANDARD_TILE], "Default and Standard are preselected")
	assert_true(_has_label(tiles[HORDE_TILE], "Locked · Beat the boss to unlock"))
	assert_true(_has_label(tiles[FIRE_TILE], "Locked · Beat the boss to unlock"))
	assert_true(_has_label(tiles[COMMUNIST_TILE], "Coming soon"))
	assert_true(_has_label(tiles[3], "Locked · More to come"))
	for i in [6, 7]:
		assert_true(_has_label(tiles[i], "Locked · More to come"))
	for i in tiles.size():
		if tiles[i].is_locked:
			assert_true(tiles[i].tooltip_text.contains("Locked") or tiles[i].tooltip_text.contains("Coming soon"), "tile %d's tooltip says why" % i)
	assert_true(_has_label(tiles[DEFAULT_TILE], "Selected"))


func test_locked_tiles_refuse_with_their_reason_and_change_nothing() -> void:
	await _open(false)
	var tiles := ui.select_tiles()
	var status: Label = ui.screen()._status
	ui.click(tiles[HORDE_TILE])
	assert_string_contains(status.text, "beat the boss")
	ui.click(tiles[COMMUNIST_TILE])
	assert_string_contains(status.text, "coming soon")
	ui.press_key(KEY_6)  # Fire
	assert_string_contains(status.text, "Fire is locked")
	ui.press_key(KEY_8)  # a filler
	assert_string_contains(status.text, "locked")
	assert_eq(_selected(), [DEFAULT_TILE, STANDARD_TILE], "nothing changed")
	assert_eq(Game.run.phase_name(), "SET_SELECT")
	assert_eq(Game.run.piece_set, "")


func test_default_start_is_the_classic_run() -> void:
	await _open(false)
	assert_true(ui.press(ui.button("Start run")))
	assert_true(await ui.wait_screen("MAP"), "no artifacts unlocked: straight to the map")
	assert_eq(Game.run.piece_pool_option, "default")
	assert_eq(Game.run.piece_set, "standard")
	var types: Array = Game.run.collection.map(func(piece: PieceData) -> String: return piece.type)
	assert_eq(types, GameConfig.value("economy", "starting_collection"))
	assert_eq(Game.run.deck.size(), 6, "one card per non-king type + Move")


func test_mouse_picks_horde_and_fire_and_start_runs_them() -> void:
	await _open(true, ["foresight"])
	var tiles := ui.select_tiles()
	assert_eq(_locks(), UNLOCKED_LOCKS)
	ui.click(tiles[HORDE_TILE])
	ui.click(tiles[FIRE_TILE])
	assert_eq(_selected(), [HORDE_TILE, FIRE_TILE], "one pick per row")
	assert_true(_has_label(tiles[HORDE_TILE], "Selected"))
	assert_true(_has_label(tiles[DEFAULT_TILE], "Pick"))
	assert_eq(Game.run.phase_name(), "SET_SELECT", "picking never starts the run")
	var start := ui.button("Start run")
	assert_true(ui.press(start))
	ui.force_press(start)  # a double press is ignored
	assert_eq(ui.screen()._status.text, "", "no refusal from the second press")
	assert_true(await ui.wait_screen("ARTIFACT_SELECT"), "an artifact is unlocked: the artifact step")
	assert_eq(Game.run.piece_pool_option, "pawn_horde")
	assert_eq(Game.run.piece_set, "fire")
	assert_eq(Game.run.collection.size(), 12)
	var deck_types: Array = Game.run.deck.map(func(card: CardData) -> String: return card.type)
	assert_eq(deck_types, ["pawn", "move"])


func test_keyboard_number_keys_enter_on_a_tile_and_enter_on_start() -> void:
	await _open(true)
	ui.press_key(KEY_2)
	ui.press_key(KEY_6)
	assert_eq(_selected(), [HORDE_TILE, FIRE_TILE])
	ui.press_key(KEY_1)
	assert_eq(_selected(), [DEFAULT_TILE, FIRE_TILE])
	var tiles := ui.select_tiles()
	tiles[STANDARD_TILE].grab_focus()
	ui.press_key(KEY_ENTER)
	assert_eq(_selected(), [DEFAULT_TILE, STANDARD_TILE], "Enter picks the focused tile")
	tiles[HORDE_TILE].grab_focus()
	ui.press_key(KEY_SPACE)
	assert_eq(_selected(), [HORDE_TILE, STANDARD_TILE], "Space too")
	ui.button("Start run").grab_focus()
	ui.press_key(KEY_ENTER)
	assert_true(await ui.wait_screen("MAP"))
	assert_eq(Game.run.piece_pool_option, "pawn_horde")
	assert_eq(Game.run.piece_set, "standard")


## Real focus navigation: arrows between the rows, Tab past the last tile onto
## Back and Start run, then Enter starts the run with what was picked.
func test_keyboard_focus_moves_between_rows_and_onto_start_run() -> void:
	await _open(true)
	var tiles := ui.select_tiles()
	var viewport := ui.main.get_viewport()
	tiles[DEFAULT_TILE].grab_focus()
	ui.press_key(KEY_DOWN)
	assert_eq(viewport.gui_get_focus_owner(), tiles[STANDARD_TILE], "down: the tile under it")
	ui.press_key(KEY_RIGHT)
	assert_eq(viewport.gui_get_focus_owner(), tiles[FIRE_TILE], "right: the next set")
	ui.press_key(KEY_ENTER)
	assert_eq(_selected(), [DEFAULT_TILE, FIRE_TILE])
	ui.press_key(KEY_UP)
	assert_eq(viewport.gui_get_focus_owner(), tiles[HORDE_TILE], "up: the piece pool above")
	ui.press_key(KEY_SPACE)
	assert_eq(_selected(), [HORDE_TILE, FIRE_TILE])
	tiles[tiles.size() - 1].grab_focus()
	ui.press_key(KEY_TAB)
	assert_eq(viewport.gui_get_focus_owner(), ui.button("Back to title"), "Tab: past the last tile")
	ui.press_key(KEY_TAB)
	assert_eq(viewport.gui_get_focus_owner(), ui.button("Start run"))
	ui.press_key(KEY_ENTER)
	assert_true(await ui.wait_screen("MAP"))
	assert_eq(Game.run.piece_pool_option, "pawn_horde")
	assert_eq(Game.run.piece_set, "fire")


func test_start_run_has_focus_when_the_screen_opens() -> void:
	await _open(false)
	await ui.frames(2)
	assert_eq(ui.main.get_viewport().gui_get_focus_owner(), ui.button("Start run"))


func test_horde_roster_reads_ranks_one_and_two_and_auto_starts() -> void:
	await _open(true)
	ui.press_key(KEY_2)
	assert_true(ui.press(ui.button("Start run")))
	assert_true(await ui.wait_screen("MAP"))
	assert_true(ui.click_map_node("M1"))
	assert_true(await ui.wait_screen("MATCH_SETUP"))
	var screen: Control = ui.screen()
	var subtitle := false
	for node: Label in UiDriver.find_all(screen, Label):
		if node.text.begins_with("Pawns start on ranks 1-2,"):
			subtitle = true
	assert_true(subtitle, "the subtitle says ranks 1-2")
	# The stack fills rank 2 first, then rank 1 (never the king's square).
	assert_true(ui.press(ui.button("Bench all", screen)))
	var pawns: Array = Game.run.deploy_pool().filter(func(piece: PieceData) -> bool: return piece.type == "pawn")
	assert_eq(screen._first_free_square(pawns[0]).y, 1)
	var size := int(GameConfig.value("match", "board_size"))
	for x in size:
		screen._place(pawns[x], Vector2i(x, 1))
	var next: Vector2i = screen._first_free_square(pawns[size])
	assert_eq(next.y, 0, "rank 1 once rank 2 is full")
	assert_ne(next, Game.run.king_square())
	assert_true(ui.press(ui.button("Auto", screen)))
	assert_true(ui.press(ui.button("Start match", screen)))
	assert_true(await ui.wait_screen("MATCH"))
