extends GutTest
## The opponent's hand row in the match's side panel, through the real screen:
## it shows exactly visible_opponent_hand() face up plus hidden_card_count() backs
## (never a hidden card's face), fits the side column for any hidden count, flips
## cards when a Scout is played from the hand, and follows the opponent's new
## hand after its turn.

const UiDriver := preload("res://tests/integration/ui_helpers/ui_driver.gd")
const O := ChessMatch.OPPONENT
## Pieces with room to move for both sides.
const PLAYER_PIECES := [["king", 2, 0], ["pawn", 1, 1], ["pawn", 4, 1]]
const OPPONENT_PIECES := [["king", 2, 5], ["pawn", 4, 4], ["pawn", 1, 4]]
const OPPONENT_DECK := ["pawn", "move", "pawn", "move", "pawn", "move", "pawn", "move"]

var ui: UiDriver
var _old_size: Vector2i


## Plays one hidden card (a legal play of a card not in visible_opponent_hand()),
## then ends its turn; with `rook_move` it plays a rook from -> to instead.
class ScriptedAI extends MatchAI:
	var has_played: bool = false
	var rook_move: Array = []

	func choose_action(game: ChessMatch) -> Dictionary:
		if game.pending_escape_side() == side:
			return {"kind": "decline_escape"}
		if has_played:
			return {"kind": "end_turn"}
		has_played = true
		var hand := game.hand(side)
		var shown := game.visible_opponent_hand().map(func(card: CardData) -> int: return card.uid)
		for play in game.legal_plays(side):
			var card: CardData = hand[play["card_index"]]
			if rook_move.is_empty() and not shown.has(card.uid):
				return {"kind": "play", "card_index": play["card_index"], "from": play["from"], "to": play["to"]}
			if not rook_move.is_empty() and card.type == "rook" and play["from"] == rook_move[0] and play["to"] == rook_move[1]:
				return {"kind": "play", "card_index": play["card_index"], "from": play["from"], "to": play["to"]}
		return {"kind": "end_turn"}


func before_each() -> void:
	_old_size = get_tree().root.size
	get_tree().root.size = Vector2i(1280, 720)
	ui = UiDriver.new(self, "opponent_hand")
	await ui.start()
	Game.new_run(4)
	Game.run.choose_piece_set("standard")
	Game.show_phase()
	assert_true(await ui.wait_screen("MAP"))


func after_each() -> void:
	Settings.set_value("large_text", false)
	await ui.stop()
	get_tree().root.size = _old_size


func _row() -> OpponentHand:
	return ui.screen()._view.opponent_hand


func _uids(cards: Array) -> Array:
	return cards.map(func(card: CardData) -> int: return card.uid)


func _face_uids() -> Array:
	return _row().faces().map(func(face: CardView) -> int: return face.card.uid)


## The row shows what the engine lets the player see, and nothing else.
func _assert_row_matches_engine(context: String) -> void:
	var game := ui.game()
	assert_eq(_face_uids(), _uids(game.visible_opponent_hand()), "faces are the visible cards, in hand order (%s)" % context)
	assert_eq(_row().back_count(), game.hidden_card_count(), "one back per hidden card (%s)" % context)
	assert_eq(_row().caption.text, OpponentHand.caption_text(game.visible_opponent_hand().size(), game.hidden_card_count()), context)
	_assert_no_hidden_face(context)


## No CardView anywhere on the screen shows a hidden opponent card's face.
func _assert_no_hidden_face(context: String) -> void:
	var game := ui.game()
	var hidden := _uids(game.hand(O)).filter(func(uid: int) -> bool: return not _uids(game.visible_opponent_hand()).has(uid))
	for view: CardView in ui.find_all(ui.screen(), CardView):
		if not view.is_back:
			assert_false(hidden.has(view.card.uid), "a hidden card's face is never shown (%s)" % context)


## The row stays inside the fixed-width left column.
func _assert_fits(context: String) -> void:
	var row := _row()
	var panel := row.get_parent().get_parent() as Control
	var column := panel.get_parent() as Control
	assert_lte(row.get_combined_minimum_size().x, float(OpponentHand.WIDTH), "the cards fit the column (%s)" % context)
	assert_eq(column.size.x, float(Metrics.SIDE_COLUMN), "the left column keeps its width (%s)" % context)
	assert_lte(row.get_global_rect().end.x, panel.get_global_rect().end.x - Metrics.L + 0.5, "inside the panel's padding (%s)" % context)


func _show(player_deck: Array, hidden_cards: int, player_pieces: Array = PLAYER_PIECES) -> void:
	assert_true(await ui.show_crafted_match(player_pieces, OPPONENT_PIECES, player_deck, OPPONENT_DECK, hidden_cards))
	await ui.frames(2)


func test_default_match_shows_all_but_one_card() -> void:
	ui.travel(["M1"])
	assert_true(await ui.wait_screen("MATCH_SETUP"))
	assert_true(ui.press(ui.button("Start match")))
	assert_true(await ui.wait_screen("MATCH"))
	assert_true(await ui.wait_match_idle())
	var game := ui.game()
	var hand_size := game.hand(O).size()
	assert_gt(hand_size, 1)
	assert_eq(_row().faces().size(), hand_size - 1, "every card but one is face up")
	assert_eq(_row().back_count(), 1, "one card back")
	assert_eq(_row().caption.text, "%d shown · 1 hidden" % (hand_size - 1))
	_assert_row_matches_engine("default match")
	_assert_fits("default match")


func test_a_scout_from_the_hand_flips_two_backs() -> void:
	await _show(["scout", "pawn", "move", "move", "move"], 3)
	var game := ui.game()
	var faces_before := _face_uids()
	ui.click_card(ui.hand_index("scout"))
	assert_true(await ui.wait_match_idle())
	assert_eq(ui.hand_index("scout"), -1, "the Scout was played")
	assert_eq(game.energy(ChessMatch.PLAYER), 2, "a Scout costs 1 energy")
	assert_eq(game.current_side(), ChessMatch.PLAYER, "the turn goes on")
	assert_eq(_row().faces().size(), faces_before.size() + 2, "two cards turned face up")
	assert_eq(_row().back_count(), 1)
	for uid: int in faces_before:
		assert_true(_face_uids().has(uid), "the cards already shown stay shown")
	_assert_row_matches_engine("after a Scout")
	for face: CardView in _row().faces():
		assert_eq(face.flip, 1.0, "every face has finished turning over")
		assert_eq(face.modulate.a, 1.0)
