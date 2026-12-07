extends GutTest
## The Medieval piece pool through the real UI (docs/specs/medieval-pieces.md, C1,
## C6, C7): the start tile by mouse and by keyboard; then a run map -> match ->
## reward with the new pieces on the board, the Seer's preview, a Mark card
## played by card -> target click (and an Esc cancel first).

const UiDriver := preload("res://tests/integration/ui_helpers/ui_driver.gd")
const MEDIEVAL_TILE := 2
const STANDARD_TILE := 0
## Seed of the playthrough: the weakened opponent loses to the depth-2 brain.
const RUN_SEED := 6
## Collection pieces made Called Up (always in the pool), deployed on the back rank.
const DEPLOY := [["seer", 0, 0], ["bounty_hunter", 1, 0], ["jester", 3, 0], ["cat", 4, 0]]
var ui: UiDriver


## Ends every turn; answers its own escape prompt by escaping to the first square
## (or staying when there is none).
class EndTurnAI extends MatchAI:
	func choose_action(game: ChessMatch) -> Dictionary:
		if game.pending_escape_side() == side:
			var squares := game.escape_squares()
			return {"kind": "escape", "to": squares[0]} if not squares.is_empty() else {"kind": "decline_escape"}
		return {"kind": "end_turn"}


func before_each() -> void:
	ui = UiDriver.new(self, "medieval")
	await ui.start()


func after_each() -> void:
	ui.restore_opponents()
	await ui.stop()


func test_medieval_run_plays_a_match_with_mark_and_seer_to_the_reward() -> void:
	ui.weaken_opponents()
	Game.new_run(RUN_SEED)
	assert_true(await ui.pick_start(MEDIEVAL_TILE, STANDARD_TILE))
	assert_true(await ui.wait_screen("MAP"))
	for entry: Array in DEPLOY:
		for piece: PieceData in Game.run.collection:
			if piece.type == entry[0] and piece.upgrade == "":
				piece.upgrade = "guaranteed"
				break
	assert_true(ui.click_map_node("M1"))
	assert_true(await ui.wait_screen("MATCH_SETUP"))
	await ui.build_roster(DEPLOY)
	var start := ui.button("Start match")
	assert_false(start.disabled, "the hand-built roster is valid")
	assert_true(ui.press(start))
	assert_true(await ui.wait_screen("MATCH"))
	assert_true(await ui.wait_player_turn())
	var game := ui.game()

	# Every new piece shows its own token; the Jester wears its form badge.
	for piece in game.pieces(ChessMatch.PLAYER):
		var token := ui.board().token(piece.uid)
		assert_not_null(token, "%s has a token" % piece.type)
		assert_eq(token.piece_type, piece.type)
		if piece.type == "jester":
			assert_eq(token.form, piece.form, "the Jester's form badge")
		if piece.type == "cat":
			assert_eq(token.lives_left, 2, "the Cat's lives badge")
	# The Seer's preview names the top of the draw pile.
	var view: MatchView = ui.screen()._view
	assert_eq(view.next_draw_row.visible, game.next_draw(ChessMatch.PLAYER) != null)
	assert_not_null(game.next_draw(ChessMatch.PLAYER), "a Seer and a non-empty draw pile")
	assert_eq(view.next_draw_label.text, game.next_draw(ChessMatch.PLAYER).display_name())

	# Turns pass with the brain until a Mark is in hand with a target; then it is
	# played through the UI (with an Esc cancel first).
	var brain := ui.player_brain()
	var marked := false
	for turn in 12:
		if game.is_over():
			break
		var mark := ui.hand_index("mark")
		if not marked and mark >= 0 and not game.effect_targets(mark).is_empty():
			await _play_mark(mark)
			marked = true
			continue
		assert_true(await ui.play_turn_with_brain(brain))
		assert_true(await ui.wait_player_turn())
		if not game.is_over() and game.next_draw(ChessMatch.PLAYER) != null:
			assert_true(view.next_draw_row.visible, "the preview stays while the Seer lives")
			assert_eq(view.next_draw_label.text, game.next_draw(ChessMatch.PLAYER).display_name(), "and follows every draw")
	assert_true(marked, "a Mark card was played through the UI")

	assert_true(await ui.play_match(brain), "the match finished without a softlock")
	assert_eq(game.result()["winner"], ChessMatch.PLAYER, "the player beats the weakened opponent")
	assert_true(ui.press(ui.match_over_button()))
	assert_true(await ui.wait_screen("REWARD"))
	assert_eq(ui.failures, [] as Array[String])


## Mark: the card lights exactly the engine's targets; Esc drops it; picked again,
## a click on a target marks that piece (its token shows the reticle).
func _play_mark(card_index: int) -> void:
	var game := ui.game()
	var targets := game.effect_targets(card_index)
	ui.click_card(card_index)
	await ui.frames(1)
	assert_eq(ui.board().captures, targets, "the Mark's targets are lit")
	assert_true(ui.hand_views()[card_index].is_selected)
	ui.press_escape()
	await ui.frames(1)
	assert_eq(ui.board().captures, [] as Array[Vector2i], "Esc cancels the Mark")
	assert_false(ui.hand_views()[card_index].is_selected)
	var energy_before := game.energy(ChessMatch.PLAYER)
	ui.click_card(card_index)
	ui.click_square(targets[0])
	assert_true(await ui.wait_match_idle())
	var piece := game.piece_at(targets[0])
	assert_not_null(piece)
	assert_true(piece.marked, "the clicked enemy piece is marked")
	assert_true(ui.board().token(piece.uid).is_marked, "its token shows the Mark")
	assert_eq(game.energy(ChessMatch.PLAYER), energy_before - GameConfig.card_base_cost("mark"), "the Mark was paid once")


