class_name PixelEnemies
extends Node3D

# 100% 3D Pixel-Art Enemies (Mert Cobanov / Silicon Jungle / Astropulse technique):
# - Swamp Gator (Print 11) prowling the reeds of Gator Cove & south lake shore
# - Bone Wyrm Boss (Print 26) towering over the Ancient Ruins altar with connected skeletal arms
# - Shadow Scarecrow (Print 25) guarding the bridge-to-ruins trail
# - 3D Pixel Slimes (Terraria adventure nod!) hopping near the meadow outskirts

var hero_ref: Node3D
var enemies: Array[Dictionary] = []

var _pixel_shader: Shader
var _outline_shader: Shader
var _time := 0.0

func build_all(hero: Node3D) -> void:
	hero_ref = hero
	_pixel_shader = load("res://shaders/enemy_pixel3d.gdshader")
	_outline_shader = load("res://shaders/enemy_outline.gdshader")

	# 1. Swamp Gators (Print 11 homage!)
	_spawn_swamp_gator(Vector2(30.5, 11.5), -0.55)
	_spawn_swamp_gator(Vector2(-3.5, 19.5), -0.75)

	# 2. Bone Wyrm Boss rising from the Ancient Ruins Altar (Print 26 homage!)
	_spawn_bone_wyrm(WorldMath.RUINS_CENTER)

	# 3. Shadow Scarecrow Sentinel near the wooden bridge trail (Print 25 homage!)
	_spawn_scarecrow(Vector2(-25.5, 16.5))

	# 4. Hopping 3D Pixel Slimes (Terraria adventure flavor!)
	var slime_spots := [
		[Vector2(3.5, 28.5), "cyan", 0.55],
		[Vector2(-19.0, 32.5), "ruby", 0.3],
		[Vector2(18.0, 26.5), "emerald", -0.4],
		[Vector2(-29.0, 4.5), "purple", 1.1],
		[Vector2(16.0, -24.0), "cyan", 0.0],
	]
	for sp in slime_spots:
		_spawn_pixel_slime(sp[0], sp[1], sp[2])

func on_hero_dash(world_pos: Vector3) -> void:
	for e in enemies:
		var root: Node3D = e["root"]
		var diff := root.global_position - world_pos
		diff.y = 0.0
		if diff.length() < 4.5:
			e["flash"] = 1.0
			e["knock_vel"] = diff.normalized() * 9.5

func _make_pixel_mat(pal: Array[Color], tex: ImageTexture, outline_w := 0.042, emissive := false, em_col := Color(1, 0.72, 0.16), tex_str := 0.42) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = _pixel_shader
	mat.set_shader_parameter("pal_ink", pal[0])
	mat.set_shader_parameter("pal_dark", pal[1])
	mat.set_shader_parameter("pal_mid", pal[2])
	mat.set_shader_parameter("pal_lit", pal[3])
	mat.set_shader_parameter("pal_hi", pal[4])
	mat.set_shader_parameter("pixel_block", 2.0)
	mat.set_shader_parameter("dither_amount", 0.92)
	mat.set_shader_parameter("tex_strength", tex_str)
	mat.set_shader_parameter("is_emissive", emissive)
	mat.set_shader_parameter("emissive_color", em_col)
	if tex != null:
		mat.set_shader_parameter("use_texture", true)
		mat.set_shader_parameter("pixel_tex", tex)
	else:
		mat.set_shader_parameter("use_texture", false)

	if outline_w > 0.0 and not emissive:
		var out_mat := ShaderMaterial.new()
		out_mat.shader = _outline_shader
		out_mat.set_shader_parameter("outline_color", pal[0] * 0.65)
		out_mat.set_shader_parameter("outline_width", outline_w)
		mat.next_pass = out_mat
	return mat

