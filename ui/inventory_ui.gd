class_name InventoryUI
extends CanvasLayer

# =========================================================================
# TERARIUM — AUTHENTIC HYTALE INVENTORY & WORKBENCH CRAFTING SCREEN!
# Matches user's Hytale references (in4ubb.jpg & lirg85.jpg):
# - Left column: Spinning 3D Hytale Avatar + 4 Armor Slots + Live Stats
# - Right-Top: BANCADA DE TRABALHO (Tabs: Espadas, Picaretas, Machados, Pas, Bancada)
# - Right-Bottom: 9x3 Backpack + 9-Slot Hotbar with crisp 32x32 pixel-craft icons!
# =========================================================================

signal closed()
signal hotbar_changed()

var game_data: GameData
var _dim: ColorRect
var _avatar_preview: HytaleAvatar
var _stats_labels: Dictionary = {}
var _slot_btns: Array = []
var _recipe_grid: GridContainer
var _cat_btns: Dictionary = {}
var _active_cat: String = "espada"
var _selected_recipe: Dictionary = {}
var _detail_title: Label
var _detail_stats: Label
var _detail_reqs: Label
var _detail_icon: TextureRect
var _craft_btn: Button
var _selected_slot := {"kind": "", "idx": -1}
var nearby_stations: Array[String] = []

func _ready() -> void:
	layer = 20
	visible = false

func initialize(data: GameData) -> void:
	game_data = data
	_build_ui()
	refresh_all()

func open_inventory(tab_cat := "", stations: Array[String] = []) -> void:
	if tab_cat != "":
		_active_cat = tab_cat
	nearby_stations = stations.duplicate()
	visible = true
	if _avatar_preview != null:
		_avatar_preview.rebuild(game_data.avatar)
		_avatar_preview.set_equipped_mesh(game_data.get_selected_item_id())
	refresh_all()

func close_inventory() -> void:
	visible = false
	_selected_slot = {"kind": "", "idx": -1}
	closed.emit()

func _process(delta: float) -> void:
	if not visible or _avatar_preview == null:
		return
	_avatar_preview.rotation.y += delta * 0.42
	_avatar_preview.update_animation("preview", 0.0, delta)

static func _rar_int(rar: String) -> int:
	match rar:
		"uncommon": return 1
		"rare":     return 2
		"epic":     return 3
		_:          return 0

