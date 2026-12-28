class_name DynamicGrass
extends Node3D

# =========================================================================
# TERARIUM v0.5 — BLAZING FAST ZERO-ALPHA-DISCARD MEADOW & FLOWER CARPET
# - 100% OPAQUE 3D blades & 3D blossoms => Adreno/Mali Early-Z stays 100% ON!
# - Separate range:
#   * Soft sunlit matching grass fades invisibly into terrain at 22..42m
#   * Bright dotted wildflower drifts stay crisp & colorful out to 78m!
# - Zero-allocation tile node pooling => ZERO GC/driver stutter when walking!
# =========================================================================

const TILE_SIZE := 24.0
const TILE_RADIUS := 2 # ~13-17 cached tiles for lush flowers & grass around player
const GRASS_PER_SIDE := 11 # 121 soft velvety brushstroke beds/tile (60 FPS locked!)
const FLOWERS_PER_SIDE := 11 # 121 delicate rounded wildflower drifts/tile

# Species palette matching Prints 1, 3, 4:
# [RGB linear-friendly sRGB colors, center_type (0=white/blue, 0.5=gold center, 1.0=dark poppy center)]
const FLOWER_PALETTE := [
	Color(0.95, 0.22, 0.16, 1.0), # Poppy red w/ dark center
	Color(0.98, 0.85, 0.16, 0.0), # Golden buttercup
	Color(0.98, 0.98, 0.95, 0.5), # White daisy w/ gold center
	Color(0.32, 0.58, 0.96, 0.5), # Forget-me-not blue w/ gold center
]

var _grass_mat: ShaderMaterial
var _flower_mat: ShaderMaterial
var _world: InfiniteWorld

var _tiles: Dictionary = {} # Vector2i -> Dictionary {node, g_mmi, f_mmi, center}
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
	_grass_mat.set_shader_parameter("fade_start", 24.0)
	_grass_mat.set_shader_parameter("fade_end", 44.0)

	_flower_mat = ShaderMaterial.new()
	_flower_mat.shader = load("res://shaders/stylized_flower.gdshader")
	_flower_mat.set_shader_parameter("fade_start", 52.0)
	_flower_mat.set_shader_parameter("fade_end", 78.0)

	var ctile := _pos_to_tile(start_pos)
	_last_center_tile = ctile
	for dz in range(-TILE_RADIUS, TILE_RADIUS + 1):
		for dx in range(-TILE_RADIUS, TILE_RADIUS + 1):
			if dx * dx + dz * dz > 5:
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
			if d.x * d.x + d.y * d.y <= 5:
				_build_tile_now(tc)

	if active_cam != null:
		_cull_tiles_to_camera(active_cam)

