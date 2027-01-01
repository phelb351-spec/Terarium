class_name ChunkManager
extends Node3D

# =========================================================================
# WORLDGEN V2 — MAIN-THREAD CUBIC CHUNK MANAGER (16x16x16 STREAMING!)
# - Only main-thread owner of MeshInstance3D / Layer-3 depth occluders
# - Frame-budgeted uploads (max 4 chunks/frame) -> zero camera stutters!
# - Automatic clean unloading of distant chunks -> zero memory leaks!
# - Compatible height/shadow/biome interface for RockHero, PixelEnemies & Flora!
# =========================================================================

signal voxel_changed(wx: int, wy: int, wz: int, old_id: int, new_id: int)

const HORIZ_RADIUS := 3 # 7x7 = 49 columns (-40% chunks/RAM/draw calls, blends cleanly into 34..64m horizon fog!)
const MIN_CY := 0       # Y = 0..80 (5 cubic vertical layers: deep caves -> sky peaks!)
const MAX_CY := 4
const MAX_UPLOADS_PER_FRAME := 4
const MAX_DISPATCH_PER_FRAME := 6

var ctx: WorldGenContext
var scheduler: ChunkScheduler
var shadow_map: WorldShadowMap

var _mat_opaque: ShaderMaterial
var _mat_cutout: ShaderMaterial
var _mat_fluid: ShaderMaterial
var _mat_occluder: ShaderMaterial
var _mat_tree_wood: ShaderMaterial
var _mat_tree_leaves: ShaderMaterial
var _mat_ash_leaves: ShaderMaterial
var _cloud_ring: Node3D
var _tree_nodes: Dictionary = {}       # Vector2i column -> Node3D
var _tree_wood_nodes: Dictionary = {}  # Vector2i column -> Array[MultiMeshInstance3D]
var _tree_occ_nodes: Dictionary = {}   # Vector2i column -> Array[MultiMeshInstance3D]
var _column_perches: Dictionary = {}   # Vector2i column -> Array[Vector3]
var _column_trunks: Dictionary = {}    # Vector2i column -> Array[Vector2]
var _column_tree_recs: Dictionary = {} # Vector2i column -> Array[Dictionary] (breakable solid trees!)
var _chopped_trees: Dictionary = {}    # Vector2i(orig.x, orig.z) -> true (persists felled trees across reloads!)
var _tree_shakes: Array[Dictionary] = [] # Active chop-wobble springs on MultiMesh trees
var _falling_trees: Array[Dictionary] = [] # Active Hytale-style toppling tree trunks + canopies

var _chunk_nodes: Dictionary = {}      # Vector3i -> Node3D
var _chunk_mesh_nodes: Dictionary = {} # Vector3i -> MeshInstance3D (for distance shadow culling)
var _chunk_occ_nodes: Dictionary = {}  # Vector3i -> Node3D (avoids get_node_or_null per frame!)
var _chunk_data_mt: Dictionary = {}    # Vector3i -> ChunkData (lock-free main-thread reads!)
var _pending_queue: Array[Vector3i] = []
var _last_center_col := Vector2i(999999, 999999)
var _last_cull_pos := Vector3(999999.0, 999999.0, 999999.0)
var _last_cull_fwd := Vector3.FORWARD
var _cull_frame_accum: int = 99
var _cull_dirty := true

var chunks_loaded_count: int = 0
var chunks_visible_count: int = 0

func _exit_tree() -> void:
	if scheduler != null:
		scheduler.shutdown()

func initialize(start_pos: Vector3, seed_val: int = WorldSeed.DEFAULT_SEED) -> void:
	name = "WorldGenV2Manager"
	VoxelIds.ensure_init()
	ctx = WorldGenContext.new(seed_val)
	scheduler = ChunkScheduler.new(ctx)
	shadow_map = WorldShadowMap.new()

	_setup_sky_and_lighting()
	_setup_materials()
	_build_clouds()

	# Build ONLY the immediate spawn column (5 chunks) synchronously for instant boot (<300ms);
	# stream all surrounding chunks in parallel on WorkerThreadPool while the menu is already live!
	var ccol := _world_to_col(start_pos)
	_last_center_col = ccol
	for cy in range(MIN_CY, MAX_CY + 1):
		var cpos := Vector3i(ccol.x, cy, ccol.y)
		var res := scheduler.generate_chunk_sync(cpos)
		_commit_chunk_mesh(res)
	_build_column_hytale_trees(ccol)

	_enqueue_missing_chunks(ccol, Vector3(0.0, 0.0, -1.0))
	# Kick off first ring immediately on worker threads so terrain fills in smoothly behind the menu!
	var pre_d := 0
	while pre_d < 12 and not _pending_queue.is_empty():
		var pcp: Vector3i = _pending_queue.pop_front()
		if not scheduler.is_queued_or_loaded(pcp):
			scheduler.submit_async(pcp)
			pre_d += 1

func flush_all_pending_sync(center_pos: Vector3, radius: int = HORIZ_RADIUS) -> void:
	var ccol := _world_to_col(center_pos)
	_last_center_col = ccol
	_unload_distant_chunks(ccol)
	for dz in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			for cy in range(MIN_CY, MAX_CY + 1):
				var cpos := Vector3i(ccol.x + dx, cy, ccol.y + dz)
				if not _chunk_nodes.has(cpos):
					var res := scheduler.generate_chunk_sync(cpos)
					_commit_chunk_mesh(res)
			_build_column_hytale_trees(Vector2i(ccol.x + dx, ccol.y + dz))
	for dz in range(-radius + 1, radius):
		for dx in range(-radius + 1, radius):
			for cy in range(MIN_CY, MAX_CY + 1):
				_remesh_existing_sync(Vector3i(ccol.x + dx, cy, ccol.y + dz))

func reload_graph_and_regen(center_pos: Vector3) -> void:
	regenerate_with_seed(ctx.world_seed, center_pos)

func regenerate_with_seed(new_seed: int, center_pos: Vector3) -> void:
	for key in _chunk_nodes.keys():
		(_chunk_nodes[key] as Node3D).queue_free()
	_chunk_nodes.clear()
	_chunk_mesh_nodes.clear()
	_chunk_occ_nodes.clear()
	_chunk_data_mt.clear()
	for key in _tree_nodes.keys():
		(_tree_nodes[key] as Node3D).queue_free()
	_tree_nodes.clear()
	_tree_wood_nodes.clear()
	_tree_occ_nodes.clear()
	_column_perches.clear()
	_column_trunks.clear()
	_column_tree_recs.clear()
	_chopped_trees.clear()
	_tree_shakes.clear()
	_pending_queue.clear()
	_cull_dirty = true
	ctx = WorldGenContext.new(new_seed)
	scheduler.reset_context(ctx)
	var ccol := _world_to_col(center_pos)
	_last_center_col = ccol
	flush_all_pending_sync(center_pos, 3)
	_enqueue_missing_chunks(ccol, Vector3(0.0, 0.0, -1.0))

