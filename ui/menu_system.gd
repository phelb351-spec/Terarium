class_name MenuSystem
extends CanvasLayer

# =========================================================================
# TERARIUM — COMPLETE HYTALE-STYLE MENU SHELL & CHARACTER CREATOR!
# Screens (top nav bar matching official Hytale UI ref v8ng2y.jpg):
#   1. AVENTURA      — Main landing over live 3D Terarium world
#   2. MUNDOS        — Saved Worlds + Create New World (Seed / Mode / Zone)
#   3. MEU AVATAR    — Full Character Creator (icon rail, styles, 16-color
#                      swatches, 5 presets, Randomize/Reset, 360 turntable!)
#   4. CONTA         — Create/Edit Adventurer Account + Avatar JSON Share
#   5. CONFIGURACOES — Real live Graphics, Controls, Audio & HUD Settings
# =========================================================================

signal play_world_requested(world_cfg: Dictionary)
signal resume_game_requested()
signal avatar_preview_changed(cfg: Dictionary)
signal avatar_saved(cfg: Dictionary)
signal avatar_stage_toggled(active: bool, zoom_face: bool)
signal avatar_turntable_dragged(delta_x: float)
signal avatar_emote_requested()
signal settings_applied(settings: Dictionary)

var data: GameData
var is_in_game := false
var current_tab := "aventura"

var _root: Control
var _backdrop: ColorRect
var _top_bar: PanelContainer
var _tab_buttons: Dictionary = {}
var _account_lbl: Label
var _content_host: Control
var _pages: Dictionary = {}
var _toast_lbl: Label
var _toast_t := 0.0

# Avatar Creator state
var _draft_avatar: Dictionary = {}
var _av_cat := 0
var _av_zoom_face := false
var _av_rail_btns: Array[Button] = []
var _av_cat_title: Label
var _av_grid: GridContainer
var _av_color_grid: GridContainer
var _av_height_row: HBoxContainer
var _av_height_slider: HSlider
var _av_dragging := false

# Worlds UI refs (2026 Hytale Select World Cards + 3-Card Create World + Options Modal!)
var _worlds_select_view: Control
var _worlds_create_view: Control
var _world_opts_modal: Control
var _worlds_card_row: HBoxContainer
var _new_w_name: LineEdit
var _new_w_seed: LineEdit
var _new_w_mode := "Exploracao"
var _new_w_zone := "Zona 1 - Prado Esmeralda"
var _mode_cards: Dictionary = {}
var _zone_btns: Dictionary = {}
var _home_acc_btn: Button
var _home_dragging := false

# Adventure Landing card refs
var _adv_world_lbl: Label
var _adv_play_btn: Button
var _adv_resume_btn: Button

# Account UI refs
var _acc_name_in: LineEdit
var _acc_title_in: LineEdit
var _acc_email_in: LineEdit
var _acc_json_in: LineEdit

func initialize(game_data: GameData) -> void:
	layer = 30
	data = game_data
	_draft_avatar = data.avatar.duplicate(true)

	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)

	# Translucent dark-navy wash for sub-screens (hidden on open Home Screen!)
	_backdrop = ColorRect.new()
	_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_backdrop.color = Color(0.035, 0.062, 0.11, 0.56)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_backdrop)

	_build_top_nav_bar()

	_content_host = Control.new()
	_content_host.set_anchors_preset(Control.PRESET_FULL_RECT)
	_content_host.offset_top = 56
	_content_host.mouse_filter = Control.MOUSE_FILTER_PASS
	_root.add_child(_content_host)

	_pages["aventura"] = _build_page_aventura()
	_pages["mundos"] = _build_page_mundos()
	_pages["avatar"] = _build_page_avatar()
	_pages["conta"] = _build_page_conta()
	_pages["config"] = _build_page_config()

	for k in _pages.keys():
		var p: Control = _pages[k]
		p.set_anchors_preset(Control.PRESET_FULL_RECT)
		p.visible = false
		_content_host.add_child(p)

	# Toast notification banner
	_toast_lbl = Label.new()
	_toast_lbl.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_toast_lbl.offset_left = -200; _toast_lbl.offset_right = 200
	_toast_lbl.offset_top = -54; _toast_lbl.offset_bottom = -18
	_toast_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_toast_lbl.add_theme_font_size_override("font_size", 14)
	_toast_lbl.add_theme_color_override("font_color", HytaleTheme.COL_GOLD_TEXT)
	_toast_lbl.add_theme_stylebox_override("normal", HytaleTheme.make_panel_box(Color(0.06, 0.11, 0.18, 0.96), HytaleTheme.COL_BORDER_GOLD, 2, 4, 14, 6))
	_toast_lbl.visible = false
	_root.add_child(_toast_lbl)

	switch_tab("aventura")

func _process(delta: float) -> void:
	if _toast_t > 0.0:
		_toast_t -= delta
		if _toast_t <= 0.0:
			_toast_lbl.visible = false

func show_toast(msg: String) -> void:
	_toast_lbl.text = msg
	_toast_lbl.visible = true
	_toast_t = 2.6

func open_menu(tab := "aventura", in_game := false) -> void:
	is_in_game = in_game
	visible = true
	_draft_avatar = data.avatar.duplicate(true)
	_refresh_aventura_card()
	_refresh_worlds_list()
	_refresh_account_bar()
	switch_tab(tab)

func close_menu() -> void:
	visible = false
	avatar_stage_toggled.emit(false, false)

func switch_tab(tab_id: String) -> void:
	current_tab = tab_id
	for k in _pages.keys():
		(_pages[k] as Control).visible = (k == tab_id)
	for k in _tab_buttons.keys():
		HytaleTheme.style_button(_tab_buttons[k] as Button, "tab_active" if k == tab_id else "tab", 14)

	var on_home := (tab_id == "aventura")
	var on_avatar := (tab_id == "avatar")
	# Exact 2026 Hytale behavior: NO top navigation bar or dark wash on the open Home Screen!
	_top_bar.visible = not on_home
	_content_host.offset_top = 0 if on_home else 54
	_backdrop.visible = not on_home
	_backdrop.color = Color(0.025, 0.045, 0.085, 0.22 if on_avatar else 0.56)

	if tab_id == "mundos":
		show_worlds_select()
	if on_avatar:
		_draft_avatar = data.avatar.duplicate(true)
		_select_avatar_category(_av_cat)
		avatar_preview_changed.emit(_draft_avatar)
	avatar_stage_toggled.emit(on_avatar, _av_zoom_face)

func show_worlds_select() -> void:
	if _worlds_select_view != null: _worlds_select_view.visible = true
	if _worlds_create_view != null: _worlds_create_view.visible = false
	if _world_opts_modal != null: _world_opts_modal.visible = false
	_refresh_worlds_list()

func show_worlds_create() -> void:
	if _worlds_select_view != null: _worlds_select_view.visible = false
	if _worlds_create_view != null: _worlds_create_view.visible = true
	if _world_opts_modal != null: _world_opts_modal.visible = false
	_refresh_world_form_toggles()

