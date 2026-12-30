class_name InfiniteWorld
extends Node3D

# =========================================================================
# TERARIUM — HYTALE INFINITE VOXEL WORLD ENGINE (60 FPS MOBILE!)
# - 24x24m face-culled voxel chunks with baked 4-corner per-vertex Voxel AO
# - FULL-HEIGHT hanging grass sides on 1-block terraces + sculpted limestone
#   cliffs on multi-block bluffs (authentic Hytale, ZERO Minecraft noise!)
# - 4 authentic Hytale leaf-card trees (Oak, Autumn Gold, Birch, Spruce Pine),
#   White-Stone Ruin Pillars & Mossy Cliff Boulders via batched MultiMesh
# - Luminous Hytale turquoise sky, clouds, atmospheric horizon mist & baked
#   WorldShadowMap for crisp directional tree shadows with zero extra pass!
# =========================================================================

const NEAR_RADIUS := 3  # 7x7 = 49 crisp 1.0m voxel chunks (168m x 168m!)
const FAR_RADIUS := 5   # 11x11 = 121 total chunks (264m x 264m seamless horizon!)
const INV_GRID := 1.0 / 8.0

var _chunks: Dictionary = {}
var _build_queue: Array[Dictionary] = []
var _last_player_chunk := Vector2i(99999, 99999)

var _voxel_mat: ShaderMaterial
var _foliage_mat: ShaderMaterial
var _water_mat: ShaderMaterial
var _occluder_mat: ShaderMaterial
var _cloud_ring: Node3D

var shadow_map: WorldShadowMap
var _static_casters: Array[Vector4] = []

var chunks_loaded_count := 0
var chunks_visible_count := 0

func initialize(start_pos: Vector3) -> void:
	WorldMath.ensure_init()
	shadow_map = WorldShadowMap.new()
	_setup_lighting_and_sky()
	_setup_shared_materials()
	_build_hytale_cloud_ring()
	_build_sanctuary_landmarks()

	var center := world_to_chunk(start_pos)
	_last_player_chunk = center
	for dz in range(-FAR_RADIUS, FAR_RADIUS + 1):
		for dx in range(-FAR_RADIUS, FAR_RADIUS + 1):
			var cc := Vector2i(center.x + dx, center.y + dz)
			var dist := maxi(absi(dx), absi(dz))
			var lod := 0 if dist <= NEAR_RADIUS else 1
			_build_chunk_now(cc, lod)

	shadow_map.build_immediate(self, Vector2(start_pos.x, start_pos.z))
	_sync_world_shadow_uniforms()

func _sync_world_shadow_uniforms() -> void:
	if shadow_map == null:
		return
	var tex := shadow_map.texture
	var rect := shadow_map.get_origin_and_inv_size()
	if _voxel_mat != null:
		_voxel_mat.set_shader_parameter("shadow_map", tex)
		_voxel_mat.set_shader_parameter("shadow_rect", rect)
	if _foliage_mat != null:
		_foliage_mat.set_shader_parameter("shadow_map", tex)
		_foliage_mat.set_shader_parameter("shadow_rect", rect)

func collect_shadow_casters_in_rect(orig: Vector2, size: float) -> Array[Vector4]:
	var out: Array[Vector4] = []
	var x0 := orig.x - 16.0
	var z0 := orig.y - 16.0
	var x1 := orig.x + size + 16.0
	var z1 := orig.y + size + 16.0
	for c in _static_casters:
		if c.x >= x0 and c.x <= x1 and c.y >= z0 and c.y <= z1:
			out.append(c)
	for key in _chunks.keys():
		var rec: Dictionary = _chunks[key]
		if rec.has("casters"):
			var clist: Array = rec["casters"]
			for c in clist:
				var cv: Vector4 = c
				if cv.x >= x0 and cv.x <= x1 and cv.y >= z0 and cv.y <= z1:
					out.append(cv)
	return out

static func world_to_chunk(pos: Vector3) -> Vector2i:
	return Vector2i(int(floor(pos.x / WorldMath.CHUNK_SIZE)), int(floor(pos.z / WorldMath.CHUNK_SIZE)))

