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
const MEDIEVAL_DECK := ["seer", "jester", "bounty_hunter", "cat", "pawn", "rock", "sapper", "move"]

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


func _deck_types() -> Array:
	return Game.run.deck.map(func(card: CardData) -> String: return card.type)


func test_mouse_picks_medieval_and_starts_its_run() -> void:
	Game.new_run(RUN_SEED)
	assert_true(await ui.wait_screen("POOL_SELECT"))
	var tile: SelectTile = ui.select_tiles()[MEDIEVAL_TILE]
	assert_false(tile.is_locked, "Medieval is unlocked on a fresh meta (D101)")
	assert_eq(UiDriver.find_all(tile, PieceToken).size(), 8, "the strip shows the king and all seven other types")
	assert_true(await ui.pick_start(MEDIEVAL_TILE, STANDARD_TILE))
	assert_true(await ui.wait_screen("MAP"))
	assert_eq(Game.run.piece_pool_option, "medieval")
	assert_eq(Game.run.collection.size(), 12)
	assert_eq(_deck_types(), MEDIEVAL_DECK)


func test_keyboard_picks_medieval_by_number_and_by_arrows() -> void:
	Game.new_run(RUN_SEED)
	assert_true(await ui.wait_screen("POOL_SELECT"))
	await ui.frames(2)
	ui.press_key(KEY_3)
	assert_true(await ui.wait_screen("SET_SELECT"))
	assert_eq(Game.run.piece_pool_option, "medieval", "3 picks Medieval")
	assert_true(ui.press(ui.button("Back")))
	assert_true(await ui.wait_screen("POOL_SELECT"))
	await ui.frames(2)
	assert_eq(ui.main.get_viewport().gui_get_focus_owner(), ui.select_tiles()[MEDIEVAL_TILE], "step 1 reopens focused on Medieval")
	ui.press_key(KEY_LEFT)
	ui.press_key(KEY_RIGHT)
	ui.press_key(KEY_ENTER)
	assert_true(await ui.wait_screen("SET_SELECT"))
	await ui.frames(2)
	ui.press_key(KEY_SPACE)
	assert_true(await ui.wait_screen("MAP"))
	assert_eq([Game.run.piece_pool_option, Game.run.piece_set], ["medieval", "standard"])
	assert_eq(_deck_types(), MEDIEVAL_DECK)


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


# --- Crafted matches ------------------------------------------------------------------

## A Medieval run for the HUD, then a hand-made match whose opponent only ends turns.
func _crafted(player: Array, opponent: Array, player_deck: Array, opponent_deck: Array) -> ChessMatch:
	Game.new_run(RUN_SEED)
	Game.run.choose_piece_set("standard", "medieval")
	assert_true(await ui.show_crafted_match(player, opponent, player_deck, opponent_deck))
	ui.screen()._ai = EndTurnAI.new(ChessMatch.OPPONENT, 1, 0.0, RandomNumberGenerator.new())
	return ui.game()


## Sap (D123) through the screen: its key plays it at once, energy is paid, the
## opponent's energy line says "−1 next turn", and its next turn starts with less.
func test_sap_plays_on_its_key_and_shows_on_the_opponent_energy() -> void:
	# Four deck cards + the Sapper's Sap: the whole opening hand.
	var game := await _crafted([["king", 2, 0], ["sapper", 3, 0], ["pawn", 0, 1]], [["king", 2, 5], ["pawn", 0, 4]],
		["pawn", "pawn", "pawn", "pawn"], ["pawn", "pawn", "pawn", "pawn", "pawn"])
	var sap := ui.hand_index("sap")
	assert_gt(sap, -1, "the Sapper added a Sap to the hand")
	var energy_before := game.energy(ChessMatch.PLAYER)
	ui.press_key([KEY_1, KEY_2, KEY_3, KEY_4, KEY_5][sap])
	assert_true(await ui.wait_match_idle())
	assert_eq(ui.hand_index("sap"), -1, "the Sap was played on its key")
	assert_eq(game.energy(ChessMatch.PLAYER), energy_before - GameConfig.card_base_cost("sap"))
	var amount := int(GameConfig.data("cards")["sap"]["amount"])
	assert_eq(game.sap_penalty(ChessMatch.OPPONENT), amount)
	assert_eq(ui.screen()._opponent_penalty_tag.text, "−%d next turn" % amount, "the opponent's energy shows the Sap")
	var opponent_energy := []
	assert_true(ui.press(ui.button("End turn", ui.screen())))
	assert_true(await ui.until(func() -> bool:
		if game.current_side() == ChessMatch.OPPONENT and opponent_energy.is_empty():
			opponent_energy.append(game.energy(ChessMatch.OPPONENT))
		return game.current_side() == ChessMatch.PLAYER and ui.match_idle()))
	assert_eq(opponent_energy, [game.max_energy(ChessMatch.OPPONENT) - amount], "the opponent's turn started sapped")
	assert_eq(ui.screen()._opponent_penalty_tag.text, "", "the penalty was spent")


