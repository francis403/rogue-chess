extends GutTest
## CardView layout on small cards (critique 3): the upgrade ribbon never covers the
## cost coin, and the coin can be turned off on mini cards.

const DECK_CARD := Vector2(72, 101)  # the run end's deck row


func _card(upgrade: String, card_size: Vector2) -> CardView:
	var data := CardData.new("bishop")
	data.upgrade = upgrade
	var view := CardView.create(data, card_size)
	add_child_autofree(view)
	view.size = card_size
	return view


func test_ribbon_clears_the_coin_at_every_size() -> void:
	for card_size: Vector2 in [CardView.SIZE, DECK_CARD]:
		for upgrade in ["book", "hold", "cheaper"]:
			var view := _card(upgrade, card_size)
			await wait_process_frames(2)
			var ribbon := view.ribbon_rect()
			assert_true(ribbon.has_area())
			assert_false(ribbon.intersects(view.coin_rect()), "%s ribbon clears the coin at %s" % [upgrade, card_size])
			assert_true(Rect2(Vector2.ZERO, card_size).encloses(ribbon), "and stays on the card")


func test_book_ribbon_sits_beside_the_coin_on_the_run_end_card() -> void:
	var view := _card("book", DECK_CARD)
	await wait_process_frames(2)
	assert_lt(view.ribbon_rect().position.y, view.coin_rect().end.y, "top row, as in the hand")


func test_cost_coin_can_be_hidden() -> void:
	var view := _card("", Vector2(56, 78))
	assert_true(view.show_cost, "shown by default")
	view.show_cost = false
	assert_false(view.show_cost)
	assert_false(view.get_node("%Coin").visible, "and the coin node hides")


func test_a_long_name_wraps_to_two_lines_inside_the_card() -> void:
	var view := CardView.create(CardData.new("bounty_hunter"))
	add_child_autofree(view)
	await wait_process_frames(2)
	var name_label: Label = view.get_node("%Name")
	assert_eq(name_label.get_line_count(), 2, "Bounty Hunter takes two lines")
	var name_rect := Rect2(name_label.global_position - view.global_position, name_label.size)
	assert_true(Rect2(Vector2.ZERO, view.size).encloses(name_rect), "inside the card")


func test_mini_and_back_use_their_own_nodes() -> void:
	var mini := CardView.create_mini(CardData.new("pawn"))
	var back := CardView.create_back()
	add_child_autofree(mini)
	add_child_autofree(back)
	await wait_process_frames(1)
	assert_false(mini.get_node("%Bottom").visible, "a mini has no name row")
	assert_true(mini.get_node("%Face").visible)
	assert_true(back.get_node("%Back").visible, "a back shows its back")
	assert_false(back.get_node("%Face").visible)


func test_opponent_captures_use_their_own_sound_when_it_exists() -> void:
	assert_eq(MatchFx.capture_sound(ChessMatch.PLAYER), "capture")
	var expected := "capture_against" if Sfx.has_sound("capture_against") else "capture"
	assert_eq(MatchFx.capture_sound(ChessMatch.OPPONENT), expected)
