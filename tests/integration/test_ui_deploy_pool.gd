extends GutTest
## The random piece pool through the real UI (docs/specs/random-piece-pool.md):
## map -> match node -> the setup screen lists only the pool -> deploy -> win ->
## reward -> map; the shop's Called Up offer; coaching's piece removal.

const UiDriver := preload("res://tests/integration/ui_helpers/ui_driver.gd")
## Seed of the playthrough: the weakened opponent loses to the depth-2 brain.
const RUN_SEED := 6
## Extra pawns put the collection well past the pool size, so some pieces stay out.
const EXTRA_PAWNS := 6

var ui: UiDriver


func before_each() -> void:
	ui = UiDriver.new(self, "deploy_pool")
	await ui.start()


func after_each() -> void:
	ui.restore_opponents()
	await ui.stop()


func test_map_to_match_lists_only_the_pool_and_wins_back_to_the_map() -> void:
	ui.weaken_opponents()
	Game.new_run(RUN_SEED)
	Game.run.choose_piece_set("standard")
	if Game.run.phase_name() == "ARTIFACT_SELECT":
		Game.run.choose_artifacts([])
	for i in EXTRA_PAWNS:
		Game.run.collection.append(PieceData.new("pawn", "standard"))
	Game.show_phase()
	assert_true(await ui.wait_screen("MAP"))
	assert_true(ui.click_map_node("M1"))
	assert_true(await ui.wait_screen("MATCH_SETUP"))

	# The list is the pool: every row's piece is in it, every pool piece has a row
	# (unupgraded pawns in the stack), and the left-out pieces have none.
	var pool := Game.run.deploy_pool()
	var non_king := func(p: PieceData) -> bool: return p.type != "king"
	assert_eq(pool.filter(non_king).size(), Game.run.pool_size())
	var left_out := Game.run.collection.filter(func(p: PieceData) -> bool: return not pool.has(p))
	assert_gt(left_out.size(), 0, "the collection is bigger than the pool")
	var listed: Array = []
	var stack: RosterRow = null
	for row: RosterRow in UiDriver.find_all(ui.screen(), RosterRow):
		if row.is_stack:
			stack = row
		else:
			listed.append(row.piece)
	var pool_stack := pool.filter(func(p: PieceData) -> bool: return p.type == "pawn" and p.upgrade == "")
	var pool_singles := pool.filter(func(p: PieceData) -> bool: return not pool_stack.has(p))
	assert_eq(listed.size(), pool_singles.size(), "one row per pool piece outside the pawn stack")
	for piece: PieceData in pool_singles:
		assert_true(listed.has(piece), "pool %s is listed" % piece.type)
	for piece: PieceData in left_out:
		assert_false(listed.has(piece), "a %s outside the pool is not listed" % piece.type)
	assert_not_null(stack)
	assert_true(_has_label("Pawns ×%d" % pool_stack.size()), "the stack counts pool pawns only")
	assert_true(_has_label("Pool: %d of %d pieces drawn this match" % [
		Game.run.pool_size(), Game.run.collection.filter(non_king).size()]))

	# Deploy with Auto: only pool pieces go on the board.
	assert_true(ui.press(ui.button("Auto", ui.screen())))
	await ui.frames(2)
	var start := ui.button("Start match")
	assert_false(start.disabled, "the Auto roster is valid")
	assert_true(ui.press(start))
	assert_true(await ui.wait_screen("MATCH"))
	for entry: Dictionary in Game.match_setup["player"]["roster"]:
		assert_true(pool.any(func(p: PieceData) -> bool: return p.uid == entry["piece"].uid), "deployed %s is from the pool" % entry["piece"].type)

	# Win, take a reward, back on the map.
	assert_true(await ui.play_match(ui.player_brain()), "the match finished without a softlock")
	assert_eq(ui.game().result()["winner"], ChessMatch.PLAYER, "the player beats the weakened opponent")
	assert_true(ui.press(ui.match_over_button()))
	assert_true(await ui.wait_screen("REWARD"))
	ui.click(UiDriver.find_all(ui.screen(), CardView)[0])
	assert_true(await ui.wait_screen("MAP"))
	assert_eq(Game.run.phase_name(), "MAP")
	assert_eq(Game.run.deploy_pool().size(), Game.run.collection.size(), "no pool outside match setup")
	assert_eq(ui.failures, [] as Array[String])


func test_shop_shows_and_sells_called_up() -> void:
	_win_l1()
	Game.run.choose_node("L2")
	Game.run.points = 5
	Game.show_phase()
	assert_true(await ui.wait_screen("SHOP"))
	var offer: Dictionary = Game.run.shop_offers()["upgrades"][0]
	var piece: PieceData = offer["piece"]
	assert_true(_has_label("UPGRADES"))
	assert_true(_has_label("Called Up on your %s" % piece.type))
	var buy := _upgrade_button()
	assert_not_null(buy)
	assert_eq(buy.text, "Buy · %d pt" % offer["price"])
	assert_gt(ui.screen()._offer_buttons.find(buy), -1, "the offer has a number key")
	assert_true(ui.press(buy))
	await ui.frames(2)
	assert_eq(piece.upgrade, "guaranteed")
	assert_true(Game.run.is_guaranteed(piece))
	assert_eq(Game.run.points, 5 - int(offer["price"]))
	assert_eq(_upgrade_button().text, "Sold")