# =========================================================================
# TOP PERSISTENT HYTALE NAVIGATION BAR
# =========================================================================
func _build_top_nav_bar() -> void:
	_top_bar = PanelContainer.new()
	_top_bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_top_bar.offset_bottom = 54
	_top_bar.add_theme_stylebox_override("panel", HytaleTheme.make_header_bar())
	_root.add_child(_top_bar)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 10)
	_top_bar.add_child(hbox)

	# Metallic TERARIUM Shield Crest
	var crest := TextureRect.new()
	crest.texture = HytaleTheme.get_crest_texture()
	crest.custom_minimum_size = Vector2(38, 38)
	crest.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	crest.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	hbox.add_child(crest)

	for item in [
		["aventura", "AVENTURA"],
		["mundos",   "MUNDOS"],
		["avatar",   "MEU AVATAR"],
		["conta",    "CONTA"],
		["config",   "CONFIGURACOES"],
	]:
		var btn := Button.new()
		btn.text = String(item[1])
		btn.custom_minimum_size = Vector2(0, 38)
		HytaleTheme.style_button(btn, "tab", 14)
		var tid := String(item[0])
		btn.pressed.connect(func(): switch_tab(tid))
		hbox.add_child(btn)
		_tab_buttons[tid] = btn

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hbox.add_child(spacer)

	# Right Account Badge (matching Kaelos + portrait in Hytale ref!)
	var acc_btn := Button.new()
	acc_btn.custom_minimum_size = Vector2(158, 36)
	HytaleTheme.style_button(acc_btn, "secondary", 13)
	acc_btn.icon = HytaleTheme.get_ui_icon(22)
	acc_btn.pressed.connect(func(): switch_tab("conta"))
	hbox.add_child(acc_btn)
	_account_lbl = Label.new()
	_account_lbl.visible = false # Stored ref; button text carries username
	acc_btn.name = "TopAccountBtn"
	acc_btn.text = "  " + String(data.account.get("username", "Kaelos"))

func _refresh_account_bar() -> void:
	var uname := "  " + String(data.account.get("username", "Kaelos"))
	var btn := _top_bar.find_child("TopAccountBtn", true, false) as Button
	if btn != null:
		btn.text = uname
	if _home_acc_btn != null:
		_home_acc_btn.text = uname

# =========================================================================
# PAGE 1: HOME SCREEN (EXACT 2026 HYTALE EARLY ACCESS LAYOUT!)
# - Zero top nav bar, full sunlit 3D valley, rotatable 3D Avatar center-right
# - Top-left faint build tag + carved TERARIUM emblem + clean floating nav
# - Top-right circular portrait + dark-navy username pill
# =========================================================================
func _build_page_aventura() -> Control:
	var page := Control.new()
	page.mouse_filter = Control.MOUSE_FILTER_PASS

	# Right-side drag zone so player can rotate their 3D Avatar directly on the Home Screen!
	var drag_zone := Control.new()
	drag_zone.set_anchors_preset(Control.PRESET_FULL_RECT)
	drag_zone.offset_left = 400
	drag_zone.mouse_filter = Control.MOUSE_FILTER_STOP
	drag_zone.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			_home_dragging = (ev as InputEventMouseButton).pressed
		elif ev is InputEventMouseMotion and _home_dragging:
			avatar_turntable_dragged.emit((ev as InputEventMouseMotion).relative.x)
		elif ev is InputEventScreenDrag:
			avatar_turntable_dragged.emit((ev as InputEventScreenDrag).relative.x)
	)
	page.add_child(drag_zone)

	# Soft atmospheric left scrim so floating white nav text reads effortlessly
	var scrim := TextureRect.new()
	scrim.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	scrim.offset_right = 440
	var grad := Gradient.new()
	grad.colors = PackedColorArray([Color(0.03, 0.055, 0.10, 0.74), Color(0.03, 0.055, 0.10, 0.30), Color(0.03, 0.055, 0.10, 0.0)])
	grad.offsets = PackedFloat32Array([0.0, 0.56, 1.0])
	var gtex := GradientTexture2D.new()
	gtex.gradient = grad
	gtex.fill_from = Vector2(0.0, 0.5)
	gtex.fill_to = Vector2(1.0, 0.5)
	scrim.texture = gtex
	scrim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(scrim)

	# Extreme top-left faint build/version string (exact 2026 Hytale Home Screen!)
	var ver_top := Label.new()
	ver_top.position = Vector2(20, 12)
	ver_top.text = "2026.12.29  ·  TERARIUM WORLDGEN V2"
	ver_top.add_theme_font_size_override("font_size", 10)
	ver_top.add_theme_color_override("font_color", Color(0.84, 0.90, 0.96, 0.55))
	page.add_child(ver_top)

	# Top-Right Floating Profile Pill (exact 2026 Hytale Home Screen!)
	_home_acc_btn = Button.new()
	_home_acc_btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_home_acc_btn.offset_left = -176; _home_acc_btn.offset_right = -18
	_home_acc_btn.offset_top = 14; _home_acc_btn.offset_bottom = 52
	_home_acc_btn.icon = HytaleTheme.get_ui_icon(22)
	_home_acc_btn.text = "  " + String(data.account.get("username", "Kaelos"))
	var pill_sb := HytaleTheme.make_panel_box(Color(0.06, 0.10, 0.17, 0.84), Color("#4A6384"), 1, 19, 12, 4)
	var pill_hi := HytaleTheme.make_panel_box(Color(0.10, 0.16, 0.26, 0.92), HytaleTheme.COL_BORDER_GOLD, 1, 19, 12, 4)
	_home_acc_btn.add_theme_stylebox_override("normal", pill_sb)
	_home_acc_btn.add_theme_stylebox_override("hover", pill_hi)
	_home_acc_btn.add_theme_stylebox_override("pressed", pill_hi)
	_home_acc_btn.add_theme_font_size_override("font_size", 13)
	_home_acc_btn.add_theme_color_override("font_color", Color("#F0F4FA"))
	_home_acc_btn.pressed.connect(func(): switch_tab("conta"))
	page.add_child(_home_acc_btn)

	# Left Floating Title + Navigation Stack (ZERO boxed cards!)
	var col := VBoxContainer.new()
	col.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	col.offset_left = 44; col.offset_right = 390
	col.offset_top = 56; col.offset_bottom = -28
	col.add_theme_constant_override("separation", 6)
	page.add_child(col)

	var logo := TextureRect.new()
	logo.texture = load("res://assets/textures/terarium_logo.png")
	logo.custom_minimum_size = Vector2(336, 86)
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	col.add_child(logo)

	var sp0 := Control.new()
	sp0.custom_minimum_size = Vector2(0, 22)
	col.add_child(sp0)

	_adv_resume_btn = _make_title_nav_btn("CONTINUAR", true)
	_adv_resume_btn.pressed.connect(func(): resume_game_requested.emit())
	col.add_child(_adv_resume_btn)

	_adv_play_btn = _make_title_nav_btn("JOGAR", true)
	_adv_play_btn.pressed.connect(func(): play_world_requested.emit(data.get_active_world()))
	col.add_child(_adv_play_btn)

	_adv_world_lbl = Label.new()
	_adv_world_lbl.add_theme_font_size_override("font_size", 11)
	_adv_world_lbl.add_theme_color_override("font_color", Color("#B4C6DC"))
	_adv_world_lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	_adv_world_lbl.add_theme_constant_override("shadow_offset_x", 1)
	_adv_world_lbl.add_theme_constant_override("shadow_offset_y", 1)
	col.add_child(_adv_world_lbl)

	var sp1 := Control.new()
	sp1.custom_minimum_size = Vector2(0, 10)
	col.add_child(sp1)

	for nav_item in [
		["MUNDOS",     "mundos"],
		["MEU AVATAR", "avatar"],
		["CONTA",      "conta"],
	]:
		var b := _make_title_nav_btn(String(nav_item[0]), false)
		var tid := String(nav_item[1])
		b.pressed.connect(func(): switch_tab(tid))
		col.add_child(b)

	# Flexible spacer pushing secondary CONFIGURACOES to bottom-left (exact 2026 Hytale!)
	var sp_bot := Control.new()
	sp_bot.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(sp_bot)

	var cfg_b := _make_title_nav_btn("CONFIGURACOES", false, true)
	cfg_b.pressed.connect(func(): switch_tab("config"))
	col.add_child(cfg_b)

	_refresh_aventura_card()
	return page

