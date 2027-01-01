class_name GameHUD
extends CanvasLayer

# =========================================================================
# TERARIUM — CLEAN AAA HYTALE IN-GAME HUD (ZERO TEST CLUTTER!)
# - Top-center live Directional Compass + subtle Biome Subtitle
# - Bottom-center Health & Stamina bars + 9-Slot Hytale Hotbar (clickable!)
# - Clean dark-navy/gold mobile Virtual Joystick + Jump/Climb, Attack, Roll
# - Bottom-right 4-icon utility strip (Inventory [I], Map [M], Avatar, Menu)
# =========================================================================

signal joystick_changed(vec: Vector2)
signal camera_dragged(delta: Vector2)
signal jump_pressed()
signal roll_pressed()
signal attack_pressed()
signal attack_held_changed(held: bool)
signal use_pressed()
signal camera_toggle_pressed()
signal heavy_attack_pressed()
signal crouch_pressed()
signal hotbar_selected(idx: int)
signal inventory_toggled()
signal map_toggled()
signal avatar_shortcut_pressed()
signal menu_pressed()
signal respawn_requested()

var data: GameData

var _root: Control
var _crosshair: Control
var _crosshair_state := "idle"
var _cam_toggle_btn: Button
var _compass_bar: Control
var _compass_lbl: Label
var _biome_lbl: Label
var _meta_lbl: Label
var _obj_panel: PanelContainer
var _obj_lbl: Label
var _clock_lbl: Label
var _state_pill: Label
var _toast_lbl: Label
var _toast_t := 0.0
var _dmg_vignette: ColorRect
var _underwater_tint: ColorRect
var _death_overlay: Control
var _death_reason_lbl: Label
var _death_btn: Button
var _dmg_flash_t := 0.0
var _mine_bar: ProgressBar

var _hp_bar: ProgressBar
var _hp_lbl: Label
var _st_bar: ProgressBar
var _st_lbl: Label
var _hunger_bar: ProgressBar
var _hunger_lbl: Label
var _hotbar_btns: Array[Button] = []
var _hotbar_qty: Array[Label] = []
var _hotbar_ico: Array[TextureRect] = []

var _joy_area: Control
var _joy_touch_id := -1
var _joy_origin := Vector2.ZERO
var _joy_vec := Vector2.ZERO
var _joy_radius := 52.0
var _cam_touch_id := -1
var _mouse_dragging := false

func initialize(game_data: GameData) -> void:
	layer = 10
	data = game_data

	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	_underwater_tint = ColorRect.new()
	_underwater_tint.set_anchors_preset(Control.PRESET_FULL_RECT)
	_underwater_tint.color = Color(0.10, 0.44, 0.58, 0.34)
	_underwater_tint.visible = false
	_underwater_tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_underwater_tint)

	_dmg_vignette = ColorRect.new()
	_dmg_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dmg_vignette.color = Color(0.85, 0.08, 0.08, 0.0)
	_dmg_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_dmg_vignette)

	_build_top_compass()
	_build_bottom_vitals_and_hotbar()
	_build_mobile_controls()
	_build_corner_utility_bar()
	_build_death_overlay()
	refresh_hotbar()

func _process(delta: float) -> void:
	if _dmg_flash_t > 0.0:
		_dmg_flash_t = maxf(0.0, _dmg_flash_t - delta)
		if _dmg_vignette != null:
			_dmg_vignette.color.a = clampf(_dmg_flash_t / 0.35, 0.0, 1.0) * 0.32
	if _toast_t > 0.0:
		_toast_t = maxf(0.0, _toast_t - delta)
		if _toast_lbl != null:
			_toast_lbl.visible = _toast_t > 0.0
			_toast_lbl.modulate.a = clampf(_toast_t * 2.0, 0.0, 1.0)

