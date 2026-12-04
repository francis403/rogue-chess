extends GutTest
## Layout guarantees of the menu screens through the real main scene, at normal
## size and with Large text: the map fits the window, the roster list shows whole
## rows, a shop purchase keeps the Buy buttons' width, and settings open at the
## top of their body (with no scroll at normal size).

const UiDriver := preload("res://tests/integration/ui_helpers/ui_driver.gd")

## The base canvas the checks are about (the headless window is square).
const WINDOW := Vector2i(1280, 720)

var ui: UiDriver
var _old_size: Vector2i


func before_each() -> void:
	_old_size = get_tree().root.size
	get_tree().root.size = WINDOW
	ui = UiDriver.new(self, "layout")
	await ui.start()
	assert_eq(Vector2i(_window().size), WINDOW, "laid out in a 1280x720 window")


func after_each() -> void:
	Settings.set_value("large_text", false)
	await ui.stop()
	get_tree().root.size = _old_size


## A seed-11 run on its map (three floor-1 stops, the longest side panel).
func _to_map() -> void:
	Game.new_run(11)
	Game.run.choose_piece_set("standard")
	Game.show_phase()
	assert_true(await ui.wait_screen("MAP"))


func _window() -> Rect2:
	return ui.main.get_viewport_rect()


## The first visible Label in `root` whose text starts with `prefix`.
func _label(root: Node, prefix: String) -> Label:
	for node: Label in UiDriver.find_all(root, Label):
		if node.text.begins_with(prefix):
			return node
	return null


func test_map_fits_the_window_with_large_text() -> void:
	for is_large in [false, true]:
		Settings.set_value("large_text", is_large)
		await _to_map()
		var screen: Control = ui.screen()
		var map_view: MapView = screen._map_view
		var window := _window()
		for node: Control in [map_view, map_view.get_parent()]:
			assert_true(node.get_global_rect().end.y <= window.end.y + 0.5,
				"%s ends inside the window (large text %s)" % [node.get_class(), is_large])
		var panel: Control = map_view.get_parent().get_child(1)
		assert_true(panel.get_global_rect().end.y <= window.end.y + 0.5, "the side panel fits (large text %s)" % is_large)
		for node_id: String in map_view.choices():
			var bottom := map_view.get_global_transform() * map_view.node_position(node_id)
			assert_true(bottom.y + MapView.CAPTION_DROP + 8.0 <= window.end.y, "floor-1 captions are inside the window")
		Game.run = null


func test_roster_list_shows_whole_rows_with_large_text() -> void:
	Settings.set_value("large_text", true)
	await _to_map()
	assert_true(ui.click_map_node(ui.screen()._map_view.choices()[0]))
	assert_true(await ui.wait_screen("MATCH_SETUP"))
	_assert_whole_rows(ui.screen(), true)
	for is_large in [false, true, false]:
		Settings.set_value("large_text", is_large)  # live, on this screen
		await ui.frames(3)
		_assert_whole_rows(ui.screen(), is_large)


func _assert_whole_rows(screen: Control, is_large: bool) -> void:
	var scroll: ScrollContainer = screen._list_scroll
	var rows: Array = screen._list.get_children()
	var row: Control = rows[0]
	var step: float = row.size.y + screen.LIST_GAP
	var shown: float = (scroll.size.y - screen.RING_ROOM * 2 + screen.LIST_GAP) / step
	assert_almost_eq(shown, roundf(shown), 0.05, "the list window holds whole rows (large text %s): %.2f" % [is_large, shown])
	assert_true(scroll.get_global_rect().end.y <= (scroll.get_parent() as Control).get_global_rect().end.y + 0.5, "inside its panel")


