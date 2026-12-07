extends GutTest

const Helper := preload("res://tests/unit/run/run_test_helper.gd")

var dir: String
var session: RunSession


func before_each() -> void:
	dir = Helper.temp_dir("coaching")
	session = Helper.started_session(dir)
	Helper.win_and_skip(session, "M1")
	Helper.win_and_skip(session, "R2")


func after_each() -> void:
	Helper.remove_dir(dir)


func _enter() -> void:
	session.choose_node("R3")


func test_offers_three_cards_and_three_pieces_with_config_prices() -> void:
	_enter()
	var offers := session.coaching_offers()
	assert_eq(offers.size(), 6)
	var kinds := offers.map(func(o: Dictionary) -> String: return o["kind"])
	assert_eq(kinds, ["card", "card", "card", "piece", "piece", "piece"])
	var upgrades_cfg: Dictionary = GameConfig.data("upgrades")
	var items := []
	for offer in offers:
		var cfg: Dictionary = upgrades_cfg[offer["kind"]]
		assert_true(cfg.has(offer["upgrade"]), offer["upgrade"])
		assert_eq(offer["price"], int(cfg[offer["upgrade"]]["price"]))
		assert_eq(offer["upgrade_name"], cfg[offer["upgrade"]]["name"])
		assert_eq(offer["state"], "open")
		assert_eq(offer["item"].upgrade, "")
		assert_false(items.has(offer["item"]), "distinct items")
		items.append(offer["item"])
	for offer in offers.slice(0, 3):
		assert_true(session.deck.has(offer["item"]))
	for offer in offers.slice(3):
		assert_true(session.collection.has(offer["item"]))


func test_accept_applies_the_upgrade_and_charges() -> void:
	_enter()
	session.points = 10
	var offer: Dictionary = session.coaching_offers()[4]
	assert_true(session.accept_coaching(4)["ok"])
	assert_eq(offer["item"].upgrade, offer["upgrade"])
	assert_eq(session.points, 10 - offer["price"])
	assert_eq(session.coaching_offers()[4]["state"], "accepted")
	assert_false(session.accept_coaching(4)["ok"], "only once")
	assert_eq(session.points, 10 - offer["price"])


func test_accept_without_enough_points_is_refused() -> void:
	_enter()
	session.points = 1
	var result := session.accept_coaching(0)
	assert_false(result["ok"])
	assert_string_contains(result["error"], "Not enough points")
	assert_eq(session.coaching_offers()[0]["item"].upgrade, "")
	assert_eq(session.coaching_offers()[0]["state"], "open")
	assert_eq(session.points, 1)
