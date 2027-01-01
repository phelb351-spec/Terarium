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
const TILE_RADIUS := 2  # Pruned circle (~72m diameter — cuts alpha-scissor overdraw ~50% on mobile!)

var _flora_mat: ShaderMaterial
var _bush_mat: ShaderMaterial
var _world: Node

var _tiles: Dictionary = {}
var _tile_flora_cells: Dictionary = {} # Vector2i(tile) -> Dictionary(Vector2i(wx,wz) -> {kind, pos})
var _broken_flora: Dictionary = {}     # Vector2i(wx, wz) -> true
var _pool: Array[Dictionary] = []
var _build_queue: Array[Vector2i] = []
var _last_center_tile := Vector2i(999999, 999999)
var _last_cull_pos := Vector3(999999.0, 999999.0, 999999.0)
var _last_cull_fwd := Vector3.FORWARD
var _cull_frame_accum: int = 99
var _cull_dirty := true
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
	_flora_mat.set_shader_parameter("wind_strength", 0.065)
	_flora_mat.set_shader_parameter("hero_push", 0.35)
	_flora_mat.set_shader_parameter("fade_start", 24.0)
	_flora_mat.set_shader_parameter("fade_end", 36.0)
	_flora_mat.set_shader_parameter("fog_color", Color(0.68, 0.84, 0.93))
	_flora_mat.set_shader_parameter("fog_start", 36.0)
	_flora_mat.set_shader_parameter("fog_end", 82.0)

	_bush_mat = ShaderMaterial.new()
	_bush_mat.shader = load("res://shaders/hytale_foliage.gdshader")
	_bush_mat.set_shader_parameter("atlas_tex", atlas)
	_bush_mat.set_shader_parameter("wind_strength", 0.04)
	_bush_mat.set_shader_parameter("hero_push", 0.20)
	_bush_mat.set_shader_parameter("fade_start", 30.0)
	_bush_mat.set_shader_parameter("fade_end", 44.0)
	_bush_mat.set_shader_parameter("fog_color", Color(0.68, 0.84, 0.93))
	_bush_mat.set_shader_parameter("fog_start", 36.0)
	_bush_mat.set_shader_parameter("fog_end", 82.0)

	sync_shadow_map()

	var ctile := _pos_to_tile(start_pos)
	_last_center_tile = ctile
	for dz in range(-TILE_RADIUS, TILE_RADIUS + 1):
		for dx in range(-TILE_RADIUS, TILE_RADIUS + 1):
			if dx * dx + dz * dz > 5:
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

func raycast_flora(origin: Vector3, dir: Vector3, max_dist := 4.8) -> Dictionary:
	var d := dir.normalized()
	if d.length_squared() < 0.0001:
		return {"hit": false}
	var ctile := _pos_to_tile(origin)
	var best_t := max_dist + 1.0
	var best: Dictionary = {"hit": false}
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var tc := Vector2i(ctile.x + dx, ctile.y + dz)
			if not _tile_flora_cells.has(tc):
				continue
			var cells: Dictionary = _tile_flora_cells[tc]
			for cell_key in cells.keys():
				if _broken_flora.has(cell_key):
					continue
				var info: Dictionary = cells[cell_key]
				var fp: Vector3 = info["pos"]
				var kind: String = String(info["kind"])
				var center := fp + Vector3(0.0, 0.44 if kind == "bush" else 0.34, 0.0)
				var rad := 0.56 if kind == "bush" else 0.44
				var oc := center - origin
				var proj := oc.dot(d)
				if proj < 0.15 or proj > max_dist or proj >= best_t:
					continue
				var perp_sq := oc.length_squared() - proj * proj
				if perp_sq <= rad * rad:
					best_t = proj
					best = {
						"hit": true,
						"cell": cell_key,
						"kind": kind,
						"pos": fp,
						"dist": proj,
					}
	return best

func break_flora_at(cell_xz: Vector2i) -> Dictionary:
	if _broken_flora.has(cell_xz):
		return {"broken": false}
	var tc := Vector2i(floori(float(cell_xz.x) / TILE_SIZE), floori(float(cell_xz.y) / TILE_SIZE))
	if not _tile_flora_cells.has(tc):
		return {"broken": false}
	var cells: Dictionary = _tile_flora_cells[tc]
	if not cells.has(cell_xz):
		return {"broken": false}
	var info: Dictionary = cells[cell_xz]
	_broken_flora[cell_xz] = true
	if _tiles.has(tc):
		_rebuild_tile_existing(tc)
	return {
		"broken": true,
		"cell": cell_xz,
		"kind": String(info["kind"]),
		"pos": info["pos"] as Vector3,
	}

