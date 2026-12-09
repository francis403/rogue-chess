extends GutTest
## The Compendium (docs/specs/compendium.md) through the real main scene: title →
## hub → a list → detail, Esc back out, and which opponent cards a match records
## as seen (face up only, never hidden ones).

const UiDriver := preload("res://tests/integration/ui_helpers/ui_driver.gd")
const PLAYER_PIECES := [["king", 2, 0], ["pawn", 1, 1]]
const OPPONENT_PIECES := [["king", 2, 5], ["pawn", 4, 4]]

var ui: UiDriver


func before_each() -> void:
	ui = UiDriver.new(self, "compendium")
	await ui.start()


func after_each() -> void:
	await ui.stop()


func _labels(root: Node) -> Array:
	return UiDriver.find_all(root, Label).map(func(label: Label) -> String: return label.text)


func test_title_to_list_and_back_by_escape() -> void:
	Game.unlocks().mark_seen("pieces", ["rook"])
	assert_true(await ui.wait_screen("TITLE"))
	assert_true(ui.press(ui.button("Compendium")))
	assert_true(await ui.wait_screen("COMPENDIUM"))
	assert_null(Game.run, "the Compendium never starts a run")
	var hub := ui.select_tiles()
	assert_true(ui.screen().is_inside_tree())
	assert_eq(hub.size(), 3, "three sub-menus")
	var piece_total := MetaStore.known_ids("pieces").size()
	assert_true(_labels(ui.screen()).has("1 / %d seen" % piece_total))
	ui.press_key(KEY_3)
	await ui.frames(3)
	var screen := ui.screen()
	assert_eq(screen.kind, "pieces")
	assert_eq(ui.select_tiles().size(), piece_total, "one tile per piece")
	assert_false(screen.tiles["rook"].is_locked, "seen")
	assert_true(screen.tiles["pawn"].is_locked, "not seen: a '?' slot")
	assert_true(screen.tiles["rook"].has_focus(), "the first seen entry is focused")
	assert_true(_labels(screen.detail_box).has("Rook"), "its details show")
	ui.click(screen.tiles["pawn"])
	await ui.frames(2)
	assert_false(_labels(screen.detail_box).has("Pawn"), "an unseen entry shows no details")
	ui.press_escape()
	await ui.frames(2)
	assert_eq(screen.kind, "", "Esc goes back to the hub")
	ui.press_escape()
	assert_true(await ui.wait_screen("TITLE"), "a second Esc returns to the title")
	assert_null(Game.run)


func test_cards_added_to_the_hand_mid_match_are_seen() -> void:
	# Mark and Sap reach the hand mid-match (Bounty Hunter, Sapper) without the
	# run ever offering them: the hand itself records them.
	assert_true(await ui.show_crafted_match(PLAYER_PIECES, OPPONENT_PIECES,
		["mark", "mark", "mark", "mark"], ["move", "move", "move", "move", "move", "move"], 0))
	assert_true(Game.unlocks().is_seen("cards", "mark"), "cards in the player's hand are recorded")


func test_hidden_opponent_cards_are_not_seen() -> void:
	assert_true(await ui.show_crafted_match(PLAYER_PIECES, OPPONENT_PIECES, ["move", "move", "move", "move"],
		["sap", "sap", "sap", "sap", "sap", "sap"], 99))
	assert_true(ui.game().visible_opponent_hand().is_empty(), "every opponent card is hidden")
	assert_false(Game.unlocks().is_seen("cards", "sap"), "hidden cards are never recorded")


func test_face_up_opponent_cards_are_seen() -> void:
	assert_true(await ui.show_crafted_match(PLAYER_PIECES, OPPONENT_PIECES, ["move", "move", "move", "move"],
		["mark", "mark", "mark", "mark", "mark", "mark"], 0))
	assert_false(ui.game().visible_opponent_hand().is_empty())
	assert_true(Game.unlocks().is_seen("cards", "mark"), "face-up opponent cards are recorded")


func test_a_fresh_save_shows_only_locked_slots() -> void:
	Game.show_compendium()
	assert_true(await ui.wait_screen("COMPENDIUM"))
	for kind: String in ["cards", "artifacts", "pieces"]:
		assert_true(_labels(ui.screen()).has("0 / %d seen" % MetaStore.known_ids(kind).size()), kind)
	ui.click(ui.select_tiles()[0])
	await ui.frames(3)
	for tile: SelectTile in ui.select_tiles():
		assert_true(tile.is_locked, "nothing seen yet")
	assert_true(_labels(ui.screen().detail_box).has("?"))


func test_map_previews_record_opponent_pieces() -> void:
	assert_true(await ui.wait_screen("TITLE"))
	assert_true(ui.press(ui.button("New Game")))
	assert_true(await ui.pick_start())
	assert_true(await ui.wait_screen("MAP"))
	# The starting collection already covers the early opponents' pieces: forget
	# everything, then show the map again so only its previews can record.
	Game.unlocks().reset_to_defaults()
	ui.main.show_screen("MAP")
	assert_true(await ui.wait_screen("MAP"))
	var map_view: MapView = UiDriver.find_all(ui.screen(), MapView)[0]
	var previewed := 0
	for node_id: String in Game.run.available_nodes():
		var info := Game.run.map.node(node_id)
		if info.has("opponent"):
			# Hovering a node shows its opponent's pieces.
			map_view.node_hovered.emit(node_id)
			for entry: Dictionary in GameConfig.data("opponents")[info["opponent"]]["pieces"]:
				assert_true(Game.unlocks().is_seen("pieces", entry["type"]), "%s previewed on the map" % entry["type"])
				previewed += 1
	assert_gt(previewed, 0, "the first map step offers a match")