func _build_ui() -> void:
	_dim = ColorRect.new()
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim.color = Color(0.03, 0.05, 0.09, 0.72)
	add_child(_dim)

	var root_hb := HBoxContainer.new()
	root_hb.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	root_hb.offset_left = -476; root_hb.offset_right = 476
	root_hb.offset_top = -268; root_hb.offset_bottom = 268
	root_hb.add_theme_constant_override("separation", 12)
	add_child(root_hb)

	# --- LEFT COLUMN: CHARACTER PREVIEW + 4 ARMOR SLOTS + STATS ---
	var left_panel := PanelContainer.new()
	left_panel.custom_minimum_size = Vector2(268, 536)
	left_panel.add_theme_stylebox_override("panel", HytaleTheme.make_panel_box(Color(0.075, 0.115, 0.175, 0.96), HytaleTheme.COL_BORDER, 2, 6, 10, 8))
	root_hb.add_child(left_panel)

	var l_vb := VBoxContainer.new()
	l_vb.add_theme_constant_override("separation", 6)
	left_panel.add_child(l_vb)

	var l_hdr := PanelContainer.new()
	l_hdr.add_theme_stylebox_override("panel", HytaleTheme.make_panel_box(Color(0.055, 0.088, 0.138, 0.98), HytaleTheme.COL_BORDER, 1, 4, 8, 5))
	l_vb.add_child(l_hdr)
	var name_l := Label.new()
	name_l.text = String(game_data.account.get("username", "KAELOS")).to_upper()
	name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_l.add_theme_font_size_override("font_size", 15)
	name_l.add_theme_color_override("font_color", HytaleTheme.COL_GOLD_TEXT)
	l_hdr.add_child(name_l)

	var stage_hb := HBoxContainer.new()
	stage_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	stage_hb.add_theme_constant_override("separation", 6)
	l_vb.add_child(stage_hb)

	var arm_l_vb := VBoxContainer.new()
	arm_l_vb.alignment = BoxContainer.ALIGNMENT_CENTER
	arm_l_vb.add_theme_constant_override("separation", 10)
	stage_hb.add_child(arm_l_vb)
	arm_l_vb.add_child(_create_slot_btn("armor", 0, 44))
	arm_l_vb.add_child(_create_slot_btn("armor", 1, 44))

	var vpc := SubViewportContainer.new()
	vpc.custom_minimum_size = Vector2(148, 268)
	vpc.stretch = true
	stage_hb.add_child(vpc)
	var vp := SubViewport.new()
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.size = Vector2i(180, 320)
	vp.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	vpc.add_child(vp)

	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-28, 32, 0)
	light.light_energy = 1.45
	vp.add_child(light)

	var cam := Camera3D.new()
	cam.fov = 34.0
	vp.add_child(cam)
	cam.look_at_from_position(Vector3(0.0, 1.08, 3.65), Vector3(0.0, 0.94, 0.0), Vector3.UP)

	_avatar_preview = HytaleAvatar.new()
	_avatar_preview.is_ui_preview = true
	_avatar_preview.config = game_data.avatar
	vp.add_child(_avatar_preview)

	var arm_r_vb := VBoxContainer.new()
	arm_r_vb.alignment = BoxContainer.ALIGNMENT_CENTER
	arm_r_vb.add_theme_constant_override("separation", 10)
	stage_hb.add_child(arm_r_vb)
	arm_r_vb.add_child(_create_slot_btn("armor", 2, 44))
	arm_r_vb.add_child(_create_slot_btn("armor", 3, 44))

	var sep := ColorRect.new(); sep.custom_minimum_size = Vector2(0, 1); sep.color = HytaleTheme.COL_BORDER; l_vb.add_child(sep)

	var stat_grid := GridContainer.new()
	stat_grid.columns = 2
	stat_grid.add_theme_constant_override("h_separation", 8)
	stat_grid.add_theme_constant_override("v_separation", 6)
	l_vb.add_child(stat_grid)
	for pair in [["hp", "Vida: 100/100"], ["st", "Energia: 100"], ["atk", "Ataque: 26"], ["def", "Defesa: 12"]]:
		var sl := Label.new()
		sl.text = String(pair[1])
		sl.add_theme_font_size_override("font_size", 12)
		sl.add_theme_color_override("font_color", HytaleTheme.COL_TEXT_MAIN)
		stat_grid.add_child(sl)
		_stats_labels[String(pair[0])] = sl

	var hint := Label.new()
	hint.text = "Clique em um slot para mover ou equipar na Hotbar."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_font_size_override("font_size", 11)
	hint.add_theme_color_override("font_color", HytaleTheme.COL_TEXT_MUTED)
	l_vb.add_child(hint)

	# --- RIGHT COLUMN: WORKBENCH CRAFTING (TOP) + INVENTORY & HOTBAR (BOTTOM) ---
	var right_vb := VBoxContainer.new()
	right_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_vb.add_theme_constant_override("separation", 10)
	root_hb.add_child(right_vb)

	# 1) BANCADA DE TRABALHO (HYTALE DARK-BLUE CRAFTING BENCH!)
	var bench_panel := PanelContainer.new()
	bench_panel.custom_minimum_size = Vector2(660, 232)
	bench_panel.add_theme_stylebox_override("panel", HytaleTheme.make_panel_box(Color(0.072, 0.112, 0.172, 0.96), HytaleTheme.COL_BORDER, 2, 6, 10, 8))
	right_vb.add_child(bench_panel)

	var b_vb := VBoxContainer.new()
	b_vb.add_theme_constant_override("separation", 6)
	bench_panel.add_child(b_vb)

	var b_top := HBoxContainer.new()
	b_top.add_theme_constant_override("separation", 5)
	b_vb.add_child(b_top)

	var b_title := Label.new()
	b_title.name = "BenchTitle"
	b_title.text = "FORJA & CRAFTING"
	b_title.add_theme_font_size_override("font_size", 13)
	b_title.add_theme_color_override("font_color", HytaleTheme.COL_GOLD_TEXT)
	b_top.add_child(b_title)

	var sp := Control.new(); sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL; b_top.add_child(sp)

	for cat_def in [["sobrev", "SOBR"], ["alquimia", "ALQ."], ["barras", "BARRA"], ["armas", "ARMAS"], ["espada", "ESP."], ["picareta", "PIC."], ["machado", "MACH"], ["pa", "PA"], ["armadura", "ARM."], ["blocos", "BLOC."]]:
		var cid: String = cat_def[0]
		var cb := Button.new()
		cb.text = String(cat_def[1])
		cb.custom_minimum_size = Vector2(42, 24)
		HytaleTheme.style_button(cb, "secondary", 9)
		cb.pressed.connect(func():
			_active_cat = cid
			_rebuild_recipe_grid()
		)
		b_top.add_child(cb)
		_cat_btns[cid] = cb

	var close_btn := Button.new()
	close_btn.text = "X"
	close_btn.custom_minimum_size = Vector2(26, 24)
	HytaleTheme.style_button(close_btn, "danger", 11)
	close_btn.pressed.connect(close_inventory)
	b_top.add_child(close_btn)

	var b_body := HBoxContainer.new()
	b_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	b_body.add_theme_constant_override("separation", 10)
	b_vb.add_child(b_body)

	var r_scroll := ScrollContainer.new()
	r_scroll.custom_minimum_size = Vector2(364, 174)
	b_body.add_child(r_scroll)
	_recipe_grid = GridContainer.new()
	_recipe_grid.columns = 6
	_recipe_grid.add_theme_constant_override("h_separation", 5)
	_recipe_grid.add_theme_constant_override("v_separation", 5)
	r_scroll.add_child(_recipe_grid)

	var det_panel := PanelContainer.new()
	det_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	det_panel.add_theme_stylebox_override("panel", HytaleTheme.make_panel_box(Color(0.055, 0.088, 0.138, 0.96), HytaleTheme.COL_BORDER, 1, 5, 10, 8))
	b_body.add_child(det_panel)

	var d_vb := VBoxContainer.new()
	d_vb.add_theme_constant_override("separation", 4)
	det_panel.add_child(d_vb)

	var d_hdr := HBoxContainer.new()
	d_hdr.add_theme_constant_override("separation", 8)
	d_vb.add_child(d_hdr)
	_detail_icon = TextureRect.new()
	_detail_icon.custom_minimum_size = Vector2(40, 40)
	_detail_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_detail_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_detail_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	d_hdr.add_child(_detail_icon)

	var d_titles := VBoxContainer.new()
	d_hdr.add_child(d_titles)
	_detail_title = Label.new()
	_detail_title.add_theme_font_size_override("font_size", 13)
	_detail_title.add_theme_color_override("font_color", HytaleTheme.COL_GOLD_TEXT)
	d_titles.add_child(_detail_title)
	_detail_stats = Label.new()
	_detail_stats.add_theme_font_size_override("font_size", 11)
	_detail_stats.add_theme_color_override("font_color", HytaleTheme.COL_TEXT_MAIN)
	d_titles.add_child(_detail_stats)

	_detail_reqs = Label.new()
	_detail_reqs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_detail_reqs.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_reqs.add_theme_font_size_override("font_size", 11)
	_detail_reqs.add_theme_color_override("font_color", HytaleTheme.COL_TEXT_MUTED)
	d_vb.add_child(_detail_reqs)

	_craft_btn = Button.new()
	_craft_btn.text = "CRIAR ITEM"
	_craft_btn.custom_minimum_size = Vector2(0, 32)
	HytaleTheme.style_button(_craft_btn, "primary", 12)
	_craft_btn.pressed.connect(_on_craft_pressed)
	d_vb.add_child(_craft_btn)

	# 2) INVENTORY 9x3 + HOTBAR 9 SLOTS (BOTTOM)
	var inv_panel := PanelContainer.new()
	inv_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	inv_panel.add_theme_stylebox_override("panel", HytaleTheme.make_panel_box(Color(0.072, 0.112, 0.172, 0.96), HytaleTheme.COL_BORDER, 2, 6, 10, 8))
	right_vb.add_child(inv_panel)

	var i_vb := VBoxContainer.new()
	i_vb.add_theme_constant_override("separation", 6)
	inv_panel.add_child(i_vb)

	var inv_lbl := Label.new()
	inv_lbl.text = "INVENTARIO"
	inv_lbl.add_theme_font_size_override("font_size", 13)
	inv_lbl.add_theme_color_override("font_color", HytaleTheme.COL_TEXT_MAIN)
	i_vb.add_child(inv_lbl)

	var bp_grid := GridContainer.new()
	bp_grid.columns = 9
	bp_grid.add_theme_constant_override("h_separation", 6)
	bp_grid.add_theme_constant_override("v_separation", 6)
	i_vb.add_child(bp_grid)
	for i in range(27):
		bp_grid.add_child(_create_slot_btn("backpack", i, 54))

	var sep2 := ColorRect.new(); sep2.custom_minimum_size = Vector2(0, 1); sep2.color = HytaleTheme.COL_BORDER; i_vb.add_child(sep2)

	var hb_row := HBoxContainer.new()
	hb_row.add_theme_constant_override("separation", 6)
	i_vb.add_child(hb_row)
	for i in range(9):
		hb_row.add_child(_create_slot_btn("hotbar", i, 54))

