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


func _has_label(root: Node, text: String) -> bool:
	for node: Label in UiDriver.find_all(root, Label):
		if node.text == text:
			return true
	return false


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
