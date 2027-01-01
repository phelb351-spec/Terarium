class_name HytaleAvatar
extends Node3D

# =========================================================================
# TERARIUM — OFFICIAL 1:1 HYTALE PLAYER CHARACTER MODEL & RIG (64px/block!)
# Built strictly to Hypixel Studios' official Hytale player dimensions
# (from JannisX11/hytale-blockbench-plugin src/references/player.json &
# "An Introduction to Making Models for Hytale"):
#   - Scale: 64 px = 1.0 block | Total Height: 121 px (~1.89 blocks)
#   - Head:      30 x 28 x 28 px  (0.469 x 0.438 x 0.438)
#   - Neck:      15 x 18 x 11 px  (0.234 x 0.281 x 0.172)
#   - Chest:     27.4 x 21.6 x 19 (0.429 x 0.337 x 0.297)
#   - Belly:     26 x 16 x 18 px  (0.406 x 0.250 x 0.281)
#   - Pelvis:    25.5 x 11.8 x 17.6 (0.398 x 0.184 x 0.276)
#   - Upper Arm: 7.8 x 20 x 12 px (0.123 x 0.313 x 0.188)
#   - Forearm:   8 x 16 x 12 px   (0.125 x 0.250 x 0.188)
#   - Hand:      10 x 12 x 14 px  (0.156 x 0.188 x 0.219 — chunky Hytale hands!)
#   - Thigh:     9.8 x 20 x 12 px (0.153 x 0.313 x 0.188)
#   - Calf:      10 x 24 x 12 px  (0.156 x 0.375 x 0.188)
#   - Foot:      13.3 x 7.6 x 19  (0.208 x 0.119 x 0.297 — forward-extending!)
# Strictly 6-sided cubes & 2-sided quads per official Hytale Model Maker spec!
# =========================================================================

const INV_GRID := 0.25 # 4x4 grid of 128x128 tiles in 512x512 avatar_sheet.png
const PX := 1.0 / 64.0 # Official Hytale character scale: 64px = 1.0 block!

var config: Dictionary = {}
var is_ui_preview := false

var _mat_solid: ShaderMaterial
var _mat_cutout: ShaderMaterial
var _mat_tools: ShaderMaterial
var _mat_occ: ShaderMaterial

var body_root: Node3D
var pelvis: Node3D
var torso: Node3D
var head: Node3D
var face_open_mi: MeshInstance3D
var face_blink_mi: MeshInstance3D
var face_iris_mi: MeshInstance3D
var arm_l: Node3D
var forearm_l: Node3D
var arm_r: Node3D
var forearm_r: Node3D
var hand_socket: Node3D
var leg_l: Node3D
var shin_l: Node3D
var leg_r: Node3D
var shin_r: Node3D
var cape_pivot: Node3D

var _blink_timer := 4.4
var _blink_dur := 0.0
var _anim_t := 0.0
var _attack_t := 0.0
var _attack_dur := 0.30
var _attack_combo := 0 # 1=LeftSwing, 2=RightSwing, 3=OverheadChop, 4=ChargedThrust, 5=MineSwing
var _is_blocking := false
var _hit_flash_t := 0.0
var _emote_t := 0.0
var _equipped_mesh_id := ""
var _slash_arc_mi: MeshInstance3D
var _slash_arc_mat: StandardMaterial3D

func _ready() -> void:
	_ensure_materials()
	if config.is_empty():
		config = GameData.default_avatar()
	rebuild(config)

func _ensure_materials() -> void:
	if _mat_solid != null:
		return
	var tex := load("res://assets/textures/avatar_sheet.png")
	_mat_solid = ShaderMaterial.new()
	_mat_solid.shader = load("res://shaders/hytale_avatar.gdshader")
	_mat_solid.set_shader_parameter("avatar_tex", tex)
	_mat_solid.set_shader_parameter("alpha_cutout", 0.0)
	_mat_solid.set_shader_parameter("preview_lit", 1.0 if is_ui_preview else 0.0)

	_mat_cutout = ShaderMaterial.new()
	_mat_cutout.shader = load("res://shaders/hytale_avatar.gdshader")
	_mat_cutout.set_shader_parameter("avatar_tex", tex)
	_mat_cutout.set_shader_parameter("alpha_cutout", 1.0)
	_mat_cutout.set_shader_parameter("preview_lit", 1.0 if is_ui_preview else 0.0)

	_mat_tools = ShaderMaterial.new()
	_mat_tools.shader = load("res://shaders/hytale_avatar.gdshader")
	_mat_tools.set_shader_parameter("avatar_tex", load("res://assets/textures/tools_3d_sheet.png"))
	_mat_tools.set_shader_parameter("alpha_cutout", 0.0)
	_mat_tools.set_shader_parameter("preview_lit", 1.0 if is_ui_preview else 0.0)

	_mat_occ = ShaderMaterial.new()
	_mat_occ.shader = load("res://shaders/depth_occluder.gdshader")

static func _tile_uv(col: int, row: int) -> Rect2:
	var pad := 1.0 / 512.0
	return Rect2(
		Vector2(float(col) * INV_GRID + pad, float(row) * INV_GRID + pad),
		Vector2(INV_GRID - pad * 2.0, INV_GRID - pad * 2.0)
	)

static func _emit_quad(st: SurfaceTool, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, n: Vector3, u0: float, v0: float, u1: float, v1: float, cb: Color, ct: Color) -> void:
	st.set_normal(n)
	if (p1 - p0).cross(p2 - p0).dot(n) <= 0.0:
		st.set_color(cb); st.set_uv(Vector2(u0, v1)); st.add_vertex(p0)
		st.set_color(cb); st.set_uv(Vector2(u1, v1)); st.add_vertex(p1)
		st.set_color(ct); st.set_uv(Vector2(u1, v0)); st.add_vertex(p2)
		st.set_color(cb); st.set_uv(Vector2(u0, v1)); st.add_vertex(p0)
		st.set_color(ct); st.set_uv(Vector2(u1, v0)); st.add_vertex(p2)
		st.set_color(ct); st.set_uv(Vector2(u0, v0)); st.add_vertex(p3)
	else:
		st.set_color(cb); st.set_uv(Vector2(u0, v1)); st.add_vertex(p0)
		st.set_color(ct); st.set_uv(Vector2(u1, v0)); st.add_vertex(p2)
		st.set_color(cb); st.set_uv(Vector2(u1, v1)); st.add_vertex(p1)
		st.set_color(cb); st.set_uv(Vector2(u0, v1)); st.add_vertex(p0)
		st.set_color(ct); st.set_uv(Vector2(u0, v0)); st.add_vertex(p3)
		st.set_color(ct); st.set_uv(Vector2(u1, v0)); st.add_vertex(p2)

static func _add_rot_box(st: SurfaceTool, center: Vector3, size: Vector3, rot_rad: Vector3, tile_col: int, tile_row: int, tint := Color.WHITE, ao_bot := 0.80, ao_top := 1.0) -> void:
	var b := Basis.from_euler(rot_rad)
	var r := _tile_uv(tile_col, tile_row)
	var u0 := r.position.x; var v0 := r.position.y
	var u1 := r.end.x;      var v1 := r.end.y
	var hx := size.x * 0.5; var hy := size.y * 0.5; var hz := size.z * 0.5
	var faces := [
		[Vector3.UP,      Vector3(-hx,  hy, -hz), Vector3( hx,  hy, -hz), Vector3( hx,  hy,  hz), Vector3(-hx,  hy,  hz), ao_top, ao_top],
		[Vector3.DOWN,    Vector3(-hx, -hy,  hz), Vector3( hx, -hy,  hz), Vector3( hx, -hy, -hz), Vector3(-hx, -hy, -hz), ao_bot, ao_bot],
		[Vector3.BACK,    Vector3(-hx, -hy,  hz), Vector3( hx, -hy,  hz), Vector3( hx,  hy,  hz), Vector3(-hx,  hy,  hz), ao_bot, ao_top],
		[Vector3.FORWARD, Vector3( hx, -hy, -hz), Vector3(-hx, -hy, -hz), Vector3(-hx,  hy, -hz), Vector3( hx,  hy, -hz), ao_bot, ao_top],
		[Vector3.RIGHT,   Vector3( hx, -hy,  hz), Vector3( hx, -hy, -hz), Vector3( hx,  hy, -hz), Vector3( hx,  hy,  hz), ao_bot, ao_top],
		[Vector3.LEFT,    Vector3(-hx, -hy, -hz), Vector3(-hx, -hy,  hz), Vector3(-hx,  hy,  hz), Vector3(-hx,  hy, -hz), ao_bot, ao_top],
	]
	for f in faces:
		var n: Vector3 = (b * (f[0] as Vector3)).normalized()
		var cb := Color(tint.r, tint.g, tint.b, float(f[5]))
		var ct := Color(tint.r, tint.g, tint.b, float(f[6]))
		_emit_quad(st, center + b * (f[1] as Vector3), center + b * (f[2] as Vector3), center + b * (f[3] as Vector3), center + b * (f[4] as Vector3), n, u0, v0, u1, v1, cb, ct)

static func _add_box(st: SurfaceTool, center: Vector3, size: Vector3, tile_col: int, tile_row: int, tint := Color.WHITE, ao_bot := 0.80, ao_top := 1.0) -> void:
	_add_rot_box(st, center, size, Vector3.ZERO, tile_col, tile_row, tint, ao_bot, ao_top)

static func _add_front_quad(st: SurfaceTool, center: Vector3, size_xy: Vector2, tile_col: int, tile_row: int, tint := Color.WHITE) -> void:
	var r := _tile_uv(tile_col, tile_row)
	var hx := size_xy.x * 0.5; var hy := size_xy.y * 0.5
	var c := Color(tint.r, tint.g, tint.b, 1.0)
	_emit_quad(
		st,
		center + Vector3(-hx, -hy, 0.0),
		center + Vector3( hx, -hy, 0.0),
		center + Vector3( hx,  hy, 0.0),
		center + Vector3(-hx,  hy, 0.0),
		Vector3.BACK, r.position.x, r.position.y, r.end.x, r.end.y, c, c
	)