func _build_top_compass() -> void:
	var wrap := VBoxContainer.new()
	wrap.set_anchors_preset(Control.PRESET_CENTER_TOP)
	wrap.offset_left = -200; wrap.offset_right = 200
	wrap.offset_top = 10; wrap.offset_bottom = 60
	wrap.add_theme_constant_override("separation", 2)
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(wrap)

	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(360, 26)
	p.add_theme_stylebox_override("panel", HytaleTheme.make_panel_box(Color(0.055, 0.09, 0.15, 0.80), Color("#465B7A"), 1, 13, 14, 2))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.add_child(p)

	_compass_lbl = Label.new()
	_compass_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_compass_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_compass_lbl.add_theme_font_size_override("font_size", 12)
	_compass_lbl.add_theme_color_override("font_color", HytaleTheme.COL_TEXT_MAIN)
	_compass_lbl.text = "W  ·  NW  ·  [ N ]  ·  NE  ·  E"
	p.add_child(_compass_lbl)

	_biome_lbl = Label.new()
	_biome_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_biome_lbl.add_theme_font_size_override("font_size", 11)
	_biome_lbl.add_theme_color_override("font_color", HytaleTheme.COL_GOLD_TEXT)
	_biome_lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.78))
	_biome_lbl.add_theme_constant_override("shadow_offset_x", 1)
	_biome_lbl.add_theme_constant_override("shadow_offset_y", 1)
	_biome_lbl.text = "Zona 1 - Prado Esmeralda"
	wrap.add_child(_biome_lbl)

	# Ultra-clean optional FPS / Coords pill (top-left, controlled by Settings)
	_meta_lbl = Label.new()
	_meta_lbl.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_meta_lbl.offset_left = 14; _meta_lbl.offset_top = 12
	_meta_lbl.offset_right = 240; _meta_lbl.offset_bottom = 32
	_meta_lbl.add_theme_font_size_override("font_size", 11)
	_meta_lbl.add_theme_color_override("font_color", HytaleTheme.COL_TEXT_MUTED)
	_meta_lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.75))
	_meta_lbl.add_theme_constant_override("shadow_offset_x", 1)
	_meta_lbl.add_theme_constant_override("shadow_offset_y", 1)
	_root.add_child(_meta_lbl)

	# Compact Survival Objective Tracker pill (auto-updates as player progresses!)
	_obj_panel = PanelContainer.new()
	_obj_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_obj_panel.offset_left = 14; _obj_panel.offset_top = 34
	_obj_panel.offset_right = 296; _obj_panel.offset_bottom = 62
	_obj_panel.add_theme_stylebox_override("panel", HytaleTheme.make_panel_box(Color(0.055, 0.09, 0.15, 0.72), Color("#465B7A"), 1, 8, 10, 4))
	_obj_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_obj_panel)
	_obj_lbl = Label.new()
	_obj_lbl.add_theme_font_size_override("font_size", 11)
	_obj_lbl.add_theme_color_override("font_color", Color("#E8DCA8"))
	_obj_lbl.text = "Objetivo: Corte arvores e minere pedra"
	_obj_panel.add_child(_obj_lbl)

	# Dynamic state indicator (e.g. "ESCALANDO", "CORRENDO", "NADANDO")
	_state_pill = Label.new()
	_state_pill.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_state_pill.offset_left = -90; _state_pill.offset_right = 90
	_state_pill.offset_top = -126; _state_pill.offset_bottom = -104
	_state_pill.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_state_pill.add_theme_font_size_override("font_size", 11)
	_state_pill.add_theme_color_override("font_color", HytaleTheme.COL_GOLD_TEXT)
	_state_pill.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	_state_pill.visible = false
	_root.add_child(_state_pill)

	# Sleek top-right Hytale Day/Night Clock pill
	var clk_p := PanelContainer.new()
	clk_p.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	clk_p.offset_left = -188; clk_p.offset_right = -14
	clk_p.offset_top = 10; clk_p.offset_bottom = 36
	clk_p.add_theme_stylebox_override("panel", HytaleTheme.make_panel_box(Color(0.055, 0.09, 0.15, 0.80), Color("#465B7A"), 1, 12, 10, 2))
	clk_p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(clk_p)
	_clock_lbl = Label.new()
	_clock_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_clock_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_clock_lbl.add_theme_font_size_override("font_size", 11)
	_clock_lbl.add_theme_color_override("font_color", HytaleTheme.COL_GOLD_TEXT)
	_clock_lbl.text = "SOL  10:15 · Dia 1"
	clk_p.add_child(_clock_lbl)

	# Subtle mining progress bar above hotbar
	_mine_bar = ProgressBar.new()
	_mine_bar.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_mine_bar.offset_left = -90; _mine_bar.offset_right = 90
	_mine_bar.offset_top = -146; _mine_bar.offset_bottom = -136
	_mine_bar.max_value = 1.0
	_mine_bar.show_percentage = false
	_mine_bar.visible = false
	_mine_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_mine_bar)

	# Pickup / Combat Toast label
	_toast_lbl = Label.new()
	_toast_lbl.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_toast_lbl.offset_left = -180; _toast_lbl.offset_right = 180
	_toast_lbl.offset_top = -172; _toast_lbl.offset_bottom = -148
	_toast_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_lbl.add_theme_font_size_override("font_size", 13)
	_toast_lbl.add_theme_color_override("font_color", HytaleTheme.COL_GOLD_TEXT)
	_toast_lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	_toast_lbl.add_theme_constant_override("shadow_offset_x", 1)
	_toast_lbl.add_theme_constant_override("shadow_offset_y", 1)
	_toast_lbl.visible = false
	_root.add_child(_toast_lbl)

