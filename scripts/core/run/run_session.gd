class_name RunSession
extends RefCounted
## One run of the roguelike: the state machine shared by the UI and the sim bot.
## It never plays a chess match: build_match_setup() hands a setup to ChessMatch
## and finish_match() consumes the result. Every action returns {"ok": bool, "error": String}.
## Public vars are for reading only; change state through the actions.

enum Phase { POOL_SELECT, SET_SELECT, ARTIFACT_SELECT, MAP, MATCH_SETUP, MATCH, REWARD, SHOP, COACHING, RUN_END }

const PLAYER := 0
const FILES := "abcdef"

var run_seed: int
var phase: Phase = Phase.POOL_SELECT
var piece_set: String = ""
## The run's piece pool option (D89), set in step 1 (D100) or when the run starts.
var piece_pool_option: String = ""
var artifacts: Array[String] = []
var collection: Array[PieceData] = []
var deck: Array[CardData] = []
var points: int = 0
var current_node: String = ""
var visited: Array[String] = []
var wins: int = 0
var map: MapGraph
var meta: MetaStore
var logger: RunLogger

var _rng := RandomNumberGenerator.new()
## Draws the deploy pools only, so the pool never shifts the run's other rolls (D80).
var _pool_rng := RandomNumberGenerator.new()
var _roster_log: Array[Dictionary] = []
var _reward_offers: Array[CardData] = []
var _shop: Dictionary = {}
var _coaching: Array[Dictionary] = []
var _result: String = ""
var _unlock: Dictionary = {}
var _opponent: Dictionary = {}
var _holes: Array[Vector2i] = []
var _pool: Array[PieceData] = []
var _piece_removes_left: int = 0


func _init(seed_value: int, meta_store: MetaStore = null, run_logger: RunLogger = null) -> void:
	run_seed = seed_value
	_rng.seed = seed_value
	_pool_rng.seed = hash("deploy_pool:%d" % seed_value)
	meta = meta_store if meta_store != null else MetaStore.new()
	logger = run_logger if run_logger != null else RunLogger.new()
	map = MapGraph.new()


func phase_name() -> String:
	return Phase.keys()[phase]


func is_over() -> bool:
	return phase == Phase.RUN_END


func available_piece_sets() -> Array[Dictionary]:
	var sets: Array[Dictionary] = []
	var sets_cfg: Dictionary = GameConfig.data("piece_sets")["sets"]
	for set_id in sets_cfg:
		sets.append({
			"id": set_id,
			"name": sets_cfg[set_id]["name"],
			"desc": sets_cfg[set_id]["desc"],
			"locked": not meta.is_piece_set_unlocked(set_id),
		})
	return sets


## The playable piece pool options in config order (D90); `coming_soon` placeholders are not listed.
## `pieces`, `pawn_ranks` and `deck_size` are what a run with the piece pool option starts with (D90, D91, D93).
func available_piece_pool_options() -> Array[Dictionary]:
	var piece_pool_options: Array[Dictionary] = []
	var piece_pool_options_cfg: Dictionary = GameConfig.data("piece_pool_options")["options"]
	for piece_pool_option_id in piece_pool_options_cfg:
		var pieces := _piece_pool_option_pieces(piece_pool_option_id)
		piece_pool_options.append({
			"id": piece_pool_option_id,
			"name": piece_pool_options_cfg[piece_pool_option_id]["name"],
			"desc": piece_pool_options_cfg[piece_pool_option_id]["desc"],
			"locked": not meta.is_piece_pool_option_unlocked(piece_pool_option_id),
			"pieces": pieces,
			"pawn_ranks": _piece_pool_option_pawn_ranks(piece_pool_option_id),
			"deck_size": _starting_card_types(pieces).size() + 1,
		})
	return piece_pool_options


func default_piece_pool_option() -> String:
	return String(GameConfig.value("piece_pool_options", "default"))


## Step 1 of a new run (D100): picks the piece pool option, then the run asks for the piece set.
func choose_piece_pool_option(piece_pool_option_id: String) -> Dictionary:
	var error := _phase_error(Phase.POOL_SELECT)
	if not error.is_empty():
		return error
	error = _piece_pool_option_error(piece_pool_option_id)
	if not error.is_empty():
		return error
	piece_pool_option = piece_pool_option_id
	phase = Phase.SET_SELECT
	return _ok()


## Step 2's Back (D100): returns to the piece pool choice, which stays picked.
func back_to_piece_pool_select() -> Dictionary:
	var error := _phase_error(Phase.SET_SELECT)
	if not error.is_empty():
		return error
	phase = Phase.POOL_SELECT
	return _ok()


## Starts the run with any unlocked piece set and piece pool option (D95). piece_pool_option_id ""
## means the one picked in step 1, else default_piece_pool_option(). Also allowed in step 1,
## which then picks both at once (D100: tests, tools and the sim's shortcut).
func choose_piece_set(set_id: String, piece_pool_option_id: String = "") -> Dictionary:
	if phase != Phase.POOL_SELECT:
		var error := _phase_error(Phase.SET_SELECT)
		if not error.is_empty():
			return error
	if not GameConfig.data("piece_sets")["sets"].has(set_id):
		return _fail("Unknown piece set: %s" % set_id)
	if not meta.is_piece_set_unlocked(set_id):
		return _fail("Piece set %s is locked" % set_id)
	if piece_pool_option_id.is_empty():
		piece_pool_option_id = _piece_pool_option_id()
	var option_error := _piece_pool_option_error(piece_pool_option_id)
	if not option_error.is_empty():
		return option_error
	piece_set = set_id
	piece_pool_option = piece_pool_option_id
	points = int(GameConfig.value("economy", "starting_points"))
	_build_starting_collection()
	_build_starting_deck()
	_note_seen("pieces", collection.map(func(p: PieceData) -> String: return p.type))
	_note_seen("cards", deck.map(func(c: CardData) -> String: return c.type))
	logger.start_run(run_seed, piece_set, artifacts, piece_pool_option)
	phase = Phase.MAP if available_artifacts().is_empty() else Phase.ARTIFACT_SELECT
	return _ok()