func break_flora_in_arc(origin: Vector3, forward_xz: Vector2, max_range := 2.7) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var fwd := forward_xz.normalized() if forward_xz.length_squared() > 0.001 else Vector2(0.0, -1.0)
	var ctile := _pos_to_tile(origin)
	var dirty_tiles: Dictionary = {}
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var tc := Vector2i(ctile.x + dx, ctile.y + dz)
			if not _tile_flora_cells.has(tc):
				continue
			var cells: Dictionary = _tile_flora_cells[tc]
			for cell_key in cells.keys():
				if _broken_flora.has(cell_key):
					continue
				var info: Dictionary = cells[cell_key]
				var fp: Vector3 = info["pos"]
				if absf(fp.y - origin.y) > 1.8:
					continue
				var d2 := Vector2(fp.x - origin.x, fp.z - origin.z)
				var dist := d2.length()
				if dist <= max_range and dist > 0.05:
					if (d2 / dist).dot(fwd) > 0.20:
						_broken_flora[cell_key] = true
						dirty_tiles[tc] = true
						out.append({"cell": cell_key, "kind": String(info["kind"]), "pos": fp})
						if out.size() >= 5:
							break
			if out.size() >= 5:
				break
		if out.size() >= 5:
			break
	for tc in dirty_tiles.keys():
		if _tiles.has(tc):
			_rebuild_tile_existing(tc as Vector2i)
	return out

func get_loaded_flora_sample() -> Dictionary:
	for tc in _tile_flora_cells.keys():
		var cells: Dictionary = _tile_flora_cells[tc]
		for cell_key in cells.keys():
			if not _broken_flora.has(cell_key):
				var info: Dictionary = cells[cell_key]
				return {"cell": cell_key, "kind": String(info["kind"]), "pos": info["pos"]}
	return {}

func update_center(focus_pos: Vector3, active_cam: Camera3D, force_all := false) -> void:
	var ctile := _pos_to_tile(focus_pos)
	if force_all or ctile != _last_center_tile:
		_last_center_tile = ctile
		_reconcile_tiles(ctile, force_all)
		_cull_dirty = true

	if not _build_queue.is_empty():
		var tc: Vector2i = _build_queue.pop_front()
		if not _tiles.has(tc):
			var d := tc - _last_center_tile
			if d.x * d.x + d.y * d.y <= 5:
				_build_tile_now(tc)
				_cull_dirty = true

	if active_cam != null:
		_cull_tiles_to_camera(active_cam, force_all)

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
		_tile_flora_cells.erase(tc)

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

func _cull_tiles_to_camera(cam: Camera3D, force := false) -> void:
	var cam_pos := cam.global_position
	var cam_fwd := -cam.global_basis.z
	cam_fwd.y = 0.0
	if cam_fwd.length_squared() > 0.001:
		cam_fwd = cam_fwd.normalized()

	_cull_frame_accum += 1
	if not force and not _cull_dirty and _cull_frame_accum < 4:
		if cam_pos.distance_squared_to(_last_cull_pos) < 0.12 and cam_fwd.dot(_last_cull_fwd) > 0.9985:
			return
	_last_cull_pos = cam_pos
	_last_cull_fwd = cam_fwd
	_cull_frame_accum = 0
	_cull_dirty = false

	var vis := 0
	for key in _tiles.keys():
		var rec: Dictionary = _tiles[key]
		var node: Node3D = rec["node"]
		var cpos: Vector3 = rec["center"]
		var flat := Vector3(cpos.x - cam_pos.x, 0.0, cpos.z - cam_pos.z)
		var dist := flat.length()
		var show := true
		if dist > 48.0:
			show = false
		elif dist > 14.0:
			var dot_f := flat.dot(cam_fwd) / dist
			if dot_f < 0.14:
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