func _build_bottom_vitals_and_hotbar() -> void:
	var cluster := VBoxContainer.new()
	cluster.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	cluster.offset_left = -256; cluster.offset_right = 256
	cluster.offset_top = -98; cluster.offset_bottom = -12
	cluster.add_theme_constant_override("separation", 6)
	cluster.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(cluster)

	# --- Health, Hunger & Stamina Bars (Triple Survival Hytale bars!) ---
	var bars := HBoxContainer.new()
	bars.add_theme_constant_override("separation", 8)
	bars.alignment = BoxContainer.ALIGNMENT_CENTER
	cluster.add_child(bars)

	# Health bar
	var hp_box := HBoxContainer.new()
	hp_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hp_box.add_theme_constant_override("separation", 4)
	bars.add_child(hp_box)
	var hp_ico := TextureRect.new()
	hp_ico.texture = HytaleTheme.get_ui_icon(11)
	hp_ico.custom_minimum_size = Vector2(18, 18)
	hp_ico.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	hp_box.add_child(hp_ico)

	_hp_bar = ProgressBar.new()
	_hp_bar.min_value = 0; _hp_bar.max_value = 100; _hp_bar.value = 100
	_hp_bar.show_percentage = false
	_hp_bar.custom_minimum_size = Vector2(0, 16)
	_hp_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hp_bar.add_theme_stylebox_override("background", HytaleTheme.make_panel_box(Color(0.06, 0.09, 0.14, 0.88), Color("#3A4D68"), 1, 3, 0, 0))
	_hp_bar.add_theme_stylebox_override("fill", HytaleTheme.make_panel_box(Color("#C93A44"), Color("#F27880"), 1, 2, 0, 0))
	hp_box.add_child(_hp_bar)
	_hp_lbl = Label.new()
	_hp_lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hp_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hp_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hp_lbl.add_theme_font_size_override("font_size", 10)
	_hp_lbl.text = "100"
	_hp_bar.add_child(_hp_lbl)

	# Hunger bar (Survival Fome!)
	var hu_box := HBoxContainer.new()
	hu_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hu_box.add_theme_constant_override("separation", 4)
	bars.add_child(hu_box)
	var hu_ico := TextureRect.new()
	hu_ico.texture = ItemIcons.get_icon("cooked_steak")
	hu_ico.custom_minimum_size = Vector2(18, 18)
	hu_ico.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	hu_box.add_child(hu_ico)

	_hunger_bar = ProgressBar.new()
	_hunger_bar.min_value = 0; _hunger_bar.max_value = 100; _hunger_bar.value = 100
	_hunger_bar.show_percentage = false
	_hunger_bar.custom_minimum_size = Vector2(0, 16)
	_hunger_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hunger_bar.add_theme_stylebox_override("background", HytaleTheme.make_panel_box(Color(0.06, 0.09, 0.14, 0.88), Color("#3A4D68"), 1, 3, 0, 0))
	_hunger_bar.add_theme_stylebox_override("fill", HytaleTheme.make_panel_box(Color("#C46B24"), Color("#F2A858"), 1, 2, 0, 0))
	hu_box.add_child(_hunger_bar)
	_hunger_lbl = Label.new()
	_hunger_lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hunger_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hunger_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hunger_lbl.add_theme_font_size_override("font_size", 10)
	_hunger_lbl.text = "100%"
	_hunger_bar.add_child(_hunger_lbl)

	# Stamina bar
	var st_box := HBoxContainer.new()
	st_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	st_box.add_theme_constant_override("separation", 4)
	bars.add_child(st_box)
	var st_ico := TextureRect.new()
	st_ico.texture = HytaleTheme.get_ui_icon(12)
	st_ico.custom_minimum_size = Vector2(18, 18)
	st_ico.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	st_box.add_child(st_ico)

	_st_bar = ProgressBar.new()
	_st_bar.min_value = 0; _st_bar.max_value = 100; _st_bar.value = 100
	_st_bar.show_percentage = false
	_st_bar.custom_minimum_size = Vector2(0, 16)
	_st_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_st_bar.add_theme_stylebox_override("background", HytaleTheme.make_panel_box(Color(0.06, 0.09, 0.14, 0.88), Color("#3A4D68"), 1, 3, 0, 0))
	_st_bar.add_theme_stylebox_override("fill", HytaleTheme.make_panel_box(Color("#D89E32"), Color("#F8DC88"), 1, 2, 0, 0))
	st_box.add_child(_st_bar)
	_st_lbl = Label.new()
	_st_lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	_st_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_st_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_st_lbl.add_theme_font_size_override("font_size", 10)
	_st_lbl.text = "100"
	_st_bar.add_child(_st_lbl)

	# --- 9-Slot Hytale Hotbar ---
	var hb_panel := PanelContainer.new()
	hb_panel.add_theme_stylebox_override("panel", HytaleTheme.make_panel_box(Color(0.055, 0.092, 0.15, 0.88), Color("#465C7B"), 2, 5, 6, 5))
	cluster.add_child(hb_panel)

	var hb_row := HBoxContainer.new()
	hb_row.add_theme_constant_override("separation", 5)
	hb_row.alignment = BoxContainer.ALIGNMENT_CENTER
	hb_panel.add_child(hb_row)

	_hotbar_btns.clear(); _hotbar_qty.clear(); _hotbar_ico.clear()
	for i in range(9):
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(46, 46)
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var si := i
		btn.pressed.connect(func():
			data.selected_hotbar = si
			refresh_hotbar()
			hotbar_selected.emit(si)
		)
		hb_row.add_child(btn)

		var num := Label.new()
		num.text = str(i + 1)
		num.position = Vector2(4, 2)
		num.add_theme_font_size_override("font_size", 9)
		num.add_theme_color_override("font_color", HytaleTheme.COL_TEXT_MUTED)
		num.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(num)

		var ico := TextureRect.new()
		ico.set_anchors_preset(Control.PRESET_FULL_RECT)
		ico.offset_left = 7; ico.offset_right = -7; ico.offset_top = 7; ico.offset_bottom = -7
		ico.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ico.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ico.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(ico)

		var qty := Label.new()
		qty.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		qty.offset_left = -26; qty.offset_right = -3; qty.offset_top = -16; qty.offset_bottom = -1
		qty.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		qty.add_theme_font_size_override("font_size", 10)
		qty.add_theme_color_override("font_color", Color.WHITE)
		qty.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
		qty.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(qty)

		_hotbar_btns.append(btn)
		_hotbar_ico.append(ico)
		_hotbar_qty.append(qty)

