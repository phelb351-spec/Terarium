class_name HytaleTheme
extends RefCounted

# =========================================================================
# TERARIUM — AUTHENTIC HYTALE FANTASY UI DESIGN SYSTEM (ZERO AI SLOP!)
# Directly calibrated against official Hytale UI screenshots (v8ng2y, lirg85):
# - Deep slate-navy glass panels (#0E1726 / #142136) + antique gold trim (#D9A744)
# - Metallic slate-blue primary CTAs (#2A6196 -> #3A79B8) & warm crimson cancel (#8E302A)
# - Crisp pixel-fantasy icon slicers (ui_icons.png & item_icons.png)
# - Rarity-coded inventory slot frames (Common / Uncommon / Rare / Epic / Legendary)
# =========================================================================

const COL_BG_DEEP      := Color("#0C1422")
const COL_PANEL        := Color(0.063, 0.102, 0.165, 0.92)
const COL_PANEL_HEADER := Color(0.086, 0.145, 0.235, 0.96)
const COL_SLOT         := Color(0.105, 0.165, 0.255, 0.88)
const COL_SLOT_HOVER   := Color(0.155, 0.240, 0.365, 0.95)
const COL_BORDER       := Color("#2B3D56")
const COL_BORDER_GOLD  := Color("#D9A744")
const COL_GOLD_TEXT    := Color("#E9C162")
const COL_TEXT_MAIN    := Color("#EAF0F8")
const COL_TEXT_MUTED   := Color("#95A9C4")
const COL_BTN_PRIMARY  := Color("#2B6198")
const COL_BTN_PRIM_HI  := Color("#3B7AB8")
const COL_BTN_DANGER   := Color("#8D312B")
const COL_BTN_DANG_HI  := Color("#B03E36")
const COL_BTN_GREEN    := Color("#2E7D4B")
const COL_BTN_GREEN_HI := Color("#3CA060")

const RARITY_COLORS: Array[Color] = [
	Color("#4A5D78"), # 0 Common (Slate)
	Color("#47A856"), # 1 Uncommon (Emerald)
	Color("#3C9AE0"), # 2 Rare (Sapphire)
	Color("#A64BE0"), # 3 Epic (Amethyst)
	Color("#E6B33E"), # 4 Legendary (Gold)
]

static var _ui_icons_tex: Texture2D
static var _item_icons_tex: Texture2D
static var _crest_tex: Texture2D

static func get_crest_texture() -> Texture2D:
	if _crest_tex == null:
		_crest_tex = load("res://assets/textures/terarium_crest.png")
	return _crest_tex

static func get_ui_icon(idx: int) -> AtlasTexture:
	if _ui_icons_tex == null:
		_ui_icons_tex = load("res://assets/textures/ui_icons.png")
	var at := AtlasTexture.new()
	at.atlas = _ui_icons_tex
	at.region = Rect2(float(idx % 8) * 32.0, float(idx / 8) * 32.0, 32.0, 32.0)
	return at

static func get_item_icon(idx: int) -> AtlasTexture:
	if _item_icons_tex == null:
		_item_icons_tex = load("res://assets/textures/item_icons.png")
	var at := AtlasTexture.new()
	at.atlas = _item_icons_tex
	at.region = Rect2(float(idx % 8) * 32.0, float(idx / 8) * 32.0, 32.0, 32.0)
	return at

static func make_panel_box(bg := COL_PANEL, border := COL_BORDER, border_w := 2, radius := 4, pad_x := 10, pad_y := 8) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(border_w)
	s.set_corner_radius_all(radius)
	s.content_margin_left = pad_x
	s.content_margin_right = pad_x
	s.content_margin_top = pad_y
	s.content_margin_bottom = pad_y
	s.shadow_color = Color(0.0, 0.0, 0.0, 0.42)
	s.shadow_size = 6
	s.shadow_offset = Vector2(0, 2)
	return s

static func make_gold_panel(pad_x := 12, pad_y := 10) -> StyleBoxFlat:
	return make_panel_box(COL_PANEL, Color("#4D5F7A"), 2, 4, pad_x, pad_y)

static func make_header_bar() -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = COL_PANEL_HEADER
	s.border_color = Color("#4A5D7A")
	s.border_width_bottom = 2
	s.content_margin_left = 14
	s.content_margin_right = 14
	s.content_margin_top = 6
	s.content_margin_bottom = 6
	return s

