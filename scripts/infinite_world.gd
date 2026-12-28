class_name InfiniteWorld
extends Node3D

# =========================================================================
# TRUE INFINITE CHUNK-STREAMED OPEN WORLD (64m chunks, 2-tier LOD)
# - Near Detailed Ring (radius 3 => 448m x 448m): full terrain, water,
#   tall pines, broadleaf trees, seamless grass, wildflowers, reeds, boulders
# - Far Horizon Ring (radius 4..6 => up to ~830m view distance!): lightweight
#   terrain + distant silhouettes fading smoothly into cerulean sky haze!
# - Streams infinitely as the player rolls or flies in ANY direction!
# =========================================================================

const NEAR_RADIUS := 3
const FAR_RADIUS := 6
const COLLISION_RADIUS := 1

var _chunks: Dictionary = {} # Vector2i -> Dictionary {node, lod, has_col}
var _build_queue: Array[Dictionary] = []
var _last_player_chunk := Vector2i(99999, 99999)

var _terrain_mat: ShaderMaterial
var _water_mat: ShaderMaterial
var _rock_mat: ShaderMaterial
var _tree_mat: ShaderMaterial
var _trunk_mat: StandardMaterial3D
var _grass_mat: ShaderMaterial
var _flower_mat: ShaderMaterial
var _occluder_mat: Material

var chunks_loaded_count := 0

func initialize(start_pos: Vector3) -> void:
	WorldMath.ensure_init()
	_setup_lighting_and_sky()
	_setup_shared_materials()
	_build_starting_sanctuary_landmarks()
	# Pre-warm the initial view synchronously so frame 1 is 100% lush!
	var center := world_to_chunk(start_pos)
	_last_player_chunk = center
	for dz in range(-FAR_RADIUS, FAR_RADIUS + 1):
		for dx in range(-FAR_RADIUS, FAR_RADIUS + 1):
			var cc := Vector2i(center.x + dx, center.y + dz)
			var dist := maxi(absi(dx), absi(dz))
			if dist > FAR_RADIUS:
				continue
			var lod := 0 if dist <= NEAR_RADIUS else 1
			var need_col := dist <= COLLISION_RADIUS
			_build_chunk_now(cc, lod, need_col)

static func world_to_chunk(pos: Vector3) -> Vector2i:
	return Vector2i(int(floor(pos.x / WorldMath.CHUNK_SIZE)), int(floor(pos.z / WorldMath.CHUNK_SIZE)))

func update_streaming(player_pos: Vector3) -> void:
	var pc := world_to_chunk(player_pos)
	if pc != _last_player_chunk:
		_last_player_chunk = pc
		_reconcile_chunks(pc)

	# Process up to 2 queued chunks per frame so mobile framerate stays silky smooth!
	var budget := 2
	while budget > 0 and not _build_queue.is_empty():
		var job: Dictionary = _build_queue.pop_front()
		var cc: Vector2i = job["coord"]
		var lod: int = job["lod"]
		var col: bool = job["col"]
		if maxi(absi(cc.x - pc.x), absi(cc.y - pc.y)) <= FAR_RADIUS:
			_build_chunk_now(cc, lod, col)
			budget -= 1

func _reconcile_chunks(center: Vector2i) -> void:
	# Unload far-behind chunks
	var to_remove: Array[Vector2i] = []
	for key in _chunks.keys():
		var cc: Vector2i = key
		if maxi(absi(cc.x - center.x), absi(cc.y - center.y)) > FAR_RADIUS + 1:
			to_remove.append(cc)
	for cc in to_remove:
		var rec: Dictionary = _chunks[cc]
		(rec["node"] as Node3D).queue_free()
		_chunks.erase(cc)
	chunks_loaded_count = _chunks.size()

	# Queue missing or LOD-upgradable chunks (closest first!)
	_build_queue.clear()
	for ring in range(0, FAR_RADIUS + 1):
		for dz in range(-ring, ring + 1):
			for dx in range(-ring, ring + 1):
				if maxi(absi(dx), absi(dz)) != ring:
					continue
				var cc := Vector2i(center.x + dx, center.y + dz)
				var want_lod := 0 if ring <= NEAR_RADIUS else 1
				var want_col := ring <= COLLISION_RADIUS
				if not _chunks.has(cc):
					_build_queue.append({"coord": cc, "lod": want_lod, "col": want_col})
				else:
					var rec: Dictionary = _chunks[cc]
					if int(rec["lod"]) > want_lod or (want_col and not bool(rec["has_col"])):
						_build_queue.append({"coord": cc, "lod": want_lod, "col": want_col})

