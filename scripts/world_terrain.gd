class_name WorldTerrain
extends Node3D

const GRID_RES := 176

var terrain_mesh_instance: MeshInstance3D
var sky_material: ShaderMaterial
var terrain_material: ShaderMaterial
var water_material: ShaderMaterial

func build_world() -> void:
	WorldMath.ensure_init()
	_setup_lighting_and_sky()
	_build_terrain_mesh()
	_build_lake_and_stream_water()
	_build_upper_river_water()
	_build_waterfall_cascade()
	_build_waterfall_cliff_boulders()

func _setup_lighting_and_sky() -> void:
	# Balanced warm afternoon sun (Ghibli/BotW key light without blowing out whites!)
	var sun := DirectionalLight3D.new()
	sun.name = "SunLight"
	sun.light_color = Color(1.0, 0.96, 0.88)
	sun.light_energy = 1.05
	sun.shadow_enabled = true
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.2
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 135.0
	sun.rotation_degrees = Vector3(-40.0, -32.0, 0.0)
	add_child(sun)

	# Soft sky-blue fill bounce from opposite side
	var fill := DirectionalLight3D.new()
	fill.name = "SkyFillLight"
	fill.light_color = Color(0.58, 0.78, 1.0)
	fill.light_energy = 0.16
	fill.shadow_enabled = false
	fill.rotation_degrees = Vector3(-25.0, 145.0, 0.0)
	add_child(fill)

	# Stylized Sky + Horizon Fog
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	sky_material = ShaderMaterial.new()
	sky_material.shader = load("res://shaders/stylized_sky.gdshader")
	sky.sky_material = sky_material
	env.sky = sky

	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.46, 0.66, 0.86)
	env.ambient_light_energy = 0.34

	# Atmospheric depth haze (prints 1-5 distance blue tint!)
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = Color(0.55, 0.78, 0.96)
	env.fog_light_energy = 0.95
	env.fog_density = 0.52
	env.fog_depth_begin = 68.0
	env.fog_depth_end = 225.0
	env.fog_sky_affect = 0.15

	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.92

	var world_env := WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = env
	add_child(world_env)

