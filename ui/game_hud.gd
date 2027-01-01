class_name GameHUD
extends CanvasLayer

# =========================================================================
# TERARIUM — MOBILE-FIRST HYTALE x TERRARIA HUD (TRUE MULTI-TOUCH!)
# - Zero MMO quest / Citadel spoiler banners (authentic sandbox survival!)
# - Safe-area aware layout (respects Android notches & rounded corners)
# - Top-Left: Compact Survival Vitals (HP, Fome, Stamina) + subtle FPS
# - Top-Center: Slim Directional Compass + Biome Subtitle
# - Top-Right: Day/Night Clock + sleek Utility Pills (Bag, Map, 1P/3P, Menu)
# - Bottom-Center: Low-profile 9-Slot Hotbar (multi-touch tappable!)
# - Bottom-Left: Dynamic Virtual Joystick with outer Sprint ring cue
# - Bottom-Right: True Multi-Touch Ergonomic Thumb Arc (each pad tracks its
#   own InputEventScreenTouch.index so walking/sprinting + jumping + camera
#   drag + mining ALL work simultaneously on Android!)
# =========================================================================

signal joystick_changed(vec: Vector2)
signal camera_dragged(delta: Vector2)
signal jump_pressed()
signal jump_held_changed(held: bool)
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
var _safe_margin: MarginContainer
var _crosshair: Control
var _crosshair_state := "idle"
var _compass_lbl: Label
var _biome_lbl: Label
var _meta_lbl: Label
var _clock_lbl: Label
var _state_pill: Label
var _item_name_lbl: Label
var _item_name_t := 0.0
var _toast_lbl: Label
var _toast_t := 0.0
var _dmg_vignette: ColorRect
var _underwater_tint: ColorRect
var _death_overlay: Control
var _death_reason_lbl: Label
var _death_btn: Button
var _dmg_flash_t := 0.0
var _mine_bar: ProgressBar

# Compact Vitals Canvas (1 single custom-drawn control for HP/Fome/Stamina -> minimal draw calls!)
var _vitals_ctrl: Control
var _hp_val := 100.0
var _hp_max := 100.0
var _hu_val := 100.0
var _hu_max := 100.0
var _st_val := 100.0
var _st_max := 100.0

# Hotbar
var _hotbar_slots: Array[Control] = []
var _hotbar_qty: Array[Label] = []
var _hotbar_ico: Array[TextureRect] = []
var _hotbar_styles: Array[StyleBoxFlat] = []

# True Multi-Touch Action Pads + Utility Pills
# Each entry: {id, ctrl, touch_id, pressed, is_circle, label, accent, on_down, on_up, toggle_active}
var _touch_pads: Array[Dictionary] = []
var _cam_mode_is_fp := true
var _crouch_active := false
var _mouse_active_pad: Dictionary = {}

# Dynamic Left-Thumb Virtual Joystick + Independent Camera Touch
var _joy_area: Control
var _joy_touch_id := -1
var _joy_origin := Vector2.ZERO
var _joy_vec := Vector2.ZERO
var _joy_radius := 56.0
var _cam_touch_id := -1
var _mouse_dragging := false
var _lmb_mining := false
var _rmb_down_pos := Vector2.ZERO
var _rmb_drag_dist := 0.0

func initialize(game_data: GameData) -> void:
	layer = 10
	data = game_data

	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	_underwater_tint = ColorRect.new()
	_underwater_tint.set_anchors_preset(Control.PRESET_FULL_RECT)
	_underwater_tint.color = Color(0.08, 0.42, 0.56, 0.34)
	_underwater_tint.visible = false
	_underwater_tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_underwater_tint)

	_dmg_vignette = ColorRect.new()
	_dmg_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dmg_vignette.color = Color(0.85, 0.08, 0.08, 0.0)
	_dmg_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_dmg_vignette)

	_safe_margin = MarginContainer.new()
	_safe_margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	_safe_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_safe_margin.add_theme_constant_override("margin_left", 10)
	_safe_margin.add_theme_constant_override("margin_right", 10)
	_safe_margin.add_theme_constant_override("margin_top", 8)
	_safe_margin.add_theme_constant_override("margin_bottom", 8)
	_root.add_child(_safe_margin)

	var hud_layer := Control.new()
	hud_layer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hud_layer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hud_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_safe_margin.add_child(hud_layer)

	_build_top_bar(hud_layer)
	_build_vitals_cluster(hud_layer)
	_build_hotbar(hud_layer)
	_build_mobile_controls(hud_layer)
	_build_death_overlay()
	refresh_hotbar()

	if OS.has_feature("mobile"):
		get_viewport().size_changed.connect(_apply_safe_area)
		_apply_safe_area.call_deferred()

