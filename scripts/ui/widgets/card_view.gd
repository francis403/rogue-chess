class_name CardView
extends Control
## A card like a notation slip: cost coin, big glyph, name, upgrade ribbon.
## Lifts and grows slightly on hover; sinks (hollow cost coin, dim glyph) when
## unplayable; lifts further with a brass edge and glow when selected.
## Match extras: a key cap ("1".."5"), a deal-in from the deck side, a discard
## sweep, and drag-to-play (set drag_payload). Minis (create_mini) are the
## opponent's shown cards: glyph and cost only, the name is in the tooltip.
## Built from nodes in scenes/widgets/card_view.tscn (card_view_mini.tscn moves
## the glyph and coin for minis). Children are anchored in proportion, so a card
## of any size keeps the layout; this script fills them in, sizes their text
## (never under MIN_FONT) and colours them by state. Only the glyph art is drawn.
## Lift, flip, deal-in and sweep move the Face (or Back) node, never the card
## itself, so a container's layout never cuts them short.

signal pressed
signal hovered(is_over: bool)
signal drag_started

const SCENE_PATH := "res://scenes/widgets/card_view.tscn"
const MINI_SCENE_PATH := "res://scenes/widgets/card_view_mini.tscn"
## The scene's default size; the children's anchors are laid out for it.
const SIZE := Vector2(104, 146)
## The opponent's hand: shown cards (minis) and hidden ones (backs) share this size.
const MINI := Vector2(40, 56)
## Smallest text on a card (px at 1280x720).
const MIN_FONT := 12
## Text sizes at SIZE (scaled with the card): the name, a name that wraps onto
## two lines, the cost figure and the upgrade ribbon / effect tag.
const NAME_FONT := 15
const NAME_FONT_WRAPPED := 13
const COST_FONT := 15
const RIBBON_FONT := 10
## The cost coin's outer radius at SIZE (its figure scales with the coin).
const COIN_RADIUS := 12.5
## Where the ribbon goes on a card too narrow to fit it beside the coin: under
## the coin, left aligned with it (anchor share of the card's width and height).
const RIBBON_UNDER_COIN := Vector2(0.0385, 0.2158)

var card: CardData
var is_back: bool = false
var is_mini: bool = false
var is_playable: bool = true:
	set(value):
		is_playable = value
		_refresh()
var is_selected: bool = false:
	set(value):
		is_selected = value
		_update_lift()
var is_highlighted: bool = false:
	set(value):
		is_highlighted = value
		_update_lift()
var is_interactive: bool = true
## Not interactive, but still shows its tooltip on hover (read-only lists).
var is_inspectable: bool = false
## Shows the cost coin. Turn it off on mini cards too small for a readable
## figure (the roster's opponent deck): the cost is then in the tooltip only.
var show_cost: bool = true:
	set(value):
		show_cost = value
		_refresh()
## Small key cap above the name ("" = none).
var key_hint: String = "":
	set(value):
		key_hint = value
		_refresh()
## Seconds to wait before dealing in from the deck side (-1 = no deal-in).
var deal_delay: float = -1.0
## Data handed to a drop target when the card is dragged (null = not draggable).
var drag_payload: Variant = null

var _is_hovered: bool = false
## Polygon points reused by every glyph redraw (arrow heads, the Cheaper arrow, the Scout's eye).
var _triangle: PackedVector2Array = PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
var _eye: PackedVector2Array = PackedVector2Array()
## The ribbon's and the effect tag's place in the scene (beside the coin).
var _tag_spot: Vector2
var _lift: float = 0.0:
	set(value):
		_lift = value
		_apply_motion()
## Turning over: 0 shows the back, 1 the face; the card narrows to edge-on at
## 0.5 and swaps sides there.
var flip: float = 1.0:
	set(value):
		flip = value
		_apply_motion()
## Extra offset while dealing in or sweeping out.
var _slide: Vector2 = Vector2.ZERO:
	set(value):
		_slide = value
		_apply_motion()


static func create(card_data: CardData, card_size: Vector2 = SIZE) -> CardView:
	var view := _instance(SCENE_PATH, card_size)
	view.card = card_data
	view.tooltip_text = Ui.card_tooltip(card_data)
	return view


## A read-only mini face (MINI): its name, cost and rules show in the tooltip.
static func create_mini(card_data: CardData) -> CardView:
	var view := _instance(MINI_SCENE_PATH, MINI)
	view.card = card_data
	view.tooltip_text = Ui.card_tooltip(card_data)
	view.is_mini = true
	view.is_interactive = false
	view.is_inspectable = true
	return view


static func create_back(card_size: Vector2 = MINI) -> CardView:
	var view := _instance(SCENE_PATH, card_size)
	view.is_back = true
	view.is_interactive = false
	return view


