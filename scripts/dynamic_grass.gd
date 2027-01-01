class_name DynamicGrass
extends Node3D

# =========================================================================
# TERARIUM — HYTALE PAINTED FLORA & MEADOW CARPET ENGINE!
# (Matches Hytale refs 1, 4, 6 — NOT bare Minecraft plains, NOT spiky clutter!)
# - Clusters lush 32x32 painted Hytale tall grass tufts, leafy red-berry bushes,
#   white daisy patches & lavender/coral flower clusters organically on voxel tops!
# - Leaves natural velvet-green meadow clearings so stepped Hytale terraces shine!
# - Zero-allocation pooled 16x16m tiles + WorldShadowMap + hero cube push-bending!
# =========================================================================

const TILE_SIZE := 16.0
const TILE_RADIUS := 3  # Pruned circle (~105m diameter around player)

var _flora_mat: ShaderMaterial
var _bush_mat: ShaderMaterial
var _world: Node

var _tiles: Dictionary = {}
var _pool: Array[Dictionary] = []
var _build_queue: Array[Vector2i] = []
var _last_center_tile := Vector2i(999999, 999999)
var _clearings: Array[Dictionary] = [] # [{pos: Vector2, r2: float}]
var tiles_visible_count := 0

func add_clearing(world_pos: Vector3, radius := 1.45) -> void:
	var p2 := Vector2(world_pos.x, world_pos.z)
	_clearings.append({"pos": p2, "r2": radius * radius})
	# Rebuild any loaded tiles overlapping the clearing immediately!
	var r_i := int(ceil(radius)) + 1
	var seen: Dictionary = {}
	for dx in [-r_i, 0, r_i]:
		for dz in [-r_i, 0, r_i]:
			var tc := Vector2i(floori((world_pos.x + float(dx)) / TILE_SIZE), floori((world_pos.z + float(dz)) / TILE_SIZE))
			if _tiles.has(tc) and not seen.has(tc):
				seen[tc] = true
				_rebuild_tile_existing(tc)

func initialize(start_pos: Vector3, world_ref: Node) -> void:
	name = "HytaleFloraCarpet"
	_world = world_ref

	var atlas := load("res://assets/textures/hytale_atlas.png")

	_flora_mat = ShaderMaterial.new()
	_flora_mat.shader = load("res://shaders/hytale_foliage.gdshader")
	_flora_mat.set_shader_parameter("atlas_tex", atlas)
	_flora_mat.set_shader_parameter("sun_dir", WorldMath.SUN_DIR)
	_flora_mat.set_shader_parameter("wind_strength", 0.08)
	_flora_mat.set_shader_parameter("hero_push", 0.90)
	_flora_mat.set_shader_parameter("fade_start", 36.0)
	_flora_mat.set_shader_parameter("fade_end", 56.0)
	_flora_mat.set_shader_parameter("fog_color", Color(0.56, 0.82, 0.96))
	_flora_mat.set_shader_parameter("fog_start", 74.0)
	_flora_mat.set_shader_parameter("fog_end", 158.0)

	_bush_mat = ShaderMaterial.new()
	_bush_mat.shader = load("res://shaders/hytale_foliage.gdshader")
	_bush_mat.set_shader_parameter("atlas_tex", atlas)
	_bush_mat.set_shader_parameter("wind_strength", 0.045)
	_bush_mat.set_shader_parameter("hero_push", 0.35)
	_bush_mat.set_shader_parameter("fade_start", 56.0)
	_bush_mat.set_shader_parameter("fade_end", 80.0)
	_bush_mat.set_shader_parameter("fog_color", Color(0.56, 0.82, 0.96))
	_bush_mat.set_shader_parameter("fog_start", 74.0)
	_bush_mat.set_shader_parameter("fog_end", 158.0)

	sync_shadow_map()

	var ctile := _pos_to_tile(start_pos)
	_last_center_tile = ctile
	for dz in range(-TILE_RADIUS, TILE_RADIUS + 1):
		for dx in range(-TILE_RADIUS, TILE_RADIUS + 1):
			if dx * dx + dz * dz > 9:
				continue
			_build_tile_now(Vector2i(ctile.x + dx, ctile.y + dz))