func refresh_hotbar() -> void:
	for i in range(9):
		var slot = data.hotbar[i]
		var sel := (i == data.selected_hotbar)
		var rarity := 0
		if slot != null and GameData.ITEMS.has(String((slot as Dictionary)["id"])):
			var item_id := String((slot as Dictionary)["id"])
			var info: Dictionary = GameData.ITEMS[item_id]
			var r_raw = info.get("rarity", "common")
			rarity = InventoryUI._rar_int(String(r_raw)) if typeof(r_raw) == TYPE_STRING else int(r_raw)
			_hotbar_ico[i].texture = ItemIcons.get_icon(item_id)
			_hotbar_ico[i].texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			_hotbar_ico[i].visible = true
			var q := int((slot as Dictionary).get("qty", 1))
			_hotbar_qty[i].text = str(q) if q > 1 else ""
		else:
			_hotbar_ico[i].visible = false
			_hotbar_qty[i].text = ""
		var st := HytaleTheme.make_slot_style(rarity, sel)
		_hotbar_btns[i].add_theme_stylebox_override("normal", st)
		_hotbar_btns[i].add_theme_stylebox_override("hover", st)
		_hotbar_btns[i].add_theme_stylebox_override("pressed", st)
		_hotbar_btns[i].add_theme_stylebox_override("focus", st)

func update_clock(_hour: float, _day: int, night_flag: bool, clock_text: String) -> void:
	if _clock_lbl == null:
		return
	_clock_lbl.text = ("LUA  " if night_flag else "SOL  ") + clock_text
	_clock_lbl.add_theme_color_override("font_color", Color("#9BC4FF") if night_flag else HytaleTheme.COL_GOLD_TEXT)