func _apply_safe_area() -> void:
	if _safe_margin == null or not is_inside_tree():
		return
	var win := Rect2(DisplayServer.window_get_position(), DisplayServer.window_get_size())
	var ui_size := get_viewport().get_visible_rect().size
	if not win.has_area() or ui_size.x <= 0.0 or ui_size.y <= 0.0:
		return
	var safe := Rect2(DisplayServer.get_display_safe_area())
	var inner := safe.intersection(win)
	if not inner.has_area():
		return
	var units := ui_size / win.size
	var first := (inner.position - win.position) * units
	var last := (win.end - inner.end) * units
	_safe_margin.add_theme_constant_override("margin_left", maxi(10, ceili(first.x)))
	_safe_margin.add_theme_constant_override("margin_top", maxi(8, ceili(first.y)))
	_safe_margin.add_theme_constant_override("margin_right", maxi(10, ceili(last.x)))
	_safe_margin.add_theme_constant_override("margin_bottom", maxi(8, ceili(last.y)))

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
	if _item_name_t > 0.0:
		_item_name_t = maxf(0.0, _item_name_t - delta)
		if _item_name_lbl != null:
			_item_name_lbl.visible = _item_name_t > 0.0
			_item_name_lbl.modulate.a = clampf(_item_name_t * 2.2, 0.0, 1.0)

# =========================================================================
# 1. TOP BAR: SLIM COMPASS + CLOCK + SLEEK TOP-RIGHT UTILITY PILLS
# =========================================================================
func _build_top_bar(parent: Control) -> void:
	# Center-Top: ultra-clean slim Hytale compass + biome subtitle
	var wrap := VBoxContainer.new()
	wrap.set_anchors_preset(Control.PRESET_CENTER_TOP)
	wrap.offset_left = -165; wrap.offset_right = 165
	wrap.offset_top = 0; wrap.offset_bottom = 44
	wrap.add_theme_constant_override("separation", 1)
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(wrap)

	var comp_bg := PanelContainer.new()
	comp_bg.custom_minimum_size = Vector2(300, 22)
	comp_bg.add_theme_stylebox_override("panel", HytaleTheme.make_panel_box(Color(0.05, 0.08, 0.13, 0.68), Color(0.32, 0.42, 0.56, 0.65), 1, 11, 12, 1))
	comp_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.add_child(comp_bg)

	_compass_lbl = Label.new()
	_compass_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_compass_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_compass_lbl.add_theme_font_size_override("font_size", 11)
	_compass_lbl.add_theme_color_override("font_color", HytaleTheme.COL_TEXT_MAIN)
	_compass_lbl.text = "W  ·  NW  ·  [ N ]  ·  NE  ·  E"
	comp_bg.add_child(_compass_lbl)

	_biome_lbl = Label.new()
	_biome_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_biome_lbl.add_theme_font_size_override("font_size", 11)
	_biome_lbl.add_theme_color_override("font_color", Color("#F4DCA0"))
	_biome_lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	_biome_lbl.add_theme_constant_override("shadow_offset_x", 1)
	_biome_lbl.add_theme_constant_override("shadow_offset_y", 1)
	_biome_lbl.text = "Prado Esmeralda"
	wrap.add_child(_biome_lbl)

	# Top-Right: compact Clock + 4 sleek multi-touch Utility Pills (out of thumb combat arc!)
	var tr_col := VBoxContainer.new()
	tr_col.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	tr_col.offset_left = -208; tr_col.offset_right = 0
	tr_col.offset_top = 0; tr_col.offset_bottom = 76
	tr_col.add_theme_constant_override("separation", 6)
	tr_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(tr_col)

	var clk_p := PanelContainer.new()
	clk_p.custom_minimum_size = Vector2(156, 22)
	clk_p.size_flags_horizontal = Control.SIZE_SHRINK_END
	clk_p.add_theme_stylebox_override("panel", HytaleTheme.make_panel_box(Color(0.05, 0.08, 0.13, 0.68), Color(0.32, 0.42, 0.56, 0.65), 1, 11, 10, 1))
	clk_p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr_col.add_child(clk_p)
	_clock_lbl = Label.new()
	_clock_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_clock_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_clock_lbl.add_theme_font_size_override("font_size", 11)
	_clock_lbl.add_theme_color_override("font_color", HytaleTheme.COL_GOLD_TEXT)
	_clock_lbl.text = "SOL  10:15 · Dia 1"
	clk_p.add_child(_clock_lbl)

	var util_row := HBoxContainer.new()
	util_row.alignment = BoxContainer.ALIGNMENT_END
	util_row.add_theme_constant_override("separation", 6)
	util_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr_col.add_child(util_row)

	_add_touch_pad(util_row, "bag",  Vector2(42, 36), false, "", Color("#D8A642"), func(): inventory_toggled.emit(), Callable())
	_add_touch_pad(util_row, "map",  Vector2(42, 36), false, "", Color("#5EB8F0"), func(): map_toggled.emit(), Callable())
	_add_touch_pad(util_row, "cam",  Vector2(42, 36), false, "1ª", Color("#E6C258"), func(): camera_toggle_pressed.emit(), Callable())
	_add_touch_pad(util_row, "menu", Vector2(42, 36), false, "", Color("#B8C6DA"), func(): menu_pressed.emit(), Callable())

	# Dynamic state pill (NADANDO, AGACHADO, ESQUIVA) & mining bar & toasts above hotbar
	_state_pill = Label.new()
	_state_pill.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_state_pill.offset_left = -90; _state_pill.offset_right = 90
	_state_pill.offset_top = -94; _state_pill.offset_bottom = -76
	_state_pill.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_state_pill.add_theme_font_size_override("font_size", 11)
	_state_pill.add_theme_color_override("font_color", HytaleTheme.COL_GOLD_TEXT)
	_state_pill.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.88))
	_state_pill.add_theme_constant_override("shadow_offset_x", 1)
	_state_pill.add_theme_constant_override("shadow_offset_y", 1)
	_state_pill.visible = false
	parent.add_child(_state_pill)

	_item_name_lbl = Label.new()
	_item_name_lbl.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_item_name_lbl.offset_left = -150; _item_name_lbl.offset_right = 150
	_item_name_lbl.offset_top = -78; _item_name_lbl.offset_bottom = -60
	_item_name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_item_name_lbl.add_theme_font_size_override("font_size", 12)
	_item_name_lbl.add_theme_color_override("font_color", Color("#FFF4D2"))
	_item_name_lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.90))
	_item_name_lbl.add_theme_constant_override("shadow_offset_x", 1)
	_item_name_lbl.add_theme_constant_override("shadow_offset_y", 1)
	_item_name_lbl.visible = false
	parent.add_child(_item_name_lbl)

	_mine_bar = ProgressBar.new()
	_mine_bar.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_mine_bar.offset_left = -82; _mine_bar.offset_right = 82
	_mine_bar.offset_top = -108; _mine_bar.offset_bottom = -100
	_mine_bar.max_value = 1.0
	_mine_bar.show_percentage = false
	_mine_bar.visible = false
	_mine_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mine_bar.add_theme_stylebox_override("background", HytaleTheme.make_panel_box(Color(0.04, 0.06, 0.10, 0.80), Color("#465B7A"), 1, 3, 0, 0))
	_mine_bar.add_theme_stylebox_override("fill", HytaleTheme.make_panel_box(Color("#E6B442"), Color("#FFF0A4"), 0, 2, 0, 0))
	parent.add_child(_mine_bar)

	_toast_lbl = Label.new()
	_toast_lbl.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_toast_lbl.offset_left = -200; _toast_lbl.offset_right = 200
	_toast_lbl.offset_top = -132; _toast_lbl.offset_bottom = -110
	_toast_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_lbl.add_theme_font_size_override("font_size", 13)
	_toast_lbl.add_theme_color_override("font_color", HytaleTheme.COL_GOLD_TEXT)
	_toast_lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.92))
	_toast_lbl.add_theme_constant_override("shadow_offset_x", 1)
	_toast_lbl.add_theme_constant_override("shadow_offset_y", 1)
	_toast_lbl.visible = false
	parent.add_child(_toast_lbl)

