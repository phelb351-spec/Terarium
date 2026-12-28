class_name WorldFoliage
extends Node3D

var _rng := RandomNumberGenerator.new()

func build_all() -> void:
	_rng.seed = 77421
	_build_sculpted_mountains()
	_build_pine_trees()
	_build_round_trees()
	_build_grass_tufts()
	_build_wildflowers()
	_build_water_reeds()

func _build_sculpted_mountains() -> void:
	# Iconic sculptural slate-gray rocky peaks (Prints 1, 2, 4, 5 silhouettes!)
	# Placed artfully so wide open cerulean sky + clouds remain visible!
	var mtn_mat := ShaderMaterial.new()
	mtn_mat.shader = load("res://shaders/stylized_rock.gdshader")
	mtn_mat.set_shader_parameter("rock_light", Color(0.56, 0.63, 0.75))
	mtn_mat.set_shader_parameter("rock_mid", Color(0.42, 0.50, 0.64))
	mtn_mat.set_shader_parameter("rock_dark", Color(0.30, 0.38, 0.52))
	mtn_mat.set_shader_parameter("moss_amount", 0.08)
	mtn_mat.set_shader_parameter("strata_strength", 0.0)
	mtn_mat.set_shader_parameter("height_grad_scale", 0.020)

	var mtn_root := Node3D.new()
	mtn_root.name = "SculptedMountains"
	add_child(mtn_root)

	# [position, radius, height, plateau_flatness, seed_offset]
	var peaks := [
		# Iconic sharp central peak right behind the waterfall (Print 1 & 4 hero peak!)
		[Vector3(-4.0, 2.0, -108.0), 26.0, 56.0, 0.0, 11],
		[Vector3(14.0, 2.0, -112.0), 22.0, 42.0, 0.15, 22],
		[Vector3(-26.0, 2.0, -106.0), 24.0, 34.0, 0.45, 33], # Flat-top crag shoulder (Print 4!)
		# East scenic cliff range overlooking lake (Print 2!)
		[Vector3(56.0, 2.0, -96.0), 28.0, 48.0, 0.12, 44],
		[Vector3(82.0, 2.0, -72.0), 24.0, 38.0, 0.35, 55],
		[Vector3(96.0, 2.0, -34.0), 25.0, 34.0, 0.25, 66],
		# Far West distant peaks behind ruins
		[Vector3(-76.0, 2.0, -82.0), 26.0, 40.0, 0.22, 77],
		[Vector3(-96.0, 2.0, -40.0), 22.0, 30.0, 0.40, 88],
	]

	for p in peaks:
		var pos: Vector3 = p[0]
		var rad: float = p[1]
		var h: float = p[2]
		var flat: float = p[3]
		var s: int = p[4]
		var mesh := _create_mountain_peak_mesh(rad, h, flat, s)
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = mtn_mat
		mi.position = pos
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mtn_root.add_child(mi)

