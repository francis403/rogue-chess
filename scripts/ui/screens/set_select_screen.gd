extends StartSelectScreen
## New run, step 2 (D100): the piece set, i.e. how every piece plays. Picking one
## starts the run with it and step 1's piece pool option (then artifacts or the map).
## Back returns to step 1 with its choice kept.

## The set tiles' tooltip line about the worth strip.
const WORTH_TIP := "Under each piece: its worth, the pick cost and the points for capturing it."


func _eyebrow() -> String:
	return "New run · step 2"


func _title() -> String:
	return "Choose your piece set"


func _subtitle() -> String:
	return "How every piece you own plays, including pieces you buy."


func _back_text() -> String:
	return "Back"


func _back() -> void:
	Game.run.back_to_piece_pool_select()
	Game.show_phase()


func _initial_id() -> String:
	return String(GameConfig.value("piece_sets", "default_unlocked")[0])


func _confirm(id: String) -> Dictionary:
	return Game.run.choose_piece_set(id)


func _entries() -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	for piece_set in Game.run.available_piece_sets():
		entries.append({"id": piece_set["id"], "name": piece_set["name"], "desc": "%s\n%s" % [piece_set["desc"], WORTH_TIP],
			"is_locked": piece_set["locked"], "lock": BOSS_LOCK, "tokens": _worth_tokens(piece_set["id"]), "lines": _set_lines(piece_set["id"])})
	return _fill_row(entries, "piece set")


## A piece set's rules, from config/piece_sets.json.
func _set_lines(set_id: String) -> Array[String]:
	var data: Dictionary = GameConfig.data("piece_sets")["sets"][set_id]
	var modifier := int(data.get("value_modifier", 0))
	var lines: Array[String] = ["Classic piece worth" if modifier == 0 else "Each piece is worth %d less" % -modifier]
	if data.has("burn_turns"):
		lines.append("Burns %d turns once moved" % int(data["burn_turns"]))
	else:
		lines.append("Nothing burns: the steady set")
	if data.has("capture_bonus"):
		lines.append("Burning captures: +%d points" % int(data["capture_bonus"]))
	return lines


## Each piece of the set with its capture worth under it.
func _worth_tokens(set_id: String) -> HBoxContainer:
	var row := _strip()
	for piece_type in PIECE_ORDER:
		var data := PieceData.new(piece_type, set_id)
		row.add_child(_token_cell(data, "king" if piece_type == "king" else str(data.value())))
	return row