func sample_height_fast(x: float, z: float) -> float:
	var ix := int(floor(x))
	var iz := int(floor(z))
	var cb := WorldMath.CHUNK_BLOCKS
	var cx := int(floor(float(ix) / float(cb)))
	var cz := int(floor(float(iz) / float(cb)))
	var cc := Vector2i(cx, cz)
	if _chunks.has(cc):
		var rec: Dictionary = _chunks[cc]
		if int(rec["lod"]) == 0:
			var heights: PackedInt32Array = rec["heights"]
			var lx := ix - cx * cb
			var lz := iz - cz * cb
			if lx >= 0 and lx < cb and lz >= 0 and lz < cb:
				return float(heights[(lz + 1) * (cb + 2) + (lx + 1)])
	return float(WorldMath.get_voxel_height(ix, iz))

func sample_normal_fast(x: float, z: float, _eps := 1.0) -> Vector3:
	return WorldMath.get_normal(x, z)

func _setup_lighting_and_sky() -> void:
	# Luminous Hytale daytime sky (bright azure zenith -> glowing turquoise-cyan horizon!)
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = load("res://shaders/stylized_sky.gdshader")
	sky_mat.set_shader_parameter("sun_dir", WorldMath.SUN_DIR)
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.76, 0.88, 0.96)
	env.ambient_light_energy = 0.85
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.04
	env.fog_enabled = false

	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.name = "SunLight"
	sun.light_color = Color(1.0, 0.96, 0.86)
	sun.light_energy = 1.15
	sun.shadow_enabled = false
	sun.look_at_from_position(WorldMath.SUN_DIR * 80.0, Vector3.ZERO, Vector3.UP)
	add_child(sun)

func _setup_shared_materials() -> void:
	var atlas := load("res://assets/textures/hytale_atlas.png")
	var macro := load("res://assets/textures/macro_wash.png")

	_voxel_mat = ShaderMaterial.new()
	_voxel_mat.shader = load("res://shaders/hytale_voxel.gdshader")
	_voxel_mat.set_shader_parameter("atlas_tex", atlas)
	_voxel_mat.set_shader_parameter("macro_wash", macro)
	_voxel_mat.set_shader_parameter("sun_dir", WorldMath.SUN_DIR)
	_voxel_mat.set_shader_parameter("fog_color", Color(0.62, 0.85, 0.96))
	_voxel_mat.set_shader_parameter("fog_start", 110.0)
	_voxel_mat.set_shader_parameter("fog_end", 245.0)

	_foliage_mat = ShaderMaterial.new()
	_foliage_mat.shader = load("res://shaders/hytale_foliage.gdshader")
	_foliage_mat.set_shader_parameter("atlas_tex", atlas)
	_foliage_mat.set_shader_parameter("sun_dir", WorldMath.SUN_DIR)
	_foliage_mat.set_shader_parameter("wind_strength", 0.06)
	_foliage_mat.set_shader_parameter("hero_push", 0.0)
	_foliage_mat.set_shader_parameter("fade_start", 0.0)
	_foliage_mat.set_shader_parameter("fade_end", 0.0)
	_foliage_mat.set_shader_parameter("fog_color", Color(0.62, 0.85, 0.96))
	_foliage_mat.set_shader_parameter("fog_start", 110.0)
	_foliage_mat.set_shader_parameter("fog_end", 245.0)

	_water_mat = ShaderMaterial.new()
	_water_mat.shader = load("res://shaders/stylized_water.gdshader")

	_occluder_mat = ShaderMaterial.new()
	_occluder_mat.shader = load("res://shaders/depth_occluder.gdshader")

func _build_hytale_cloud_ring() -> void:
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
	mm.instance_count = 36

	var rng := RandomNumberGenerator.new()
	rng.seed = 42024
	for i in range(36):
		var a := (float(i) / 36.0) * TAU + rng.randf_range(-0.1, 0.1)
		var dist := rng.randf_range(90.0, 195.0)
		var pos := Vector3(cos(a) * dist, rng.randf_range(64.0, 82.0), sin(a) * dist)
		var sc := Vector3(rng.randf_range(16.0, 34.0), rng.randf_range(3.2, 5.5), rng.randf_range(10.0, 20.0))
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(sc), pos))

	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = cmat
	mmi.layers = 1
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_cloud_ring.add_child(mmi)

