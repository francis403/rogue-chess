class_name EventText
extends RefCounted
## Turns ChessMatch events into short log lines. "" means "don't log this one".

const FILES := "abcdef"


static func square_name(square: Vector2i) -> String:
	return "%s%d" % [FILES[square.x], square.y + 1]


static func reason_text(reason: String, player_won: bool) -> String:
	match reason:
		"king":
			return "The enemy king was captured." if player_won else "Your king was captured."
		"score":
			return "First to the target score." if player_won else "The opponent reached the target score first."
		"no_moves":
			return "The opponent had no legal move." if player_won else "You had no legal move."
		"turn_limit":
			return "Turn limit reached with the higher score." if player_won else "Turn limit reached; ties go to the opponent."
		"debug":
			return "Won with the debug menu." if player_won else "Lost with the debug menu."
	return reason


## The artifact points inside a capture's (or burn-out's) `points`, as
## [{"id": artifact id, "points": n}]: Trophy Case (the capturer's and the victim
## owner's, summed: trophy_owners()), then the player's Deep Vision penalty when a
## player piece is taken. The engine folds them into `points` (D27, D68);
## `artifacts` is [player's ids, opponent's ids].
static func bonuses(event: Dictionary, artifacts: Array) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	if not event["type"] in ["capture", "burn_out"] or (artifacts[0] as Array).is_empty() and (artifacts[1] as Array).is_empty():
		return found
	var table: Dictionary = GameConfig.data("artifacts")["artifacts"]
	var trophies := trophy_owners(event, artifacts).size()
	if trophies > 0:
		found.append({"id": "capture_bonus", "points": trophies * int(table["capture_bonus"]["amount"])})
	if int(event["side"]) == ChessMatch.PLAYER and (artifacts[ChessMatch.PLAYER] as Array).has("foresight"):
		found.append({"id": "foresight", "points": int(table["foresight"]["penalty"])})
	return found


## The sides whose Trophy Case adds to this capture (D27): the credited side and the
## victim's owner, each if it holds one.
static func trophy_owners(event: Dictionary, artifacts: Array) -> Array[int]:
	var owners: Array[int] = []
	for owner in [int(event["by_side"]), int(event["side"])]:
		if (artifacts[owner] as Array).has("capture_bonus") and not owners.has(owner):
			owners.append(owner)
	return owners


## ", incl. +1 Trophy Case" for the artifact points in a capture, else "".
static func bonus_note(parts: Array[Dictionary]) -> String:
	if parts.is_empty():
		return ""
	return ", incl. %s" % ", ".join(parts.map(func(part: Dictionary) -> String: return "+%d %s" % [part["points"], Ui.artifact_name(part["id"])]))


## names: [player name, opponent name]; artifacts: [player's ids, opponent's ids]
## (names the artifact points in a capture line).
static func describe(event: Dictionary, names: Array, artifacts: Array = [[], []]) -> String:
	var who: String = names[int(event.get("side", 0))] if event.has("side") else ""
	match event["type"]:
		"turn_start":
			return "— Round %d · %s —" % [event["round"], "Your turn" if event["side"] == 0 else "%s's turn" % who]
		"card_played":
			return "%s played %s (%d)" % [who, Ui.piece_name(event["card_type"]), event["cost"]]
		"move":
			return "%s %s → %s" % [Ui.piece_name(event["piece_type"]), square_name(event["from"]), square_name(event["to"])]
		"capture":
			var verb := "exploded" if event["cause"] == "explosion" else "captured"
			var line := "%s %s on %s" % [Ui.piece_name(event["piece_type"]), verb, square_name(event["square"])]
			if event["points"] == 0:  # a king is worth nothing: no "(+0)"
				return line
			return "%s (+%d%s)" % [line, event["points"], bonus_note(bonuses(event, artifacts))]
		"shield_block":
			return "Shield on %s blocked the %s" % [square_name(event["square"]), "blast" if event["cause"] == "explosion" else "capture"]
		"explosion":
			return "Powder Keg explodes at %s" % square_name(event["square"])
		"ignite":
			return "Piece on %s ignites (%d turns)" % [square_name(event["square"]), event["turns_left"]]
		"burn_out":
			return "%s on %s burned out (+%d to %s%s)" % [Ui.piece_name(event["piece_type"]), square_name(event["square"]), event["points"], names[int(event["by_side"])], bonus_note(bonuses(event, artifacts))]
		"promotion":
			return "Pawn promoted to Queen on %s" % square_name(event["square"])
		"redraw":
			return "%s redrew the hand" % who
		"reveal":
			var count: int = event["count"]
			var left := "none hidden now" if int(event["hidden"]) == 0 else "%d still hidden" % event["hidden"]
			return "%s scouted %d card%s · %s" % [who, count, "" if count == 1 else "s", left]
		"shuffle":
			return "%s shuffled %d cards into the draw pile" % [who, event["count"]]
		"check":
			var line := "Check! %s king on %s is attacked" % ["Your" if event["side"] == 0 else "%s's" % who, square_name(event["king_square"])]
			return line if event["can_escape"] else line + " (no escape)"
		"escape":
			return "%s escaped %s → %s (−%d energy next turn)" % [who, square_name(event["from"]), square_name(event["to"]), event["cost"]]
		"escape_declined":
			return "%s stayed in check" % who
		"energy":
			if int(event.get("escape_penalty", 0)) > 0:
				return "%s starts with %d energy (−%d from escapes)" % [who, event["energy"], event["escape_penalty"]]
			return ""
		"match_over":
			return "Match over — you win" if int(event["winner"]) == 0 else "Match over — %s wins" % names[1]
	return ""