func _make_title_nav_btn(label: String, is_primary: bool, is_muted := false) -> Button:
	var b := Button.new()
	b.text = ("◆  " if is_primary else "") + label
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(260, 40 if is_primary else (30 if is_muted else 36))

	var sb_norm := StyleBoxFlat.new()
	sb_norm.bg_color = Color(0.08, 0.13, 0.21, 0.0)
	sb_norm.border_width_left = 3 if is_primary else 0
	sb_norm.border_color = HytaleTheme.COL_BORDER_GOLD
	sb_norm.content_margin_left = 10 if is_primary else 4
	sb_norm.content_margin_right = 14
	sb_norm.content_margin_top = 4; sb_norm.content_margin_bottom = 4

	var sb_hov := StyleBoxFlat.new()
	sb_hov.bg_color = Color(0.10, 0.17, 0.28, 0.58)
	sb_hov.border_width_left = 3
	sb_hov.border_color = HytaleTheme.COL_BORDER_GOLD
	sb_hov.corner_radius_top_right = 4; sb_hov.corner_radius_bottom_right = 4
	sb_hov.content_margin_left = 14; sb_hov.content_margin_right = 14
	sb_hov.content_margin_top = 4; sb_hov.content_margin_bottom = 4

	b.add_theme_stylebox_override("normal", sb_norm)
	b.add_theme_stylebox_override("hover", sb_hov)
	b.add_theme_stylebox_override("pressed", sb_hov)
	b.add_theme_stylebox_override("focus", sb_hov)
	b.add_theme_font_size_override("font_size", 21 if is_primary else (13 if is_muted else 17))
	b.add_theme_color_override("font_color", HytaleTheme.COL_GOLD_TEXT if is_primary else (Color("#B4C4D8") if is_muted else Color("#F2F6FC")))
	b.add_theme_color_override("font_hover_color", HytaleTheme.COL_GOLD_TEXT)
	b.add_theme_color_override("font_pressed_color", Color.WHITE)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	return b

func _refresh_aventura_card() -> void:
	if _adv_world_lbl == null:
		return
	var w := data.get_active_world()
	_adv_world_lbl.text = "    %s  ·  %s" % [String(w.get("name", "Vale Esmeralda")), String(w.get("mode", "Aventura"))]
	_adv_resume_btn.visible = is_in_game
	_adv_play_btn.visible = not is_in_game

# =========================================================================
# PAGE 2: MUNDOS — EXACT 2026 HYTALE WORLD SELECT CARDS + 3-CARD CREATE WORLD!
# =========================================================================
func _build_page_mundos() -> Control:
	var page := Control.new()
	page.mouse_filter = Control.MOUSE_FILTER_PASS

	# --- SUB-VIEW A: SELECIONAR MUNDO (HORIZONTAL ROW OF ILLUSTRATED WORLD CARDS!) ---
	_worlds_select_view = Control.new()
	_worlds_select_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	page.add_child(_worlds_select_view)

	var sv := VBoxContainer.new()
	sv.set_anchors_preset(Control.PRESET_FULL_RECT)
	sv.offset_left = 48; sv.offset_right = -48
	sv.offset_top = 24; sv.offset_bottom = -24
	sv.add_theme_constant_override("separation", 14)
	_worlds_select_view.add_child(sv)

	var shdr := VBoxContainer.new()
	shdr.add_theme_constant_override("separation", 2)
	sv.add_child(shdr)
	shdr.add_child(HytaleTheme.make_section_title("SELECIONAR MUNDO", 20, HytaleTheme.COL_GOLD_TEXT))
	var ssub := Label.new()
	ssub.text = "ESCOLHA UM MUNDO SALVO OU CRIE UM NOVO MUNDO EM ORBIS"
	ssub.add_theme_font_size_override("font_size", 11)
	ssub.add_theme_color_override("font_color", HytaleTheme.COL_TEXT_MUTED)
	shdr.add_child(ssub)
	sv.add_child(HSeparator.new())

	var card_scroll := ScrollContainer.new()
	card_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sv.add_child(card_scroll)

	_worlds_card_row = HBoxContainer.new()
	_worlds_card_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_worlds_card_row.add_theme_constant_override("separation", 18)
	card_scroll.add_child(_worlds_card_row)

	sv.add_child(HSeparator.new())

	var sbot := HBoxContainer.new()
	sbot.add_theme_constant_override("separation", 12)
	sv.add_child(sbot)
	var back_home := Button.new()
	back_home.text = "← VOLTAR"
	back_home.custom_minimum_size = Vector2(110, 38)
	HytaleTheme.style_button(back_home, "secondary", 13)
	back_home.pressed.connect(func(): switch_tab("aventura"))
	sbot.add_child(back_home)

	var sbot_sp := Control.new()
	sbot_sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sbot.add_child(sbot_sp)

	var open_create_btn := Button.new()
	open_create_btn.text = "+  CRIAR MUNDO"
	open_create_btn.custom_minimum_size = Vector2(180, 40)
	HytaleTheme.style_button(open_create_btn, "primary", 14)
	open_create_btn.pressed.connect(show_worlds_create)
	sbot.add_child(open_create_btn)

	# --- SUB-VIEW B: CRIAR MUNDO (EXACT 2026 HYTALE 3-CARD MODE SELECTOR!) ---
	_worlds_create_view = Control.new()
	_worlds_create_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	_worlds_create_view.visible = false
	page.add_child(_worlds_create_view)

	var cv := VBoxContainer.new()
	cv.set_anchors_preset(Control.PRESET_FULL_RECT)
	cv.offset_left = 48; cv.offset_right = -48
	cv.offset_top = 18; cv.offset_bottom = -20
	cv.add_theme_constant_override("separation", 14)
	_worlds_create_view.add_child(cv)

	var cttl := HytaleTheme.make_section_title("CRIAR MUNDO", 22, HytaleTheme.COL_GOLD_TEXT)
	cttl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cv.add_child(cttl)

	# 3 Tall Side-by-Side Illustrated Mode Selector Cards!
	var mode_row := HBoxContainer.new()
	mode_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mode_row.alignment = BoxContainer.ALIGNMENT_CENTER
	mode_row.add_theme_constant_override("separation", 18)
	cv.add_child(mode_row)

	_mode_cards.clear()
	for mdef in [
		[
			"Exploracao", "EXPLORACAO", "res://assets/textures/mode_exploration.png",
			"Explore Orbis com o WorldGen V2. Escale penhascos, descubra cavernas, biomas e ruinas antigas.",
			"Recomendado"
		],
		[
			"Criativo", "CRIATIVO", "res://assets/textures/mode_creative.png",
			"Liberte sua criatividade com voo livre [F] e acesso rapido para testar todas as 4 zonas.",
			"Voo Livre [F]"
		],
		[
			"Hardcore", "HARDCORE", "res://assets/textures/mode_hardcore.png",
			"Desafio extremo de sobrevivencia em terras selvagens. Uma unica vida para exploradores veteranos.",
			"Uma Vida"
		],
	]:
		var m_id := String(mdef[0])
		var card := _build_mode_selector_card(m_id, String(mdef[1]), String(mdef[2]), String(mdef[3]), String(mdef[4]))
		mode_row.add_child(card)
		_mode_cards[m_id] = card

	cv.add_child(HSeparator.new())

	# Exact 2026 Hytale Bottom Creation Row: [Voltar]   [NOME DO MUNDO ____] | [⚙ OPCOES] [CRIAR MUNDO]
	var cbot := HBoxContainer.new()
	cbot.add_theme_constant_override("separation", 12)
	cv.add_child(cbot)

	var c_back := Button.new()
	c_back.text = "← VOLTAR"
	c_back.custom_minimum_size = Vector2(106, 40)
	HytaleTheme.style_button(c_back, "secondary", 13)
	c_back.pressed.connect(show_worlds_select)
	cbot.add_child(c_back)

	var nl_lbl := HytaleTheme.make_section_title("NOME DO MUNDO", 11, HytaleTheme.COL_TEXT_MUTED)
	nl_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cbot.add_child(nl_lbl)

	_new_w_name = LineEdit.new()
	_new_w_name.placeholder_text = "Novo Mundo"
	_new_w_name.text = "Terras de Orbis"
	_new_w_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_new_w_name.custom_minimum_size = Vector2(220, 40)
	HytaleTheme.style_input(_new_w_name, 14)
	cbot.add_child(_new_w_name)

	var opts_btn := Button.new()
	opts_btn.icon = HytaleTheme.get_ui_icon(16)
	opts_btn.text = " OPCOES"
	opts_btn.custom_minimum_size = Vector2(116, 40)
	opts_btn.tooltip_text = "Configurar Seed e Zona Inicial"
	HytaleTheme.style_button(opts_btn, "secondary", 12)
	opts_btn.pressed.connect(func(): _world_opts_modal.visible = true)
	cbot.add_child(opts_btn)

	var create_btn := Button.new()
	create_btn.text = "CRIAR MUNDO"
	create_btn.custom_minimum_size = Vector2(168, 40)
	HytaleTheme.style_button(create_btn, "primary", 14)
	create_btn.pressed.connect(func():
		var s_val: int = int(_new_w_seed.text) if _new_w_seed.text.is_valid_int() else absi(_new_w_seed.text.hash())
		var w := data.create_world(_new_w_name.text, s_val, _new_w_mode, _new_w_zone)
		_refresh_worlds_list()
		show_toast("Mundo '%s' criado!" % String(w["name"]))
		play_world_requested.emit(w)
	)
	cbot.add_child(create_btn)

	# --- MODAL: OPCOES DO MUNDO (SEED & ZONA INICIAL — HIDDEN UNTIL GEAR CLICK!) ---
	_world_opts_modal = _build_world_options_modal()
	_world_opts_modal.visible = false
	page.add_child(_world_opts_modal)

	_refresh_world_form_toggles()
	_refresh_worlds_list()
	return page