func _make_pixel_texture(w: int, h: int, pattern: String, seed_val: int) -> ImageTexture:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	for y in range(h):
		for x in range(w):
			var v := 0.50
			if pattern == "gator_scales":
				# Subtle organic striped crocodile scales (Print 11!)
				var stripe := 0.66 if ((y / 4) % 2 == 0) else 0.34
				var ridge := -0.14 if ((x % 4 == 0) or (y % 4 == 0)) else 0.08
				v = clampf(stripe + ridge, 0.1, 0.95)
			elif pattern == "bone":
				# Subtle weathered bone seams & marrow pits (Print 26!)
				v = 0.56 + rng.randf_range(-0.08, 0.08)
				if (x + y * 2) % 13 == 0:
					v = 0.24
			elif pattern == "cloak":
				# Moody tattered indigo cloth folds (Print 25!)
				v = 0.45 + 0.18 * sin(float(x) * 0.65) + rng.randf_range(-0.08, 0.08)
				if y > h - 5 and (x % 3 == 0):
					v = 0.20
			elif pattern == "straw":
				# Vertical golden straw fibers (Print 25!)
				v = 0.42 + (0.28 if (x % 2 == 0) else -0.06) + rng.randf_range(-0.08, 0.08)
			elif pattern == "slime":
				# Clean glossy slime highlight patch
				v = 0.50
				if x >= 3 and x <= 6 and y >= 2 and y <= 5:
					v = 0.95
			img.set_pixel(x, y, Color(v, v, v, 1.0))
	return ImageTexture.create_from_image(img)