func flash_damage(amount: int, reason: String) -> void:
	if amount > 0:
		_dmg_flash_t = 0.35
		show_toast("-%d HP (%s)" % [amount, reason], Color("#FF6B6B"))
	else:
		show_toast(reason, HytaleTheme.COL_GOLD_TEXT)

func show_toast(msg: String, col := HytaleTheme.COL_GOLD_TEXT) -> void:
	if _toast_lbl == null:
		return
	_toast_lbl.text = msg
	_toast_lbl.add_theme_color_override("font_color", col)
	_toast_lbl.visible = true
	_toast_t = 2.0

func update_mining_progress(ratio: float) -> void:
	if _mine_bar == null:
		return
	_mine_bar.visible = ratio > 0.01 and ratio < 1.0
	_mine_bar.value = clampf(ratio, 0.0, 1.0)

func _build_mobile_controls() -> void:
	# Sleek translucent Hytale virtual joystick (bottom-left)
	_joy_area = Control.new()
	_joy_area.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_joy_area.offset_left = 20; _joy_area.offset_right = 176
	_joy_area.offset_top = -176; _joy_area.offset_bottom = -20
	_joy_area.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_joy_area.draw.connect(_draw_joystick)
	_root.add_child(_joy_area)

	# Center Hytale First-Person Crosshair Reticle
	if _crosshair == null:
		_crosshair = Control.new()
		_crosshair.name = "Crosshair"
		_crosshair.set_anchors_preset(Control.PRESET_CENTER)
		_crosshair.offset_left = -16; _crosshair.offset_right = 16
		_crosshair.offset_top = -16; _crosshair.offset_bottom = 16
		_crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_crosshair.draw.connect(_draw_crosshair)
		_root.add_child(_crosshair)

	# Mobile Action Cluster (bottom-right above utility bar)
	var act := Control.new()
	act.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	act.offset_left = -224; act.offset_right = -14
	act.offset_top = -208; act.offset_bottom = -58
	act.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(act)

	var jump_b := _make_circle_action("PULAR", 18, Vector2(138, 66), 64, "primary")
	jump_b.pressed.connect(func(): jump_pressed.emit())
	act.add_child(jump_b)

	# Hold-to-Mine / Attack button!
	var atk_b := _make_circle_action("ATACAR / QUEBRAR", 17, Vector2(68, 78), 58, "gold")
	atk_b.button_down.connect(func():
		attack_pressed.emit()
		attack_held_changed.emit(true)
	)
	atk_b.button_up.connect(func():
		attack_held_changed.emit(false)
	)
	act.add_child(atk_b)

	# Dedicated Place / Use button (Blocks, Torches, Workbench, Potions!)
	var use_b := _make_circle_action("COLOCAR / USAR", 14, Vector2(8, 86), 50, "secondary")
	use_b.pressed.connect(func(): use_pressed.emit())
	act.add_child(use_b)

	var roll_b := _make_circle_action("ROLAR", 12, Vector2(142, 4), 48, "secondary")
	roll_b.pressed.connect(func(): roll_pressed.emit())
	act.add_child(roll_b)

	var crouch_b := _make_circle_action("AGACHAR", 0, Vector2(80, 18), 44, "secondary")
	crouch_b.pressed.connect(func(): crouch_pressed.emit())
	act.add_child(crouch_b)

func _draw_crosshair() -> void:
	var c := _crosshair.size * 0.5
	var col := Color(1.0, 1.0, 1.0, 0.85)
	var gap := 4.0
	var arm := 7.0
	if _crosshair_state == "mob":
		col = Color(1.0, 0.36, 0.36, 0.95)
		gap = 3.0; arm = 8.0
	elif _crosshair_state == "block":
		col = Color(1.0, 0.88, 0.42, 0.95)
		gap = 3.5; arm = 7.5
	var sh := Color(0.05, 0.05, 0.08, 0.65)
	for off in [Vector2(1, 1), Vector2.ZERO]:
		var dc := sh if off != Vector2.ZERO else col
		_crosshair.draw_line(c + Vector2(-gap - arm, 0) + off, c + Vector2(-gap, 0) + off, dc, 2.0)
		_crosshair.draw_line(c + Vector2( gap, 0) + off, c + Vector2( gap + arm, 0) + off, dc, 2.0)
		_crosshair.draw_line(c + Vector2(0, -gap - arm) + off, c + Vector2(0, -gap) + off, dc, 2.0)
		_crosshair.draw_line(c + Vector2(0,  gap) + off, c + Vector2(0,  gap + arm) + off, dc, 2.0)
	_crosshair.draw_circle(c, 1.5, col)