func _build_terrain_mesh() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var step := WorldMath.WORLD_SIZE / float(GRID_RES)
	var half := WorldMath.HALF_WORLD

	var heights := PackedFloat32Array()
	heights.resize((GRID_RES + 1) * (GRID_RES + 1))

	for iz in range(GRID_RES + 1):
		var z := -half + float(iz) * step
		for ix in range(GRID_RES + 1):
			var x := -half + float(ix) * step
			heights[iz * (GRID_RES + 1) + ix] = WorldMath.get_height(x, z)

	var v_positions := PackedVector3Array()
	var v_normals := PackedVector3Array()
	var v_colors := PackedColorArray()
	var total := (GRID_RES + 1) * (GRID_RES + 1)
	v_positions.resize(total)
	v_normals.resize(total)
	v_colors.resize(total)

	for iz in range(GRID_RES + 1):
		var z := -half + float(iz) * step
		for ix in range(GRID_RES + 1):
			var x := -half + float(ix) * step
			var idx := iz * (GRID_RES + 1) + ix
			var y := heights[idx]
			var n := WorldMath.get_normal(x, z, step * 0.6)
			v_positions[idx] = Vector3(x, y, z)
			v_normals[idx] = n

			# Compute terrain blend weights:
			# R = sand mask, G = cliff rock boost, B = wet shore, A = lush grass variation
			var sand := 0.0
			var wet := 0.0
			var rock_boost := 0.0

			# Lower water level sand banks (Lake + lower stream)
			if y < WorldMath.WATER_Y + 1.05:
				sand = clampf(1.0 - (y - (WorldMath.WATER_Y + 0.15)) / 0.90, 0.0, 1.0)
				wet = clampf(1.0 - (y - (WorldMath.WATER_Y - 0.35)) / 0.55, 0.0, 1.0)

			# Upper river sandy/pebble edge
			if z < -15.5:
				var rdist := absf(x - WorldMath.upper_river_center_x(z))
				if rdist < 6.0 and y < WorldMath.UPPER_WATER_Y + 0.85:
					sand = maxf(sand, clampf(1.0 - (rdist - 3.0) / 3.0, 0.0, 0.85))
					wet = maxf(wet, clampf(1.0 - (y - (WorldMath.UPPER_WATER_Y - 0.3)) / 0.5, 0.0, 1.0))

			# Waterfall cliff face rock boost
			var wf_d := (Vector2(x, z) - WorldMath.WATERFALL_POS).length()
			if wf_d < 13.0 and y > 0.2 and y < 7.2:
				rock_boost = clampf(1.0 - wf_d / 13.0, 0.0, 0.8)

			# Outer mountain rim rocky peaks
			if y > 13.5:
				rock_boost = maxf(rock_boost, clampf((y - 13.5) / 8.0, 0.0, 1.0))

			# Ruins plaza subtle stony floor
			var ru_d := (Vector2(x, z) - WorldMath.RUINS_CENTER).length()
			if ru_d < 9.5:
				rock_boost = maxf(rock_boost, clampf(1.0 - ru_d / 9.5, 0.0, 0.65))

			var grass_var := 0.5 + 0.5 * sin(x * 0.09 + z * 0.07)
			v_colors[idx] = Color(sand, rock_boost, wet, grass_var)

	# Build triangles
	var collision_faces := PackedVector3Array()
	collision_faces.resize(GRID_RES * GRID_RES * 6)
	var fi := 0

	for iz in range(GRID_RES):
		for ix in range(GRID_RES):
			var i00 := iz * (GRID_RES + 1) + ix
			var i10 := i00 + 1
			var i01 := i00 + (GRID_RES + 1)
			var i11 := i01 + 1

			# Tri 1: i00, i10, i11
			for vi in [i00, i10, i11]:
				st.set_normal(v_normals[vi])
				st.set_color(v_colors[vi])
				st.add_vertex(v_positions[vi])
			# Tri 2: i00, i11, i01
			for vi in [i00, i11, i01]:
				st.set_normal(v_normals[vi])
				st.set_color(v_colors[vi])
				st.add_vertex(v_positions[vi])

			collision_faces[fi] = v_positions[i00]
			collision_faces[fi + 1] = v_positions[i10]
			collision_faces[fi + 2] = v_positions[i11]
			collision_faces[fi + 3] = v_positions[i00]
			collision_faces[fi + 4] = v_positions[i11]
			collision_faces[fi + 5] = v_positions[i01]
			fi += 6

	var mesh := st.commit()
	terrain_material = ShaderMaterial.new()
	terrain_material.shader = load("res://shaders/stylized_terrain.gdshader")

	terrain_mesh_instance = MeshInstance3D.new()
	terrain_mesh_instance.name = "TerrainMesh"
	terrain_mesh_instance.mesh = mesh
	terrain_mesh_instance.material_override = terrain_material
	terrain_mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(terrain_mesh_instance)

	# Physics collider
	var body := StaticBody3D.new()
	body.name = "TerrainCollider"
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(collision_faces)
	var col_shape := CollisionShape3D.new()
	col_shape.shape = shape
	body.add_child(col_shape)
	add_child(body)

func _build_lake_and_stream_water() -> void:
	# High-res water grid covering the lake + lower winding stream with baked depth & foam!
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var min_x := -74.0
	var max_x := 52.0
	var min_z := -24.0
	var max_z := 68.0
	var res_x := 110
	var res_z := 84
	var dx := (max_x - min_x) / float(res_x)
	var dz := (max_z - min_z) / float(res_z)

	var positions := PackedVector3Array()
	var colors := PackedColorArray()
	var underwater := PackedByteArray()
	var count := (res_x + 1) * (res_z + 1)
	positions.resize(count)
	colors.resize(count)
	underwater.resize(count)

	for iz in range(res_z + 1):
		var z := min_z + float(iz) * dz
		for ix in range(res_x + 1):
			var x := min_x + float(ix) * dx
			var idx := iz * (res_x + 1) + ix
			var th := WorldMath.get_height(x, z)
			var depth := WorldMath.WATER_Y - th
			positions[idx] = Vector3(x, WorldMath.WATER_Y, z)
			underwater[idx] = 1 if depth > -0.45 else 0

			var depth_norm := clampf(depth / 3.2, 0.0, 1.0)
			# Heavy waterfall plunge splash foam around (-2, -13.5)
			var plunge_d := (Vector2(x, z) - Vector2(-2.0, -13.2)).length()
			var splash := clampf(1.0 - plunge_d / 6.2, 0.0, 1.0)
			colors[idx] = Color(depth_norm, splash, 0.0, 1.0)

	for iz in range(res_z):
		for ix in range(res_x):
			var i00 := iz * (res_x + 1) + ix
			var i10 := i00 + 1
			var i01 := i00 + (res_x + 1)
			var i11 := i01 + 1
			if underwater[i00] == 0 and underwater[i10] == 0 and underwater[i01] == 0 and underwater[i11] == 0:
				continue
			for vi in [i00, i10, i11, i00, i11, i01]:
				st.set_normal(Vector3.UP)
				st.set_color(colors[vi])
				st.add_vertex(positions[vi])

	var mesh := st.commit()
	water_material = ShaderMaterial.new()
	water_material.shader = load("res://shaders/stylized_water.gdshader")

	var water_mi := MeshInstance3D.new()
	water_mi.name = "LakeWater"
	water_mi.mesh = mesh
	water_mi.material_override = water_material
	water_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(water_mi)