## {} if the piece pool option exists and is unlocked, else the refusal.
func _piece_pool_option_error(piece_pool_option_id: String) -> Dictionary:
	if not GameConfig.data("piece_pool_options")["options"].has(piece_pool_option_id):
		return _fail("Unknown piece pool: %s" % piece_pool_option_id)
	if not meta.is_piece_pool_option_unlocked(piece_pool_option_id):
		return _fail("Piece pool %s is locked" % piece_pool_option_id)
	return {}


func available_artifacts() -> Array[Dictionary]:
	var unlocked: Array[Dictionary] = []
	var artifacts_cfg: Dictionary = GameConfig.data("artifacts")["artifacts"]
	for artifact_id in GameConfig.data("artifacts")["unlock_pool"]:
		if meta.is_artifact_unlocked(artifact_id):
			unlocked.append({
				"id": artifact_id,
				"name": artifacts_cfg[artifact_id]["name"],
				"desc": artifacts_cfg[artifact_id]["desc"],
			})
	return unlocked


func max_starting_artifacts() -> int:
	return int(GameConfig.value("artifacts", "max_starting_artifacts"))


func choose_artifacts(artifact_ids: Array) -> Dictionary:
	var error := _phase_error(Phase.ARTIFACT_SELECT)
	if not error.is_empty():
		return error
	if artifact_ids.size() > max_starting_artifacts():
		return _fail("Pick at most %d artifacts" % max_starting_artifacts())
	var chosen: Array[String] = []
	for artifact_id in artifact_ids:
		if not artifact_id is String or not meta.is_artifact_unlocked(artifact_id):
			return _fail("Artifact not unlocked: %s" % str(artifact_id))
		if chosen.has(artifact_id):
			return _fail("Artifact picked twice: %s" % artifact_id)
		chosen.append(artifact_id)
	artifacts = chosen
	_note_seen("artifacts", artifacts)
	logger.set_artifacts(artifacts)
	phase = Phase.MAP
	return _ok()


func available_nodes() -> Array[String]:
	if phase != Phase.MAP:
		return []
	return map.available_nodes(current_node)


func current_node_info() -> Dictionary:
	return map.node(current_node)


func choose_node(node_id: String) -> Dictionary:
	var error := _phase_error(Phase.MAP)
	if not error.is_empty():
		return error
	if not available_nodes().has(node_id):
		return _fail("Node %s is not reachable" % node_id)
	current_node = node_id
	visited.append(node_id)
	match map.node(node_id)["type"]:
		"shop":
			_generate_shop()
			phase = Phase.SHOP
		"coaching":
			_generate_coaching()
			phase = Phase.COACHING
		_:
			_opponent = _opponent_setup(map.node(node_id)["opponent"])
			_note_seen("pieces", _opponent["roster"].map(func(entry: Dictionary) -> String: return entry["piece"].type))
			_note_seen("artifacts", _opponent["artifacts"])
			# The match setup screen shows the opponent's whole deck face up.
			_note_seen("cards", _opponent["deck"].map(func(card: CardData) -> String: return card.type))
			_holes = _roll_holes()
			_pool = _draw_pool()
			phase = Phase.MATCH_SETUP
	return _ok()


## The holes the coming match will have (D75), fixed when the run enters MATCH_SETUP.
func match_holes() -> Array[Vector2i]:
	if phase != Phase.MATCH_SETUP:
		return []
	return _holes.duplicate()


func deploy_budget() -> int:
	return int(GameConfig.value("match", "deploy_budget"))


## The pieces the player may deploy (D78): in MATCH_SETUP the king plus the pool
## drawn by choose_node(), in collection order; in any other phase no pool is
## drawn, so the whole collection counts (rosters checked ahead of a match).
func deploy_pool() -> Array[PieceData]:
	if phase != Phase.MATCH_SETUP:
		return collection.duplicate()
	var pool: Array[PieceData] = []
	var king := _find_king()
	if king != null:
		pool.append(king)
	pool.append_array(_pool)
	return pool


## N, the number of non-king pieces drawn into each pool (D79): economy.json deploy_pool.size,
## plus every owned artifact's `pool_bonus` (Deep Bench, D87), at least 1.
func pool_size() -> int:
	var size := int(GameConfig.data("economy")["deploy_pool"]["size"])
	var artifacts_cfg: Dictionary = GameConfig.data("artifacts")["artifacts"]
	for artifact_id in artifacts:
		size += int(artifacts_cfg[artifact_id].get("pool_bonus", 0))
	return maxi(size, 1)


## True while the piece holds an upgrade that puts it in every pool (D81).
func is_guaranteed(piece: PieceData) -> bool:
	return piece.upgrade == "guaranteed"


## The one draw-weight hook (D82): how likely `piece` is to be drawn into a pool,
## relative to the others. 1.0 by default (uniform). Multiplied by its upgrade's
## `upgrades.json: piece.<id>.draw_weight` and, for every owned artifact,
## `artifacts.json: artifacts.<id>.draw_weights.<piece type>`. 0 or less: never drawn.
func draw_weight(piece: PieceData) -> float:
	var weight := 1.0
	if piece.upgrade != "":
		weight *= float(GameConfig.data("upgrades")["piece"][piece.upgrade].get("draw_weight", 1.0))
	var artifacts_cfg: Dictionary = GameConfig.data("artifacts")["artifacts"]
	for artifact_id in artifacts:
		weight *= float(artifacts_cfg[artifact_id].get("draw_weights", {}).get(piece.type, 1.0))
	return weight


## The player's king square without the Travel Throne (D72).
func king_square() -> Vector2i:
	var square: Array = GameConfig.value("match", "king_square")
	return Vector2i(int(square[0]), int(square[1]))


## True while the player owns the Travel Throne: the king may start anywhere on the back rows (D73).
func has_free_king() -> bool:
	return artifacts.has("free_king")


## The ranks the piece pool option's pawns may start on, in Auto fill order (D91): the piece pool option's
## `pawn_ranks`, else [match.json pawn_rank]. Before a run starts, the default piece pool option's.
func pawn_ranks() -> Array[int]:
	return _piece_pool_option_pawn_ranks(_piece_pool_option_id())