func _setup_lighting_and_sky() -> void:
	var sun := DirectionalLight3D.new()
	sun.name = "SunLight"
	sun.light_color = Color(1.0, 0.96, 0.88)
	sun.light_energy = 1.05
	sun.shadow_enabled = true
	sun.shadow_bias = 0.06
	sun.shadow_normal_bias = 1.6
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 190.0
	sun.rotation_degrees = Vector3(-38.0, -34.0, 0.0)
	add_child(sun)

	var fill := DirectionalLight3D.new()
	fill.name = "SkyFill"
	fill.light_color = Color(0.60, 0.80, 1.0)
	fill.light_energy = 0.16
	fill.shadow_enabled = false
	fill.rotation_degrees = Vector3(-22.0, 145.0, 0.0)
	add_child(fill)

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = load("res://shaders/stylized_sky.gdshader")
	sky.sky_material = sky_mat
	env.sky = sky

	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.50, 0.70, 0.88)
	env.ambient_light_energy = 0.34

	# Sweeping luminous blue aerial perspective fog (Prints 1, 2, 3, 5 open-world depth!)
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = Color(0.58, 0.81, 0.97)
	env.fog_light_energy = 0.95
	env.fog_density = 0.72
	env.fog_depth_begin = 110.0
	env.fog_depth_end = 460.0
	env.fog_sky_affect = 0.12

	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.94

	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = env
	add_child(we)

func _setup_shared_materials() -> void:
	_terrain_mat = ShaderMaterial.new()
	_terrain_mat.shader = load("res://shaders/stylized_terrain.gdshader")

	_water_mat = ShaderMaterial.new()
	_water_mat.shader = load("res://shaders/stylized_water.gdshader")

	_rock_mat = ShaderMaterial.new()
	_rock_mat.shader = load("res://shaders/stylized_rock.gdshader")

	_tree_mat = ShaderMaterial.new()
	_tree_mat.shader = load("res://shaders/stylized_foliage.gdshader")

	_trunk_mat = StandardMaterial3D.new()
	_trunk_mat.albedo_color = Color(0.27, 0.17, 0.12)
	_trunk_mat.roughness = 0.95

	_grass_mat = ShaderMaterial.new()
	_grass_mat.shader = load("res://shaders/stylized_grass.gdshader")

	_flower_mat = ShaderMaterial.new()
	_flower_mat.shader = load("res://shaders/stylized_foliage.gdshader")
	_flower_mat.set_shader_parameter("wind_strength", 0.09)
	_flower_mat.set_shader_parameter("darken_bottom", 0.05)

	# Pure chroma-key magenta occluder (fog_disabled!) ONLY on Layer 3 for EnemyPixelViewport depth testing!
	var occ_sh := ShaderMaterial.new()
	occ_sh.shader = load("res://shaders/depth_occluder.gdshader")
	_occluder_mat = occ_sh