func _create_slot_btn(kind: String, idx: int, sz: int) -> Button:
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(sz, sz)
	btn.pressed.connect(func(): _on_slot_clicked(kind, idx))

	var ic := TextureRect.new()
	ic.name = "Icon"
	ic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ic.offset_left = 7; ic.offset_right = -7; ic.offset_top = 7; ic.offset_bottom = -7
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(ic)

	var qty := Label.new()
	qty.name = "Qty"
	qty.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	qty.offset_left = -28; qty.offset_right = -4; qty.offset_top = -18; qty.offset_bottom = -2
	qty.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	qty.add_theme_font_size_override("font_size", 11)
	qty.add_theme_color_override("font_color", Color.WHITE)
	qty.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(qty)

	if kind == "hotbar":
		var num := Label.new()
		num.text = str(idx + 1)
		num.position = Vector2(4, 2)
		num.add_theme_font_size_override("font_size", 10)
		num.add_theme_color_override("font_color", HytaleTheme.COL_TEXT_MUTED)
		num.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(num)

	_slot_btns.append({"btn": btn, "kind": kind, "idx": idx})
	return btn

func _get_slot_arr(kind: String) -> Array:
	if kind == "hotbar": return game_data.hotbar
	if kind == "backpack": return game_data.backpack
	return game_data.armor