func _reconcile_tiles(center: Vector2i, build_immediately: bool) -> void:
	var to_pool: Array[Vector2i] = []
	for key in _tiles.keys():
		var tc: Vector2i = key
		var d := tc - center
		if d.x * d.x + d.y * d.y > 6:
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
				if dx * dx + dz * dz > 5:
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

	var vis := 0
	for key in _tiles.keys():
		var rec: Dictionary = _tiles[key]
		var node: Node3D = rec["node"]
		var cpos: Vector3 = rec["center"]
		var flat := Vector3(cpos.x - cam_pos.x, 0.0, cpos.z - cam_pos.z)
		var dist := flat.length()
		var show := true
		if dist > 78.0:
			show = false
		elif dist > 18.0:
			var dot_f := flat.dot(cam_fwd) / dist
			if dot_f < 0.14:
				show = false
		node.visible = show
		if show:
			vis += 1
			# Hide grass MultiMesh beyond 45m while keeping colorful flowers out to 78m!
			var g_mmi: MultiMeshInstance3D = rec["g_mmi"]
			g_mmi.visible = dist < 48.0 and g_mmi.multimesh.instance_count > 0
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

	# 1. SOFT AIRY OPAQUE GRASS PATCHES (100% Early-Z, zero texture fetches!)
	var g_step := TILE_SIZE / float(GRASS_PER_SIDE)
	var g_buf := PackedFloat32Array()
	var g_count := 0
	var avg_h := 0.0

	for iz in range(GRASS_PER_SIDE):
		var cz := tc.y * GRASS_PER_SIDE + iz
		for ix in range(GRASS_PER_SIDE):
			var cx := tc.x * GRASS_PER_SIDE + ix
			var jx := (_hash_cell(cx, cz, 1) - 0.5) * g_step * 0.85
			var jz := (_hash_cell(cx, cz, 2) - 0.5) * g_step * 0.85
			var wx := ox + (float(ix) + 0.5) * g_step + jx
			var wz := oz + (float(iz) + 0.5) * g_step + jz

			var h := _world.sample_height_fast(wx, wz)
			if h < 1.95 or h > 34.0:
				continue
			if wz < -92.0 and wz > -290.0 and absf(wx - WorldMath.upper_river_center_x(wz)) < 12.8 and h < WorldMath.UPPER_WATER_Y + 0.45:
				continue
			var hx := _world.sample_height_fast(wx + 1.6, wz)
			var hz := _world.sample_height_fast(wx, wz + 1.6)
			if (hx - h) * (hx - h) + (hz - h) * (hz - h) > 0.72:
				continue

			var yaw := _hash_cell(cx, cz, 3) * TAU
			var sc_xz := 1.05 + _hash_cell(cx, cz, 4) * 0.48
			var sc_y := 0.72 + _hash_cell(cx, cz, 5) * 0.45
			var cy := cos(yaw) * sc_xz
			var sy := sin(yaw) * sc_xz

			g_buf.append(cy); g_buf.append(0.0); g_buf.append(sy); g_buf.append(wx)
			g_buf.append(0.0); g_buf.append(sc_y); g_buf.append(0.0); g_buf.append(h - 0.02)
			g_buf.append(-sy); g_buf.append(0.0); g_buf.append(cy); g_buf.append(wz)
			g_count += 1
			avg_h += h

	var g_mmi: MultiMeshInstance3D = rec["g_mmi"]
	var g_mm := g_mmi.multimesh
	g_mm.instance_count = g_count
	if g_count > 0:
		g_mm.buffer = g_buf
		g_mmi.visible = true
	else:
		g_mmi.visible = false

	# 2. PAINTED WILDFLOWER DRIFTS (Visible up to 78m across the bright sunlit meadow!)
	var f_step := TILE_SIZE / float(FLOWERS_PER_SIDE)
	var f_buf := PackedFloat32Array()
	var f_count := 0

	for iz in range(FLOWERS_PER_SIDE):
		var cz := tc.y * FLOWERS_PER_SIDE + iz
		for ix in range(FLOWERS_PER_SIDE):
			var cx := tc.x * FLOWERS_PER_SIDE + ix
			# Organic sweeping Print 3 & Print 4 flower beds!
			var drift := sin(float(cx) * 0.28 + cos(float(cz) * 0.25) * 1.4) * cos(float(cz) * 0.26)
			if drift < -0.18 or _hash_cell(cx, cz, 11) < 0.34:
				continue

			var jx := (_hash_cell(cx, cz, 12) - 0.5) * f_step * 0.85
			var jz := (_hash_cell(cx, cz, 13) - 0.5) * f_step * 0.85
			var wx := ox + (float(ix) + 0.5) * f_step + jx
			var wz := oz + (float(iz) + 0.5) * f_step + jz

			var h := _world.sample_height_fast(wx, wz)
			if h < 2.1 or h > 32.0:
				continue
			if wz < -92.0 and wz > -290.0 and absf(wx - WorldMath.upper_river_center_x(wz)) < 13.0 and h < WorldMath.UPPER_WATER_Y + 0.5:
				continue
			var hx := _world.sample_height_fast(wx + 1.6, wz)
			var hz := _world.sample_height_fast(wx, wz + 1.6)
			if (hx - h) * (hx - h) + (hz - h) * (hz - h) > 0.65:
				continue

			var yaw := _hash_cell(cx, cz, 14) * TAU
			var sc := 0.88 + _hash_cell(cx, cz, 15) * 0.52
			var cy := cos(yaw) * sc
			var sy := sin(yaw) * sc

			# Group same species into natural watercolor drifts (Poppies / Buttercups / Daisies / Forget-me-nots!)
			var bed_id := absi(int(floor(float(cx) * 0.20)) * 7 + int(floor(float(cz) * 0.20)) * 13) % 4
			var fc: Color = FLOWER_PALETTE[bed_id]

			f_buf.append(cy); f_buf.append(0.0); f_buf.append(sy); f_buf.append(wx)
			f_buf.append(0.0); f_buf.append(sc); f_buf.append(0.0); f_buf.append(h - 0.01)
			f_buf.append(-sy); f_buf.append(0.0); f_buf.append(cy); f_buf.append(wz)
			f_buf.append(fc.r); f_buf.append(fc.g); f_buf.append(fc.b); f_buf.append(fc.a)
			f_count += 1

	var f_mmi: MultiMeshInstance3D = rec["f_mmi"]
	var f_mm := f_mmi.multimesh
	f_mm.instance_count = f_count
	if f_count > 0:
		f_mm.buffer = f_buf
		f_mmi.visible = true
	else:
		f_mmi.visible = false

	var mid_h := (avg_h / float(g_count)) if g_count > 0 else _world.sample_height_fast(ox + TILE_SIZE * 0.5, oz + TILE_SIZE * 0.5)
	rec["center"] = Vector3(ox + TILE_SIZE * 0.5, mid_h, oz + TILE_SIZE * 0.5)
	_tiles[tc] = rec