func _build_mode_selector_card(m_id: String, title: String, art_path: String, desc: String, badge_txt: String) -> PanelContainer:
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(280, 0)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	card.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			_new_w_mode = m_id
			_refresh_world_form_toggles()
	)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	card.add_child(v)

	# 16:10 Painted Key-Art Header
	var art := TextureRect.new()
	art.texture = load(art_path)
	art.custom_minimum_size = Vector2(0, 152)
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(art)

	var body_m := MarginContainer.new()
	body_m.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_m.add_theme_constant_override("margin_left", 16); body_m.add_theme_constant_override("margin_right", 16)
	body_m.add_theme_constant_override("margin_top", 14); body_m.add_theme_constant_override("margin_bottom", 14)
	body_m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(body_m)

	var bv := VBoxContainer.new()
	bv.add_theme_constant_override("separation", 8)
	bv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body_m.add_child(bv)

	var tl := Label.new()
	tl.name = "ModeTitle"
	tl.text = title
	tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tl.add_theme_font_size_override("font_size", 17)
	tl.add_theme_color_override("font_color", Color.WHITE)
	bv.add_child(tl)

	var dl := Label.new()
	dl.text = desc
	dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	dl.add_theme_font_size_override("font_size", 12)
	dl.add_theme_color_override("font_color", Color("#AEBECF"))
	bv.add_child(dl)

	var ft := Label.new()
	ft.text = "[ %s ]" % badge_txt
	ft.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ft.add_theme_font_size_override("font_size", 11)
	ft.add_theme_color_override("font_color", HytaleTheme.COL_GOLD_TEXT if m_id == "Exploracao" else HytaleTheme.COL_TEXT_MUTED)
	bv.add_child(ft)

	return card

func _build_world_options_modal() -> Control:
	var wrap := ColorRect.new()
	wrap.set_anchors_preset(Control.PRESET_FULL_RECT)
	wrap.color = Color(0.02, 0.035, 0.07, 0.74)

	var p := PanelContainer.new()
	p.set_anchors_preset(Control.PRESET_CENTER)
	p.offset_left = -250; p.offset_right = 250
	p.offset_top = -168; p.offset_bottom = 168
	p.add_theme_stylebox_override("panel", HytaleTheme.make_gold_panel(20, 16))
	wrap.add_child(p)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	p.add_child(v)

	v.add_child(HytaleTheme.make_section_title("OPCOES DO MUNDO", 16, HytaleTheme.COL_GOLD_TEXT))
	v.add_child(HSeparator.new())

	v.add_child(HytaleTheme.make_section_title("SEED DO MUNDO", 11, HytaleTheme.COL_TEXT_MUTED))
	var sr := HBoxContainer.new()
	sr.add_theme_constant_override("separation", 8)
	v.add_child(sr)
	_new_w_seed = LineEdit.new()
	_new_w_seed.text = str(1337 + (Time.get_ticks_msec() % 90000))
	_new_w_seed.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	HytaleTheme.style_input(_new_w_seed, 14)
	sr.add_child(_new_w_seed)
	var rb := Button.new()
	rb.icon = HytaleTheme.get_ui_icon(9)
	rb.custom_minimum_size = Vector2(40, 36)
	rb.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	HytaleTheme.style_button(rb, "secondary", 12)
	rb.pressed.connect(func(): _new_w_seed.text = str(1000 + (Time.get_ticks_msec() % 980000)))
	sr.add_child(rb)

	v.add_child(HytaleTheme.make_section_title("ZONA INICIAL (WORLDGEN V2)", 11, HytaleTheme.COL_TEXT_MUTED))
	var zg := GridContainer.new()
	zg.columns = 2
	zg.add_theme_constant_override("h_separation", 8)
	zg.add_theme_constant_override("v_separation", 8)
	v.add_child(zg)
	_zone_btns.clear()
	for z in ["Zona 1 - Prado Esmeralda", "Zona 2 - Deserto Canion", "Zona 3 - Tundra Gelada", "Zona 4 - Vulcanica"]:
		var zb := Button.new()
		zb.text = z
		zb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		zb.custom_minimum_size = Vector2(0, 34)
		var zn := String(z)
		zb.pressed.connect(func():
			_new_w_zone = zn
			_refresh_world_form_toggles()
		)
		zg.add_child(zb)
		_zone_btns[zn] = zb

	var sp := Control.new()
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(sp)

	var done_b := Button.new()
	done_b.text = "CONCLUIR"
	done_b.custom_minimum_size = Vector2(0, 38)
	HytaleTheme.style_button(done_b, "primary", 13)
	done_b.pressed.connect(func(): _world_opts_modal.visible = false)
	v.add_child(done_b)
	return wrap