func _build_chunk_now(cc: Vector2i, lod: int, need_col: bool) -> void:
	if _chunks.has(cc):
		var old: Dictionary = _chunks[cc]
		(old["node"] as Node3D).queue_free()
		_chunks.erase(cc)

	var chunk_root := Node3D.new()
	chunk_root.name = "Chunk_%d_%d" % [cc.x, cc.y]
	add_child(chunk_root)

	var ox := float(cc.x) * WorldMath.CHUNK_SIZE
	var oz := float(cc.y) * WorldMath.CHUNK_SIZE
	var res := 24 if lod == 0 else 8
	var step := WorldMath.CHUNK_SIZE / float(res)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var vcount := (res + 1) * (res + 1)
	verts.resize(vcount)
	norms.resize(vcount)
	cols.resize(vcount)

	var min_h := 9999.0
	var max_h := -9999.0

	for iz in range(res + 1):
		var z := oz + float(iz) * step
		for ix in range(res + 1):
			var x := ox + float(ix) * step
			var idx := iz * (res + 1) + ix
			var y := WorldMath.get_height(x, z)
			min_h = minf(min_h, y)
			max_h = maxf(max_h, y)
			verts[idx] = Vector3(x, y, z)
			norms[idx] = WorldMath.get_normal(x, z, 1.2)

			var sand := 0.0
			var wet := 0.0
			var rock_b := 0.0
			if y < WorldMath.WATER_Y + 2.2:
				sand = clampf(1.0 - (y - 0.25) / 1.95, 0.0, 1.0)
				wet = clampf(1.0 - (y + 0.45) / 0.95, 0.0, 1.0)
			if y > 48.0:
				rock_b = clampf((y - 48.0) / 26.0, 0.0, 1.0)
			var wf_d := (Vector2(x, z) - WorldMath.WATERFALL_POS).length()
			if wf_d < 34.0 and y > 0.5 and y < 22.0:
				rock_b = maxf(rock_b, clampf(1.0 - wf_d / 34.0, 0.0, 0.85))

			cols[idx] = Color(sand, rock_b, wet, 1.0)

	var col_faces := PackedVector3Array()
	if need_col:
		col_faces.resize(res * res * 6)
	var fi := 0

	for iz in range(res):
		for ix in range(res):
			var i00 := iz * (res + 1) + ix
			var i10 := i00 + 1
			var i01 := i00 + (res + 1)
			var i11 := i01 + 1
			for vi in [i00, i10, i11, i00, i11, i01]:
				st.set_normal(norms[vi])
				st.set_color(cols[vi])
				st.add_vertex(verts[vi])
			if need_col:
				col_faces[fi] = verts[i00]
				col_faces[fi + 1] = verts[i10]
				col_faces[fi + 2] = verts[i11]
				col_faces[fi + 3] = verts[i00]
				col_faces[fi + 4] = verts[i11]
				col_faces[fi + 5] = verts[i01]
				fi += 6

	var t_mesh := st.commit()
	var t_mi := MeshInstance3D.new()
	t_mi.mesh = t_mesh
	t_mi.material_override = _terrain_mat
	t_mi.layers = 1
	t_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if lod == 0 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	chunk_root.add_child(t_mi)

	# Lightweight Layer-3 chroma occluder for near chunks so 3D pixel-art enemies hide behind hills!
	if lod == 0:
		var occ := MeshInstance3D.new()
		occ.mesh = t_mesh
		occ.material_override = _occluder_mat
		occ.layers = 4 # Visual Layer 3 (bit 2 = 4)
		occ.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		chunk_root.add_child(occ)

	if need_col:
		var body := StaticBody3D.new()
		var shape := ConcavePolygonShape3D.new()
		shape.set_faces(col_faces)
		var cs := CollisionShape3D.new()
		cs.shape = shape
		body.add_child(cs)
		chunk_root.add_child(body)

	# Procedural Water plane whenever this chunk dips below WATER_Y (infinite lakes everywhere!)
	if min_h < WorldMath.WATER_Y + 0.2:
		_add_chunk_water(chunk_root, ox, oz, lod)

	# Populate lush trees, grass, wildflowers, reeds & boulders on detailed chunks
	if lod == 0:
		_populate_chunk_nature(chunk_root, cc, ox, oz)
	elif max_h > 1.5 and min_h < 42.0:
		_populate_far_horizon_trees(chunk_root, cc, ox, oz)

	_chunks[cc] = {"node": chunk_root, "lod": lod, "has_col": need_col}
	chunks_loaded_count = _chunks.size()

