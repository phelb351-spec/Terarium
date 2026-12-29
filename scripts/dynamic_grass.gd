class_name DynamicGrass
extends Node3D

# =========================================================================
# TERARIUM v0.9 — ULTRA-DENSE PASTEL GRASS SEA + TWO-TIER LOD (60 FPS!)
# - 18m x 18m tiles with 16x16 = 256 overlapping 2.15m criss-cross beds!
#   (= ~34 overlapping pastel blades per m^2 => CANNOT SEE BARE GROUND!)
# - Automatic per-tile LOD swap: near tiles (<30m) use 10-blade lush carpet,
#   mid tiles (30..58m) use 5-blade wide carpet (50% fewer tris at distance!)
# - Short velvety carpet everywhere + taller swaying lush patches via noise!
# =========================================================================

const TILE_SIZE := 18.0
const TILE_RADIUS := 3 # Pruned circle (dx^2+dz^2 <= 8) -> ~25 pooled tiles (~108m diameter)
const GRASS_PER_SIDE := 15 # 225 overlapping 16-blade slender beds/tile (=3600 slender blades/tile -> ZERO bare ground!)
const FLOWERS_PER_SIDE := 10 # 100 delicate rounded wildflower clusters/tile

const FLOWER_PALETTE := [
	Color(0.95, 0.22, 0.16, 1.0), # Poppy red w/ tiny dark dot
	Color(0.98, 0.85, 0.18, 0.0), # Golden buttercup
	Color(0.97, 0.97, 0.94, 0.5), # White daisy w/ gold center
	Color(0.32, 0.60, 0.96, 0.5), # Forget-me-not blue w/ gold center
]

var _grass_mat: ShaderMaterial
var _flower_mat: ShaderMaterial
var _world: InfiniteWorld

var _tiles: Dictionary = {}
var _pool: Array[Dictionary] = []
var _build_queue: Array[Vector2i] = []
var _last_center_tile := Vector2i(999999, 999999)

var tiles_visible_count := 0

func initialize(start_pos: Vector3, world_ref: InfiniteWorld) -> void:
	name = "DynamicGrassCarpet"
	_world = world_ref

	_grass_mat = ShaderMaterial.new()
	_grass_mat.shader = load("res://shaders/stylized_grass.gdshader")
	_grass_mat.set_shader_parameter("macro_wash", load("res://assets/textures/macro_wash.png"))
	_grass_mat.set_shader_parameter("fade_start", 36.0)
	_grass_mat.set_shader_parameter("fade_end", 58.0)

	_flower_mat = ShaderMaterial.new()
	_flower_mat.shader = load("res://shaders/stylized_flower.gdshader")
	_flower_mat.set_shader_parameter("fade_start", 48.0)
	_flower_mat.set_shader_parameter("fade_end", 80.0)

	var ctile := _pos_to_tile(start_pos)
	_last_center_tile = ctile
	for dz in range(-TILE_RADIUS, TILE_RADIUS + 1):
		for dx in range(-TILE_RADIUS, TILE_RADIUS + 1):
			if dx * dx + dz * dz > 8:
				continue
			_build_tile_now(Vector2i(ctile.x + dx, ctile.y + dz))

static func _pos_to_tile(p: Vector3) -> Vector2i:
	return Vector2i(int(floor(p.x / TILE_SIZE)), int(floor(p.z / TILE_SIZE)))

static func _hash_cell(cx: int, cz: int, salt: int) -> float:
	var n := (cx * 374761393 + cz * 668265263 + salt * 1442695041) & 0x7FFFFFFF
	n = ((n ^ (n >> 13)) * 1274126177) & 0x7FFFFFFF
	return float(n & 0xFFFF) / 65535.0