static func _instance(scene_path: String, card_size: Vector2) -> CardView:
	var view: CardView = load(scene_path).instantiate()
	view.custom_minimum_size = card_size
	return view


func _ready() -> void:
	_tag_spot = Vector2(%Ribbon.anchor_left, %Ribbon.anchor_top)
	%Glyph.draw.connect(_draw_glyph)
	%Cheaper.draw.connect(_draw_cheaper_arrow)
	resized.connect(_refresh)
	_refresh()
	_apply_motion()
	if deal_delay >= 0.0:
		_deal_in()
	if not is_interactive:
		mouse_filter = Control.MOUSE_FILTER_PASS if is_inspectable else Control.MOUSE_FILTER_IGNORE
		return
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	mouse_entered.connect(_set_hover.bind(true))
	mouse_exited.connect(_set_hover.bind(false))


## Slides in from the right (where the draw pile sits) and fades up, with a card_draw.
func _deal_in() -> void:
	modulate.a = 0.0
	_slide = Vector2(0, 0) if Motion.reduced() else Vector2(140, 24)
	var tween := Motion.tween(self)
	tween.tween_interval(deal_delay)
	tween.tween_callback(Sfx.play.bind("card_draw"))
	tween.set_parallel()
	tween.chain().tween_property(self, "modulate:a", 1.0, Motion.time("deal") * 0.6)
	tween.tween_property(self, "_slide", Vector2.ZERO, Motion.time("deal"))


## Discarded: drops away and fades (no slide with reduced motion), then leaves the
## layout so the cards still held re-centre in the hand.
func sweep_out() -> void:
	var tween := Motion.tween(self, "in").set_parallel()
	tween.tween_property(self, "modulate:a", 0.0, Motion.time("sweep"))
	if not Motion.reduced():
		tween.tween_property(self, "_slide", Vector2(60, 40), Motion.time("sweep"))
	tween.chain().tween_callback(hide)


func _get_drag_data(_at_position: Vector2) -> Variant:
	if drag_payload == null or not is_interactive:
		return null
	drag_started.emit()
	var holder := Control.new()
	var ghost := CardView.create(card, size)
	ghost.is_interactive = false
	ghost.is_playable = is_playable
	ghost.position = -size / 2.0
	ghost.modulate.a = 0.85
	holder.add_child(ghost)
	set_drag_preview(holder)
	return drag_payload


func _gui_input(event: InputEvent) -> void:
	if not is_interactive:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		pressed.emit()


func _set_hover(value: bool) -> void:
	if value and not _is_hovered and is_playable:
		Sfx.play("card_hover")
	_is_hovered = value
	_update_lift()
	hovered.emit(value)


func _update_lift() -> void:
	var target := 0.0
	if is_selected:
		target = 14.0
	elif _is_hovered or is_highlighted:
		target = 6.0
	if not is_inside_tree():
		_lift = target
		return
	Motion.tween(self).tween_property(self, "_lift", target, Motion.time("quick"))




## Places the face (or back) for the lift, flip and slide: it grows a little
## with the lift (hover 2 %, selected 5 %) and narrows to edge-on mid-flip.
func _apply_motion() -> void:
	if not is_node_ready():
		return
	var turn := absf(2.0 * flip - 1.0)
	var shows_back := is_back or flip < 0.5
	%Back.visible = shows_back
	%Face.visible = not shows_back
	%Back.scale = Vector2(turn, 1.0)
	var grow := 1.0 + _lift * 0.0036
	%Face.scale = Vector2(grow * turn, grow)
	%Face.position = _slide + Vector2(0, -_lift)
	_style_frame()


## Fills the face in for the card and its state, and sizes its text for the card's size.
func _refresh() -> void:
	if not is_node_ready() or card == null:
		return
	var scale_factor := _scale()
	var ink := Palette.IVORY if is_playable else Palette.IVORY_FAINT
	_style_frame()
	%Glyph.queue_redraw()
	_fill_cost()
	%Name.text = card.display_name()
	%Name.add_theme_color_override("font_color", ink)
	_fit_name(scale_factor)
	%KeyCap.visible = key_hint != ""
	var cap_label: Label = %KeyCap.get_node("Text")
	cap_label.text = key_hint
	_set_font(cap_label, UiFonts.numbers(), MIN_FONT)
	cap_label.add_theme_color_override("font_color", Palette.IVORY_SOFT if is_selected else Palette.IVORY_FAINT)
	(%KeyCap.get_theme_stylebox("panel") as StyleBoxFlat).border_color = Palette.BRASS if is_selected else Palette.RULE_STRONG
	var dim := 1.0 if is_playable else 0.45
	_fill_tag(%Ribbon, Ui.upgrade_name("card", card.upgrade).to_upper() if card.upgrade != "" else "", Color(Palette.BRASS, dim))
	_fill_tag(%EffectTag, effect_tag(card) if card.upgrade == "" else "", Color(Palette.FELT, dim))
	%Rare.visible = card.is_rare() and not is_mini
	(%Rare.get_theme_stylebox("panel") as StyleBoxFlat).bg_color = Color(Palette.BRASS, dim)


