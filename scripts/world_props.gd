class_name WorldProps
extends Node3D

func build_all() -> void:
	_build_wooden_bridge()
	_build_ancient_ruins_and_torii()
	_build_shoreline_boulders()

func _build_wooden_bridge() -> void:
	# Rustic plank bridge across the lower stream (Print 22!) with full physics collision
	var bridge := StaticBody3D.new()
	bridge.name = "WoodenBridge"
	var bx := WorldMath.BRIDGE_POS.x
	var bz := WorldMath.lower_stream_center_z(bx)
	bridge.position = Vector3(bx, 1.05, bz)
	bridge.rotation_degrees = Vector3(0.0, 34.0, 0.0)
	add_child(bridge)

	var wood_mat := StandardMaterial3D.new()
	wood_mat.albedo_color = Color(0.46, 0.30, 0.17)
	wood_mat.roughness = 0.92
	var dark_wood_mat := StandardMaterial3D.new()
	dark_wood_mat.albedo_color = Color(0.29, 0.18, 0.10)
	dark_wood_mat.roughness = 0.95

	# Side support beams + horizontal guardrails
	for side in [-1.65, 1.65]:
		var beam := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.32, 0.30, 14.4)
		beam.mesh = bm
		beam.material_override = dark_wood_mat
		beam.position = Vector3(side, -0.05, 0.0)
		bridge.add_child(beam)

		var rail := MeshInstance3D.new()
		var rm := BoxMesh.new()
		rm.size = Vector3(0.14, 0.14, 12.6)
		rail.mesh = rm
		rail.material_override = wood_mat
		rail.position = Vector3(side * 1.08, 1.12, 0.0)
		bridge.add_child(rail)

	# Individual wooden planks with tiny rustic arch & jitter
	var rng := RandomNumberGenerator.new()
	rng.seed = 404
	for i in range(21):
		var pz := -6.8 + float(i) * 0.68
		var arch := cos((pz / 7.2) * PI * 0.5) * 0.55
		var plank := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(4.0, 0.18, 0.54)
		plank.mesh = pm
		plank.material_override = wood_mat
		plank.position = Vector3(0.0, arch + rng.randf_range(-0.02, 0.02), pz)
		plank.rotation_degrees = Vector3(0.0, rng.randf_range(-1.5, 1.5), rng.randf_range(-1.0, 1.0))
		bridge.add_child(plank)

	# Bridge posts
	for pz in [-6.0, -2.0, 2.0, 6.0]:
		var arch := cos((pz / 7.2) * PI * 0.5) * 0.55
		for side in [-1.80, 1.80]:
			var post := MeshInstance3D.new()
			var post_m := BoxMesh.new()
			post_m.size = Vector3(0.24, 1.55, 0.24)
			post.mesh = post_m
			post.material_override = dark_wood_mat
			post.position = Vector3(side, arch + 0.52, pz)
			bridge.add_child(post)

	# Smooth walkable collider box
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4.0, 0.45, 14.6)
	col.shape = box
	col.position = Vector3(0.0, 0.24, 0.0)
	bridge.add_child(col)