## The squares this piece may start on, ignoring occupancy (D71–D73, D91): pawns on
## pawn_ranks(), other pieces on `piece_rank`, the king on king_square() (any back-row square with the Travel Throne).
func allowed_deploy_squares(piece: PieceData) -> Array[Vector2i]:
	if piece.type == "pawn":
		var squares: Array[Vector2i] = []
		for rank in pawn_ranks():
			squares.append_array(_rank_squares(rank))
		return squares
	if piece.type != "king":
		return _rank_squares(_piece_rank())
	if has_free_king():
		return _deploy_squares()
	var squares: Array[Vector2i] = [king_square()]
	return squares


## Board-numbered text for pawn ranks (D91): "rank 2" for one rank, "ranks 1-2" (lowest-highest) for several.
static func pawn_ranks_text(ranks: Array[int]) -> String:
	if ranks.size() == 1:
		return "rank %d" % (ranks[0] + 1)
	return "ranks %d-%d" % [ranks.min() + 1, ranks.max() + 1]


## "" if the piece may start on the square, else the player-facing reason (D77).
func deploy_square_error(piece: PieceData, square: Vector2i) -> String:
	if allowed_deploy_squares(piece).has(square):
		return ""
	if piece.type == "pawn":
		return "Pawns can only start on %s" % pawn_ranks_text(pawn_ranks())
	if piece.type != "king":
		return "Your %s can only start on rank %d" % [_type_name(piece.type), _piece_rank() + 1]
	if has_free_king():
		return "Your king can only start on ranks 1-%d" % _deploy_rows()
	return "Your king starts on %s. The %s (shop) lets you move it" % [_square_name(king_square()), _artifact_name("free_king")]


## King on king_square(); pawns (upgraded first) on the first pawn rank up to the quota;
## the most valuable pieces that fit on the piece rank; then the rest of the pawn quota
## on the other pawn ranks' free squares (D74, D92). Every rank fills centre-out.
## Extra pawns are left out: the pawn quota alone decides the pawn wall.
func default_roster() -> Array[Dictionary]:
	var roster: Array[Dictionary] = []
	var king := _find_king()
	if king == null:
		return roster
	roster.append({"piece": king, "square": king_square()})
	var ranks := pawn_ranks()
	var quota := _auto_pawn_quota()
	var pool := deploy_pool()
	var pawns := pool.filter(func(p: PieceData) -> bool: return p.type == "pawn" and p.upgrade != "")
	pawns.append_array(pool.filter(func(p: PieceData) -> bool: return p.type == "pawn" and p.upgrade == ""))
	var pawn_squares := _free_auto_squares(ranks[0], roster)
	pawn_squares.resize(mini(pawn_squares.size(), quota))
	quota -= _auto_fill(roster, pawns, pawn_squares)
	var others := pool.filter(func(p: PieceData) -> bool: return p.type != "king" and p.type != "pawn")
	others.sort_custom(_is_better_pick)
	_auto_fill(roster, others, _free_auto_squares(_piece_rank(), roster))
	var extra_squares: Array[Vector2i] = []
	for rank in ranks.slice(1):
		extra_squares.append_array(_free_auto_squares(rank, roster))
	extra_squares.resize(mini(extra_squares.size(), quota))
	_auto_fill(roster, pawns.filter(func(p: PieceData) -> bool: return not _roster_has(roster, p)), extra_squares)
	return roster


func validate_roster(roster: Array) -> Dictionary:
	var used_uids: Array[int] = []
	var used_squares: Array[Vector2i] = []
	var cost := 0
	var has_king := false
	for entry in roster:
		if not entry is Dictionary or not entry.get("piece") is PieceData or not entry.get("square") is Vector2i:
			return _fail("Each roster entry needs a piece and a square")
		var owned := _collection_piece(entry["piece"].uid)
		if owned == null:
			return _fail("Piece is not in your collection")
		if not deploy_pool().has(owned):
			return _fail("Your %s is not in this match's pool" % _type_name(owned.type))
		if used_uids.has(owned.uid):
			return _fail("Piece picked twice")
		var square: Vector2i = entry["square"]
		var placement_error := deploy_square_error(owned, square)
		if not placement_error.is_empty():
			return _fail(placement_error)
		if used_squares.has(square):
			return _fail("Two pieces on square %s" % _square_name(square))
		used_uids.append(owned.uid)
		used_squares.append(square)
		cost += owned.deploy_cost()
		has_king = has_king or owned.type == "king"
	if not has_king:
		return _fail("The king must be included")
	if cost > deploy_budget():
		return _fail("Roster costs %d, budget is %d" % [cost, deploy_budget()])
	return {"ok": true, "error": "", "cost": cost}


## Returns the setup for ChessMatch.new(), or {"ok": false, "error": ...} on failure.
## The opponent and the holes are the ones fixed by choose_node() (D75).
func build_match_setup(roster: Array) -> Dictionary:
	var error := _phase_error(Phase.MATCH_SETUP)
	if not error.is_empty():
		return error
	var validation := validate_roster(roster)
	if not validation["ok"]:
		return validation
	var player_roster: Array[Dictionary] = []
	_roster_log.clear()
	for entry in roster:
		var piece := _collection_piece(entry["piece"].uid)
		player_roster.append({"piece": piece.copy(), "square": entry["square"]})
		var logged := piece.to_dict()
		logged["square"] = [entry["square"].x, entry["square"].y]
		_roster_log.append(logged)
	var player_deck: Array[CardData] = []
	for card in deck:
		player_deck.append(card.copy())
	phase = Phase.MATCH
	return {
		"seed": _rng.randi(),
		"player": {"roster": player_roster, "deck": player_deck, "artifacts": artifacts.duplicate()},
		"opponent": _opponent.duplicate(true),
		"holes": _holes.duplicate(),
	}