func sync_shadow_map() -> void:
	if _world == null:
		return
	var sm: Variant = _world.get("shadow_map")
	if sm == null or sm.get("texture") == null:
		return
	var tex: Texture2D = sm.get("texture")
	var rect: Vector4 = sm.call("get_origin_and_inv_size")
	if _flora_mat != null:
		_flora_mat.set_shader_parameter("shadow_map", tex)
		_flora_mat.set_shader_parameter("shadow_rect", rect)
	if _bush_mat != null:
		_bush_mat.set_shader_parameter("shadow_map", tex)
		_bush_mat.set_shader_parameter("shadow_rect", rect)

func set_hero_position(pos: Vector3) -> void:
	if _flora_mat != null:
		_flora_mat.set_shader_parameter("hero_pos", pos)
	if _bush_mat != null:
		_bush_mat.set_shader_parameter("hero_pos", pos)

func set_time_of_day_colors(tod_light: Color, tod_shadow: Color, fog_col: Color) -> void:
	for mat in [_flora_mat, _bush_mat]:
		if mat != null:
			mat.set_shader_parameter("tod_light", tod_light)
			mat.set_shader_parameter("tod_shadow", tod_shadow)
			mat.set_shader_parameter("fog_color", fog_col)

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
			if d.x * d.x + d.y * d.y <= 9:
				_build_tile_now(tc)

	if active_cam != null:
		_cull_tiles_to_camera(active_cam)

func _reconcile_tiles(center: Vector2i, build_immediately: bool) -> void:
	var to_pool: Array[Vector2i] = []
	for key in _tiles.keys():
		var tc: Vector2i = key
		var d := tc - center
		if d.x * d.x + d.y * d.y > 11:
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
				if dx * dx + dz * dz > 9:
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
		elif dist > 16.0:
			var dot_f := flat.dot(cam_fwd) / dist
			if dot_f < 0.12:
				show = false
		node.visible = show
		if show:
			vis += 1
	tiles_visible_count = vis

func _make_empty_mmi(parent: Node3D, label: String, mesh: ArrayMesh, mat: Material) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = 0
	var mmi := MultiMeshInstance3D.new()
	mmi.name = label
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.layers = 1
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mmi)
	return mmi

func _fill_mmi(mmi: MultiMeshInstance3D, xforms: Array[Transform3D]) -> void:
	var mm := mmi.multimesh
	mm.instance_count = xforms.size()
	for i in range(xforms.size()):
		mm.set_instance_transform(i, xforms[i])
	mmi.visible = not xforms.is_empty()

func on_voxel_changed(wx: int, _wy: int, wz: int, _old_id := 0, _new_id := 0) -> void:
	var tc := Vector2i(floori(float(wx) / TILE_SIZE), floori(float(wz) / TILE_SIZE))
	if _tiles.has(tc):
		_rebuild_tile_existing(tc)

func _rebuild_tile_existing(tc: Vector2i) -> void:
	var old_rec: Dictionary = _tiles[tc]
	_tiles.erase(tc)
	_pool.append(old_rec)
	_build_tile_now(tc)