static func style_button(btn: Button, variant := "secondary", font_sz := 14) -> void:
	var bg := COL_SLOT
	var bg_hi := COL_SLOT_HOVER
	var bd := COL_BORDER
	var bd_hi := COL_BORDER_GOLD
	var txt := COL_TEXT_MAIN

	match variant:
		"primary":
			bg = COL_BTN_PRIMARY; bg_hi = COL_BTN_PRIM_HI
			bd = Color("#659ED4"); bd_hi = COL_GOLD_TEXT
		"danger":
			bg = COL_BTN_DANGER; bg_hi = COL_BTN_DANG_HI
			bd = Color("#C45850"); bd_hi = Color("#F08A80")
		"play":
			bg = COL_BTN_GREEN; bg_hi = COL_BTN_GREEN_HI
			bd = COL_BORDER_GOLD; bd_hi = Color("#F5D882")
		"gold":
			bg = Color("#2C2618"); bg_hi = Color("#3F351F")
			bd = COL_BORDER_GOLD; bd_hi = Color("#F7DA88")
			txt = COL_GOLD_TEXT
		"tab":
			bg = Color(0, 0, 0, 0); bg_hi = Color(1, 1, 1, 0.06)
			bd = Color(0, 0, 0, 0); bd_hi = Color(0, 0, 0, 0)
			txt = COL_TEXT_MUTED
		"tab_active":
			bg = Color(0.85, 0.65, 0.26, 0.10); bg_hi = Color(0.85, 0.65, 0.26, 0.16)
			bd = Color(0, 0, 0, 0); bd_hi = Color(0, 0, 0, 0)
			txt = COL_GOLD_TEXT

	var st_n := make_panel_box(bg, bd, 2, 3, 12, 6)
	st_n.shadow_size = 0
	var st_h := make_panel_box(bg_hi, bd_hi, 2, 3, 12, 6)
	st_h.shadow_size = 0
	var st_p := make_panel_box(bg.darkened(0.18), bd_hi, 2, 3, 12, 6)
	st_p.shadow_size = 0

	if variant == "tab_active":
		st_n.border_width_left = 0; st_n.border_width_right = 0; st_n.border_width_top = 0
		st_n.border_width_bottom = 3; st_n.border_color = COL_BORDER_GOLD
		st_h.border_width_left = 0; st_h.border_width_right = 0; st_h.border_width_top = 0
		st_h.border_width_bottom = 3; st_h.border_color = COL_GOLD_TEXT

	btn.add_theme_stylebox_override("normal", st_n)
	btn.add_theme_stylebox_override("hover", st_h)
	btn.add_theme_stylebox_override("pressed", st_p)
	btn.add_theme_stylebox_override("focus", st_h)
	btn.add_theme_color_override("font_color", txt)
	btn.add_theme_color_override("font_hover_color", COL_GOLD_TEXT if variant == "tab" else Color.WHITE)
	btn.add_theme_color_override("font_pressed_color", Color.WHITE)
	btn.add_theme_font_size_override("font_size", font_sz)
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

static func style_input(le: LineEdit, font_sz := 14) -> void:
	var sn := make_panel_box(Color("#0A111D"), Color("#2E4360"), 1, 3, 10, 6)
	sn.shadow_size = 0
	var sf := make_panel_box(Color("#0D1727"), COL_BORDER_GOLD, 2, 3, 10, 6)
	sf.shadow_size = 0
	le.add_theme_stylebox_override("normal", sn)
	le.add_theme_stylebox_override("focus", sf)
	le.add_theme_color_override("font_color", COL_TEXT_MAIN)
	le.add_theme_color_override("font_placeholder_color", COL_TEXT_MUTED)
	le.add_theme_font_size_override("font_size", font_sz)

static func make_section_title(text: String, font_sz := 14, color := COL_GOLD_TEXT) -> Label:
	var l := Label.new()
	l.text = text.to_upper()
	l.add_theme_font_size_override("font_size", font_sz)
	l.add_theme_color_override("font_color", color)
	return l

static func make_slot_style(rarity := 0, selected := false) -> StyleBoxFlat:
	var bd := COL_BORDER_GOLD if selected else RARITY_COLORS[clampi(rarity, 0, RARITY_COLORS.size() - 1)]
	var bg := Color(0.18, 0.26, 0.38, 0.94) if selected else COL_SLOT
	var s := make_panel_box(bg, bd, 2 if selected else 1, 3, 2, 2)
	s.shadow_size = 0
	return s