func _refresh_world_form_toggles() -> void:
	for k in _mode_cards.keys():
		var c := _mode_cards[k] as PanelContainer
		var sel: bool = (k == _new_w_mode)
		c.add_theme_stylebox_override("panel", HytaleTheme.make_panel_box(
			Color("#19273B") if sel else Color("#101927"),
			HytaleTheme.COL_BORDER_GOLD if sel else Color("#2E415B"),
			2 if sel else 1, 4, 0, 0
		))
		var tl := c.find_child("ModeTitle", true, false) as Label
		if tl != null:
			tl.add_theme_color_override("font_color", HytaleTheme.COL_GOLD_TEXT if sel else Color("#E6EEF8"))
	for k in _zone_btns.keys():
		HytaleTheme.style_button(_zone_btns[k] as Button, "primary" if k == _new_w_zone else "secondary", 11)

func _zone_thumb_path(zone_str: String) -> String:
	if zone_str.find("Zona 2") >= 0: return "res://assets/textures/thumb_zone2.png"
	if zone_str.find("Zona 3") >= 0: return "res://assets/textures/thumb_zone3.png"
	if zone_str.find("Zona 4") >= 0: return "res://assets/textures/mode_hardcore.png"
	return "res://assets/textures/mode_exploration.png"

func _refresh_worlds_list() -> void:
	if _worlds_card_row == null:
		return
	for ch in _worlds_card_row.get_children():
		ch.queue_free()
	for w_raw in data.worlds:
		var w: Dictionary = w_raw
		var is_act := String(w["id"]) == data.active_world_id
		var card := PanelContainer.new()
		card.custom_minimum_size = Vector2(268, 0)
		card.size_flags_vertical = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override("panel", HytaleTheme.make_panel_box(
			Color("#152234") if is_act else Color("#101927"),
			HytaleTheme.COL_BORDER_GOLD if is_act else Color("#30435E"),
			2 if is_act else 1, 4, 0, 0
		))
		_worlds_card_row.add_child(card)

		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 0)
		card.add_child(cv)

		# Top 16:10 Painted Biome Preview Image!
		var img := TextureRect.new()
		img.texture = load(_zone_thumb_path(String(w.get("zone", ""))))
		img.custom_minimum_size = Vector2(0, 148)
		img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		img.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		cv.add_child(img)

		var bm := MarginContainer.new()
		bm.size_flags_vertical = Control.SIZE_EXPAND_FILL
		bm.add_theme_constant_override("margin_left", 14); bm.add_theme_constant_override("margin_right", 14)
		bm.add_theme_constant_override("margin_top", 12); bm.add_theme_constant_override("margin_bottom", 12)
		cv.add_child(bm)

		var bv := VBoxContainer.new()
		bv.add_theme_constant_override("separation", 6)
		bm.add_child(bv)

		var nl := Label.new()
		nl.text = String(w["name"])
		nl.add_theme_font_size_override("font_size", 16)
		nl.add_theme_color_override("font_color", HytaleTheme.COL_GOLD_TEXT if is_act else Color("#F2F6FC"))
		bv.add_child(nl)

		var sub := Label.new()
		sub.text = "%s  ·  Seed %d\n%s" % [String(w["mode"]), int(w["seed"]), String(w["zone"])]
		sub.add_theme_font_size_override("font_size", 11)
		sub.add_theme_color_override("font_color", HytaleTheme.COL_TEXT_MUTED)
		bv.add_child(sub)

		var sp := Control.new()
		sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
		bv.add_child(sp)

		var act_row := HBoxContainer.new()
		act_row.add_theme_constant_override("separation", 8)
		bv.add_child(act_row)

		var play_b := Button.new()
		play_b.text = "JOGAR"
		play_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		play_b.custom_minimum_size = Vector2(0, 34)
		HytaleTheme.style_button(play_b, "primary" if is_act else "secondary", 13)
		var w_copy := w.duplicate(true)
		play_b.pressed.connect(func():
			data.active_world_id = String(w_copy["id"])
			data.save_profile()
			_refresh_aventura_card()
			play_world_requested.emit(w_copy)
		)
		act_row.add_child(play_b)

		if data.worlds.size() > 1:
			var del_b := Button.new()
			del_b.text = "×"
			del_b.custom_minimum_size = Vector2(34, 34)
			HytaleTheme.style_button(del_b, "secondary", 14)
			var wid := String(w["id"])
			del_b.pressed.connect(func():
				data.delete_world(wid)
				_refresh_worlds_list()
				_refresh_aventura_card()
			)
			act_row.add_child(del_b)

