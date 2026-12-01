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


func test_offers_are_generated_once_per_visit() -> void:
	var first := session.shop_offers()
	var second := session.shop_offers()
	for i in 3:
		assert_eq(first["cards"][i]["card"], second["cards"][i]["card"])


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


func test_fire_run_buys_fire_pieces() -> void:
	var meta := MetaStore.new(dir + "meta.json")
	meta.unlock_piece_set("fire")
	var fire := RunSession.new(8, meta, RunLogger.new(dir + "logs/"))
	fire.choose_piece_set("fire")
	Helper.win_and_skip(fire, "M1")
	fire.choose_node("L2")
	for offer in fire.shop_offers()["pieces"]:
		assert_eq(offer["piece"].piece_set, "fire")


func test_not_enough_points_is_refused_with_a_reason() -> void:
	session.points = 0
	for result in [session.buy_card(0), session.buy_piece(0), session.remove_card(session.deck[0].uid)]:
		assert_false(result["ok"])
		assert_string_contains(result["error"], "Not enough points")
	assert_eq(session.points, 0)
	assert_eq(session.deck.size(), 6)


func test_bad_indexes_are_refused() -> void:
	session.points = 10
	assert_false(session.buy_card(3)["ok"])
	assert_false(session.buy_card(-1)["ok"])
	assert_false(session.buy_piece(2)["ok"])
	assert_eq(session.points, 10)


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


func test_remove_card_respects_min_deck_size() -> void:
	session.points = 5
	while session.deck.size() > 4:
		session.deck.pop_back()
	var result := session.remove_card(session.deck[0].uid)
	assert_false(result["ok"])
	assert_string_contains(result["error"], "fewer than 4")
	assert_eq(session.deck.size(), 4)


func test_leave_shop_returns_to_the_map() -> void:
	assert_true(session.leave_shop()["ok"])
	assert_eq(session.phase, RunSession.Phase.MAP)
	assert_false(session.buy_card(0)["ok"])
	assert_eq(session.shop_offers(), {})


func test_shop_actions_are_logged() -> void:
	session.points = 20
	session.buy_card(0)
	session.buy_piece(0)
	session.remove_card(session.deck[0].uid)
	var kinds: Array = session.logger.run_data()["events"].map(func(e: Dictionary) -> String: return e["kind"])
	assert_eq(kinds, ["reward_skip", "purchase_card", "purchase_piece", "remove_card"])


func test_last_move_card_cannot_be_removed() -> void:
	session.points = 5
	var move_card: CardData = session.deck.filter(func(c: CardData) -> bool: return c.type == "move")[0]
	var result := session.remove_card(move_card.uid)
	assert_false(result["ok"])
	assert_string_contains(result["error"], "last Move card")
	assert_true(session.deck.has(move_card))
	assert_eq(session.points, 5)
	assert_eq(session.shop_offers()["removes_left"], 1, "the removal is still available")


func test_a_spare_move_card_can_be_removed() -> void:
	session.points = 5
	var spare := CardData.new("move")
	session.deck.append(spare)
	assert_true(session.remove_card(spare.uid)["ok"])
	assert_eq(session.deck.filter(func(c: CardData) -> bool: return c.type == "move").size(), 1)


func test_scout_is_sold_in_the_shop_only() -> void:
	var economy: Dictionary = GameConfig.data("economy")
	assert_true((economy["shop"]["card_pool"] as Array).has("scout"))
	assert_false((economy["reward_card_pool"] as Array).has("scout"), "never a reward")
	for opponent: Dictionary in GameConfig.data("opponents").values():
		assert_false((opponent["deck"] as Array).has("scout"), "never in an opponent deck")
	var scout_offer := {}
	for seed_value in range(1, 30):
		var shop_session := Helper.started_session(dir, seed_value)
		Helper.win_and_skip(shop_session, "M1")
		shop_session.choose_node("L2")
		for offer: Dictionary in shop_session.shop_offers()["cards"]:
			if offer["card"].type == "scout":
				scout_offer = offer
		if not scout_offer.is_empty():
			break
	assert_false(scout_offer.is_empty(), "some shop offers a Scout")
	assert_eq(scout_offer.get("price"), int(economy["shop"]["card_prices"]["normal"]))


func test_travel_throne_is_offered_at_its_config_price() -> void:
	var price := int(GameConfig.data("economy")["shop"]["artifact_prices"]["free_king"])
	assert_eq(price, 3)
	assert_eq(session.shop_offers()["artifacts"][0], {"id": "free_king", "price": price, "sold": false})


func test_travel_throne_needs_enough_points() -> void:
	session.points = 2
	var result := session.buy_artifact(0)
	assert_false(result["ok"])
	assert_string_contains(result["error"], "Not enough points")
	assert_eq(session.points, 2)
	assert_eq(session.artifacts, [] as Array[String])
	assert_false(session.buy_artifact(1)["ok"], "bad index")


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


func test_owned_artifact_is_not_offered_at_the_next_shop() -> void:
	var owned_run := Helper.started_session(dir, 2)
	owned_run.artifacts.append("free_king")
	Helper.win_and_skip(owned_run, "M1")
	owned_run.choose_node("L2")
	var ids: Array = owned_run.shop_offers()["artifacts"].map(func(o: Dictionary) -> String: return o["id"])
	assert_eq(ids, ["deep_bench"], "only the artifact not owned yet")


func test_owning_the_artifact_already_refuses_the_offer() -> void:
	session.points = 10
	session.artifacts.append("free_king")
	var result := session.buy_artifact(0)
	assert_false(result["ok"])
	assert_eq(result["error"], "You already own the Travel Throne")
	assert_eq(session.points, 10)


func test_artifact_purchase_is_logged() -> void:
	session.points = 10
	session.buy_artifact(0)
	var run_data: Dictionary = session.logger.run_data()
	var event: Dictionary = run_data["events"][-1]
	assert_eq(event["kind"], "purchase_artifact")
	assert_eq(event["artifact"], "free_king")
	assert_eq(event["price"], 3)
	assert_eq(event["node"], "L2")
	assert_eq(run_data["artifacts"], ["free_king"])
