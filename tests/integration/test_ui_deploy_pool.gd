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


func _assert_fits(buttons: Array, where: String, is_large: bool) -> void:
	var window := ui.main.get_viewport_rect()
	for button: Button in buttons:
		assert_true(window.encloses(button.get_global_rect()), "%s: %s inside the window (large text %s)" % [where, button.text, is_large])


func _count(piece_type: String) -> int:
	return Game.run.collection.filter(func(p: PieceData) -> bool: return p.type == piece_type).size()


func _has_label(text: String) -> bool:
	for node: Label in UiDriver.find_all(ui.screen(), Label):
		if node.text.contains(text):
			return true
	return false