func set_shadows_enabled(enabled: bool) -> void:
	var sun := get_node_or_null("SunLight") as DirectionalLight3D
	if sun != null:
		sun.shadow_enabled = enabled

func set_time_of_day_colors(tod_light: Color, tod_shadow: Color, fog_col: Color) -> void:
	for mat in [_mat_opaque, _mat_cutout, _mat_tree_wood, _mat_tree_leaves, _mat_ash_leaves]:
		if mat != null:
			mat.set_shader_parameter("tod_light", tod_light)
			mat.set_shader_parameter("tod_shadow", tod_shadow)
			mat.set_shader_parameter("fog_color", fog_col)
	if _mat_fluid != null:
		_mat_fluid.set_shader_parameter("tod_light", tod_light)
		_mat_fluid.set_shader_parameter("fog_color", fog_col)
	if _cloud_ring != null:
		var day_k := clampf((tod_light.r + tod_light.g + tod_light.b) / 3.0, 0.0, 1.0)
		for ch in _cloud_ring.get_children():
			if ch is GeometryInstance3D and ch.material_override is StandardMaterial3D:
				var cmat := ch.material_override as StandardMaterial3D
				cmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				var cloud_col := Color(
					clampf(tod_light.r * 0.90, 0.04, 1.0),
					clampf(tod_light.g * 0.92, 0.06, 1.0),
					clampf(tod_light.b * 0.98, 0.12, 1.0),
					lerpf(0.22, 0.88, smoothstep(0.18, 0.65, day_k))
				)
				cmat.albedo_color = cloud_col

func get_nearby_tree_perches(pos: Vector3, max_dist: float = 28.0) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var max_d2 := max_dist * max_dist
	for col_key in _column_perches.keys():
		var arr: Array = _column_perches[col_key]
		for p in arr:
			var pv: Vector3 = p
			var dx := pv.x - pos.x
			var dz := pv.z - pos.z
			if dx * dx + dz * dz <= max_d2:
				out.append(pv)
	return out

func is_near_tree_trunk(pos_xz: Vector2, min_dist: float = 2.4) -> bool:
	var min_d2 := min_dist * min_dist
	for col_key in _column_trunks.keys():
		var arr: Array = _column_trunks[col_key]
		for tpos in arr:
			if (tpos as Vector2).distance_squared_to(pos_xz) < min_d2:
				return true
	return false

func find_biome_teleport_pos(target_biome_id: int, origin_xz: Vector2) -> Vector3:
	var fallback := Vector3.ZERO
	var has_fallback := false
	for r in range(0, 720, 14):
		var steps: int = maxi(1, r / 7)
		for i in range(steps):
			var a: float = (float(i) / float(steps)) * TAU
			var wx: float = origin_xz.x + cos(a) * float(r)
			var wz: float = origin_xz.y + sin(a) * float(r)
			var pt := ctx.biome_blender.evaluate_column_point(wx, wz)
			if int(pt["biome_id"]) == target_biome_id:
				var sy: float = float(pt["surface_y"])
				if sy > float(WorldGenContext.SEA_LEVEL) + 1.0:
					if not has_fallback:
						fallback = Vector3(wx, sy + 2.0, wz)
						has_fallback = true
					# Prefer a point well inside the biome (not on a narrow 2-block border!)
					var interior := true
					for off in [Vector2(14.0, 0.0), Vector2(-14.0, 0.0), Vector2(0.0, 14.0), Vector2(0.0, -14.0)]:
						var npt := ctx.biome_blender.evaluate_column_point(wx + off.x, wz + off.y)
						if int(npt["biome_id"]) != target_biome_id:
							interior = false
							break
					if interior:
						return Vector3(wx, sy + 2.0, wz)
	if has_fallback:
		return fallback
	return Vector3(origin_xz.x, sample_height_fast(origin_xz.x, origin_xz.y) + 2.0, origin_xz.y)

func get_biome_name_at(pos: Vector3) -> String:
	if LavaCitadelGenerator.is_inside_spawn_citadel(pos):
		return "Cidadela de Lava Demogu"
	var cx: int = int(floor(pos.x / 16.0))
	var cz: int = int(floor(pos.z / 16.0))
	var lx: int = posmod(int(floor(pos.x)), 16)
	var lz: int = posmod(int(floor(pos.z)), 16)
	var col := ctx.get_or_build_column(cx, cz)
	var sy: float = col.get_surface_y(lx, lz)
	if pos.y < sy - 6.0:
		var bid := col.get_biome(lx, lz)
		if bid == BiomeDef.ZONE4_VOLCANIC:
			return "Caverna Invertida (Zona 4)"
		return "Cavernas Profundas"
	return BiomeDef.get_def(col.get_biome(lx, lz)).display_name

func get_top_surface_info(wx: int, wz: int) -> Dictionary:
	var cx: int = floori(float(wx) / 16.0)
	var cz: int = floori(float(wz) / 16.0)
	var lx: int = posmod(wx, 16)
	var lz: int = posmod(wz, 16)
	var any_loaded := false
	for cy in range(MAX_CY, MIN_CY - 1, -1):
		var cpos := Vector3i(cx, cy, cz)
		var cd: ChunkData = _chunk_data_mt.get(cpos, null) as ChunkData
		if cd == null:
			continue
		any_loaded = true
		if cd.mode == ChunkData.MODE_UNIFORM_EMPTY:
			continue
		if cd.mode == ChunkData.MODE_UNIFORM_SOLID:
			if VoxelIds.is_solid(cd.uniform_id) and VoxelIds.get_pass(cd.uniform_id) == VoxelIds.PASS_OPAQUE:
				return {"y": cy * 16 + 16, "vid": cd.uniform_id, "loaded": true}
			continue
		for ly in range(15, -1, -1):
			var vid: int = cd.get_voxel(lx, ly, lz)
			if VoxelIds.is_solid(vid) and VoxelIds.get_pass(vid) == VoxelIds.PASS_OPAQUE:
				return {"y": cy * 16 + ly + 1, "vid": vid, "loaded": true}
	var col := ctx.get_or_build_column(cx, cz)
	return {"y": int(floorf(col.get_surface_y(lx, lz))) + 1, "vid": VoxelIds.AIR, "loaded": any_loaded}

func sample_height_fast(x: float, z: float) -> float:
	var info := get_top_surface_info(floori(x), floori(z))
	return float(info["y"])