## result: {"winner": 0|1 (0 = player), "reason", "scores": [p, o], "shields_consumed": [uids],
##          "player_pieces_used": [uids], "player_pieces_moved": [uids]}
func finish_match(result: Dictionary) -> Dictionary:
	var error := _phase_error(Phase.MATCH)
	if not error.is_empty():
		return error
	error = _result_error(result)
	if not error.is_empty():
		return error
	var player_won := int(result["winner"]) == PLAYER
	_remove_used_shields(result.get("shields_consumed", []))
	if player_won:
		points += int(GameConfig.value("economy", "win_points"))
		wins += 1
	_log_match(result, player_won)
	if not player_won:
		_unlock = _artifact_unlock(meta.unlock_random_artifact(_rng))
		_end_run("lost")
		return _ok()
	if map.node(current_node)["type"] == "boss":
		_unlock = _boss_unlock()
		_end_run("won")
		return _ok()
	_reward_offers.clear()
	for card_type in _pick_distinct(_owned_card_pool(_card_pool(GameConfig.value("economy", "reward_card_pool"))), int(GameConfig.value("economy", "reward_choices"))):
		_reward_offers.append(CardData.new(card_type))
	_note_seen("cards", _reward_offers.map(func(c: CardData) -> String: return c.type))
	phase = Phase.REWARD
	return _ok()


func reward_offers() -> Array[CardData]:
	if phase != Phase.REWARD:
		return []
	return _reward_offers.duplicate()


func take_reward(index: int) -> Dictionary:
	var error := _phase_error(Phase.REWARD)
	if not error.is_empty():
		return error
	if index < 0 or index >= _reward_offers.size():
		return _fail("No reward at index %d" % index)
	var card := _reward_offers[index]
	deck.append(card)
	logger.log_event("reward", {"node": current_node, "card": card.to_dict()})
	phase = Phase.MAP
	return _ok()


func skip_reward() -> Dictionary:
	var error := _phase_error(Phase.REWARD)
	if not error.is_empty():
		return error
	var bonus := int(GameConfig.value("economy", "reward_skip_points"))
	points += bonus
	logger.log_event("reward_skip", {"node": current_node, "points": bonus})
	phase = Phase.MAP
	return _ok()


## {"cards": [{"card", "price", "sold"}], "pieces": [{"piece", "price", "sold"}],
##  "artifacts": [{"id", "price", "sold"}], "upgrades": [{"piece", "upgrade", "upgrade_name", "price", "sold"}],
##  "remove_price": int, "removes_left": int}.
## Generated once per visit; cards come from shop.card_pool plus the run's `extra_cards` (D118);
## "artifacts" lists the artifact_pool ids not owned then; "upgrades" puts a shop-only upgrade
## on a random unupgraded collection piece that can take one of shop.upgrade_pool (D81, D86, D117).
func shop_offers() -> Dictionary:
	return _shop.duplicate(true) if phase == Phase.SHOP else {}


func buy_card(index: int) -> Dictionary:
	var error := _phase_error(Phase.SHOP)
	if not error.is_empty():
		return error
	error = _offer_error(_shop["cards"], index)
	if not error.is_empty():
		return error
	var offer: Dictionary = _shop["cards"][index]
	points -= offer["price"]
	offer["sold"] = true
	deck.append(offer["card"])
	logger.log_event("purchase_card", {"node": current_node, "card": offer["card"].to_dict(), "price": offer["price"]})
	return _ok()


func buy_piece(index: int) -> Dictionary:
	var error := _phase_error(Phase.SHOP)
	if not error.is_empty():
		return error
	error = _offer_error(_shop["pieces"], index)
	if not error.is_empty():
		return error
	var offer: Dictionary = _shop["pieces"][index]
	points -= offer["price"]
	offer["sold"] = true
	collection.append(offer["piece"])
	logger.log_event("purchase_piece", {"node": current_node, "piece": offer["piece"].to_dict(), "price": offer["price"]})
	return _ok()


## Buys a shop artifact (D73): it joins `artifacts` for the rest of the run.
func buy_artifact(index: int) -> Dictionary:
	var error := _phase_error(Phase.SHOP)
	if not error.is_empty():
		return error
	error = _offer_error(_shop["artifacts"], index)
	if not error.is_empty():
		return error
	var offer: Dictionary = _shop["artifacts"][index]
	# Defensive: offers leave out owned artifacts, and a bought offer is sold.
	if artifacts.has(offer["id"]):
		return _fail("You already own the %s" % _artifact_name(offer["id"]))
	points -= offer["price"]
	offer["sold"] = true
	artifacts.append(offer["id"])
	logger.set_artifacts(artifacts)
	logger.log_event("purchase_artifact", {"node": current_node, "artifact": offer["id"], "price": offer["price"]})
	return _ok()


## Buys a shop upgrade offer (D81): its upgrade goes on the offered collection piece.
func buy_upgrade(index: int) -> Dictionary:
	var error := _phase_error(Phase.SHOP)
	if not error.is_empty():
		return error
	error = _offer_error(_shop["upgrades"], index)
	if not error.is_empty():
		return error
	var offer: Dictionary = _shop["upgrades"][index]
	var piece: PieceData = offer["piece"]
	if _collection_piece(piece.uid) == null:
		return _fail("Piece is not in your collection")
	if piece.upgrade != "":
		return _fail("This piece already has an upgrade")
	points -= offer["price"]
	offer["sold"] = true
	piece.upgrade = offer["upgrade"]
	logger.log_event("purchase_upgrade", {"node": current_node, "piece": piece.to_dict(), "price": offer["price"]})
	return _ok()


func remove_card(card_uid: int) -> Dictionary:
	var error := _phase_error(Phase.SHOP)
	if not error.is_empty():
		return error
	if _shop["removes_left"] <= 0:
		return _fail("No card removals left in this shop")
	var min_size := int(GameConfig.value("economy", "min_deck_size"))
	if deck.size() <= min_size:
		return _fail("The deck can't have fewer than %d cards" % min_size)
	var price: int = _shop["remove_price"]
	if points < price:
		return _fail(_not_enough_points(price))
	var card := _deck_card(card_uid)
	if card == null:
		return _fail("Card is not in your deck")
	if card.type == "move" and _count_cards("move") == 1:
		return _fail("You can't remove your last Move card: it is the only way to move the king")
	deck.erase(card)
	points -= price
	_shop["removes_left"] -= 1
	logger.log_event("remove_card", {"node": current_node, "card": card.to_dict(), "price": price})
	return _ok()