# =========================================================================
# PAGE 3: MEU AVATAR — FULL HYTALE CHARACTER CREATOR (ref v8ng2y.jpg!)
# =========================================================================
func _build_page_avatar() -> Control:
	var page := Control.new()
	page.mouse_filter = Control.MOUSE_FILTER_PASS

	# Right transparent 360-deg turntable drag area over the live 3D character!
	var drag_zone := Control.new()
	drag_zone.set_anchors_preset(Control.PRESET_FULL_RECT)
	drag_zone.offset_left = 420
	drag_zone.mouse_filter = Control.MOUSE_FILTER_STOP
	drag_zone.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			_av_dragging = (ev as InputEventMouseButton).pressed
		elif ev is InputEventMouseMotion and _av_dragging:
			avatar_turntable_dragged.emit((ev as InputEventMouseMotion).relative.x)
		elif ev is InputEventScreenDrag:
			avatar_turntable_dragged.emit((ev as InputEventScreenDrag).relative.x)
	)
	page.add_child(drag_zone)

	# LEFT ORNATE HYTALE CHARACTER CREATOR PANEL (390px wide, exact v8ng2y.jpg layout!)
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	panel.offset_left = 20; panel.offset_right = 412
	panel.offset_top = 10; panel.offset_bottom = -12
	panel.add_theme_stylebox_override("panel", HytaleTheme.make_gold_panel(0, 0))
	page.add_child(panel)

	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", 0)
	panel.add_child(pv)

	# Gold Title Header
	var hdr_p := PanelContainer.new()
	hdr_p.add_theme_stylebox_override("panel", HytaleTheme.make_header_bar())
	pv.add_child(hdr_p)
	var hdr_l := HytaleTheme.make_section_title("CRIADOR DE PERSONAGEM", 14)
	hdr_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hdr_p.add_child(hdr_l)

	# Body: Left vertical icon rail (48px) + Right options/colors pane
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 0)
	pv.add_child(body)

	var rail_bg := PanelContainer.new()
	rail_bg.custom_minimum_size = Vector2(50, 0)
	rail_bg.add_theme_stylebox_override("panel", HytaleTheme.make_panel_box(Color(0.045, 0.075, 0.13, 0.96), Color("#253650"), 1, 0, 4, 5))
	body.add_child(rail_bg)
	var rail := VBoxContainer.new()
	rail.add_theme_constant_override("separation", 3)
	rail_bg.add_child(rail)

	var cat_icons := [0, 1, 2, 3, 4, 5, 6, 7, 8, 19]
	var cat_tips := ["Pele & Corpo", "Cabelo", "Olhos", "Barba", "Camisa & Armadura", "Calcas & Saias", "Botas", "Chapeus", "Capas & Acessorios", "Presets (5)"]
	_av_rail_btns.clear()
	for i in range(cat_icons.size()):
		var rb := Button.new()
		rb.custom_minimum_size = Vector2(40, 34)
		rb.icon = HytaleTheme.get_ui_icon(cat_icons[i])
		rb.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		rb.tooltip_text = cat_tips[i]
		HytaleTheme.style_button(rb, "secondary", 11)
		var ci := i
		rb.pressed.connect(func(): _select_avatar_category(ci))
		rail.add_child(rb)
		_av_rail_btns.append(rb)

	# Options Area
	var opt_m := MarginContainer.new()
	opt_m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	opt_m.add_theme_constant_override("margin_left", 10)
	opt_m.add_theme_constant_override("margin_right", 10)
	opt_m.add_theme_constant_override("margin_top", 8)
	opt_m.add_theme_constant_override("margin_bottom", 8)
	body.add_child(opt_m)

	var opt_v := VBoxContainer.new()
	opt_v.add_theme_constant_override("separation", 10)
	opt_m.add_child(opt_v)

	_av_cat_title = HytaleTheme.make_section_title("CABELO", 13, HytaleTheme.COL_TEXT_MAIN)
	opt_v.add_child(_av_cat_title)

	var grid_sc := ScrollContainer.new()
	grid_sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	opt_v.add_child(grid_sc)
	_av_grid = GridContainer.new()
	_av_grid.columns = 2
	_av_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_av_grid.add_theme_constant_override("h_separation", 8)
	_av_grid.add_theme_constant_override("v_separation", 8)
	grid_sc.add_child(_av_grid)

	# Body height slider (visible on Pele & Corpo tab)
	_av_height_row = HBoxContainer.new()
	_av_height_row.add_theme_constant_override("separation", 8)
	opt_v.add_child(_av_height_row)
	_av_height_row.add_child(HytaleTheme.make_section_title("ALTURA", 11, HytaleTheme.COL_TEXT_MUTED))
	_av_height_slider = HSlider.new()
	_av_height_slider.min_value = 0.92; _av_height_slider.max_value = 1.08; _av_height_slider.step = 0.01
	_av_height_slider.value = float(_draft_avatar.get("height_scale", 1.0))
	_av_height_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_av_height_slider.value_changed.connect(func(v: float):
		_draft_avatar["height_scale"] = v
		avatar_preview_changed.emit(_draft_avatar)
	)
	_av_height_row.add_child(_av_height_slider)

	opt_v.add_child(HSeparator.new())
	opt_v.add_child(HytaleTheme.make_section_title("CORES", 11, HytaleTheme.COL_TEXT_MUTED))

	_av_color_grid = GridContainer.new()
	_av_color_grid.columns = 8
	_av_color_grid.add_theme_constant_override("h_separation", 6)
	_av_color_grid.add_theme_constant_override("v_separation", 6)
	opt_v.add_child(_av_color_grid)

	# Floating Reset & Randomize buttons just outside bottom-right of left panel (exact v8ng2y.jpg detail!)
	var float_tools := VBoxContainer.new()
	float_tools.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	float_tools.offset_left = 422; float_tools.offset_right = 464
	float_tools.offset_top = -104; float_tools.offset_bottom = -18
	float_tools.add_theme_constant_override("separation", 8)
	page.add_child(float_tools)

	var reset_b := Button.new()
	reset_b.custom_minimum_size = Vector2(38, 38)
	reset_b.icon = HytaleTheme.get_ui_icon(10)
	reset_b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	reset_b.tooltip_text = "Resetar Padrao"
	HytaleTheme.style_button(reset_b, "secondary", 12)
	reset_b.pressed.connect(func():
		_draft_avatar = GameData.default_avatar()
		_select_avatar_category(_av_cat)
		avatar_preview_changed.emit(_draft_avatar)
		show_toast("Visual restaurado para o padrao.")
	)
	float_tools.add_child(reset_b)

	var rand_b := Button.new()
	rand_b.custom_minimum_size = Vector2(38, 38)
	rand_b.icon = HytaleTheme.get_ui_icon(9)
	rand_b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rand_b.tooltip_text = "Gerar Avatar Aleatorio"
	HytaleTheme.style_button(rand_b, "gold", 12)
	rand_b.pressed.connect(func():
		_draft_avatar = data.randomize_avatar(Time.get_ticks_usec())
		_select_avatar_category(_av_cat)
		avatar_preview_changed.emit(_draft_avatar)
		avatar_emote_requested.emit()
	)
	float_tools.add_child(rand_b)

	# Top-right Turntable Controls (Zoom Face / Full Body + Emote + Drag hint)
	var stage_bar := HBoxContainer.new()
	stage_bar.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	stage_bar.offset_left = -310; stage_bar.offset_right = -24
	stage_bar.offset_top = 14; stage_bar.offset_bottom = 50
	stage_bar.alignment = BoxContainer.ALIGNMENT_END
	stage_bar.add_theme_constant_override("separation", 8)
	page.add_child(stage_bar)

	var zoom_b := Button.new()
	zoom_b.text = "ZOOM ROSTO"
	HytaleTheme.style_button(zoom_b, "secondary", 12)
	zoom_b.pressed.connect(func():
		_av_zoom_face = not _av_zoom_face
		zoom_b.text = "CORPO INTEIRO" if _av_zoom_face else "ZOOM ROSTO"
		avatar_stage_toggled.emit(true, _av_zoom_face)
	)
	stage_bar.add_child(zoom_b)

	var emote_b := Button.new()
	emote_b.text = "EMOTE"
	HytaleTheme.style_button(emote_b, "gold", 12)
	emote_b.pressed.connect(func(): avatar_emote_requested.emit())
	stage_bar.add_child(emote_b)

	# Bottom-Right CANCELAR / SALVAR (EXACT Hytale crimson + metallic blue buttons!)
	var save_row := HBoxContainer.new()
	save_row.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	save_row.offset_left = -290; save_row.offset_right = -26
	save_row.offset_top = -56; save_row.offset_bottom = -18
	save_row.alignment = BoxContainer.ALIGNMENT_END
	save_row.add_theme_constant_override("separation", 12)
	page.add_child(save_row)

	var cancel_b := Button.new()
	cancel_b.text = "CANCELAR"
	cancel_b.custom_minimum_size = Vector2(120, 38)
	HytaleTheme.style_button(cancel_b, "danger", 13)
	cancel_b.pressed.connect(func():
		_draft_avatar = data.avatar.duplicate(true)
		avatar_preview_changed.emit(_draft_avatar)
		switch_tab("aventura")
	)
	save_row.add_child(cancel_b)

	var save_b := Button.new()
	save_b.text = "SALVAR"
	save_b.custom_minimum_size = Vector2(128, 38)
	HytaleTheme.style_button(save_b, "primary", 13)
	save_b.pressed.connect(func():
		data.avatar = _draft_avatar.duplicate(true)
		data.save_profile()
		avatar_saved.emit(data.avatar)
		show_toast("Avatar salvo com sucesso!")
	)
	save_row.add_child(save_b)

	_select_avatar_category(4) # Open on Tops/Outfits or Hair with rich choices!
	return page