func push_out_of_tree_trunks(pos: Vector3, entity_radius: float) -> Vector3:
	var cx: int = floori(pos.x / 16.0)
	var cz: int = floori(pos.z / 16.0)
	var out := pos
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var col_key := Vector2i(cx + dx, cz + dz)
			if not _column_tree_recs.has(col_key):
				continue
			var recs: Array = _column_tree_recs[col_key]
			for r in recs:
				if not bool(r["alive"]):
					continue
				var tp: Vector3 = r["pos"]
				if out.y > tp.y + float(r["height"]) or out.y + 1.75 < tp.y:
					continue
				var diff := Vector2(out.x - tp.x, out.z - tp.z)
				var min_d: float = float(r["radius"]) + entity_radius
				var d2 := diff.length_squared()
				if d2 < min_d * min_d:
					var d := sqrt(maxf(d2, 0.0001))
					var push_dir := (diff / d) if d2 > 0.0001 else Vector2(1.0, 0.0)
					out.x = tp.x + push_dir.x * min_d
					out.z = tp.z + push_dir.y * min_d
	return out

func sample_normal_fast(x: float, z: float, _eps := 1.0) -> Vector3:
	var hl := sample_height_fast(x - 1.0, z)
	var hr := sample_height_fast(x + 1.0, z)
	var hn := sample_height_fast(x, z - 1.0)
	var hs := sample_height_fast(x, z + 1.0)
	return Vector3(hl - hr, 2.5, hn - hs).normalized()

func collect_shadow_casters_in_rect(_orig: Vector2, _size: float) -> Array[Vector4]:
	return []

func _world_to_col(pos: Vector3) -> Vector2i:
	return Vector2i(int(floor(pos.x / 16.0)), int(floor(pos.z / 16.0)))

func _setup_sky_and_lighting() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = load("res://shaders/stylized_sky.gdshader")
	sky_mat.set_shader_parameter("sun_dir", WorldMath.SUN_DIR)
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.54, 0.68, 0.82)
	env.ambient_light_energy = 0.40
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.84
	env.fog_enabled = false

	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.name = "SunLight"
	sun.light_color = Color(0.94, 0.90, 0.82)
	sun.light_energy = 1.00
	sun.shadow_enabled = not OS.has_feature("mobile")
	# Single orthogonal shadow map pass (2x faster than 2-split PSSM on mobile GL Compatibility!)
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 34.0
	sun.directional_shadow_fade_start = 0.72
	sun.shadow_bias = 0.035
	sun.shadow_normal_bias = 1.45
	sun.look_at_from_position(WorldMath.SUN_DIR.normalized() * 80.0, Vector3.ZERO, Vector3.UP)
	add_child(sun)

func _setup_materials() -> void:
	var tarr := VoxelIds.get_texture_array()
	var macro := load("res://assets/textures/macro_wash.png")
	var atlas := load("res://assets/textures/hytale_atlas.png")

	_mat_opaque = ShaderMaterial.new()
	_mat_opaque.shader = load("res://shaders/wg2_opaque.gdshader")
	_mat_opaque.set_shader_parameter("tex_array", tarr)
	_mat_opaque.set_shader_parameter("macro_wash", macro)

	_mat_cutout = ShaderMaterial.new()
	_mat_cutout.shader = load("res://shaders/wg2_cutout.gdshader")
	_mat_cutout.set_shader_parameter("tex_array", tarr)

	_mat_fluid = ShaderMaterial.new()
	_mat_fluid.shader = load("res://shaders/wg2_fluid.gdshader")
	_mat_fluid.set_shader_parameter("tex_array", tarr)

	_mat_tree_wood = ShaderMaterial.new()
	_mat_tree_wood.shader = load("res://shaders/hytale_voxel.gdshader")
	_mat_tree_wood.set_shader_parameter("atlas_tex", atlas)
	_mat_tree_wood.set_shader_parameter("macro_wash", macro)
	_mat_tree_wood.set_shader_parameter("fog_color", Color(0.58, 0.74, 0.86))
	_mat_tree_wood.set_shader_parameter("fog_start", 34.0)
	_mat_tree_wood.set_shader_parameter("fog_end", 64.0)

	var frond_tex := load("res://assets/textures/hytale_leaf_frond.png")

	_mat_tree_leaves = ShaderMaterial.new()
	_mat_tree_leaves.shader = load("res://shaders/hytale_foliage.gdshader")
	_mat_tree_leaves.set_shader_parameter("atlas_tex", frond_tex)
	_mat_tree_leaves.set_shader_parameter("wind_strength", 0.048)
	_mat_tree_leaves.set_shader_parameter("hero_push", 0.0)
	_mat_tree_leaves.set_shader_parameter("fade_start", 0.0)
	_mat_tree_leaves.set_shader_parameter("fade_end", 0.0)
	_mat_tree_leaves.set_shader_parameter("fog_color", Color(0.58, 0.74, 0.86))
	_mat_tree_leaves.set_shader_parameter("fog_start", 34.0)
	_mat_tree_leaves.set_shader_parameter("fog_end", 64.0)
	_mat_tree_leaves.set_shader_parameter("emissive_boost", 0.0)

	_mat_ash_leaves = ShaderMaterial.new()
	_mat_ash_leaves.shader = load("res://shaders/hytale_foliage.gdshader")
	_mat_ash_leaves.set_shader_parameter("atlas_tex", frond_tex)
	_mat_ash_leaves.set_shader_parameter("wind_strength", 0.048)
	_mat_ash_leaves.set_shader_parameter("hero_push", 0.0)
	_mat_ash_leaves.set_shader_parameter("fade_start", 0.0)
	_mat_ash_leaves.set_shader_parameter("fade_end", 0.0)
	_mat_ash_leaves.set_shader_parameter("fog_color", Color(0.58, 0.74, 0.86))
	_mat_ash_leaves.set_shader_parameter("fog_start", 34.0)
	_mat_ash_leaves.set_shader_parameter("fog_end", 64.0)
	_mat_ash_leaves.set_shader_parameter("emissive_boost", 0.24)

	_mat_occluder = ShaderMaterial.new()
	_mat_occluder.shader = load("res://shaders/depth_occluder.gdshader")