func _make_flora_batch_mi(parent: Node3D, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = "FloraBatch"
	mi.material_override = mat
	mi.layers = 1
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

static func _append_star_tuft(st: SurfaceTool, xf: Transform3D, uv_rect: Rect2, width: float, height: float, tilt: float) -> void:
	# 2 crossed angled planes (instead of 3 -> -33% grass fragment overdraw on mobile while keeping full 360° silhouette!)
	var u0 := uv_rect.position.x; var v0 := uv_rect.position.y
	var u1 := uv_rect.end.x;      var v1 := uv_rect.end.y
	var hw := width * 0.5
	var c_bot := Color(1.0, 1.0, 1.0, 0.0)
	var c_top := Color(1.0, 1.0, 1.0, 1.0)
	var b_rot := xf.basis.orthonormalized()
	for i in range(2):
		var a := float(i) * (PI * 0.5)
		var ca := cos(a)
		var sa := sin(a)
		var rx := Vector3(ca * hw, 0.0, sa * hw)
		var out_v := Vector3(-sa, 0.0, ca) * (height * tilt)
		var n := (b_rot * Vector3(-sa * 0.25, 0.96, ca * 0.25)).normalized()
		var p0 := xf * (-rx)
		var p1 := xf * rx
		var p2 := xf * (rx + Vector3(0.0, height, 0.0) + out_v)
		var p3 := xf * (-rx + Vector3(0.0, height, 0.0) + out_v)
		st.set_normal(n)
		st.set_color(c_bot); st.set_uv(Vector2(u0, v1)); st.add_vertex(p0)
		st.set_color(c_bot); st.set_uv(Vector2(u1, v1)); st.add_vertex(p1)
		st.set_color(c_top); st.set_uv(Vector2(u1, v0)); st.add_vertex(p2)
		st.set_color(c_bot); st.set_uv(Vector2(u0, v1)); st.add_vertex(p0)
		st.set_color(c_top); st.set_uv(Vector2(u1, v0)); st.add_vertex(p2)
		st.set_color(c_top); st.set_uv(Vector2(u0, v0)); st.add_vertex(p3)

func _fill_flora_batch(mi: MeshInstance3D, grass_x: Array[Transform3D], daisy_x: Array[Transform3D], lav_x: Array[Transform3D]) -> void:
	if grass_x.is_empty() and daisy_x.is_empty() and lav_x.is_empty():
		mi.mesh = null
		mi.visible = false
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var uv_grass := TreeMeshes._tile_uv(4, 2)
	var uv_daisy := TreeMeshes._tile_uv(6, 2)
	var uv_lav := TreeMeshes._tile_uv(7, 2)
	for xf in grass_x:
		_append_star_tuft(st, xf, uv_grass, 0.94, 0.68, 0.10)
	for xf in daisy_x:
		_append_star_tuft(st, xf, uv_daisy, 0.82, 0.76, 0.08)
	for xf in lav_x:
		_append_star_tuft(st, xf, uv_lav, 0.82, 0.88, 0.08)
	mi.mesh = st.commit()
	mi.visible = true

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
	_cull_dirty = true

func _build_tile_now(tc: Vector2i) -> void:
	var ox := tc.x * int(TILE_SIZE)
	var oz := tc.y * int(TILE_SIZE)
	var grass_x: Array[Transform3D] = []
	var bush_x: Array[Transform3D] = []
	var daisy_x: Array[Transform3D] = []
	var lav_x: Array[Transform3D] = []
	var cell_map: Dictionary = {}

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
			var cell_key := Vector2i(wx, wz)
			if _broken_flora.has(cell_key):
				continue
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

			# Clean painterly Hytale meadow distribution (clumped tufts + wildflower patches + berry bushes, zero noisy clutter!)
			var clump := sin(fx * 0.16 + cos(fz * 0.14) * 1.4) * cos(fz * 0.17 - sin(fx * 0.13) * 1.2)
			var r := _hash_cell(wx, wz, 17)
			var yaw := _hash_cell(wx, wz, 29) * TAU
			var jx := (_hash_cell(wx, wz, 41) - 0.5) * 0.42
			var jz := (_hash_cell(wx, wz, 53) - 0.5) * 0.42
			var pos := Vector3(fx + jx, h - 0.02, fz + jz)

			if r < (0.44 + clump * 0.18):
				var sx := 0.85 + _hash_cell(wx, wz, 61) * 0.40
				var sy := 0.62 + _hash_cell(wx, wz, 71) * 0.56
				grass_x.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(sx, sy, sx)), pos))
				cell_map[cell_key] = {"kind": "grass", "pos": pos}
			elif clump > 0.16 and r > 0.905:
				var bs := 0.78 + _hash_cell(wx, wz, 83) * 0.38
				bush_x.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(bs, bs, bs)), pos))
				cell_map[cell_key] = {"kind": "bush", "pos": pos}
			elif r > 0.855 and r <= 0.885:
				var ds := 0.82 + _hash_cell(wx, wz, 97) * 0.32
				daisy_x.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(ds, ds, ds)), pos))
				cell_map[cell_key] = {"kind": "daisy", "pos": pos}
			elif r > 0.825 and r <= 0.855:
				var ls := 0.84 + _hash_cell(wx, wz, 109) * 0.32
				lav_x.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(ls, ls, ls)), pos))
				cell_map[cell_key] = {"kind": "lavender", "pos": pos}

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
			"flora_mi": _make_flora_batch_mi(node, _flora_mat),
			"b_mmi": _make_empty_mmi(node, "BerryBushes", TreeMeshes.get_hytale_bush_card(), _bush_mat),
			"center": Vector3.ZERO,
		}

	_fill_flora_batch(rec["flora_mi"] as MeshInstance3D, grass_x, daisy_x, lav_x)
	_fill_mmi(rec["b_mmi"] as MultiMeshInstance3D, bush_x)

	var mid_h := (avg_y / float(avg_cnt)) if avg_cnt > 0 else 36.0
	rec["center"] = Vector3(float(ox) + 8.0, mid_h, float(oz) + 8.0)
	_tiles[tc] = rec
	_tile_flora_cells[tc] = cell_map