# =========================================================================
# 2. TOP-LEFT COMPACT SURVIVAL VITALS (SINGLE CUSTOM-DRAWN NODE — ULTRA FAST!)
# =========================================================================
func _build_vitals_cluster(parent: Control) -> void:
	_vitals_ctrl = Control.new()
	_vitals_ctrl.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_vitals_ctrl.offset_left = 2; _vitals_ctrl.offset_top = 2
	_vitals_ctrl.offset_right = 196; _vitals_ctrl.offset_bottom = 66
	_vitals_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vitals_ctrl.draw.connect(_draw_vitals)
	parent.add_child(_vitals_ctrl)

	_meta_lbl = Label.new()
	_meta_lbl.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_meta_lbl.offset_left = 4; _meta_lbl.offset_top = 64
	_meta_lbl.offset_right = 210; _meta_lbl.offset_bottom = 82
	_meta_lbl.add_theme_font_size_override("font_size", 10)
	_meta_lbl.add_theme_color_override("font_color", Color(0.84, 0.89, 0.96, 0.78))
	_meta_lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.80))
	_meta_lbl.add_theme_constant_override("shadow_offset_x", 1)
	_meta_lbl.add_theme_constant_override("shadow_offset_y", 1)
	_meta_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(_meta_lbl)

func _draw_vitals() -> void:
	var c := _vitals_ctrl
	var font := ThemeDB.fallback_font
	var rows := [
		["hp", clampf(_hp_val / maxf(_hp_max, 1.0), 0.0, 1.0), "%d/%d" % [int(round(_hp_val)), int(round(_hp_max))], Color("#D83B4A"), Color("#FF7A84"), 154.0, 15.0],
		["hu", clampf(_hu_val / maxf(_hu_max, 1.0), 0.0, 1.0), "%d%%" % int(round((_hu_val / maxf(_hu_max, 1.0)) * 100.0)), Color("#CE7024"), Color("#F8B258"), 136.0, 12.0],
		["st", clampf(_st_val / maxf(_st_max, 1.0), 0.0, 1.0), "", Color("#D8A62E"), Color("#FCE486"), 118.0, 9.0],
	]
	var y := 2.0
	for r in rows:
		var kind := String(r[0])
		var ratio := float(r[1])
		var txt := String(r[2])
		var fill_c: Color = r[3]
		var hi_c: Color = r[4]
		var bw := float(r[5])
		var bh := float(r[6])
		var ic := Vector2(10.0, y + bh * 0.5)

		# Crisp mini vector icon (Heart / Food Drumstick / Stamina Bolt)
		if kind == "hp":
			c.draw_circle(ic + Vector2(-3.2, -1.6), 3.4, Color("#E84052"))
			c.draw_circle(ic + Vector2( 3.2, -1.6), 3.4, Color("#E84052"))
			c.draw_colored_polygon(PackedVector2Array([ic + Vector2(-6.4, -0.4), ic + Vector2(6.4, -0.4), ic + Vector2(0.0, 6.2)]), Color("#E84052"))
		elif kind == "hu":
			c.draw_circle(ic + Vector2(-1.5, -1.0), 4.6, Color("#D8782C"))
			c.draw_line(ic + Vector2(2.0, 1.6), ic + Vector2(6.2, 4.4), Color("#F0E4CC"), 2.2, true)
		else:
			var pts := PackedVector2Array([
				ic + Vector2(1.5, -5.0), ic + Vector2(-3.5, 0.5), ic + Vector2(0.2, 0.5),
				ic + Vector2(-1.5, 5.2), ic + Vector2(3.8, -0.8), ic + Vector2(0.2, -0.8),
			])
			c.draw_colored_polygon(pts, Color("#F8D458"))

		# Sleek dark pill bar with crisp gold-slate border & glossy top highlight!
		var bar_rect := Rect2(22.0, y, bw, bh)
		c.draw_rect(bar_rect, Color(0.05, 0.08, 0.13, 0.80), true)
		if ratio > 0.005:
			var fw := maxf(2.0, (bw - 2.0) * ratio)
			c.draw_rect(Rect2(23.0, y + 1.0, fw, bh - 2.0), fill_c, true)
			c.draw_rect(Rect2(23.0, y + 1.0, fw, maxf(2.0, (bh - 2.0) * 0.36)), Color(hi_c.r, hi_c.g, hi_c.b, 0.45), true)
		c.draw_rect(bar_rect, Color(0.28, 0.38, 0.52, 0.85), false, 1.2)
		if txt != "":
			c.draw_string(font, Vector2(27.0, y + bh - 2.5), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(1.0, 1.0, 1.0, 0.94))
		y += bh + 5.0