func _build_upper_river_water() -> void:
	# Winding highland river ribbon flowing south into the waterfall lip!
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var steps_z := 56
	var steps_x := 10
	var z_start := -95.0
	var z_end := -16.8
	var half_w := 5.6

	var positions := PackedVector3Array()
	var colors := PackedColorArray()
	positions.resize((steps_z + 1) * (steps_x + 1))
	colors.resize((steps_z + 1) * (steps_x + 1))

	for iz in range(steps_z + 1):
		var tz := float(iz) / float(steps_z)
		var z := lerpf(z_start, z_end, tz)
		var cx := WorldMath.upper_river_center_x(z)
		for ix in range(steps_x + 1):
			var tx := float(ix) / float(steps_x)
			var x := cx + lerpf(-half_w, half_w, tx)
			var idx := iz * (steps_x + 1) + ix
			var th := WorldMath.get_height(x, z)
			var depth := WorldMath.UPPER_WATER_Y - th
			var depth_norm := clampf(depth / 1.8, 0.0, 1.0)
			# Extra rapids foam right before waterfall lip
			var lip_foam := clampf((z - (-22.0)) / 5.2, 0.0, 0.8)
			positions[idx] = Vector3(x, WorldMath.UPPER_WATER_Y, z)
			colors[idx] = Color(depth_norm, lip_foam, 0.0, 1.0)

	for iz in range(steps_z):
		for ix in range(steps_x):
			var i00 := iz * (steps_x + 1) + ix
			var i10 := i00 + 1
			var i01 := i00 + (steps_x + 1)
			var i11 := i01 + 1
			for vi in [i00, i10, i11, i00, i11, i01]:
				st.set_normal(Vector3.UP)
				st.set_color(colors[vi])
				st.add_vertex(positions[vi])

	var mesh := st.commit()
	var mat := water_material.duplicate() as ShaderMaterial
	mat.set_shader_parameter("flow_speed", 0.95)
	mat.set_shader_parameter("flow_dir", Vector2(0.0, -1.0))
	mat.set_shader_parameter("shallow_color", Color(0.32, 0.78, 0.98))

	var river_mi := MeshInstance3D.new()
	river_mi.name = "UpperRiverWater"
	river_mi.mesh = mesh
	river_mi.material_override = mat
	river_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(river_mi)

func _build_waterfall_cascade() -> void:
	# Curved vertical waterfall plunging from (x=-2, z=-16.8, y=5.8) down to (z=-13.2, y=-0.2)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var seg_u := 14
	var seg_v := 18
	var width := 7.6
	var cx := -2.0

	var pts := PackedVector3Array()
	var uvs := PackedVector2Array()
	pts.resize((seg_v + 1) * (seg_u + 1))
	uvs.resize((seg_v + 1) * (seg_u + 1))

	for iv in range(seg_v + 1):
		var v := float(iv) / float(seg_v)
		# Parabolic waterfall arc!
		var y := lerpf(WorldMath.UPPER_WATER_Y, -0.35, pow(v, 1.55))
		var z := lerpf(-17.0, -13.3, pow(v, 0.65))
		for iu in range(seg_u + 1):
			var u := float(iu) / float(seg_u)
			var x_off := lerpf(-width * 0.5, width * 0.5, u)
			# Slight outward curve in center of waterfall
			var bow := sin(u * PI) * 0.45 * sin(v * PI)
			var idx := iv * (seg_u + 1) + iu
			pts[idx] = Vector3(cx + x_off, y, z + bow)
			uvs[idx] = Vector2(u, v)

	for iv in range(seg_v):
		for iu in range(seg_u):
			var i00 := iv * (seg_u + 1) + iu
			var i10 := i00 + 1
			var i01 := i00 + (seg_u + 1)
			var i11 := i01 + 1
			for vi in [i00, i10, i11, i00, i11, i01]:
				st.set_uv(uvs[vi])
				st.add_vertex(pts[vi])

	st.generate_normals()
	var mesh := st.commit()
	var wf_mat := ShaderMaterial.new()
	wf_mat.shader = load("res://shaders/waterfall.gdshader")

	var wf_mi := MeshInstance3D.new()
	wf_mi.name = "WaterfallCascade"
	wf_mi.mesh = mesh
	wf_mi.material_override = wf_mat
	wf_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(wf_mi)