func _build_ancient_ruins_and_torii() -> void:
	# Western Plateau sanctuary inspired by Prints 6, 13, 14, 25 (torii gate + stone pillars + glowing lanterns!)
	var ruins := Node3D.new()
	ruins.name = "AncientRuins"
	var rc := WorldMath.RUINS_CENTER
	var ry := WorldMath.get_height(rc.x, rc.y)
	ruins.position = Vector3(rc.x, ry, rc.y)
	add_child(ruins)

	var stone_mat := ShaderMaterial.new()
	stone_mat.shader = load("res://shaders/stylized_rock.gdshader")
	stone_mat.set_shader_parameter("rock_light", Color(0.48, 0.49, 0.54))
	stone_mat.set_shader_parameter("rock_mid", Color(0.32, 0.34, 0.40))
	stone_mat.set_shader_parameter("moss_amount", 0.55)

	var red_torii_mat := StandardMaterial3D.new()
	red_torii_mat.albedo_color = Color(0.76, 0.18, 0.13)
	red_torii_mat.roughness = 0.85

	var dark_cap_mat := StandardMaterial3D.new()
	dark_cap_mat.albedo_color = Color(0.14, 0.14, 0.19)
	dark_cap_mat.roughness = 0.88

	var glow_mat := StandardMaterial3D.new()
	glow_mat.albedo_color = Color(1.0, 0.85, 0.38)
	glow_mat.emission_enabled = true
	glow_mat.emission = Color(1.0, 0.72, 0.22)
	glow_mat.emission_energy_multiplier = 2.4

	# Circular ancient stone altar platform
	var altar := StaticBody3D.new()
	var altar_mi := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 7.4
	cyl.bottom_radius = 8.2
	cyl.height = 0.85
	cyl.radial_segments = 12
	altar_mi.mesh = cyl
	altar_mi.material_override = stone_mat
	altar.add_child(altar_mi)
	var altar_col := CollisionShape3D.new()
	var col_cyl := CylinderShape3D.new()
	col_cyl.radius = 7.8
	col_cyl.height = 0.85
	altar_col.shape = col_cyl
	altar.add_child(altar_col)
	altar.position = Vector3(0.0, 0.2, 0.0)
	ruins.add_child(altar)

	# Iconic Red Torii Gate facing East toward the lake (Prints 13 & 14!)
	var torii := Node3D.new()
	torii.position = Vector3(8.5, 0.0, 1.5)
	torii.rotation_degrees = Vector3(0.0, 82.0, 0.0)
	ruins.add_child(torii)

	for sx in [-2.3, 2.3]:
		var pillar := MeshInstance3D.new()
		var pm := CylinderMesh.new()
		pm.top_radius = 0.28
		pm.bottom_radius = 0.34
		pm.height = 6.2
		pm.radial_segments = 8
		pillar.mesh = pm
		pillar.material_override = red_torii_mat
		pillar.position = Vector3(sx, 3.1, 0.0)
		torii.add_child(pillar)

		var base := MeshInstance3D.new()
		var bm := CylinderMesh.new()
		bm.top_radius = 0.42
		bm.bottom_radius = 0.48
		bm.height = 0.8
		bm.radial_segments = 8
		base.mesh = bm
		base.material_override = dark_cap_mat
		base.position = Vector3(sx, 0.4, 0.0)
		torii.add_child(base)

	# Lower crossbeam (nuki)
	var nuki := MeshInstance3D.new()
	var nm := BoxMesh.new()
	nm.size = Vector3(6.2, 0.42, 0.36)
	nuki.mesh = nm
	nuki.material_override = red_torii_mat
	nuki.position = Vector3(0.0, 5.0, 0.0)
	torii.add_child(nuki)

	# Top curved roof beam (kasagi)
	var kasagi := MeshInstance3D.new()
	var km := BoxMesh.new()
	km.size = Vector3(7.4, 0.55, 0.65)
	kasagi.mesh = km
	kasagi.material_override = dark_cap_mat
	kasagi.position = Vector3(0.0, 6.25, 0.0)
	torii.add_child(kasagi)

	# Broken mossy stone pillars ringing the altar (Prints 6 & 20!)
	var pillar_angles := [0.4, 1.1, 1.9, 2.7, 3.6, 4.4, 5.3]
	var pillar_heights := [3.6, 2.1, 4.4, 1.6, 3.9, 2.6, 3.2]
	for idx in range(pillar_angles.size()):
		var ang: float = pillar_angles[idx]
		var ph: float = pillar_heights[idx]
		var p_mi := MeshInstance3D.new()
		var pm := CylinderMesh.new()
		pm.top_radius = 0.46
		pm.bottom_radius = 0.54
		pm.height = ph
		pm.radial_segments = 7
		p_mi.mesh = pm
		p_mi.material_override = stone_mat
		p_mi.position = Vector3(cos(ang) * 7.2, ph * 0.5 + 0.3, sin(ang) * 7.2)
		p_mi.rotation_degrees = Vector3(sin(ang) * 5.0, ang * 40.0, cos(ang) * 4.0)
		ruins.add_child(p_mi)

	# Glowing Stone Lanterns (Prints 12, 13, 14!)
	for lp in [Vector3(5.4, 0.5, -2.5), Vector3(5.4, 0.5, 4.8), Vector3(-4.5, 0.5, 4.2)]:
		var lan := Node3D.new()
		lan.position = lp
		ruins.add_child(lan)

		var ped := MeshInstance3D.new()
		var ped_m := CylinderMesh.new()
		ped_m.top_radius = 0.25
		ped_m.bottom_radius = 0.36
		ped_m.height = 1.2
		ped_m.radial_segments = 6
		ped.mesh = ped_m
		ped.material_override = stone_mat
		ped.position = Vector3(0.0, 0.6, 0.0)
		lan.add_child(ped)

		var core := MeshInstance3D.new()
		var cm := BoxMesh.new()
		cm.size = Vector3(0.45, 0.45, 0.45)
		core.mesh = cm
		core.material_override = glow_mat
		core.position = Vector3(0.0, 1.42, 0.0)
		lan.add_child(core)

		var roof := MeshInstance3D.new()
		var rm := CylinderMesh.new()
		rm.top_radius = 0.08
		rm.bottom_radius = 0.65
		rm.height = 0.42
		rm.radial_segments = 6
		roof.mesh = rm
		roof.material_override = dark_cap_mat
		roof.position = Vector3(0.0, 1.82, 0.0)
		lan.add_child(roof)

		var light := OmniLight3D.new()
		light.light_color = Color(1.0, 0.76, 0.32)
		light.light_energy = 1.4
		light.omni_range = 7.5
		light.position = Vector3(0.0, 1.45, 0.0)
		lan.add_child(light)

func _build_shoreline_boulders() -> void:
	# Scattered field & beach boulders (Print 3 lakeside rocks!)
	var rock_mat := ShaderMaterial.new()
	rock_mat.shader = load("res://shaders/stylized_rock.gdshader")
	rock_mat.set_shader_parameter("moss_amount", 0.42)

	var rng := RandomNumberGenerator.new()
	rng.seed = 8080
	var spots := [
		Vector2(-15.0, 14.0), Vector2(-18.5, 10.0), Vector2(-11.0, 22.0),
		Vector2(6.0, 24.0), Vector2(18.0, 23.0), Vector2(28.0, 18.0),
		Vector2(34.0, 4.0), Vector2(24.0, -9.0), Vector2(-24.0, -8.0),
		Vector2(-30.0, 18.0), Vector2(16.0, 7.0), Vector2(21.0, 9.5),
	]
	for sp in spots:
		var h := WorldMath.get_height(sp.x, sp.y)
		var sph := SphereMesh.new()
		sph.radius = rng.randf_range(0.65, 1.6)
		sph.height = sph.radius * 1.45
		sph.radial_segments = 7
		sph.rings = 4
		var mi := MeshInstance3D.new()
		mi.mesh = sph
		mi.material_override = rock_mat
		mi.position = Vector3(sp.x, h + sph.radius * 0.25, sp.y)
		mi.scale = Vector3(rng.randf_range(0.9, 1.4), rng.randf_range(0.65, 1.0), rng.randf_range(0.9, 1.3))
		mi.rotation_degrees = Vector3(rng.randf_range(-12, 12), rng.randf_range(0, 360), rng.randf_range(-12, 12))
		add_child(mi)