# =========================================================================
# 3. BOTTOM-CENTER COMPACT 9-SLOT HOTBAR (MULTI-TOUCH TAPPABLE!)
# =========================================================================
func _build_hotbar(parent: Control) -> void:
	var hb_panel := PanelContainer.new()
	hb_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	hb_panel.offset_left = -224; hb_panel.offset_right = 224
	hb_panel.offset_top = -56; hb_panel.offset_bottom = -2
	hb_panel.add_theme_stylebox_override("panel", HytaleTheme.make_panel_box(Color(0.048, 0.08, 0.13, 0.82), Color(0.36, 0.48, 0.64, 0.80), 1, 8, 5, 4))
	hb_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(hb_panel)

	var hb_row := HBoxContainer.new()
	hb_row.add_theme_constant_override("separation", 4)
	hb_row.alignment = BoxContainer.ALIGNMENT_CENTER
	hb_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb_panel.add_child(hb_row)

	_hotbar_slots.clear(); _hotbar_qty.clear(); _hotbar_ico.clear(); _hotbar_styles.clear()
	for i in range(9):
		var slot_p := Panel.new()
		slot_p.custom_minimum_size = Vector2(44, 44)
		slot_p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb_row.add_child(slot_p)

		var num := Label.new()
		num.text = str(i + 1)
		num.position = Vector2(4, 1)
		num.add_theme_font_size_override("font_size", 9)
		num.add_theme_color_override("font_color", Color(0.70, 0.78, 0.90, 0.70))
		num.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot_p.add_child(num)

		var ico := TextureRect.new()
		ico.set_anchors_preset(Control.PRESET_FULL_RECT)
		ico.offset_left = 6; ico.offset_right = -6; ico.offset_top = 6; ico.offset_bottom = -6
		ico.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ico.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ico.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot_p.add_child(ico)

		var qty := Label.new()
		qty.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		qty.offset_left = -26; qty.offset_right = -3; qty.offset_top = -15; qty.offset_bottom = -1
		qty.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		qty.add_theme_font_size_override("font_size", 10)
		qty.add_theme_color_override("font_color", Color.WHITE)
		qty.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.92))
		qty.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot_p.add_child(qty)

		_hotbar_slots.append(slot_p)
		_hotbar_ico.append(ico)
		_hotbar_qty.append(qty)
		_hotbar_styles.append(HytaleTheme.make_slot_style(0, false))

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
		_hotbar_slots[i].add_theme_stylebox_override("panel", st)