func leave_shop() -> Dictionary:
	var error := _phase_error(Phase.SHOP)
	if not error.is_empty():
		return error
	phase = Phase.MAP
	return _ok()


## [{"kind": "card"|"piece", "item": CardData|PieceData, "upgrade", "upgrade_name",
##   "price", "state": "open"|"accepted"|"declined"}]. Generated once per visit.
func coaching_offers() -> Array[Dictionary]:
	if phase != Phase.COACHING:
		return []
	return _coaching.duplicate(true)


## {"price": int, "removes_left": int, "min_pieces": int}: coaching's piece removal (D83). Empty outside COACHING.
func coaching_removal() -> Dictionary:
	if phase != Phase.COACHING:
		return {}
	return {
		"price": int(GameConfig.data("economy")["coaching"]["piece_remove_price"]),
		"removes_left": _piece_removes_left,
		"min_pieces": _min_pool_pieces(),
	}


## Coaching (D83): takes a piece out of the collection for good, so it is never drawn again.
## Never the king, never below deploy_pool.min_pieces non-king pieces.
func remove_piece(piece_uid: int) -> Dictionary:
	var error := _phase_error(Phase.COACHING)
	if not error.is_empty():
		return error
	if _piece_removes_left <= 0:
		return _fail("No piece removals left in this coaching")
	var piece := _collection_piece(piece_uid)
	if piece == null:
		return _fail("Piece is not in your collection")
	if piece.type == "king":
		return _fail("You can't remove your king")
	var min_pieces := _min_pool_pieces()
	if collection.size() - 1 <= min_pieces:
		return _fail("You can't have fewer than %d pieces besides the king" % min_pieces)
	var price := int(GameConfig.data("economy")["coaching"]["piece_remove_price"])
	if points < price:
		return _fail(_not_enough_points(price))
	collection.erase(piece)
	points -= price
	_piece_removes_left -= 1
	# A piece removed here may still sit in an open upgrade offer: close it.
	for offer in _coaching:
		if offer["item"] == piece and offer["state"] == "open":
			offer["state"] = "declined"
	logger.log_event("remove_piece", {"node": current_node, "piece": piece.to_dict(), "price": price})
	return _ok()


func accept_coaching(index: int) -> Dictionary:
	var error := _coaching_offer_error(index)
	if not error.is_empty():
		return error
	var offer := _coaching[index]
	if offer["item"].upgrade != "":
		return _fail("This item already has an upgrade")
	if points < offer["price"]:
		return _fail(_not_enough_points(offer["price"]))
	points -= offer["price"]
	offer["item"].upgrade = offer["upgrade"]
	offer["state"] = "accepted"
	logger.log_event("upgrade", {"node": current_node, offer["kind"]: offer["item"].to_dict(), "price": offer["price"]})
	return _ok()


func decline_coaching(index: int) -> Dictionary:
	var error := _coaching_offer_error(index)
	if not error.is_empty():
		return error
	_coaching[index]["state"] = "declined"
	return _ok()


func leave_coaching() -> Dictionary:
	var error := _phase_error(Phase.COACHING)
	if not error.is_empty():
		return error
	phase = Phase.MAP
	return _ok()


## {"kind": "artifact"|"piece_set"|"", "id", "is_new", "text"}; empty until the run ends.
## A boss win adds "set_is_new" and "piece_pool_options": [{"id", "name", "is_new"}] (D94).
func unlock_result() -> Dictionary:
	return _unlock.duplicate()


func summary() -> Dictionary:
	var floor_number := int(current_node_info().get("floor", 0))
	var deck_list: Array[Dictionary] = []
	for card in deck:
		deck_list.append(card.to_dict())
	var pieces: Array[Dictionary] = []
	var upgraded: Array[Dictionary] = []
	for piece in collection:
		pieces.append(piece.to_dict())
		if piece.upgrade != "":
			upgraded.append(piece.to_dict())
	return {
		"result": _result,
		"boss_defeated": _result == "won",
		"floors_cleared": floor_number if _result == "won" else maxi(floor_number - 1, 0),
		"floors_total": map.floors(),
		"wins": wins,
		"points": points,
		"piece_set": piece_set,
		"piece_pool_option": piece_pool_option,
		"artifacts": artifacts.duplicate(),
		"visited": visited.duplicate(),
		"deck": deck_list,
		"collection": pieces,
		"upgraded_pieces": upgraded,
		"unlock": unlock_result(),
	}


## The piece pool option's `collection`, else economy.json starting_collection (D90).
func _build_starting_collection() -> void:
	collection.clear()
	for piece_type in _piece_pool_option_pieces(_piece_pool_option_id()):
		collection.append(PieceData.new(piece_type, piece_set))


func _build_starting_deck() -> void:
	deck.clear()
	var types: Array[String] = []
	types.assign(collection.map(func(piece: PieceData) -> String: return piece.type))
	for card_type in _starting_card_types(types):
		deck.append(CardData.new(card_type))
	deck.append(CardData.new("move"))


## The piece types a piece pool option starts with (D90): its `collection`, else economy.json `starting_collection`.
func _piece_pool_option_pieces(piece_pool_option_id: String) -> Array[String]:
	var pieces: Array[String] = []
	pieces.assign(_piece_pool_option_config(piece_pool_option_id).get("collection", GameConfig.value("economy", "starting_collection")))
	return pieces


## D91: the piece pool option's `pawn_ranks`, else [match.json pawn_rank].
func _piece_pool_option_pawn_ranks(piece_pool_option_id: String) -> Array[int]:
	var ranks: Array[int] = []
	ranks.assign(_piece_pool_option_config(piece_pool_option_id).get("pawn_ranks", [_pawn_rank()]).map(func(rank: Variant) -> int: return int(rank)))
	return ranks


## D93: one card per non-king piece type, in collection order (Move is added on top).
func _starting_card_types(pieces: Array[String]) -> Array[String]:
	var types: Array[String] = []
	for piece_type in pieces:
		if piece_type != "king" and not types.has(piece_type):
			types.append(piece_type)
	return types