func _on_slot_clicked(kind: String, idx: int) -> void:
	if _selected_slot["kind"] == "":
		_selected_slot = {"kind": kind, "idx": idx}
		if kind == "hotbar":
			game_data.selected_hotbar = idx
			hotbar_changed.emit()
	else:
		var a1 := _get_slot_arr(String(_selected_slot["kind"]))
		var i1 := int(_selected_slot["idx"])
		var a2 := _get_slot_arr(kind)
		var item1 = a1[i1]
		var item2 = a2[idx]
		# Prevent placing non-armor items into armor slots (and vice versa!)
		if kind == "armor" and item1 != null:
			var info1: Dictionary = GameData.ITEMS.get(String((item1 as Dictionary)["id"]), {})
			if String(info1.get("kind", "")) != "armor" or int(info1.get("armor_slot", -1)) != idx:
				_selected_slot = {"kind": "", "idx": -1}
				refresh_all()
				return
		if String(_selected_slot["kind"]) == "armor" and item2 != null:
			var info2: Dictionary = GameData.ITEMS.get(String((item2 as Dictionary)["id"]), {})
			if String(info2.get("kind", "")) != "armor" or int(info2.get("armor_slot", -1)) != i1:
				_selected_slot = {"kind": "", "idx": -1}
				refresh_all()
				return
		a1[i1] = item2
		a2[idx] = item1
		_selected_slot = {"kind": "", "idx": -1}
		if _avatar_preview != null:
			_avatar_preview.set_equipped_mesh(game_data.get_selected_item_id())
		hotbar_changed.emit()
	refresh_all()