## The Seer's preview (D108) hides once the Seer is captured.
func test_seer_preview_hides_when_the_seer_is_captured() -> void:
	var game := await _crafted([["king", 0, 0], ["seer", 2, 2], ["pawn", 5, 1]], [["king", 5, 5], ["rook", 2, 5]],
		["pawn", "pawn", "pawn", "pawn", "pawn", "pawn", "pawn", "pawn"], ["rook", "rook", "rook", "rook", "rook"])
	var view: MatchView = ui.screen()._view
	assert_true(view.next_draw_row.visible, "a Seer and a non-empty draw pile")
	ui.screen()._ai = MatchAI.new(ChessMatch.OPPONENT, 1, 0.0, RandomNumberGenerator.new())
	assert_true(ui.press(ui.button("End turn", ui.screen())))
	assert_true(await ui.wait_player_turn())
	assert_eq(game.pieces(ChessMatch.PLAYER).filter(func(piece: MatchPiece) -> bool: return piece.type == "seer"), [],
		"the opponent's rook took the Seer")
	assert_null(game.next_draw(ChessMatch.PLAYER))
	assert_false(view.next_draw_row.visible, "the preview is gone with the Seer")


## D126: the opponent's Jester flips to a bishop at its round-2 turn start and checks
## the player's king. The player's escape prompt comes up before the opponent acts;
## once answered, the opponent's turn goes on.
func test_opponent_jester_flip_check_prompts_the_player_first() -> void:
	# The Jester (a knight on d4) becomes a bishop on the a1-d4 diagonal.
	var game := await _crafted([["king", 0, 0], ["pawn", 5, 1]], [["king", 5, 5], ["jester", 3, 3], ["pawn", 0, 4]],
		["pawn", "pawn", "pawn", "pawn", "pawn"], ["pawn", "pawn", "pawn", "pawn", "pawn"])
	for i in 2:
		assert_true(ui.press(ui.button("End turn", ui.screen())))
		assert_true(await ui.wait_match_idle())
	assert_eq(game.current_side(), ChessMatch.OPPONENT, "the opponent's round-2 turn has started")
	assert_eq(game.pending_escape_side(), ChessMatch.PLAYER, "the flip gave check")
	assert_true(ui.escape_prompt_up(), "the player's prompt is up before the opponent acts")
	var screen: Control = ui.screen()
	assert_true(screen._view.escape_box.visible)
	assert_eq(screen._view.turn_label.text, "Check!")
	var king := game.pieces(ChessMatch.PLAYER).filter(func(piece: MatchPiece) -> bool: return piece.type == "king")[0] as MatchPiece
	assert_true(ui.board().token(king.uid).is_in_check, "the check ring is on the king")
	var to: Vector2i = game.escape_squares()[0]
	ui.click_square(to)
	assert_true(await ui.wait_player_turn())
	assert_eq(king.square, to, "the king escaped")
	assert_eq(game.current_side(), ChessMatch.PLAYER, "the opponent then finished its turn")
	assert_eq(game.current_round(), 3)
	assert_false(ui.board().token(king.uid).is_in_check, "no ring once out of check")
	assert_eq(ui.failures, [] as Array[String])


## D126 the other way: the player's Jester flip checks the opponent's king at the
## player's turn start; the opponent answers its escape, then the player's turn proceeds.
func test_player_jester_flip_check_is_answered_by_the_opponent() -> void:
	var game := await _crafted([["king", 0, 0], ["jester", 2, 2], ["pawn", 5, 1]], [["king", 5, 5], ["pawn", 0, 4]],
		["pawn", "pawn", "pawn", "pawn", "pawn"], ["pawn", "pawn", "pawn", "pawn", "pawn"])
	var opponent_king := game.pieces(ChessMatch.OPPONENT).filter(func(piece: MatchPiece) -> bool: return piece.type == "king")[0] as MatchPiece
	assert_true(ui.press(ui.button("End turn", ui.screen())))
	assert_true(await ui.wait_player_turn())
	assert_eq(game.current_round(), 2)
	assert_eq(game.current_side(), ChessMatch.PLAYER)
	assert_eq(game.pending_escape_side(), -1, "the opponent answered the flip's check")
	assert_ne(opponent_king.square, Vector2i(5, 5), "by escaping")
	var jester := game.pieces(ChessMatch.PLAYER).filter(func(piece: MatchPiece) -> bool: return piece.type == "jester")[0] as MatchPiece
	assert_eq(jester.form, "bishop")
	assert_eq(ui.board().token(jester.uid).form, "bishop", "the form badge followed the flip")
	assert_false(ui.board().token(opponent_king.uid).is_in_check)
	assert_false(ui.screen()._view.end_turn_button.disabled, "the player's turn proceeds")