func _build_column_hytale_trees(col_pos: Vector2i) -> void:
	if _tree_nodes.has(col_pos):
		return
	var rx: int = Stage4Structures.chunk_to_region(col_pos.x)
	var rz: int = Stage4Structures.chunk_to_region(col_pos.y)
	var anchors: Array[StructureAnchor] = ctx.get_or_build_region_anchors(rx, rz)
	var x0: int = col_pos.x * 16
	var z0: int = col_pos.y * 16
	var x1: int = x0 + 15
	var z1: int = z0 + 15

	var oak_x: Array[Transform3D] = []
	var aut_x: Array[Transform3D] = []
	var bir_x: Array[Transform3D] = []
	var pin_x: Array[Transform3D] = []
	var ash_x: Array[Transform3D] = []
	var oak_k: Array[Vector2i] = []
	var aut_k: Array[Vector2i] = []
	var bir_k: Array[Vector2i] = []
	var pin_k: Array[Vector2i] = []
	var ash_k: Array[Vector2i] = []
	var perches: Array[Vector3] = []
	var trunks: Array[Vector2] = []

	var oak_pair := TreeMeshes.get_hytale_oak()
	var aut_pair := TreeMeshes.get_hytale_autumn_oak()
	var bir_pair := TreeMeshes.get_hytale_birch()
	var pin_pair := TreeMeshes.get_hytale_pine()
	var ash_pair := TreeMeshes.get_hytale_ash_cave_tree()

	for anc in anchors:
		if not anc.prefab_id.begins_with("hytale_") or anc.prefab_id == "hytale_ruin":
			continue
		var pref := PrefabData.get_prefab(anc.prefab_id)
		if pref == null:
			continue
		var orig := anc.world_min + pref.anchor_offset
		if orig.x < x0 or orig.x > x1 or orig.z < z0 or orig.z > z1:
			continue
		var orig_key := Vector2i(orig.x, orig.z)
		if _chopped_trees.has(orig_key):
			continue
		var exact_y: float = sample_height_fast(float(orig.x) + 0.5, float(orig.z) + 0.5)
		if exact_y <= float(WorldGenContext.SEA_LEVEL) + 0.5:
			continue
		var yaw: float = WorldSeed.hash_float01(ctx.world_seed, orig.x, orig.y, orig.z, 1101) * TAU
		var sc: float = 0.88 + WorldSeed.hash_float01(ctx.world_seed, orig.x, orig.y, orig.z, 1102) * 0.34
		var xf := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(sc, sc, sc)), Vector3(float(orig.x) + 0.5, exact_y - 0.15, float(orig.z) + 0.5))
		trunks.append(Vector2(float(orig.x) + 0.5, float(orig.z) + 0.5))
		var pair_ref: Dictionary = oak_pair
		match anc.prefab_id:
			"hytale_oak":
				oak_x.append(xf); oak_k.append(orig_key); pair_ref = oak_pair
			"hytale_autumn":
				aut_x.append(xf); aut_k.append(orig_key); pair_ref = aut_pair
			"hytale_birch":
				bir_x.append(xf); bir_k.append(orig_key); pair_ref = bir_pair
			"hytale_pine":
				pin_x.append(xf); pin_k.append(orig_key); pair_ref = pin_pair
		for lp in (pair_ref["perches"] as Array):
			perches.append(xf * (lp as Vector3))

	# Detect Stage-3 Cave-Indicator crystal beacons on the surface and grow sculpted Hytale Ash Trees!
	for cy in [2, 3]:
		var cd := scheduler.get_chunk_data(Vector3i(col_pos.x, cy, col_pos.y))
		if cd == null or cd.mode != ChunkData.MODE_PALETTED:
			continue
		for lz in range(3, 13, 5):
			for lx in range(3, 13, 5):
				for ly in range(1, 14):
					if cd.get_voxel(lx, ly, lz) == VoxelIds.GLOW_CRYSTAL:
						var below := cd.get_voxel(lx, ly - 1, lz)
						if below == VoxelIds.EMERALD_GRASS or below == VoxelIds.AUTUMN_GRASS:
							var orig_key := Vector2i(x0 + lx, z0 + lz)
							if _chopped_trees.has(orig_key):
								break
							var wx: float = float(x0 + lx) + 0.5
							var wy: float = float(cy * 16 + ly)
							var wz: float = float(z0 + lz) + 0.5
							var yaw: float = WorldSeed.hash_float01(ctx.world_seed, x0 + lx, cy * 16 + ly, z0 + lz, 1199) * TAU
							var xf := Transform3D(Basis(Vector3.UP, yaw), Vector3(wx, wy - 0.12, wz))
							ash_x.append(xf)
							ash_k.append(orig_key)
							trunks.append(Vector2(wx, wz))
							for lp in (ash_pair["perches"] as Array):
								perches.append(xf * (lp as Vector3))
							break

	var node := Node3D.new()
	node.name = "Trees_%d_%d" % [col_pos.x, col_pos.y]
	add_child(node)
	var tree_recs: Array[Dictionary] = []
	var wood_nodes: Array[MultiMeshInstance3D] = []
	var occ_nodes: Array[MultiMeshInstance3D] = []
	_add_tree_pair(node, "Oak", oak_pair, oak_x, oak_k, _mat_tree_leaves, "hytale_oak", tree_recs, wood_nodes, occ_nodes)
	_add_tree_pair(node, "Autumn", aut_pair, aut_x, aut_k, _mat_tree_leaves, "hytale_autumn", tree_recs, wood_nodes, occ_nodes)
	_add_tree_pair(node, "Birch", bir_pair, bir_x, bir_k, _mat_tree_leaves, "hytale_birch", tree_recs, wood_nodes, occ_nodes)
	_add_tree_pair(node, "Pine", pin_pair, pin_x, pin_k, _mat_tree_leaves, "hytale_pine", tree_recs, wood_nodes, occ_nodes)
	_add_tree_pair(node, "AshCave", ash_pair, ash_x, ash_k, _mat_ash_leaves, "hytale_ash", tree_recs, wood_nodes, occ_nodes)
	_tree_nodes[col_pos] = node
	_tree_wood_nodes[col_pos] = wood_nodes
	_tree_occ_nodes[col_pos] = occ_nodes
	_cull_dirty = true
	if not perches.is_empty():
		_column_perches[col_pos] = perches
	if not trunks.is_empty():
		_column_trunks[col_pos] = trunks
	if not tree_recs.is_empty():
		_column_tree_recs[col_pos] = tree_recs

func _add_tree_pair(parent: Node3D, label: String, pair: Dictionary, xforms: Array[Transform3D], orig_keys: Array[Vector2i], leaf_mat: Material, prefab_id: String, out_recs: Array[Dictionary], out_wood: Array[MultiMeshInstance3D], out_occ: Array[MultiMeshInstance3D]) -> void:
	if xforms.is_empty():
		return
	var mm_w := MultiMesh.new()
	mm_w.transform_format = MultiMesh.TRANSFORM_3D
	mm_w.mesh = pair["wood"] as ArrayMesh
	mm_w.instance_count = xforms.size()

	var mm_l := MultiMesh.new()
	mm_l.transform_format = MultiMesh.TRANSFORM_3D
	mm_l.mesh = pair["leaves"] as ArrayMesh
	mm_l.instance_count = xforms.size()

	for i in range(xforms.size()):
		mm_w.set_instance_transform(i, xforms[i])
		mm_l.set_instance_transform(i, xforms[i])

	var mmi_w := MultiMeshInstance3D.new()
	mmi_w.name = label + "_W"
	mmi_w.multimesh = mm_w
	mmi_w.material_override = _mat_tree_wood
	mmi_w.layers = 1
	mmi_w.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(mmi_w)
	out_wood.append(mmi_w)

	var occ_w := MultiMeshInstance3D.new()
	occ_w.name = label + "_WOcc"
	occ_w.multimesh = mm_w
	occ_w.material_override = _mat_occluder
	occ_w.layers = 4
	occ_w.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(occ_w)
	out_occ.append(occ_w)

	var mmi_l := MultiMeshInstance3D.new()
	mmi_l.name = label + "_L"
	mmi_l.multimesh = mm_l
	mmi_l.material_override = leaf_mat
	mmi_l.layers = 1
	# Disable alpha-scissor leaf shadow maps & leaf Layer-4 occluders -> massive Android TBDR GPU speedup!
	mmi_l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mmi_l)

	var trunk_r := 0.42 if prefab_id == "hytale_birch" else 0.56
	var trunk_h := 7.0 if prefab_id == "hytale_pine" else 5.0
	for i in range(xforms.size()):
		out_recs.append({
			"pos": xforms[i].origin,
			"orig_key": orig_keys[i],
			"base_xf": xforms[i],
			"radius": trunk_r,
			"height": trunk_h,
			"prefab_id": prefab_id,
			"mm_w": mm_w,
			"mm_l": mm_l,
			"mesh_w": mm_w.mesh,
			"mesh_l": mm_l.mesh,
			"leaf_mat": leaf_mat,
			"idx": i,
			"alive": true,
		})