func _rebuild_recipe_grid() -> void:
	if _recipe_grid == null:
		return
	for ch in _recipe_grid.get_children():
		ch.queue_free()
	for cid in _cat_btns.keys():
		var cb: Button = _cat_btns[cid]
		var on: bool = (String(cid) == _active_cat)
		HytaleTheme.style_button(cb, "gold" if on else "secondary", 9)

	var first_r: Dictionary = {}
	for rec in GameData.RECIPES:
		if String(rec.get("cat", "")) != _active_cat:
			continue
		if first_r.is_empty():
			first_r = rec
		var out_id: String = String(rec["out"])
		var info: Dictionary = GameData.ITEMS.get(out_id, {})
		var rar: int = _rar_int(String(info.get("rarity", "common")))
		var craftable := game_data.can_craft(rec, nearby_stations)
		var is_sel: bool = (not _selected_recipe.is_empty() and _selected_recipe == rec)

		var btn := Button.new()
		btn.custom_minimum_size = Vector2(52, 52)
		btn.tooltip_text = String(info.get("name", out_id))
		var st := HytaleTheme.make_slot_style(rar, is_sel)
		btn.add_theme_stylebox_override("normal", st)
		btn.add_theme_stylebox_override("hover", st)
		btn.add_theme_stylebox_override("pressed", st)
		btn.modulate = Color(1, 1, 1, 1) if craftable else Color(0.68, 0.72, 0.78, 0.85)
		var ic := TextureRect.new()
		ic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		ic.offset_left = 6; ic.offset_right = -6; ic.offset_top = 6; ic.offset_bottom = -6
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ic.texture = ItemIcons.get_icon(out_id)
		btn.add_child(ic)
		var qty_out := int(rec.get("qty", 1))
		if qty_out > 1:
			var ql := Label.new()
			ql.text = "x%d" % qty_out
			ql.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
			ql.offset_left = -26; ql.offset_right = -3; ql.offset_top = -15; ql.offset_bottom = -1
			ql.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			ql.add_theme_font_size_override("font_size", 9)
			ql.add_theme_color_override("font_color", Color.WHITE)
			ql.mouse_filter = Control.MOUSE_FILTER_IGNORE
			btn.add_child(ql)
		btn.pressed.connect(func():
			_selected_recipe = rec
			_rebuild_recipe_grid()
			_refresh_recipe_detail()
		)
		_recipe_grid.add_child(btn)

	if _selected_recipe.is_empty() or String(_selected_recipe.get("cat", "")) != _active_cat:
		_selected_recipe = first_r
	_refresh_recipe_detail()

