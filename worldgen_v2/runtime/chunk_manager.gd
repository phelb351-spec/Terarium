class_name ChunkManager
extends Node3D

# =========================================================================
# WORLDGEN V2 — MAIN-THREAD CUBIC CHUNK MANAGER (16x16x16 STREAMING!)
# - Only main-thread owner of MeshInstance3D / Layer-3 depth occluders
# - Frame-budgeted uploads (max 4 chunks/frame) -> zero camera stutters!
# - Automatic clean unloading of distant chunks -> zero memory leaks!
# - Compatible height/shadow/biome interface for RockHero, PixelEnemies & Flora!
# =========================================================================

const HORIZ_RADIUS := 5 # 11x11 = 121 columns (176m x 176m crisp 3D Cubic Chunks!)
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
var _tree_nodes: Dictionary = {}      # Vector2i column -> Node3D
var _column_perches: Dictionary = {}  # Vector2i column -> Array[Vector3]
var _column_trunks: Dictionary = {}   # Vector2i column -> Array[Vector2]

var _chunk_nodes: Dictionary = {} # Vector3i -> Node3D
var _pending_queue: Array[Vector3i] = []
var _last_center_col := Vector2i(999999, 999999)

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

	# Synchronously build initial immediate radius around player (3x3 columns x 5 vertical chunks)
	var ccol := _world_to_col(start_pos)
	_last_center_col = ccol
	var init_r: int = 3
	for dz in range(-init_r, init_r + 1):
		for dx in range(-init_r, init_r + 1):
			for cy in range(MIN_CY, MAX_CY + 1):
				var cpos := Vector3i(ccol.x + dx, cy, ccol.y + dz)
				var res := scheduler.generate_chunk_sync(cpos)
				_commit_chunk_mesh(res)
			_build_column_hytale_trees(Vector2i(ccol.x + dx, ccol.y + dz))

	# Re-mesh inner border chunks with now-present neighbors for 100% seamless cross-chunk AO!
	for dz in range(-init_r + 1, init_r):
		for dx in range(-init_r + 1, init_r):
			for cy in range(MIN_CY, MAX_CY + 1):
				var cpos := Vector3i(ccol.x + dx, cy, ccol.y + dz)
				_remesh_existing_sync(cpos)

	_enqueue_missing_chunks(ccol, Vector3(0.0, 0.0, -1.0))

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
	for key in _tree_nodes.keys():
		(_tree_nodes[key] as Node3D).queue_free()
	_tree_nodes.clear()
	_column_perches.clear()
	_column_trunks.clear()
	_pending_queue.clear()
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
		for ch in _cloud_ring.get_children():
			if ch is GeometryInstance3D and ch.material_override is StandardMaterial3D:
				var cmat := ch.material_override as StandardMaterial3D
				var cloud_col := Color(
					clampf(tod_light.r * 0.96, 0.10, 1.0),
					clampf(tod_light.g * 0.97, 0.15, 1.0),
					clampf(tod_light.b * 1.02, 0.24, 1.0),
					0.92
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

func sample_height_fast(x: float, z: float) -> float:
	var wx: int = int(floor(x))
	var wz: int = int(floor(z))
	var cx: int = int(floor(float(wx) / 16.0))
	var cz: int = int(floor(float(wz) / 16.0))
	var lx: int = posmod(wx, 16)
	var lz: int = posmod(wz, 16)

	for cy in range(MAX_CY, MIN_CY - 1, -1):
		var cd := scheduler.get_chunk_data(Vector3i(cx, cy, cz))
		if cd == null or cd.mode == ChunkData.MODE_UNIFORM_EMPTY:
			continue
		for ly in range(15, -1, -1):
			var vid: int = cd.get_voxel(lx, ly, lz)
			if VoxelIds.is_solid(vid) and VoxelIds.get_pass(vid) == VoxelIds.PASS_OPAQUE:
				return float(cy * 16 + ly + 1)

	var col := ctx.get_or_build_column(cx, cz)
	return floorf(col.get_surface_y(lx, lz)) + 1.0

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
	env.ambient_light_color = Color(0.56, 0.72, 0.86)
	env.ambient_light_energy = 0.45
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.94
	env.fog_enabled = false

	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.name = "SunLight"
	sun.light_color = Color(1.0, 0.95, 0.84)
	sun.light_energy = 1.05
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_split_1 = 0.28
	sun.directional_shadow_max_distance = 86.0
	sun.directional_shadow_fade_start = 0.82
	sun.directional_shadow_blend_splits = true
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
	_mat_tree_wood.set_shader_parameter("fog_color", Color(0.56, 0.82, 0.96))
	_mat_tree_wood.set_shader_parameter("fog_start", 74.0)
	_mat_tree_wood.set_shader_parameter("fog_end", 158.0)

	var frond_tex := load("res://assets/textures/hytale_leaf_frond.png")

	_mat_tree_leaves = ShaderMaterial.new()
	_mat_tree_leaves.shader = load("res://shaders/hytale_foliage.gdshader")
	_mat_tree_leaves.set_shader_parameter("atlas_tex", frond_tex)
	_mat_tree_leaves.set_shader_parameter("wind_strength", 0.055)
	_mat_tree_leaves.set_shader_parameter("hero_push", 0.0)
	_mat_tree_leaves.set_shader_parameter("fade_start", 0.0)
	_mat_tree_leaves.set_shader_parameter("fade_end", 0.0)
	_mat_tree_leaves.set_shader_parameter("fog_color", Color(0.56, 0.82, 0.96))
	_mat_tree_leaves.set_shader_parameter("fog_start", 74.0)
	_mat_tree_leaves.set_shader_parameter("fog_end", 158.0)
	_mat_tree_leaves.set_shader_parameter("emissive_boost", 0.0)

	_mat_ash_leaves = ShaderMaterial.new()
	_mat_ash_leaves.shader = load("res://shaders/hytale_foliage.gdshader")
	_mat_ash_leaves.set_shader_parameter("atlas_tex", frond_tex)
	_mat_ash_leaves.set_shader_parameter("wind_strength", 0.055)
	_mat_ash_leaves.set_shader_parameter("hero_push", 0.0)
	_mat_ash_leaves.set_shader_parameter("fade_start", 0.0)
	_mat_ash_leaves.set_shader_parameter("fade_end", 0.0)
	_mat_ash_leaves.set_shader_parameter("fog_color", Color(0.56, 0.82, 0.96))
	_mat_ash_leaves.set_shader_parameter("fog_start", 74.0)
	_mat_ash_leaves.set_shader_parameter("fog_end", 158.0)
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
				oak_x.append(xf); pair_ref = oak_pair
			"hytale_autumn":
				aut_x.append(xf); pair_ref = aut_pair
			"hytale_birch":
				bir_x.append(xf); pair_ref = bir_pair
			"hytale_pine":
				pin_x.append(xf); pair_ref = pin_pair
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
							var wx: float = float(x0 + lx) + 0.5
							var wy: float = float(cy * 16 + ly)
							var wz: float = float(z0 + lz) + 0.5
							var yaw: float = WorldSeed.hash_float01(ctx.world_seed, x0 + lx, cy * 16 + ly, z0 + lz, 1199) * TAU
							var xf := Transform3D(Basis(Vector3.UP, yaw), Vector3(wx, wy - 0.12, wz))
							ash_x.append(xf)
							trunks.append(Vector2(wx, wz))
							for lp in (ash_pair["perches"] as Array):
								perches.append(xf * (lp as Vector3))
							break

	var node := Node3D.new()
	node.name = "Trees_%d_%d" % [col_pos.x, col_pos.y]
	add_child(node)
	_add_tree_pair(node, "Oak", oak_pair, oak_x, _mat_tree_leaves)
	_add_tree_pair(node, "Autumn", aut_pair, aut_x, _mat_tree_leaves)
	_add_tree_pair(node, "Birch", bir_pair, bir_x, _mat_tree_leaves)
	_add_tree_pair(node, "Pine", pin_pair, pin_x, _mat_tree_leaves)
	_add_tree_pair(node, "AshCave", ash_pair, ash_x, _mat_ash_leaves)
	_tree_nodes[col_pos] = node
	if not perches.is_empty():
		_column_perches[col_pos] = perches
	if not trunks.is_empty():
		_column_trunks[col_pos] = trunks

func _add_tree_pair(parent: Node3D, label: String, pair: Dictionary, xforms: Array[Transform3D], leaf_mat: Material) -> void:
	if xforms.is_empty():
		return
	for sub in [
		[label + "_W", pair["wood"], _mat_tree_wood, GeometryInstance3D.SHADOW_CASTING_SETTING_ON],
		[label + "_L", pair["leaves"], leaf_mat, GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED],
	]:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = sub[1] as ArrayMesh
		mm.instance_count = xforms.size()
		for i in range(xforms.size()):
			mm.set_instance_transform(i, xforms[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = String(sub[0])
		mmi.multimesh = mm
		mmi.material_override = sub[2] as Material
		mmi.layers = 1
		mmi.cast_shadow = int(sub[3]) as GeometryInstance3D.ShadowCastingSetting
		parent.add_child(mmi)

		# Layer-3 depth occluder so pixel-art mobs behind tree trunks/canopies NEVER bleed through!
		var occ_mmi := MultiMeshInstance3D.new()
		occ_mmi.name = label + "_" + String(sub[0]) + "_Occ"
		occ_mmi.multimesh = mm
		occ_mmi.material_override = _mat_occluder
		occ_mmi.layers = 4
		occ_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(occ_mmi)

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
	var mesh_data: Dictionary = res["mesh_data"]

	if _chunk_nodes.has(cpos):
		(_chunk_nodes[cpos] as Node3D).queue_free()
		_chunk_nodes.erase(cpos)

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
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cpos.y >= 1 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(mi)

		# Attach Layer-3 depth occluder on ALL solid chunks (cy >= 0) so mobs never bleed through walls/caves!
		var op_buf: ChunkMesher.SurfaceBuf = mesh_data["opaque"]
		if not op_buf.is_empty():
			var occ_am := ArrayMesh.new()
			occ_am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, op_buf.to_arrays())
			var occ := MeshInstance3D.new()
			occ.name = "ChunkOcc"
			occ.mesh = occ_am
			occ.material_override = _mat_occluder
			occ.layers = 4
			occ.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.add_child(occ)

	_chunk_nodes[cpos] = node
	chunks_loaded_count = _chunk_nodes.size()

func update_streaming(player_pos: Vector3, active_cam: Camera3D, delta: float) -> bool:
	if _cloud_ring != null:
		_cloud_ring.position = Vector3(player_pos.x, 0.0, player_pos.z)
		_cloud_ring.rotation.y += delta * 0.003

	var ccol := _world_to_col(player_pos)
	var cam_fwd := -active_cam.global_basis.z if active_cam != null else Vector3(0.0, 0.0, -1.0)
	if ccol != _last_center_col:
		_last_center_col = ccol
		_unload_distant_chunks(ccol)
		_enqueue_missing_chunks(ccol, cam_fwd)

	var dispatched: int = 0
	while dispatched < MAX_DISPATCH_PER_FRAME and not _pending_queue.is_empty():
		var cpos: Vector3i = _pending_queue.pop_front()
		if absi(cpos.x - ccol.x) <= HORIZ_RADIUS and absi(cpos.z - ccol.y) <= HORIZ_RADIUS:
			if not scheduler.is_queued_or_loaded(cpos):
				scheduler.submit_async(cpos)
				dispatched += 1

	var ready := scheduler.pop_completed(MAX_UPLOADS_PER_FRAME)
	for res in ready:
		var cpos: Vector3i = res["cpos"]
		if absi(cpos.x - ccol.x) <= HORIZ_RADIUS + 1 and absi(cpos.z - ccol.y) <= HORIZ_RADIUS + 1:
			_commit_chunk_mesh(res)
			if cpos.y == 2:
				_build_column_hytale_trees(Vector2i(cpos.x, cpos.z))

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
		scheduler.remove_chunk_data(cpos)

	var drop_t: Array[Vector2i] = []
	for tkey in _tree_nodes.keys():
		var cp: Vector2i = tkey
		if maxi(absi(cp.x - center_col.x), absi(cp.y - center_col.y)) > HORIZ_RADIUS + 1:
			drop_t.append(cp)
	for cp in drop_t:
		(_tree_nodes[cp] as Node3D).queue_free()
		_tree_nodes.erase(cp)
		_column_perches.erase(cp)
		_column_trunks.erase(cp)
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

func _cull_to_camera(cam: Camera3D) -> void:
	var cam_pos := cam.global_position
	var cam_fwd := -cam.global_basis.z
	cam_fwd.y = 0.0
	if cam_fwd.length_squared() > 0.001:
		cam_fwd = cam_fwd.normalized()

	var on_surface: bool = cam_pos.y > 28.0
	var vis: int = 0
	for key in _chunk_nodes.keys():
		var cpos: Vector3i = key
		var node: Node3D = _chunk_nodes[key]
		var center := Vector3(float(cpos.x * 16 + 8), float(cpos.y * 16 + 8), float(cpos.z * 16 + 8))
		var flat := Vector3(center.x - cam_pos.x, 0.0, center.z - cam_pos.z)
		var dist := flat.length()
		var show := true
		if on_surface and cpos.y == 0 and dist > 20.0:
			# Cull deep subterranean cave chunks when player is high on the surface -> huge mobile GPU win!
			show = false
		elif dist > 148.0:
			show = false
		elif dist > 22.0:
			if (flat.dot(cam_fwd) / dist) < 0.14:
				show = false
		node.visible = show
		if show:
			vis += 1
			var occ := node.get_node_or_null("ChunkOcc") as Node3D
			if occ != null:
				occ.visible = (dist < 62.0)

	for tkey in _tree_nodes.keys():
		var cp: Vector2i = tkey
		var tnode: Node3D = _tree_nodes[tkey]
		var tcenter := Vector3(float(cp.x * 16 + 8), 36.0, float(cp.y * 16 + 8))
		var flat := Vector3(tcenter.x - cam_pos.x, 0.0, tcenter.z - cam_pos.z)
		var dist := flat.length()
		var show := true
		if not on_surface and cam_pos.y < 22.0:
			show = false
		elif dist > 148.0:
			show = false
		elif dist > 22.0:
			if (flat.dot(cam_fwd) / dist) < 0.14:
				show = false
		tnode.visible = show

	chunks_visible_count = vis

func get_sun_light() -> DirectionalLight3D:
	return get_node_or_null("SunLight") as DirectionalLight3D

func get_world_env() -> WorldEnvironment:
	return get_node_or_null("WorldEnvironment") as WorldEnvironment

func get_voxel_world(wx: int, wy: int, wz: int) -> int:
	if scheduler == null:
		return VoxelIds.AIR
	var cx: int = floori(float(wx) / 16.0)
	var cy: int = floori(float(wy) / 16.0)
	var cz: int = floori(float(wz) / 16.0)
	var cd := scheduler.get_chunk_data(Vector3i(cx, cy, cz))
	if cd == null:
		return VoxelIds.AIR
	return cd.get_voxel(posmod(wx, 16), posmod(wy, 16), posmod(wz, 16))

func set_voxel_world(wx: int, wy: int, wz: int, id: int) -> bool:
	if scheduler == null:
		return false
	var cx: int = floori(float(wx) / 16.0)
	var cy: int = floori(float(wy) / 16.0)
	var cz: int = floori(float(wz) / 16.0)
	var cpos := Vector3i(cx, cy, cz)
	var cd := scheduler.get_chunk_data(cpos)
	if cd == null:
		return false
	var lx: int = posmod(wx, 16)
	var ly: int = posmod(wy, 16)
	var lz: int = posmod(wz, 16)
	cd.set_voxel(lx, ly, lz, id)
	_remesh_single_chunk_now(cpos)
	if lx == 0:  _remesh_single_chunk_now(cpos + Vector3i(-1, 0, 0))
	if lx == 15: _remesh_single_chunk_now(cpos + Vector3i( 1, 0, 0))
	if ly == 0:  _remesh_single_chunk_now(cpos + Vector3i(0, -1, 0))
	if ly == 15: _remesh_single_chunk_now(cpos + Vector3i(0,  1, 0))
	if lz == 0:  _remesh_single_chunk_now(cpos + Vector3i(0, 0, -1))
	if lz == 15: _remesh_single_chunk_now(cpos + Vector3i(0, 0,  1))
	return true

func _remesh_single_chunk_now(cpos: Vector3i) -> void:
	var cd := scheduler.get_chunk_data(cpos)
	if cd == null:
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

func raycast_voxel(origin: Vector3, dir: Vector3, max_dist := 5.5) -> Dictionary:
	var d := dir.normalized()
	var prev_cell := Vector3i(floori(origin.x), floori(origin.y), floori(origin.z))
	var step := 0.16
	var t := 0.25
	while t <= max_dist:
		var p := origin + d * t
		var cell := Vector3i(floori(p.x), floori(p.y), floori(p.z))
		var id := get_voxel_world(cell.x, cell.y, cell.z)
		if id != VoxelIds.AIR and not VoxelIds.is_fluid(id):
			return {"hit": true, "pos": cell, "place_pos": prev_cell, "id": id, "dist": t}
		prev_cell = cell
		t += step
	return {"hit": false}

