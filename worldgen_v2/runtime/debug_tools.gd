class_name DebugTools
extends CanvasLayer

# =========================================================================
# TERARIUM — HYTALE-STYLED 2D WORLD MAP OVERLAY (TOGGLED VIA [M] OR HUD!)
# - Zero floating test/debug buttons cluttering the screen during gameplay!
# - Crisp Hytale dark-navy + antique-gold World Map modal with live Biome
#   render, legend, and optional quick biome travel buttons inside the map.
# =========================================================================

signal tp_biome_requested(biome_id: int)
signal chunk_regen_requested()

var _root: Control
var _map_panel: PanelContainer
var _map_rect: TextureRect
var _info_label: Label

func _ready() -> void:
	name = "WorldMapOverlay"
	layer = 20
	_build_ui()

func _build_ui() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	# Centered Hytale-styled World Map Panel (hidden until [M] or HUD Map button!)
	_map_panel = PanelContainer.new()
	_map_panel.visible = false
	_map_panel.set_anchors_preset(Control.PRESET_CENTER)
	_map_panel.offset_left = -210; _map_panel.offset_right = 210
	_map_panel.offset_top = -225; _map_panel.offset_bottom = 225
	_map_panel.add_theme_stylebox_override("panel", HytaleTheme.make_gold_panel(14, 12))
	_root.add_child(_map_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	_map_panel.add_child(vb)

	var hdr := HBoxContainer.new()
	vb.add_child(hdr)
	var ttl := HytaleTheme.make_section_title("MAPA DE ORBIS", 15, HytaleTheme.COL_GOLD_TEXT)
	ttl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(ttl)

	var btn_close := Button.new()
	btn_close.text = "X"
	btn_close.custom_minimum_size = Vector2(30, 26)
	HytaleTheme.style_button(btn_close, "danger", 12)
	btn_close.pressed.connect(func(): _map_panel.visible = false)
	hdr.add_child(btn_close)

	_map_rect = TextureRect.new()
	_map_rect.custom_minimum_size = Vector2(320, 320)
	_map_rect.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_map_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	vb.add_child(_map_rect)

	_info_label = Label.new()
	_info_label.text = "Prado Esmeralda · Bosque de Outono · Deserto · Tundra · Terras Vulcanicas"
	_info_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_info_label.add_theme_font_size_override("font_size", 10)
	_info_label.add_theme_color_override("font_color", HytaleTheme.COL_TEXT_MUTED)
	vb.add_child(_info_label)

	# Fast-travel row shown ONLY in Creative mode (never spoils exploration in Survival!)
	var tp_row := HBoxContainer.new()
	tp_row.name = "CreativeTpRow"
	tp_row.alignment = BoxContainer.ALIGNMENT_CENTER
	tp_row.add_theme_constant_override("separation", 5)
	tp_row.visible = false
	vb.add_child(tp_row)
	for z in [
		[BiomeDef.ZONE1_EMERALD, "Prado"],
		[BiomeDef.ZONE1_AUTUMN, "Outono"],
		[BiomeDef.ZONE2_DESERT, "Deserto"],
		[BiomeDef.ZONE3_TUNDRA, "Tundra"],
		[BiomeDef.ZONE4_VOLCANIC, "Vulcao"],
	]:
		var b := Button.new()
		b.text = String(z[1])
		b.custom_minimum_size = Vector2(0, 28)
		HytaleTheme.style_button(b, "secondary", 10)
		var zid := int(z[0])
		b.pressed.connect(func():
			tp_biome_requested.emit(zid)
			_map_panel.visible = false
		)
		tp_row.add_child(b)

func set_creative_mode(is_creative: bool) -> void:
	if _map_panel == null:
		return
	var row := _map_panel.find_child("CreativeTpRow", true, false) as Control
	if row != null:
		row.visible = is_creative

func toggle_map() -> void:
	_map_panel.visible = not _map_panel.visible

func is_map_open() -> bool:
	return _map_panel != null and _map_panel.visible

func refresh_map(ctx: WorldGenContext, center_xz: Vector2) -> void:
	if _map_rect == null:
		return
	var img := generate_biome_map_image(ctx, center_xz, 256, 4.0)
	_map_rect.texture = ImageTexture.create_from_image(img)

static func generate_biome_map_image(ctx: WorldGenContext, center_xz: Vector2, size_px: int = 512, blocks_per_px: float = 3.5) -> Image:
	var img := Image.create(size_px, size_px, false, Image.FORMAT_RGB8)
	var half: float = float(size_px) * 0.5
	for py in range(size_px):
		var wz: float = center_xz.y + (float(py) - half) * blocks_per_px
		for px in range(size_px):
			var wx: float = center_xz.x + (float(px) - half) * blocks_per_px
			var c: Dictionary = ctx.climate.sample_climate(wx, wz)
			var bid: int = ctx.climate.classify_biome(c)
			var col: Color = BiomeDef.get_def(bid).debug_color
			var shade: float = clampf(0.82 + float(c["cont"]) * 0.25 + float(c["pv"]) * 0.22, 0.55, 1.18)
			if float(c["river"]) > 0.55 and bid != BiomeDef.OCEAN_RIVER:
				col = Color(0.18, 0.64, 0.90)
			else:
				col = Color(clampf(col.r * shade, 0.0, 1.0), clampf(col.g * shade, 0.0, 1.0), clampf(col.b * shade, 0.0, 1.0))
			img.set_pixel(px, py, col)

	var mid: int = size_px / 2
	for d in range(-4, 5):
		if mid + d >= 0 and mid + d < size_px:
			img.set_pixel(mid + d, mid, Color(1.0, 0.85, 0.22))
			img.set_pixel(mid, mid + d, Color(1.0, 0.85, 0.22))
	return img
