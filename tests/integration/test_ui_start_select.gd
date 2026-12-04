extends GutTest
## The two new-run screens through the real UI (D89–D96, D100): step 1 piece pool
## options, step 2 piece sets, four tiles each; locked tiles explained and
## refused, mouse and keyboard picks, Back, the run starting with the pair; and a
## Pawn Horde's roster screen.

const UiDriver := preload("res://tests/integration/ui_helpers/ui_driver.gd")

## Step 1 tiles: Default, Pawn Horde, Medieval (D101), Communist. Step 2: Standard, Fire, filler, filler.
const DEFAULT_TILE := 0
const HORDE_TILE := 1
const MEDIEVAL_TILE := 2
const COMMUNIST_TILE := 3
const STANDARD_TILE := 0
const FIRE_TILE := 1

var ui: UiDriver


func after_each() -> void:
	await ui.stop()


## Starts the driver, optionally with Fire + Pawn Horde (and artifacts) unlocked, and opens step 1.
func _open(unlock_horde_and_fire: bool, artifacts: Array = []) -> void:
	ui = UiDriver.new(self, "start_select")
	await ui.start(["fire"] if unlock_horde_and_fire else [], artifacts)
	if unlock_horde_and_fire:
		Game.unlocks().unlock_piece_pool_option("pawn_horde")
	Game.new_run(4)
	assert_true(await ui.wait_screen("POOL_SELECT"))


func _locks() -> Array:
	return ui.select_tiles().map(func(tile: SelectTile) -> bool: return tile.is_locked)


func _has_label(root: Node, text: String) -> bool:
	for node: Label in UiDriver.find_all(root, Label):
		if node.text == text:
			return true
	return false


func _focus() -> Control:
	return ui.main.get_viewport().gui_get_focus_owner()


func test_fresh_meta_shows_four_tiles_a_step_and_explains_every_lock() -> void:
	await _open(false)
	var tiles := ui.select_tiles()
	assert_eq(_locks(), [false, true, false, true], "Medieval is unlocked by default (D101)")
	assert_true(_has_label(tiles[HORDE_TILE], "Locked · Beat the boss to unlock"))
	assert_true(_has_label(tiles[MEDIEVAL_TILE], "Pick"))
	assert_true(_has_label(tiles[COMMUNIST_TILE], "Coming soon"))
	for i in tiles.size():
		if tiles[i].is_locked:
			assert_true(tiles[i].tooltip_text.contains("Locked") or tiles[i].tooltip_text.contains("Coming soon"), "tile %d's tooltip says why" % i)
	assert_true(_has_label(tiles[DEFAULT_TILE], "Selected"), "Default is preselected")
	ui.click(tiles[DEFAULT_TILE])
	assert_true(await ui.wait_screen("SET_SELECT"))
	tiles = ui.select_tiles()
	assert_eq(_locks(), [false, true, true, true])
	assert_true(_has_label(tiles[FIRE_TILE], "Locked · Beat the boss to unlock"))
	assert_true(_has_label(tiles[2], "Locked · More to come"))
	assert_true(_has_label(tiles[STANDARD_TILE], "Selected"), "Standard is preselected")


func test_unlocked_meta_opens_horde_and_fire() -> void:
	await _open(true)
	assert_eq(_locks(), [false, false, false, true])
	ui.click(ui.select_tiles()[DEFAULT_TILE])
	assert_true(await ui.wait_screen("SET_SELECT"))
	assert_eq(_locks(), [false, false, true, true])


func test_locked_tiles_refuse_with_their_reason_and_change_nothing() -> void:
	await _open(false)
	var tiles := ui.select_tiles()
	var status: Label = ui.screen()._status
	ui.click(tiles[HORDE_TILE])
	assert_eq(status.text, "Pawn Horde is locked: beat the boss to unlock it")
	ui.click(tiles[COMMUNIST_TILE])
	assert_eq(status.text, "Communist is coming soon: it can't be played yet")
	ui.press_key(KEY_2)
	assert_eq(status.text, "Pawn Horde is locked: beat the boss to unlock it", "2 refuses the locked tile too")
	ui.press_key(KEY_4)
	assert_eq(status.text, "Communist is coming soon: it can't be played yet", "4 refuses the coming-soon tile too")
	assert_eq(Game.run.phase_name(), "POOL_SELECT")
	assert_eq(Game.run.piece_pool_option, "")
	ui.click(tiles[DEFAULT_TILE])
	assert_true(await ui.wait_screen("SET_SELECT"))
	ui.click(ui.select_tiles()[FIRE_TILE])
	assert_eq(ui.screen()._status.text, "Fire is locked: beat the boss to unlock it")
	assert_eq(Game.run.phase_name(), "SET_SELECT")
	assert_eq(Game.run.piece_set, "")
	ui.press_key(KEY_3)
	assert_eq(ui.screen()._status.text, "More to come: this slot is locked until a later update")
	assert_eq(Game.run.phase_name(), "SET_SELECT")