## Playable: raised walnut face. Unplayable: sunk, flatter face (plus a hollow cost
## coin and a dimmed glyph), so the state never rests on opacity alone.
func _style_frame() -> void:
	var style: StyleBoxFlat = %Frame.get_theme_stylebox("panel")
	var border := Palette.RULE_STRONG if is_playable else Palette.RULE
	if is_selected:
		border = Palette.BRASS
	elif _is_hovered or is_highlighted:
		border = Palette.BRASS_DIM if is_playable else Palette.RULE_STRONG
	style.bg_color = Palette.WALNUT_HIGH if is_playable else Palette.WALNUT_RAISED.darkened(0.1)
	style.border_color = border
	style.set_border_width_all(2 if is_selected else 1)
	style.shadow_color = Color(Palette.BRASS, 0.3) if is_selected else Color(0, 0, 0, 0.35 if _lift > 0.0 else 0.2)
	style.shadow_size = int(4 + _lift * 0.5)
	style.shadow_offset = Vector2(0, 2 + _lift * 0.3)


## Layout is in proportion to SIZE; text sizes follow this factor.
func _scale() -> float:
	return (size.x if size.x > 0.0 else custom_minimum_size.x) / SIZE.x


## A brass coin when playable (felt when made cheaper), a hollow ring when not.
func _fill_cost() -> void:
	%Coin.visible = show_cost
	var coin_scale: float = _scale() * SIZE.x * (%Coin.anchor_right - %Coin.anchor_left) / (2.0 * COIN_RADIUS)
	var coin := Palette.FELT if card.upgrade == "cheaper" else Palette.BRASS
	var face: StyleBoxFlat = %CoinFace.get_theme_stylebox("panel")
	face.bg_color = coin
	face.draw_center = is_playable
	face.border_color = Color(coin, 0.6)
	face.set_border_width_all(0 if is_playable else maxi(roundi(2.0 * coin_scale), 1))
	%Cost.text = str(card.cost())
	_set_font(%Cost, UiFonts.numbers(), maxi(int(COST_FONT * coin_scale), MIN_FONT))
	%Cost.add_theme_color_override("font_color", Palette.BRASS_INK if is_playable else Palette.IVORY_FAINT)
	%Cheaper.visible = card.upgrade == "cheaper"
	%Cheaper.queue_redraw()


## One line when the name fits; else two centred lines in a smaller size. The
## Bottom box grows upward, so a second line pushes the key cap up with it.
func _fit_name(scale_factor: float) -> void:
	var font := UiFonts.serif_bold()
	var font_size := maxi(int(NAME_FONT * scale_factor), MIN_FONT)
	var room: float = scale_factor * SIZE.x * (%Bottom.anchor_right - %Bottom.anchor_left)
	if font.get_string_size(%Name.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > room:
		font_size = maxi(int(NAME_FONT_WRAPPED * scale_factor), MIN_FONT)
	_set_font(%Name, font, font_size)


## The upgrade ribbon or effect tag (hidden when `text` is ""). It sits top right,
## beside the coin; on a card too narrow for that, under the coin.
func _fill_tag(tag: PanelContainer, text: String, color: Color) -> void:
	tag.visible = text != "" and not is_mini
	if not tag.visible:
		return
	var label: Label = tag.get_node("Text")
	label.text = text
	_set_font(label, UiFonts.numbers(), maxi(int(RIBBON_FONT * _scale()), MIN_FONT))
	(tag.get_theme_stylebox("panel") as StyleBoxFlat).bg_color = color
	var card_width := _scale() * SIZE.x
	var coin_right: float = (%Coin.anchor_right * card_width + _scale()) if show_cost else 0.0
	var fits := _tag_spot.x * card_width - tag.get_combined_minimum_size().x >= coin_right
	var spot := _tag_spot if fits else RIBBON_UNDER_COIN
	tag.anchor_left = spot.x
	tag.anchor_right = spot.x
	tag.anchor_top = spot.y
	tag.anchor_bottom = spot.y
	tag.grow_horizontal = Control.GROW_DIRECTION_BEGIN if fits else Control.GROW_DIRECTION_END
	tag.offset_left = 0.0
	tag.offset_right = 0.0
	tag.reset_size()


static func _set_font(label: Label, font: Font, font_size: int) -> void:
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", font_size)


## The upgrade ribbon's place on the card (an empty rect without an upgrade).
func ribbon_rect() -> Rect2:
	return %Ribbon.get_rect() if %Ribbon.visible else Rect2()


## The cost coin's place on the card.
func coin_rect() -> Rect2:
	return %Coin.get_rect()


## The effect card's number as shown on its tag ("" for other cards).
static func effect_tag(card_data: CardData) -> String:
	var entry: Dictionary = GameConfig.data("cards")[card_data.type]
	match card_data.effect():
		"mark":
			return "+%d" % int(entry["bonus"])
		"sap":
			return "−%d" % int(entry["amount"])
	return ""


## The piece glyph on its inset disc (drawn on the Glyph node, which fills the
## disc's square); Move and Scout are drawn, not set in type.
func _draw_glyph() -> void:
	if card == null:
		return
	var glyph: Control = %Glyph
	var centre := glyph.size / 2.0
	var radius := glyph.size.x / 2.0
	var ink := Palette.IVORY_SOFT if is_playable else Palette.IVORY_MUTED
	glyph.draw_circle(centre, radius, Palette.WALNUT_INSET)
	glyph.draw_arc(centre, radius, 0, TAU, 40, Palette.RULE if is_playable else Palette.RULE_SOFT, 1.0, true)
	if card.type == "move":
		_draw_move_arrows(glyph, centre, radius * 0.17 / 0.3, ink)
		return
	if card.is_reveal():
		_draw_eye(glyph, centre, radius, ink)
		return
	if PieceArt.is_drawn(card.type):
		PieceArt.draw(glyph, card.type, centre, radius * 0.6, ink, Palette.WALNUT_INSET)
		return
	var font := UiFonts.symbols()
	var font_size := int(radius * 1.4)
	var text := UiFonts.glyph(card.type)
	var text_size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1, font_size)
	glyph.draw_string(font, centre + Vector2(-text_size.x / 2.0, font.get_ascent(font_size) - text_size.y / 2.0), text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, ink)