func _build_sanctuary_landmarks() -> void:
	# Iconic Hytale Ancient White-Marble Ruin Pillars framing the Emerald Meadow horizon (ref 4!)
	var landmark_root := Node3D.new()
	landmark_root.name = "HytaleSanctuaryRuins"
	add_child(landmark_root)

	var pillar_mesh := TreeMeshes.get_hytale_ruin_pillar()
	var pillar_spots := [
		Vector2(24.0, -56.0),
		Vector2(36.0, -50.0),
		Vector2(-34.0, 10.0),
		Vector2(-46.0, 16.0),
		Vector2(6.0, 18.0),
	]
	for p2 in pillar_spots:
		var ix := int(floor(p2.x))
		var iz := int(floor(p2.y))
		var h := WorldMath.get_voxel_height(ix, iz)
		if h <= 0:
			continue
		var mi := MeshInstance3D.new()
		mi.mesh = pillar_mesh
		mi.material_override = _voxel_mat
		mi.position = Vector3(float(ix) + 0.5, float(h), float(iz) + 0.5)
		mi.layers = 1
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		landmark_root.add_child(mi)

		# Layer-3 depth occluder for crisp pixel-art creature occlusion behind ruins!
		var occ := MeshInstance3D.new()
		occ.mesh = pillar_mesh
		occ.material_override = _occluder_mat
		occ.position = mi.position
		occ.layers = 4
		occ.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		landmark_root.add_child(occ)

		_static_casters.append(Vector4(mi.position.x, mi.position.z, 2.2, float(h) + 7.0))

static func _hash_i(x: int, z: int, salt: int) -> float:
	var n := (x * 374761393 + z * 668265263 + salt * 1442695041) & 0x7FFFFFFF
	n = ((n ^ (n >> 13)) * 1274126177) & 0x7FFFFFFF
	return float(n & 0xFFFF) / 65535.0

static func _tile_uv(col: int, row: int) -> Rect2:
	var pad := 0.5 / 256.0
	return Rect2(
		Vector2(float(col) * INV_GRID + pad, float(row) * INV_GRID + pad),
		Vector2(INV_GRID - pad * 2.0, INV_GRID - pad * 2.0)
	)

static func _emit_quad_ao(st: SurfaceTool, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, n: Vector3, r: Rect2, tint: Color, a0: float, a1: float, a2: float, a3: float) -> void:
	var u0 := r.position.x; var v0 := r.position.y
	var u1 := r.end.x;      var v1 := r.end.y
	var c0 := Color(tint.r, tint.g, tint.b, a0)
	var c1 := Color(tint.r, tint.g, tint.b, a1)
	var c2 := Color(tint.r, tint.g, tint.b, a2)
	var c3 := Color(tint.r, tint.g, tint.b, a3)
	var uv0 := Vector2(u0, v1)
	var uv1 := Vector2(u1, v1)
	var uv2 := Vector2(u1, v0)
	var uv3 := Vector2(u0, v0)
	# Godot 4 front-face is CLOCKWISE when viewed from +n => (p1 - p0).cross(p2 - p0).dot(n) < 0!
	var flip := (p1 - p0).cross(p2 - p0).dot(n) > 0.0
	st.set_normal(n)
	if a0 + a2 > a1 + a3:
		if not flip:
			st.set_color(c0); st.set_uv(uv0); st.add_vertex(p0)
			st.set_color(c1); st.set_uv(uv1); st.add_vertex(p1)
			st.set_color(c2); st.set_uv(uv2); st.add_vertex(p2)
			st.set_color(c0); st.set_uv(uv0); st.add_vertex(p0)
			st.set_color(c2); st.set_uv(uv2); st.add_vertex(p2)
			st.set_color(c3); st.set_uv(uv3); st.add_vertex(p3)
		else:
			st.set_color(c0); st.set_uv(uv0); st.add_vertex(p0)
			st.set_color(c2); st.set_uv(uv2); st.add_vertex(p2)
			st.set_color(c1); st.set_uv(uv1); st.add_vertex(p1)
			st.set_color(c0); st.set_uv(uv0); st.add_vertex(p0)
			st.set_color(c3); st.set_uv(uv3); st.add_vertex(p3)
			st.set_color(c2); st.set_uv(uv2); st.add_vertex(p2)
	else:
		if not flip:
			st.set_color(c1); st.set_uv(uv1); st.add_vertex(p1)
			st.set_color(c2); st.set_uv(uv2); st.add_vertex(p2)
			st.set_color(c3); st.set_uv(uv3); st.add_vertex(p3)
			st.set_color(c1); st.set_uv(uv1); st.add_vertex(p1)
			st.set_color(c3); st.set_uv(uv3); st.add_vertex(p3)
			st.set_color(c0); st.set_uv(uv0); st.add_vertex(p0)
		else:
			st.set_color(c1); st.set_uv(uv1); st.add_vertex(p1)
			st.set_color(c3); st.set_uv(uv3); st.add_vertex(p3)
			st.set_color(c2); st.set_uv(uv2); st.add_vertex(p2)
			st.set_color(c1); st.set_uv(uv1); st.add_vertex(p1)
			st.set_color(c0); st.set_uv(uv0); st.add_vertex(p0)
			st.set_color(c3); st.set_uv(uv3); st.add_vertex(p3)