func _build_waterfall_cliff_boulders() -> void:
	# Dramatic mossy craggy cliff boulders flanking the waterfall (Print 1 iconic framing!)
	var rock_mat := _create_stylized_rock_material()
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026

	var boulder_specs := [
		# Left cliff bank of waterfall
		[Vector3(-7.8, 3.0, -15.4), Vector3(4.6, 3.8, 4.0)],
		[Vector3(-11.4, 2.5, -14.2), Vector3(3.9, 3.2, 3.5)],
		[Vector3(-6.2, 1.1, -13.6), Vector3(2.4, 1.9, 2.3)],
		[Vector3(-14.2, 1.8, -12.6), Vector3(3.2, 2.4, 3.0)],
		# Right cliff bank of waterfall
		[Vector3(3.8, 3.1, -15.4), Vector3(4.8, 3.9, 4.1)],
		[Vector3(7.6, 2.4, -14.0), Vector3(3.8, 3.1, 3.4)],
		[Vector3(2.4, 1.0, -13.5), Vector3(2.2, 1.8, 2.2)],
		[Vector3(10.6, 1.7, -12.4), Vector3(3.1, 2.3, 2.8)],
		# Small river rocks at the shoreline
		[Vector3(-8.2, 0.15, -9.8), Vector3(1.5, 0.9, 1.3)],
		[Vector3(5.6, 0.12, -10.2), Vector3(1.4, 0.85, 1.2)],
	]

	var container := Node3D.new()
	container.name = "WaterfallCliffBoulders"
	add_child(container)

	for spec in boulder_specs:
		var pos: Vector3 = spec[0]
		var scl: Vector3 = spec[1]
		var mesh := _create_faceted_boulder_mesh(rng, 1.0)
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = rock_mat
		mi.position = pos
		mi.scale = scl
		mi.rotation_degrees = Vector3(rng.randf_range(-10, 10), rng.randf_range(0, 360), rng.randf_range(-10, 10))
		container.add_child(mi)

func _create_faceted_boulder_mesh(rng: RandomNumberGenerator, radius: float) -> ArrayMesh:
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 1.7
	sphere.radial_segments = 8
	sphere.rings = 5
	var base_arr := ArrayMesh.new()
	base_arr.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, sphere.get_mesh_arrays())
	var mdt := MeshDataTool.new()
	mdt.create_from_surface(base_arr, 0)
	for i in range(mdt.get_vertex_count()):
		var v := mdt.get_vertex(i)
		var n := v.normalized()
		# Deterministic angular craggy facet distortion
		var disp := 0.80 + 0.34 * absf(sin(n.x * 5.2 + rng.randf_range(-0.1, 0.1)) * cos(n.z * 4.7) + sin(n.y * 6.1) * 0.4)
		v *= disp
		if v.y > 0.35 * radius:
			v.y *= 0.82 # Slightly flatter mossy tops
		mdt.set_vertex(i, v)
	var arr_mesh := ArrayMesh.new()
	mdt.commit_to_surface(arr_mesh)

	# Flat-shade triangles so rock facets pop cleanly like Print 1 & 2!
	var st := SurfaceTool.new()
	st.create_from(arr_mesh, 0)
	st.deindex()
	st.generate_normals()
	return st.commit()

func _create_stylized_rock_material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/stylized_rock.gdshader")
	return mat