func _add_chunk_water(parent: Node3D, ox: float, oz: float, lod: int) -> void:
	var wres := 16 if lod == 0 else 4
	var step := WorldMath.CHUNK_SIZE / float(wres)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var pts := PackedVector3Array()
	var wcols := PackedColorArray()
	var active := PackedByteArray()
	pts.resize((wres + 1) * (wres + 1))
	wcols.resize((wres + 1) * (wres + 1))
	active.resize((wres + 1) * (wres + 1))

	for iz in range(wres + 1):
		var z := oz + float(iz) * step
		for ix in range(wres + 1):
			var x := ox + float(ix) * step
			var idx := iz * (wres + 1) + ix
			var th := WorldMath.get_height(x, z)
			var depth := WorldMath.WATER_Y - th
			pts[idx] = Vector3(x, WorldMath.WATER_Y, z)
			active[idx] = 1 if depth > -1.4 else 0
			var depth_n := clampf(depth / 7.0, 0.0, 1.0)
			# Waterfall plunge pool frothy splash ring!
			var plunge_d := (Vector2(x, z) - Vector2(-6.0, -87.0)).length()
			var splash := clampf(1.0 - plunge_d / 18.0, 0.0, 1.0)
			wcols[idx] = Color(depth_n, splash, 0.0, 1.0)

	var has_tris := false
	for iz in range(wres):
		for ix in range(wres):
			var i00 := iz * (wres + 1) + ix
			var i10 := i00 + 1
			var i01 := i00 + (wres + 1)
			var i11 := i01 + 1
			if active[i00] == 0 and active[i10] == 0 and active[i01] == 0 and active[i11] == 0:
				continue
			has_tris = true
			for vi in [i00, i10, i11, i00, i11, i01]:
				st.set_normal(Vector3.UP)
				st.set_color(wcols[vi])
				st.add_vertex(pts[vi])

	if not has_tris:
		return
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = _water_mat
	mi.layers = 1
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)