func test_shop_purchase_keeps_the_buy_buttons_width() -> void:
	for is_large in [false, true]:
		Settings.set_value("large_text", is_large)
		await _to_map()
		Game.run.choose_node("M1")
		Game.run.build_match_setup(Game.run.default_roster())
		Game.run.finish_match({"winner": 0, "reason": "score", "scores": [10, 4]})
		Game.run.skip_reward()
		Game.run.choose_node("L2")
		Game.show_phase()
		assert_true(await ui.wait_screen("SHOP"))
		var shop: Control = ui.screen()
		var before := _offer_rects(shop)
		var bought := false
		for button: Button in shop._offer_buttons:
			if not button.disabled and button.text.begins_with("Buy"):
				button.pressed.emit()
				bought = true
				break
		assert_true(bought, "an affordable offer")
		await ui.frames(3)
		var after := _offer_rects(shop)
		assert_eq(after.size(), before.size())
		for i in before.size():
			assert_eq(after[i], before[i], "offer %d keeps its place and width (large text %s)" % [i, is_large])
		Game.run = null


func _offer_rects(shop: Control) -> Array:
	return shop._offer_buttons.map(func(button: Button) -> Rect2: return button.get_global_rect())


func test_settings_open_at_the_top_without_a_scroll_at_normal_size() -> void:
	for is_large in [false, true]:
		Settings.set_value("large_text", is_large)
		ui.press_key(KEY_F1)
		await ui.frames(3)
		var panel: SettingsPanel = null
		for overlay: Node in ui.overlays():
			if overlay is SettingsPanel:
				panel = overlay
		assert_not_null(panel)
		var scroll: ScrollContainer = panel._scroll
		assert_eq(scroll.scroll_vertical, 0, "opens at the top (large text %s)" % is_large)
		if not is_large:
			assert_false(scroll.get_v_scroll_bar().visible, "no scroll at 1280x720 with normal text")
		panel.close()
		await ui.frames(10)


## After the first win the map offers three stops (Shop, Easy, Easy): the stops' window
## shows each card whole (it once cut the first card after its title, measured
## from rects that were not laid out yet). Large text keeps whole cards too.
func test_map_next_stops_show_whole_cards() -> void:
	for is_large in [false, true]:
		Settings.set_value("large_text", is_large)
		await _to_map()
		Game.run.choose_node("M1")
		Game.run.build_match_setup(Game.run.default_roster())
		Game.run.finish_match({"winner": 0, "reason": "score", "scores": [10, 4]})
		Game.run.skip_reward()
		Game.show_phase()
		assert_true(await ui.wait_screen("MAP"))
		await ui.frames(3)
		var screen: Control = ui.screen()
		var scroll: ScrollContainer = screen._stops_scroll
		var cards: Array = screen._detail.get_children()
		assert_eq(cards.size(), 4, "the eyebrow and three stop cards")
		var shown := 0
		for card: Control in cards:
			var bottom := card.get_global_rect().end.y
			if bottom <= scroll.get_global_rect().end.y + 0.5:
				shown += 1
			else:
				assert_true(card.get_global_rect().position.y >= scroll.get_global_rect().end.y - 0.5,
					"a card is shown whole or not at all (large text %s)" % is_large)
		if not is_large:
			assert_eq(shown, cards.size(), "both stops show whole at normal size")
		Game.run = null


## Copies show a "×N" tab under the card, never over it, in the deck overlay
## and on the run end.
func test_count_badges_sit_below_their_cards() -> void:
	await _to_map()
	Game.run.deck.append(CardData.new("bishop"))
	ui.press_key(KEY_D)
	await ui.frames(10)
	_assert_badges_below(ui.overlays()[0], "deck overlay")
	for overlay: ItemOverlay in ui.overlays():
		overlay.close()
	await ui.frames(10)
	Game.run.choose_node("M1")
	Game.run.build_match_setup(Game.run.default_roster())
	Game.run.finish_match({"winner": 1, "reason": "score", "scores": [3, 10]})
	Game.show_phase()
	assert_true(await ui.wait_screen("RUN_END"))
	await ui.frames(3)
	_assert_badges_below(ui.screen(), "run end")