func _create_mountain_peak_mesh(radius: float, height: float, plateau: float, seed_val: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val * 997
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var rings := 5
	var segs := 10
	var ring_verts: Array = []

	for r in range(rings + 1):
		var t := float(r) / float(rings) # 0 = base, 1 = summit
		var y := t * height
		var ring_rad := radius * pow(1.0 - t, 0.85)
		if plateau > 0.0 and t > 0.72:
			y = lerpf(y, height * (0.78 + (1.0 - plateau) * 0.22), plateau)
			ring_rad = maxf(ring_rad, radius * plateau * 0.45 * (1.0 - (t - 0.72) * 1.4))
		var pts := PackedVector3Array()
		for i in range(segs):
			var ang := float(i) / float(segs) * TAU
			var ridge_var := 0.74 + 0.44 * absf(sin(ang * 2.0 + float(seed_val))) + rng.randf_range(-0.10, 0.10)
			var rr := maxf(ring_rad * ridge_var, 0.15)
			var lean_x := sin(float(seed_val)) * t * 3.5
			var lean_z := cos(float(seed_val)) * t * 2.5
			pts.append(Vector3(cos(ang) * rr + lean_x, y, sin(ang) * rr + lean_z))
		ring_verts.append(pts)

	for r in range(rings):
		var bot: PackedVector3Array = ring_verts[r]
		var top: PackedVector3Array = ring_verts[r + 1]
		for i in range(segs):
			var ni := (i + 1) % segs
			var b0 := bot[i]
			var b1 := bot[ni]
			var t0 := top[i]
			var t1 := top[ni]
			# Flat-shaded triangular mountain faces (Prints 1, 2, 4 crisp facets!)
			st.add_vertex(b0)
			st.add_vertex(t0)
			st.add_vertex(b1)

			st.add_vertex(b1)
			st.add_vertex(t0)
			st.add_vertex(t1)

	# Cap summit
	var summit_pts: PackedVector3Array = ring_verts[rings]
	var apex := Vector3(sin(float(seed_val)) * 3.5, height * (1.0 if plateau <= 0.0 else 0.84), cos(float(seed_val)) * 2.5)
	for i in range(segs):
		var ni := (i + 1) % segs
		st.add_vertex(summit_pts[i])
		st.add_vertex(apex)
		st.add_vertex(summit_pts[ni])

	st.generate_normals()
	return st.commit()

func _build_pine_trees() -> void:
	# Stylized layered emerald pine trees (Prints 1, 3, 4, 5!)
	var trunk_mesh := _create_trunk_mesh(0.28, 0.12, 3.2)
	var foliage_mesh := _create_pine_canopy_mesh()

	var trunk_mat := StandardMaterial3D.new()
	trunk_mat.albedo_color = Color(0.28, 0.18, 0.12)
	trunk_mat.roughness = 0.95
	trunk_mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL

	var pine_mat := ShaderMaterial.new()
	pine_mat.shader = load("res://shaders/stylized_foliage.gdshader")
	pine_mat.set_shader_parameter("base_color", Color(0.09, 0.28, 0.14))
	pine_mat.set_shader_parameter("tip_color", Color(0.20, 0.48, 0.21))
	pine_mat.set_shader_parameter("wind_strength", 0.08)
	pine_mat.set_shader_parameter("use_instance_color", 1.0)

	var transforms: Array[Transform3D] = []
	var colors: Array[Color] = []

	# Hand-placed framing pines around waterfall & shoreline (Print 1 & 3!)
	var hero_pines := [
		Vector2(-18.5, -13.0), Vector2(-23.0, -18.0), Vector2(-14.5, -23.0),
		Vector2(12.5, -14.5), Vector2(18.0, -18.5), Vector2(22.0, -11.0),
		Vector2(-24.0, 2.0), Vector2(-28.0, 8.5), Vector2(-22.0, 14.0),
		Vector2(30.0, -6.0), Vector2(36.0, -12.0), Vector2(40.0, 0.0),
		Vector2(-26.0, 38.0), Vector2(-34.0, 30.0), Vector2(12.0, 36.0),
		Vector2(24.0, 32.0), Vector2(32.0, 26.0),
	]
	for hp in hero_pines:
		var h := WorldMath.get_height(hp.x, hp.y)
		if h > 0.6:
			var sc := _rng.randf_range(0.95, 1.45)
			var b := Basis(Vector3.UP, _rng.randf_range(0, TAU)).scaled(Vector3(sc, sc * _rng.randf_range(0.92, 1.25), sc))
			transforms.append(Transform3D(b, Vector3(hp.x, h - 0.15, hp.y)))
			colors.append(Color(0.12, 0.35, 0.16).lerp(Color(0.18, 0.45, 0.20), _rng.randf()))

	# Procedural forest groves across the valley (avoiding water, waterfall sightline, spawn & ruins core)
	var attempts := 0
	while transforms.size() < 260 and attempts < 2200:
		attempts += 1
		var x := _rng.randf_range(-88.0, 88.0)
		var z := _rng.randf_range(-86.0, 76.0)
		if not _can_place_tree(x, z):
			continue
		var h := WorldMath.get_height(x, z)
		var n := WorldMath.get_normal(x, z)
		if n.y < 0.78:
			continue
		var sc := _rng.randf_range(0.80, 1.55)
		var b := Basis(Vector3.UP, _rng.randf_range(0, TAU)).scaled(Vector3(sc, sc * _rng.randf_range(0.9, 1.3), sc))
		transforms.append(Transform3D(b, Vector3(x, h - 0.15, z)))
		colors.append(Color(0.10, 0.30, 0.15).lerp(Color(0.22, 0.48, 0.20), _rng.randf()))

	_spawn_multimesh("PineTrunks", trunk_mesh, trunk_mat, transforms, [])
	_spawn_multimesh("PineCanopies", foliage_mesh, pine_mat, transforms, colors)

func _build_round_trees() -> void:
	# Fluffy painterly broadleaf trees mixed with pines (Prints 1, 2, 5!)
	var trunk_mesh := _create_trunk_mesh(0.26, 0.14, 3.0)
	var canopy_mesh := _create_round_canopy_mesh()

	var trunk_mat := StandardMaterial3D.new()
	trunk_mat.albedo_color = Color(0.32, 0.21, 0.13)
	trunk_mat.roughness = 0.95

	var leaf_mat := ShaderMaterial.new()
	leaf_mat.shader = load("res://shaders/stylized_foliage.gdshader")
	leaf_mat.set_shader_parameter("wind_strength", 0.09)
	leaf_mat.set_shader_parameter("use_instance_color", 1.0)

	var transforms: Array[Transform3D] = []
	var colors: Array[Color] = []

	# A couple cozy trees on the lake islet & waterfall shoulders (Prints 1 & 23!)
	var islet_spots := [Vector2(18.0, 8.2), Vector2(19.6, 9.2), Vector2(-15.5, -17.5), Vector2(10.5, -17.5)]
	for sp in islet_spots:
		var h := WorldMath.get_height(sp.x, sp.y)
		if h > 0.2:
			var sc := _rng.randf_range(0.85, 1.2)
			var b := Basis(Vector3.UP, _rng.randf_range(0, TAU)).scaled(Vector3(sc, sc, sc))
			transforms.append(Transform3D(b, Vector3(sp.x, h - 0.12, sp.y)))
			colors.append(Color(0.20, 0.46, 0.15).lerp(Color(0.30, 0.54, 0.17), _rng.randf()))

	var attempts := 0
	while transforms.size() < 115 and attempts < 1400:
		attempts += 1
		var x := _rng.randf_range(-80.0, 80.0)
		var z := _rng.randf_range(-78.0, 70.0)
		if not _can_place_tree(x, z):
			continue
		var h := WorldMath.get_height(x, z)
		var n := WorldMath.get_normal(x, z)
		if n.y < 0.82:
			continue
		var sc := _rng.randf_range(0.85, 1.40)
		var b := Basis(Vector3.UP, _rng.randf_range(0, TAU)).scaled(Vector3(sc, sc * _rng.randf_range(0.9, 1.15), sc))
		transforms.append(Transform3D(b, Vector3(x, h - 0.12, z)))
		# Natural warm sunlit olive-emerald tones (Prints 1 & 5)
		colors.append(Color(0.18, 0.43, 0.15).lerp(Color(0.31, 0.55, 0.17), _rng.randf()))

	_spawn_multimesh("RoundTrunks", trunk_mesh, trunk_mat, transforms, [])
	_spawn_multimesh("RoundCanopies", canopy_mesh, leaf_mat, transforms, colors)

func _build_grass_tufts() -> void:
	# Crossed swaying grass blades carpeting the sunny meadow (Prints 1, 3, 4!)
	var tuft_mesh := _create_grass_tuft_mesh()
	var grass_mat := ShaderMaterial.new()
	grass_mat.shader = load("res://shaders/stylized_foliage.gdshader")
	grass_mat.set_shader_parameter("wind_strength", 0.16)
	grass_mat.set_shader_parameter("wind_speed", 2.4)
	grass_mat.set_shader_parameter("use_instance_color", 1.0)

	var transforms: Array[Transform3D] = []
	var colors: Array[Color] = []

	for _i in range(2800):
		var x := _rng.randf_range(-62.0, 62.0)
		var z := _rng.randf_range(-52.0, 58.0)
		var h := WorldMath.get_height(x, z)
		if h < 1.05 or h > 11.5:
			continue
		if WorldMath.is_in_water(x, z):
			continue
		if WorldMath.get_normal(x, z).y < 0.84:
			continue
		var sc := _rng.randf_range(0.65, 1.35)
		var b := Basis(Vector3.UP, _rng.randf_range(0, TAU)).scaled(Vector3(sc, sc, sc))
		transforms.append(Transform3D(b, Vector3(x, h - 0.03, z)))
		colors.append(Color(0.18, 0.50, 0.15).lerp(Color(0.36, 0.66, 0.18), _rng.randf()))

	_spawn_multimesh("GrassTufts", tuft_mesh, grass_mat, transforms, colors, false)

func _build_wildflowers() -> void:
	# Vibrant clustered wildflowers: red poppies, yellow buttercups, white daisies, blue blooms (Prints 1, 3, 4!)
	var flower_mesh := _create_flower_mesh()
	var flower_mat := ShaderMaterial.new()
	flower_mat.shader = load("res://shaders/stylized_foliage.gdshader")
	flower_mat.set_shader_parameter("wind_strength", 0.14)
	flower_mat.set_shader_parameter("wind_speed", 2.6)
	flower_mat.set_shader_parameter("use_instance_color", 1.0)

	var palette := [
		Color(0.92, 0.22, 0.16), # Red poppy (Print 4!)
		Color(0.96, 0.82, 0.18), # Golden buttercup (Print 3!)
		Color(0.96, 0.97, 0.94), # White daisy (Print 1 & 3!)
		Color(0.24, 0.48, 0.94), # Blue forget-me-not (Print 1 & 3!)
	]

	var transforms: Array[Transform3D] = []
	var colors: Array[Color] = []

	# Create natural color clusters around spawn meadow & lakeside hills
	for _c in range(95):
		var cx := _rng.randf_range(-44.0, 44.0)
		var cz := _rng.randf_range(-28.0, 52.0)
		# Bias extra rich flower clusters right around the Stone Hero spawn hill (Print 3!)
		if _c < 30:
			cx = WorldMath.PLAYER_SPAWN_XZ.x + _rng.randf_range(-18.0, 22.0)
			cz = WorldMath.PLAYER_SPAWN_XZ.y + _rng.randf_range(-12.0, 14.0)
		var cluster_col: Color = palette[_c % palette.size()]
		var count := _rng.randi_range(10, 22)
		for _j in range(count):
			var fx := cx + _rng.randf_range(-3.6, 3.6)
			var fz := cz + _rng.randf_range(-3.6, 3.6)
			var fh := WorldMath.get_height(fx, fz)
			if fh < 1.15 or fh > 10.0 or WorldMath.is_in_water(fx, fz):
				continue
			if WorldMath.get_normal(fx, fz).y < 0.85:
				continue
			var sc := _rng.randf_range(0.75, 1.35)
			var b := Basis(Vector3.UP, _rng.randf_range(0, TAU)).scaled(Vector3(sc, sc, sc))
			transforms.append(Transform3D(b, Vector3(fx, fh + 0.02, fz)))
			colors.append(cluster_col)

	_spawn_multimesh("Wildflowers", flower_mesh, flower_mat, transforms, colors, false)

func _build_water_reeds() -> void:
	# Golden-olive tall reeds along shallow lake edges & Gator Cove (Prints 21-23 + Print 11!)
	var reed_mesh := _create_reed_cluster_mesh()
	var reed_mat := ShaderMaterial.new()
	reed_mat.shader = load("res://shaders/stylized_foliage.gdshader")
	reed_mat.set_shader_parameter("wind_strength", 0.20)
	reed_mat.set_shader_parameter("wind_speed", 2.2)
	reed_mat.set_shader_parameter("use_instance_color", 1.0)

	var transforms: Array[Transform3D] = []
	var colors: Array[Color] = []

	for _i in range(2600):
		if transforms.size() >= 420:
			break
		var x := _rng.randf_range(-42.0, 48.0)
		var z := _rng.randf_range(-16.0, 44.0)
		var h := WorldMath.get_height(x, z)
		# Place strictly in shallow shoreline water or damp edge (-0.45 .. +0.55)
		if h < -0.45 or h > 0.55:
			continue
		# Avoid blocking bridge directly
		if (Vector2(x, z) - WorldMath.BRIDGE_POS).length() < 4.5:
			continue
		var sc := _rng.randf_range(0.8, 1.45)
		var b := Basis(Vector3.UP, _rng.randf_range(0, TAU)).scaled(Vector3(sc, sc * _rng.randf_range(0.9, 1.35), sc))
		transforms.append(Transform3D(b, Vector3(x, h - 0.05, z)))
		# Extra golden-brown marsh reeds near Gator Cove & stream (Print 21 & 23!)
		var in_gator := (Vector2(x, z) - WorldMath.GATOR_COVE).length() < 15.0
		var c := Color(0.55, 0.48, 0.20) if (not in_gator and _rng.randf() < 0.55) else Color(0.24, 0.44, 0.18)
		colors.append(c)

	_spawn_multimesh("WaterReeds", reed_mesh, reed_mat, transforms, colors, false)

func _can_place_tree(x: float, z: float) -> bool:
	var h := WorldMath.get_height(x, z)
	if h < 1.35 or h > 13.5:
		return false
	if WorldMath.is_in_water(x, z):
		return false
	# Keep spawn meadow open for clear sightline to lake & waterfall (Print 1 & 3!)
	if (Vector2(x, z) - WorldMath.PLAYER_SPAWN_XZ).length() < 13.0:
		return false
	# Keep central corridor from spawn hill -> lake -> waterfall unobstructed!
	if x > -14.0 and x < 12.0 and z > -16.0 and z < 36.0:
		return false
	# Keep ruins altar center clear for Bone Wyrm Boss
	if (Vector2(x, z) - WorldMath.RUINS_CENTER).length() < 12.5:
		return false
	# Keep bridge clear
	if (Vector2(x, z) - WorldMath.BRIDGE_POS).length() < 7.0:
		return false
	# Keep upper river channel clear
	if z < -15.0 and absf(x - WorldMath.upper_river_center_x(z)) < 7.0:
		return false
	return true

func _spawn_multimesh(node_name: String, mesh: Mesh, mat: Material, transforms: Array[Transform3D], colors: Array[Color], cast_shadows := true) -> void:
	if transforms.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = not colors.is_empty()
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i in range(transforms.size()):
		mm.set_instance_transform(i, transforms[i])
		if not colors.is_empty():
			mm.set_instance_color(i, colors[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)

func _create_trunk_mesh(r_bot: float, r_top: float, h: float) -> ArrayMesh:
	var cyl := CylinderMesh.new()
	cyl.bottom_radius = r_bot
	cyl.top_radius = r_top
	cyl.height = h
	cyl.radial_segments = 6
	var st := SurfaceTool.new()
	st.create_from(cyl, 0)
	var mdt := MeshDataTool.new()
	var arr := st.commit()
	mdt.create_from_surface(arr, 0)
	for i in range(mdt.get_vertex_count()):
		var v := mdt.get_vertex(i)
		v.y += h * 0.5
		mdt.set_vertex(i, v)
	var out := ArrayMesh.new()
	mdt.commit_to_surface(out)
	return out

func _create_pine_canopy_mesh() -> ArrayMesh:
	# 4 stacked jagged evergreen bough tiers (exact Prints 1, 3, 4, 5 pine silhouette!)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tiers := [
		[1.9, 2.3, 2.25, 0.25], # [y_bot, height, radius, uv_y]
		[3.3, 2.2, 1.85, 0.50],
		[4.7, 2.1, 1.35, 0.75],
		[6.0, 2.0, 0.85, 1.00],
	]
	var segs := 7
	for tier in tiers:
		var yb: float = tier[0]
		var th: float = tier[1]
		var rad: float = tier[2]
		var uvy: float = tier[3]
		var apex := Vector3(0.0, yb + th, 0.0)
		for i in range(segs):
			var a0 := float(i) / float(segs) * TAU
			var a1 := float(i + 1) / float(segs) * TAU
			var am := (a0 + a1) * 0.5
			var p0 := Vector3(cos(a0) * rad, yb, sin(a0) * rad)
			var p1 := Vector3(cos(a1) * rad, yb, sin(a1) * rad)
			# Drooping spiky tip between ribs
			var pm := Vector3(cos(am) * rad * 1.15, yb - 0.28, sin(am) * rad * 1.15)

			st.set_uv(Vector2(0.0, uvy * 0.7))
			st.add_vertex(p0)
			st.set_uv(Vector2(0.5, uvy))
			st.add_vertex(apex)
			st.set_uv(Vector2(0.5, uvy * 0.6))
			st.add_vertex(pm)

			st.set_uv(Vector2(0.5, uvy * 0.6))
			st.add_vertex(pm)
			st.set_uv(Vector2(0.5, uvy))
			st.add_vertex(apex)
			st.set_uv(Vector2(1.0, uvy * 0.7))
			st.add_vertex(p1)

	st.generate_normals()
	return st.commit()

func _create_round_canopy_mesh() -> ArrayMesh:
	# Clustered painterly cloud-like tree crown (Prints 1 & 5!)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var puffs := [
		[Vector3(0.0, 3.8, 0.0), 1.65],
		[Vector3(1.05, 3.25, 0.45), 1.15],
		[Vector3(-0.95, 3.35, 0.65), 1.15],
		[Vector3(0.2, 3.15, -1.05), 1.18],
		[Vector3(-0.35, 4.75, -0.15), 1.12],
	]
	for puff in puffs:
		var center: Vector3 = puff[0]
		var r: float = puff[1]
		var sph := SphereMesh.new()
		sph.radius = r
		sph.height = r * 1.75
		sph.radial_segments = 8
		sph.rings = 4
		var arr := ArrayMesh.new()
		arr.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, sph.get_mesh_arrays())
		var mdt := MeshDataTool.new()
		mdt.create_from_surface(arr, 0)
		for f in range(mdt.get_face_count()):
			for k in range(3):
				var vi := mdt.get_face_vertex(f, k)
				var v := mdt.get_vertex(vi) + center
				var uvy := clampf((v.y - 2.0) / 3.8, 0.0, 1.0)
				st.set_uv(Vector2(0.5, uvy))
				st.set_normal((v - center).normalized())
				st.add_vertex(v)
	return st.commit()