static func _corner_ao(h: int, s1: int, s2: int, diag: int) -> float:
	var b1 := 1 if s1 > h else 0
	var b2 := 1 if s2 > h else 0
	var bd := 1 if diag > h else 0
	if b1 == 1 and b2 == 1:
		return 0.42
	return 1.0 - float(b1 + b2 + bd) * 0.22

func _build_chunk_now(cc: Vector2i, lod: int) -> void:
	if _chunks.has(cc):
		var old_rec: Dictionary = _chunks[cc]
		if int(old_rec["lod"]) == lod:
			return
		(old_rec["node"] as Node3D).queue_free()
		_chunks.erase(cc)

	var cb := WorldMath.CHUNK_BLOCKS
	var ox := cc.x * cb
	var oz := cc.y * cb
	var step := 1 if lod == 0 else 2
	var cells := cb / step
	var pad_stride := cells + 2

	# Sample padded integer height & biome grids once (blazing fast O(1) neighbor lookups!)
	var heights := PackedInt32Array()
	heights.resize(pad_stride * pad_stride)
	var biomes := PackedByteArray()
	biomes.resize(pad_stride * pad_stride)
	var has_water := false

	for gz in range(pad_stride):
		var wz := oz + (gz - 1) * step
		for gx in range(pad_stride):
			var wx := ox + (gx - 1) * step
			var idx := gz * pad_stride + gx
			var h := WorldMath.get_voxel_height(wx, wz)
			heights[idx] = h
			biomes[idx] = WorldMath.get_biome_id(float(wx) + 0.5, float(wz) + 0.5)
			if h < 0 and gx >= 1 and gx <= cells and gz >= 1 and gz <= cells:
				has_water = true

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bs := float(step)

	var uv_grass_top := _tile_uv(0, 0)
	var uv_grass_side := _tile_uv(1, 0)
	var uv_autumn_top := _tile_uv(2, 0)
	var uv_autumn_side := _tile_uv(3, 0)
	var uv_dirt_top := _tile_uv(4, 0)
	var uv_dirt_side := _tile_uv(5, 0)
	var uv_sand := _tile_uv(6, 0)
	var uv_moss_stone := _tile_uv(7, 0)
	var uv_stone := _tile_uv(0, 1)
	var uv_dark_stone := _tile_uv(1, 1)
	var uv_snow := _tile_uv(7, 1)

	for lz in range(cells):
		var gz := lz + 1
		var wz := float(oz + lz * step)
		for lx in range(cells):
			var gx := lx + 1
			var wx := float(ox + lx * step)
			var idx := gz * pad_stride + gx
			var h := heights[idx]
			var bid := biomes[idx]
			var y_top := float(h)

			var h_l := heights[idx - 1]
			var h_r := heights[idx + 1]
			var h_n := heights[idx - pad_stride]
			var h_s := heights[idx + pad_stride]
			var h_nl := heights[idx - pad_stride - 1]
			var h_nr := heights[idx - pad_stride + 1]
			var h_sl := heights[idx + pad_stride - 1]
			var h_sr := heights[idx + pad_stride + 1]

			# Determine Hytale surface block material
			var is_sand := (h <= 0)
			var is_snow := (h >= 21)
			var is_cliff_top := (h >= 15 and not is_snow)
			var is_path := (lod == 0 and not is_sand and not is_snow and WorldMath.is_dirt_path(wx + 0.5, wz + 0.5))

			var top_uv := uv_grass_top
			var side_top_uv := uv_grass_side
			var top_tint := Color.WHITE
			if is_sand:
				top_uv = uv_sand
				side_top_uv = uv_sand
			elif is_snow:
				top_uv = uv_snow
				side_top_uv = uv_stone
			elif is_path:
				top_uv = uv_dirt_top
				side_top_uv = uv_dirt_side
			elif is_cliff_top and (maxi(h - h_l, maxi(h - h_r, maxi(h - h_n, h - h_s))) >= 3):
				top_uv = uv_stone
				side_top_uv = uv_stone
			elif bid == 1:
				top_uv = uv_autumn_top
				side_top_uv = uv_autumn_side
			elif bid == 2:
				top_uv = uv_grass_top
				side_top_uv = uv_grass_side
				top_tint = Color(0.86, 0.94, 0.88)

			# --- TOP FACE WITH BAKED 4-CORNER HYTALE VOXEL AO! ---
			var ao00 := _corner_ao(h, h_l, h_n, h_nl)
			var ao10 := _corner_ao(h, h_r, h_n, h_nr)
			var ao11 := _corner_ao(h, h_r, h_s, h_sr)
			var ao01 := _corner_ao(h, h_l, h_s, h_sl)
			_emit_quad_ao(
				st,
				Vector3(wx, y_top, wz + bs),
				Vector3(wx + bs, y_top, wz + bs),
				Vector3(wx + bs, y_top, wz),
				Vector3(wx, y_top, wz),
				Vector3.UP, top_uv, top_tint, ao01, ao11, ao10, ao00
			)

			# --- EXPOSED SIDE FACES (ONLY WHERE NEIGHBOR IS LOWER!) ---
			var dirs := [
				[h_s, Vector3.BACK,    Vector3(wx, 0.0, wz + bs), Vector3(wx + bs, 0.0, wz + bs)],
				[h_n, Vector3.FORWARD, Vector3(wx + bs, 0.0, wz), Vector3(wx, 0.0, wz)],
				[h_r, Vector3.RIGHT,   Vector3(wx + bs, 0.0, wz + bs), Vector3(wx + bs, 0.0, wz)],
				[h_l, Vector3.LEFT,    Vector3(wx, 0.0, wz), Vector3(wx, 0.0, wz + bs)],
			]
			for d_info in dirs:
				var nh: int = d_info[0]
				if nh >= h:
					continue
				var fn: Vector3 = d_info[1]
				var b0: Vector3 = d_info[2]
				var b1: Vector3 = d_info[3]
				var drop := h - nh
				var max_rows := mini(drop, 10)
				for row_i in range(max_rows):
					var ry_hi := float(h - row_i)
					var ry_lo := float(h - row_i - 1) if (row_i < max_rows - 1) else float(nh)
					var s_uv := side_top_uv
					var s_tint := top_tint
					if row_i == 0:
						if drop >= 2 and not is_sand and not is_path and not is_snow and bid != 1:
							s_uv = uv_moss_stone
							s_tint = Color.WHITE
					elif row_i <= 2:
						s_uv = uv_stone
						s_tint = Color.WHITE
					else:
						s_uv = uv_dark_stone
						s_tint = Color.WHITE

					var ao_lo := 0.62 if (row_i == max_rows - 1) else 0.88
					var ao_hi := 0.96 if (row_i == 0) else 0.88
					_emit_quad_ao(
						st,
						Vector3(b0.x, ry_lo, b0.z),
						Vector3(b1.x, ry_lo, b1.z),
						Vector3(b1.x, ry_hi, b1.z),
						Vector3(b0.x, ry_hi, b0.z),
						fn, s_uv, s_tint, ao_lo, ao_lo, ao_hi, ao_hi
					)

	var chunk_node := Node3D.new()
	chunk_node.name = "HytaleChunk_%d_%d" % [cc.x, cc.y]
	add_child(chunk_node)

	var terrain_mesh := st.commit()
	var mi := MeshInstance3D.new()
	mi.name = "VoxelTerrain"
	mi.mesh = terrain_mesh
	mi.material_override = _voxel_mat
	mi.layers = 1
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	chunk_node.add_child(mi)

	# Layer-3 depth occluder for near chunks so pixel-art creatures hide behind voxel ledges!
	if lod == 0:
		var occ := MeshInstance3D.new()
		occ.name = "VoxelOccluder"
		occ.mesh = terrain_mesh
		occ.material_override = _occluder_mat
		occ.layers = 4
		occ.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		chunk_node.add_child(occ)

	# Sparkling turquoise Hytale water plane whenever this chunk contains river/lake blocks
	if has_water:
		var wplane := PlaneMesh.new()
		wplane.size = Vector2(WorldMath.CHUNK_SIZE, WorldMath.CHUNK_SIZE)
		var wmi := MeshInstance3D.new()
		wmi.name = "HytaleWater"
		wmi.mesh = wplane
		wmi.material_override = _water_mat
		wmi.position = Vector3(float(ox) + WorldMath.CHUNK_SIZE * 0.5, WorldMath.WATER_Y - 0.18, float(oz) + WorldMath.CHUNK_SIZE * 0.5)
		wmi.layers = 1
		wmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		chunk_node.add_child(wmi)

	# Populate Hytale leaf-card Trees & mossy Boulders on crisp near chunks (plus sparse far silhouettes!)
	var casters: Array[Vector4] = []
	_populate_chunk_trees_and_rocks(chunk_node, cc, ox, oz, lod, casters)

	_chunks[cc] = {
		"node": chunk_node,
		"lod": lod,
		"heights": heights,
		"center": Vector3(float(ox) + WorldMath.CHUNK_SIZE * 0.5, 4.0, float(oz) + WorldMath.CHUNK_SIZE * 0.5),
		"casters": casters,
	}
	chunks_loaded_count = _chunks.size()