func _select_avatar_category(cat: int) -> void:
	_av_cat = cat
	for i in range(_av_rail_btns.size()):
		HytaleTheme.style_button(_av_rail_btns[i], "gold" if i == cat else "secondary", 12)

	for ch in _av_grid.get_children(): ch.queue_free()
	for ch in _av_color_grid.get_children(): ch.queue_free()
	_av_height_row.visible = (cat == 0)

	var titles := ["PELE & CORPO", "CABELO", "COR DOS OLHOS", "BARBA", "CAMISA & ARMADURA", "CALCAS & SAIA", "BOTAS", "CHAPEUS", "CAPAS & ACESSORIOS", "PRESETS SALVOS (5)"]
	_av_cat_title.text = titles[cat]

	match cat:
		0: # Skin Tones + Height
			_av_height_slider.value = float(_draft_avatar.get("height_scale", 1.0))
			_populate_color_swatches(GameData.PALETTE_SKIN, "skin_idx")
			for lbl_t in ["Padrao (1.00)", "Compacto (0.94)", "Alto (1.06)"]:
				var hval := 1.0 if lbl_t.contains("1.00") else (0.94 if lbl_t.contains("0.94") else 1.06)
				_add_style_card(lbl_t, absf(float(_draft_avatar.get("height_scale", 1.0)) - hval) < 0.02, func():
					_draft_avatar["height_scale"] = hval
					_av_height_slider.value = hval
					avatar_preview_changed.emit(_draft_avatar)
					_select_avatar_category(0)
				)
		1:
			_populate_style_list(GameData.HAIR_NAMES, "hair_style")
			_populate_color_swatches(GameData.PALETTE_COLORS, "hair_color")
		2:
			_populate_color_swatches(GameData.PALETTE_EYES, "eye_color")
			for pair in [["Olhos Azuis", 0], ["Esmeralda", 2], ["Ambar", 4], ["Violeta Arcano", 6], ["Rubi", 7], ["Ciano", 8]]:
				var ei := int(pair[1])
				_add_style_card(String(pair[0]), int(_draft_avatar.get("eye_color", 0)) == ei, func():
					_draft_avatar["eye_color"] = ei
					avatar_preview_changed.emit(_draft_avatar)
					_select_avatar_category(2)
				)
		3:
			_populate_style_list(GameData.BEARD_NAMES, "beard_style")
			_populate_color_swatches(GameData.PALETTE_COLORS, "hair_color")
		4:
			_populate_style_list(GameData.TOP_NAMES, "top_style")
			_populate_color_swatches(GameData.PALETTE_COLORS, "top_color")
		5:
			_populate_style_list(GameData.PANTS_NAMES, "pants_style")
			_populate_color_swatches(GameData.PALETTE_COLORS, "pants_color")
		6:
			_populate_style_list(GameData.BOOT_NAMES, "boot_style")
			_populate_color_swatches(GameData.PALETTE_COLORS, "boot_color")
		7:
			_populate_style_list(GameData.HAT_NAMES, "hat_style")
			_populate_color_swatches(GameData.PALETTE_COLORS, "hat_color")
		8:
			_populate_style_list(GameData.ACC_NAMES, "acc_style")
			_populate_color_swatches(GameData.PALETTE_COLORS, "acc_color")
		9: # 5 Saveable Avatar Presets (Hytale Update 3!)
			for i in range(data.presets.size()):
				var pr: Dictionary = data.presets[i]
				var pname := String(pr.get("name", "Preset %d" % (i + 1)))
				var idx := i
				_add_style_card("USAR: " + pname, false, func():
					_draft_avatar = (data.presets[idx] as Dictionary).duplicate(true)
					avatar_preview_changed.emit(_draft_avatar)
					avatar_emote_requested.emit()
					show_toast("Preset '%s' aplicado!" % pname)
				)
				_add_style_card("SALVAR NO SLOT %d" % (i + 1), false, func():
					var cp := _draft_avatar.duplicate(true)
					cp["name"] = pname
					data.presets[idx] = cp
					data.save_profile()
					show_toast("Visual gravado no Slot %d!" % (idx + 1))
				)

func _add_style_card(label: String, selected: bool, cb: Callable) -> void:
	var b := Button.new()
	b.text = label
	b.custom_minimum_size = Vector2(0, 44)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	HytaleTheme.style_button(b, "gold" if selected else "secondary", 12)
	b.pressed.connect(cb)
	_av_grid.add_child(b)

func _populate_style_list(names: Array, key: String) -> void:
	var cur := int(_draft_avatar.get(key, 0))
	for i in range(names.size()):
		var idx := i
		_add_style_card(String(names[i]), cur == idx, func():
			_draft_avatar[key] = idx
			avatar_preview_changed.emit(_draft_avatar)
			_select_avatar_category(_av_cat)
		)

func _populate_color_swatches(palette: Array[Color], key: String) -> void:
	var cur := int(_draft_avatar.get(key, 0))
	for i in range(palette.size()):
		var b := Button.new()
		b.custom_minimum_size = Vector2(28, 28)
		var is_sel := (i == cur)
		var sb := StyleBoxFlat.new()
		sb.bg_color = palette[i]
		sb.set_corner_radius_all(14)
		sb.set_border_width_all(3 if is_sel else 1)
		sb.border_color = HytaleTheme.COL_GOLD_TEXT if is_sel else Color(0.08, 0.12, 0.18)
		b.add_theme_stylebox_override("normal", sb)
		b.add_theme_stylebox_override("hover", sb)
		b.add_theme_stylebox_override("pressed", sb)
		b.add_theme_stylebox_override("focus", sb)
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var ci := i
		b.pressed.connect(func():
			_draft_avatar[key] = ci
			avatar_preview_changed.emit(_draft_avatar)
			_select_avatar_category(_av_cat)
		)
		_av_color_grid.add_child(b)