func set_crosshair_state(state: String, is_visible: bool) -> void:
	if _crosshair == null:
		return
	_crosshair.visible = is_visible
	if state != _crosshair_state:
		_crosshair_state = state
		_crosshair.queue_redraw()

func set_camera_mode_label(is_fp: bool) -> void:
	if _cam_toggle_btn != null:
		_cam_toggle_btn.text = "1ª" if is_fp else "3ª"

func _make_circle_action(tip: String, icon_idx: int, pos: Vector2, diam: int, variant: String) -> Button:
	var b := Button.new()
	b.position = pos
	b.custom_minimum_size = Vector2(diam, diam)
	b.size = Vector2(diam, diam)
	b.icon = HytaleTheme.get_ui_icon(icon_idx)
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.tooltip_text = tip
	HytaleTheme.style_button(b, variant, 11)
	for st_name in ["normal", "hover", "pressed", "focus"]:
		var sb := (b.get_theme_stylebox(st_name) as StyleBoxFlat).duplicate() as StyleBoxFlat
		sb.set_corner_radius_all(diam / 2)
		sb.bg_color.a = 0.78
		b.add_theme_stylebox_override(st_name, sb)
	return b

func _build_corner_utility_bar() -> void:
	# Bottom-right Hytale utility strip + 1ª/3ª camera toggle!
	var bar := HBoxContainer.new()
	bar.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	bar.offset_left = -286; bar.offset_right = -14
	bar.offset_top = -50; bar.offset_bottom = -12
	bar.alignment = BoxContainer.ALIGNMENT_END
	bar.add_theme_constant_override("separation", 6)
	_root.add_child(bar)

	_cam_toggle_btn = Button.new()
	_cam_toggle_btn.custom_minimum_size = Vector2(44, 38)
	_cam_toggle_btn.text = "1ª"
	_cam_toggle_btn.tooltip_text = "Alternar 1ª/3ª Pessoa [V]"
	HytaleTheme.style_button(_cam_toggle_btn, "gold", 13)
	_cam_toggle_btn.pressed.connect(func(): camera_toggle_pressed.emit())
	bar.add_child(_cam_toggle_btn)

	for item in [
		[14, "Inventario [I]", func(): inventory_toggled.emit()],
		[15, "Mapa 2D [M]",    func(): map_toggled.emit()],
		[1,  "Meu Avatar",     func(): avatar_shortcut_pressed.emit()],
		[21, "Menu [ESC]",     func(): menu_pressed.emit()],
	]:
		var b := Button.new()
		b.custom_minimum_size = Vector2(44, 38)
		b.icon = HytaleTheme.get_ui_icon(int(item[0]))
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.tooltip_text = String(item[1])
		HytaleTheme.style_button(b, "secondary", 11)
		b.pressed.connect(item[2] as Callable)
		bar.add_child(b)

func _draw_joystick() -> void:
	var c := _joy_area.size * 0.5
	_joy_area.draw_circle(c, _joy_radius, Color(0.06, 0.10, 0.16, 0.42))
	_joy_area.draw_arc(c, _joy_radius, 0.0, TAU, 36, Color(0.85, 0.65, 0.27, 0.52), 2.0, true)
	var knob := c + _joy_vec * (_joy_radius * 0.64)
	_joy_area.draw_circle(knob, 20.0, Color(0.88, 0.92, 0.97, 0.72))
	_joy_area.draw_arc(knob, 20.0, 0.0, TAU, 24, HytaleTheme.COL_BORDER_GOLD, 2.0, true)