func _select_hotbar_slot(idx: int) -> void:
	data.selected_hotbar = clampi(idx, 0, 8)
	refresh_hotbar()
	hotbar_selected.emit(data.selected_hotbar)
	var sid := data.get_selected_item_id()
	if sid != "" and GameData.ITEMS.has(sid) and _item_name_lbl != null:
		_item_name_lbl.text = String((GameData.ITEMS[sid] as Dictionary).get("name", sid))
		_item_name_lbl.visible = true
		_item_name_t = 1.6

# =========================================================================
# 4. MOBILE MULTI-TOUCH CONTROLS (DYNAMIC JOYSTICK + ERGONOMIC THUMB ARC!)
# =========================================================================
func _build_mobile_controls(parent: Control) -> void:
	# Bottom-Left Virtual Joystick (dynamic origin when touched, snaps back cleanly!)
	_joy_area = Control.new()
	_joy_area.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_joy_area.offset_left = 18; _joy_area.offset_right = 178
	_joy_area.offset_top = -178; _joy_area.offset_bottom = -18
	_joy_area.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_joy_area.draw.connect(_draw_joystick)
	parent.add_child(_joy_area)

	# Center First-Person Reticle
	_crosshair = Control.new()
	_crosshair.name = "Crosshair"
	_crosshair.set_anchors_preset(Control.PRESET_CENTER)
	_crosshair.offset_left = -16; _crosshair.offset_right = 16
	_crosshair.offset_top = -16; _crosshair.offset_bottom = 16
	_crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crosshair.draw.connect(_draw_crosshair)
	parent.add_child(_crosshair)

	# Bottom-Right True Multi-Touch Ergonomic Thumb Cluster (ZERO overlap with Hotbar!)
	var act := Control.new()
	act.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	act.offset_left = -246; act.offset_right = -6
	act.offset_top = -202; act.offset_bottom = -6
	act.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(act)

	# 1) BIG PRIMARY JUMP PAD (far bottom-right corner — effortless thumb tap/hold while sprinting!)
	_add_touch_pad(act, "jump", Vector2(76, 76), true, "PULAR", Color("#4CC2F8"),
		func():
			jump_pressed.emit()
			jump_held_changed.emit(true),
		func():
			jump_held_changed.emit(false),
		Vector2(158, 114))

	# 2) BIG PRIMARY ATTACK / HOLD-TO-MINE PAD (directly left-up of Jump!)
	_add_touch_pad(act, "attack", Vector2(68, 68), true, "BATER", Color("#F0B038"),
		func():
			attack_pressed.emit()
			attack_held_changed.emit(true),
		func():
			attack_held_changed.emit(false),
		Vector2(78, 120))

	# 3) MEDIUM USE / PLACE / EAT / INTERACT PAD (cleanly left of Attack!)
	_add_touch_pad(act, "use", Vector2(56, 56), true, "USAR", Color("#46D896"),
		func(): use_pressed.emit(),
		Callable(),
		Vector2(10, 132))

	# 4) MEDIUM DODGE-ROLL PAD (cleanly above Jump!)
	_add_touch_pad(act, "roll", Vector2(52, 52), true, "ROLAR", Color("#C496FF"),
		func(): roll_pressed.emit(),
		Callable(),
		Vector2(170, 46))

	# 5) COMPACT CROUCH / DIVE PAD (cleanly above Attack!)
	_add_touch_pad(act, "crouch", Vector2(48, 48), true, "", Color("#94AAC6"),
		func():
			_crouch_active = not _crouch_active
			crouch_pressed.emit(),
		Callable(),
		Vector2(104, 58))

func _add_touch_pad(parent: Control, pad_id: String, sz: Vector2, is_circle: bool, lbl: String, accent: Color, on_down: Callable, on_up: Callable, pos := Vector2.ZERO) -> Control:
	var c := Control.new()
	c.name = "Pad_" + pad_id
	c.custom_minimum_size = sz
	c.size = sz
	if not (parent is BoxContainer):
		c.position = pos
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(c)
	var pad := {
		"id": pad_id,
		"ctrl": c,
		"touch_id": -1,
		"pressed": false,
		"is_circle": is_circle,
		"label": lbl,
		"accent": accent,
		"on_down": on_down,
		"on_up": on_up,
	}
	_touch_pads.append(pad)
	c.draw.connect(func(): _draw_touch_pad(pad))
	return c

func get_action_pad_center(pad_id: String) -> Vector2:
	for p in _touch_pads:
		if String(p["id"]) == pad_id:
			var r := (p["ctrl"] as Control).get_global_rect()
			return r.position + r.size * 0.5
	return Vector2.ZERO