func _add_part(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3, rot_deg := Vector3.ZERO, scl := Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.scale = scl
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(mi)
	return mi

func _add_pixel_sparkles(parent: Node3D, col: Color, pos: Vector3, radius := 2.2, count := 14) -> void:
	var p := CPUParticles3D.new()
	p.amount = count
	p.lifetime = 2.2
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = radius
	p.direction = Vector3(0.0, 1.0, 0.0)
	p.spread = 35.0
	p.initial_velocity_min = 0.45
	p.initial_velocity_max = 1.1
	p.gravity = Vector3(0.0, 0.15, 0.0)
	var bm := BoxMesh.new()
	bm.size = Vector3(0.13, 0.13, 0.13)
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.material = m
	p.mesh = bm
	p.position = pos
	parent.add_child(p)

# =========================================================================
# 1. SWAMP GATOR (100% 3D Pixel-Art — Print 11 Homage!)
# =========================================================================
func _spawn_swamp_gator(xz: Vector2, yaw: float) -> void:
	var root := Node3D.new()
	root.name = "PixelSwampGator"
	var y := maxf(WorldMath.get_height(xz.x, xz.y), WorldMath.WATER_Y - 0.14)
	root.position = Vector3(xz.x, y + 0.34, xz.y)
	root.rotation.y = yaw
	add_child(root)

	# Rich deep marsh green crocodile palette (EXACT Print 11!)
	var pal_green: Array[Color] = [
		Color(0.04, 0.09, 0.07),
		Color(0.09, 0.22, 0.13),
		Color(0.17, 0.40, 0.19),
		Color(0.32, 0.58, 0.25),
		Color(0.58, 0.78, 0.38),
	]
	var pal_teeth: Array[Color] = [
		Color(0.14, 0.14, 0.16),
		Color(0.48, 0.48, 0.46),
		Color(0.76, 0.76, 0.70),
		Color(0.90, 0.90, 0.84),
		Color(0.98, 0.98, 0.94),
	]
	var tex := _make_pixel_texture(24, 24, "gator_scales", 1111)
	var body_mat := _make_pixel_mat(pal_green, tex, 0.05, false, Color.WHITE, 0.35)
	var teeth_mat := _make_pixel_mat(pal_teeth, null, 0.022)
	var eye_mat := _make_pixel_mat(pal_teeth, null, 0.0, true, Color(1.0, 0.85, 0.15))

	# Sculpted segmented crocodile body
	var torso_m := BoxMesh.new()
	torso_m.size = Vector3(1.50, 0.72, 2.75)
	_add_part(root, torso_m, body_mat, Vector3(0.0, 0.22, 0.0))

	# Raised armored dorsal ridges
	for iz in range(6):
		var sp_m := PrismMesh.new()
		sp_m.size = Vector3(0.24, 0.36, 0.38)
		for sx in [-0.36, 0.36]:
			_add_part(root, sp_m, body_mat, Vector3(sx, 0.68, -1.05 + float(iz) * 0.44))

	# Articulated Head + Long Snapping Snout
	var head_pivot := Node3D.new()
	head_pivot.position = Vector3(0.0, 0.30, 1.38)
	root.add_child(head_pivot)

	var cranium := BoxMesh.new()
	cranium.size = Vector3(1.20, 0.60, 1.05)
	_add_part(head_pivot, cranium, body_mat, Vector3(0.0, 0.08, 0.40))

	var upper_snout := BoxMesh.new()
	upper_snout.size = Vector3(0.76, 0.28, 1.90)
	_add_part(head_pivot, upper_snout, body_mat, Vector3(0.0, 0.07, 1.62))

	var nose_tip := BoxMesh.new()
	nose_tip.size = Vector3(0.62, 0.34, 0.45)
	_add_part(head_pivot, nose_tip, body_mat, Vector3(0.0, 0.12, 2.48))

	# Raised Brow Ridges + Glowing Yellow Eyes (Print 11!)
	var brow_m := BoxMesh.new()
	brow_m.size = Vector3(0.32, 0.30, 0.38)
	var eye_m := BoxMesh.new()
	eye_m.size = Vector3(0.18, 0.18, 0.18)
	for sx in [-0.46, 0.46]:
		_add_part(head_pivot, brow_m, body_mat, Vector3(sx, 0.40, 0.45))
		_add_part(head_pivot, eye_m, eye_mat, Vector3(sx * 1.14, 0.40, 0.56))

	# Bold Serrated White Teeth hanging down from snout (Print 11 iconic silhouette!)
	var tooth_m := PrismMesh.new()
	tooth_m.size = Vector3(0.14, 0.28, 0.14)
	for it in range(7):
		var tz := 0.86 + float(it) * 0.26
		for sx in [-0.36, 0.36]:
			_add_part(head_pivot, tooth_m, teeth_mat, Vector3(sx, -0.15, tz), Vector3(180.0, 0.0, 0.0))

	# Hinged Lower Jaw
	var jaw_pivot := Node3D.new()
	jaw_pivot.position = Vector3(0.0, -0.14, 0.35)
	head_pivot.add_child(jaw_pivot)
	var lower_snout := BoxMesh.new()
	lower_snout.size = Vector3(0.68, 0.22, 2.02)
	_add_part(jaw_pivot, lower_snout, body_mat, Vector3(0.0, -0.05, 1.20))

	# 4 Splayed Clawed Legs
	var leg_m := BoxMesh.new()
	leg_m.size = Vector3(0.58, 0.38, 0.52)
	for lz in [-0.95, 0.90]:
		for sx in [-0.92, 0.92]:
			_add_part(root, leg_m, body_mat, Vector3(sx, -0.05, lz), Vector3(0.0, 15.0 * signf(sx), -18.0 * signf(sx)))

	# Multi-segment Undulating Tail
	var tail1 := Node3D.new()
	tail1.position = Vector3(0.0, 0.18, -1.36)
	root.add_child(tail1)
	var t1_m := BoxMesh.new()
	t1_m.size = Vector3(0.96, 0.54, 1.55)
	_add_part(tail1, t1_m, body_mat, Vector3(0.0, 0.0, -0.75))

	var tail2 := Node3D.new()
	tail2.position = Vector3(0.0, 0.0, -1.48)
	tail1.add_child(tail2)
	var t2_m := BoxMesh.new()
	t2_m.size = Vector3(0.54, 0.36, 1.65)
	_add_part(tail2, t2_m, body_mat, Vector3(0.0, -0.05, -0.80))

	_add_pixel_sparkles(root, Color(0.84, 1.0, 0.42), Vector3(0.0, 1.1, 0.5), 2.4, 12)

	enemies.append({
		"type": "gator",
		"root": root,
		"home": root.position,
		"yaw": yaw,
		"head": head_pivot,
		"jaw": jaw_pivot,
		"tail1": tail1,
		"tail2": tail2,
		"mats": [body_mat, teeth_mat],
		"flash": 0.0,
		"knock_vel": Vector3.ZERO,
		"phase": xz.x * 0.3,
	})

# =========================================================================
# 2. BONE WYRM BOSS (100% 3D Pixel-Art — Print 26 Homage!)
# =========================================================================
func _spawn_bone_wyrm(center_xz: Vector2) -> void:
	var root := Node3D.new()
	root.name = "PixelBoneWyrmBoss"
	var ry := WorldMath.get_height(center_xz.x, center_xz.y) + 0.62
	root.position = Vector3(center_xz.x, ry, center_xz.y)
	root.rotation_degrees = Vector3(0.0, 82.0, 0.0) # Facing out through the Red Torii Gate!
	add_child(root)

	# EXACT Print 26 moody cold skeletal-cyan & deep abyssal-navy 5-color palette!
	var pal_bone: Array[Color] = [
		Color(0.04, 0.06, 0.11),
		Color(0.14, 0.24, 0.34),
		Color(0.32, 0.48, 0.58),
		Color(0.60, 0.78, 0.84),
		Color(0.86, 0.94, 0.94),
	]
	var pal_dark_bone: Array[Color] = [
		Color(0.03, 0.05, 0.09),
		Color(0.09, 0.15, 0.24),
		Color(0.19, 0.29, 0.40),
		Color(0.34, 0.46, 0.56),
		Color(0.54, 0.68, 0.76),
	]
	var bone_tex := _make_pixel_texture(24, 24, "bone", 2626)
	var bone_mat := _make_pixel_mat(pal_bone, bone_tex, 0.06, false, Color.WHITE, 0.32)
	var dark_mat := _make_pixel_mat(pal_dark_bone, bone_tex, 0.055, false, Color.WHITE, 0.30)
	var eye_mat := _make_pixel_mat(pal_bone, null, 0.0, true, Color(1.0, 0.52, 0.10))

	# Connected Ribcage / Collarbone Core emerging from the altar!
	var chest := BoxMesh.new()
	chest.size = Vector3(2.8, 1.6, 1.5)
	_add_part(root, chest, dark_mat, Vector3(0.0, 1.35, -1.1))
	for ry_off in [0.9, 1.5, 2.1]:
		var rib := BoxMesh.new()
		rib.size = Vector3(3.3, 0.26, 0.32)
		_add_part(root, rib, bone_mat, Vector3(0.0, ry_off, -0.55))

	# Arched Serpentine Skeletal Neck rising from Chest
	var neck_pivot := Node3D.new()
	neck_pivot.position = Vector3(0.0, 2.0, -0.9)
	root.add_child(neck_pivot)

	var spine_pts := [
		Vector3(0.0, 0.3, -0.2),
		Vector3(0.0, 1.1, -0.35),
		Vector3(0.0, 1.9, -0.15),
		Vector3(0.0, 2.55, 0.40),
	]
	for i in range(spine_pts.size()):
		var v_m := BoxMesh.new()
		v_m.size = Vector3(1.05 - float(i) * 0.06, 0.92, 0.95)
		_add_part(neck_pivot, v_m, dark_mat, spine_pts[i], Vector3(12.0 * float(i), 0.0, 0.0))
		var fin := PrismMesh.new()
		fin.size = Vector3(0.24, 1.35, 0.55)
		_add_part(neck_pivot, fin, dark_mat, spine_pts[i] + Vector3(0.0, 0.45, -0.60), Vector3(-48.0, 0.0, 0.0))

	# Giant Articulated Horned Dragon Skull (Print 26!)
	var skull_pivot := Node3D.new()
	skull_pivot.position = Vector3(0.0, 2.75, 0.85)
	neck_pivot.add_child(skull_pivot)

	var cranium := BoxMesh.new()
	cranium.size = Vector3(2.05, 1.30, 1.85)
	_add_part(skull_pivot, cranium, bone_mat, Vector3(0.0, 0.25, 0.35))

	var snout := BoxMesh.new()
	snout.size = Vector3(1.36, 0.84, 2.45)
	_add_part(skull_pivot, snout, bone_mat, Vector3(0.0, 0.05, 2.00), Vector3(8.0, 0.0, 0.0))

	# Deep dark eye sockets + blazing glowing amber eyes!
	var socket_m := BoxMesh.new()
	socket_m.size = Vector3(0.50, 0.54, 0.62)
	var eye_m := BoxMesh.new()
	eye_m.size = Vector3(0.28, 0.28, 0.28)
	for sx in [-0.82, 0.82]:
		_add_part(skull_pivot, socket_m, dark_mat, Vector3(sx, 0.26, 0.90))
		_add_part(skull_pivot, eye_m, eye_mat, Vector3(sx * 1.07, 0.24, 1.04))

	# Sweeping Curved Dragon Horns & Back Fin Rays (Print 26 silhouette!)
	for sx in [-1.0, 1.0]:
		var horn1 := CylinderMesh.new()
		horn1.bottom_radius = 0.34
		horn1.top_radius = 0.06
		horn1.height = 3.2
		horn1.radial_segments = 6
		_add_part(skull_pivot, horn1, bone_mat, Vector3(sx * 0.95, 1.75, -0.70), Vector3(-36.0, 0.0, -sx * 24.0))

		var horn2 := CylinderMesh.new()
		horn2.bottom_radius = 0.20
		horn2.top_radius = 0.04
		horn2.height = 2.3
		horn2.radial_segments = 5
		_add_part(skull_pivot, horn2, dark_mat, Vector3(sx * 1.48, 0.88, -0.58), Vector3(-52.0, 0.0, -sx * 46.0))

		var fin_ray := CylinderMesh.new()
		fin_ray.bottom_radius = 0.11
		fin_ray.top_radius = 0.02
		fin_ray.height = 2.8
		fin_ray.radial_segments = 5
		_add_part(skull_pivot, fin_ray, dark_mat, Vector3(sx * 1.80, 1.40, -1.10), Vector3(-24.0, 0.0, -sx * 60.0))

	# Jagged Upper Fangs
	var fang := PrismMesh.new()
	fang.size = Vector3(0.20, 0.48, 0.20)
	for it in range(6):
		var tz := 1.22 + float(it) * 0.36
		for sx in [-0.60, 0.60]:
			_add_part(skull_pivot, fang, bone_mat, Vector3(sx, -0.45, tz), Vector3(180.0, 0.0, 0.0))

	# Hinged Lower Skeletal Jaw
	var jaw_pivot := Node3D.new()
	jaw_pivot.position = Vector3(0.0, -0.35, 0.55)
	skull_pivot.add_child(jaw_pivot)
	var jaw_m := BoxMesh.new()
	jaw_m.size = Vector3(1.16, 0.40, 2.40)
	_add_part(jaw_pivot, jaw_m, bone_mat, Vector3(0.0, -0.15, 1.28), Vector3(12.0, 0.0, 0.0))

	# FULLY CONNECTED SKELETAL ARMS (Shoulder -> Upper Arm -> Elbow -> Forearm -> Wrist -> 4-Claw Hand!)
	for sx in [-1.0, 1.0]:
		var p_shoulder := Vector3(sx * 1.55, 2.05, -0.85)
		var p_elbow := Vector3(sx * 2.95, 2.55, 0.45)
		var p_wrist := Vector3(sx * 2.65, 0.35, 2.35)

		_add_bone_joint(root, bone_mat, p_shoulder, 0.42)
		_add_bone_limb(root, dark_mat, p_shoulder, p_elbow, 0.28)
		_add_bone_joint(root, bone_mat, p_elbow, 0.44)
		_add_bone_limb(root, bone_mat, p_elbow, p_wrist, 0.30)
		_add_bone_joint(root, bone_mat, p_wrist, 0.40)

		# Massive Clawed Palm + 4 Long Bony Fingers planted on the altar rim!
		var palm := BoxMesh.new()
		palm.size = Vector3(1.55, 0.48, 1.25)
		_add_part(root, palm, bone_mat, p_wrist + Vector3(0.0, -0.08, 0.55))

		for f in range(4):
			var fx := (float(f) - 1.5) * 0.40
			var finger := CylinderMesh.new()
			finger.bottom_radius = 0.16
			finger.top_radius = 0.04
			finger.height = 1.45
			finger.radial_segments = 5
			_add_part(root, finger, bone_mat, p_wrist + Vector3(fx, -0.18, 1.52), Vector3(82.0, 0.0, 0.0))

	_add_pixel_sparkles(root, Color(1.0, 0.62, 0.18), Vector3(0.0, 2.8, 1.2), 3.6, 20)

	enemies.append({
		"type": "wyrm",
		"root": root,
		"neck": neck_pivot,
		"skull": skull_pivot,
		"jaw": jaw_pivot,
		"mats": [bone_mat, dark_mat],
		"flash": 0.0,
		"knock_vel": Vector3.ZERO,
		"phase": 0.0,
	})

func _add_bone_joint(parent: Node3D, mat: Material, pos: Vector3, radius: float) -> void:
	var sph := SphereMesh.new()
	sph.radius = radius
	sph.height = radius * 2.0
	sph.radial_segments = 7
	sph.rings = 4
	_add_part(parent, sph, mat, pos)

func _add_bone_limb(parent: Node3D, mat: Material, p0: Vector3, p1: Vector3, radius: float) -> void:
	var diff := p1 - p0
	var length := diff.length()
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius * 0.92
	cyl.bottom_radius = radius
	cyl.height = length + 0.25 # Overlap cleanly into joints!
	cyl.radial_segments = 6
	var mi := MeshInstance3D.new()
	mi.mesh = cyl
	mi.material_override = mat
	mi.position = (p0 + p1) * 0.5
	# Align Y axis along diff
	var up_dir := diff.normalized()
	var side := Vector3.FORWARD if absf(up_dir.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT
	var x_axis := up_dir.cross(side).normalized()
	var z_axis := x_axis.cross(up_dir).normalized()
	mi.basis = Basis(x_axis, up_dir, z_axis)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(mi)

# =========================================================================
# 3. SHADOW SCARECROW SENTINEL (100% 3D Pixel-Art — Print 25 Homage!)
# =========================================================================
func _spawn_scarecrow(xz: Vector2) -> void:
	var root := Node3D.new()
	root.name = "PixelScarecrow"
	var y := WorldMath.get_height(xz.x, xz.y)
	root.position = Vector3(xz.x, y, xz.y)
	root.rotation_degrees = Vector3(0.0, 48.0, 0.0)
	add_child(root)

	# EXACT Print 25 moody dark indigo cloak + rich golden autumn straw!
	var pal_cloak: Array[Color] = [
		Color(0.05, 0.06, 0.13),
		Color(0.11, 0.16, 0.30),
		Color(0.19, 0.28, 0.48),
		Color(0.32, 0.44, 0.64),
		Color(0.54, 0.64, 0.80),
	]
	var pal_straw: Array[Color] = [
		Color(0.14, 0.08, 0.04),
		Color(0.38, 0.22, 0.08),
		Color(0.64, 0.42, 0.14),
		Color(0.84, 0.62, 0.22),
		Color(0.96, 0.82, 0.42),
	]
	var cloak_tex := _make_pixel_texture(24, 24, "cloak", 2525)
	var straw_tex := _make_pixel_texture(24, 24, "straw", 2526)
	var cloak_mat := _make_pixel_mat(pal_cloak, cloak_tex, 0.048, false, Color.WHITE, 0.35)
	var straw_mat := _make_pixel_mat(pal_straw, straw_tex, 0.045, false, Color.WHITE, 0.35)
	var eye_mat := _make_pixel_mat(pal_straw, null, 0.0, true, Color(1.0, 0.70, 0.14))

	var body_pivot := Node3D.new()
	root.add_child(body_pivot)

	var pole := CylinderMesh.new()
	pole.bottom_radius = 0.14
	pole.top_radius = 0.12
	pole.height = 3.2
	pole.radial_segments = 6
	_add_part(body_pivot, pole, straw_mat, Vector3(0.0, 1.5, 0.0))

	var arms := BoxMesh.new()
	arms.size = Vector3(3.0, 0.30, 0.30)
	_add_part(body_pivot, arms, cloak_mat, Vector3(0.0, 2.35, 0.0))

	var tunic := CylinderMesh.new()
	tunic.top_radius = 0.40
	tunic.bottom_radius = 0.86
	tunic.height = 1.72
	tunic.radial_segments = 7
	_add_part(body_pivot, tunic, cloak_mat, Vector3(0.0, 1.75, 0.0))

	var head := SphereMesh.new()
	head.radius = 0.48
	head.height = 0.92
	head.radial_segments = 8
	head.rings = 5
	_add_part(body_pivot, head, straw_mat, Vector3(0.0, 2.95, 0.0))

	var eye := BoxMesh.new()
	eye.size = Vector3(0.18, 0.15, 0.14)
	_add_part(body_pivot, eye, eye_mat, Vector3(-0.18, 2.98, 0.44))
	_add_part(body_pivot, eye, eye_mat, Vector3(0.18, 2.98, 0.44))

	var brim := CylinderMesh.new()
	brim.top_radius = 1.08
	brim.bottom_radius = 1.15
	brim.height = 0.15
	brim.radial_segments = 8
	_add_part(body_pivot, brim, straw_mat, Vector3(0.0, 3.38, 0.0), Vector3(-6.0, 0.0, 5.0))

	var cone := CylinderMesh.new()
	cone.top_radius = 0.06
	cone.bottom_radius = 0.58
	cone.height = 1.20
	cone.radial_segments = 7
	_add_part(body_pivot, cone, straw_mat, Vector3(0.05, 3.92, -0.04), Vector3(-8.0, 0.0, 10.0))

	_add_pixel_sparkles(root, Color(1.0, 0.82, 0.28), Vector3(0.0, 2.4, 0.0), 2.2, 12)

	enemies.append({
		"type": "scarecrow",
		"root": root,
		"body": body_pivot,
		"mats": [cloak_mat, straw_mat],
		"flash": 0.0,
		"knock_vel": Vector3.ZERO,
		"phase": 1.2,
	})

# =========================================================================
# 4. 3D PIXEL SLIMES (Terraria Droplet Dome + Expressive Eyes!)
# =========================================================================
func _spawn_pixel_slime(xz: Vector2, variant: String, start_yaw := 0.0) -> void:
	var root := Node3D.new()
	root.name = "PixelSlime_" + variant
	var y := WorldMath.get_height(xz.x, xz.y)
	root.position = Vector3(xz.x, y, xz.y)
	root.rotation.y = start_yaw
	add_child(root)

	var pal: Array[Color]
	if variant == "ruby":
		pal = [Color(0.14, 0.03, 0.07), Color(0.42, 0.08, 0.14), Color(0.72, 0.16, 0.20), Color(0.92, 0.36, 0.32), Color(1.0, 0.74, 0.68)]
	elif variant == "emerald":
		pal = [Color(0.04, 0.11, 0.07), Color(0.09, 0.30, 0.18), Color(0.18, 0.56, 0.26), Color(0.40, 0.78, 0.38), Color(0.78, 0.94, 0.68)]
	elif variant == "purple":
		pal = [Color(0.07, 0.04, 0.14), Color(0.22, 0.11, 0.38), Color(0.44, 0.22, 0.66), Color(0.66, 0.42, 0.86), Color(0.88, 0.76, 0.98)]
	else:
		pal = [Color(0.04, 0.09, 0.18), Color(0.10, 0.26, 0.52), Color(0.16, 0.50, 0.78), Color(0.36, 0.74, 0.92), Color(0.76, 0.92, 0.98)]

	var tex := _make_pixel_texture(16, 16, "slime", int(absf(xz.x * 17.0)))
	var mat := _make_pixel_mat(pal, tex, 0.052, false, Color.WHITE, 0.25)
	var eye_dark_mat := _make_pixel_mat([Color(0.03, 0.04, 0.08), Color(0.05, 0.06, 0.12), Color(0.08, 0.10, 0.16), Color(0.12, 0.14, 0.20), Color(0.18, 0.20, 0.28)], null, 0.0)
	var eye_glint_mat := _make_pixel_mat(pal, null, 0.0, true, Color(1.0, 0.98, 0.85))

	var body := Node3D.new()
	root.add_child(body)

	# Classic Terraria bell/droplet slime silhouette (wide squishy base + rounded crown!)
	var base_dome := SphereMesh.new()
	base_dome.radius = 0.78
	base_dome.height = 0.95
	base_dome.radial_segments = 10
	base_dome.rings = 6
	_add_part(body, base_dome, mat, Vector3(0.0, 0.42, 0.0))

	var top_crown := SphereMesh.new()
	top_crown.radius = 0.52
	top_crown.height = 0.68
	top_crown.radial_segments = 8
	top_crown.rings = 5
	_add_part(body, top_crown, mat, Vector3(0.0, 0.72, 0.0))

	# Cute dark pixel eyes + bright specular pixel dot!
	var eye := BoxMesh.new()
	eye.size = Vector3(0.18, 0.26, 0.14)
	var glint := BoxMesh.new()
	glint.size = Vector3(0.08, 0.08, 0.08)
	for sx in [-0.24, 0.24]:
		_add_part(body, eye, eye_dark_mat, Vector3(sx, 0.52, 0.72))
		_add_part(body, glint, eye_glint_mat, Vector3(sx - 0.04, 0.58, 0.78))

	enemies.append({
		"type": "slime",
		"root": root,
		"body": body,
		"home": root.position,
		"mats": [mat],
		"flash": 0.0,
		"knock_vel": Vector3.ZERO,
		"phase": xz.x * 0.7 + xz.y * 0.4,
	})

func _process(delta: float) -> void:
	_time += delta
	for e in enemies:
		var root: Node3D = e["root"]

		if e["flash"] > 0.0:
			e["flash"] = maxf(0.0, e["flash"] - delta * 3.5)
			for m in e["mats"]:
				(m as ShaderMaterial).set_shader_parameter("flash_white", e["flash"])

		var kv: Vector3 = e["knock_vel"]
		if kv.length() > 0.1:
			root.position += kv * delta
			root.position.y = maxf(WorldMath.get_height(root.position.x, root.position.z), WorldMath.WATER_Y)
			e["knock_vel"] = kv.lerp(Vector3.ZERO, delta * 5.0)

		var t := _time + float(e["phase"])
		var etype: String = e["type"]

		if etype == "gator":
			var home: Vector3 = e["home"]
			var sway := sin(t * 0.55) * 2.2
			var target_x := home.x + cos(float(e["yaw"])) * sway
			var target_z := home.z - sin(float(e["yaw"])) * sway
			root.position.x = lerpf(root.position.x, target_x, delta * 1.4)
			root.position.z = lerpf(root.position.z, target_z, delta * 1.4)
			root.position.y = maxf(WorldMath.get_height(root.position.x, root.position.z), WorldMath.WATER_Y - 0.14) + 0.32 + sin(t * 2.2) * 0.05
			(e["head"] as Node3D).rotation_degrees.y = sin(t * 1.3) * 14.0
			(e["jaw"] as Node3D).rotation_degrees.x = 6.0 + maxf(0.0, sin(t * 2.4)) * 22.0
			(e["tail1"] as Node3D).rotation_degrees.y = sin(t * 3.0) * 18.0
			(e["tail2"] as Node3D).rotation_degrees.y = sin(t * 3.0 - 1.1) * 24.0

		elif etype == "wyrm":
			var neck: Node3D = e["neck"]
			var skull: Node3D = e["skull"]
			var jaw: Node3D = e["jaw"]
			neck.position.y = 2.0 + sin(t * 1.6) * 0.18
			neck.rotation_degrees.z = sin(t * 0.9) * 4.5
			skull.rotation_degrees.x = 6.0 + sin(t * 1.6 - 0.5) * 8.0
			skull.rotation_degrees.y = sin(t * 0.8) * 18.0
			jaw.rotation_degrees.x = 12.0 + (sin(t * 2.1) * 0.5 + 0.5) * 18.0

		elif etype == "scarecrow":
			var body: Node3D = e["body"]
			body.rotation_degrees.z = sin(t * 1.8) * 7.0
			body.rotation_degrees.y = sin(t * 0.9) * 14.0

		elif etype == "slime":
			var hop := absf(sin(t * 2.8))
			var body: Node3D = e["body"]
			body.position.y = pow(hop, 0.75) * 1.05
			var squash := 1.0 - (1.0 - hop) * 0.25
			body.scale = Vector3(1.0 / sqrt(squash), squash, 1.0 / sqrt(squash))
			if hero_ref != null:
				var to_hero := hero_ref.global_position - root.global_position
				to_hero.y = 0.0
				if to_hero.length() < 16.0 and to_hero.length() > 2.2:
					root.rotation.y = lerp_angle(root.rotation.y, atan2(to_hero.x, to_hero.z), delta * 4.0)