func _make_mi(parent: Node3D, mesh: ArrayMesh, mat: Material, node_name: String, add_occluder := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.material_override = mat
	mi.layers = 1
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if is_ui_preview else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(mi)
	if add_occluder and not is_ui_preview:
		var occ := MeshInstance3D.new()
		occ.name = node_name + "_Occ"
		occ.mesh = mesh
		occ.material_override = _mat_occ
		occ.layers = 4
		occ.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(occ)
	return mi

func _c(pal: Array[Color], idx: int) -> Color:
	return pal[posmod(idx, pal.size())]

func rebuild(cfg: Dictionary) -> void:
	config = cfg.duplicate(true)
	_ensure_materials()
	# Always start with bright open eyes after rebuild!
	_blink_timer = 4.4
	_blink_dur = 0.0
	for ch in get_children():
		ch.queue_free()

	var skin_col := _c(GameData.PALETTE_SKIN, int(cfg.get("skin_idx", 1)))
	var hair_col := _c(GameData.PALETTE_COLORS, int(cfg.get("hair_color", 2)))
	var eye_col  := _c(GameData.PALETTE_EYES, int(cfg.get("eye_color", 0)))
	var top_col  := _c(GameData.PALETTE_COLORS, int(cfg.get("top_color", 3)))
	var pant_col := _c(GameData.PALETTE_COLORS, int(cfg.get("pants_color", 1)))
	var boot_col := _c(GameData.PALETTE_COLORS, int(cfg.get("boot_color", 0)))
	var hat_col  := _c(GameData.PALETTE_COLORS, int(cfg.get("hat_color", 3)))
	var acc_col  := _c(GameData.PALETTE_COLORS, int(cfg.get("acc_color", 5)))

	var hair_style  := int(cfg.get("hair_style", 0))
	var beard_style := int(cfg.get("beard_style", 0))
	var top_style   := int(cfg.get("top_style", 0))
	var pants_style := int(cfg.get("pants_style", 0))
	var boot_style  := int(cfg.get("boot_style", 0))
	var hat_style   := int(cfg.get("hat_style", 0))
	var acc_style   := int(cfg.get("acc_style", 0))
	var h_scale     := clampf(float(cfg.get("height_scale", 1.0)), 0.94, 1.06)

	body_root = Node3D.new()
	body_root.name = "AvatarRoot"
	body_root.scale = Vector3(1.0, h_scale, 1.0)
	add_child(body_root)

	# Official Hytale Pelvis pivot at Y = 49px (0.766 blocks — long heroic Hytale legs!)
	pelvis = Node3D.new()
	pelvis.name = "Pelvis"
	pelvis.position = Vector3(0.0, 49.0 * PX, 0.0)
	body_root.add_child(pelvis)

	# --- 1. OFFICIAL 3-SEGMENT HYTALE TORSO (Pelvis -> Belly -> Chest, 25.5->26->27.4w x 19d!) ---
	torso = Node3D.new()
	torso.name = "Torso"
	torso.position = Vector3(0.0, 0.0, 0.0)
	pelvis.add_child(torso)

	var st_torso := SurfaceTool.new(); st_torso.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top_tile_col := 1
	var top_tile_row := 1
	var eff_top_col := top_col

	# Pelvis base block: 25.48 x 11.8 x 17.64 px (Y = 45..56.8 -> local Y = 2.0px)
	_add_box(st_torso, Vector3(0.0, 2.0 * PX, 0.0), Vector3(25.48 * PX, 11.8 * PX, 17.64 * PX), 0, 2, pant_col.darkened(0.08), 0.78, 0.96)

	if top_style == 0:
		# Exact boy in barkkt.jpg: dark cyan-skull tee + 3D open burnt-orange plaid flannel!
		top_tile_col = 1; top_tile_row = 1
		# Belly (26x16x18) + Chest (27.4x21.6x19) combined smoothly for clean graphic tee print
		_add_box(st_torso, Vector3(0.0, 23.0 * PX, 0.0), Vector3(26.2 * PX, 35.5 * PX, 18.4 * PX), 1, 3, Color.WHITE, 0.80, 1.0)
		# Open flannel jacket outer shell (back, left side, right side, open front panels!)
		_add_box(st_torso, Vector3(0.0, 23.0 * PX, -9.8 * PX), Vector3(29.8 * PX, 36.2 * PX, 2.4 * PX), 1, 1, top_col, 0.80, 1.0)
		_add_box(st_torso, Vector3(-13.8 * PX, 23.0 * PX, 0.0), Vector3(2.4 * PX, 36.2 * PX, 21.0 * PX), 1, 1, top_col, 0.80, 1.0)
		_add_box(st_torso, Vector3( 13.8 * PX, 23.0 * PX, 0.0), Vector3(2.4 * PX, 36.2 * PX, 21.0 * PX), 1, 1, top_col, 0.80, 1.0)
		# Open front flannel lapels leaving center cyan skull completely clear!
		_add_box(st_torso, Vector3(-9.6 * PX, 23.0 * PX, 9.8 * PX), Vector3(10.0 * PX, 36.2 * PX, 2.2 * PX), 1, 1, top_col.lightened(0.05), 0.84, 1.0)
		_add_box(st_torso, Vector3( 9.6 * PX, 23.0 * PX, 9.8 * PX), Vector3(10.0 * PX, 36.2 * PX, 2.2 * PX), 1, 1, top_col.lightened(0.05), 0.84, 1.0)
		# Subtle flannel collar around neck
		_add_box(st_torso, Vector3(0.0, 41.2 * PX, -2.5 * PX), Vector3(26.0 * PX, 3.2 * PX, 14.0 * PX), 1, 1, top_col.darkened(0.10), 0.86, 1.0)
		# 3 crisp silver shirt buttons along right lapel edge (exact barkkt.jpg!)
		for by_px in [33.0, 23.0, 13.0]:
			_add_box(st_torso, Vector3(5.0 * PX, by_px * PX, 11.1 * PX), Vector3(1.5 * PX, 1.5 * PX, 0.9 * PX), 0, 0, Color(0.96, 0.97, 1.0), 0.95, 1.0)
	elif top_style == 1:
		# Exact girl in barkkt.jpg: peasant blouse (Chest) + laced leather bodice/corset (Belly + lower Chest)!
		top_tile_col = 2; top_tile_row = 1
		_add_box(st_torso, Vector3(0.0, 30.0 * PX, 0.0), Vector3(27.4 * PX, 21.6 * PX, 19.0 * PX), 2, 1, top_col, 0.82, 1.0)
		_add_box(st_torso, Vector3(0.0, 15.0 * PX, 0.0), Vector3(26.0 * PX, 16.0 * PX, 18.0 * PX), 2, 1, top_col, 0.80, 0.98)
		# Fitted dark-brown laced leather corset hugging torso
		_add_box(st_torso, Vector3(0.0, 20.5 * PX, 0.3 * PX), Vector3(28.4 * PX, 25.0 * PX, 20.2 * PX), 2, 3, Color(0.45, 0.30, 0.20), 0.78, 1.0)
	elif top_style == 2:
		# Royal Silver-Shouldered Mage Robe (middle of barkkt.jpg!)
		top_tile_col = 3; top_tile_row = 1
		_add_box(st_torso, Vector3(0.0, 30.0 * PX, 0.0), Vector3(27.8 * PX, 22.0 * PX, 19.4 * PX), 3, 1, top_col, 0.80, 1.0)
		_add_box(st_torso, Vector3(0.0, 14.5 * PX, 0.0), Vector3(26.4 * PX, 16.5 * PX, 18.4 * PX), 3, 1, top_col, 0.80, 0.98)
		_add_rot_box(st_torso, Vector3(-13.0 * PX, 39.5 * PX, 0.0), Vector3(13.0 * PX, 6.0 * PX, 22.0 * PX), Vector3(0.0, 0.0, 0.16), 2, 3, Color(0.92, 0.96, 1.0), 0.86, 1.0)
		_add_rot_box(st_torso, Vector3( 13.0 * PX, 39.5 * PX, 0.0), Vector3(13.0 * PX, 6.0 * PX, 22.0 * PX), Vector3(0.0, 0.0, -0.16), 2, 3, Color(0.92, 0.96, 1.0), 0.86, 1.0)
		_add_rot_box(st_torso, Vector3(-7.5 * PX, -9.0 * PX, 9.2 * PX), Vector3(12.0 * PX, 22.0 * PX, 2.5 * PX), Vector3(-0.08, 0.0, 0.08), 3, 1, top_col, 0.78, 0.98)
		_add_rot_box(st_torso, Vector3( 7.5 * PX, -9.0 * PX, 9.2 * PX), Vector3(12.0 * PX, 22.0 * PX, 2.5 * PX), Vector3(-0.08, 0.0, -0.08), 3, 1, top_col, 0.78, 0.98)
	else:
		# Belted Leather Trench / Iron Cuirass (far-right of barkkt.jpg!)
		top_tile_col = 2; top_tile_row = 3
		eff_top_col = Color.WHITE
		_add_box(st_torso, Vector3(0.0, 23.0 * PX, 0.0), Vector3(28.4 * PX, 36.0 * PX, 20.0 * PX), 2, 3, Color.WHITE, 0.80, 1.0)
		_add_rot_box(st_torso, Vector3(-16.5 * PX, 37.0 * PX, 0.0), Vector3(10.0 * PX, 8.0 * PX, 20.0 * PX), Vector3(0.0, 0.0, 0.18), 2, 3, Color.WHITE, 0.84, 1.0)
		_add_rot_box(st_torso, Vector3( 16.5 * PX, 37.0 * PX, 0.0), Vector3(10.0 * PX, 8.0 * PX, 20.0 * PX), Vector3(0.0, 0.0, -0.18), 2, 3, Color.WHITE, 0.84, 1.0)

	# Draped Crimson Neck Scarf (acc_style == 2, exact layered scarf on girl in barkkt.jpg!)
	if acc_style == 2:
		_add_rot_box(st_torso, Vector3(0.0, 40.5 * PX, 0.8 * PX), Vector3(29.5 * PX, 9.0 * PX, 22.5 * PX), Vector3(0.06, 0.0, 0.0), 3, 2, acc_col, 0.84, 1.0)
		_add_rot_box(st_torso, Vector3(0.0, 32.5 * PX, 9.8 * PX), Vector3(21.0 * PX, 11.0 * PX, 4.0 * PX), Vector3(-0.14, 0.0, 0.0), 3, 2, acc_col.darkened(0.05), 0.82, 1.0)
		_add_rot_box(st_torso, Vector3(4.5 * PX, 23.0 * PX, 10.8 * PX), Vector3(8.5 * PX, 13.0 * PX, 3.0 * PX), Vector3(-0.10, 0.0, -0.12), 3, 2, acc_col.darkened(0.10), 0.78, 0.98)

	# Layered Asymmetrical Wrap-Skirt with Right Slit (exact girl in barkkt.jpg!)
	if pants_style == 2:
		var sk_c := pant_col.darkened(0.06)
		_add_box(st_torso, Vector3(0.0, -5.0 * PX, 0.0), Vector3(30.5 * PX, 16.0 * PX, 21.0 * PX), 0, 2, sk_c, 0.80, 1.0)
		# Long left+center sweeping wrap panel + shorter right panel revealing cream underskirt
		_add_rot_box(st_torso, Vector3(-3.0 * PX, -19.0 * PX, 0.4 * PX), Vector3(24.5 * PX, 21.5 * PX, 21.4 * PX), Vector3(0.0, 0.0, 0.025), 0, 2, sk_c.lightened(0.04), 0.76, 0.98)
		_add_rot_box(st_torso, Vector3(10.2 * PX, -15.0 * PX, -0.6 * PX), Vector3(10.5 * PX, 16.0 * PX, 20.2 * PX), Vector3(0.0, 0.0, -0.03), 0, 2, sk_c, 0.76, 0.98)
		_add_box(st_torso, Vector3(8.2 * PX, -21.0 * PX, 0.5 * PX), Vector3(9.4 * PX, 17.5 * PX, 17.8 * PX), 2, 2, Color(0.88, 0.82, 0.72), 0.80, 0.98)

	_make_mi(torso, st_torso.commit(), _mat_solid, "TorsoMesh")

	# --- 2. BACK ATTACHMENT / FLOWING CAPE (acc_style == 3 or 4) ---
	cape_pivot = Node3D.new()
	cape_pivot.name = "CapePivot"
	cape_pivot.position = Vector3(0.0, 39.0 * PX, -10.0 * PX)
	torso.add_child(cape_pivot)
	if acc_style == 3 or acc_style == 4:
		var st_cape := SurfaceTool.new(); st_cape.begin(Mesh.PRIMITIVE_TRIANGLES)
		var c_len := 54.0 * PX if acc_style == 4 else 44.0 * PX
		_add_rot_box(st_cape, Vector3(0.0, -c_len * 0.5, -2.0 * PX), Vector3(29.0 * PX, c_len, 2.2 * PX), Vector3(0.10, 0.0, 0.0), 0, 3, acc_col, 0.76, 1.0)
		if acc_style == 4:
			_add_box(st_cape, Vector3(0.0, -1.5 * PX, 0.0), Vector3(33.0 * PX, 8.0 * PX, 10.0 * PX), 3, 2, Color(0.95, 0.92, 0.86), 0.84, 1.0)
		_make_mi(cape_pivot, st_cape.commit(), _mat_solid, "CapeMesh", false)

	# --- 3. OFFICIAL HYTALE HEAD (30 x 28 x 28 px!) + NECK (15 x 18 x 11 px!) ---
	head = Node3D.new()
	head.name = "Head"
	# Head bottom at Y = 93px -> local to pelvis (49px) = +44px!
	head.position = Vector3(0.0, 44.0 * PX, 0.0)
	torso.add_child(head)

	var st_head := SurfaceTool.new(); st_head.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Neck: 15 x 18 x 11 px overlapping chest & head cleanly!
	_add_box(st_head, Vector3(0.0, 1.0 * PX, 0.0), Vector3(15.0 * PX, 14.0 * PX, 11.0 * PX), 0, 0, skin_col.darkened(0.08), 0.76, 0.92)
	# Official Head box: 30 x 28 x 28 px (center at local Y = +14px -> top at 121px = 1.89 blocks!)
	_add_box(st_head, Vector3(0.0, 14.0 * PX, 0.0), Vector3(30.0 * PX, 28.0 * PX, 28.0 * PX), 0, 0, skin_col, 0.88, 1.0)
	# Official modular Ear attachments on sides (subtle angled cubes)
	_add_rot_box(st_head, Vector3(-15.8 * PX, 12.0 * PX, -1.0 * PX), Vector3(2.8 * PX, 6.2 * PX, 5.0 * PX), Vector3(0.0, 0.22, -0.08), 0, 0, skin_col.darkened(0.05), 0.82, 0.96)
	_add_rot_box(st_head, Vector3( 15.8 * PX, 12.0 * PX, -1.0 * PX), Vector3(2.8 * PX, 6.2 * PX, 5.0 * PX), Vector3(0.0, -0.22, 0.08), 0, 0, skin_col.darkened(0.05), 0.82, 0.96)

	_build_hair_geometry(st_head, hair_style, hair_col, hat_style != 0)
	_build_beard_geometry(st_head, beard_style, hair_col)
	_build_hat_geometry(st_head, hat_style, hat_col)
	if acc_style == 1: # Round Glasses (barkkt.jpg top-left!)
		_add_box(st_head, Vector3(-7.0 * PX, 12.5 * PX, 14.8 * PX), Vector3(9.2 * PX, 7.8 * PX, 1.4 * PX), 3, 3, Color(0.28, 0.36, 0.56), 0.9, 1.0)
		_add_box(st_head, Vector3( 7.0 * PX, 12.5 * PX, 14.8 * PX), Vector3(9.2 * PX, 7.8 * PX, 1.4 * PX), 3, 3, Color(0.28, 0.36, 0.56), 0.9, 1.0)
		_add_box(st_head, Vector3( 0.0, 13.0 * PX, 14.8 * PX), Vector3(4.5 * PX, 1.5 * PX, 1.4 * PX), 3, 3, Color(0.28, 0.36, 0.56), 0.9, 1.0)

	_make_mi(head, st_head.commit(), _mat_solid, "HeadMesh")

	# Expressive 128px Face Overlay (1,0), Luminous Iris (3,0), Blink (2,0) on front of 30x28 head!
	var st_fo := SurfaceTool.new(); st_fo.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_front_quad(st_fo, Vector3(0.0, 13.5 * PX, 14.25 * PX), Vector2(28.8 * PX, 26.8 * PX), 1, 0, Color.WHITE)
	face_open_mi = _make_mi(head, st_fo.commit(), _mat_cutout, "FaceOpen", false)
	face_open_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var st_ir := SurfaceTool.new(); st_ir.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_front_quad(st_ir, Vector3(0.0, 13.5 * PX, 14.42 * PX), Vector2(28.8 * PX, 26.8 * PX), 3, 0, eye_col)
	face_iris_mi = _make_mi(head, st_ir.commit(), _mat_cutout, "FaceIris", false)
	face_iris_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var st_fb := SurfaceTool.new(); st_fb.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_front_quad(st_fb, Vector3(0.0, 13.5 * PX, 14.35 * PX), Vector2(28.8 * PX, 26.8 * PX), 2, 0, Color.WHITE)
	face_blink_mi = _make_mi(head, st_fb.commit(), _mat_cutout, "FaceBlink", false)
	face_blink_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	face_blink_mi.visible = false

	# --- 4. ARTICULATED HYTALE ARMS (Shoulder -> Upper Arm -> Elbow -> Forearm -> Chunky Hand!) ---
	arm_l = Node3D.new(); arm_l.name = "ArmL"; arm_l.position = Vector3(-18.2 * PX, 37.5 * PX, 0.0); torso.add_child(arm_l)
	arm_r = Node3D.new(); arm_r.name = "ArmR"; arm_r.position = Vector3( 18.2 * PX, 37.5 * PX, 0.0); torso.add_child(arm_r)
	forearm_l = Node3D.new(); forearm_l.name = "ForearmL"; forearm_l.position = Vector3(0.0, -18.0 * PX, 0.0); arm_l.add_child(forearm_l)
	forearm_r = Node3D.new(); forearm_r.name = "ForearmR"; forearm_r.position = Vector3(0.0, -18.0 * PX, 0.0); arm_r.add_child(forearm_r)

	for arm_cfg in [[arm_l, forearm_l, "ArmL"], [arm_r, forearm_r, "ArmR"]]:
		var up_node: Node3D = arm_cfg[0]
		var lo_node: Node3D = arm_cfg[1]
		var aname: String = String(arm_cfg[2])
		var st_ua := SurfaceTool.new(); st_ua.begin(Mesh.PRIMITIVE_TRIANGLES)
		var slv_up_h := 16.0 if top_style == 1 else 20.0
		_add_box(st_ua, Vector3(0.0, -slv_up_h * 0.5 * PX, 0.0), Vector3(10.0 * PX, slv_up_h * PX, 14.0 * PX), top_tile_col, top_tile_row, eff_top_col, 0.80, 1.0)
		if top_style == 1:
			_add_box(st_ua, Vector3(0.0, -17.5 * PX, 0.0), Vector3(8.2 * PX, 4.0 * PX, 12.2 * PX), 0, 0, skin_col.darkened(0.03), 0.84, 0.98)
		_make_mi(up_node, st_ua.commit(), _mat_solid, aname + "UpperMesh")

		var st_fa := SurfaceTool.new(); st_fa.begin(Mesh.PRIMITIVE_TRIANGLES)
		if top_style != 1:
			_add_box(st_fa, Vector3(0.0, -2.5 * PX, 0.0), Vector3(10.0 * PX, 6.2 * PX, 14.0 * PX), top_tile_col, top_tile_row, eff_top_col, 0.80, 1.0)
			if top_style == 0:
				_add_box(st_fa, Vector3(0.0, -6.8 * PX, 0.0), Vector3(10.6 * PX, 3.0 * PX, 14.6 * PX), 1, 1, eff_top_col.lightened(0.10), 0.84, 1.0)
			_add_box(st_fa, Vector3(0.0, -12.0 * PX, 0.0), Vector3(8.0 * PX, 10.5 * PX, 12.0 * PX), 0, 0, skin_col.darkened(0.03), 0.84, 0.98)
		else:
			_add_box(st_fa, Vector3(0.0, -8.0 * PX, 0.0), Vector3(8.0 * PX, 18.0 * PX, 12.0 * PX), 0, 0, skin_col.darkened(0.03), 0.84, 0.98)
		# ICONIC CHUNKY HYTALE HAND (attached cleanly to forearm!)
		_add_box(st_fa, Vector3(0.0, -21.5 * PX, 0.8 * PX), Vector3(10.0 * PX, 11.5 * PX, 13.8 * PX), 0, 0, skin_col, 0.86, 1.0)
		_make_mi(lo_node, st_fa.commit(), _mat_solid, aname + "ForearmMesh")

	hand_socket = Node3D.new()
	hand_socket.name = "HandSocket"
	hand_socket.position = Vector3(0.0, -22.5 * PX, 1.5 * PX)
	forearm_r.add_child(hand_socket)

	# --- 5. ARTICULATED HYTALE LEGS (Hip -> Thigh -> Knee -> Calf -> Chunky Boot/Foot!) ---
	leg_l = Node3D.new(); leg_l.name = "LegL"; leg_l.position = Vector3(-6.8 * PX, 0.0, 0.0); leg_l.rotation.y =  0.038; pelvis.add_child(leg_l)
	leg_r = Node3D.new(); leg_r.name = "LegR"; leg_r.position = Vector3( 6.8 * PX, 0.0, 0.0); leg_r.rotation.y = -0.038; pelvis.add_child(leg_r)
	shin_l = Node3D.new(); shin_l.name = "ShinL"; shin_l.position = Vector3(0.0, -20.0 * PX, 0.0); leg_l.add_child(shin_l)
	shin_r = Node3D.new(); shin_r.name = "ShinR"; shin_r.position = Vector3(0.0, -20.0 * PX, 0.0); leg_r.add_child(shin_r)

	var eff_pant_col := Color.WHITE if pants_style == 3 else pant_col
	var pant_tile_col := 2 if pants_style == 3 else 0
	var pant_tile_row := 3 if pants_style == 3 else 2
	var eff_boot_col := Color(0.84, 0.89, 0.95) if boot_style == 3 else boot_col

	for leg_cfg in [[leg_l, shin_l, "LegL"], [leg_r, shin_r, "LegR"]]:
		var th_node: Node3D = leg_cfg[0]
		var sh_node: Node3D = leg_cfg[1]
		var lname: String = String(leg_cfg[2])
		var st_th := SurfaceTool.new(); st_th.begin(Mesh.PRIMITIVE_TRIANGLES)
		if pants_style == 2:
			_add_box(st_th, Vector3(0.0, -10.5 * PX, 0.0), Vector3(10.0 * PX, 21.5 * PX, 12.2 * PX), 0, 0, skin_col, 0.82, 0.96)
		else:
			_add_box(st_th, Vector3(0.0, -10.5 * PX, 0.0), Vector3(11.6 * PX, 22.0 * PX, 14.0 * PX), pant_tile_col, pant_tile_row, eff_pant_col, 0.78, 0.98)
		_make_mi(th_node, st_th.commit(), _mat_solid, lname + "ThighMesh")

		var st_sh := SurfaceTool.new(); st_sh.begin(Mesh.PRIMITIVE_TRIANGLES)
		if pants_style == 2:
			_add_box(st_sh, Vector3(0.0, -4.0 * PX, 0.0), Vector3(10.0 * PX, 10.0 * PX, 12.2 * PX), 0, 0, skin_col, 0.82, 0.96)
		else:
			_add_box(st_sh, Vector3(0.0, -4.0 * PX, 0.0), Vector3(11.6 * PX, 10.0 * PX, 14.0 * PX), pant_tile_col, pant_tile_row, eff_pant_col, 0.78, 0.98)
		# Chunky Hytale Cuffed Leather Boot wrapping lower Calf + forward-extending Foot!
		_add_box(st_sh, Vector3(0.0, -8.0 * PX, 0.4 * PX), Vector3(14.4 * PX, 6.2 * PX, 16.4 * PX), 1, 2, eff_boot_col.lightened(0.09), 0.80, 1.0)
		_add_box(st_sh, Vector3(0.0, -17.5 * PX, 0.8 * PX), Vector3(13.4 * PX, 14.5 * PX, 15.6 * PX), 1, 2, eff_boot_col, 0.74, 0.98)
		_add_box(st_sh, Vector3(0.0, -25.0 * PX, 3.0 * PX), Vector3(13.8 * PX, 8.2 * PX, 19.6 * PX), 1, 2, eff_boot_col.darkened(0.04), 0.72, 0.96)
		_make_mi(sh_node, st_sh.commit(), _mat_solid, lname + "ShinMesh")

func _build_hair_geometry(st: SurfaceTool, style: int, col: Color, wearing_hat: bool) -> void:
	# Official Hytale cube-layered hair (strictly 6-sided cubes, NO skewed spikes!)
	var top_h := 4.5 if wearing_hat else 7.2
	_add_box(st, Vector3(0.0, (28.0 + top_h * 0.4) * PX, -0.8 * PX), Vector3(32.5 * PX, top_h * PX, 30.8 * PX), 0, 1, col, 0.84, 1.0)
	_add_box(st, Vector3(0.0, 14.0 * PX, -14.8 * PX), Vector3(31.8 * PX, 28.0 * PX, 5.2 * PX), 0, 1, col.darkened(0.07), 0.78, 0.98)
	_add_box(st, Vector3(-15.2 * PX, 19.5 * PX, -2.0 * PX), Vector3(4.6 * PX, 16.5 * PX, 26.5 * PX), 0, 1, col, 0.82, 0.98)
	_add_box(st, Vector3( 15.2 * PX, 19.5 * PX, -2.0 * PX), Vector3(4.6 * PX, 16.5 * PX, 26.5 * PX), 0, 1, col, 0.82, 0.98)

	if style == 0: # Tousled Layered Boy Hair (EXACT boy on right of barkkt.jpg!)
		# Multi-layered angled bangs sweeping over forehead
		_add_rot_box(st, Vector3(-10.5 * PX, 25.0 * PX, 14.6 * PX), Vector3(11.0 * PX, 8.2 * PX, 4.8 * PX), Vector3(0.14, 0.0, -0.22), 0, 1, col.lightened(0.08), 0.86, 1.0)
		_add_rot_box(st, Vector3(-1.5 * PX, 25.8 * PX, 15.0 * PX), Vector3(10.5 * PX, 8.8 * PX, 5.0 * PX), Vector3(0.16, 0.0,  0.18), 0, 1, col.lightened(0.10), 0.88, 1.0)
		_add_rot_box(st, Vector3( 8.5 * PX, 25.2 * PX, 14.4 * PX), Vector3(10.0 * PX, 7.6 * PX, 4.8 * PX), Vector3(0.12, 0.0,  0.24), 0, 1, col.lightened(0.05), 0.86, 1.0)
		_add_rot_box(st, Vector3( 14.0 * PX, 23.0 * PX, 12.2 * PX), Vector3(6.5 * PX, 8.5 * PX, 4.5 * PX), Vector3(0.08, 0.0,  0.28), 0, 1, col, 0.84, 1.0)
		if not wearing_hat:
			# Layered stepping cowlick tuft on crown (barkkt.jpg right!)
			_add_rot_box(st, Vector3(-6.0 * PX, 34.0 * PX, 3.0 * PX), Vector3(10.0 * PX, 9.0 * PX, 10.0 * PX), Vector3(0.22, 0.0, -0.32), 0, 1, col.lightened(0.12), 0.90, 1.0)
			_add_rot_box(st, Vector3(-8.0 * PX, 38.5 * PX, 4.5 * PX), Vector3(5.0 * PX, 6.5 * PX, 5.5 * PX), Vector3(0.28, 0.0, -0.42), 0, 1, col.lightened(0.16), 0.92, 1.0)
			_add_rot_box(st, Vector3( 5.5 * PX, 33.5 * PX, 0.0), Vector3(11.5 * PX, 8.0 * PX, 11.0 * PX), Vector3(-0.14, 0.0, 0.26), 0, 1, col.lightened(0.08), 0.90, 1.0)
			_add_rot_box(st, Vector3( 0.0, 32.0 * PX, -9.0 * PX), Vector3(16.0 * PX, 7.5 * PX, 12.0 * PX), Vector3(-0.30, 0.0, 0.0), 0, 1, col.lightened(0.04), 0.88, 1.0)
		# Flared side ear/nape tufts
		_add_rot_box(st, Vector3(-16.5 * PX, 10.5 * PX, -7.0 * PX), Vector3(5.2 * PX, 8.8 * PX, 7.5 * PX), Vector3(0.0, 0.0, 0.30), 0, 1, col.darkened(0.04), 0.80, 0.96)
		_add_rot_box(st, Vector3( 16.5 * PX, 10.5 * PX, -7.0 * PX), Vector3(5.2 * PX, 8.8 * PX, 7.5 * PX), Vector3(0.0, 0.0, -0.30), 0, 1, col.darkened(0.04), 0.80, 0.96)

	elif style == 1: # Long Layered Hair + High Top-Knot + Gold Clips + Blue Ties (EXACT girl in barkkt.jpg!)
		_add_rot_box(st, Vector3(-8.5 * PX, 25.0 * PX, 14.5 * PX), Vector3(14.0 * PX, 7.8 * PX, 4.8 * PX), Vector3(0.14, 0.0, -0.22), 0, 1, col.lightened(0.08), 0.86, 1.0)
		_add_rot_box(st, Vector3( 8.0 * PX, 24.5 * PX, 14.5 * PX), Vector3(14.5 * PX, 8.5 * PX, 4.8 * PX), Vector3(0.14, 0.0,  0.22), 0, 1, col.lightened(0.06), 0.86, 1.0)
		# Two signature GOLD hair clips on her left bangs (exact barkkt.jpg left!)
		_add_box(st, Vector3(-10.0 * PX, 26.2 * PX, 17.2 * PX), Vector3(4.2 * PX, 1.2 * PX, 1.0 * PX), 0, 0, Color(0.96, 0.82, 0.30), 0.95, 1.0)
		_add_box(st, Vector3(-10.6 * PX, 24.2 * PX, 17.2 * PX), Vector3(3.8 * PX, 1.2 * PX, 1.0 * PX), 0, 0, Color(0.96, 0.82, 0.30), 0.95, 1.0)
		if not wearing_hat:
			# Stepped high messy ponytail/bun on upper-left crown (barkkt.jpg left!)
			_add_rot_box(st, Vector3(-4.5 * PX, 35.0 * PX, -1.5 * PX), Vector3(15.0 * PX, 11.0 * PX, 15.0 * PX), Vector3(-0.14, 0.0, -0.16), 0, 1, col.lightened(0.10), 0.88, 1.0)
			_add_rot_box(st, Vector3(-6.8 * PX, 40.5 * PX, -4.5 * PX), Vector3(9.5 * PX, 7.5 * PX, 9.5 * PX), Vector3(-0.28, 0.0, -0.22), 0, 1, col.lightened(0.14), 0.90, 1.0)
		# Cascading back hair + layered front shoulder locks with cyan ribbon ties!
		_add_rot_box(st, Vector3(0.0, -3.5 * PX, -15.5 * PX), Vector3(31.8 * PX, 34.0 * PX, 6.2 * PX), Vector3(0.08, 0.0, 0.0), 0, 1, col.darkened(0.05), 0.74, 0.98)
		_add_rot_box(st, Vector3(-16.2 * PX, 4.5 * PX, 4.5 * PX), Vector3(5.6 * PX, 27.0 * PX, 8.0 * PX), Vector3(0.06, 0.0, 0.07), 0, 1, col, 0.80, 0.98)
		_add_rot_box(st, Vector3( 16.2 * PX, 4.5 * PX, 4.5 * PX), Vector3(5.6 * PX, 27.0 * PX, 8.0 * PX), Vector3(0.06, 0.0, -0.07), 0, 1, col, 0.80, 0.98)
		for ty_px in [-1.5, -4.5]:
			_add_box(st, Vector3(-16.5 * PX, ty_px * PX, 5.0 * PX), Vector3(6.2 * PX, 1.8 * PX, 8.4 * PX), 0, 0, Color(0.24, 0.68, 0.96), 0.94, 1.0)
			_add_box(st, Vector3( 16.5 * PX, ty_px * PX, 5.0 * PX), Vector3(6.2 * PX, 1.8 * PX, 8.4 * PX), 0, 0, Color(0.24, 0.68, 0.96), 0.94, 1.0)

	elif style == 2: # High Swept Ponytail
		_add_rot_box(st, Vector3(0.0, 25.5 * PX, 14.5 * PX), Vector3(28.0 * PX, 6.8 * PX, 4.6 * PX), Vector3(0.12, 0.0, 0.0), 0, 1, col.lightened(0.06), 0.86, 1.0)
		if not wearing_hat:
			_add_rot_box(st, Vector3(0.0, 35.0 * PX, -9.0 * PX), Vector3(12.0 * PX, 9.5 * PX, 12.0 * PX), Vector3(-0.22, 0.0, 0.0), 0, 1, col.lightened(0.08), 0.88, 1.0)
			_add_rot_box(st, Vector3(0.0, 20.5 * PX, -20.5 * PX), Vector3(11.0 * PX, 29.0 * PX, 8.5 * PX), Vector3(0.24, 0.0, 0.0), 0, 1, col, 0.80, 0.98)
	elif style == 3: # Fluffy Curly Crown
		for ox in [-12.5, 0.0, 12.5]:
			for oz in [-10.0, 2.5, 11.5]:
				if not wearing_hat or oz > 6.0 or absf(ox) > 8.5:
					_add_rot_box(st, Vector3(ox * PX, (31.0 if not wearing_hat else 25.5) * PX, oz * PX), Vector3(12.0 * PX, 10.0 * PX, 11.0 * PX), Vector3(ox * 0.025, 0.2, -ox * 0.025), 0, 1, col.lightened(0.06), 0.84, 1.0)
		_add_box(st, Vector3(-16.8 * PX, 15.0 * PX, -1.0 * PX), Vector3(6.5 * PX, 20.0 * PX, 18.5 * PX), 0, 1, col, 0.80, 0.98)
		_add_box(st, Vector3( 16.8 * PX, 15.0 * PX, -1.0 * PX), Vector3(6.5 * PX, 20.0 * PX, 18.5 * PX), 0, 1, col, 0.80, 0.98)
	elif style == 4: # Clean Bob Cut
		_add_box(st, Vector3(0.0, 25.0 * PX, 14.5 * PX), Vector3(29.5 * PX, 7.0 * PX, 4.6 * PX), 0, 1, col.lightened(0.05), 0.86, 1.0)
		_add_rot_box(st, Vector3(-15.8 * PX, 12.0 * PX, -1.0 * PX), Vector3(5.8 * PX, 20.0 * PX, 24.5 * PX), Vector3(0.0, 0.0, 0.08), 0, 1, col, 0.80, 0.98)
		_add_rot_box(st, Vector3( 15.8 * PX, 12.0 * PX, -1.0 * PX), Vector3(5.8 * PX, 20.0 * PX, 24.5 * PX), Vector3(0.0, 0.0, -0.08), 0, 1, col, 0.80, 0.98)
	else: # Twin Braids
		_add_box(st, Vector3(0.0, 25.0 * PX, 14.5 * PX), Vector3(28.5 * PX, 6.8 * PX, 4.6 * PX), 0, 1, col.lightened(0.05), 0.86, 1.0)
		_add_rot_box(st, Vector3(-15.8 * PX, 2.0 * PX, 4.5 * PX), Vector3(5.6 * PX, 29.0 * PX, 5.6 * PX), Vector3(0.06, 0.0, 0.08), 0, 1, col, 0.80, 0.98)
		_add_rot_box(st, Vector3( 15.8 * PX, 2.0 * PX, 4.5 * PX), Vector3(5.6 * PX, 29.0 * PX, 5.6 * PX), Vector3(0.06, 0.0, -0.08), 0, 1, col, 0.80, 0.98)

func _build_beard_geometry(st: SurfaceTool, style: int, col: Color) -> void:
	if style == 0:
		return
	var bc := col.darkened(0.04)
	if style == 1:
		_add_box(st, Vector3(0.0, 3.5 * PX, 14.8 * PX), Vector3(11.0 * PX, 5.8 * PX, 3.0 * PX), 0, 1, bc, 0.80, 0.98)
	elif style == 2:
		_add_box(st, Vector3(0.0, 4.2 * PX, 14.8 * PX), Vector3(27.0 * PX, 8.8 * PX, 4.5 * PX), 0, 1, bc, 0.78, 0.98)
		_add_rot_box(st, Vector3(0.0, -1.5 * PX, 14.2 * PX), Vector3(19.0 * PX, 8.0 * PX, 5.0 * PX), Vector3(0.14, 0.0, 0.0), 0, 1, bc.darkened(0.06), 0.74, 0.94)
	else:
		_add_box(st, Vector3(0.0, 3.2 * PX, 14.8 * PX), Vector3(28.0 * PX, 9.5 * PX, 5.0 * PX), 0, 1, bc, 0.78, 0.98)
		_add_rot_box(st, Vector3(0.0, -5.8 * PX, 13.8 * PX), Vector3(17.0 * PX, 14.0 * PX, 5.8 * PX), Vector3(0.16, 0.0, 0.0), 0, 1, bc.darkened(0.06), 0.72, 0.94)

func _build_hat_geometry(st: SurfaceTool, style: int, col: Color) -> void:
	if style == 0:
		return
	if style == 1: # Wide-Brim Golden Straw Hat with crimson ribbon (barkkt.jpg top-left!)
		var straw_c := Color(0.98, 0.90, 0.66)
		_add_rot_box(st, Vector3(0.0, 29.0 * PX, 0.0), Vector3(52.0 * PX, 3.0 * PX, 50.0 * PX), Vector3(-0.07, 0.0, 0.0), 2, 2, straw_c, 0.82, 1.0)
		_add_rot_box(st, Vector3(0.0, 32.5 * PX, 0.0), Vector3(34.0 * PX, 4.2 * PX, 32.0 * PX), Vector3(-0.07, 0.0, 0.0), 0, 3, Color(0.76, 0.20, 0.22), 0.82, 1.0)
		_add_rot_box(st, Vector3(0.0, 38.0 * PX, 0.0), Vector3(31.5 * PX, 9.5 * PX, 29.5 * PX), Vector3(-0.07, 0.0, 0.0), 2, 2, straw_c.lightened(0.04), 0.84, 1.0)
	elif style == 2: # Chunky Ribbed Red Beanie with gold badge (barkkt.jpg right!)
		_add_rot_box(st, Vector3(0.0, 29.0 * PX, -0.5 * PX), Vector3(34.0 * PX, 6.8 * PX, 32.0 * PX), Vector3(-0.08, 0.0, 0.0), 3, 2, col.darkened(0.08), 0.82, 1.0)
		_add_rot_box(st, Vector3(0.0, 35.5 * PX, -2.0 * PX), Vector3(30.0 * PX, 8.8 * PX, 28.0 * PX), Vector3(-0.12, 0.0, 0.0), 3, 2, col, 0.86, 1.0)
		_add_box(st, Vector3(0.0, 28.5 * PX, 16.0 * PX), Vector3(5.0 * PX, 4.0 * PX, 1.4 * PX), 0, 0, Color(0.94, 0.78, 0.30), 0.94, 1.0)
	elif style == 3: # Steampunk Forehead Goggles
		_add_box(st, Vector3(0.0, 27.0 * PX, 0.0), Vector3(33.5 * PX, 6.8 * PX, 31.5 * PX), 3, 3, Color.WHITE, 0.84, 1.0)
		_add_box(st, Vector3(-7.5 * PX, 27.5 * PX, 16.2 * PX), Vector3(9.8 * PX, 8.0 * PX, 4.5 * PX), 3, 3, Color.WHITE, 0.88, 1.0)
		_add_box(st, Vector3( 7.5 * PX, 27.5 * PX, 16.2 * PX), Vector3(9.8 * PX, 8.0 * PX, 4.5 * PX), 3, 3, Color.WHITE, 0.88, 1.0)
	elif style == 4: # Crooked-Tip Fantasy Witch/Wizard Hat with red/gold buckle (barkkt.jpg!)
		_add_rot_box(st, Vector3(0.0, 29.0 * PX, 0.0), Vector3(53.0 * PX, 3.2 * PX, 51.0 * PX), Vector3(-0.08, 0.0, 0.06), 3, 2, col.darkened(0.32), 0.78, 0.96)
		_add_rot_box(st, Vector3(0.0, 33.0 * PX, 0.0), Vector3(31.5 * PX, 5.0 * PX, 30.0 * PX), Vector3(-0.08, 0.0, 0.06), 0, 3, Color(0.76, 0.18, 0.18), 0.82, 0.98)
		_add_box(st, Vector3(0.0, 33.0 * PX, 15.5 * PX), Vector3(5.6 * PX, 5.2 * PX, 1.8 * PX), 0, 0, Color(0.95, 0.80, 0.28), 0.94, 1.0)
		_add_rot_box(st, Vector3(-1.2 * PX, 41.5 * PX, -1.2 * PX), Vector3(24.0 * PX, 13.0 * PX, 23.0 * PX), Vector3(-0.16, 0.0, 0.12), 3, 2, col.darkened(0.22), 0.82, 0.98)
		_add_rot_box(st, Vector3(-5.0 * PX, 51.5 * PX, -5.5 * PX), Vector3(13.5 * PX, 12.0 * PX, 13.5 * PX), Vector3(-0.36, 0.0, 0.30), 3, 2, col.darkened(0.14), 0.86, 1.0)
	else: # Blossom Flower Crown
		_add_box(st, Vector3(0.0, 29.0 * PX, 0.0), Vector3(33.5 * PX, 4.8 * PX, 31.5 * PX), 3, 2, Color(0.32, 0.64, 0.24), 0.84, 1.0)
		for ox_px in [-12.5, -4.2, 4.2, 12.5]:
			_add_box(st, Vector3(ox_px * PX, 30.2 * PX, 16.2 * PX), Vector3(5.4 * PX, 5.4 * PX, 3.2 * PX), 0, 0, col if absf(ox_px) > 7.0 else Color(1.0, 0.88, 0.34), 0.92, 1.0)

func set_day_night_lighting(sun_tint: Color, ambient_tint: Color) -> void:
	for m in [_mat_solid, _mat_cutout, _mat_tools]:
		if m != null:
			m.set_shader_parameter("sun_tint", Vector3(sun_tint.r, sun_tint.g, sun_tint.b))
			m.set_shader_parameter("ambient_tint", Vector3(ambient_tint.r, ambient_tint.g, ambient_tint.b))

static func _add_tool_box(st: SurfaceTool, center: Vector3, size: Vector3, rot_rad: Vector3, tcol: int, trow: int, tint := Color.WHITE, ao_bot := 0.84, ao_top := 1.0) -> void:
	# 2x2 grid UVs for tools_3d_sheet.png: (0,0)=blade sheen, (1,0)=oak wood, (0,1)=leather grip, (1,1)=forged metal!
	var b := Basis.from_euler(rot_rad)
	var pad := 1.0 / 256.0
	var u0 := float(tcol) * 0.5 + pad; var v0 := float(trow) * 0.5 + pad
	var u1 := u0 + 0.5 - pad * 2.0;    var v1 := v0 + 0.5 - pad * 2.0
	var hx := size.x * 0.5; var hy := size.y * 0.5; var hz := size.z * 0.5
	var faces := [
		[Vector3.UP,      Vector3(-hx,  hy, -hz), Vector3( hx,  hy, -hz), Vector3( hx,  hy,  hz), Vector3(-hx,  hy,  hz), ao_top, ao_top],
		[Vector3.DOWN,    Vector3(-hx, -hy,  hz), Vector3( hx, -hy,  hz), Vector3( hx, -hy, -hz), Vector3(-hx, -hy, -hz), ao_bot, ao_bot],
		[Vector3.BACK,    Vector3(-hx, -hy,  hz), Vector3( hx, -hy,  hz), Vector3( hx,  hy,  hz), Vector3(-hx,  hy,  hz), ao_bot, ao_top],
		[Vector3.FORWARD, Vector3( hx, -hy, -hz), Vector3(-hx, -hy, -hz), Vector3(-hx,  hy, -hz), Vector3( hx,  hy, -hz), ao_bot, ao_top],
		[Vector3.RIGHT,   Vector3( hx, -hy,  hz), Vector3( hx, -hy, -hz), Vector3( hx,  hy, -hz), Vector3( hx,  hy,  hz), ao_bot, ao_top],
		[Vector3.LEFT,    Vector3(-hx, -hy, -hz), Vector3(-hx, -hy,  hz), Vector3(-hx,  hy,  hz), Vector3(-hx,  hy, -hz), ao_bot, ao_top],
	]
	for f in faces:
		var n: Vector3 = (b * (f[0] as Vector3)).normalized()
		var cb := Color(tint.r, tint.g, tint.b, float(f[5]))
		var ct := Color(tint.r, tint.g, tint.b, float(f[6]))
		_emit_quad(st, center + b * (f[1] as Vector3), center + b * (f[2] as Vector3), center + b * (f[3] as Vector3), center + b * (f[4] as Vector3), n, u0, v0, u1, v1, cb, ct)

func trigger_hit_flash() -> void:
	_hit_flash_t = 0.24

func set_blocking(active: bool) -> void:
	_is_blocking = active

static func _tier_color_for_item(item_id: String) -> Array:
	if item_id.ends_with("_wood"):     return [Color("#B88952"), Color("#7D552E"), 0.0]
	if item_id.ends_with("_stone"):    return [Color("#9CA4AE"), Color("#68707A"), 0.0]
	if item_id.ends_with("_copper"):   return [Color("#E28040"), Color("#98471C"), 0.0]
	if item_id.ends_with("_tin"):      return [Color("#B8B088"), Color("#7B7354"), 0.0]
	if item_id.ends_with("_iron"):     return [Color("#C2CAD2"), Color("#78828E"), 0.0]
	if item_id.ends_with("_lead"):     return [Color("#6E829A"), Color("#435163"), 0.0]
	if item_id.ends_with("_silver"):   return [Color("#E0EAF6"), Color("#9AA9BC"), 0.05]
	if item_id.ends_with("_tungsten"): return [Color("#8EBA9B"), Color("#567D62"), 0.05]
	if item_id.ends_with("_gold"):     return [Color("#F6CE4B"), Color("#B88B1E"), 0.14]
	if item_id.ends_with("_platinum"): return [Color("#CBE2FA"), Color("#86A4C8"), 0.16]
	if item_id.ends_with("_demonite"): return [Color("#8A54F2"), Color("#45218A"), 0.55]
	if item_id.ends_with("_crimtane"): return [Color("#E83C4E"), Color("#8A1826"), 0.55]
	if item_id.ends_with("_demogu"):   return [Color("#E838F4"), Color("#341E46"), 0.72]
	if item_id.ends_with("_wood"):     return [Color("#B88952"), Color("#6C4928"), 0.0]
	if item_id.ends_with("_stone"):    return [Color("#9CA4AE"), Color("#5C646E"), 0.0]
	var info: Dictionary = GameData.ITEMS.get(item_id, {})
	if info.has("col"):
		var c := Color(String(info["col"]))
		return [c, c.darkened(0.36), 0.15 if String(info.get("rarity", "")) == "epic" else 0.0]
	return [Color("#C2CAD2"), Color("#78828E"), 0.0]

static func _weapon_tier_rank(item_id: String) -> int:
	if item_id.ends_with("_wood"): return 0
	if item_id.ends_with("_stone"): return 1
	if item_id.ends_with("_copper") or item_id.ends_with("_tin"): return 2
	if item_id.ends_with("_iron") or item_id.ends_with("_lead"): return 3
	if item_id.ends_with("_silver") or item_id.ends_with("_tungsten"): return 4
	if item_id.ends_with("_gold") or item_id.ends_with("_platinum"): return 5
	if item_id.ends_with("_demonite") or item_id.ends_with("_crimtane"): return 6
	if item_id.ends_with("_demogu"): return 7
	return 2

static func build_distinct_sword_mesh(st: SurfaceTool, item_id: String, blade_c: Color, edge_c: Color, dark_c: Color, px: float) -> void:
	var rank := _weapon_tier_rank(item_id)
	var obs := Color("#2B2238")
	# Base pommel & leather grip (all swords keep handle dead-center inside fist palm!)
	_add_tool_box(st, Vector3(0.0, -9.5 * px, 0.0), Vector3(5.0 * px, 4.4 * px, 5.0 * px), Vector3.ZERO, 1, 1, dark_c, 0.85, 1.0)
	_add_tool_box(st, Vector3(0.0, -0.5 * px, 0.0), Vector3(3.6 * px, 15.0 * px, 4.0 * px), Vector3.ZERO, 0, 1, Color.WHITE, 0.82, 0.98)

	if rank == 0: # Rustic Wooden Practice Sword (shorter notched plank blade, simple wooden guard)
		_add_tool_box(st, Vector3(0.0, 8.0 * px, 0.0), Vector3(11.5 * px, 3.6 * px, 4.6 * px), Vector3.ZERO, 1, 0, dark_c, 0.84, 1.0)
		_add_tool_box(st, Vector3(0.0, 21.5 * px, 0.0), Vector3(7.4 * px, 23.5 * px, 2.4 * px), Vector3.ZERO, 1, 0, blade_c, 0.86, 1.0)
		_add_tool_box(st, Vector3(0.0, 35.5 * px, 0.0), Vector3(4.6 * px, 5.5 * px, 2.0 * px), Vector3.ZERO, 1, 0, edge_c, 0.90, 1.0)
	elif rank == 1: # Chipped Stone Cleaver (chunky beveled flint blade!)
		_add_tool_box(st, Vector3(0.0, 8.2 * px, 0.0), Vector3(12.2 * px, 4.0 * px, 5.0 * px), Vector3.ZERO, 1, 1, dark_c, 0.84, 1.0)
		_add_tool_box(st, Vector3(0.0, 22.0 * px, 0.0), Vector3(10.0 * px, 24.5 * px, 3.0 * px), Vector3.ZERO, 1, 1, blade_c, 0.86, 1.0)
		_add_tool_box(st, Vector3(0.0, 36.5 * px, 0.0), Vector3(7.0 * px, 5.8 * px, 2.4 * px), Vector3.ZERO, 1, 1, edge_c, 0.92, 1.0)
	elif rank == 2: # Copper/Tin Forged Leaf-Blade (tapered bronze silhouette!)
		_add_tool_box(st, Vector3(0.0, 8.4 * px, 0.0), Vector3(13.2 * px, 3.8 * px, 5.0 * px), Vector3.ZERO, 1, 1, dark_c, 0.86, 1.0)
		_add_tool_box(st, Vector3(0.0, 18.0 * px, 0.0), Vector3(7.6 * px, 15.5 * px, 2.2 * px), Vector3.ZERO, 0, 0, blade_c, 0.88, 1.0)
		_add_tool_box(st, Vector3(0.0, 31.0 * px, 0.0), Vector3(10.2 * px, 14.5 * px, 2.0 * px), Vector3.ZERO, 0, 0, blade_c.lightened(0.06), 0.90, 1.0)
		_add_tool_box(st, Vector3(0.0, 41.5 * px, 0.0), Vector3(6.2 * px, 7.2 * px, 1.8 * px), Vector3.ZERO, 0, 0, edge_c, 0.94, 1.0)
		_add_tool_box(st, Vector3(0.0, 46.8 * px, 0.0), Vector3(3.0 * px, 4.4 * px, 1.5 * px), Vector3.ZERO, 0, 0, edge_c, 0.98, 1.0)
	elif rank == 3 or rank == 4: # Iron/Silver Knightly Broadsword (winged crossguard + raised steel fuller!)
		var len_b := 34.0 if rank == 4 else 30.0
		_add_tool_box(st, Vector3(0.0, 8.6 * px, 0.0), Vector3(14.8 * px, 4.0 * px, 5.2 * px), Vector3.ZERO, 1, 1, dark_c.lightened(0.14), 0.86, 1.0)
		_add_tool_box(st, Vector3(-9.2 * px, 9.8 * px, 0.0), Vector3(6.8 * px, 3.2 * px, 4.4 * px), Vector3(0.0, 0.0,  0.34), 1, 1, dark_c.lightened(0.18), 0.88, 1.0)
		_add_tool_box(st, Vector3( 9.2 * px, 9.8 * px, 0.0), Vector3(6.8 * px, 3.2 * px, 4.4 * px), Vector3(0.0, 0.0, -0.34), 1, 1, dark_c.lightened(0.18), 0.88, 1.0)
		_add_tool_box(st, Vector3(0.0, (10.5 + len_b * 0.5) * px, 0.0), Vector3((8.6 if rank == 4 else 9.8) * px, len_b * px, 2.2 * px), Vector3.ZERO, 0, 0, blade_c, 0.90, 1.0)
		_add_tool_box(st, Vector3(0.0, (9.5 + len_b * 0.45) * px, 0.0), Vector3(3.2 * px, (len_b - 4.0) * px, 3.2 * px), Vector3.ZERO, 1, 1, dark_c.lightened(0.24), 0.92, 1.0)
		_add_tool_box(st, Vector3(0.0, (13.0 + len_b) * px, 0.0), Vector3(6.0 * px, 7.6 * px, 1.8 * px), Vector3.ZERO, 0, 0, edge_c, 0.95, 1.0)
		_add_tool_box(st, Vector3(0.0, (18.5 + len_b) * px, 0.0), Vector3(3.0 * px, 5.2 * px, 1.5 * px), Vector3.ZERO, 0, 0, edge_c.lightened(0.10), 0.98, 1.0)
	elif rank == 5: # Gold/Platinum Royal Greatsword (ornate swept double-wings + ruby centerpiece!)
		_add_tool_box(st, Vector3(0.0, 8.8 * px, 0.0), Vector3(17.5 * px, 4.6 * px, 5.8 * px), Vector3.ZERO, 1, 1, Color("#E8B838"), 0.90, 1.0)
		_add_tool_box(st, Vector3(-11.0 * px, 11.2 * px, 0.0), Vector3(7.6 * px, 3.8 * px, 4.6 * px), Vector3(0.0, 0.0,  0.48), 0, 0, blade_c, 0.92, 1.0)
		_add_tool_box(st, Vector3( 11.0 * px, 11.2 * px, 0.0), Vector3(7.6 * px, 3.8 * px, 4.6 * px), Vector3(0.0, 0.0, -0.48), 0, 0, blade_c, 0.92, 1.0)
		_add_tool_box(st, Vector3(0.0, 9.0 * px, 0.0), Vector3(5.2 * px, 5.2 * px, 6.6 * px), Vector3(0.0, 0.0, PI * 0.25), 0, 0, Color("#F4385A"), 0.96, 1.0)
		_add_tool_box(st, Vector3(0.0, 29.0 * px, 0.0), Vector3(10.8 * px, 36.0 * px, 2.4 * px), Vector3.ZERO, 0, 0, blade_c, 0.92, 1.0)
		_add_tool_box(st, Vector3(0.0, 27.0 * px, 0.0), Vector3(4.0 * px, 31.0 * px, 3.4 * px), Vector3.ZERO, 1, 1, edge_c, 0.95, 1.0)
		_add_tool_box(st, Vector3(0.0, 49.5 * px, 0.0), Vector3(7.2 * px, 8.2 * px, 2.0 * px), Vector3.ZERO, 0, 0, edge_c, 0.96, 1.0)
		_add_tool_box(st, Vector3(0.0, 55.5 * px, 0.0), Vector3(3.4 * px, 5.4 * px, 1.6 * px), Vector3.ZERO, 0, 0, Color.WHITE, 0.98, 1.0)
	elif rank == 6: # Demonite/Crimtane Serrated Cursed Blade (jagged saw-teeth + glowing spine!)
		_add_tool_box(st, Vector3(0.0, 8.8 * px, 0.0), Vector3(18.0 * px, 4.4 * px, 5.6 * px), Vector3.ZERO, 1, 1, obs, 0.88, 1.0)
		_add_tool_box(st, Vector3(-11.0 * px, 12.2 * px, 0.0), Vector3(6.0 * px, 8.0 * px, 4.2 * px), Vector3(0.0, 0.0, -0.45), 0, 0, blade_c, 0.94, 1.0)
		_add_tool_box(st, Vector3( 11.0 * px, 12.2 * px, 0.0), Vector3(6.0 * px, 8.0 * px, 4.2 * px), Vector3(0.0, 0.0,  0.45), 0, 0, blade_c, 0.94, 1.0)
		_add_tool_box(st, Vector3(0.0, 29.5 * px, 0.0), Vector3(10.6 * px, 38.0 * px, 2.4 * px), Vector3.ZERO, 1, 1, dark_c, 0.90, 1.0)
		_add_tool_box(st, Vector3(0.0, 29.0 * px, 0.0), Vector3(4.2 * px, 35.0 * px, 3.6 * px), Vector3.ZERO, 0, 0, blade_c, 0.98, 1.0)
		for ny in [18.0, 27.0, 36.0, 44.0]:
			_add_tool_box(st, Vector3( 6.4 * px, ny * px, 0.0), Vector3(4.0 * px, 4.0 * px, 2.0 * px), Vector3(0.0, 0.0, 0.78), 0, 0, edge_c, 0.96, 1.0)
			_add_tool_box(st, Vector3(-6.4 * px, (ny + 3.0) * px, 0.0), Vector3(4.0 * px, 4.0 * px, 2.0 * px), Vector3(0.0, 0.0, 0.78), 0, 0, edge_c, 0.96, 1.0)
		_add_tool_box(st, Vector3(0.0, 52.0 * px, 0.0), Vector3(6.8 * px, 9.0 * px, 2.0 * px), Vector3.ZERO, 0, 0, edge_c, 0.98, 1.0)
	else: # RANK 7: DEMOGU GREATSWORD (Sculpted forged amethyst-obsidian steel + beveled silver-violet edge + glowing Demogu core!)
		var dm_steel := Color("#5A4A74")
		var dm_bevel := Color("#8874A8")
		var dm_core  := Color("#D852EC")
		_add_tool_box(st, Vector3(0.0, -11.0 * px, 0.0), Vector3(6.8 * px, 6.0 * px, 6.0 * px), Vector3(0.0, 0.0, PI * 0.25), 0, 0, dm_core, 0.92, 1.0)
		_add_tool_box(st, Vector3(0.0, 9.2 * px, 0.0), Vector3(20.5 * px, 5.2 * px, 6.2 * px), Vector3.ZERO, 0, 0, dm_steel, 0.88, 1.0)
		_add_tool_box(st, Vector3(-12.6 * px, 13.5 * px, 0.0), Vector3(5.6 * px, 9.8 * px, 4.4 * px), Vector3(0.0, 0.0,  0.42), 0, 0, dm_bevel, 0.92, 1.0)
		_add_tool_box(st, Vector3( 12.6 * px, 13.5 * px, 0.0), Vector3(5.6 * px, 9.8 * px, 4.4 * px), Vector3(0.0, 0.0, -0.42), 0, 0, dm_bevel, 0.92, 1.0)
		_add_tool_box(st, Vector3(0.0, 9.5 * px, 0.0), Vector3(6.4 * px, 6.4 * px, 7.2 * px), Vector3(0.0, 0.0, PI * 0.25), 0, 0, Color("#F2A6FF"), 0.98, 1.0)
		# Heavy layered forged amethyst-obsidian broad-greatsword body + beveled steel edges + crystalline fuller!
		_add_tool_box(st, Vector3(0.0, 32.0 * px, 0.0), Vector3(13.2 * px, 41.0 * px, 2.8 * px), Vector3.ZERO, 0, 0, dm_steel, 0.88, 1.0)
		_add_tool_box(st, Vector3(0.0, 32.0 * px, 0.0), Vector3(14.8 * px, 14.0 * px, 2.0 * px), Vector3.ZERO, 0, 0, dm_bevel, 0.92, 1.0)
		_add_tool_box(st, Vector3(0.0, 31.5 * px, 0.0), Vector3(4.0 * px, 38.0 * px, 3.8 * px), Vector3.ZERO, 0, 0, dm_core, 0.96, 1.0)
		_add_tool_box(st, Vector3(0.0, 31.5 * px, 0.0), Vector3(1.8 * px, 34.0 * px, 4.4 * px), Vector3.ZERO, 0, 0, Color("#F8DCFF"), 1.0, 1.0)
		# Twin metallic amethyst-steel beveled edges + faceted greatsword point!
		_add_tool_box(st, Vector3( 7.2 * px, 42.5 * px, 0.0), Vector3(3.0 * px, 15.5 * px, 1.8 * px), Vector3(0.0, 0.0, 0.14), 0, 0, dm_bevel, 0.95, 1.0)
		_add_tool_box(st, Vector3(-7.2 * px, 42.5 * px, 0.0), Vector3(3.0 * px, 15.5 * px, 1.8 * px), Vector3(0.0, 0.0, -0.14), 0, 0, dm_bevel, 0.95, 1.0)
		_add_tool_box(st, Vector3(0.0, 55.5 * px, 0.0), Vector3(8.2 * px, 9.6 * px, 2.4 * px), Vector3.ZERO, 0, 0, dm_steel, 0.92, 1.0)
		_add_tool_box(st, Vector3(0.0, 62.0 * px, 0.0), Vector3(4.0 * px, 6.8 * px, 2.0 * px), Vector3.ZERO, 0, 0, Color("#E4A8FF"), 0.98, 1.0)

static func build_distinct_pickaxe_mesh(st: SurfaceTool, item_id: String, blade_c: Color, edge_c: Color, dark_c: Color, px: float) -> void:
	var rank := _weapon_tier_rank(item_id)
	var obs := Color("#2B2238")
	var shaft_c := obs if rank >= 6 else Color.WHITE
	_add_tool_box(st, Vector3(0.0, 14.0 * px, 0.0), Vector3(3.8 * px, 46.0 * px, 4.2 * px), Vector3.ZERO, 1, 0 if rank < 6 else 1, shaft_c, 0.84, 1.0)
	_add_tool_box(st, Vector3(0.0, -1.0 * px, 0.0), Vector3(4.5 * px, 11.0 * px, 4.8 * px), Vector3.ZERO, 0, 1, Color.WHITE, 0.82, 0.98)
	_add_tool_box(st, Vector3(0.0, 35.5 * px, 0.0), Vector3((9.2 if rank >= 6 else 7.6) * px, 8.8 * px, 8.2 * px), Vector3.ZERO, 1, 1, obs if rank == 7 else dark_c.lightened(0.10), 0.86, 1.0)
	if rank == 7: # DEMOGU PICKAXE (Photo 11 — sweeping scythe-curved neon-magenta crystal blades + glowing core!)
		_add_tool_box(st, Vector3(0.0, 35.5 * px, 0.0), Vector3(6.0 * px, 6.0 * px, 9.6 * px), Vector3(PI * 0.25, 0.0, 0.0), 0, 0, Color("#FF9EFF"), 1.0, 1.0)
		_add_tool_box(st, Vector3(0.0, 35.5 * px,  12.5 * px), Vector3(4.8 * px, 7.6 * px, 15.5 * px), Vector3( 0.30, 0.0, 0.0), 0, 0, blade_c, 0.96, 1.0)
		_add_tool_box(st, Vector3(0.0, 29.0 * px,  24.5 * px), Vector3(3.2 * px, 5.0 * px, 14.0 * px), Vector3( 0.72, 0.0, 0.0), 0, 0, Color("#FFA8FF"), 1.0, 1.0)
		_add_tool_box(st, Vector3(0.0, 35.5 * px, -12.5 * px), Vector3(4.8 * px, 7.6 * px, 15.5 * px), Vector3(-0.30, 0.0, 0.0), 0, 0, blade_c, 0.96, 1.0)
		_add_tool_box(st, Vector3(0.0, 29.0 * px, -24.5 * px), Vector3(3.2 * px, 5.0 * px, 14.0 * px), Vector3(-0.72, 0.0, 0.0), 0, 0, Color("#FFA8FF"), 1.0, 1.0)
	elif rank <= 1: # Stubby wood/stone starter pick
		_add_tool_box(st, Vector3(0.0, 35.5 * px,  9.5 * px), Vector3(4.6 * px, 5.8 * px, 11.5 * px), Vector3( 0.16, 0.0, 0.0), 1, 0 if rank == 0 else 1, blade_c, 0.86, 1.0)
		_add_tool_box(st, Vector3(0.0, 35.5 * px, -9.5 * px), Vector3(4.6 * px, 5.8 * px, 11.5 * px), Vector3(-0.16, 0.0, 0.0), 1, 0 if rank == 0 else 1, blade_c, 0.86, 1.0)
	else: # Progressively wider, sharper curved blades from Copper -> Gold -> Demonite!
		var span := 11.5 + float(rank) * 0.65
		var curve := 0.24 + float(rank) * 0.035
		_add_tool_box(st, Vector3(0.0, 35.0 * px,  span * px), Vector3(4.6 * px, 6.2 * px, (13.0 + float(rank) * 0.5) * px), Vector3( curve, 0.0, 0.0), 0, 0, blade_c, 0.88, 1.0)
		_add_tool_box(st, Vector3(0.0, 30.8 * px,  (span + 10.2) * px), Vector3(3.0 * px, 4.2 * px, 11.0 * px), Vector3( curve + 0.30, 0.0, 0.0), 0, 0, edge_c, 0.96, 1.0)
		_add_tool_box(st, Vector3(0.0, 35.0 * px, -span * px), Vector3(4.6 * px, 6.2 * px, (13.0 + float(rank) * 0.5) * px), Vector3(-curve, 0.0, 0.0), 0, 0, blade_c, 0.88, 1.0)
		_add_tool_box(st, Vector3(0.0, 30.8 * px, -(span + 10.2) * px), Vector3(3.0 * px, 4.2 * px, 11.0 * px), Vector3(-(curve + 0.30), 0.0, 0.0), 0, 0, edge_c, 0.96, 1.0)

static func build_distinct_axe_mesh(st: SurfaceTool, item_id: String, blade_c: Color, edge_c: Color, dark_c: Color, px: float) -> void:
	var rank := _weapon_tier_rank(item_id)
	_add_tool_box(st, Vector3(0.0, 12.5 * px, 0.0), Vector3(3.8 * px, 44.0 * px, 4.4 * px), Vector3.ZERO, 1, 0, Color.WHITE, 0.84, 1.0)
	_add_tool_box(st, Vector3(0.0, -1.0 * px, 0.0), Vector3(4.5 * px, 11.0 * px, 4.8 * px), Vector3.ZERO, 0, 1, Color.WHITE, 0.82, 0.98)
	_add_tool_box(st, Vector3(0.0, 31.5 * px, -1.0 * px), Vector3(7.2 * px, 10.8 * px, 8.8 * px), Vector3.ZERO, 1, 1, dark_c, 0.86, 1.0)
	# Front bearded blade (scales & becomes double-bladed battleaxe at rank >= 5, matching Photo 6!)
	var bh := 14.0 + float(rank) * 1.1
	_add_tool_box(st, Vector3(0.0, 31.0 * px,  9.0 * px), Vector3(4.0 * px, bh * px, 12.0 * px), Vector3.ZERO, 0, 0, blade_c, 0.88, 1.0)
	_add_tool_box(st, Vector3(0.0, 29.5 * px, 16.0 * px), Vector3(2.2 * px, (bh + 4.5) * px, 4.8 * px), Vector3.ZERO, 0, 0, edge_c, 0.95, 1.0)
	if rank >= 5: # Twin-bladed heavy war-axe / Demogu great-axe!
		_add_tool_box(st, Vector3(0.0, 31.0 * px, -10.0 * px), Vector3(4.0 * px, (bh - 1.5) * px, 11.0 * px), Vector3.ZERO, 0, 0, blade_c, 0.88, 1.0)
		_add_tool_box(st, Vector3(0.0, 29.5 * px, -16.5 * px), Vector3(2.2 * px, (bh + 2.5) * px, 4.4 * px), Vector3.ZERO, 0, 0, edge_c, 0.95, 1.0)

func set_equipped_mesh(mesh_id: String) -> void:
	_equipped_mesh_id = "" if mesh_id == "none" else mesh_id
	if hand_socket == null:
		return
	for ch in hand_socket.get_children():
		ch.queue_free()
	if _equipped_mesh_id.is_empty():
		return

	var info: Dictionary = GameData.ITEMS.get(mesh_id, {})
	var kind := String(info.get("kind", ""))
	var holder := Node3D.new()
	holder.name = "EquippedTool"
	holder.position = Vector3(0.0, 0.2 * PX, 1.6 * PX)
	if mesh_id.begins_with("sword_"):
		holder.basis = Basis(Vector3.FORWARD, -0.26) * Basis(Vector3.RIGHT, PI * 0.34) * Basis(Vector3.UP, 0.22)
	elif kind == "shotgun":
		holder.position = Vector3(0.0, 1.0 * PX, 4.0 * PX)
		holder.rotation = Vector3(0.05, 0.0, 0.0)
	elif kind == "staff":
		holder.position = Vector3(0.0, 0.0, 2.6 * PX)
		holder.rotation = Vector3(0.18, 0.0, -0.08)
	elif kind == "slingshot":
		holder.position = Vector3(0.0, 1.8 * PX, 3.0 * PX)
		holder.rotation = Vector3(0.28, 0.0, 0.0)
	elif mesh_id == "torch" or mesh_id == "demogu_torch":
		holder.rotation = Vector3(1.18, 0.0, -0.06)
	elif kind in ["potion", "throwable", "food"]:
		holder.position = Vector3(0.0, 2.0 * PX, 3.6 * PX)
		holder.rotation = Vector3.ZERO
	else:
		holder.rotation = Vector3(PI * 0.40, 0.0, -0.14)
	hand_socket.add_child(holder)

	var tier_info := _tier_color_for_item(mesh_id)
	var blade_c: Color = tier_info[0]
	var edge_c: Color = blade_c.lightened(0.20)
	var dark_c: Color = tier_info[1]
	var glow_amt: float = float(tier_info[2])

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	if mesh_id.begins_with("sword_"):
		build_distinct_sword_mesh(st, mesh_id, blade_c, edge_c, dark_c, PX)
	elif mesh_id.begins_with("pickaxe_"):
		build_distinct_pickaxe_mesh(st, mesh_id, blade_c, edge_c, dark_c, PX)
	elif mesh_id.begins_with("axe_"):
		build_distinct_axe_mesh(st, mesh_id, blade_c, edge_c, dark_c, PX)
	elif mesh_id.begins_with("shovel_"):
		_add_tool_box(st, Vector3(0.0, 17.0 * PX, 0.0), Vector3(3.6 * PX, 50.0 * PX, 3.8 * PX), Vector3.ZERO, 1, 0, Color.WHITE, 0.84, 1.0)
		_add_tool_box(st, Vector3(0.0, -7.5 * PX, 0.0), Vector3(9.5 * PX, 3.6 * PX, 4.0 * PX), Vector3.ZERO, 0, 1, Color.WHITE, 0.82, 0.98)
		_add_tool_box(st, Vector3(0.0, 41.0 * PX, 0.0), Vector3(5.6 * PX, 6.2 * PX, 5.6 * PX), Vector3.ZERO, 1, 1, dark_c, 0.86, 1.0)
		_add_tool_box(st, Vector3(0.0, 52.0 * PX, 0.6 * PX), Vector3(14.5 * PX, 16.5 * PX, 2.4 * PX), Vector3.ZERO, 0, 0, blade_c, 0.88, 1.0)
		_add_tool_box(st, Vector3(0.0, 61.5 * PX, 0.6 * PX), Vector3(10.5 * PX, 4.5 * PX, 2.0 * PX), Vector3.ZERO, 0, 0, edge_c, 0.94, 1.0)
	elif kind == "shotgun":
		# 3P Twin-Barrel Demogu Scattergun!
		_add_tool_box(st, Vector3(0.0, 0.0, -10.0 * PX), Vector3(5.2 * PX, 7.6 * PX, 20.0 * PX), Vector3(0.14, 0.0, 0.0), 1, 0, Color("#7A4C2A"), 0.84, 1.0)
		_add_tool_box(st, Vector3(0.0, 2.2 * PX, 6.0 * PX), Vector3(6.8 * PX, 7.4 * PX, 16.0 * PX), Vector3.ZERO, 1, 1, Color("#2E243C"), 0.88, 1.0)
		_add_tool_box(st, Vector3(-2.1 * PX, 4.0 * PX, 26.0 * PX), Vector3(3.4 * PX, 3.6 * PX, 30.0 * PX), Vector3.ZERO, 1, 1, Color("#565E72"), 0.90, 1.0)
		_add_tool_box(st, Vector3( 2.1 * PX, 4.0 * PX, 26.0 * PX), Vector3(3.4 * PX, 3.6 * PX, 30.0 * PX), Vector3.ZERO, 1, 1, Color("#565E72"), 0.90, 1.0)
		_add_tool_box(st, Vector3(0.0, 6.2 * PX, 24.0 * PX), Vector3(2.4 * PX, 1.8 * PX, 26.0 * PX), Vector3.ZERO, 0, 0, Color("#E838F4"), 1.0, 1.0)
	elif kind == "staff":
		# 3P Hytale/Terraria Demogu Crystal Staff (Photo 3 & Photo 5!)
		_add_tool_box(st, Vector3(0.0, 16.0 * PX, 0.0), Vector3(4.2 * PX, 68.0 * PX, 4.2 * PX), Vector3.ZERO, 1, 1, Color("#2A2236"), 0.84, 1.0)
		_add_tool_box(st, Vector3(0.0, 46.0 * PX, 0.0), Vector3(6.8 * PX, 5.2 * PX, 6.8 * PX), Vector3.ZERO, 0, 0, Color("#F4A428"), 0.94, 1.0)
		_add_tool_box(st, Vector3(-5.2 * PX, 55.0 * PX, 0.0), Vector3(3.4 * PX, 14.0 * PX, 4.4 * PX), Vector3(0.0, 0.0,  0.24), 1, 1, Color("#52586A"), 0.90, 1.0)
		_add_tool_box(st, Vector3( 5.2 * PX, 55.0 * PX, 0.0), Vector3(3.4 * PX, 14.0 * PX, 4.4 * PX), Vector3(0.0, 0.0, -0.24), 1, 1, Color("#52586A"), 0.90, 1.0)
		_add_tool_box(st, Vector3(0.0, 57.5 * PX, 0.0), Vector3(8.5 * PX, 12.5 * PX, 8.5 * PX), Vector3(0.0, PI * 0.25, 0.0), 0, 0, Color("#FF46FF"), 1.0, 1.0)
		if not is_ui_preview:
			var slight := OmniLight3D.new()
			slight.position = Vector3(0.0, 58.0 * PX, 0.0)
			slight.light_color = Color("#E848FF")
			slight.light_energy = 1.4
			slight.omni_range = 7.5
			holder.add_child(slight)
	elif kind == "slingshot":
		var fc := Color("#2B2238") if mesh_id.ends_with("_demogu") else Color("#8C5A32")
		_add_tool_box(st, Vector3(0.0, 4.0 * PX, 0.0), Vector3(3.6 * PX, 14.0 * PX, 3.6 * PX), Vector3.ZERO, 1, 0, fc, 0.85, 1.0)
		_add_tool_box(st, Vector3(-6.0 * PX, 15.0 * PX, 0.0), Vector3(3.2 * PX, 14.0 * PX, 3.2 * PX), Vector3(0.0, 0.0,  0.48), 1, 0, fc, 0.88, 1.0)
		_add_tool_box(st, Vector3( 6.0 * PX, 15.0 * PX, 0.0), Vector3(3.2 * PX, 14.0 * PX, 3.2 * PX), Vector3(0.0, 0.0, -0.48), 1, 0, fc, 0.88, 1.0)
		_add_tool_box(st, Vector3(0.0, 18.0 * PX, -2.0 * PX), Vector3(16.0 * PX, 1.6 * PX, 1.6 * PX), Vector3.ZERO, 0, 0, blade_c, 0.96, 1.0)
	elif mesh_id == "torch" or mesh_id == "demogu_torch":
		var is_dm := (mesh_id == "demogu_torch")
		_add_tool_box(st, Vector3(0.0, 12.0 * PX, 0.0), Vector3(4.2 * PX, 30.0 * PX, 4.2 * PX), Vector3.ZERO, 1, 1 if is_dm else 0, Color("#3A2A4E") if is_dm else Color(0.92, 0.80, 0.68), 0.80, 0.98)
		_add_tool_box(st, Vector3(0.0, 23.0 * PX, 0.0), Vector3(5.6 * PX, 4.0 * PX, 5.6 * PX), Vector3.ZERO, 1, 1, Color("#4E4A46"), 0.85, 1.0)
		if is_dm:
			_add_tool_box(st, Vector3(0.0, 30.0 * PX, 0.0), Vector3(6.6 * PX, 9.0 * PX, 6.6 * PX), Vector3(0.0, PI * 0.25, 0.0), 0, 0, Color("#F046FF"), 1.0, 1.0)
		else:
			var flame_mat := ShaderMaterial.new()
			flame_mat.shader = load("res://shaders/cozy_fire.gdshader")
			flame_mat.set_shader_parameter("pixel_steps", 12.0)
			flame_mat.set_shader_parameter("flicker_speed", 6.2)
			var flame_root := Node3D.new()
			flame_root.name = "TorchFlame"
			flame_root.position = Vector3(0.0, 32.5 * PX, 0.0)
			holder.add_child(flame_root)
			for ry in [0.0, PI * 0.5]:
				var fq := QuadMesh.new(); fq.size = Vector2(10.5 * PX, 14.5 * PX)
				var fmi := MeshInstance3D.new()
				fmi.mesh = fq; fmi.material_override = flame_mat; fmi.rotation.y = ry
				fmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				flame_root.add_child(fmi)
		if not is_ui_preview:
			var tlight := OmniLight3D.new()
			tlight.name = "HandheldTorchLight"
			tlight.position = Vector3(0.0, 34.0 * PX, 4.0 * PX)
			tlight.light_color = Color("#E848FF") if is_dm else Color(1.0, 0.58, 0.22)
			tlight.light_energy = 1.85 if is_dm else 1.65
			tlight.omni_range = 11.0
			tlight.omni_attenuation = 1.85
			holder.add_child(tlight)
	elif kind == "potion" or kind == "throwable":
		_add_tool_box(st, Vector3(0.0, 4.5 * PX, 0.0), Vector3(9.5 * PX, 10.5 * PX, 9.5 * PX), Vector3.ZERO, 0, 0, blade_c, 0.94, 1.0)
		_add_tool_box(st, Vector3(0.0, 11.2 * PX, 0.0), Vector3(4.6 * PX, 4.6 * PX, 4.6 * PX), Vector3.ZERO, 1, 0, Color("#D2B484"), 0.88, 1.0)
	elif kind == "food":
		_add_tool_box(st, Vector3(0.0, 4.5 * PX, 0.0), Vector3(11.0 * PX, 6.5 * PX, 9.0 * PX), Vector3.ZERO, 0, 0, blade_c, 0.90, 1.0)
	elif mesh_id == "stick":
		_add_tool_box(st, Vector3(0.0, 12.0 * PX, 0.0), Vector3(3.0 * PX, 32.0 * PX, 3.0 * PX), Vector3.ZERO, 1, 0, Color.WHITE, 0.82, 0.98)
	elif mesh_id == "workbench":
		_add_tool_box(st, Vector3(0.0, 8.0 * PX, 0.0), Vector3(14.0 * PX, 11.0 * PX, 12.0 * PX), Vector3.ZERO, 1, 0, Color.WHITE, 0.84, 1.0)
	elif mesh_id in ["furnace", "campfire", "anvil", "chest", "alchemy_table"]:
		_add_tool_box(st, Vector3(0.0, 7.0 * PX, 0.0), Vector3(12.0 * PX, 11.0 * PX, 11.0 * PX), Vector3.ZERO, 1, 1 if mesh_id in ["anvil", "furnace"] else 0, blade_c, 0.85, 1.0)
	else:
		_add_tool_box(st, Vector3(0.0, 5.0 * PX, 0.0), Vector3(8.5 * PX, 8.5 * PX, 8.5 * PX), Vector3.ZERO, 1, 1, blade_c, 0.85, 1.0)

	var mat := _mat_tools
	if glow_amt > 0.05:
		var gm := _mat_tools.duplicate() as ShaderMaterial
		gm.set_shader_parameter("preview_lit", maxf(0.45, glow_amt))
		mat = gm
	_make_mi(holder, st.commit(), mat, "ToolMesh", true)

func _ensure_slash_arc() -> void:
	if _slash_arc_mi != null or torso == null:
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 14
	for i in range(segs):
		var u0 := float(i) / float(segs)
		var u1 := float(i + 1) / float(segs)
		var a0 := lerpf(-1.05, 1.05, u0)
		var a1 := lerpf(-1.05, 1.05, u1)
		# Sleek tapered crescent (narrow at tips, sharp arc along the actual sword blade path!)
		var w0 := sin(u0 * PI) * 0.34
		var w1 := sin(u1 * PI) * 0.34
		var r_out := 1.24
		var r_in0 := r_out - w0
		var r_in1 := r_out - w1
		var p0 := Vector3(sin(a0) * r_in0, 0.0, cos(a0) * r_in0)
		var p1 := Vector3(sin(a0) * r_out, 0.0, cos(a0) * r_out)
		var p2 := Vector3(sin(a1) * r_out, 0.0, cos(a1) * r_out)
		var p3 := Vector3(sin(a1) * r_in1, 0.0, cos(a1) * r_in1)
		st.set_normal(Vector3.UP)
		st.add_vertex(p0); st.add_vertex(p1); st.add_vertex(p2)
		st.add_vertex(p0); st.add_vertex(p2); st.add_vertex(p3)
	_slash_arc_mat = StandardMaterial3D.new()
	_slash_arc_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_slash_arc_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_slash_arc_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_slash_arc_mat.albedo_color = Color(0.95, 0.92, 0.75, 0.0)
	_slash_arc_mi = MeshInstance3D.new()
	_slash_arc_mi.name = "SlashTrailArc"
	_slash_arc_mi.mesh = st.commit()
	_slash_arc_mi.material_override = _slash_arc_mat
	_slash_arc_mi.position = Vector3(0.0, 0.56, 0.08)
	_slash_arc_mi.visible = false
	_slash_arc_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	torso.add_child(_slash_arc_mi)

func trigger_attack(combo_step := 1, trail_col := Color(0.96, 0.92, 0.74, 0.78)) -> void:
	_attack_combo = combo_step
	match combo_step:
		1: _attack_dur = 0.40 # Verified Hytale Sword Hit 1 (~24 frames @ 60fps)
		2: _attack_dur = 0.43 # Verified Hytale Sword Hit 2 (~26 frames @ 60fps)
		3: _attack_dur = 0.42 # Verified Hytale Sword Hit 3 Finisher (~25 frames @ 60fps)
		4: _attack_dur = 0.54 # Hytale Charged Thrust Lunge
		_: _attack_dur = 0.36
	_attack_t = _attack_dur
	_ensure_slash_arc()
	if _slash_arc_mi != null and _slash_arc_mat != null:
		_slash_arc_mat.albedo_color = trail_col
		_slash_arc_mi.visible = combo_step <= 4
		match combo_step:
			1: _slash_arc_mi.rotation = Vector3(0.12, 0.0, -0.22)
			2: _slash_arc_mi.rotation = Vector3(0.12, 0.0,  0.24)
			3: _slash_arc_mi.rotation = Vector3(0.0,  0.0,  PI * 0.5)
			4: _slash_arc_mi.rotation = Vector3(0.0,  0.0,  0.0)

func trigger_mine_swing() -> void:
	_attack_combo = 5
	_attack_dur = 0.36
	_attack_t = _attack_dur
	if _slash_arc_mi != null:
		_slash_arc_mi.visible = false

func trigger_emote() -> void:
	_emote_t = 1.25

var _land_squash_t := 0.0
var _land_squash_dur := 0.24
var _walk_phase := 0.0

func trigger_land_squash(strength := 1.0) -> void:
	_land_squash_dur = clampf(0.18 + strength * 0.10, 0.18, 0.30)
	_land_squash_t = _land_squash_dur

static func _ease_out_expo(t: float) -> float:
	return 1.0 if t >= 1.0 else (1.0 - pow(2.0, -10.0 * t))

static func _ease_out_cubic(t: float) -> float:
	var u := 1.0 - clampf(t, 0.0, 1.0)
	return 1.0 - u * u * u

static func _ease_in_back(t: float) -> float:
	var x := clampf(t, 0.0, 1.0)
	return 2.70158 * x * x * x - 1.70158 * x * x

func update_animation(state: String, horiz_speed: float, delta: float, climb_v := Vector2.ZERO, roll_u := 0.0, mantle_u := 0.0) -> void:
	if pelvis == null:
		return
	_anim_t += delta
	_attack_t = maxf(0.0, _attack_t - delta)
	_emote_t = maxf(0.0, _emote_t - delta)
	_land_squash_t = maxf(0.0, _land_squash_t - delta)
	if _hit_flash_t > 0.0:
		_hit_flash_t = maxf(0.0, _hit_flash_t - delta)
		var f := clampf(_hit_flash_t / 0.24, 0.0, 1.0)
		if _mat_solid != null: _mat_solid.set_shader_parameter("hit_flash", f)
		if _mat_cutout != null: _mat_cutout.set_shader_parameter("hit_flash", f)
	if _slash_arc_mi != null and _slash_arc_mi.visible:
		if _attack_t <= 0.0:
			_slash_arc_mi.visible = false
		else:
			var au := 1.0 - (_attack_t / maxf(_attack_dur, 0.01))
			_slash_arc_mat.albedo_color.a = sin(au * PI) * 0.78

	# Live handheld torch flame flicker & warm ambient pulse!
	if hand_socket != null and hand_socket.get_child_count() > 0:
		var holder := hand_socket.get_child(0)
		var fl := holder.get_node_or_null("TorchFlame") as Node3D
		if fl != null:
			var flick := 1.0 + sin(_anim_t * 17.3) * 0.09 + sin(_anim_t * 29.1) * 0.05
			fl.scale = Vector3(1.0 / sqrt(flick), flick, 1.0 / sqrt(flick))
		var tl := holder.get_node_or_null("HandheldTorchLight") as OmniLight3D
		if tl != null:
			tl.light_energy = 2.65 + sin(_anim_t * 14.7) * 0.24 + sin(_anim_t * 23.3) * 0.14

	# Natural periodic eye blinking (never mid-blink on first 4s of preview!)
	_blink_timer -= delta
	if _blink_timer <= 0.0:
		_blink_dur = 0.12
		_blink_timer = 3.4 + fmod(absf(sin(_anim_t * 13.7)) * 3.4, 3.4)
	if _blink_dur > 0.0:
		_blink_dur -= delta
		face_open_mi.visible = false
		face_iris_mi.visible = false
		face_blink_mi.visible = true
	else:
		face_open_mi.visible = true
		face_iris_mi.visible = true
		face_blink_mi.visible = false

	# Exact Hytale player kinematics (verified from official docs, Blockbench specs & animation skills)
	var base_pelvis_y := 49.0 * PX
	var tgt_pelvis_y := base_pelvis_y
	var tgt_pelvis_z := 0.0
	var tgt_pelvis_rx := 0.0
	var tgt_pelvis_ry := 0.0
	var tgt_torso_rx := 0.0
	var tgt_torso_ry := 0.0
	var tgt_head_rx := 0.0
	var tgt_head_ry := 0.0
	var tgt_arm_l_rx := 0.0; var tgt_arm_l_ry := 0.0; var tgt_arm_l_rz := -0.105
	var tgt_arm_r_rx := 0.0; var tgt_arm_r_ry := 0.0; var tgt_arm_r_rz :=  0.105
	var tgt_elbow_l_rx := -0.16; var tgt_elbow_r_rx := -0.22
	var tgt_hand_rx := 0.0;  var tgt_hand_ry := 0.0;  var tgt_hand_rz := 0.0
	var tgt_leg_l_rx := 0.0; var tgt_leg_r_rx := 0.0
	var tgt_knee_l_rx := 0.04; var tgt_knee_r_rx := 0.04
	var tgt_cape_rx := 0.10 + sin(_anim_t * 2.2) * 0.05
	var has_item := not _equipped_mesh_id.is_empty()
	var is_torch := (_equipped_mesh_id == "torch")

	match state:
		"preview":
			var br := sin(_anim_t * 2.25)
			tgt_pelvis_y = base_pelvis_y + br * 0.018
			tgt_torso_rx = br * 0.035
			tgt_head_ry = sin(_anim_t * 0.85) * 0.12
			tgt_arm_l_rx = br * 0.06; tgt_arm_l_rz = -0.12
			tgt_arm_r_rx = (-0.24 if has_item else -br * 0.06); tgt_arm_r_rz = (0.24 if has_item else 0.14)
			tgt_elbow_l_rx = -0.22 - br * 0.06
			tgt_elbow_r_rx = (-0.58 if has_item else -0.24 + br * 0.06)
			tgt_knee_l_rx = 0.06; tgt_knee_r_rx = 0.06
			tgt_cape_rx = 0.12 + sin(_anim_t * 2.4) * 0.06
			if _emote_t > 0.0:
				var eu := sin(clampf(_emote_t / 1.25, 0.0, 1.0) * PI)
				tgt_pelvis_y += eu * 0.12
				tgt_arm_r_rx = -1.85 * eu
				tgt_elbow_r_rx = -0.45 * eu
				tgt_arm_r_rz = 0.35 * eu + sin(_anim_t * 14.0) * 0.22 * eu
				tgt_head_ry = 0.18 * eu
		"idle":
			var br := sin(_anim_t * 2.25)
			tgt_pelvis_y = base_pelvis_y + br * 0.018
			tgt_torso_rx = br * 0.035
			tgt_torso_ry = -0.14 if has_item else 0.0
			tgt_arm_l_rx = (0.16 if has_item else br * 0.06)
			tgt_arm_l_rz = -0.12
			tgt_elbow_l_rx = -0.32 if has_item else (-0.18 - br * 0.05)
			if is_torch:
				tgt_arm_r_rx = -0.78 + br * 0.03
				tgt_elbow_r_rx = -0.58 + br * 0.04
				tgt_arm_r_rz = 0.18
			elif has_item:
				tgt_arm_r_rx = -0.30 + br * 0.04
				tgt_elbow_r_rx = -0.52 + br * 0.05
				tgt_arm_r_rz = 0.20
			else:
				tgt_arm_r_rx = -br * 0.06
				tgt_elbow_r_rx = -0.18 + br * 0.05
				tgt_arm_r_rz = 0.12
			tgt_knee_l_rx = 0.05; tgt_knee_r_rx = 0.05
			tgt_head_ry = sin(_anim_t * 0.72) * 0.09 + (0.12 if has_item else 0.0)
		"walk":
			_walk_phase += delta * clampf(horiz_speed * 1.85, 3.2, 10.4)
			var s := sin(_walk_phase)
			var c := absf(cos(_walk_phase))
			tgt_pelvis_y = base_pelvis_y + (c - 0.5) * 0.09
			tgt_torso_rx = 0.085
			tgt_torso_ry = s * 0.16
			tgt_head_ry = -s * 0.11
			tgt_leg_l_rx = s * 0.54; tgt_leg_r_rx = -s * 0.54
			# Authentic bent knee on passing/swing leg, nearly straight on plant!
			tgt_knee_l_rx = maxf(0.04, -s * 0.62)
			tgt_knee_r_rx = maxf(0.04,  s * 0.62)
			tgt_arm_l_rx = -s * 0.48
			tgt_elbow_l_rx = -0.22 - maxf(0.0, s * 0.48)
			if is_torch:
				tgt_arm_r_rx = -0.74 + s * 0.12
				tgt_elbow_r_rx = -0.62
			elif has_item:
				tgt_arm_r_rx = s * 0.24 - 0.28
				tgt_elbow_r_rx = -0.52 - maxf(0.0, -s * 0.26)
			else:
				tgt_arm_r_rx = s * 0.48
				tgt_elbow_r_rx = -0.22 - maxf(0.0, -s * 0.48)
			tgt_cape_rx = 0.28 + c * 0.16
		"sprint":
			_walk_phase += delta * clampf(horiz_speed * 1.72, 10.5, 14.2)
			var s := sin(_walk_phase)
			var c := absf(cos(_walk_phase))
			tgt_pelvis_y = base_pelvis_y - 0.05 + c * 0.12
			tgt_torso_rx = 0.32
			tgt_torso_ry = s * 0.26
			tgt_head_rx = -0.26
			tgt_head_ry = -s * 0.16
			tgt_leg_l_rx = s * 0.90 + 0.08; tgt_leg_r_rx = -s * 0.90 + 0.08
			tgt_knee_l_rx = maxf(0.10, -s * 1.15 + 0.28)
			tgt_knee_r_rx = maxf(0.10,  s * 1.15 + 0.28)
			tgt_arm_l_rx = -s * 0.88 - 0.16
			tgt_elbow_l_rx = -1.05 - maxf(0.0, s * 0.35)
			if is_torch:
				tgt_arm_r_rx = -0.84 + s * 0.16
				tgt_elbow_r_rx = -0.68
			else:
				tgt_arm_r_rx = s * 0.82 - (0.24 if has_item else 0.14)
				tgt_elbow_r_rx = -0.98 - maxf(0.0, -s * 0.35)
			tgt_arm_l_rz = -0.16; tgt_arm_r_rz = 0.16
			tgt_cape_rx = 0.82 + sin(_anim_t * 15.0) * 0.16
		"crouch":
			_walk_phase += delta * (5.4 if horiz_speed > 0.3 else 0.0)
			var s := sin(_walk_phase) if horiz_speed > 0.3 else 0.0
			tgt_pelvis_y = base_pelvis_y - 0.26 + absf(s) * 0.035
			tgt_torso_rx = 0.42
			tgt_head_rx = -0.34
			tgt_leg_l_rx = -0.74 + s * 0.30; tgt_leg_r_rx = -0.74 - s * 0.30
			tgt_knee_l_rx = 0.92; tgt_knee_r_rx = 0.92
			tgt_arm_l_rx = -0.28 - s * 0.22; tgt_elbow_l_rx = -0.58
			tgt_arm_r_rx = (-0.72 if is_torch else (-0.28 + s * 0.22)); tgt_elbow_r_rx = -0.62
			tgt_cape_rx = 0.48
		"jump":
			tgt_pelvis_y = base_pelvis_y + 0.06
			tgt_torso_rx = 0.18
			tgt_leg_l_rx = -0.82; tgt_leg_r_rx = 0.36
			tgt_knee_l_rx = 0.96; tgt_knee_r_rx = 0.48
			tgt_arm_l_rx = -1.05; tgt_arm_r_rx = -0.88 if not is_torch else -1.10
			tgt_elbow_l_rx = -0.58; tgt_elbow_r_rx = -0.58
			tgt_arm_l_rz = -0.32; tgt_arm_r_rz = 0.32
			tgt_cape_rx = 0.62
		"fall":
			tgt_pelvis_y = base_pelvis_y + 0.02
			tgt_torso_rx = 0.12
			tgt_leg_l_rx = -0.36 + sin(_anim_t * 9.0) * 0.18
			tgt_leg_r_rx =  0.28 - sin(_anim_t * 9.0) * 0.18
			tgt_knee_l_rx = 0.56; tgt_knee_r_rx = 0.40
			tgt_arm_l_rx = -1.62; tgt_arm_r_rx = -1.58
			tgt_elbow_l_rx = -0.32; tgt_elbow_r_rx = -0.32
			tgt_arm_l_rz = -0.48; tgt_arm_r_rz = 0.48
			tgt_cape_rx = 1.12 + sin(_anim_t * 14.0) * 0.14
		"climb":
			var cl_spd := climb_v.length()
			var phase := _anim_t * (9.2 if cl_spd > 0.1 else 1.4)
			var sw := sin(phase) if cl_spd > 0.1 else 0.0
			tgt_pelvis_y = base_pelvis_y - 0.02 + absf(sw) * 0.055
			tgt_torso_rx = 0.16
			tgt_torso_ry = sw * 0.18
			tgt_head_rx = -0.38
			tgt_arm_l_rx = -2.20 + sw * 0.72; tgt_arm_r_rx = -2.20 - sw * 0.72
			tgt_elbow_l_rx = -0.68 - sw * 0.30; tgt_elbow_r_rx = -0.68 + sw * 0.30
			tgt_arm_l_rz = -0.22; tgt_arm_r_rz = 0.22
			tgt_leg_l_rx = -0.58 - sw * 0.55; tgt_leg_r_rx = -0.58 + sw * 0.55
			tgt_knee_l_rx = 0.88; tgt_knee_r_rx = 0.88
			tgt_cape_rx = 0.22
		"mantle":
			var u := clampf(mantle_u, 0.0, 1.0)
			if u < 0.50:
				var ek := _ease_out_cubic(u / 0.50)
				tgt_torso_rx = lerpf(0.32, 0.60, ek)
				tgt_arm_l_rx = lerpf(-2.45, -1.05, ek); tgt_arm_r_rx = lerpf(-2.45, -1.05, ek)
				tgt_elbow_l_rx = lerpf(-0.45, -1.05, ek); tgt_elbow_r_rx = lerpf(-0.45, -1.05, ek)
				tgt_leg_l_rx = lerpf(0.25, -0.95, ek); tgt_leg_r_rx = lerpf(0.45, -0.40, ek)
				tgt_knee_l_rx = lerpf(0.30, 1.15, ek); tgt_knee_r_rx = lerpf(0.20, 0.65, ek)
			else:
				var ek := _ease_out_cubic((u - 0.50) / 0.50)
				tgt_torso_rx = lerpf(0.60, 0.08, ek)
				tgt_arm_l_rx = lerpf(-1.05, 0.12, ek); tgt_arm_r_rx = lerpf(-1.05, 0.12, ek)
				tgt_elbow_l_rx = lerpf(-1.05, -0.22, ek); tgt_elbow_r_rx = lerpf(-1.05, -0.22, ek)
				tgt_leg_l_rx = lerpf(-0.95, 0.0, ek); tgt_leg_r_rx = lerpf(-0.40, 0.0, ek)
				tgt_knee_l_rx = lerpf(1.15, 0.08, ek); tgt_knee_r_rx = lerpf(0.65, 0.08, ek)
			tgt_cape_rx = 0.66
		"roll":
			tgt_pelvis_y = base_pelvis_y - 0.30
			tgt_pelvis_rx = clampf(roll_u, 0.0, 1.0) * TAU
			tgt_torso_rx = 0.58
			tgt_head_rx = -0.55
			tgt_leg_l_rx = -1.15; tgt_leg_r_rx = -1.15
			tgt_knee_l_rx = 1.45; tgt_knee_r_rx = 1.45
			tgt_arm_l_rx = -1.05; tgt_arm_r_rx = -1.05
			tgt_elbow_l_rx = -0.95; tgt_elbow_r_rx = -0.95
			tgt_cape_rx = 0.95
		"swim":
			var sw := sin(_anim_t * 6.8)
			tgt_pelvis_y = base_pelvis_y - 0.10
			tgt_pelvis_rx = 1.18
			tgt_head_rx = -0.85
			tgt_arm_l_rx = -1.95 + sw * 0.78; tgt_arm_r_rx = -1.95 - sw * 0.78
			tgt_elbow_l_rx = -0.35; tgt_elbow_r_rx = -0.35
			tgt_arm_l_rz = -0.34; tgt_arm_r_rz = 0.34
			tgt_leg_l_rx = sw * 0.52; tgt_leg_r_rx = -sw * 0.52
			tgt_knee_l_rx = 0.35 + maxf(0.0, -sw * 0.35)
			tgt_knee_r_rx = 0.35 + maxf(0.0,  sw * 0.35)
			tgt_cape_rx = 0.25
		"sit":
			# Exact flush ground sit: thighs half-thickness = 7.0*PX, boot cuff/heel = 7.8*PX below hip axis!
			# Setting pelvis_y = 8.4*PX keeps BOTH pelvis, thighs AND boots resting cleanly ON y=0.0 with ZERO clipping!
			var br := sin(_anim_t * 1.9)
			tgt_pelvis_y = 8.4 * PX
			tgt_torso_rx = 0.08 + br * 0.025
			tgt_head_rx = -0.05 + sin(_anim_t * 0.85) * 0.04
			tgt_head_ry = sin(_anim_t * 0.52) * 0.22
			tgt_leg_l_rx = -1.55; tgt_leg_r_rx = -1.55
			tgt_knee_l_rx = 0.0; tgt_knee_r_rx = 0.0
			tgt_arm_l_rx = -0.58 + br * 0.03; tgt_elbow_l_rx = -0.52
			tgt_arm_r_rx = -0.38 - br * 0.03; tgt_elbow_r_rx = -0.58
			tgt_arm_l_rz = -0.18; tgt_arm_r_rz = 0.22
			tgt_cape_rx = 0.28

	# Authentic Hytale Landing Squash (FallEffectDuration ~0.22s CubicOut rebound!)
	if _land_squash_t > 0.0 and state != "roll":
		var lu := 1.0 - (_land_squash_t / maxf(_land_squash_dur, 0.01))
		var sq := (1.0 - _ease_out_cubic(lu))
		tgt_pelvis_y -= 0.22 * sq
		tgt_torso_rx += 0.36 * sq
		tgt_head_rx -= 0.24 * sq
		tgt_leg_l_rx -= 0.55 * sq
		tgt_leg_r_rx -= 0.55 * sq
		tgt_knee_l_rx += 0.85 * sq
		tgt_knee_r_rx += 0.85 * sq
		tgt_arm_l_rx += 0.24 * sq
		tgt_arm_r_rx += 0.20 * sq

	# Guard / Block stance
	if _is_blocking and _attack_t <= 0.0:
		tgt_pelvis_y -= 0.08
		tgt_pelvis_ry = -0.22
		tgt_torso_ry = -0.28
		tgt_head_ry = 0.42
		tgt_arm_r_rx = -1.05; tgt_arm_r_ry = 0.44; tgt_arm_r_rz = -0.32
		tgt_elbow_r_rx = -0.78
		tgt_hand_rz = -0.55
		tgt_arm_l_rx = -0.82; tgt_arm_l_rz = 0.38; tgt_elbow_l_rx = -0.65
		tgt_knee_l_rx = 0.22; tgt_knee_r_rx = 0.22

	# FULL-BODY Hytale 3-Hit Combat & Mining Kinematics (with explosive elbow extension!)
	if _attack_t > 0.0:
		var au := 1.0 - (_attack_t / maxf(_attack_dur, 0.01))
		match _attack_combo:
			1: # Hit 1: Horizontal Right -> Left Cleave
				if au < 0.26:
					var w := _ease_in_back(au / 0.26)
					tgt_pelvis_y -= 0.08 * w; tgt_pelvis_z = -0.08 * w
					tgt_pelvis_ry = -0.40 * w; tgt_torso_ry = -0.48 * w; tgt_torso_rx = -0.08 * w
					tgt_head_ry = 0.72 * w
					tgt_leg_l_rx = -0.32 * w; tgt_leg_r_rx = 0.42 * w
					tgt_knee_l_rx = 0.34 * w; tgt_knee_r_rx = 0.28 * w
					tgt_arm_r_rx = lerpf(-0.34, -1.22, w); tgt_arm_r_ry = lerpf(0.0, -0.82, w); tgt_arm_r_rz = lerpf(0.15, 0.22, w)
					tgt_elbow_r_rx = lerpf(-0.54, -0.95, w)
					tgt_hand_rx = 1.25 * w
					tgt_arm_l_rx = -0.48 * w; tgt_elbow_l_rx = -0.65 * w; tgt_arm_l_rz = -0.24 * w
				elif au < 0.54:
					var s := _ease_out_expo((au - 0.26) / 0.28)
					tgt_pelvis_y -= lerpf(0.08, 0.14, s); tgt_pelvis_z = lerpf(-0.08, 0.24, s)
					tgt_pelvis_ry = lerpf(-0.40, 0.44, s); tgt_torso_ry = lerpf(-0.48, 0.44, s); tgt_torso_rx = lerpf(-0.08, 0.26, s)
					tgt_head_ry = lerpf(0.72, -0.74, s); tgt_head_rx = -0.16 * s
					tgt_leg_l_rx = lerpf(-0.32, -0.58, s); tgt_leg_r_rx = lerpf(0.42, 0.64, s)
					tgt_knee_l_rx = lerpf(0.34, 0.48, s); tgt_knee_r_rx = lerpf(0.28, 0.20, s)
					tgt_arm_r_rx = -1.36; tgt_arm_r_ry = lerpf(-0.82, 0.88, s); tgt_arm_r_rz = lerpf(0.22, -0.14, s)
					tgt_elbow_r_rx = lerpf(-0.95, -0.12, s) # Whip-snap elbow extension!
					tgt_hand_rx = 1.38
					tgt_arm_l_rx = lerpf(-0.48, 0.72, s); tgt_elbow_l_rx = lerpf(-0.65, -0.45, s); tgt_arm_l_rz = -0.45 * s
					tgt_cape_rx = 0.72
				else:
					var r := _ease_out_cubic((au - 0.54) / 0.46)
					tgt_pelvis_y -= lerpf(0.14, 0.0, r); tgt_pelvis_z = lerpf(0.24, 0.0, r)
					tgt_pelvis_ry = lerpf(0.44, 0.0, r); tgt_torso_ry = lerpf(0.44, -0.14 if has_item else 0.0, r)
					tgt_torso_rx = lerpf(0.26, 0.0, r); tgt_head_ry = lerpf(-0.74, 0.0, r)
					tgt_leg_l_rx = lerpf(-0.58, tgt_leg_l_rx, r); tgt_leg_r_rx = lerpf(0.64, tgt_leg_r_rx, r)
					tgt_arm_r_rx = lerpf(-1.36, -0.34, r); tgt_arm_r_ry = lerpf(0.88, 0.0, r); tgt_arm_r_rz = lerpf(-0.14, 0.15, r)
					tgt_elbow_r_rx = lerpf(-0.12, -0.54, r)
					tgt_hand_rx = lerpf(1.38, 0.0, r)
					tgt_arm_l_rx = lerpf(0.72, 0.16, r); tgt_elbow_l_rx = lerpf(-0.45, -0.32, r)
			2: # Hit 2: Reverse Left -> Right Upward Cleave
				if au < 0.26:
					var w := _ease_in_back(au / 0.26)
					tgt_pelvis_y -= 0.10 * w; tgt_pelvis_z = -0.06 * w
					tgt_pelvis_ry = 0.42 * w; tgt_torso_ry = 0.46 * w; tgt_torso_rx = 0.14 * w
					tgt_head_ry = -0.74 * w
					tgt_leg_l_rx = 0.36 * w; tgt_leg_r_rx = -0.34 * w
					tgt_knee_l_rx = 0.28 * w; tgt_knee_r_rx = 0.36 * w
					tgt_arm_r_rx = lerpf(-0.34, -0.95, w); tgt_arm_r_ry = lerpf(0.0, 1.15, w); tgt_arm_r_rz = -0.28 * w
					tgt_elbow_r_rx = lerpf(-0.54, -0.88, w)
					tgt_hand_rx = 1.25 * w
					tgt_arm_l_rx = 0.48 * w
				elif au < 0.54:
					var s := _ease_out_expo((au - 0.26) / 0.28)
					tgt_pelvis_y -= lerpf(0.10, 0.04, s); tgt_pelvis_z = lerpf(-0.06, 0.22, s)
					tgt_pelvis_ry = lerpf(0.42, -0.44, s); tgt_torso_ry = lerpf(0.46, -0.42, s); tgt_torso_rx = lerpf(0.14, 0.18, s)
					tgt_head_ry = lerpf(-0.74, 0.72, s)
					tgt_leg_l_rx = lerpf(0.36, 0.56, s); tgt_leg_r_rx = lerpf(-0.34, -0.54, s)
					tgt_arm_r_rx = lerpf(-0.95, -1.68, s); tgt_arm_r_ry = lerpf(1.15, -1.12, s); tgt_arm_r_rz = lerpf(-0.28, 0.42, s)
					tgt_elbow_r_rx = lerpf(-0.88, -0.10, s)
					tgt_hand_rx = 1.38
					tgt_arm_l_rx = lerpf(0.48, -0.64, s)
					tgt_cape_rx = 0.68
				else:
					var r := _ease_out_cubic((au - 0.54) / 0.46)
					tgt_pelvis_z = lerpf(0.22, 0.0, r); tgt_pelvis_ry = lerpf(-0.44, 0.0, r)
					tgt_torso_ry = lerpf(-0.42, -0.14 if has_item else 0.0, r); tgt_torso_rx = lerpf(0.18, 0.0, r)
					tgt_head_ry = lerpf(0.72, 0.0, r)
					tgt_leg_l_rx = lerpf(0.56, tgt_leg_l_rx, r); tgt_leg_r_rx = lerpf(-0.54, tgt_leg_r_rx, r)
					tgt_arm_r_rx = lerpf(-1.68, -0.34, r); tgt_arm_r_ry = lerpf(-1.12, 0.0, r); tgt_arm_r_rz = lerpf(0.42, 0.15, r)
					tgt_elbow_r_rx = lerpf(-0.10, -0.54, r)
					tgt_hand_rx = lerpf(1.38, 0.0, r)
					tgt_arm_l_rx = lerpf(-0.64, 0.16, r)
			3: # Hit 3: Heavy Two-Handed Overhead Finisher Slam
				if au < 0.34:
					var w := _ease_in_back(au / 0.34)
					tgt_pelvis_y += 0.08 * w; tgt_pelvis_z = -0.10 * w; tgt_torso_rx = -0.28 * w; tgt_head_rx = 0.18 * w
					tgt_leg_l_rx = -0.22 * w; tgt_leg_r_rx = 0.28 * w
					tgt_arm_r_rx = lerpf(-0.34, -2.55, w); tgt_arm_l_rx = lerpf(0.10, -2.10, w)
					tgt_elbow_r_rx = lerpf(-0.54, -0.75, w); tgt_elbow_l_rx = lerpf(-0.32, -0.72, w)
					tgt_hand_rx = 0.45 * w
				elif au < 0.60:
					var s := _ease_out_expo((au - 0.34) / 0.26)
					tgt_pelvis_y -= lerpf(-0.08, 0.18, s); tgt_pelvis_z = lerpf(-0.10, 0.28, s)
					tgt_torso_rx = lerpf(-0.28, 0.46, s); tgt_head_rx = lerpf(0.18, -0.32, s)
					tgt_leg_l_rx = lerpf(-0.22, -0.64, s); tgt_leg_r_rx = lerpf(0.28, 0.70, s)
					tgt_knee_l_rx = 0.56 * s; tgt_knee_r_rx = 0.32 * s
					tgt_arm_r_rx = lerpf(-2.55, -0.22, s); tgt_arm_l_rx = lerpf(-2.10, 0.45, s)
					tgt_elbow_r_rx = lerpf(-0.75, -0.10, s); tgt_elbow_l_rx = lerpf(-0.72, -0.25, s)
					tgt_hand_rx = lerpf(0.45, 1.38, s); tgt_cape_rx = 0.92
				else:
					var r := _ease_out_cubic((au - 0.60) / 0.40)
					tgt_pelvis_y -= lerpf(0.18, 0.0, r); tgt_pelvis_z = lerpf(0.28, 0.0, r)
					tgt_torso_rx = lerpf(0.46, 0.0, r); tgt_head_rx = lerpf(-0.32, 0.0, r)
					tgt_leg_l_rx = lerpf(-0.64, tgt_leg_l_rx, r); tgt_leg_r_rx = lerpf(0.70, tgt_leg_r_rx, r)
					tgt_arm_r_rx = lerpf(-0.22, -0.34, r); tgt_arm_l_rx = lerpf(0.45, 0.16, r)
					tgt_elbow_r_rx = lerpf(-0.10, -0.54, r); tgt_elbow_l_rx = lerpf(-0.25, -0.32, r)
					tgt_hand_rx = lerpf(1.38, 0.0, r)
			4: # Charged Signature Lunge Thrust
				if au < 0.42:
					var w := _ease_in_back(au / 0.42)
					tgt_pelvis_y -= 0.14 * w; tgt_pelvis_z = -0.14 * w
					tgt_pelvis_ry = -0.52 * w; tgt_torso_ry = -0.48 * w; tgt_head_ry = 0.85 * w
					tgt_leg_l_rx = -0.42 * w; tgt_leg_r_rx = 0.48 * w
					tgt_knee_l_rx = 0.45 * w; tgt_knee_r_rx = 0.25 * w
					tgt_arm_r_rx = lerpf(-0.34, -0.18, w); tgt_arm_r_ry = -0.42 * w; tgt_elbow_r_rx = -1.10 * w
					tgt_hand_rx = 0.85 * w
				elif au < 0.66:
					var s := _ease_out_expo((au - 0.42) / 0.24)
					tgt_pelvis_y -= 0.14; tgt_pelvis_z = lerpf(-0.14, 0.36, s)
					tgt_pelvis_ry = lerpf(-0.52, 0.38, s); tgt_torso_rx = 0.34 * s; tgt_torso_ry = lerpf(-0.48, 0.42, s)
					tgt_head_ry = lerpf(0.85, -0.68, s)
					tgt_leg_l_rx = lerpf(-0.42, -0.72, s); tgt_leg_r_rx = lerpf(0.48, 0.76, s)
					tgt_arm_r_rx = lerpf(-0.18, -1.48, s); tgt_arm_r_ry = lerpf(-0.42, 0.12, s); tgt_elbow_r_rx = lerpf(-1.10, -0.05, s)
					tgt_hand_rx = lerpf(0.85, 1.48, s); tgt_arm_l_rx = 0.82 * s; tgt_cape_rx = 0.96
				else:
					var r := _ease_out_cubic((au - 0.66) / 0.34)
					tgt_pelvis_y -= lerpf(0.14, 0.0, r); tgt_pelvis_z = lerpf(0.36, 0.0, r)
					tgt_pelvis_ry = lerpf(0.38, 0.0, r); tgt_torso_rx = lerpf(0.34, 0.0, r); tgt_torso_ry = lerpf(0.42, 0.0, r)
					tgt_head_ry = lerpf(-0.68, 0.0, r)
					tgt_leg_l_rx = lerpf(-0.72, tgt_leg_l_rx, r); tgt_leg_r_rx = lerpf(0.76, tgt_leg_r_rx, r)
					tgt_arm_r_rx = lerpf(-1.48, -0.34, r); tgt_elbow_r_rx = lerpf(-0.05, -0.54, r)
					tgt_hand_rx = lerpf(1.48, 0.0, r); tgt_arm_l_rx = lerpf(0.82, 0.16, r)
			_: # Crisp Pickaxe / Axe / Shovel Mining Strike with real elbow arc!
				if au < 0.34:
					var w := _ease_in_back(au / 0.34)
					tgt_pelvis_y += 0.04 * w; tgt_pelvis_z = -0.06 * w
					tgt_pelvis_ry = -0.22 * w; tgt_torso_rx = -0.22 * w; tgt_torso_ry = -0.24 * w
					tgt_head_ry = 0.38 * w
					tgt_arm_r_rx = lerpf(-0.34, -2.42, w); tgt_elbow_r_rx = lerpf(-0.54, -0.92, w)
					tgt_arm_l_rx = lerpf(0.10, -0.92, w); tgt_elbow_l_rx = -0.52 * w
					tgt_hand_rx = -0.15 * w
				elif au < 0.62:
					var s := _ease_out_expo((au - 0.34) / 0.28)
					tgt_pelvis_y -= lerpf(-0.04, 0.12, s); tgt_pelvis_z = lerpf(-0.06, 0.16, s)
					tgt_pelvis_ry = lerpf(-0.22, 0.24, s); tgt_torso_rx = lerpf(-0.22, 0.32, s); tgt_torso_ry = lerpf(-0.24, 0.24, s)
					tgt_head_ry = lerpf(0.38, -0.38, s)
					tgt_arm_r_rx = lerpf(-2.42, -0.96, s); tgt_elbow_r_rx = lerpf(-0.92, -0.14, s)
					tgt_arm_l_rx = lerpf(-0.92, 0.44, s); tgt_elbow_l_rx = -0.30
					tgt_hand_rx = lerpf(-0.15, 0.22, s)
				else:
					var r := _ease_out_cubic((au - 0.62) / 0.38)
					tgt_pelvis_y -= lerpf(0.12, 0.0, r); tgt_pelvis_z = lerpf(0.16, 0.0, r)
					tgt_pelvis_ry = lerpf(0.24, 0.0, r); tgt_torso_rx = lerpf(0.32, 0.0, r); tgt_torso_ry = lerpf(0.24, 0.0, r)
					tgt_head_ry = lerpf(-0.38, 0.0, r)
					tgt_arm_r_rx = lerpf(-0.96, -0.34, r); tgt_elbow_r_rx = lerpf(-0.14, -0.54, r)
					tgt_arm_l_rx = lerpf(0.44, 0.16, r); tgt_elbow_l_rx = lerpf(-0.30, -0.32, r)
					tgt_hand_rx = lerpf(0.22, 0.0, r)

	# Frame-rate-independent exponential damping (consistent silky motion at 30/60/120 FPS!)
	var rate := 28.0 if _attack_t > 0.0 else 16.0
	var k := 1.0 - exp(-rate * delta)
	pelvis.position.y = lerpf(pelvis.position.y, tgt_pelvis_y, k)
	pelvis.position.z = lerpf(pelvis.position.z, tgt_pelvis_z, k)
	pelvis.rotation.x = tgt_pelvis_rx if state == "roll" else lerpf(pelvis.rotation.x, tgt_pelvis_rx, k)
	pelvis.rotation.y = lerpf(pelvis.rotation.y, tgt_pelvis_ry, k)
	torso.rotation.x = lerpf(torso.rotation.x, tgt_torso_rx, k)
	torso.rotation.y = lerpf(torso.rotation.y, tgt_torso_ry, k)
	head.rotation.x = lerpf(head.rotation.x, tgt_head_rx, k)
	head.rotation.y = lerpf(head.rotation.y, tgt_head_ry, k)
	arm_l.rotation.x = lerpf(arm_l.rotation.x, tgt_arm_l_rx, k)
	arm_l.rotation.y = lerpf(arm_l.rotation.y, tgt_arm_l_ry, k)
	arm_l.rotation.z = lerpf(arm_l.rotation.z, tgt_arm_l_rz, k)
	arm_r.rotation.x = lerpf(arm_r.rotation.x, tgt_arm_r_rx, k)
	arm_r.rotation.y = lerpf(arm_r.rotation.y, tgt_arm_r_ry, k)
	arm_r.rotation.z = lerpf(arm_r.rotation.z, tgt_arm_r_rz, k)
	if forearm_l != null:
		forearm_l.rotation.x = lerpf(forearm_l.rotation.x, tgt_elbow_l_rx, k)
	if forearm_r != null:
		forearm_r.rotation.x = lerpf(forearm_r.rotation.x, tgt_elbow_r_rx, k)
	if hand_socket != null:
		hand_socket.rotation.x = lerpf(hand_socket.rotation.x, tgt_hand_rx, k)
		hand_socket.rotation.y = lerpf(hand_socket.rotation.y, tgt_hand_ry, k)
		hand_socket.rotation.z = lerpf(hand_socket.rotation.z, tgt_hand_rz, k)
	leg_l.rotation.x = lerpf(leg_l.rotation.x, tgt_leg_l_rx, k)
	leg_r.rotation.x = lerpf(leg_r.rotation.x, tgt_leg_r_rx, k)
	if shin_l != null:
		shin_l.rotation.x = lerpf(shin_l.rotation.x, tgt_knee_l_rx, k)
	if shin_r != null:
		shin_r.rotation.x = lerpf(shin_r.rotation.x, tgt_knee_r_rx, k)
	cape_pivot.rotation.x = lerpf(cape_pivot.rotation.x, tgt_cape_rx, k)