func _draw_touch_pad(pad: Dictionary) -> void:
	var c: Control = pad["ctrl"] as Control
	var id := String(pad["id"])
	var pressed := bool(pad["pressed"])
	var accent: Color = pad["accent"] as Color
	var is_circle := bool(pad["is_circle"])
	var sz := c.size
	var mid := sz * 0.5
	var active_hl := pressed or (id == "crouch" and _crouch_active)

	var bg := Color(accent.r * 0.34, accent.g * 0.38, accent.b * 0.44, 0.88) if active_hl else Color(0.055, 0.09, 0.145, 0.72)
	var bd := accent.lightened(0.24) if active_hl else Color(accent.r, accent.g, accent.b, 0.78)
	var fg := Color.WHITE if active_hl else Color(0.94, 0.96, 1.0, 0.94)

	if is_circle:
		var rad := minf(sz.x, sz.y) * 0.5 - (1.0 if pressed else 2.0)
		c.draw_circle(mid, rad, bg)
		c.draw_arc(mid, rad, 0.0, TAU, 36, bd, 2.4 if active_hl else 1.8, true)
		c.draw_arc(mid, rad - 3.5, -PI * 0.85, -PI * 0.15, 16, Color(1.0, 1.0, 1.0, 0.18), 1.4, true)
	else:
		var rect := Rect2(Vector2.ONE, sz - Vector2(2, 2))
		c.draw_rect(rect, bg, true)
		c.draw_rect(rect, bd, false, 1.6)

	var ic := mid + Vector2(0.0, -5.0 if String(pad["label"]) != "" and is_circle else 0.0)
	var font := ThemeDB.fallback_font

	# Custom crisp vector icons — zero blurry/duplicate sprites!
	match id:
		"jump":
			# Bold double upward jump chevrons!
			for dy in [-5.0, 3.0]:
				c.draw_polyline(PackedVector2Array([ic + Vector2(-11, dy + 6), ic + Vector2(0, dy - 5), ic + Vector2(11, dy + 6)]), fg, 3.0, true)
		"attack":
			# Crisp diagonal Hytale sword icon!
			c.draw_line(ic + Vector2(-10, 10), ic + Vector2(10, -10), fg, 3.6, true)
			c.draw_line(ic + Vector2(-7, 2), ic + Vector2(-2, 7), accent.lightened(0.2), 3.0, true)
			c.draw_circle(ic + Vector2(-11, 11), 2.4, accent)
		"use":
			# Crisp 3D isometric block-place / interact diamond cube!
			var s := 8.5
			c.draw_polyline(PackedVector2Array([ic + Vector2(0, -s), ic + Vector2(s, -s * 0.45), ic + Vector2(0, s * 0.1), ic + Vector2(-s, -s * 0.45), ic + Vector2(0, -s)]), fg, 1.8, true)
			c.draw_polyline(PackedVector2Array([ic + Vector2(-s, -s * 0.45), ic + Vector2(-s, s * 0.55), ic + Vector2(0, s), ic + Vector2(s, s * 0.55), ic + Vector2(s, -s * 0.45)]), fg, 1.8, true)
			c.draw_line(ic + Vector2(0, s * 0.1), ic + Vector2(0, s), fg, 1.8, true)
		"roll":
			# Double forward speed-dash chevrons!
			for dx in [-4.5, 3.5]:
				c.draw_polyline(PackedVector2Array([ic + Vector2(dx - 5, -7), ic + Vector2(dx + 3, 0), ic + Vector2(dx - 5, 7)]), fg, 2.4, true)
		"crouch":
			# Downward crouch/dive chevron + ground bar!
			c.draw_polyline(PackedVector2Array([ic + Vector2(-8, -5), ic + Vector2(0, 3), ic + Vector2(8, -5)]), fg, 2.4, true)
			c.draw_line(ic + Vector2(-7, 7), ic + Vector2(7, 7), accent, 2.2, true)
		"bag":
			# Clean satchel / backpack glyph
			c.draw_rect(Rect2(ic + Vector2(-8, -4), Vector2(16, 12)), fg, false, 1.8)
			c.draw_arc(ic + Vector2(0, -4), 4.5, PI, TAU, 12, fg, 1.8, true)
			c.draw_line(ic + Vector2(-8, 1), ic + Vector2(8, 1), accent, 1.8, true)
		"map":
			# Folded map + compass pin
			c.draw_polyline(PackedVector2Array([ic + Vector2(-9, -6), ic + Vector2(-3, -4), ic + Vector2(3, -7), ic + Vector2(9, -5), ic + Vector2(9, 7), ic + Vector2(3, 5), ic + Vector2(-3, 8), ic + Vector2(-9, 6), ic + Vector2(-9, -6)]), fg, 1.6, true)
			c.draw_circle(ic + Vector2(1, 0), 2.2, accent)
		"cam":
			var txt := "1ª" if _cam_mode_is_fp else "3ª"
			c.draw_string(font, Vector2(0.0, mid.y + 5.0), txt, HORIZONTAL_ALIGNMENT_CENTER, sz.x, 13, fg)
		"menu":
			for dy in [-5.0, 0.0, 5.0]:
				c.draw_line(ic + Vector2(-8, dy), ic + Vector2(8, dy), fg, 2.0, true)

	var lbl := String(pad["label"])
	if is_circle and lbl != "":
		c.draw_string(font, Vector2(0.0, sz.y - 10.0), lbl, HORIZONTAL_ALIGNMENT_CENTER, sz.x, 9, Color(1.0, 1.0, 1.0, 0.85))