func _populate_chunk_nature(parent: Node3D, cc: Vector2i, ox: float, oz: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(cc) ^ 0x51A7F3

	var pine_xforms: Array[Transform3D] = []
	var broad_xforms: Array[Transform3D] = []
	var grass_xforms: Array[Transform3D] = []
	var flower_xforms: Array[Transform3D] = []
	var flower_cols: Array[Color] = []
	var reed_xforms: Array[Transform3D] = []
	var reed_cols: Array[Color] = []
	var rock_xforms: Array[Transform3D] = []

	var bv := WorldMath.get_biome_value(ox + 32.0, oz + 32.0)
	var tree_target := 18 if bv > 0.1 else 12

	# 1. Tall Stylized Pines & Broadleaf Trees (16m - 26m tall! Real scale!)
	for _i in range(tree_target * 2):
		if pine_xforms.size() + broad_xforms.size() >= tree_target:
			break
		var x := ox + rng.randf() * WorldMath.CHUNK_SIZE
		var z := oz + rng.randf() * WorldMath.CHUNK_SIZE
		if not _can_place_tree(x, z):
			continue
		var h := WorldMath.get_height(x, z)
		var n := WorldMath.get_normal(x, z)
		if n.y < 0.80:
			continue
		var yaw := rng.randf() * TAU
		if rng.randf() < 0.72:
			var sc := rng.randf_range(0.85, 1.32) # 16m - 26m tall!
			var b := Basis(Vector3.UP, yaw).scaled(Vector3(sc, sc * rng.randf_range(0.92, 1.18), sc))
			pine_xforms.append(Transform3D(b, Vector3(x, h - 0.35, z)))
		else:
			var sc := rng.randf_range(0.85, 1.28) # 11m - 17m tall!
			var b := Basis(Vector3.UP, yaw).scaled(Vector3(sc, sc * rng.randf_range(0.92, 1.12), sc))
			broad_xforms.append(Transform3D(b, Vector3(x, h - 0.30, z)))

	# 2. Dense Seamless Meadow Grass Blades (4x lush carpet on starting hills - Prints 3 & 4!)
	var dist_origin_chunk := Vector2(ox + 32.0, oz + 32.0).distance_to(WorldMath.PLAYER_SPAWN_XZ)
	var grass_attempts := 950 if dist_origin_chunk < 95.0 else (380 if dist_origin_chunk < 160.0 else 140)
	for _i in range(grass_attempts):
		var x := ox + rng.randf() * WorldMath.CHUNK_SIZE
		var z := oz + rng.randf() * WorldMath.CHUNK_SIZE
		var h := WorldMath.get_height(x, z)
		if h < 1.8 or h > 36.0 or WorldMath.is_in_water(x, z):
			continue
		if WorldMath.get_normal(x, z).y < 0.85:
			continue
		var sc := rng.randf_range(0.75, 1.35)
		var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(sc, sc, sc))
		grass_xforms.append(Transform3D(b, Vector3(x, h - 0.02, z)))

	# 3. Rich Clustered Wildflowers (Prints 1, 3, 4: dense poppies, buttercups, daisies, blue blooms!)
	var f_palette := [
		Color(0.92, 0.20, 0.14), # Red poppy (Print 4!)
		Color(0.97, 0.82, 0.16), # Yellow buttercup (Print 3!)
		Color(0.97, 0.98, 0.95), # White daisy (Print 1 & 3!)
		Color(0.24, 0.50, 0.96), # Blue forget-me-not (Print 1 & 3!)
	]
	var cluster_count := 34 if dist_origin_chunk < 95.0 else (14 if dist_origin_chunk < 160.0 else 6)
	for c_idx in range(cluster_count):
		var cx := ox + rng.randf() * WorldMath.CHUNK_SIZE
		var cz := oz + rng.randf() * WorldMath.CHUNK_SIZE
		var fcol: Color = f_palette[(c_idx + absi(cc.x * 3 + cc.y * 5)) % f_palette.size()]
		var fcount := 22 if dist_origin_chunk < 95.0 else 14
		for _j in range(fcount):
			var fx := cx + rng.randf_range(-5.8, 5.8)
			var fz := cz + rng.randf_range(-5.8, 5.8)
			var fh := WorldMath.get_height(fx, fz)
			if fh < 2.0 or fh > 32.0 or WorldMath.is_in_water(fx, fz):
				continue
			if WorldMath.get_normal(fx, fz).y < 0.86:
				continue
			var sc := rng.randf_range(0.85, 1.35)
			var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(sc, sc, sc))
			flower_xforms.append(Transform3D(b, Vector3(fx, fh + 0.01, fz)))
			flower_cols.append(fcol)

	# 4. Shoreline Water Reeds (Prints 21-23!)
	for _i in range(95):
		var x := ox + rng.randf() * WorldMath.CHUNK_SIZE
		var z := oz + rng.randf() * WorldMath.CHUNK_SIZE
		var h := WorldMath.get_height(x, z)
		if h < -0.55 or h > 0.75:
			continue
		var sc := rng.randf_range(0.85, 1.45)
		var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(sc, sc, sc))
		reed_xforms.append(Transform3D(b, Vector3(x, h - 0.06, z)))
		reed_cols.append(Color(0.48, 0.45, 0.19) if rng.randf() < 0.45 else Color(0.22, 0.45, 0.18))

	# 5. Scattered Mossy Field & Shoreline Boulders (Print 3!)
	for _i in range(5):
		var x := ox + rng.randf() * WorldMath.CHUNK_SIZE
		var z := oz + rng.randf() * WorldMath.CHUNK_SIZE
		var h := WorldMath.get_height(x, z)
		if h < -0.2 or h > 36.0:
			continue
		if (Vector2(x, z) - WorldMath.PLAYER_SPAWN_XZ).length() < 12.0:
			continue
		var sc := rng.randf_range(1.2, 3.2)
		var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(sc, sc * rng.randf_range(0.6, 0.95), sc * rng.randf_range(0.85, 1.25)))
		rock_xforms.append(Transform3D(b, Vector3(x, h + sc * 0.25, z)))

	_spawn_mm(parent, TreeMeshes.get_pine_trunk(), _trunk_mat, pine_xforms, [], true)
	_spawn_mm(parent, TreeMeshes.get_pine_canopy(), _tree_mat, pine_xforms, [], true)
	_spawn_mm(parent, TreeMeshes.get_broadleaf_trunk(), _trunk_mat, broad_xforms, [], true)
	_spawn_mm(parent, TreeMeshes.get_broadleaf_canopy(), _tree_mat, broad_xforms, [], true)
	_spawn_mm(parent, TreeMeshes.get_grass_tuft(), _grass_mat, grass_xforms, [], false)
	_spawn_mm(parent, TreeMeshes.get_wildflower_cluster(), _flower_mat, flower_xforms, flower_cols, false)
	_spawn_mm(parent, TreeMeshes.get_reed_cluster(), _flower_mat, reed_xforms, reed_cols, false)
	_spawn_mm(parent, TreeMeshes.get_faceted_boulder(101), _rock_mat, rock_xforms, [], true)