func update_center(focus_pos: Vector3, active_cam: Camera3D, force_all := false) -> void:
	var ctile := _pos_to_tile(focus_pos)
	if force_all or ctile != _last_center_tile:
		_last_center_tile = ctile
		_reconcile_tiles(ctile, force_all)

	if not _build_queue.is_empty():
		var tc: Vector2i = _build_queue.pop_front()
		if not _tiles.has(tc):
			var d := tc - _last_center_tile
			if d.x * d.x + d.y * d.y <= 8:
				_build_tile_now(tc)

	if active_cam != null:
		_cull_tiles_to_camera(active_cam)

func _reconcile_tiles(center: Vector2i, build_immediately: bool) -> void:
	var to_pool: Array[Vector2i] = []
	for key in _tiles.keys():
		var tc: Vector2i = key
		var d := tc - center
		if d.x * d.x + d.y * d.y > 10:
			to_pool.append(tc)
	for tc in to_pool:
		var rec: Dictionary = _tiles[tc]
		(rec["node"] as Node3D).visible = false
		_pool.append(rec)
		_tiles.erase(tc)

	_build_queue.clear()
	for ring in range(0, TILE_RADIUS + 1):
		for dz in range(-ring, ring + 1):
			for dx in range(-ring, ring + 1):
				if maxi(absi(dx), absi(dz)) != ring:
					continue
				if dx * dx + dz * dz > 8:
					continue
				var tc := Vector2i(center.x + dx, center.y + dz)
				if not _tiles.has(tc):
					if build_immediately:
						_build_tile_now(tc)
					else:
						_build_queue.append(tc)

func _cull_tiles_to_camera(cam: Camera3D) -> void:
	var cam_pos := cam.global_position
	var cam_fwd := -cam.global_basis.z
	cam_fwd.y = 0.0
	if cam_fwd.length_squared() > 0.001:
		cam_fwd = cam_fwd.normalized()

	var near_mesh := TreeMeshes.get_grass_patch()
	var far_mesh := TreeMeshes.get_grass_patch_far()

	var vis := 0
	for key in _tiles.keys():
		var rec: Dictionary = _tiles[key]
		var node: Node3D = rec["node"]
		var cpos: Vector3 = rec["center"]
		var flat := Vector3(cpos.x - cam_pos.x, 0.0, cpos.z - cam_pos.z)
		var dist := flat.length()
		var show := true
		if dist > 80.0:
			show = false
		elif dist > 16.0:
			var dot_f := flat.dot(cam_fwd) / dist
			if dot_f < 0.14:
				show = false
		node.visible = show
		if show:
			vis += 1
			var g_mmi: MultiMeshInstance3D = rec["g_mmi"]
			var g_show := dist < 58.0 and g_mmi.multimesh.instance_count > 0
			g_mmi.visible = g_show
			if g_show:
				# Two-tier GPU triangle LOD: 16-blade slender carpet <23m, 8-blade wide carpet 23..56m!
				var want_mesh := near_mesh if dist < 23.0 else far_mesh
				if g_mmi.multimesh.mesh != want_mesh:
					g_mmi.multimesh.mesh = want_mesh
			var f_mmi: MultiMeshInstance3D = rec["f_mmi"]
			f_mmi.visible = f_mmi.multimesh.instance_count > 0
	tiles_visible_count = vis

func _acquire_tile_record() -> Dictionary:
	if not _pool.is_empty():
		return _pool.pop_back()

	var tile_root := Node3D.new()
	add_child(tile_root)

	var g_mm := MultiMesh.new()
	g_mm.transform_format = MultiMesh.TRANSFORM_3D
	g_mm.mesh = TreeMeshes.get_grass_patch()

	var g_mmi := MultiMeshInstance3D.new()
	g_mmi.multimesh = g_mm
	g_mmi.material_override = _grass_mat
	g_mmi.layers = 1
	g_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tile_root.add_child(g_mmi)

	var f_mm := MultiMesh.new()
	f_mm.transform_format = MultiMesh.TRANSFORM_3D
	f_mm.use_custom_data = true
	f_mm.mesh = TreeMeshes.get_flower_card()

	var f_mmi := MultiMeshInstance3D.new()
	f_mmi.multimesh = f_mm
	f_mmi.material_override = _flower_mat
	f_mmi.layers = 1
	f_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tile_root.add_child(f_mmi)

	return {"node": tile_root, "g_mmi": g_mmi, "f_mmi": f_mmi, "center": Vector3.ZERO}

