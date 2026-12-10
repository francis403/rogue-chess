extends GutTest
## Compendium (docs/specs/compendium.md): what a run records as seen.

const Helper := preload("res://tests/unit/run/run_test_helper.gd")

var dir: String


func before_each() -> void:
	dir = Helper.temp_dir("compendium_seen")


func after_each() -> void:
	Helper.remove_dir(dir)


func test_run_start_records_the_starting_collection_and_deck() -> void:
	var session := Helper.new_session(dir)
	assert_true(session.choose_piece_set("standard")["ok"])
	var pieces: Array[String] = []
	for piece in session.collection:
		if not pieces.has(piece.type):
			pieces.append(piece.type)
	var cards: Array[String] = []
	for card in session.deck:
		if not cards.has(card.type):
			cards.append(card.type)
	pieces.sort()
	cards.sort()
	var seen_pieces: Array[String] = session.meta.seen["pieces"].duplicate()
	var seen_cards: Array[String] = session.meta.seen["cards"].duplicate()
	seen_pieces.sort()
	seen_cards.sort()
	assert_eq(seen_pieces, pieces)
	assert_eq(seen_cards, cards)
	assert_eq(session.meta.seen["artifacts"], [] as Array[String])


func test_opponent_reward_and_shop_are_recorded() -> void:
	var session := Helper.started_session(dir)
	# Each step starts from nothing seen, so only that step's hook can pass it
	# (the starting deck and collection share types with the early opponents).
	session.meta.reset_to_defaults()
	session.choose_node("M1")
	var opponent: Dictionary = session.build_match_setup(session.default_roster())["opponent"]
	for entry: Dictionary in opponent["roster"]:
		assert_true(session.meta.is_seen("pieces", entry["piece"].type), "opponent piece %s" % entry["piece"].type)
	for card: CardData in opponent["deck"]:
		assert_true(session.meta.is_seen("cards", card.type), "opponent deck card %s (shown at match setup)" % card.type)
	for artifact_id: String in opponent["artifacts"]:
		assert_true(session.meta.is_seen("artifacts", artifact_id), "opponent artifact %s" % artifact_id)
	session.meta.reset_to_defaults()
	session.finish_match(Helper.result(0))
	for card in session.reward_offers():
		assert_true(session.meta.is_seen("cards", card.type), "reward card %s" % card.type)
	session.skip_reward()
	session.meta.reset_to_defaults()
	session.choose_node("L2")
	var shop := session.shop_offers()
	for offer: Dictionary in shop["cards"]:
		assert_true(session.meta.is_seen("cards", offer["card"].type), "shop card")
	for offer: Dictionary in shop["pieces"]:
		assert_true(session.meta.is_seen("pieces", offer["piece"].type), "shop piece")
	for offer: Dictionary in shop["artifacts"]:
		assert_true(session.meta.is_seen("artifacts", offer["id"]), "shop artifact")
	assert_true(MetaStore.new(dir + "meta.json").is_seen("cards", shop["cards"][0]["card"].type), "saved to disk")


func test_a_loss_records_the_unlocked_artifact() -> void:
	var session := Helper.started_session(dir)
	Helper.play_node(session, "M1", 1)
	var unlocked: String = session.unlock_result()["id"]
	assert_ne(unlocked, "")
	assert_true(session.meta.is_seen("artifacts", unlocked), "the run end reveals it")