func _draw_move_arrows(canvas: Control, centre: Vector2, reach: float, color: Color) -> void:
	for direction: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		var tip := centre + direction * reach
		canvas.draw_line(centre, tip, color, 2.5, true)
		var side := direction.orthogonal() * reach * 0.3
		_set_triangle(tip + direction * reach * 0.25, tip + side, tip - side)
		canvas.draw_colored_polygon(_triangle, color)
	canvas.draw_circle(centre, 3.5, color)


## The Scout's eye: an almond outline, the iris with its pupil and a glint, and
## three lashes rising off the upper lid ("look").
func _draw_eye(canvas: Control, centre: Vector2, radius: float, color: Color) -> void:
	var half_width := radius * 0.66
	var lid := radius * 0.4
	var steps := 12
	_eye.resize(steps * 2 + 1)
	for i in steps + 1:
		var t := -1.0 + 2.0 * i / steps
		var bulge := lid * (1.0 - t * t)
		_eye[i] = centre + Vector2(t * half_width, -bulge)
		if i < steps:
			_eye[steps * 2 - i] = centre + Vector2(t * half_width, bulge)
	_eye[steps * 2] = _eye[0]
	var line := maxf(radius * 0.08, 1.5)
	canvas.draw_polyline(_eye, color, line, true)
	canvas.draw_circle(centre, lid * 0.78, color)
	canvas.draw_circle(centre, lid * 0.34, Palette.WALNUT_INSET)
	canvas.draw_circle(centre + Vector2(lid * 0.3, -lid * 0.3), lid * 0.14, color)
	for t: float in [-0.55, 0.0, 0.55]:
		var root := centre + Vector2(t * half_width, -lid * (1.0 - t * t) - line)
		canvas.draw_line(root, root + Vector2.from_angle(-PI / 2.0 + t * 0.9) * radius * 0.24, color, line, true)


## "Cost lowered" as a shape, not only the felt colour: a down arrow on a dark tab
## (drawn on the Cheaper node, at the coin's lower right).
func _draw_cheaper_arrow() -> void:
	var tab: Control = %Cheaper
	var at := tab.size / 2.0
	var half := tab.size.x / 2.0 - 2.0
	var ink := Palette.IVORY if is_playable else Palette.IVORY_FAINT
	tab.draw_circle(at, half + 2.0, Palette.WALNUT_DEEP)
	_set_triangle(at + Vector2(-half * 0.8, -half * 0.35), at + Vector2(half * 0.8, -half * 0.35), at + Vector2(0, half * 0.75))
	tab.draw_colored_polygon(_triangle, ink)
	tab.draw_line(at + Vector2(0, -half * 0.9), at + Vector2(0, -half * 0.2), ink, maxf(half * 0.35, 1.5))


func _set_triangle(a: Vector2, b: Vector2, c: Vector2) -> void:
	_triangle[0] = a
	_triangle[1] = b
	_triangle[2] = c