func _build_tile_now(tc: Vector2i) -> void:
	var ox := float(tc.x) * TILE_SIZE
	var oz := float(tc.y) * TILE_SIZE

	var rec := _acquire_tile_record()
	var tile_root: Node3D = rec["node"]
	tile_root.name = "GrassTile_%d_%d" % [tc.x, tc.y]
	tile_root.visible = true

	var max_g := GRASS_PER_SIDE * GRASS_PER_SIDE
	var g_buf := PackedFloat32Array()
	g_buf.resize(max_g * 12)
	var g_count := 0
	var gi := 0
	var avg_h := 0.0
	var g_step := TILE_SIZE / float(GRASS_PER_SIDE)

	for iz in range(GRASS_PER_SIDE):
		var cz := tc.y * GRASS_PER_SIDE + iz
		for ix in range(GRASS_PER_SIDE):
			var cx := tc.x * GRASS_PER_SIDE + ix
			var jx := (_hash_cell(cx, cz, 1) - 0.5) * g_step * 0.72
			var jz := (_hash_cell(cx, cz, 2) - 0.5) * g_step * 0.72
			var wx := ox + (float(ix) + 0.5) * g_step + jx
			var wz := oz + (float(iz) + 0.5) * g_step + jz

			var h := _world.sample_height_fast(wx, wz)
			if h < 1.25 or h > 44.0:
				continue
			if wz < -92.0 and wz > -290.0 and absf(wx - WorldMath.upper_river_center_x(wz)) < 12.8 and h < WorldMath.UPPER_WATER_Y + 0.45:
				continue
			var hx := _world.sample_height_fast(wx + 1.5, wz)
			var hz := _world.sample_height_fast(wx, wz + 1.5)
			if (hx - h) * (hx - h) + (hz - h) * (hz - h) > 1.30:
				continue

			# Short velvety pastel carpet EVERYWHERE + natural TALL lush swaying meadows!
			var tall_wave := sin(wx * 0.09 + cos(wz * 0.08) * 1.45) * cos(wz * 0.085)
			var is_tall := clampf((tall_wave - 0.18) * 2.1, 0.0, 1.0)
			var sc_y := lerpf(0.76 + _hash_cell(cx, cz, 5) * 0.24, 1.38 + _hash_cell(cx, cz, 6) * 0.48, is_tall)

			var yaw := _hash_cell(cx, cz, 3) * TAU
			var sc_xz := 1.04 + _hash_cell(cx, cz, 4) * 0.30
			var cy := cos(yaw) * sc_xz
			var sy := sin(yaw) * sc_xz

			g_buf[gi] = cy; g_buf[gi + 1] = 0.0; g_buf[gi + 2] = sy; g_buf[gi + 3] = wx
			g_buf[gi + 4] = 0.0; g_buf[gi + 5] = sc_y; g_buf[gi + 6] = 0.0; g_buf[gi + 7] = h - 0.04
			g_buf[gi + 8] = -sy; g_buf[gi + 9] = 0.0; g_buf[gi + 10] = cy; g_buf[gi + 11] = wz
			gi += 12
			g_count += 1
			avg_h += h

	var g_mmi: MultiMeshInstance3D = rec["g_mmi"]
	var g_mm := g_mmi.multimesh
	g_mm.instance_count = g_count
	if g_count > 0:
		g_buf.resize(g_count * 12)
		g_mm.buffer = g_buf
		g_mmi.visible = true
	else:
		g_mmi.visible = false

	# Vibrant wildflower drifts peeking right above the velvety pastel grass!
	var max_f := FLOWERS_PER_SIDE * FLOWERS_PER_SIDE
	var f_buf := PackedFloat32Array()
	f_buf.resize(max_f * 16)
	var f_count := 0
	var fi := 0
	var f_step := TILE_SIZE / float(FLOWERS_PER_SIDE)

	for iz in range(FLOWERS_PER_SIDE):
		var cz := tc.y * FLOWERS_PER_SIDE + iz
		for ix in range(FLOWERS_PER_SIDE):
			var cx := tc.x * FLOWERS_PER_SIDE + ix
			var drift := sin(float(cx) * 0.26 + cos(float(cz) * 0.24) * 1.4) * cos(float(cz) * 0.25)
			if drift < -0.20 or _hash_cell(cx, cz, 11) < 0.30:
				continue

			var jx := (_hash_cell(cx, cz, 12) - 0.5) * f_step * 0.85
			var jz := (_hash_cell(cx, cz, 13) - 0.5) * f_step * 0.85
			var wx := ox + (float(ix) + 0.5) * f_step + jx
			var wz := oz + (float(iz) + 0.5) * f_step + jz

			var h := _world.sample_height_fast(wx, wz)
			if h < 1.65 or h > 36.0:
				continue
			if wz < -92.0 and wz > -290.0 and absf(wx - WorldMath.upper_river_center_x(wz)) < 13.0 and h < WorldMath.UPPER_WATER_Y + 0.5:
				continue
			var hx := _world.sample_height_fast(wx + 1.5, wz)
			var hz := _world.sample_height_fast(wx, wz + 1.5)
			if (hx - h) * (hx - h) + (hz - h) * (hz - h) > 0.90:
				continue

			var tall_wave := sin(wx * 0.09 + cos(wz * 0.08) * 1.45) * cos(wz * 0.085)
			var is_tall := clampf((tall_wave - 0.18) * 2.1, 0.0, 1.0)
			var f_lift := is_tall * 0.14

			var yaw := _hash_cell(cx, cz, 14) * TAU
			var sc := 0.92 + _hash_cell(cx, cz, 15) * 0.45
			var cy := cos(yaw) * sc
			var sy := sin(yaw) * sc

			var bed_id := absi(int(floor(float(cx) * 0.20)) * 7 + int(floor(float(cz) * 0.20)) * 13) % 4
			var fc: Color = FLOWER_PALETTE[bed_id]

			f_buf[fi] = cy; f_buf[fi + 1] = 0.0; f_buf[fi + 2] = sy; f_buf[fi + 3] = wx
			f_buf[fi + 4] = 0.0; f_buf[fi + 5] = sc; f_buf[fi + 6] = 0.0; f_buf[fi + 7] = h + f_lift
			f_buf[fi + 8] = -sy; f_buf[fi + 9] = 0.0; f_buf[fi + 10] = cy; f_buf[fi + 11] = wz
			f_buf[fi + 12] = fc.r; f_buf[fi + 13] = fc.g; f_buf[fi + 14] = fc.b; f_buf[fi + 15] = fc.a
			fi += 16
			f_count += 1

	var f_mmi: MultiMeshInstance3D = rec["f_mmi"]
	var f_mm := f_mmi.multimesh
	f_mm.instance_count = f_count
	if f_count > 0:
		f_buf.resize(f_count * 16)
		f_mm.buffer = f_buf
		f_mmi.visible = true
	else:
		f_mmi.visible = false

	var mid_h := (avg_h / float(g_count)) if g_count > 0 else _world.sample_height_fast(ox + TILE_SIZE * 0.5, oz + TILE_SIZE * 0.5)
	rec["center"] = Vector3(ox + TILE_SIZE * 0.5, mid_h, oz + TILE_SIZE * 0.5)
	_tiles[tc] = rec