## A reward or shop card pool plus the run's piece pool option `extra_cards` (D118), each type once
## so offers stay distinct (D51). Options without `extra_cards` get the pool unchanged.
func _card_pool(pool: Array) -> Array:
	var cards := pool.duplicate()
	for card_type in _piece_pool_option_config().get("extra_cards", []):
		if not cards.has(card_type):
			cards.append(card_type)
	return cards


## D128: a pool without the move cards of piece types the collection lacks.
## Cards that move no particular type (Move) always stay.
func _owned_card_pool(pool: Array) -> Array:
	var owned := collection.map(func(piece: PieceData) -> String: return piece.type)
	return pool.filter(func(card_type: String) -> bool:
		return not GameConfig.data("pieces").has(card_type) or owned.has(card_type))


## The run's piece pool option, or the default piece pool option before a run starts.
func _piece_pool_option_id() -> String:
	return piece_pool_option if not piece_pool_option.is_empty() else default_piece_pool_option()


## A piece pool option's config entry in piece_pool_options.json; "" means the run's piece pool option (default before a run starts).
func _piece_pool_option_config(piece_pool_option_id: String = "") -> Dictionary:
	return GameConfig.data("piece_pool_options")["options"][piece_pool_option_id if not piece_pool_option_id.is_empty() else _piece_pool_option_id()]


func _deploy_squares() -> Array[Vector2i]:
	var squares: Array[Vector2i] = []
	for y in _deploy_rows():
		squares.append_array(_rank_squares(y))
	return squares


func _rank_squares(rank: int) -> Array[Vector2i]:
	var squares: Array[Vector2i] = []
	for x in int(GameConfig.value("match", "board_size")):
		squares.append(Vector2i(x, rank))
	return squares


## The rank's squares centre-out, without king_square().
func _auto_squares(rank: int) -> Array[Vector2i]:
	var squares := _rank_squares(rank)
	squares.erase(king_square())
	var centre := (int(GameConfig.value("match", "board_size")) - 1) / 2.0
	squares.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return absf(a.x - centre) < absf(b.x - centre) or (absf(a.x - centre) == absf(b.x - centre) and a.x < b.x))
	return squares


## Places the pieces in order on the squares in order while the deploy budget allows; returns how many were placed.
func _auto_fill(roster: Array[Dictionary], pieces: Array, squares: Array[Vector2i]) -> int:
	var budget := deploy_budget()
	for entry in roster:
		budget -= entry["piece"].deploy_cost()
	var placed := 0
	for piece: PieceData in pieces:
		if not squares.is_empty() and piece.deploy_cost() <= budget:
			roster.append({"piece": piece, "square": squares.pop_front()})
			budget -= piece.deploy_cost()
			placed += 1
	return placed


## _auto_squares(rank) without the squares the roster already uses.
func _free_auto_squares(rank: int, roster: Array[Dictionary]) -> Array[Vector2i]:
	var squares := _auto_squares(rank)
	for entry in roster:
		squares.erase(entry["square"])
	return squares


## True if `piece` (this exact instance) already has a square in `roster`.
func _roster_has(roster: Array[Dictionary], piece: PieceData) -> bool:
	return roster.any(func(entry: Dictionary) -> bool: return entry["piece"] == piece)


## Auto's pawn quota (D92): the piece pool option's `auto_pawns`, else economy.json default_roster.pawns.
func _auto_pawn_quota() -> int:
	return int(_piece_pool_option_config().get("auto_pawns", GameConfig.data("economy")["default_roster"]["pawns"]))


func _deploy_rows() -> int:
	return int(GameConfig.value("match", "deploy_rows"))


func _pawn_rank() -> int:
	return int(GameConfig.value("match", "pawn_rank"))


func _piece_rank() -> int:
	return int(GameConfig.value("match", "piece_rank"))


## A piece type as players read it: "bounty_hunter" -> "bounty hunter" (D77 messages).
func _type_name(piece_type: String) -> String:
	return piece_type.replace("_", " ")


func _square_name(square: Vector2i) -> String:
	return "%s%d" % [FILES[square.x], square.y + 1]


func _artifact_name(artifact_id: String) -> String:
	return String(GameConfig.data("artifacts")["artifacts"][artifact_id]["name"])


## D75: holes for the coming match if either side has Sinkholes, rolled with the run's RNG.
func _roll_holes() -> Array[Vector2i]:
	var holes: Array[Vector2i] = []
	if artifacts.has("holes") or _opponent["artifacts"].has("holes"):
		holes = ChessMatch.roll_holes(_rng, int(GameConfig.value("match", "board_size")), _deploy_rows())
	return holes


## D78–D82: every guaranteed piece, then weighted draws without replacement until
## pool_size() pieces, in collection order. A collection smaller than that gives all of it.
func _draw_pool() -> Array[PieceData]:
	var picked: Array[PieceData] = []
	var candidates: Array[PieceData] = []
	for piece in collection:
		if piece.type == "king":
			continue
		if is_guaranteed(piece):
			picked.append(piece)
		elif draw_weight(piece) > 0.0:
			candidates.append(piece)
	while picked.size() < pool_size() and not candidates.is_empty():
		var total := 0.0
		for piece in candidates:
			total += draw_weight(piece)
		var roll := _pool_rng.randf() * total
		var index := candidates.size() - 1
		for i in candidates.size():
			roll -= draw_weight(candidates[i])
			if roll < 0.0:
				index = i
				break
		picked.append(candidates.pop_at(index))
	var pool: Array[PieceData] = []
	pool.assign(collection.filter(func(p: PieceData) -> bool: return picked.has(p)))
	return pool


func _min_pool_pieces() -> int:
	return int(GameConfig.data("economy")["deploy_pool"]["min_pieces"])


func _is_better_pick(a: PieceData, b: PieceData) -> bool:
	if a.deploy_cost() != b.deploy_cost():
		return a.deploy_cost() > b.deploy_cost()
	return a.upgrade != "" and b.upgrade == ""