func _build_death_overlay() -> void:
	_death_overlay = ColorRect.new()
	_death_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_death_overlay.color = Color(0.05, 0.02, 0.04, 0.78)
	_death_overlay.visible = false
	_root.add_child(_death_overlay)

	var card := PanelContainer.new()
	card.set_anchors_preset(Control.PRESET_CENTER)
	card.offset_left = -210; card.offset_right = 210
	card.offset_top = -110; card.offset_bottom = 110
	card.add_theme_stylebox_override("panel", HytaleTheme.make_panel_box(Color(0.07, 0.09, 0.14, 0.96), HytaleTheme.COL_BORDER_GOLD, 2, 14, 24, 20))
	_death_overlay.add_child(card)

	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 12)
	card.add_child(vb)

	var title := Label.new()
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", Color("#FF6A6A"))
	title.text = "VOCE CAIU!"
	vb.add_child(title)

	_death_reason_lbl = Label.new()
	_death_reason_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_death_reason_lbl.add_theme_font_size_override("font_size", 13)
	_death_reason_lbl.add_theme_color_override("font_color", HytaleTheme.COL_TEXT_MAIN)
	_death_reason_lbl.text = "Derrotado na aventura."
	vb.add_child(_death_reason_lbl)

	_death_btn = Button.new()
	_death_btn.custom_minimum_size = Vector2(260, 44)
	_death_btn.text = "RENASCER NA FOGUEIRA / VALE"
	HytaleTheme.style_button(_death_btn, "gold", 13)
	_death_btn.pressed.connect(func():
		hide_death_screen()
		respawn_requested.emit()
	)
	vb.add_child(_death_btn)

func show_death_screen(reason: String, has_campfire := false) -> void:
	if _death_overlay == null:
		return
	_death_reason_lbl.text = "Causa: %s" % reason
	_death_btn.text = "RENASCER NA FOGUEIRA" if has_campfire else "RENASCER NO PRADO INICIAL"
	_death_overlay.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func hide_death_screen() -> void:
	if _death_overlay != null:
		_death_overlay.visible = false

func set_underwater(active: bool) -> void:
	if _underwater_tint != null:
		_underwater_tint.visible = active

func update_objective(text: String) -> void:
	if _obj_lbl != null:
		_obj_lbl.text = text
	if _obj_panel != null:
		_obj_panel.visible = not text.is_empty()

func update_vitals(hp: float, max_hp: float, stamina: float, max_stamina: float) -> void:
	if _hp_bar == null:
		return
	_hp_bar.max_value = max_hp; _hp_bar.value = hp
	_hp_lbl.text = "%d" % int(round(hp))
	_st_bar.max_value = max_stamina; _st_bar.value = stamina
	_st_lbl.text = "%d" % int(round(stamina))

func update_hunger(h: float, max_h: float) -> void:
	if _hunger_bar == null:
		return
	_hunger_bar.max_value = max_h; _hunger_bar.value = h
	_hunger_lbl.text = "%d%%" % int(round((h / maxf(max_h, 1.0)) * 100.0))

func update_navigation(yaw_rad: float, biome: String, fps: int, pos: Vector3) -> void:
	if _compass_lbl == null:
		return
	var deg := fposmod(rad_to_deg(-yaw_rad), 360.0)
	var dirs: PackedStringArray = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
	var idx := int(round(deg / 45.0)) % 8
	var prev: String = dirs[(idx + 7) % 8]
	var prev2: String = dirs[(idx + 6) % 8]
	var nxt: String = dirs[(idx + 1) % 8]
	var nxt2: String = dirs[(idx + 2) % 8]
	_compass_lbl.text = "%s   ·   %s   ·   [ %s ]   ·   %s   ·   %s" % [prev2, prev, dirs[idx], nxt, nxt2]
	_biome_lbl.text = biome

	var parts: Array[String] = []
	if bool(data.settings.get("show_fps", true)):
		parts.append("%d FPS" % fps)
	if bool(data.settings.get("show_coords", false)):
		parts.append("X:%d  Y:%d  Z:%d" % [int(pos.x), int(pos.y), int(pos.z)])
	_meta_lbl.text = "  |  ".join(parts)

func update_state_pill(st: String) -> void:
	if _state_pill == null:
		return
	match st:
		"climb":  _state_pill.text = "ESCALANDO"; _state_pill.visible = true
		"mantle": _state_pill.text = "SUBINDO BORDA"; _state_pill.visible = true
		"crouch": _state_pill.text = "AGACHADO"; _state_pill.visible = true
		"swim":   _state_pill.text = "NADANDO"; _state_pill.visible = true
		"roll":   _state_pill.text = "ESQUIVA"; _state_pill.visible = true
		_:        _state_pill.visible = false

func _has_button_at(node: Node, pt: Vector2) -> bool:
	for child in node.get_children():
		if child is Button:
			var b := child as Button
			if b.visible and b.get_global_rect().has_point(pt):
				return true
		elif child is Control:
			if (child as Control).visible and _has_button_at(child, pt):
				return true
	return false