func test_default_then_standard_is_the_classic_run() -> void:
	await _open(false)
	assert_true(await ui.pick_start(DEFAULT_TILE, STANDARD_TILE))
	assert_true(await ui.wait_screen("MAP"), "no artifact unlocked: straight to the map")
	assert_eq(Game.run.piece_pool_option, "default")
	assert_eq(Game.run.piece_set, "standard")
	assert_eq(Game.run.collection.size(), 16)
	assert_eq(Game.run.deck.size(), 6)


func test_mouse_picks_horde_then_fire_and_double_clicks_start_once() -> void:
	await _open(true, ["holes"])
	var tiles := ui.select_tiles()
	ui.click(tiles[HORDE_TILE])
	ui.click(tiles[HORDE_TILE])  # a double click picks once
	assert_true(await ui.wait_screen("SET_SELECT"))
	assert_eq(Game.run.piece_pool_option, "pawn_horde")
	tiles = ui.select_tiles()
	ui.click(tiles[FIRE_TILE])
	ui.click(tiles[FIRE_TILE])
	assert_true(await ui.wait_screen("ARTIFACT_SELECT"), "an artifact is unlocked: step 3")
	assert_eq(Game.run.piece_set, "fire")
	assert_eq(Game.run.collection.size(), 12, "one starting collection, not two")
	assert_eq(Game.run.deck.map(func(card: CardData) -> String: return card.type), ["pawn", "move"])


func test_back_returns_to_step_one_with_the_pick_kept() -> void:
	await _open(true)
	ui.click(ui.select_tiles()[HORDE_TILE])
	assert_true(await ui.wait_screen("SET_SELECT"))
	assert_true(ui.press(ui.button("Back")))
	assert_true(await ui.wait_screen("POOL_SELECT"))
	assert_true(ui.select_tiles()[HORDE_TILE].is_selected, "step 1 reopens on Pawn Horde")
	await ui.frames(2)
	assert_eq(_focus(), ui.select_tiles()[HORDE_TILE], "and focuses it, so Enter keeps it")
	ui.press_key(KEY_ENTER)
	assert_true(await ui.wait_screen("SET_SELECT"))
	assert_eq(Game.run.piece_pool_option, "pawn_horde")
	assert_true(ui.press(ui.button("Back")))
	assert_true(await ui.wait_screen("POOL_SELECT"))
	assert_true(ui.press(ui.button("Back to title")))
	assert_true(await ui.wait_screen("TITLE"))


func test_keyboard_number_keys_enter_and_space() -> void:
	await _open(true)
	await ui.frames(2)
	assert_eq(_focus(), ui.select_tiles()[DEFAULT_TILE], "the preselected tile has focus")
	ui.press_key(KEY_2)
	assert_true(await ui.wait_screen("SET_SELECT"))
	assert_eq(Game.run.piece_pool_option, "pawn_horde", "2 picks Pawn Horde")
	await ui.frames(2)
	assert_eq(_focus(), ui.select_tiles()[STANDARD_TILE])
	ui.select_tiles()[FIRE_TILE].grab_focus()
	ui.press_key(KEY_SPACE)
	assert_true(await ui.wait_screen("MAP"))
	assert_eq(Game.run.piece_set, "fire", "Space picks the focused tile")


## Real focus navigation: arrows along the row, then Enter picks.
func test_keyboard_arrows_move_along_the_row() -> void:
	await _open(true)
	await ui.frames(2)
	var tiles := ui.select_tiles()
	ui.press_key(KEY_RIGHT)
	assert_eq(_focus(), tiles[HORDE_TILE], "right: the next tile")
	ui.press_key(KEY_RIGHT)
	ui.press_key(KEY_LEFT)
	assert_eq(_focus(), tiles[HORDE_TILE], "left: back")
	ui.press_key(KEY_ENTER)
	assert_true(await ui.wait_screen("SET_SELECT"))
	await ui.frames(2)
	ui.press_key(KEY_RIGHT)
	assert_eq(_focus(), ui.select_tiles()[FIRE_TILE])
	ui.press_key(KEY_ENTER)
	assert_true(await ui.wait_screen("MAP"))
	assert_eq([Game.run.piece_pool_option, Game.run.piece_set], ["pawn_horde", "fire"])


func test_horde_roster_reads_ranks_one_and_two_and_auto_starts() -> void:
	await _open(true)
	assert_true(await ui.pick_start(HORDE_TILE, STANDARD_TILE))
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