func _populate_chunk_trees_and_rocks(parent: Node3D, cc: Vector2i, ox: int, oz: int, lod: int, casters: Array[Vector4]) -> void:
	var oak_xforms: Array[Transform3D] = []
	var autumn_xforms: Array[Transform3D] = []
	var birch_xforms: Array[Transform3D] = []
	var pine_xforms: Array[Transform3D] = []
	var boulder_xforms: Array[Transform3D] = []

	var stride := 6 if lod == 0 else 12
	var cb := WorldMath.CHUNK_BLOCKS
	for lz in range(2, cb - 2, stride):
		for lx in range(2, cb - 2, stride):
			var jx := int(_hash_i(ox + lx, oz + lz, 101) * float(stride - 2))
			var jz := int(_hash_i(ox + lx, oz + lz, 202) * float(stride - 2))
			var wx := ox + lx + jx
			var wz := oz + lz + jz

			# Keep immediate hero spawn & main creature showcase clearing open for scenic sightlines!
			var d_spawn := Vector2(float(wx) - WorldMath.PLAYER_SPAWN_XZ.x, float(wz) - WorldMath.PLAYER_SPAWN_XZ.y).length()
			if d_spawn < 13.0:
				continue
			# Keep showcase meadow strip around Fox Witch / Slime / Bird / Cow clear of trunks
			if wx > -33 and wx < -8 and wz > 35 and wz < 58:
				continue

			var h := WorldMath.get_voxel_height(wx, wz)
			if h <= 0 or h >= 19:
				continue
			if not WorldMath.is_flat_for_prop(wx, wz, 1):
				continue

			var roll := _hash_i(wx, wz, 303)
			var bid := WorldMath.get_biome_id(float(wx) + 0.5, float(wz) + 0.5)
			var yaw := _hash_i(wx, wz, 404) * TAU
			var sc := 0.85 + _hash_i(wx, wz, 505) * 0.42
			var pos := Vector3(float(wx) + 0.5, float(h), float(wz) + 0.5)
			var xf := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(sc, sc, sc)), pos)

			if roll < 0.24:
				# Spawn authentic Hytale tree appropriate to biome (with golden autumn trees accenting meadows like ref 6!)
				var type_r := _hash_i(wx, wz, 606)
				if bid == 1:
					if type_r < 0.72:
						autumn_xforms.append(xf)
					else:
						oak_xforms.append(xf)
				elif bid == 2 or h >= 11:
					if type_r < 0.70:
						pine_xforms.append(xf)
					else:
						birch_xforms.append(xf)
				else:
					if type_r < 0.46:
						oak_xforms.append(xf)
					elif type_r < 0.70:
						autumn_xforms.append(xf)
					elif type_r < 0.88:
						birch_xforms.append(xf)
					else:
						pine_xforms.append(xf)
				casters.append(Vector4(pos.x, pos.z, 3.2 * sc, pos.y + 8.5 * sc))
			elif lod == 0 and roll > 0.88:
				var bsc := 0.75 + _hash_i(wx, wz, 707) * 0.55
				boulder_xforms.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(bsc, bsc, bsc)), pos))
				casters.append(Vector4(pos.x, pos.z, 1.3 * bsc, pos.y + 1.8 * bsc))

	_add_tree_batch(parent, "HytaleOaks", TreeMeshes.get_hytale_oak(), oak_xforms)
	_add_tree_batch(parent, "HytaleAutumns", TreeMeshes.get_hytale_autumn_oak(), autumn_xforms)
	_add_tree_batch(parent, "HytaleBirches", TreeMeshes.get_hytale_birch(), birch_xforms)
	_add_tree_batch(parent, "HytalePines", TreeMeshes.get_hytale_pine(), pine_xforms)
	_add_mesh_batch(parent, "HytaleBoulders", TreeMeshes.get_hytale_boulder(), _voxel_mat, boulder_xforms)