func raycast_tree_trunk(origin: Vector3, dir: Vector3, max_dist := 5.2) -> Dictionary:
	var d := dir.normalized()
	var cx: int = floori(origin.x / 16.0)
	var cz: int = floori(origin.z / 16.0)
	var best_t := max_dist + 1.0
	var best_hit: Dictionary = {"hit": false}
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var col_key := Vector2i(cx + dx, cz + dz)
			if not _column_tree_recs.has(col_key):
				continue
			var recs: Array = _column_tree_recs[col_key]
			for ri in range(recs.size()):
				var r: Dictionary = recs[ri]
				if not bool(r["alive"]):
					continue
				var tp: Vector3 = r["pos"]
				var rad: float = float(r["radius"]) + 0.14
				var th: float = float(r["height"])
				# Fast ray vs vertical cylinder (XZ quadratic)
				var ox := origin.x - tp.x
				var oz := origin.z - tp.z
				var a := d.x * d.x + d.z * d.z
				var t_hit := -1.0
				if a > 0.0001:
					var b := 2.0 * (ox * d.x + oz * d.z)
					var c := ox * ox + oz * oz - rad * rad
					var disc := b * b - 4.0 * a * c
					if disc >= 0.0:
						var sq := sqrt(disc)
						var t0 := (-b - sq) / (2.0 * a)
						var t1 := (-b + sq) / (2.0 * a)
						var tc := t0 if t0 >= 0.1 else t1
						if tc >= 0.1 and tc <= max_dist:
							var hy := origin.y + d.y * tc
							if hy >= tp.y - 0.15 and hy <= tp.y + th:
								t_hit = tc
				if t_hit > 0.0 and t_hit < best_t:
					best_t = t_hit
					best_hit = {
						"hit": true,
						"col": col_key,
						"rec_idx": ri,
						"pos": tp,
						"hit_world": origin + d * t_hit,
						"prefab_id": String(r["prefab_id"]),
						"dist": t_hit,
					}
	return best_hit

func shake_tree_trunk(col_key: Vector2i, rec_idx: int, hit_dir: Vector3) -> void:
	if not _column_tree_recs.has(col_key):
		return
	var recs: Array = _column_tree_recs[col_key]
	if rec_idx < 0 or rec_idx >= recs.size():
		return
	var r: Dictionary = recs[rec_idx]
	if not bool(r["alive"]):
		return
	var axis := Vector3(-hit_dir.z, 0.0, hit_dir.x)
	if axis.length_squared() < 0.001:
		axis = Vector3.RIGHT
	else:
		axis = axis.normalized()
	for s in _tree_shakes:
		if s["col"] == col_key and int(s["rec_idx"]) == rec_idx:
			s["t"] = 0.0
			s["axis"] = axis
			return
	_tree_shakes.append({
		"col": col_key,
		"rec_idx": rec_idx,
		"rec": r,
		"base_xf": r["base_xf"],
		"mm_w": r["mm_w"],
		"mm_l": r["mm_l"],
		"idx": int(r["idx"]),
		"axis": axis,
		"t": 0.0,
	})

func break_tree_trunk(col_key: Vector2i, rec_idx: int, fall_dir: Vector3 = Vector3.RIGHT) -> Dictionary:
	if not _column_tree_recs.has(col_key):
		return {}
	var recs: Array = _column_tree_recs[col_key]
	if rec_idx < 0 or rec_idx >= recs.size():
		return {}
	var r: Dictionary = recs[rec_idx]
	if not bool(r["alive"]):
		return {}
	r["alive"] = false
	if r.has("orig_key"):
		_chopped_trees[r["orig_key"] as Vector2i] = true

	# CRITICAL FIX: Purge any active chop-shake wobble for this felled tree so it NEVER snaps back upright!
	for si in range(_tree_shakes.size() - 1, -1, -1):
		var s: Dictionary = _tree_shakes[si]
		if s["col"] == col_key and int(s["rec_idx"]) == rec_idx:
			_tree_shakes.remove_at(si)

	# Remove from trunk collision/spawn exclusion array too
	if _column_trunks.has(col_key):
		var tpos: Vector3 = r["pos"]
		var tarr: Array = _column_trunks[col_key]
		for ti in range(tarr.size() - 1, -1, -1):
			if (tarr[ti] as Vector2).distance_squared_to(Vector2(tpos.x, tpos.z)) < 0.36:
				tarr.remove_at(ti)
				break

	var zero_xf := Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3(0.0, -500.0, 0.0))
	var mm_w: MultiMesh = r["mm_w"]
	var mm_l: MultiMesh = r["mm_l"]
	var idx: int = int(r["idx"])
	mm_w.set_instance_transform(idx, zero_xf)
	mm_l.set_instance_transform(idx, zero_xf)

	# Spawn a Hytale-style toppling tree trunk + canopy that tips over and bursts on impact!
	var base_xf: Transform3D = r["base_xf"]
	var fall_root := Node3D.new()
	fall_root.name = "FallingTree"
	fall_root.global_transform = base_xf
	var mw := MeshInstance3D.new()
	mw.mesh = r["mesh_w"] as Mesh
	mw.material_override = _mat_tree_wood
	mw.layers = 1
	mw.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fall_root.add_child(mw)
	var ml := MeshInstance3D.new()
	ml.mesh = r["mesh_l"] as Mesh
	ml.material_override = r["leaf_mat"] as Material
	ml.layers = 1
	ml.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fall_root.add_child(ml)
	add_child(fall_root)
	var faxis := Vector3(-fall_dir.z, 0.0, fall_dir.x)
	if faxis.length_squared() < 0.001:
		faxis = Vector3.RIGHT
	else:
		faxis = faxis.normalized()
	var fdir_flat := Vector3(fall_dir.x, 0.0, fall_dir.z)
	if fdir_flat.length_squared() < 0.001:
		fdir_flat = Vector3.RIGHT
	else:
		fdir_flat = fdir_flat.normalized()
	_falling_trees.append({
		"node": fall_root,
		"axis": faxis,
		"angle": 0.0,
		"vel": 0.55,
		"life": 1.35,
	})
	return {"pos": r["pos"], "prefab_id": String(r["prefab_id"]), "fall_dir": fdir_flat}