func _assert_badges_below(root: Node, context: String) -> void:
	var badges := 0
	for view: CardView in ui.find_all(root, CardView):
		var holder := view.get_parent() as Control
		for child: Node in holder.get_children():
			if child is PanelContainer:
				badges += 1
				var badge := (child as Control).get_global_rect()
				assert_true(badge.position.y >= view.get_global_rect().end.y, "the badge is below its card (%s)" % context)
				assert_true(badge.end.y <= holder.get_global_rect().end.y + 0.5, "inside the card's holder (%s)" % context)
	assert_gt(badges, 0, "a ×N badge is shown (%s)" % context)


## Five unlocked artifacts pair up in two columns that fit the window.
func test_artifact_select_with_five_artifacts_fits() -> void:
	var meta := Game.unlocks()
	for artifact_id: String in GameConfig.data("artifacts")["unlock_pool"]:
		if not meta.unlocked_artifacts.has(artifact_id):
			meta.unlocked_artifacts.append(artifact_id)
	meta.save()
	for is_large in [false, true]:
		Settings.set_value("large_text", is_large)
		Game.new_run(11)
		Game.run.choose_piece_set("standard")
		Game.show_phase()
		assert_true(await ui.wait_screen("ARTIFACT_SELECT"))
		await ui.frames(3)
		var tiles: Array = ui.select_tiles()
		assert_eq(tiles.size(), 5)
		for tile: Control in tiles:
			assert_true(_window().encloses(tile.get_global_rect()), "%s inside the window (large text %s)" % [tile.tooltip_text.get_slice("\n", 0), is_large])
		# The odd fifth tile is centred under the pairs, not left in one column.
		var last: Rect2 = tiles[4].get_global_rect()
		var pair: Rect2 = tiles[0].get_global_rect().merge(tiles[1].get_global_rect())
		assert_almost_eq(last.get_center().x, pair.get_center().x, 1.0, "the fifth tile is centred (large text %s)" % is_large)
		# The list starts right under the header: no dead band above it.
		var subtitle := _label(ui.screen(), "Artifacts are passive")
		assert_lt(tiles[0].get_global_rect().position.y - subtitle.get_global_rect().end.y, float(Metrics.XXXL),
			"the list sits under the subtitle (large text %s)" % is_large)
		Game.run = null


## Three coaching offers per row fit the window at both text sizes.
func test_coaching_fits_the_window_with_large_text() -> void:
	for is_large in [false, true]:
		Settings.set_value("large_text", is_large)
		await _to_map()
		Game.run.choose_node("M1")
		Game.run.build_match_setup(Game.run.default_roster())
		Game.run.finish_match({"winner": 0, "reason": "score", "scores": [10, 4]})
		Game.run.skip_reward()
		Game.run.choose_node("L2")
		Game.run.leave_shop()
		for node_id: String in ["L3", "L4"]:
			Game.run.choose_node(node_id)
			Game.run.build_match_setup(Game.run.default_roster())
			Game.run.finish_match({"winner": 0, "reason": "score", "scores": [10, 4]})
			Game.run.skip_reward()
		Game.run.choose_node("L5")
		Game.show_phase()
		assert_true(await ui.wait_screen("COACHING"))
		await ui.frames(3)
		for panel: Control in ui.screen()._panels:
			assert_true(_window().encloses(panel.get_global_rect()), "an offer inside the window (large text %s)" % is_large)
		Game.run = null


