extends GutTest

const Helper := preload("res://tests/unit/run/run_test_helper.gd")

var dir: String
var session: RunSession


func before_each() -> void:
	dir = Helper.temp_dir("shop")
	session = Helper.started_session(dir)
	Helper.win_and_skip(session, "M1")
	session.choose_node("L2")


func after_each() -> void:
	Helper.remove_dir(dir)


func test_offers_match_the_config() -> void:
	var shop_cfg: Dictionary = GameConfig.data("economy")["shop"]
	var offers := session.shop_offers()
	assert_eq(offers["cards"].size(), 3)
	assert_eq(offers["pieces"].size(), 2)
	assert_eq(offers["remove_price"], 1)
	assert_eq(offers["removes_left"], 1)
	for offer in offers["cards"]:
		var expected := 3 if offer["card"].type in ["rook", "queen"] else 2
		assert_eq(offer["price"], expected, offer["card"].type)
		assert_false(offer["sold"])
	for offer in offers["pieces"]:
		assert_eq(offer["price"], int(shop_cfg["piece_prices"][offer["piece"].type]))
		assert_eq(offer["piece"].piece_set, "standard")
		assert_ne(offer["piece"].type, "king")


func test_buy_card() -> void:
	session.points = 10
	var offer: Dictionary = session.shop_offers()["cards"][0]
	assert_true(session.buy_card(0)["ok"])
	assert_eq(session.points, 10 - offer["price"])
	assert_true(session.deck.has(offer["card"]))
	assert_true(session.shop_offers()["cards"][0]["sold"])
	var again := session.buy_card(0)
	assert_false(again["ok"], "each offer only once")
	assert_eq(session.points, 10 - offer["price"])


func test_buy_piece_joins_the_collection_without_a_card() -> void:
	session.points = 10
	var offer: Dictionary = session.shop_offers()["pieces"][1]
	var deck_size := session.deck.size()
	assert_true(session.buy_piece(1)["ok"])
	assert_eq(session.collection.size(), 17)
	assert_true(session.collection.has(offer["piece"]))
	assert_eq(session.deck.size(), deck_size, "D34")
	assert_eq(session.points, 10 - offer["price"])
	assert_false(session.buy_piece(1)["ok"])


func test_not_enough_points_is_refused_with_a_reason() -> void:
	session.points = 0
	for result in [session.buy_card(0), session.buy_piece(0), session.remove_card(session.deck[0].uid)]:
		assert_false(result["ok"])
		assert_string_contains(result["error"], "Not enough points")
	assert_eq(session.points, 0)
	assert_eq(session.deck.size(), 6)


func test_remove_card() -> void:
	session.points = 5
	var card := session.deck[2]
	assert_false(session.remove_card(123456)["ok"], "unknown card")
	assert_true(session.remove_card(card.uid)["ok"])
	assert_false(session.deck.has(card))
	assert_eq(session.points, 4)
	assert_eq(session.shop_offers()["removes_left"], 0)
	var second := session.remove_card(session.deck[0].uid)
	assert_false(second["ok"], "one removal per visit")
	assert_eq(session.deck.size(), 5)


func test_last_move_card_cannot_be_removed() -> void:
	session.points = 5
	var move_card: CardData = session.deck.filter(func(c: CardData) -> bool: return c.type == "move")[0]
	var result := session.remove_card(move_card.uid)
	assert_false(result["ok"])
	assert_string_contains(result["error"], "last Move card")
	assert_true(session.deck.has(move_card))
	assert_eq(session.points, 5)
	assert_eq(session.shop_offers()["removes_left"], 1, "the removal is still available")


func test_buy_travel_throne_once_per_run() -> void:
	session.points = 10
	assert_true(session.buy_artifact(0)["ok"])
	assert_eq(session.artifacts, ["free_king"] as Array[String])
	assert_true(session.has_free_king())
	assert_eq(session.points, 7)
	assert_true(session.shop_offers()["artifacts"][0]["sold"])
	assert_false(session.buy_artifact(0)["ok"], "each offer only once")
	assert_eq(session.points, 7)
	session.leave_shop()
	Helper.win_and_skip(session, "L3")
	Helper.win_and_skip(session, "L4")
	session.choose_node("L5")
	session.leave_coaching()
	Helper.win_and_skip(session, "L6")
	assert_eq(session.artifacts, ["free_king"] as Array[String], "owned for the rest of the run")