func _opponent_setup(opponent_id: String) -> Dictionary:
	var cfg: Dictionary = GameConfig.data("opponents")[opponent_id]
	var roster: Array[Dictionary] = []
	for entry in cfg["pieces"]:
		roster.append({"piece": PieceData.new(entry["type"], "standard"), "square": Vector2i(int(entry["square"][0]), int(entry["square"][1]))})
	var opponent_deck: Array[CardData] = []
	for card_type in cfg["deck"]:
		opponent_deck.append(CardData.new(card_type))
	var opponent_artifacts: Array[String] = []
	opponent_artifacts.assign(_pick_distinct(GameConfig.data("artifacts")["opponent_pool"], int(cfg["artifact_count"])))
	return {
		"id": opponent_id,
		"name": cfg["name"],
		"difficulty": cfg["difficulty"],
		"search_depth": int(cfg["search_depth"]),
		"random_chance": float(cfg["random_chance"]),
		"hidden_cards": int(cfg.get("hidden_cards", GameConfig.value("match", "opponent_hidden_cards"))),
		"roster": roster,
		"deck": opponent_deck,
		"artifacts": opponent_artifacts,
	}


func _result_error(result: Dictionary) -> Dictionary:
	var winner: Variant = result.get("winner")
	if not (winner is int or winner is float) or not int(winner) in [0, 1]:
		return _fail("Match result needs winner 0 (player) or 1 (opponent)")
	var scores: Variant = result.get("scores", [0, 0])
	if not scores is Array or scores.size() != 2:
		return _fail("Match result scores must be [player, opponent]")
	for key in ["shields_consumed", "player_pieces_used", "player_pieces_moved"]:
		if not result.get(key, []) is Array:
			return _fail("Match result %s must be an array of piece uids" % key)
	return {}


func _remove_used_shields(uids: Array) -> void:
	for uid in uids:
		var piece := _collection_piece(int(uid))
		if piece != null and piece.upgrade == "shield":
			piece.upgrade = ""


func _log_match(result: Dictionary, player_won: bool) -> void:
	var deck_list: Array[Dictionary] = []
	for card in deck:
		deck_list.append(card.to_dict())
	var node_info := current_node_info()
	logger.log_match({
		"node": current_node,
		"floor": node_info["floor"],
		"opponent": node_info["opponent"],
		"result": "win" if player_won else "loss",
		"reason": String(result.get("reason", "")),
		"scores": result.get("scores", [0, 0]),
		"deck": deck_list,
		"roster": _roster_log.duplicate(true),
		"pieces_used": _logged_roster_pieces(result.get("player_pieces_used", [])),
		"pieces_moved": _logged_roster_pieces(result.get("player_pieces_moved", [])),
		"shields_consumed": result.get("shields_consumed", []),
		"points_after": points,
	})


## Roster entries as they were at match start, so a shield used in the match still shows.
func _logged_roster_pieces(uids: Array) -> Array[Dictionary]:
	var pieces: Array[Dictionary] = []
	for entry in _roster_log:
		if uids.has(entry["uid"]) or uids.has(float(entry["uid"])):
			pieces.append(entry.duplicate())
	return pieces


func _end_run(result: String) -> void:
	_result = result
	phase = Phase.RUN_END
	logger.finish_run(summary())


func _artifact_unlock(artifact_id: String) -> Dictionary:
	if artifact_id == "":
		return {"kind": "artifact", "id": "", "is_new": false, "text": "Every artifact is already unlocked."}
	# The run end screen reveals it.
	_note_seen("artifacts", [artifact_id])
	return {"kind": "artifact", "id": artifact_id, "is_new": true, "text": "New artifact unlocked: %s" % _artifact_name(artifact_id)}


## D94: a boss win unlocks piece_sets.json boss_unlock and every piece_pool_options.json boss_unlock id.
func _boss_unlock() -> Dictionary:
	var set_id: String = GameConfig.value("piece_sets", "boss_unlock")
	var set_is_new := meta.unlock_piece_set(set_id)
	var set_name: String = GameConfig.data("piece_sets")["sets"][set_id]["name"]
	var lines: Array[String] = ["New piece set unlocked: %s" % set_name if set_is_new else "%s pieces were already unlocked." % set_name]
	var unlocked_piece_pool_options: Array[Dictionary] = []
	var is_new := set_is_new
	for piece_pool_option_id in GameConfig.value("piece_pool_options", "boss_unlock"):
		var piece_pool_option_is_new := meta.unlock_piece_pool_option(piece_pool_option_id)
		var piece_pool_option_name: String = GameConfig.data("piece_pool_options")["options"][piece_pool_option_id]["name"]
		unlocked_piece_pool_options.append({"id": piece_pool_option_id, "name": piece_pool_option_name, "is_new": piece_pool_option_is_new})
		lines.append("New piece pool unlocked: %s" % piece_pool_option_name if piece_pool_option_is_new else "%s was already unlocked." % piece_pool_option_name)
		is_new = is_new or piece_pool_option_is_new
	return {"kind": "piece_set", "id": set_id, "is_new": is_new, "set_is_new": set_is_new,
		"piece_pool_options": unlocked_piece_pool_options, "text": "\n".join(lines)}