func _add_tree_batch(parent: Node3D, label: String, pair: Dictionary, xforms: Array[Transform3D]) -> void:
	if xforms.is_empty():
		return
	_add_mesh_batch(parent, label + "_Wood", pair["wood"] as ArrayMesh, _voxel_mat, xforms)
	_add_mesh_batch(parent, label + "_Leaves", pair["leaves"] as ArrayMesh, _foliage_mat, xforms)

func _add_mesh_batch(parent: Node3D, label: String, mesh: ArrayMesh, mat: Material, xforms: Array[Transform3D]) -> void:
	if xforms.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in range(xforms.size()):
		mm.set_instance_transform(i, xforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = label
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.layers = 1
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mmi)

func update_streaming(player_pos: Vector3, active_cam: Camera3D, delta: float) -> bool:
	if _cloud_ring != null:
		_cloud_ring.position = Vector3(player_pos.x, 0.0, player_pos.z)
		_cloud_ring.rotation.y += delta * 0.004

	var c := world_to_chunk(player_pos)
	if c != _last_player_chunk:
		_last_player_chunk = c
		_reconcile_chunks(c)

	# Build at most 2 queued chunks per frame so walking NEVER causes frame drops!
	var built := 0
	while built < 2 and not _build_queue.is_empty():
		var req: Dictionary = _build_queue.pop_front()
		var cc: Vector2i = req["cc"]
		var lod: int = req["lod"]
		if maxi(absi(cc.x - _last_player_chunk.x), absi(cc.y - _last_player_chunk.y)) <= FAR_RADIUS:
			_build_chunk_now(cc, lod)
			built += 1

	if active_cam != null:
		_cull_chunks_to_camera(active_cam)

	var shadow_updated := false
	if shadow_map != null:
		shadow_updated = shadow_map.update_incremental(self, Vector2(player_pos.x, player_pos.z))
		if shadow_updated:
			_sync_world_shadow_uniforms()
	return shadow_updated