func _populate_far_horizon_trees(parent: Node3D, cc: Vector2i, ox: float, oz: float) -> void:
	# Distant forested treeline silhouette across the horizon (exact Print 3 & Print 5 background forest!)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(cc) ^ 0x123456
	var xforms: Array[Transform3D] = []
	for _i in range(14):
		var x := ox + rng.randf() * WorldMath.CHUNK_SIZE
		var z := oz + rng.randf() * WorldMath.CHUNK_SIZE
		var h := WorldMath.get_height(x, z)
		if h < 2.2 or h > 34.0 or WorldMath.get_normal(x, z).y < 0.80:
			continue
		var sc := rng.randf_range(0.95, 1.40)
		var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(sc, sc, sc))
		xforms.append(Transform3D(b, Vector3(x, h - 0.3, z)))
	_spawn_mm(parent, TreeMeshes.get_pine_canopy(), _tree_mat, xforms, [], false)

func _can_place_tree(x: float, z: float) -> bool:
	var h := WorldMath.get_height(x, z)
	if h < 2.4 or h > 38.0 or WorldMath.is_in_water(x, z):
		return false
	# Keep starting spawn meadow & sightline to lake/waterfall/mountains wide open! (Prints 1 & 3!)
	if (Vector2(x, z) - WorldMath.PLAYER_SPAWN_XZ).length() < 26.0:
		return false
	if x > -40.0 and x < 34.0 and z > -98.0 and z < 72.0:
		return false
	# Keep Ancient Ruins plaza clear
	if (Vector2(x, z) - WorldMath.RUINS_CENTER).length() < 22.0:
		return false
	# Keep Upper River channel clear
	if z < -90.0 and z > -280.0 and absf(x - WorldMath.upper_river_center_x(z)) < 16.0:
		return false
	return true