func _draw_crosshair() -> void:
	var c := _crosshair.size * 0.5
	var col := Color(1.0, 1.0, 1.0, 0.86)
	var gap := 4.0
	var arm := 6.5
	if _crosshair_state == "mob":
		col = Color(1.0, 0.36, 0.36, 0.96)
		gap = 3.0; arm = 8.0
	elif _crosshair_state == "block":
		col = Color(1.0, 0.88, 0.42, 0.96)
		gap = 3.5; arm = 7.0
	var sh := Color(0.04, 0.05, 0.08, 0.65)
	for off in [Vector2(1, 1), Vector2.ZERO]:
		var dc := sh if off != Vector2.ZERO else col
		_crosshair.draw_line(c + Vector2(-gap - arm, 0) + off, c + Vector2(-gap, 0) + off, dc, 1.8)
		_crosshair.draw_line(c + Vector2( gap, 0) + off, c + Vector2( gap + arm, 0) + off, dc, 1.8)
		_crosshair.draw_line(c + Vector2(0, -gap - arm) + off, c + Vector2(0, -gap) + off, dc, 1.8)
		_crosshair.draw_line(c + Vector2(0,  gap) + off, c + Vector2(0,  gap + arm) + off, dc, 1.8)
	_crosshair.draw_circle(c, 1.4, col)

func _draw_joystick() -> void:
	var c := _joy_area.size * 0.5
	var sprinting := _joy_vec.length() > 0.84
	var ring_c := Color(1.0, 0.82, 0.32, 0.85) if sprinting else Color(0.82, 0.68, 0.34, 0.46)
	_joy_area.draw_circle(c, _joy_radius, Color(0.05, 0.08, 0.14, 0.36 if _joy_touch_id == -1 else 0.50))
	_joy_area.draw_arc(c, _joy_radius, 0.0, TAU, 36, ring_c, 2.4 if sprinting else 1.8, true)
	var knob := c + _joy_vec * (_joy_radius * 0.68)
	_joy_area.draw_circle(knob, 21.0, Color(0.96, 0.90, 0.72, 0.84) if sprinting else Color(0.88, 0.92, 0.98, 0.68))
	_joy_area.draw_arc(knob, 21.0, 0.0, TAU, 24, ring_c, 2.0, true)

# =========================================================================
# 5. DEATH OVERLAY & PUBLIC HUD UPDATE HOOKS
# =========================================================================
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
	_reset_touch_state()
	_death_reason_lbl.text = "Causa: %s" % reason
	_death_btn.text = "RENASCER NA FOGUEIRA" if has_campfire else "RENASCER NO VALE INICIAL"
	_death_overlay.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func hide_death_screen() -> void:
	if _death_overlay != null:
		_death_overlay.visible = false

func set_underwater(active: bool) -> void:
	if _underwater_tint != null:
		_underwater_tint.visible = active

func set_crosshair_state(state: String, is_visible: bool) -> void:
	if _crosshair == null:
		return
	_crosshair.visible = is_visible
	if state != _crosshair_state:
		_crosshair_state = state
		_crosshair.queue_redraw()

func set_camera_mode_label(is_fp: bool) -> void:
	_cam_mode_is_fp = is_fp
	for p in _touch_pads:
		if String(p["id"]) == "cam":
			(p["ctrl"] as Control).queue_redraw()
			break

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

func update_vitals(hp: float, max_hp: float, stamina: float, max_stamina: float) -> void:
	var dirty := absf(hp - _hp_val) > 0.25 or absf(max_hp - _hp_max) > 0.25 or absf(stamina - _st_val) > 0.25 or absf(max_stamina - _st_max) > 0.25
	_hp_val = hp; _hp_max = max_hp; _st_val = stamina; _st_max = max_stamina
	if dirty and _vitals_ctrl != null:
		_vitals_ctrl.queue_redraw()

func update_hunger(h: float, max_h: float) -> void:
	var dirty := absf(h - _hu_val) > 0.25 or absf(max_h - _hu_max) > 0.25
	_hu_val = h; _hu_max = max_h
	if dirty and _vitals_ctrl != null:
		_vitals_ctrl.queue_redraw()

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
	_compass_lbl.text = "%s  ·  %s  ·  [ %s ]  ·  %s  ·  %s" % [prev2, prev, dirs[idx], nxt, nxt2]
	_biome_lbl.text = biome

	var parts: Array[String] = []
	if bool(data.settings.get("show_fps", true)):
		parts.append("%d FPS" % fps)
	if bool(data.settings.get("show_coords", false)):
		parts.append("X:%d  Y:%d  Z:%d" % [int(pos.x), int(pos.y), int(pos.z)])
	_meta_lbl.text = " · ".join(parts)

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

# =========================================================================
# 6. TRUE SIMULTANEOUS MULTI-TOUCH & DESKTOP INPUT ROUTER
# =========================================================================
func _find_pad_at(pt: Vector2) -> Dictionary:
	for i in range(_touch_pads.size() - 1, -1, -1):
		var p: Dictionary = _touch_pads[i]
		var c: Control = p["ctrl"] as Control
		if c == null or not c.visible:
			continue
		var r := c.get_global_rect()
		if bool(p["is_circle"]):
			var ctr := r.position + r.size * 0.5
			var rad := maxf(r.size.x, r.size.y) * 0.5 + 8.0 # generous thumb forgiveness!
			if pt.distance_squared_to(ctr) <= rad * rad:
				return p
		else:
			if r.grow(4.0).has_point(pt):
				return p
	return {}