func _build_clouds() -> void:
	_cloud_ring = Node3D.new()
	_cloud_ring.name = "HytaleClouds"
	add_child(_cloud_ring)

	var cmat := StandardMaterial3D.new()
	cmat.albedo_color = Color(0.98, 0.99, 1.0, 0.94)
	cmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	var bm := BoxMesh.new()
	bm.size = Vector3(1.0, 1.0, 1.0)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = bm
	mm.instance_count = 32
	for i in range(32):
		var a: float = (float(i) / 32.0) * TAU
		var dist: float = 85.0 + WorldSeed.hash_float01(ctx.world_seed, i, 1, 2, 77) * 95.0
		var y: float = 88.0 + WorldSeed.hash_float01(ctx.world_seed, i, 2, 3, 78) * 18.0
		var sx: float = 16.0 + WorldSeed.hash_float01(ctx.world_seed, i, 3, 4, 79) * 20.0
		var sz: float = 10.0 + WorldSeed.hash_float01(ctx.world_seed, i, 4, 5, 80) * 12.0
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3(sx, 3.8, sz)), Vector3(cos(a) * dist, y, sin(a) * dist)))

	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = cmat
	mmi.layers = 1
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_cloud_ring.add_child(mmi)

func _remesh_existing_sync(cpos: Vector3i) -> void:
	var cd := scheduler.get_chunk_data(cpos)
	if cd == null or cd.mode == ChunkData.MODE_UNIFORM_EMPTY:
		return
	var neighbors: Dictionary = {}
	for off in [
		Vector3i(1, 0, 0), Vector3i(-1, 0, 0),
		Vector3i(0, 1, 0), Vector3i(0, -1, 0),
		Vector3i(0, 0, 1), Vector3i(0, 0, -1),
	]:
		var nc := scheduler.get_chunk_data(cpos + off)
		if nc != null:
			neighbors[off] = nc
	var mesh_data := ChunkMesher.build_mesh_data(cd, neighbors)
	_commit_chunk_mesh({"cpos": cpos, "chunk": cd, "mesh_data": mesh_data})

func _commit_chunk_mesh(res: Dictionary) -> void:
	var cpos: Vector3i = res["cpos"]
	var cd: ChunkData = res.get("chunk", null) as ChunkData
	var mesh_data: Dictionary = res["mesh_data"]

	if cd != null:
		_chunk_data_mt[cpos] = cd

	if _chunk_nodes.has(cpos):
		(_chunk_nodes[cpos] as Node3D).queue_free()
		_chunk_nodes.erase(cpos)
	_chunk_mesh_nodes.erase(cpos)
	_chunk_occ_nodes.erase(cpos)

	var am := ChunkMesher.commit_array_mesh(mesh_data, _mat_opaque, _mat_cutout, _mat_fluid)
	var node := Node3D.new()
	node.name = "C_%d_%d_%d" % [cpos.x, cpos.y, cpos.z]
	node.position = Vector3(cpos * 16)
	add_child(node)

	if am.get_surface_count() > 0:
		var mi := MeshInstance3D.new()
		mi.name = "ChunkMesh"
		mi.mesh = am
		mi.layers = 1
		# Only surface/cliff layers (cpos.y >= 2) need sunlight shadow casting!
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cpos.y >= 2 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(mi)
		_chunk_mesh_nodes[cpos] = mi

		# Attach Layer-3 depth occluder using opaque surface only when solid chunk exists
		# Share the GPU ArrayMesh directly when chunk is opaque-only (saves VRAM & upload time!)
		var op_buf: ChunkMesher.SurfaceBuf = mesh_data["opaque"]
		if not op_buf.is_empty():
			var occ_mesh: ArrayMesh = am
			if am.get_surface_count() > 1:
				occ_mesh = ArrayMesh.new()
				occ_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, op_buf.to_arrays())
			var occ := MeshInstance3D.new()
			occ.name = "ChunkOcc"
			occ.mesh = occ_mesh
			occ.material_override = _mat_occluder
			occ.layers = 4
			occ.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.add_child(occ)
			_chunk_occ_nodes[cpos] = occ

	_chunk_nodes[cpos] = node
	_cull_dirty = true
	chunks_loaded_count = _chunk_nodes.size()