func test_shop_called_up_needs_the_points() -> void:
	_win_l1()
	Game.run.choose_node("L2")
	Game.run.points = 0
	Game.show_phase()
	assert_true(await ui.wait_screen("SHOP"))
	var buy := _upgrade_button()
	assert_true(buy.disabled)
	assert_eq(buy.text, Ui.need_points(int(Game.run.shop_offers()["upgrades"][0]["price"])))


func test_coaching_removes_a_piece_through_the_chooser() -> void:
	await _to_coaching()
	var removal := Game.run.coaching_removal()
	assert_true(_has_label("Remove a piece"))
	var choose := ui.button("Choose a piece")
	assert_not_null(choose)
	assert_eq(ui.screen()._offer_buttons[-1], choose, "the removal is the last number key")
	assert_true(ui.press(choose))
	await ui.frames(2)
	assert_eq(_choosers().size(), 1)
	var overlay: ItemOverlay = _choosers()[0]
	var rows := UiDriver.find_all(overlay, PanelContainer).filter(func(c: Control) -> bool: return c.focus_mode == Control.FOCUS_ALL)
	assert_false(rows.any(func(c: Control) -> bool: return c.tooltip_text.contains("King")), "the king is not offered")
	var row: Control = rows.filter(func(c: Control) -> bool: return c.tooltip_text.contains("Rook ·"))[0]
	var rooks := _count("rook")
	var points := Game.run.points
	row.grab_focus()
	ui.press_key(KEY_ENTER)
	await ui.frames(3)
	assert_eq(_count("rook"), rooks - 1, "one rook left the collection")
	assert_eq(Game.run.points, points - int(removal["price"]))
	assert_eq(_choosers().size(), 0, "the chooser closed")
	assert_eq(ui.button("Done for this visit").disabled, true, "no removals left")


func test_coaching_removal_refusal_shows_the_reason() -> void:
	await _to_coaching()
	# Down to the minimum: the button is disabled and says why.
	var min_pieces := int(Game.run.coaching_removal()["min_pieces"])
	var keep: Array[PieceData] = []
	keep.assign(Game.run.collection.filter(func(p: PieceData) -> bool: return p.type == "king"))
	keep.append_array(Game.run.collection.filter(func(p: PieceData) -> bool: return p.type != "king").slice(0, min_pieces))
	Game.run.collection = keep
	Game.show_phase()
	await ui.frames(3)
	var button := ui.button("At the minimum")
	assert_not_null(button, "the removal says it is at the minimum")
	assert_true(button.disabled)
	assert_string_contains(button.tooltip_text, "fewer than %d" % min_pieces)
	assert_eq(Game.run.collection.size(), min_pieces + 1, "nothing removed")


## The new upgrade row (shop) and removal panel (coaching) keep every offer
## button and Leave inside the window, at both text sizes.
func test_new_offers_fit_the_window_with_large_text() -> void:
	for is_large in [false, true]:
		Settings.set_value("large_text", is_large)
		_win_l1()
		Game.run.choose_node("L2")
		Game.show_phase()
		assert_true(await ui.wait_screen("SHOP"))
		await ui.frames(3)
		_assert_fits(ui.screen()._offer_buttons + [ui.button("Leave the shop")], "shop", is_large)
		await _to_coaching()
		await ui.frames(3)
		_assert_fits(ui.screen()._offer_buttons.filter(func(b: Button) -> bool: return b != null) + [ui.button("Leave coaching")],
			"coaching", is_large)
	Settings.set_value("large_text", false)


func _assert_fits(buttons: Array, where: String, is_large: bool) -> void:
	var window := ui.main.get_viewport_rect()
	for button: Button in buttons:
		assert_true(window.encloses(button.get_global_rect()), "%s: %s inside the window (large text %s)" % [where, button.text, is_large])


func _win_l1() -> void:
	Game.new_run(11)
	Game.run.choose_piece_set("standard")
	Game.run.choose_node("M1")
	Game.run.build_match_setup(Game.run.default_roster())
	Game.run.finish_match({"winner": 0, "reason": "score", "scores": [10, 4]})
	Game.run.skip_reward()


func _to_coaching() -> void:
	_win_l1()
	Game.run.choose_node("L2")
	Game.run.leave_shop()
	for node_id: String in ["L3", "L4"]:
		Game.run.choose_node(node_id)
		Game.run.build_match_setup(Game.run.default_roster())
		Game.run.finish_match({"winner": 0, "reason": "score", "scores": [10, 4]})
		Game.run.skip_reward()
	Game.run.choose_node("L5")
	Game.run.points = 5
	Game.show_phase()
	assert_true(await ui.wait_screen("COACHING"))


## The open piece chooser (an ItemOverlay on the coaching screen).
func _choosers() -> Array:
	return UiDriver.find_all(ui.screen(), ItemOverlay)


func _upgrade_button() -> Button:
	for button: Button in UiDriver.find_all(ui.screen(), Button):
		if button.tooltip_text.begins_with("Called Up"):
			return button
	return null


func _count(piece_type: String) -> int:
	return Game.run.collection.filter(func(p: PieceData) -> bool: return p.type == piece_type).size()


func _has_label(text: String) -> bool:
	for node: Label in UiDriver.find_all(ui.screen(), Label):
		if node.text.contains(text):
			return true
	return false