func _build_tile_now(tc: Vector2i) -> void:
	var ox := tc.x * int(TILE_SIZE)
	var oz := tc.y * int(TILE_SIZE)
	var grass_x: Array[Transform3D] = []
	var bush_x: Array[Transform3D] = []
	var daisy_x: Array[Transform3D] = []
	var lav_x: Array[Transform3D] = []

	var has_cm := (_world != null and _world.has_method("get_top_surface_info"))
	var wg_ctx: WorldGenContext = _world.get("ctx") as WorldGenContext if _world != null else null
	var col_cache: ColumnCache = wg_ctx.get_or_build_column(tc.x, tc.y) if wg_ctx != null else null
	var loaded_samples := 0
	var biome_eligible := 0
	var avg_y := 0.0
	var avg_cnt := 0

	for lz in range(int(TILE_SIZE)):
		var wz := oz + lz
		for lx in range(int(TILE_SIZE)):
			var wx := ox + lx
			if col_cache != null:
				var bid := col_cache.get_biome(lx, lz)
				if bid != BiomeDef.ZONE1_EMERALD and bid != BiomeDef.ZONE1_AUTUMN:
					continue
			biome_eligible += 1

			var h := 0.0
			var top_vid := VoxelIds.EMERALD_GRASS
			if has_cm:
				var info: Dictionary = _world.call("get_top_surface_info", wx, wz)
				if not bool(info["loaded"]):
					continue
				loaded_samples += 1
				top_vid = int(info["vid"])
				if not VoxelIds.is_grass_top(top_vid):
					continue
				h = float(info["y"])
			else:
				h = WorldMath.get_height(float(wx) + 0.5, float(wz) + 0.5)
				if h <= float(WorldGenContext.SEA_LEVEL) + 1.0:
					continue

			avg_y += h
			avg_cnt += 1
			var fx := float(wx) + 0.5
			var fz := float(wz) + 0.5

			# Keep immediate spawn center and campfire clearings free of clipping flora!
			if Vector2(fx - WorldMath.PLAYER_SPAWN_XZ.x, fz - WorldMath.PLAYER_SPAWN_XZ.y).length() < 2.2:
				continue
			if not _clearings.is_empty():
				var in_clear := false
				for cl in _clearings:
					var cp: Vector2 = cl["pos"]
					var ddx := fx - cp.x
					var ddz := fz - cp.y
					if ddx * ddx + ddz * ddz <= float(cl["r2"]):
						in_clear = true
						break
				if in_clear:
					continue

			# Lush, organic Hytale meadow distribution (dense rolling tufts + wildflower patches + berry bushes!)
			var clump := sin(fx * 0.16 + cos(fz * 0.14) * 1.4) * cos(fz * 0.17 - sin(fx * 0.13) * 1.2)
			var r := _hash_cell(wx, wz, 17)
			var yaw := _hash_cell(wx, wz, 29) * TAU
			var jx := (_hash_cell(wx, wz, 41) - 0.5) * 0.42
			var jz := (_hash_cell(wx, wz, 53) - 0.5) * 0.42
			var pos := Vector3(fx + jx, h - 0.02, fz + jz)

			if r < (0.58 + clump * 0.24):
				var sx := 0.85 + _hash_cell(wx, wz, 61) * 0.42
				var sy := 0.65 + _hash_cell(wx, wz, 71) * 0.62
				grass_x.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(sx, sy, sx)), pos))
			elif clump > 0.18 and r > 0.905:
				var bs := 0.78 + _hash_cell(wx, wz, 83) * 0.40
				bush_x.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(bs, bs, bs)), pos))
			elif r > 0.855 and r <= 0.885:
				var ds := 0.82 + _hash_cell(wx, wz, 97) * 0.34
				daisy_x.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(ds, ds, ds)), pos))
			elif r > 0.825 and r <= 0.855:
				var ls := 0.84 + _hash_cell(wx, wz, 109) * 0.34
				lav_x.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(ls, ls, ls)), pos))

	# If chunks for this grass tile haven't streamed in yet, re-queue to retry once chunks arrive!
	# (Non-grass biomes like Desert/Tundra have biome_eligible == 0 and finish immediately.)
	if has_cm and biome_eligible >= 32 and loaded_samples < 32:
		if not _build_queue.has(tc) and _build_queue.size() < 32:
			_build_queue.append(tc)
		return

	var rec: Dictionary
	if not _pool.is_empty():
		rec = _pool.pop_back()
		(rec["node"] as Node3D).visible = true
	else:
		var node := Node3D.new()
		add_child(node)
		rec = {
			"node": node,
			"g_mmi": _make_empty_mmi(node, "TallGrass", TreeMeshes.get_hytale_grass_card(), _flora_mat),
			"b_mmi": _make_empty_mmi(node, "BerryBushes", TreeMeshes.get_hytale_bush_card(), _bush_mat),
			"d_mmi": _make_empty_mmi(node, "WhiteDaisies", TreeMeshes.get_hytale_daisy_card(), _flora_mat),
			"l_mmi": _make_empty_mmi(node, "LavenderBlooms", TreeMeshes.get_hytale_lavender_card(), _flora_mat),
			"center": Vector3.ZERO,
		}

	_fill_mmi(rec["g_mmi"] as MultiMeshInstance3D, grass_x)
	_fill_mmi(rec["b_mmi"] as MultiMeshInstance3D, bush_x)
	_fill_mmi(rec["d_mmi"] as MultiMeshInstance3D, daisy_x)
	_fill_mmi(rec["l_mmi"] as MultiMeshInstance3D, lav_x)

	var mid_h := (avg_y / float(avg_cnt)) if avg_cnt > 0 else 36.0
	rec["center"] = Vector3(float(ox) + 8.0, mid_h, float(oz) + 8.0)
	_tiles[tc] = rec