func _spawn_mm(parent: Node3D, mesh: Mesh, mat: Material, xforms: Array[Transform3D], cols: Array[Color], cast_shadow: bool) -> void:
	if xforms.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = not cols.is_empty()
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in range(xforms.size()):
		mm.set_instance_transform(i, xforms[i])
		if not cols.is_empty():
			mm.set_instance_color(i, cols[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.layers = 1
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mmi)

func _build_starting_sanctuary_landmarks() -> void:
	# 1. Upper Highland River ribbon flowing down into the iconic 18m Waterfall!
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps_z := 60
	var steps_x := 10
	var z0 := -275.0
	var z1 := -96.5
	var hw := 12.5
	var pts := PackedVector3Array()
	var cols := PackedColorArray()
	pts.resize((steps_z + 1) * (steps_x + 1))
	cols.resize((steps_z + 1) * (steps_x + 1))
	for iz in range(steps_z + 1):
		var tz := float(iz) / float(steps_z)
		var z := lerpf(z0, z1, tz)
		var cx := WorldMath.upper_river_center_x(z)
		for ix in range(steps_x + 1):
			var tx := float(ix) / float(steps_x)
			var x := cx + lerpf(-hw, hw, tx)
			var idx := iz * (steps_x + 1) + ix
			var depth := WorldMath.UPPER_WATER_Y - WorldMath.get_height(x, z)
			var lip := clampf((z - (-110.0)) / 13.5, 0.0, 0.85)
			pts[idx] = Vector3(x, WorldMath.UPPER_WATER_Y, z)
			cols[idx] = Color(clampf(depth / 3.0, 0.0, 1.0), lip, 0.0, 1.0)
	for iz in range(steps_z):
		for ix in range(steps_x):
			var i00 := iz * (steps_x + 1) + ix
			var i10 := i00 + 1
			var i01 := i00 + (steps_x + 1)
			var i11 := i01 + 1
			for vi in [i00, i10, i11, i00, i11, i01]:
				st.set_normal(Vector3.UP); st.set_color(cols[vi]); st.add_vertex(pts[vi])
	var r_mat := _water_mat.duplicate() as ShaderMaterial
	r_mat.set_shader_parameter("flow_speed", 0.95)
	r_mat.set_shader_parameter("flow_dir", Vector2(0.0, -1.0))
	var r_mi := MeshInstance3D.new()
	r_mi.name = "UpperRiverWater"
	r_mi.mesh = st.commit()
	r_mi.material_override = r_mat
	r_mi.layers = 1
	r_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(r_mi)

	# 2. Monumental 18m Waterfall Cascade (Print 1!)
	var wst := SurfaceTool.new()
	wst.begin(Mesh.PRIMITIVE_TRIANGLES)
	var su := 16
	var sv := 20
	var w_width := 16.5
	var wcx := -6.0
	var wpts := PackedVector3Array()
	var wuvs := PackedVector2Array()
	wpts.resize((sv + 1) * (su + 1))
	wuvs.resize((sv + 1) * (su + 1))
	for iv in range(sv + 1):
		var v := float(iv) / float(sv)
		var y := lerpf(WorldMath.UPPER_WATER_Y, -0.6, pow(v, 1.55))
		var z := lerpf(-97.5, -87.0, pow(v, 0.65))
		for iu in range(su + 1):
			var u := float(iu) / float(su)
			var x_off := lerpf(-w_width * 0.5, w_width * 0.5, u)
			var bow := sin(u * PI) * 1.4 * sin(v * PI)
			var idx := iv * (su + 1) + iu
			wpts[idx] = Vector3(wcx + x_off, y, z + bow)
			wuvs[idx] = Vector2(u, v)
	for iv in range(sv):
		for iu in range(su):
			var i00 := iv * (su + 1) + iu
			var i10 := i00 + 1
			var i01 := i00 + (su + 1)
			var i11 := i01 + 1
			for vi in [i00, i10, i11, i00, i11, i01]:
				wst.set_uv(wuvs[vi]); wst.add_vertex(wpts[vi])
	wst.generate_normals()
	var wf_mat := ShaderMaterial.new()
	wf_mat.shader = load("res://shaders/waterfall.gdshader")
	var wf_mi := MeshInstance3D.new()
	wf_mi.name = "WaterfallCascade"
	wf_mi.mesh = wst.commit()
	wf_mi.material_override = wf_mat
	wf_mi.layers = 1
	add_child(wf_mi)

	# 3. Massive Moss-Capped Waterfall Cliff Boulders (Print 1 iconic framing!)
	var b_specs := [
		[Vector3(-19.0, 9.0, -93.0), Vector3(11.5, 9.5, 9.5), 11],
		[Vector3(-28.0, 7.5, -90.0), Vector3(10.0, 8.2, 8.5), 22],
		[Vector3(-15.5, 3.0, -86.5), Vector3(5.8, 4.6, 5.4), 33],
		[Vector3(7.5, 9.2, -93.0), Vector3(11.8, 9.6, 9.6), 44],
		[Vector3(17.5, 7.2, -89.5), Vector3(10.2, 8.0, 8.4), 55],
		[Vector3(3.8, 2.8, -86.2), Vector3(5.4, 4.4, 5.2), 66],
		[Vector3(-23.0, 1.0, -78.0), Vector3(4.2, 2.4, 3.8), 77],
		[Vector3(12.5, 0.9, -79.0), Vector3(3.8, 2.2, 3.5), 88],
	]
	for bs in b_specs:
		var mi := MeshInstance3D.new()
		mi.mesh = TreeMeshes.get_faceted_boulder(bs[2])
		mi.material_override = _rock_mat
		mi.position = bs[0]
		mi.scale = bs[1]
		mi.layers = 1
		add_child(mi)

	# 4. Ancient Stone Ruins & Red Torii Gate on Western Plateau
	_build_ancient_ruins()

func _build_ancient_ruins() -> void:
	var ruins := Node3D.new()
	ruins.name = "AncientRuins"
	var rc := WorldMath.RUINS_CENTER
	var ry := WorldMath.get_height(rc.x, rc.y)
	ruins.position = Vector3(rc.x, ry, rc.y)
	add_child(ruins)

	var red_mat := StandardMaterial3D.new()
	red_mat.albedo_color = Color(0.74, 0.17, 0.12)
	red_mat.roughness = 0.88
	var dark_mat := StandardMaterial3D.new()
	dark_mat.albedo_color = Color(0.14, 0.14, 0.18)
	dark_mat.roughness = 0.90

	# Circular mossy altar platform (18m diameter!)
	var altar := StaticBody3D.new()
	var ami := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 10.5
	cyl.bottom_radius = 11.8
	cyl.height = 1.2
	cyl.radial_segments = 16
	ami.mesh = cyl
	ami.material_override = _rock_mat
	ami.layers = 1
	altar.add_child(ami)
	var acol := CollisionShape3D.new()
	var csh := CylinderShape3D.new()
	csh.radius = 11.2
	csh.height = 1.2
	acol.shape = csh
	altar.add_child(acol)
	altar.position = Vector3(0.0, 0.3, 0.0)
	ruins.add_child(altar)

	# Grand Red Torii Gate
	var torii := Node3D.new()
	torii.position = Vector3(13.0, 0.0, 1.5)
	torii.rotation_degrees = Vector3(0.0, 84.0, 0.0)
	ruins.add_child(torii)

	for sx in [-3.4, 3.4]:
		var p := MeshInstance3D.new()
		var pm := CylinderMesh.new()
		pm.top_radius = 0.36; pm.bottom_radius = 0.44; pm.height = 9.0; pm.radial_segments = 10
		p.mesh = pm; p.material_override = red_mat; p.position = Vector3(sx, 4.5, 0.0); p.layers = 1
		torii.add_child(p)
		var b := MeshInstance3D.new()
		var bm := CylinderMesh.new()
		bm.top_radius = 0.56; bm.bottom_radius = 0.66; bm.height = 1.1; bm.radial_segments = 10
		b.mesh = bm; b.material_override = dark_mat; b.position = Vector3(sx, 0.55, 0.0); b.layers = 1
		torii.add_child(b)

	var nuki := MeshInstance3D.new()
	var nm := BoxMesh.new(); nm.size = Vector3(9.0, 0.55, 0.45)
	nuki.mesh = nm; nuki.material_override = red_mat; nuki.position = Vector3(0.0, 7.2, 0.0); nuki.layers = 1
	torii.add_child(nuki)

	var kasagi := MeshInstance3D.new()
	var km := BoxMesh.new(); km.size = Vector3(10.6, 0.72, 0.85)
	kasagi.mesh = km; kasagi.material_override = dark_mat; kasagi.position = Vector3(0.0, 9.0, 0.0); kasagi.layers = 1
	torii.add_child(kasagi)

	# Weathered mossy stone columns ringing the altar
	for idx in range(7):
		var ang := float(idx) / 7.0 * TAU + 0.45
		var ph := 3.2 + float((idx * 3) % 5) * 1.1
		var p := MeshInstance3D.new()
		var pm := CylinderMesh.new()
		pm.top_radius = 0.62; pm.bottom_radius = 0.74; pm.height = ph; pm.radial_segments = 9
		p.mesh = pm; p.material_override = _rock_mat; p.layers = 1
		p.position = Vector3(cos(ang) * 10.6, ph * 0.5 + 0.3, sin(ang) * 10.6)
		p.rotation_degrees = Vector3(sin(ang) * 4.0, ang * 40.0, cos(ang) * 4.0)
		ruins.add_child(p)
