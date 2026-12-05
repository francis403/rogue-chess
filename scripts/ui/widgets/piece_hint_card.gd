class_name PieceHintCard
extends PanelContainer
## The board's hover card for a piece with rules text (D127). Layout and styles
## live in scenes/widgets/piece_hint_card.tscn: a squared, bordered panel with a
## header (mini token, name, whose it is and its worth), a brass rule, the rules
## text, and a footer for match state (Jester form, Cat lives, Mark) shown only
## when there is any. This script only fills it in. Shown by BoardView as its
## custom tooltip.

const SCENE_PATH := "res://scenes/widgets/piece_hint_card.tscn"


static func create(token: PieceToken) -> PieceHintCard:
	var card: PieceHintCard = load(SCENE_PATH).instantiate()
	card.show_token(token)
	return card


func show_token(token: PieceToken) -> void:
	var mini: PieceToken = %Token
	mini.piece_type = token.piece_type
	mini.side = token.side
	mini.piece_set = token.piece_set
	%Name.text = Ui.piece_name(token.piece_type)
	var owner_text := "Your piece" if token.side == ChessMatch.PLAYER else "Opponent's piece"
	%Owner.text = "%s · worth %d" % [owner_text, PieceData.new(token.piece_type, token.piece_set).value()]
	%Rules.text = Ui.piece_desc(token.piece_type)
	var states := state_lines(token)
	for text in states:
		%States.add_child(Ui.chip(text, Palette.BRASS))
	%Footer.visible = not states.is_empty()
	%FooterRule.visible = not states.is_empty()


## The tooltip window's own panel would draw a second, rounded box around this one.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PARENTED and get_parent() is Window:
		get_parent().add_theme_stylebox_override("panel", StyleBoxEmpty.new())


## Match state worth reading on the card: Jester form, Cat lives, Mark.
static func state_lines(token: PieceToken) -> Array[String]:
	var lines: Array[String] = []
	if token.form != "":
		lines.append("%s form" % Ui.piece_name(token.form))
	if GameConfig.data("pieces").get(token.piece_type, {}).has("lives"):
		lines.append("%d %s left" % [token.lives_left, "life" if token.lives_left == 1 else "lives"])
	if token.is_marked:
		lines.append("Marked")
	return lines