# =========================================================================
# PAGE 4: CONTA (CREATE / EDIT ADVENTURER PROFILE + AVATAR JSON SHARE)
# =========================================================================
func _build_page_conta() -> Control:
	var page := Control.new()
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -290; panel.offset_right = 290
	panel.offset_top = -225; panel.offset_bottom = 225
	panel.add_theme_stylebox_override("panel", HytaleTheme.make_gold_panel(22, 18))
	page.add_child(panel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	panel.add_child(v)
	v.add_child(HytaleTheme.make_section_title("CONTA & PERFIL DO AVENTUREIRO", 16))
	v.add_child(HSeparator.new())

	v.add_child(HytaleTheme.make_section_title("Nome de Usuario (Nickname)", 12, HytaleTheme.COL_TEXT_MUTED))
	_acc_name_in = LineEdit.new()
	_acc_name_in.text = String(data.account.get("username", "Kaelos"))
	HytaleTheme.style_input(_acc_name_in, 14)
	v.add_child(_acc_name_in)

	v.add_child(HytaleTheme.make_section_title("Titulo de Explorador", 12, HytaleTheme.COL_TEXT_MUTED))
	_acc_title_in = LineEdit.new()
	_acc_title_in.text = String(data.account.get("title", "Explorador de Orbis"))
	HytaleTheme.style_input(_acc_title_in, 14)
	v.add_child(_acc_title_in)

	v.add_child(HytaleTheme.make_section_title("E-mail / ID Local (Offline Persistente)", 12, HytaleTheme.COL_TEXT_MUTED))
	_acc_email_in = LineEdit.new()
	_acc_email_in.text = String(data.account.get("email", "local@terarium.orbis"))
	HytaleTheme.style_input(_acc_email_in, 14)
	v.add_child(_acc_email_in)

	var save_acc := Button.new()
	save_acc.text = "SALVAR / ATUALIZAR CONTA"
	save_acc.custom_minimum_size = Vector2(0, 42)
	HytaleTheme.style_button(save_acc, "primary", 14)
	save_acc.pressed.connect(func():
		var u := _acc_name_in.text.strip_edges()
		if u == "": u = "Aventureiro"
		data.account["username"] = u
		data.account["title"] = _acc_title_in.text.strip_edges()
		data.account["email"] = _acc_email_in.text.strip_edges()
		data.account["registered"] = true
		data.save_profile()
		_refresh_account_bar()
		show_toast("Conta '%s' salva localmente!" % u)
	)
	v.add_child(save_acc)

	v.add_child(HSeparator.new())
	v.add_child(HytaleTheme.make_section_title("COMPARTILHAR AVATAR (JSON EXPORT / IMPORT)", 12, HytaleTheme.COL_GOLD_TEXT))
	_acc_json_in = LineEdit.new()
	_acc_json_in.placeholder_text = "Cole o codigo JSON do avatar aqui ou clique em Exportar..."
	HytaleTheme.style_input(_acc_json_in, 12)
	v.add_child(_acc_json_in)

	var jrow := HBoxContainer.new()
	jrow.add_theme_constant_override("separation", 10)
	v.add_child(jrow)
	var exp_b := Button.new()
	exp_b.text = "EXPORTAR JSON"
	exp_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	HytaleTheme.style_button(exp_b, "gold", 12)
	exp_b.pressed.connect(func():
		var js := JSON.stringify(data.avatar)
		_acc_json_in.text = js
		DisplayServer.clipboard_set(js)
		show_toast("Avatar exportado para o campo e area de transferencia!")
	)
	jrow.add_child(exp_b)

	var imp_b := Button.new()
	imp_b.text = "IMPORTAR JSON"
	imp_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	HytaleTheme.style_button(imp_b, "secondary", 12)
	imp_b.pressed.connect(func():
		var parsed = JSON.parse_string(_acc_json_in.text)
		if typeof(parsed) == TYPE_DICTIONARY:
			data.avatar.merge(parsed as Dictionary, true)
			_draft_avatar = data.avatar.duplicate(true)
			data.save_profile()
			avatar_saved.emit(data.avatar)
			show_toast("Avatar importado com sucesso!")
		else:
			show_toast("JSON invalido! Verifique o codigo.")
	)
	jrow.add_child(imp_b)
	return page

# =========================================================================
# PAGE 5: CONFIGURACOES (GRAPHICS, CONTROLS, AUDIO & HUD)
# =========================================================================
func _build_page_config() -> Control:
	var page := Control.new()
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -350; panel.offset_right = 350
	panel.offset_top = -220; panel.offset_bottom = 220
	panel.add_theme_stylebox_override("panel", HytaleTheme.make_gold_panel(22, 18))
	page.add_child(panel)

	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 12)
	panel.add_child(root_v)
	root_v.add_child(HytaleTheme.make_section_title("CONFIGURACOES DO JOGO", 16))
	root_v.add_child(HSeparator.new())

	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 24)
	root_v.add_child(cols)

	var c_left := VBoxContainer.new()
	c_left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c_left.add_theme_constant_override("separation", 10)
	cols.add_child(c_left)
	c_left.add_child(HytaleTheme.make_section_title("GRAFICOS & CAMERA", 13, HytaleTheme.COL_GOLD_TEXT))

	_add_setting_toggle(c_left, "Sombras Direcionais Reais", "shadows")
	_add_setting_slider(c_left, "Campo de Visao (FOV)", "fov", 48.0, 82.0, 1.0)
	_add_setting_slider(c_left, "Sensibilidade da Camera", "sensitivity", 0.4, 2.2, 0.1)
	_add_setting_toggle(c_left, "Mostrar Contador de FPS", "show_fps")
	_add_setting_toggle(c_left, "Mostrar Coordenadas (X,Y,Z)", "show_coords")

	var c_right := VBoxContainer.new()
	c_right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c_right.add_theme_constant_override("separation", 10)
	cols.add_child(c_right)
	c_right.add_child(HytaleTheme.make_section_title("JOGABILIDADE & AUDIO", 13, HytaleTheme.COL_GOLD_TEXT))

	_add_setting_toggle(c_right, "Escalada / Mantle Automatico", "auto_climb")
	_add_setting_slider(c_right, "Volume Geral", "master_vol", 0.0, 1.0, 0.05)
	_add_setting_slider(c_right, "Volume Musica", "music_vol", 0.0, 1.0, 0.05)
	_add_setting_slider(c_right, "Volume Efeitos (SFX)", "sfx_vol", 0.0, 1.0, 0.05)
	_add_setting_slider(c_right, "Escala da Interface (HUD)", "hud_scale", 0.8, 1.25, 0.05)

	var apply_b := Button.new()
	apply_b.text = "APLICAR & SALVAR CONFIGURACOES"
	apply_b.custom_minimum_size = Vector2(0, 42)
	HytaleTheme.style_button(apply_b, "primary", 14)
	apply_b.pressed.connect(func():
		data.save_profile()
		settings_applied.emit(data.settings)
		show_toast("Configuracoes aplicadas e salvas!")
	)
	root_v.add_child(apply_b)
	return page

func _add_setting_toggle(parent: VBoxContainer, label: String, key: String) -> void:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var l := Label.new()
	l.text = label
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_font_size_override("font_size", 13)
	l.add_theme_color_override("font_color", HytaleTheme.COL_TEXT_MAIN)
	row.add_child(l)
	var cb := CheckButton.new()
	cb.button_pressed = bool(data.settings.get(key, true))
	cb.toggled.connect(func(v: bool):
		data.settings[key] = v
		settings_applied.emit(data.settings)
	)
	row.add_child(cb)

func _add_setting_slider(parent: VBoxContainer, label: String, key: String, lo: float, hi: float, step_v: float) -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	parent.add_child(box)
	var hdr := HBoxContainer.new()
	box.add_child(hdr)
	var l := Label.new()
	l.text = label
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_font_size_override("font_size", 12)
	l.add_theme_color_override("font_color", HytaleTheme.COL_TEXT_MAIN)
	hdr.add_child(l)
	var vl := Label.new()
	vl.text = "%.2f" % float(data.settings.get(key, lo))
	vl.add_theme_font_size_override("font_size", 12)
	vl.add_theme_color_override("font_color", HytaleTheme.COL_GOLD_TEXT)
	hdr.add_child(vl)
	var sl := HSlider.new()
	sl.min_value = lo; sl.max_value = hi; sl.step = step_v
	sl.value = float(data.settings.get(key, lo))
	sl.value_changed.connect(func(v: float):
		data.settings[key] = v
		vl.text = "%.2f" % v
		settings_applied.emit(data.settings)
	)
	box.add_child(sl)