func _generate_shop() -> void:
	var shop_cfg: Dictionary = GameConfig.data("economy")["shop"]
	var cards: Array[Dictionary] = []
	for card_type in _pick_distinct(_card_pool(shop_cfg["card_pool"]), int(shop_cfg["card_offers"])):
		var card := CardData.new(card_type)
		var rarity: String = "rare" if card.is_rare() else "normal"
		cards.append({"card": card, "price": int(shop_cfg["card_prices"][rarity]), "sold": false})
	var pieces: Array[Dictionary] = []
	for piece_type in _pick_distinct(shop_cfg["piece_pool"], int(shop_cfg["piece_offers"])):
		pieces.append({"piece": PieceData.new(piece_type, piece_set), "price": int(shop_cfg["piece_prices"][piece_type]), "sold": false})
	var artifact_offers: Array[Dictionary] = []
	for artifact_id: String in shop_cfg["artifact_pool"]:
		if not artifacts.has(artifact_id):
			artifact_offers.append({"id": artifact_id, "price": int(shop_cfg["artifact_prices"][artifact_id]), "sold": false})
	var upgrade_offers: Array[Dictionary] = []
	var shop_upgrades: Array = shop_cfg["upgrade_pool"]
	var plain := collection.filter(func(p: PieceData) -> bool:
		return p.type != "king" and p.upgrade == "" and not _upgrades_for(p, shop_upgrades).is_empty())
	for piece in _pick_distinct(plain, int(shop_cfg["upgrade_offers"])):
		var upgrade_ids := _upgrades_for(piece, shop_upgrades)
		var upgrade_id: String = upgrade_ids[_rng.randi_range(0, upgrade_ids.size() - 1)]
		var upgrade_cfg: Dictionary = GameConfig.data("upgrades")["piece"][upgrade_id]
		upgrade_offers.append({"piece": piece, "upgrade": upgrade_id, "upgrade_name": upgrade_cfg["name"],
			"price": int(upgrade_cfg["price"]), "sold": false})
	_note_seen("cards", cards.map(func(offer: Dictionary) -> String: return offer["card"].type))
	_note_seen("pieces", pieces.map(func(offer: Dictionary) -> String: return offer["piece"].type))
	_note_seen("artifacts", artifact_offers.map(func(offer: Dictionary) -> String: return offer["id"]))
	_shop = {
		"cards": cards,
		"pieces": pieces,
		"artifacts": artifact_offers,
		"upgrades": upgrade_offers,
		"remove_price": int(shop_cfg["remove_price"]),
		"removes_left": int(shop_cfg["removes_per_visit"]),
	}


func _offer_error(offers: Array, index: int) -> Dictionary:
	if index < 0 or index >= offers.size():
		return _fail("No offer at index %d" % index)
	if offers[index]["sold"]:
		return _fail("Already bought")
	if points < offers[index]["price"]:
		return _fail(_not_enough_points(offers[index]["price"]))
	return {}


func _generate_coaching() -> void:
	_coaching.clear()
	var coaching_cfg: Dictionary = GameConfig.data("economy")["coaching"]
	var cards := deck.filter(func(c: CardData) -> bool: return c.upgrade == "")
	var pieces := collection.filter(func(p: PieceData) -> bool: return p.upgrade == "")
	for card in _pick_distinct(cards, int(coaching_cfg["card_offers"])):
		_coaching.append(_coaching_offer("card", card))
	for piece in _pick_distinct(pieces, int(coaching_cfg["piece_offers"])):
		_coaching.append(_coaching_offer("piece", piece))
	_piece_removes_left = int(coaching_cfg["piece_removes_per_visit"])


## The ids in `upgrade_ids` the piece may take: its type is not in the upgrade's `not_for`
## (Called Up skips pawns, D86) and, if the upgrade has `only_for`, is in it (+1 Mark / +1 Sap, D117).
func _upgrades_for(piece: PieceData, upgrade_ids: Array) -> Array:
	return upgrades_for_type(piece.type, upgrade_ids)


## The same rule by piece type (the Compendium lists a piece's possible upgrades).
static func upgrades_for_type(piece_type: String, upgrade_ids: Array) -> Array:
	var upgrades_cfg: Dictionary = GameConfig.data("upgrades")["piece"]
	return upgrade_ids.filter(func(id: String) -> bool:
		var cfg: Dictionary = upgrades_cfg[id]
		return not piece_type in cfg.get("not_for", []) and (not cfg.has("only_for") or piece_type in cfg["only_for"]))


func _coaching_offer(kind: String, item: RefCounted) -> Dictionary:
	var upgrades_cfg: Dictionary = GameConfig.data("upgrades")[kind]
	# Shop-only upgrades (Called Up D81, +1 Mark / +1 Sap D117) are never coached.
	var upgrade_ids: Array = upgrades_cfg.keys().filter(func(id: String) -> bool: return not upgrades_cfg[id].get("shop_only", false))
	var upgrade_id: String = upgrade_ids[_rng.randi_range(0, upgrade_ids.size() - 1)]
	return {
		"kind": kind,
		"item": item,
		"upgrade": upgrade_id,
		"upgrade_name": upgrades_cfg[upgrade_id]["name"],
		"price": int(upgrades_cfg[upgrade_id]["price"]),
		"state": "open",
	}


func _coaching_offer_error(index: int) -> Dictionary:
	var error := _phase_error(Phase.COACHING)
	if not error.is_empty():
		return error
	if index < 0 or index >= _coaching.size():
		return _fail("No coaching offer at index %d" % index)
	if _coaching[index]["state"] != "open":
		return _fail("This offer was already %s" % _coaching[index]["state"])
	return {}


## Up to count distinct entries of pool in random order, using the run's RNG.
func _pick_distinct(pool: Array, count: int) -> Array:
	var remaining := pool.duplicate()
	var picked := []
	while picked.size() < count and not remaining.is_empty():
		picked.append(remaining.pop_at(_rng.randi_range(0, remaining.size() - 1)))
	return picked


func _count_cards(card_type: String) -> int:
	return deck.filter(func(c: CardData) -> bool: return c.type == card_type).size()


func _find_king() -> PieceData:
	for piece in collection:
		if piece.type == "king":
			return piece
	return null


func _collection_piece(uid: int) -> PieceData:
	for piece in collection:
		if piece.uid == uid:
			return piece
	return null


func _deck_card(uid: int) -> CardData:
	for card in deck:
		if card.uid == uid:
			return card
	return null


func _phase_error(expected: Phase) -> Dictionary:
	if phase == expected:
		return {}
	return _fail("Not allowed now: the run is in %s, this needs %s" % [phase_name(), Phase.keys()[expected]])


func _not_enough_points(price: int) -> String:
	return "Not enough points (costs %d, you have %d)" % [price, points]


## Records ids of `kind` in the Compendium (MetaStore.mark_seen).
func _note_seen(kind: String, ids: Array) -> void:
	meta.mark_seen(kind, ids)


func _ok() -> Dictionary:
	return {"ok": true, "error": ""}


func _fail(message: String) -> Dictionary:
	return {"ok": false, "error": message}