func update_streaming(player_pos: Vector3, active_cam: Camera3D, delta: float) -> bool:
	if _cloud_ring != null:
		_cloud_ring.position = Vector3(player_pos.x, 0.0, player_pos.z)
		_cloud_ring.rotation.y += delta * 0.003

	# Update elastic chop-shake wobble on MultiMesh trees (strictly guarded by rec.alive!)
	for i in range(_tree_shakes.size() - 1, -1, -1):
		var s: Dictionary = _tree_shakes[i]
		var rec: Dictionary = s.get("rec", {})
		if not bool(rec.get("alive", true)):
			_tree_shakes.remove_at(i)
			continue
		s["t"] = float(s["t"]) + delta
		var t_s: float = float(s["t"])
		var mm_w: MultiMesh = s["mm_w"]
		var mm_l: MultiMesh = s["mm_l"]
		var idx: int = int(s["idx"])
		var bxf: Transform3D = s["base_xf"]
		if t_s >= 0.48:
			if is_instance_valid(mm_w) and is_instance_valid(mm_l):
				mm_w.set_instance_transform(idx, bxf)
				mm_l.set_instance_transform(idx, bxf)
			_tree_shakes.remove_at(i)
		else:
			var ang: float = sin(t_s * 38.0) * exp(-t_s * 7.5) * 0.075
			var ax: Vector3 = s["axis"]
			var rot_b := Basis(ax, ang) * bxf.basis
			var wxf := Transform3D(rot_b, bxf.origin)
			if is_instance_valid(mm_w) and is_instance_valid(mm_l):
				mm_w.set_instance_transform(idx, wxf)
				mm_l.set_instance_transform(idx, wxf)

	# Update Hytale-style toppling falling trees!
	for i in range(_falling_trees.size() - 1, -1, -1):
		var ft: Dictionary = _falling_trees[i]
		var fn: Node3D = ft["node"] as Node3D
		ft["life"] = float(ft["life"]) - delta
		var ang: float = float(ft["angle"])
		var vel: float = float(ft["vel"]) + delta * 3.8
		ang = minf(ang + vel * delta, PI * 0.48)
		ft["angle"] = ang
		ft["vel"] = vel
		if is_instance_valid(fn):
			fn.rotate(ft["axis"] as Vector3, vel * delta if ang < PI * 0.48 else 0.0)
			if float(ft["life"]) < 0.35:
				var sc_f := clampf(float(ft["life"]) / 0.35, 0.02, 1.0)
				fn.scale = fn.scale.lerp(Vector3(sc_f, sc_f, sc_f), 0.35)
		if float(ft["life"]) <= 0.0:
			if is_instance_valid(fn):
				fn.queue_free()
			_falling_trees.remove_at(i)

	var ccol := _world_to_col(player_pos)
	var cam_fwd := -active_cam.global_basis.z if active_cam != null else Vector3(0.0, 0.0, -1.0)
	if ccol != _last_center_col:
		_last_center_col = ccol
		_unload_distant_chunks(ccol)
		_enqueue_missing_chunks(ccol, cam_fwd)

	var fast_fill := _pending_queue.size() > 24
	var disp_cap := 10 if fast_fill else MAX_DISPATCH_PER_FRAME
	var upl_cap := 6 if fast_fill else MAX_UPLOADS_PER_FRAME
	var dispatched: int = 0
	while dispatched < disp_cap and not _pending_queue.is_empty():
		var cpos: Vector3i = _pending_queue.pop_front()
		if absi(cpos.x - ccol.x) <= HORIZ_RADIUS and absi(cpos.z - ccol.y) <= HORIZ_RADIUS:
			if not scheduler.is_queued_or_loaded(cpos):
				scheduler.submit_async(cpos)
				dispatched += 1

	var ready := scheduler.pop_completed(upl_cap)
	for res in ready:
		var cpos: Vector3i = res["cpos"]
		if absi(cpos.x - ccol.x) <= HORIZ_RADIUS + 1 and absi(cpos.z - ccol.y) <= HORIZ_RADIUS + 1:
			_commit_chunk_mesh(res)
			var col_key := Vector2i(cpos.x, cpos.z)
			if not _tree_nodes.has(col_key) and _chunk_data_mt.has(Vector3i(cpos.x, 2, cpos.z)) and _chunk_data_mt.has(Vector3i(cpos.x, 3, cpos.z)):
				_build_column_hytale_trees(col_key)

	if active_cam != null:
		_cull_to_camera(active_cam)
	return false

func _unload_distant_chunks(center_col: Vector2i) -> void:
	var to_drop: Array[Vector3i] = []
	for key in _chunk_nodes.keys():
		var cpos: Vector3i = key
		if maxi(absi(cpos.x - center_col.x), absi(cpos.z - center_col.y)) > HORIZ_RADIUS + 1:
			to_drop.append(cpos)
	for cpos in to_drop:
		(_chunk_nodes[cpos] as Node3D).queue_free()
		_chunk_nodes.erase(cpos)
		_chunk_mesh_nodes.erase(cpos)
		_chunk_occ_nodes.erase(cpos)
		_chunk_data_mt.erase(cpos)
		scheduler.remove_chunk_data(cpos)

	var drop_t: Array[Vector2i] = []
	for tkey in _tree_nodes.keys():
		var cp: Vector2i = tkey
		if maxi(absi(cp.x - center_col.x), absi(cp.y - center_col.y)) > HORIZ_RADIUS + 1:
			drop_t.append(cp)
	for cp in drop_t:
		(_tree_nodes[cp] as Node3D).queue_free()
		_tree_nodes.erase(cp)
		_tree_wood_nodes.erase(cp)
		_tree_occ_nodes.erase(cp)
		_column_perches.erase(cp)
		_column_trunks.erase(cp)
		_column_tree_recs.erase(cp)
	_cull_dirty = true
	chunks_loaded_count = _chunk_nodes.size()

func _enqueue_missing_chunks(center_col: Vector2i, cam_fwd: Vector3) -> void:
	_pending_queue.clear()
	for dz in range(-HORIZ_RADIUS, HORIZ_RADIUS + 1):
		for dx in range(-HORIZ_RADIUS, HORIZ_RADIUS + 1):
			for cy in range(MIN_CY, MAX_CY + 1):
				var cpos := Vector3i(center_col.x + dx, cy, center_col.y + dz)
				if not scheduler.is_queued_or_loaded(cpos):
					_pending_queue.append(cpos)
	ChunkScheduler.sort_by_camera_priority(_pending_queue, Vector3i(center_col.x, 2, center_col.y), cam_fwd)

func force_cull_now(cam: Camera3D) -> void:
	if cam != null:
		_cull_to_camera(cam, true)

func get_loaded_tree_sample() -> Dictionary:
	for col_key in _column_tree_recs.keys():
		var recs: Array = _column_tree_recs[col_key]
		for ri in range(recs.size()):
			var r: Dictionary = recs[ri]
			if bool(r.get("alive", false)):
				return {"col": col_key, "rec_idx": ri, "rec": r}
	return {}

func _cull_to_camera(cam: Camera3D, force := false) -> void:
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

	var on_surface: bool = cam_pos.y > 28.0
	var deep_ug: bool = cam_pos.y < 22.0
	var vis: int = 0
	for key in _chunk_nodes.keys():
		var cpos: Vector3i = key
		var node: Node3D = _chunk_nodes[key]
		var center := Vector3(float(cpos.x * 16 + 8), float(cpos.y * 16 + 8), float(cpos.z * 16 + 8))
		var flat := Vector3(center.x - cam_pos.x, 0.0, center.z - cam_pos.z)
		var dist := flat.length()
		var show := true
		if on_surface and cpos.y == 0:
			show = false
		elif on_surface and cpos.y == 1 and dist > 14.0:
			show = false
		elif deep_ug and cpos.y >= 3:
			show = false
		elif deep_ug and cpos.y == 2 and dist > 26.0:
			show = false
		elif dist > (54.0 if deep_ug else 66.0):
			show = false
		elif dist > 20.0:
			if (flat.dot(cam_fwd) / dist) < 0.12:
				show = false
		node.visible = show
		if show:
			vis += 1
			var occ: Node3D = _chunk_occ_nodes.get(cpos, null) as Node3D
			if occ != null:
				occ.visible = (dist < 24.0)
			var mi: MeshInstance3D = _chunk_mesh_nodes.get(cpos, null) as MeshInstance3D
			if mi != null:
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if (cpos.y >= 2 and dist < 34.0) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	for tkey in _tree_nodes.keys():
		var cp: Vector2i = tkey
		var tnode: Node3D = _tree_nodes[tkey]
		var tcenter := Vector3(float(cp.x * 16 + 8), 36.0, float(cp.y * 16 + 8))
		var flat := Vector3(tcenter.x - cam_pos.x, 0.0, tcenter.z - cam_pos.z)
		var dist := flat.length()
		var show := true
		if not on_surface and cam_pos.y < 22.0:
			show = false
		elif dist > 66.0:
			show = false
		elif dist > 20.0:
			if (flat.dot(cam_fwd) / dist) < 0.12:
				show = false
		tnode.visible = show
		if show:
			var show_occ := dist < 24.0
			for occ_w in (_tree_occ_nodes.get(cp, []) as Array):
				(occ_w as Node3D).visible = show_occ
			var cast_sh := GeometryInstance3D.SHADOW_CASTING_SETTING_ON if dist < 32.0 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			for mmi_w in (_tree_wood_nodes.get(cp, []) as Array):
				(mmi_w as GeometryInstance3D).cast_shadow = cast_sh

	chunks_visible_count = vis

