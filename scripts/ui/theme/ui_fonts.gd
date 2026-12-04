class_name UiFonts
extends RefCounted
## System fonts only (no downloads). Serif for headings, a symbol font for chess glyphs.

const GLYPHS := {"king": "♚", "queen": "♛", "rook": "♜", "bishop": "♝", "knight": "♞", "pawn": "♟"}
## Medieval pieces (D103) and the effect cards: symbol-font glyphs in the same
## solid style. The Rock and the Cat have none: PieceArt draws them.
const EXTRA_GLYPHS := {"jester": "⚜", "seer": "◉", "bounty_hunter": "⚔", "sapper": "⚒", "mark": "⌖", "sap": "↯"}

static var _serif: SystemFont
static var _serif_bold: SystemFont
static var _symbols: SystemFont
static var _numbers: SystemFont
static var _has_glyphs: int = -1
## EXTRA_GLYPHS the symbol font really has, by type (filled on first use).
static var _has_extra: Dictionary = {}


static func serif() -> SystemFont:
	if _serif == null:
		_serif = _system_font(["Georgia", "Times New Roman", "DejaVu Serif", "serif"], 400)
	return _serif


static func serif_bold() -> SystemFont:
	if _serif_bold == null:
		_serif_bold = _system_font(["Georgia", "Times New Roman", "DejaVu Serif", "serif"], 700)
	return _serif_bold


## Lining figures for every number (Georgia's old-style 0 reads like an "o").
static func numbers() -> SystemFont:
	if _numbers == null:
		_numbers = _system_font(["Avenir Next", "Helvetica Neue", "Arial", "DejaVu Sans", "sans-serif"], 700)
	return _numbers


static func symbols() -> SystemFont:
	if _symbols == null:
		_symbols = _system_font(["Apple Symbols", "DejaVu Sans", "Segoe UI Symbol", "Noto Sans Symbols 2", "FreeSerif"], 400)
	return _symbols


## The chess glyph for a piece type (or an effect card), or its `pieces.json`
## letter if no installed font has the glyph (never a tofu box).
static func glyph(piece_type: String) -> String:
	if EXTRA_GLYPHS.has(piece_type):
		if not _has_extra.has(piece_type):
			_has_extra[piece_type] = symbols().has_char(String(EXTRA_GLYPHS[piece_type]).unicode_at(0))
		if _has_extra[piece_type]:
			return EXTRA_GLYPHS[piece_type]
		return _letter(piece_type)
	if _has_glyphs == -1:
		_has_glyphs = 1 if symbols().has_char(GLYPHS["knight"].unicode_at(0)) else 0
	if _has_glyphs == 1 and GLYPHS.has(piece_type):
		return GLYPHS[piece_type]
	return _letter(piece_type)


## The piece's `pieces.json` symbol, else the first letter of a card's name.
static func _letter(piece_type: String) -> String:
	var piece: Dictionary = GameConfig.data("pieces").get(piece_type, {})
	if piece.has("symbol"):
		return String(piece["symbol"])
	return String(GameConfig.data("cards").get(piece_type, {}).get("name", "?")).left(1)


static func _system_font(names: Array, weight: int) -> SystemFont:
	var font := SystemFont.new()
	font.font_names = PackedStringArray(names)
	font.font_weight = weight
	font.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	return font