func _is_point_on_hud_button(pt: Vector2) -> bool:
	for b in _hotbar_btns:
		if b != null and b.visible and b.get_global_rect().has_point(pt):
			return true
	return _root != null and _has_button_at(_root, pt)

func _reset_touch_state() -> void:
	if _joy_touch_id != -1 or _joy_vec != Vector2.ZERO:
		_joy_touch_id = -1
		_joy_vec = Vector2.ZERO
		joystick_changed.emit(Vector2.ZERO)
		if _joy_area != null:
			_joy_area.queue_redraw()
	_cam_touch_id = -1
	_mouse_dragging = false
	attack_held_changed.emit(false)

var _lmb_mining := false
var _rmb_down_pos := Vector2.ZERO
var _rmb_drag_dist := 0.0

func _input(event: InputEvent) -> void:
	if not visible:
		if _joy_touch_id != -1 or _cam_touch_id != -1 or _mouse_dragging or _lmb_mining:
			_lmb_mining = false
			_reset_touch_state()
		return

	# Never double-process Godot's synthetic mouse events generated from Android touchscreens!
	if (event is InputEventMouseButton or event is InputEventMouseMotion) and event.device == InputEvent.DEVICE_ID_EMULATION:
		return

	var vp_w := get_viewport().get_visible_rect().size.x
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			if _is_point_on_hud_button(st.position):
				return
			# Bottom-left zone spawns dynamic virtual joystick; anywhere else turns the camera freely!
			var in_joy_zone := (st.position.x < vp_w * 0.36 and st.position.y > get_viewport().get_visible_rect().size.y * 0.34)
			if in_joy_zone and _joy_touch_id == -1:
				_joy_touch_id = st.index
				_joy_origin = st.position
				_joy_vec = Vector2.ZERO
				_joy_area.queue_redraw()
			elif _cam_touch_id == -1:
				_cam_touch_id = st.index
		else:
			if st.index == _joy_touch_id:
				_joy_touch_id = -1
				_joy_vec = Vector2.ZERO
				joystick_changed.emit(Vector2.ZERO)
				_joy_area.queue_redraw()
			elif st.index == _cam_touch_id:
				_cam_touch_id = -1
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if sd.index == _joy_touch_id:
			var raw := (sd.position - _joy_origin) / _joy_radius
			var mag := raw.length()
			if mag <= 0.08:
				_joy_vec = Vector2.ZERO
			else:
				var scaled := minf((mag - 0.08) / 0.92, 1.0)
				_joy_vec = (raw / mag) * scaled
			joystick_changed.emit(_joy_vec)
			_joy_area.queue_redraw()
		elif sd.index == _cam_touch_id:
			camera_dragged.emit(sd.relative * 1.85)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			if mb.button_index == MOUSE_BUTTON_LEFT:
				_lmb_mining = mb.pressed
				if mb.pressed:
					attack_pressed.emit()
				attack_held_changed.emit(mb.pressed)
			elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
				use_pressed.emit()
			return
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				if _is_point_on_hud_button(mb.position):
					return
				if _joy_area != null and _joy_area.get_global_rect().grow(18.0).has_point(mb.position):
					_joy_touch_id = 999
					_joy_origin = mb.position
				else:
					_lmb_mining = true
					attack_pressed.emit()
					attack_held_changed.emit(true)
			else:
				if _joy_touch_id == 999:
					_joy_touch_id = -1; _joy_vec = Vector2.ZERO
					joystick_changed.emit(Vector2.ZERO); _joy_area.queue_redraw()
				if _lmb_mining:
					_lmb_mining = false
					attack_held_changed.emit(false)
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			if mb.pressed:
				if _is_point_on_hud_button(mb.position):
					return
				_mouse_dragging = true
				_rmb_down_pos = mb.position
				_rmb_drag_dist = 0.0
			else:
				if _mouse_dragging and _rmb_drag_dist < 8.0:
					use_pressed.emit()
				_mouse_dragging = false
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			camera_dragged.emit(mm.relative * 1.15)
		elif _joy_touch_id == 999:
			var raw := (mm.position - _joy_origin) / _joy_radius
			_joy_vec = raw.limit_length(1.0)
			joystick_changed.emit(_joy_vec); _joy_area.queue_redraw()
		elif _mouse_dragging:
			_rmb_drag_dist += mm.relative.length()
			camera_dragged.emit(mm.relative * 1.35)