func _refresh_recipe_detail() -> void:
	if _selected_recipe.is_empty():
		return
	var out_id: String = String(_selected_recipe["out"])
	var info: Dictionary = GameData.ITEMS.get(out_id, {})
	var qty_out: int = int(_selected_recipe.get("qty", 1))
	_detail_icon.texture = ItemIcons.get_icon(out_id)
	_detail_title.text = String(info.get("name", out_id)) + (" x%d" % qty_out if qty_out > 1 else "")
	var atk: int = int(info.get("atk", 0))
	var def_v: int = int(info.get("def", 0))
	var pow_v: int = int(info.get("power", 0))
	var spd: float = float(info.get("speed", 1.0))
	var heal: int = int(info.get("heal", 0))
	var kind: String = String(info.get("kind", ""))
	if kind == "shotgun":
		_detail_stats.text = "DOZE ABISSAL · %dx%d ATQ · 2 CARTUCHOS" % [int(info.get("pellets", 6)), atk]
	elif kind == "staff":
		_detail_stats.text = "CAJADO MAGICO · ATQ %d · CUSTO %d EN." % [atk, int(info.get("mana_cost", 16))]
	elif kind == "slingshot":
		_detail_stats.text = "ESTILINGUE · ATQ %d · CRIT %d%%" % [atk, int(round(float(info.get("crit", 0.2)) * 100.0))]
	elif kind == "throwable":
		_detail_stats.text = "ARREMESSAVEL · ATQ %d · RAIO %.1fm" % [atk, float(info.get("radius", 3.0))]
	elif atk > 0:
		_detail_stats.text = "ATQ +%d · PODER %d · VEL %.1fx" % [atk, pow_v, spd]
	elif def_v > 0:
		var slot_names := ["Elmo", "Peitoral", "Grevas", "Botas"]
		var si := clampi(int(info.get("armor_slot", 0)), 0, 3)
		_detail_stats.text = "DEF +%d · Slot: %s" % [def_v, slot_names[si]]
	elif heal > 0:
		var bstr := (" + BUFF" if String(info.get("buff", "")) != "" else "")
		_detail_stats.text = "CURA +%d VIDA%s" % [heal, bstr]
	elif String(info.get("buff", "")) != "":
		_detail_stats.text = "POCAO BUFF (%ds)" % int(float(info.get("buff_dur", 25.0)))
	elif int(info.get("stamina", 0)) > 0:
		_detail_stats.text = "RECUPERA +%d ENERGIA/MANA" % int(info["stamina"])
	elif kind == "torch":
		_detail_stats.text = "Ilumina cavernas e a noite!"
	elif kind == "ingot":
		_detail_stats.text = "Barra fundida na Fornalha"
	elif kind == "block":
		_detail_stats.text = "Bloco de construcao"
	else:
		_detail_stats.text = "Sobrevivencia & Exploracao"

	var lines: PackedStringArray = []
	var st_req := String(_selected_recipe.get("station", ""))
	if st_req != "":
		var st_ok := game_data.has_station(st_req, nearby_stations)
		var st_lbl := GameData.get_station_label(st_req)
		lines.append(("Estacao: %s [OK]" if st_ok else "Requer: %s (aproxime-se!)") % st_lbl)
	var req: Dictionary = _selected_recipe["req"]
	for k in req.keys():
		var need: int = int(req[k])
		var have: int = game_data.count_item(String(k))
		var rname: String = String((GameData.ITEMS.get(String(k), {}) as Dictionary).get("name", String(k)))
		lines.append("%s: %d / %d" % [rname, have, need])
	_detail_reqs.text = "\n".join(lines)

	var ok := game_data.can_craft(_selected_recipe, nearby_stations)
	_craft_btn.disabled = not ok
	_craft_btn.text = "CRIAR ITEM" if ok else ("PRECISA ESTACAO" if not game_data.has_station(st_req, nearby_stations) else "FALTAM ITENS")
	HytaleTheme.style_button(_craft_btn, "primary" if ok else "secondary", 12)

func _on_craft_pressed() -> void:
	if _selected_recipe.is_empty():
		return
	if game_data.craft_recipe(_selected_recipe, nearby_stations):
		hotbar_changed.emit()
		refresh_all()

func refresh_all() -> void:
	if game_data == null:
		return
	if _stats_labels.has("atk"):
		(_stats_labels["atk"] as Label).text = "Ataque: %d" % game_data.get_total_attack()
		(_stats_labels["def"] as Label).text = "Defesa: %d" % game_data.get_total_defense()

	for entry in _slot_btns:
		var btn: Button = entry["btn"]
		var kind: String = entry["kind"]
		var idx: int = entry["idx"]
		var arr := _get_slot_arr(kind)
		var slot = arr[idx] if idx < arr.size() else null
		var is_sel: bool = (_selected_slot["kind"] == kind and _selected_slot["idx"] == idx) or (kind == "hotbar" and idx == game_data.selected_hotbar)
		var ic := btn.get_node("Icon") as TextureRect
		var qty := btn.get_node("Qty") as Label
		if slot == null:
			var st0 := HytaleTheme.make_slot_style(0, is_sel)
			btn.add_theme_stylebox_override("normal", st0)
			btn.add_theme_stylebox_override("hover", st0)
			ic.texture = null
			qty.text = ""
			btn.tooltip_text = ""
		else:
			var id := String((slot as Dictionary)["id"])
			var q := int((slot as Dictionary)["qty"])
			var info: Dictionary = GameData.ITEMS.get(id, {})
			var st1 := HytaleTheme.make_slot_style(_rar_int(String(info.get("rarity", "common"))), is_sel)
			btn.add_theme_stylebox_override("normal", st1)
			btn.add_theme_stylebox_override("hover", st1)
			ic.texture = ItemIcons.get_icon(id)
			qty.text = str(q) if q > 1 else ""
			btn.tooltip_text = String(info.get("name", id))

	_rebuild_recipe_grid()