## Both new-run screens (D100): four tiles, the status line and Back fit 1280x720
## at both text sizes, with nothing in a tile spilling out of it (fresh meta and
## with Pawn Horde + Fire unlocked).
func test_start_screens_fit_the_window_with_large_text() -> void:
	for is_unlocked in [false, true]:
		if is_unlocked:
			Game.unlocks().unlock_piece_set("fire")
			Game.unlocks().unlock_piece_pool_option("pawn_horde")
		for is_large in [false, true]:
			Settings.set_value("large_text", is_large)
			Game.new_run(11)
			for step in ["POOL_SELECT", "SET_SELECT"]:
				assert_true(await ui.wait_screen(step))
				await ui.frames(3)
				var context := "%s, unlocked %s, large text %s" % [step, is_unlocked, is_large]
				ui.press_key(KEY_4)  # Communist / a filler: the longest refusals in the status line
				await ui.frames(3)
				assert_string_contains(ui.screen()._status.text, "coming soon" if step == "POOL_SELECT" else "locked", "the refusal is shown (%s)" % context)
				var tiles: Array = ui.select_tiles()
				assert_eq(tiles.size(), 4)
				for tile: Control in tiles:
					var rect: Rect2 = tile.get_global_rect()
					assert_true(_window().encloses(rect), "a tile inside the window (%s)" % context)
					assert_true(tile.get_combined_minimum_size().y <= rect.size.y + 0.5, "a tile is as tall as its content (%s)" % context)
					for label: Label in UiDriver.find_all(tile, Label):
						assert_true(rect.grow(0.5).encloses(label.get_global_rect()), "'%s' inside its tile (%s)" % [label.text, context])
				var status: Label = ui.screen()._status
				assert_true(tiles[0].get_global_rect().end.y <= status.get_global_rect().position.y + 0.5, "the status line under the tiles (%s)" % context)
				assert_true(_window().encloses(status.get_global_rect()), "the status line inside the window (%s)" % context)
				var back: Button = ui.button("Back")
				assert_true(_window().encloses(back.get_global_rect()), "Back inside the window (%s)" % context)
				if step == "POOL_SELECT":
					Game.run.choose_piece_pool_option("default")
					Game.show_phase()
			Game.run = null


## A boss win on a fresh meta unlocks Fire and Pawn Horde: the run end's unlock
## panel (set block + piece pool option block) and its buttons fit 1280x720 at both text sizes.
func test_boss_win_run_end_fits_with_both_unlocks() -> void:
	for is_large in [false, true]:
		Settings.set_value("large_text", is_large)
		Game.unlocks().reset_to_defaults()
		await _to_map()
		var run := Game.run
		for node_id: String in ["M1", "L2", "L3", "L4", "L5", "L6", "BOSS"]:
			run.choose_node(node_id)
			match run.map.node(node_id)["type"]:
				"shop":
					run.leave_shop()
				"coaching":
					run.leave_coaching()
				_:
					run.build_match_setup(run.default_roster())
					run.finish_match({"winner": 0, "reason": "score", "scores": [10, 4]})
					if node_id != "BOSS":
						run.skip_reward()
		assert_true(run.unlock_result()["set_is_new"])
		Game.show_phase()
		assert_true(await ui.wait_screen("RUN_END"))
		await ui.frames(3)
		var piece_pool_option_label := _label(ui.screen(), "New piece pool: Pawn Horde")
		assert_not_null(piece_pool_option_label, "the piece pool block is shown")
		var panel := piece_pool_option_label.get_parent()
		while not panel is PanelContainer:
			panel = panel.get_parent()
		var panel_rect: Rect2 = (panel as Control).get_global_rect()
		assert_true(_window().encloses(panel_rect), "the unlock panel fits (large text %s)" % is_large)
		for label: Label in UiDriver.find_all(panel, Label):
			assert_true(panel_rect.grow(0.5).encloses(label.get_global_rect()), "'%s' inside the panel (large text %s)" % [label.text, is_large])
		assert_not_null(_label(panel, "Fire pieces"), "the set block is shown")
		for text: String in ["Title screen", "Start new run"]:
			assert_true(_window().encloses(ui.button(text).get_global_rect()), "%s inside the window (large text %s)" % [text, is_large])
		Game.run = null