func _create_grass_tuft_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(3):
		var ang := float(i) * PI / 3.0
		var dx := cos(ang) * 0.24
		var dz := sin(ang) * 0.24
		var lean_x := -sin(ang) * 0.09
		var lean_z := cos(ang) * 0.09
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(0.0, 0.0))
		st.add_vertex(Vector3(-dx, 0.0, -dz))
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(1.0, 0.0))
		st.add_vertex(Vector3(dx, 0.0, dz))
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(0.5, 1.0))
		st.add_vertex(Vector3(lean_x, 0.56, lean_z))
	return st.commit()

func _create_flower_mesh() -> ArrayMesh:
	# Delicate 3-blossom wildflower cluster (Prints 1, 3, 4 - tiny vivid specks instead of giant plates!)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var blossoms := [
		[Vector3(0.0, 0.28, 0.0), 0.095],
		[Vector3(0.14, 0.24, 0.09), 0.075],
		[Vector3(-0.12, 0.25, -0.10), 0.080],
	]
	var segs := 5
	for b in blossoms:
		var c: Vector3 = b[0]
		var r: float = b[1]
		var top := c + Vector3(0.0, 0.025, 0.0)
		for i in range(segs):
			var a0 := float(i) / float(segs) * TAU
			var a1 := float(i + 1) / float(segs) * TAU
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(0.5, 1.0))
			st.add_vertex(top)
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(0.0, 0.85))
			st.add_vertex(c + Vector3(cos(a0) * r, 0.0, sin(a0) * r))
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(1.0, 0.85))
			st.add_vertex(c + Vector3(cos(a1) * r, 0.0, sin(a1) * r))
	return st.commit()

func _create_reed_cluster_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var offsets := [
		Vector2(-0.18, -0.10), Vector2(0.16, -0.12), Vector2(0.0, 0.16),
		Vector2(-0.10, 0.12), Vector2(0.14, 0.06),
	]
	for idx in range(offsets.size()):
		var o: Vector2 = offsets[idx]
		var h := 1.05 + float(idx % 3) * 0.24
		var w := 0.065
		var ang := float(idx) * 1.1
		var rx := cos(ang) * w
		var rz := sin(ang) * w
		var tip := Vector3(o.x + cos(ang) * 0.12, h, o.y + sin(ang) * 0.12)
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(0.0, 0.0))
		st.add_vertex(Vector3(o.x - rx, 0.0, o.y - rz))
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(1.0, 0.0))
		st.add_vertex(Vector3(o.x + rx, 0.0, o.y + rz))
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(0.5, 1.0))
		st.add_vertex(tip)
	return st.commit()