func _find_hotbar_at(pt: Vector2) -> int:
	for i in range(_hotbar_slots.size()):
		var s := _hotbar_slots[i]
		if s != null and s.visible and s.get_global_rect().grow(2.0).has_point(pt):
			return i
	return -1

func _reset_touch_state() -> void:
	if _joy_touch_id != -1 or _joy_vec != Vector2.ZERO:
		_joy_touch_id = -1
		_joy_vec = Vector2.ZERO
		joystick_changed.emit(Vector2.ZERO)
		if _joy_area != null:
			_joy_area.queue_redraw()
	for p in _touch_pads:
		if bool(p["pressed"]):
			p["pressed"] = false
			p["touch_id"] = -1
			var up_cb: Callable = p["on_up"]
			if up_cb.is_valid():
				up_cb.call()
			(p["ctrl"] as Control).queue_redraw()
	_mouse_active_pad = {}
	_cam_touch_id = -1
	_mouse_dragging = false
	_lmb_mining = false
	jump_held_changed.emit(false)
	attack_held_changed.emit(false)

func _input(event: InputEvent) -> void:
	if not visible or (_death_overlay != null and _death_overlay.visible):
		if _joy_touch_id != -1 or _cam_touch_id != -1 or _mouse_dragging or _lmb_mining:
			_reset_touch_state()
		return

	# Never double-process Godot's synthetic mouse events mirrored from Android touchscreens!
	if (event is InputEventMouseButton or event is InputEventMouseMotion) and event.device == InputEvent.DEVICE_ID_EMULATION:
		return

	var vp_rect := get_viewport().get_visible_rect()
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			# 1) Check multi-touch Action & Utility Pads FIRST (works with ANY finger index 0..9!)
			var pad := _find_pad_at(st.position)
			if not pad.is_empty():
				pad["touch_id"] = st.index
				pad["pressed"] = true
				(pad["ctrl"] as Control).queue_redraw()
				var down_cb: Callable = pad["on_down"]
				if down_cb.is_valid():
					down_cb.call()
				get_viewport().set_input_as_handled()
				return

			# 2) Check 9-slot Hotbar tap (multi-touch safe while moving!)
			var hb_idx := _find_hotbar_at(st.position)
			if hb_idx >= 0:
				_select_hotbar_slot(hb_idx)
				get_viewport().set_input_as_handled()
				return

			# 3) Bottom-left 38% zone spawns dynamic virtual joystick; anywhere else turns camera freely!
			var in_joy_zone := (st.position.x < vp_rect.size.x * 0.38 and st.position.y > vp_rect.size.y * 0.32)
			if in_joy_zone and _joy_touch_id == -1:
				_joy_touch_id = st.index
				_joy_origin = st.position
				_joy_vec = Vector2.ZERO
				_joy_area.queue_redraw()
			elif _cam_touch_id == -1:
				_cam_touch_id = st.index
		else:
			# Release whichever control owns this exact touch index!
			for p in _touch_pads:
				if int(p["touch_id"]) == st.index:
					p["touch_id"] = -1
					p["pressed"] = false
					(p["ctrl"] as Control).queue_redraw()
					var up_cb: Callable = p["on_up"]
					if up_cb.is_valid():
						up_cb.call()
					get_viewport().set_input_as_handled()
					return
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
				var pad := _find_pad_at(mb.position)
				if not pad.is_empty():
					_mouse_active_pad = pad
					pad["pressed"] = true
					(pad["ctrl"] as Control).queue_redraw()
					var down_cb: Callable = pad["on_down"]
					if down_cb.is_valid():
						down_cb.call()
					return
				var hb_idx := _find_hotbar_at(mb.position)
				if hb_idx >= 0:
					_select_hotbar_slot(hb_idx)
					return
				if _joy_area != null and _joy_area.get_global_rect().grow(18.0).has_point(mb.position):
					_joy_touch_id = 999
					_joy_origin = mb.position
				else:
					_lmb_mining = true
					attack_pressed.emit()
					attack_held_changed.emit(true)
			else:
				if not _mouse_active_pad.is_empty():
					_mouse_active_pad["pressed"] = false
					(_mouse_active_pad["ctrl"] as Control).queue_redraw()
					var up_cb: Callable = _mouse_active_pad["on_up"]
					if up_cb.is_valid():
						up_cb.call()
					_mouse_active_pad = {}
				if _joy_touch_id == 999:
					_joy_touch_id = -1; _joy_vec = Vector2.ZERO
					joystick_changed.emit(Vector2.ZERO); _joy_area.queue_redraw()
				if _lmb_mining:
					_lmb_mining = false
					attack_held_changed.emit(false)
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			if mb.pressed:
				if not _find_pad_at(mb.position).is_empty() or _find_hotbar_at(mb.position) >= 0:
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