func get_sun_light() -> DirectionalLight3D:
	return get_node_or_null("SunLight") as DirectionalLight3D

func get_world_env() -> WorldEnvironment:
	return get_node_or_null("WorldEnvironment") as WorldEnvironment

func get_voxel_world(wx: int, wy: int, wz: int) -> int:
	var cx: int = floori(float(wx) / 16.0)
	var cy: int = floori(float(wy) / 16.0)
	var cz: int = floori(float(wz) / 16.0)
	var cd: ChunkData = _chunk_data_mt.get(Vector3i(cx, cy, cz), null) as ChunkData
	if cd == null:
		if scheduler == null:
			return VoxelIds.AIR
		cd = scheduler.get_chunk_data(Vector3i(cx, cy, cz))
		if cd == null:
			return VoxelIds.AIR
		_chunk_data_mt[Vector3i(cx, cy, cz)] = cd
	return cd.get_voxel(posmod(wx, 16), posmod(wy, 16), posmod(wz, 16))

func set_voxel_world(wx: int, wy: int, wz: int, id: int) -> bool:
	if scheduler == null:
		return false
	var cx: int = floori(float(wx) / 16.0)
	var cy: int = floori(float(wy) / 16.0)
	var cz: int = floori(float(wz) / 16.0)
	var cpos := Vector3i(cx, cy, cz)
	var cd: ChunkData = _chunk_data_mt.get(cpos, null) as ChunkData
	if cd == null:
		cd = scheduler.get_chunk_data(cpos)
	if cd == null:
		return false
	var lx: int = posmod(wx, 16)
	var ly: int = posmod(wy, 16)
	var lz: int = posmod(wz, 16)
	var old_id: int = cd.get_voxel(lx, ly, lz)
	if old_id == id:
		return false
	cd.set_voxel(lx, ly, lz, id)
	_remesh_single_chunk_now(cpos)
	if lx == 0:  _remesh_single_chunk_now(cpos + Vector3i(-1, 0, 0))
	if lx == 15: _remesh_single_chunk_now(cpos + Vector3i( 1, 0, 0))
	if ly == 0:  _remesh_single_chunk_now(cpos + Vector3i(0, -1, 0))
	if ly == 15: _remesh_single_chunk_now(cpos + Vector3i(0,  1, 0))
	if lz == 0:  _remesh_single_chunk_now(cpos + Vector3i(0, 0, -1))
	if lz == 15: _remesh_single_chunk_now(cpos + Vector3i(0, 0,  1))
	voxel_changed.emit(wx, wy, wz, old_id, id)
	return true

func _remesh_single_chunk_now(cpos: Vector3i) -> void:
	var cd: ChunkData = _chunk_data_mt.get(cpos, null) as ChunkData
	if cd == null:
		cd = scheduler.get_chunk_data(cpos)
	if cd == null:
		return
	var neighbors: Dictionary = {}
	for off in [
		Vector3i(1, 0, 0), Vector3i(-1, 0, 0),
		Vector3i(0, 1, 0), Vector3i(0, -1, 0),
		Vector3i(0, 0, 1), Vector3i(0, 0, -1),
	]:
		var np: Vector3i = cpos + off
		var nc: ChunkData = _chunk_data_mt.get(np, null) as ChunkData
		if nc == null:
			nc = scheduler.get_chunk_data(np)
		if nc != null:
			neighbors[off] = nc
	var mesh_data := ChunkMesher.build_mesh_data(cd, neighbors)
	_commit_chunk_mesh({"cpos": cpos, "chunk": cd, "mesh_data": mesh_data})

func raycast_voxel(origin: Vector3, dir: Vector3, max_dist := 5.6) -> Dictionary:
	# Exact Amanatides & Woo 3D DDA voxel traversal -> pixel-accurate block face & normal!
	var d := dir.normalized()
	if d.length_squared() < 0.0001:
		return {"hit": false}

	var x: int = floori(origin.x)
	var y: int = floori(origin.y)
	var z: int = floori(origin.z)

	var step_x: int = 1 if d.x > 0.0 else (-1 if d.x < 0.0 else 0)
	var step_y: int = 1 if d.y > 0.0 else (-1 if d.y < 0.0 else 0)
	var step_z: int = 1 if d.z > 0.0 else (-1 if d.z < 0.0 else 0)

	var t_delta_x: float = absf(1.0 / d.x) if absf(d.x) > 1e-6 else 1e30
	var t_delta_y: float = absf(1.0 / d.y) if absf(d.y) > 1e-6 else 1e30
	var t_delta_z: float = absf(1.0 / d.z) if absf(d.z) > 1e-6 else 1e30

	var t_max_x: float = ((float(x + 1) - origin.x) if step_x > 0 else (origin.x - float(x))) * t_delta_x if step_x != 0 else 1e30
	var t_max_y: float = ((float(y + 1) - origin.y) if step_y > 0 else (origin.y - float(y))) * t_delta_y if step_y != 0 else 1e30
	var t_max_z: float = ((float(z + 1) - origin.z) if step_z > 0 else (origin.z - float(z))) * t_delta_z if step_z != 0 else 1e30

	var normal := Vector3i.ZERO
	var t: float = 0.0
	for _i in range(48):
		if t > max_dist:
			break
		if t > 0.05:
			var id := get_voxel_world(x, y, z)
			if id != VoxelIds.AIR and not VoxelIds.is_fluid(id):
				var cell := Vector3i(x, y, z)
				return {
					"hit": true,
					"pos": cell,
					"place_pos": cell + normal,
					"normal": Vector3(normal),
					"id": id,
					"dist": t,
				}
		if t_max_x < t_max_y:
			if t_max_x < t_max_z:
				x += step_x; t = t_max_x; t_max_x += t_delta_x
				normal = Vector3i(-step_x, 0, 0)
			else:
				z += step_z; t = t_max_z; t_max_z += t_delta_z
				normal = Vector3i(0, 0, -step_z)
		else:
			if t_max_y < t_max_z:
				y += step_y; t = t_max_y; t_max_y += t_delta_y
				normal = Vector3i(0, -step_y, 0)
			else:
				z += step_z; t = t_max_z; t_max_z += t_delta_z
				normal = Vector3i(0, 0, -step_z)
	return {"hit": false}

