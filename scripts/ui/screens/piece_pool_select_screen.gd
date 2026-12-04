extends StartSelectScreen
## New run, step 1 (D100): the piece pool option, i.e. which pieces the run starts
## with (every match's pool is drawn from them). Playable options, then the
## coming-soon ones, then fillers (D96). Picking one moves on to the piece set.


func _eyebrow() -> String:
	return "New run · step 1"


func _title() -> String:
	return "Choose your piece pool"


func _subtitle() -> String:
	return "The pieces you start the run with. Every match draws its pool from them."


func _initial_id() -> String:
	return Game.run.piece_pool_option if not Game.run.piece_pool_option.is_empty() else Game.run.default_piece_pool_option()


func _confirm(id: String) -> Dictionary:
	return Game.run.choose_piece_pool_option(id)


func _entries() -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	for option in Game.run.available_piece_pool_options():
		entries.append({"id": option["id"], "name": option["name"], "desc": option["desc"], "is_locked": option["locked"],
			"lock": BOSS_LOCK, "tokens": _option_tokens(option["pieces"]), "lines": _option_lines(option)})
	for option: Dictionary in GameConfig.data("piece_pool_options")["coming_soon"]:
		entries.append({"id": "", "name": option["name"], "desc": option["desc"], "is_locked": true,
			"lock": SOON_LOCK, "tokens": _placeholder_tokens(), "lines": Array(String(option["desc"]).split(". ", false))})
	return _fill_row(entries, "piece pool")


## A piece pool option's rules as RunSession gives them (D91, D93): where its pawns
## start, its starting deck size (the strip shows its pieces).
func _option_lines(option: Dictionary) -> Array[String]:
	return ["Pawns start on %s" % RunSession.pawn_ranks_text(option["pawn_ranks"]), "Starting deck: %d cards" % option["deck_size"]]


## The option's pieces, each with how many it holds under it: the classic
## pieces in PIECE_ORDER, then any others (Medieval, D101) in collection order.
func _option_tokens(collection: Array) -> HBoxContainer:
	var row := _strip()
	var types: Array[String] = PIECE_ORDER.duplicate()
	for piece_type: String in collection:
		if not types.has(piece_type):
			types.append(piece_type)
	for piece_type in types:
		var count := collection.count(piece_type)
		if count > 0:
			row.add_child(_token_cell(PieceData.new(piece_type), "×%d" % count))
	return row