func _reconcile_chunks(center: Vector2i) -> void:
	var to_remove: Array[Vector2i] = []
	for key in _chunks.keys():
		var cc: Vector2i = key
		if maxi(absi(cc.x - center.x), absi(cc.y - center.y)) > FAR_RADIUS + 1:
			to_remove.append(cc)
	for cc in to_remove:
		((_chunks[cc] as Dictionary)["node"] as Node3D).queue_free()
		_chunks.erase(cc)

	_build_queue.clear()
	for ring in range(0, FAR_RADIUS + 1):
		for dz in range(-ring, ring + 1):
			for dx in range(-ring, ring + 1):
				if maxi(absi(dx), absi(dz)) != ring:
					continue
				var cc := Vector2i(center.x + dx, center.y + dz)
				var want_lod := 0 if ring <= NEAR_RADIUS else 1
				if not _chunks.has(cc) or int((_chunks[cc] as Dictionary)["lod"]) != want_lod:
					_build_queue.append({"cc": cc, "lod": want_lod})

func _cull_chunks_to_camera(cam: Camera3D) -> void:
	var cam_pos := cam.global_position
	var cam_fwd := -cam.global_basis.z
	cam_fwd.y = 0.0
	if cam_fwd.length_squared() > 0.001:
		cam_fwd = cam_fwd.normalized()

	var vis := 0
	for key in _chunks.keys():
		var rec: Dictionary = _chunks[key]
		var node: Node3D = rec["node"]
		var cpos: Vector3 = rec["center"]
		var flat := Vector3(cpos.x - cam_pos.x, 0.0, cpos.z - cam_pos.z)
		var dist := flat.length()
		var show := true
		if dist > 205.0:
			show = false
		elif dist > 30.0:
			var dot_f := flat.dot(cam_fwd) / dist
			if dot_f < 0.10:
				show = false
		node.visible = show
		if show:
			vis += 1
	chunks_visible_count = vis
