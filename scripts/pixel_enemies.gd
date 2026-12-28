class_name PixelEnemies
extends Node3D

# =========================================================================
# 100% 3D PIXEL-ART ENEMIES — ORGANIC SCULPTED 3D MODELS (ZERO BOX BRICKS!)
# Rendered on Visual Layer 2 inside the dedicated 320x180 EnemyPixelViewport
# with 1px pixel-art silhouette outlines, 5-tone Silicon Jungle palettes,
# Bayer 4x4 ordered dithering, and pixel-perfect terrain depth occlusion!
# =========================================================================

var hero_ref: Node3D
var world_ref: InfiniteWorld
var enemies: Array[Dictionary] = []

var _pixel_shader: Shader
var _time := 0.0

func build_all(hero: Node3D, w_ref: InfiniteWorld = null) -> void:
	hero_ref = hero
	world_ref = w_ref
	_pixel_shader = load("res://shaders/enemy_pixel3d.gdshader")

	# 1. Organic Sculpted Swamp Gators (Print 11!) prowling shallow lake coves & reeds
	_spawn_swamp_gator(Vector2(62.0, -14.0), -2.4)
	_spawn_swamp_gator(Vector2(2.0, 2.0), -0.75) # Floating in shallow crystal lake cove!

	# 2. Organic Sculpted Bone Wyrm Boss (Print 26!) rising from the Ancient Ruins Altar
	_spawn_bone_wyrm(WorldMath.RUINS_CENTER)

	# 3. Organic Sculpted Shadow Scarecrow (Print 25!) near the western meadow trail
	_spawn_scarecrow(Vector2(-46.0, 34.0))

	# 4. Sculpted Organic Teardrop Slimes (Terraria!) hopping around the sunny meadow
	var slimes := [
		[Vector2(-4.0, 46.0), "cyan", -0.3],
		[Vector2(-32.0, 52.0), "ruby", 0.5],
		[Vector2(12.0, 38.0), "emerald", -0.8],
		[Vector2(-68.0, 12.0), "purple", 0.9],
	]
	for s in slimes:
		_spawn_pixel_slime(s[0], s[1], s[2])

func on_hero_dash(world_pos: Vector3) -> void:
	for e in enemies:
		var root: Node3D = e["root"]
		var diff := root.global_position - world_pos
		diff.y = 0.0
		if diff.length() < 6.0:
			e["flash"] = 1.0
			e["knock_vel"] = diff.normalized() * 11.0

func _make_pixel_mat(pal: Array[Color], tex: ImageTexture = null, emissive := false, em_col := Color(1, 0.72, 0.16), tex_str := 0.26) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = _pixel_shader
	mat.set_shader_parameter("pal_ink", pal[0])
	mat.set_shader_parameter("pal_dark", pal[1])
	mat.set_shader_parameter("pal_mid", pal[2])
	mat.set_shader_parameter("pal_lit", pal[3])
	mat.set_shader_parameter("pal_hi", pal[4])
	mat.set_shader_parameter("dither_amount", 0.94)
	mat.set_shader_parameter("tex_strength", tex_str)
	mat.set_shader_parameter("is_emissive", emissive)
	mat.set_shader_parameter("emissive_color", em_col)
	if tex != null:
		mat.set_shader_parameter("use_texture", true)
		mat.set_shader_parameter("pixel_tex", tex)
	else:
		mat.set_shader_parameter("use_texture", false)
	return mat

func _make_scale_tex(seed_val: int, mode: String) -> ImageTexture:
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	for y in range(32):
		for x in range(32):
			var v := 0.50
			if mode == "gator":
				# Organic banded alligator hide (Print 11!)
				var band := 0.68 if ((y / 4) % 2 == 0) else 0.34
				v = clampf(band + rng.randf_range(-0.08, 0.08), 0.15, 0.92)
			elif mode == "bone":
				v = 0.55 + rng.randf_range(-0.07, 0.07)
				if (x * 2 + y * 3) % 17 == 0:
					v = 0.25
			img.set_pixel(x, y, Color(v, v, v, 1.0))
	return ImageTexture.create_from_image(img)

func _add_part(parent: Node3D, mesh: Mesh, mat: Material, pos := Vector3.ZERO, rot_deg := Vector3.ZERO, scl := Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.scale = scl
	mi.layers = 2 # Visual Layer 2 ONLY => rendered inside 320x180 EnemyPixelViewport!
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

func _add_batched_parts(parent: Node3D, mesh: Mesh, mat: Material, xforms: Array[Transform3D]) -> void:
	if xforms.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in range(xforms.size()):
		mm.set_instance_transform(i, xforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.layers = 2
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mmi)

func _add_pixel_sparkles(parent: Node3D, col: Color, pos: Vector3, radius := 2.6, count := 14) -> void:
	var p := CPUParticles3D.new()
	p.amount = count
	p.lifetime = 2.4
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = radius
	p.direction = Vector3(0.0, 1.0, 0.0)
	p.spread = 38.0
	p.initial_velocity_min = 0.4
	p.initial_velocity_max = 1.0
	p.gravity = Vector3(0.0, 0.12, 0.0)
	var sph := SphereMesh.new()
	sph.radius = 0.08
	sph.height = 0.16
	sph.radial_segments = 5
	sph.rings = 3
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sph.material = m
	p.mesh = sph
	p.layers = 2 # Crisp 1px fireflies inside the pixel-art pass!
	p.position = pos
	parent.add_child(p)

# =========================================================================
# 1. ORGANIC SCULPTED SWAMP GATOR (Print 11 Homage — ZERO Box Bricks!)
# =========================================================================
func _spawn_swamp_gator(xz: Vector2, yaw: float) -> void:
	var root := Node3D.new()
	root.name = "PixelSwampGator"
	var y := maxf(WorldMath.get_height(xz.x, xz.y), WorldMath.WATER_Y - 0.15)
	root.position = Vector3(xz.x, y + 0.35, xz.y)
	root.rotation.y = yaw
	add_child(root)

	# Print 11 Deep Swamp Crocodile Palette
	var pal_green: Array[Color] = [
		Color(0.03, 0.08, 0.06),
		Color(0.08, 0.21, 0.12),
		Color(0.16, 0.39, 0.18),
		Color(0.32, 0.60, 0.25),
		Color(0.60, 0.80, 0.40),
	]
	var pal_ivory: Array[Color] = [
		Color(0.16, 0.15, 0.14),
		Color(0.46, 0.44, 0.40),
		Color(0.74, 0.72, 0.65),
		Color(0.90, 0.88, 0.80),
		Color(0.98, 0.97, 0.92),
	]
	var hide_tex := _make_scale_tex(1101, "gator")
	var body_mat := _make_pixel_mat(pal_green, hide_tex, false, Color.WHITE, 0.26)
	var tooth_mat := _make_pixel_mat(pal_ivory)
	var eye_mat := _make_pixel_mat(pal_ivory, null, true, Color(1.0, 0.84, 0.14))

	# Organic lofted muscular torso (tapered neck -> broad shoulders -> arched belly -> hips!)
	var body_spine: Array[Vector3] = [
		Vector3(0.0, 0.18, -1.8),
		Vector3(0.0, 0.26, -1.0),
		Vector3(0.0, 0.32, 0.0),
		Vector3(0.0, 0.30, 1.0),
		Vector3(0.0, 0.28, 1.75),
	]
	var body_rx: Array[float] = [0.58, 0.92, 1.02, 0.88, 0.62]
	var body_ry: Array[float] = [0.42, 0.56, 0.62, 0.54, 0.44]
	_add_part(root, MeshSculptor.loft_tube(body_spine, body_rx, body_ry, 12, 0.32, 0.55), body_mat)

	# Curved Dorsal Osteoderm Spines batched into 1 SINGLE DRAW CALL (was 14!)
	var horn := MeshSculptor.build_curved_horn(0.38, 0.14, -0.10, 0.0, 6)
	var horn_xfs: Array[Transform3D] = []
	for iz in range(7):
		var z := -1.4 + float(iz) * 0.46
		for sx in [-0.26, 0.26]:
			var hb := Basis.from_euler(Vector3(deg_to_rad(-68.0), 0.0, deg_to_rad(sx * 25.0)))
			horn_xfs.append(Transform3D(hb, Vector3(sx, 0.68, z)))
	_add_batched_parts(root, horn, body_mat, horn_xfs)

	# Articulated Sculpted Crocodile Skull + Long Narrow Snout (Print 11!)
	var head_pivot := Node3D.new()
	head_pivot.position = Vector3(0.0, 0.30, 1.72)
	root.add_child(head_pivot)

	var snout_spine: Array[Vector3] = [
		Vector3(0.0, 0.12, -0.10),
		Vector3(0.0, 0.18, 0.45),  # Broad cranium & brow bridge
		Vector3(0.0, 0.10, 1.15),  # Narrowing snout
		Vector3(0.0, 0.08, 2.05),  # Long slender alligator muzzle
		Vector3(0.0, 0.12, 2.75),  # Flared nostril tip!
	]
	var snout_rx: Array[float] = [0.64, 0.72, 0.44, 0.34, 0.36]
	var snout_ry: Array[float] = [0.42, 0.44, 0.24, 0.18, 0.22]
	_add_part(head_pivot, MeshSculptor.loft_tube(snout_spine, snout_rx, snout_ry, 12, 0.18, 0.85), body_mat)

	# Sculpted Organic Brow Orbits + Glowing Golden Pixel Eyes!
	var brow_sph := SphereMesh.new()
	brow_sph.radius = 0.24; brow_sph.height = 0.38; brow_sph.radial_segments = 10; brow_sph.rings = 6
	var eye_sph := SphereMesh.new()
	eye_sph.radius = 0.13; eye_sph.height = 0.24; eye_sph.radial_segments = 8; eye_sph.rings = 5
	for sx in [-0.40, 0.40]:
		_add_part(head_pivot, brow_sph, body_mat, Vector3(sx, 0.42, 0.42))
		_add_part(head_pivot, eye_sph, eye_mat, Vector3(sx * 1.12, 0.44, 0.56))

	# Curved Conical Serrated Fangs batched into 1 SINGLE DRAW CALL (was 16!)
	var fang := MeshSculptor.build_curved_fang(0.30, 0.075)
	var fang_xfs: Array[Transform3D] = []
	for it in range(8):
		var tz := 0.82 + float(it) * 0.24
		var wx := lerpf(0.42, 0.28, float(it) / 7.0)
		for sx in [-1.0, 1.0]:
			fang_xfs.append(Transform3D(Basis.IDENTITY, Vector3(sx * wx, -0.02, tz)))
	_add_batched_parts(head_pivot, fang, tooth_mat, fang_xfs)

	# Hinged Sculpted Lower Jaw
	var jaw_pivot := Node3D.new()
	jaw_pivot.position = Vector3(0.0, -0.08, 0.15)
	head_pivot.add_child(jaw_pivot)
	var jaw_spine: Array[Vector3] = [
		Vector3(0.0, -0.05, 0.0),
		Vector3(0.0, -0.08, 0.95),
		Vector3(0.0, -0.06, 1.85),
		Vector3(0.0, -0.02, 2.52),
	]
	var jaw_rx: Array[float] = [0.56, 0.36, 0.28, 0.26]
	var jaw_ry: Array[float] = [0.22, 0.15, 0.13, 0.12]
	_add_part(jaw_pivot, MeshSculptor.loft_tube(jaw_spine, jaw_rx, jaw_ry, 10, 0.0, 0.5), body_mat)

	# 4 Organic Curved Muscular Crocodile Legs + Claws!
	for lz in [-1.05, 0.98]:
		for sx in [-1.0, 1.0]:
			var leg_sp: Array[Vector3] = [
				Vector3(sx * 0.72, 0.18, lz),
				Vector3(sx * 1.32, 0.06, lz + 0.18),
				Vector3(sx * 1.52, -0.22, lz + 0.55),
			]
			var leg_r: Array[float] = [0.34, 0.24, 0.22]
			_add_part(root, MeshSculptor.loft_tube(leg_sp, leg_r, leg_r, 8), body_mat)

	# Long Organic Sweeping Tapered Tail (2 articulated curved segments!)
	var tail1 := Node3D.new()
	tail1.position = Vector3(0.0, 0.18, -1.72)
	root.add_child(tail1)
	var t1_sp: Array[Vector3] = [Vector3(0, 0.04, 0.0), Vector3(0, 0.0, -0.95), Vector3(0, -0.04, -1.95)]
	var t1_rx: Array[float] = [0.56, 0.42, 0.28]
	var t1_ry: Array[float] = [0.42, 0.34, 0.26]
	_add_part(tail1, MeshSculptor.loft_tube(t1_sp, t1_rx, t1_ry, 10, 0.38, 0.3), body_mat)

	var tail2 := Node3D.new()
	tail2.position = Vector3(0.0, -0.04, -1.90)
	tail1.add_child(tail2)
	var t2_sp: Array[Vector3] = [Vector3(0, 0.0, 0.0), Vector3(0, -0.02, -1.1), Vector3(0, 0.02, -2.35)]
	var t2_rx: Array[float] = [0.28, 0.16, 0.04]
	var t2_ry: Array[float] = [0.26, 0.18, 0.06]
	_add_part(tail2, MeshSculptor.loft_tube(t2_sp, t2_rx, t2_ry, 8, 0.45, 0.2), body_mat)

	_add_pixel_sparkles(root, Color(0.84, 1.0, 0.45), Vector3(0.0, 1.2, 0.8), 2.8, 12)

	enemies.append({
		"type": "gator",
		"root": root,
		"home": root.position,
		"yaw": yaw,
		"head": head_pivot,
		"jaw": jaw_pivot,
		"tail1": tail1,
		"tail2": tail2,
		"mats": [body_mat, tooth_mat],
		"flash": 0.0,
		"knock_vel": Vector3.ZERO,
		"phase": xz.x * 0.2,
	})

# =========================================================================
# 2. ORGANIC SCULPTED BONE WYRM BOSS (Print 26 Homage — ZERO Box Bricks!)
# =========================================================================
func _spawn_bone_wyrm(center_xz: Vector2) -> void:
	var root := Node3D.new()
	root.name = "PixelBoneWyrmBoss"
	var ry := WorldMath.get_height(center_xz.x, center_xz.y) + 0.85
	root.position = Vector3(center_xz.x, ry, center_xz.y)
	root.rotation_degrees = Vector3(0.0, 84.0, 0.0)
	add_child(root)

	# EXACT Print 26 Cold Cyan-Bone & Deep Abyssal-Navy Palette!
	var pal_bone: Array[Color] = [
		Color(0.04, 0.07, 0.12),
		Color(0.14, 0.25, 0.36),
		Color(0.32, 0.50, 0.62),
		Color(0.62, 0.80, 0.86),
		Color(0.90, 0.96, 0.96),
	]
	var pal_shadow_bone: Array[Color] = [
		Color(0.03, 0.05, 0.09),
		Color(0.09, 0.16, 0.25),
		Color(0.19, 0.30, 0.42),
		Color(0.36, 0.50, 0.60),
		Color(0.58, 0.72, 0.80),
	]
	var bone_tex := _make_scale_tex(2601, "bone")
	var bone_mat := _make_pixel_mat(pal_bone, bone_tex, false, Color.WHITE, 0.22)
	var dark_mat := _make_pixel_mat(pal_shadow_bone, bone_tex, false, Color.WHITE, 0.22)
	var eye_mat := _make_pixel_mat(pal_bone, null, true, Color(1.0, 0.54, 0.12))

	# Organic Serpentine Ribcage & Spine rising smoothly from the stone altar!
	var torso_sp: Array[Vector3] = [
		Vector3(0.0, -0.2, -1.8),
		Vector3(0.0, 1.2, -2.0),
		Vector3(0.0, 2.7, -1.7),
		Vector3(0.0, 3.8, -1.0),
	]
	var torso_rx: Array[float] = [1.45, 1.75, 1.55, 0.95]
	var torso_ry: Array[float] = [1.05, 1.15, 0.95, 0.75]
	_add_part(root, MeshSculptor.loft_tube(torso_sp, torso_rx, torso_ry, 12, 0.25, 0.0), dark_mat)

	# Curved Sweeping Rib Arches wrapping around chest
	for r_idx in range(3):
		var ry_h := 0.8 + float(r_idx) * 0.85
		for sx in [-1.0, 1.0]:
			var rib_sp: Array[Vector3] = [
				Vector3(sx * 0.4, ry_h, -2.1),
				Vector3(sx * 1.95, ry_h + 0.15, -1.5),
				Vector3(sx * 1.45, ry_h - 0.15, -0.45),
			]
			var rib_r: Array[float] = [0.24, 0.20, 0.14]
			_add_part(root, MeshSculptor.loft_tube(rib_sp, rib_r, rib_r, 8), bone_mat)

	# Articulated Curved Serpentine Skeletal Neck
	var neck_pivot := Node3D.new()
	neck_pivot.position = Vector3(0.0, 3.5, -1.1)
	root.add_child(neck_pivot)

	var neck_sp: Array[Vector3] = [
		Vector3(0.0, -0.2, -0.1),
		Vector3(0.0, 1.0, -0.35),
		Vector3(0.0, 2.2, 0.15),
		Vector3(0.0, 2.7, 1.15),
	]
	var neck_r: Array[float] = [0.72, 0.62, 0.56, 0.52]
	_add_part(neck_pivot, MeshSculptor.loft_tube(neck_sp, neck_r, neck_r, 10, 0.42), dark_mat)

	# SCULPTED ANATOMICAL DRAGON SKULL (EXACT Print 26 Profile!)
	var skull_pivot := Node3D.new()
	skull_pivot.position = Vector3(0.0, 2.65, 1.25)
	neck_pivot.add_child(skull_pivot)

	var skull_sp: Array[Vector3] = [
		Vector3(0.0, 0.35, -0.45), # Occiput
		Vector3(0.0, 0.52, 0.45),  # Broad horned cranium & brow
		Vector3(0.0, 0.28, 1.45),  # Tapered nasal bridge
		Vector3(0.0, 0.12, 2.65),  # Elongated predatory snout
		Vector3(0.0, 0.18, 3.45),  # Sculpted nostril tip
	]
	var skull_rx: Array[float] = [1.15, 1.38, 0.92, 0.68, 0.54]
	var skull_ry: Array[float] = [0.85, 0.96, 0.62, 0.46, 0.38]
	_add_part(skull_pivot, MeshSculptor.loft_tube(skull_sp, skull_rx, skull_ry, 12, 0.22, 0.85), bone_mat)

	# Deep Dark Hollow Eye Sockets + Blazing Glowing Amber Eyes (Print 26!)
	var sock_sph := SphereMesh.new()
	sock_sph.radius = 0.42; sock_sph.height = 0.72; sock_sph.radial_segments = 10; sock_sph.rings = 6
	var eye_sph := SphereMesh.new()
	eye_sph.radius = 0.24; eye_sph.height = 0.42; eye_sph.radial_segments = 8; eye_sph.rings = 5
	for sx in [-0.95, 0.95]:
		_add_part(skull_pivot, sock_sph, dark_mat, Vector3(sx, 0.42, 0.85))
		_add_part(skull_pivot, eye_sph, eye_mat, Vector3(sx * 1.09, 0.40, 1.05))

	# Sweeping UPWARD-CURVING Dragon Horns + Fan of Bony Fin Spines (EXACT Print 26 silhouette!)
	for sx in [-1.0, 1.0]:
		var main_horn_sp: Array[Vector3] = [
			Vector3(sx * 0.72, 0.85, 0.15),
			Vector3(sx * 1.45, 2.05, -0.55),
			Vector3(sx * 2.15, 3.55, -1.05),
			Vector3(sx * 2.35, 5.05, -0.65),
		]
		var mh_r: Array[float] = [0.44, 0.32, 0.19, 0.04]
		_add_part(skull_pivot, MeshSculptor.loft_tube(main_horn_sp, mh_r, mh_r, 8), bone_mat)

		var cheek_sp: Array[Vector3] = [
			Vector3(sx * 1.05, 0.30, 0.05),
			Vector3(sx * 2.05, 1.05, -0.65),
			Vector3(sx * 2.95, 1.85, -1.15),
		]
		var ch_r: Array[float] = [0.24, 0.15, 0.04]
		_add_part(skull_pivot, MeshSculptor.loft_tube(cheek_sp, ch_r, ch_r, 7), dark_mat)

		# Dramatic sweeping skeletal neck/wing fin spines behind the skull (Print 26!)
		for ray_i in range(3):
			var up_y := 3.6 - float(ray_i) * 0.9
			var out_x := 2.4 + float(ray_i) * 0.85
			var fin_sp: Array[Vector3] = [
				Vector3(sx * 0.85, 0.55 - float(ray_i) * 0.22, -0.35),
				Vector3(sx * (out_x * 0.55), up_y * 0.55, -1.25),
				Vector3(sx * out_x, up_y, -2.05),
			]
			var fr: Array[float] = [0.16, 0.10, 0.03]
			_add_part(skull_pivot, MeshSculptor.loft_tube(fin_sp, fr, fr, 6), dark_mat)

	# Curved Jagged Upper Fangs
	var fang := MeshSculptor.build_curved_fang(0.58, 0.12)
	for it in range(7):
		var tz := 1.15 + float(it) * 0.34
		var wx := lerpf(0.84, 0.46, float(it) / 6.0)
		for sx in [-1.0, 1.0]:
			_add_part(skull_pivot, fang, bone_mat, Vector3(sx * wx, -0.18, tz))

	# Hinged Curved Lower Skeletal Jaw
	var jaw_pivot := Node3D.new()
	jaw_pivot.position = Vector3(0.0, -0.32, 0.45)
	skull_pivot.add_child(jaw_pivot)
	var jaw_sp: Array[Vector3] = [
		Vector3(0.0, -0.10, 0.0),
		Vector3(0.0, -0.22, 1.15),
		Vector3(0.0, -0.18, 2.25),
		Vector3(0.0, -0.05, 2.95),
	]
	var jaw_rx: Array[float] = [0.95, 0.70, 0.52, 0.38]
	var jaw_ry: Array[float] = [0.36, 0.28, 0.24, 0.18]
	_add_part(jaw_pivot, MeshSculptor.loft_tube(jaw_sp, jaw_rx, jaw_ry, 10), bone_mat)

	# ORGANIC CURVED SKELETAL ARMS & 5 CURVED CLAWS PLANTED ON THE ALTAR (Print 26!)
	for sx in [-1.0, 1.0]:
		var arm_sp: Array[Vector3] = [
			Vector3(sx * 1.45, 2.75, -1.45), # Shoulder
			Vector3(sx * 3.15, 3.65, -0.45), # High arched skeletal elbow!
			Vector3(sx * 3.75, 2.35, 1.15),  # Mid forearm
			Vector3(sx * 3.35, 0.42, 2.55),  # Wrist planted firmly on altar!
		]
		var arm_r: Array[float] = [0.46, 0.42, 0.34, 0.44]
		_add_part(root, MeshSculptor.loft_tube(arm_sp, arm_r, arm_r, 10), bone_mat)

		# Sculpted Arched Skeletal Palm
		var palm_sp: Array[Vector3] = [
			Vector3(sx * 3.35, 0.45, 2.35),
			Vector3(sx * 3.35, 0.38, 3.25),
			Vector3(sx * 3.35, 0.22, 3.85),
		]
		var palm_rx: Array[float] = [0.75, 1.15, 1.05]
		var palm_ry: Array[float] = [0.42, 0.36, 0.24]
		_add_part(root, MeshSculptor.loft_tube(palm_sp, palm_rx, palm_ry, 10, 0.0, 0.7), bone_mat)

		# 5 Curved Tapered Skeletal Claws gripping forward!
		for f in range(5):
			var fx := (float(f) - 2.0) * 0.46
			var claw := MeshSculptor.build_curved_horn(1.85, 0.20, -0.52, fx * 0.12, 7)
			_add_part(root, claw, bone_mat, Vector3(sx * 3.35 + fx, 0.28, 3.55), Vector3(14.0, fx * 10.0, 0.0))

	_add_pixel_sparkles(root, Color(1.0, 0.62, 0.18), Vector3(0.0, 3.6, 1.2), 4.6, 20)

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

# =========================================================================
# 3. ORGANIC SCULPTED SHADOW SCARECROW (Print 25 Homage!)
# =========================================================================
func _spawn_scarecrow(xz: Vector2) -> void:
	var root := Node3D.new()
	root.name = "PixelScarecrow"
	var y := WorldMath.get_height(xz.x, xz.y)
	root.position = Vector3(xz.x, y, xz.y)
	root.rotation_degrees = Vector3(0.0, 42.0, 0.0)
	add_child(root)

	var pal_cloak: Array[Color] = [
		Color(0.05, 0.06, 0.13),
		Color(0.11, 0.16, 0.30),
		Color(0.19, 0.29, 0.49),
		Color(0.34, 0.46, 0.66),
		Color(0.58, 0.68, 0.84),
	]
	var pal_straw: Array[Color] = [
		Color(0.14, 0.08, 0.04),
		Color(0.38, 0.22, 0.08),
		Color(0.66, 0.44, 0.15),
		Color(0.86, 0.64, 0.24),
		Color(0.98, 0.84, 0.44),
	]
	var cloak_mat := _make_pixel_mat(pal_cloak)
	var straw_mat := _make_pixel_mat(pal_straw)
	var eye_mat := _make_pixel_mat(pal_straw, null, true, Color(1.0, 0.68, 0.12))

	var body_pivot := Node3D.new()
	root.add_child(body_pivot)

	# Gnarled curved wooden stake
	var pole_sp: Array[Vector3] = [Vector3(0, 0, 0), Vector3(0.06, 1.6, 0.04), Vector3(-0.04, 3.4, 0.0)]
	_add_part(body_pivot, MeshSculptor.loft_tube(pole_sp, [0.16, 0.13, 0.11], [0.16, 0.13, 0.11], 8), straw_mat)

	# Draped organic sleeve cross-arms
	var arm_sp: Array[Vector3] = [Vector3(-1.85, 2.38, 0.0), Vector3(-0.85, 2.55, 0.04), Vector3(0.0, 2.58, 0.0), Vector3(0.85, 2.54, -0.04), Vector3(1.85, 2.35, 0.0)]
	_add_part(body_pivot, MeshSculptor.loft_tube(arm_sp, [0.14, 0.26, 0.30, 0.26, 0.14], [0.18, 0.28, 0.32, 0.28, 0.18], 10), cloak_mat)

	# Sculpted pleated flowing cloak (ZERO rigid cone!)
	_add_part(body_pivot, MeshSculptor.build_draped_cloak(0.45, 1.05, 1.95, 18), cloak_mat, Vector3(0.0, 0.85, 0.0))

	# Organic pumpkin-burlap head + glowing eyes
	var head := SphereMesh.new()
	head.radius = 0.54; head.height = 1.00; head.radial_segments = 14; head.rings = 10
	_add_part(body_pivot, head, straw_mat, Vector3(0.0, 3.22, 0.0))

	var eye := SphereMesh.new()
	eye.radius = 0.12; eye.height = 0.18; eye.radial_segments = 8; eye.rings = 5
	_add_part(body_pivot, eye, eye_mat, Vector3(-0.20, 3.26, 0.48))
	_add_part(body_pivot, eye, eye_mat, Vector3(0.20, 3.26, 0.48))

	# Sculpted wavy-brimmed drooping straw witch hat!
	_add_part(body_pivot, MeshSculptor.build_witch_hat(1.38, 1.55, 16), straw_mat, Vector3(0.0, 3.65, 0.0))

	_add_pixel_sparkles(root, Color(1.0, 0.82, 0.28), Vector3(0.0, 2.7, 0.0), 2.5, 12)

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
# 4. ORGANIC TEARDROP 3D PIXEL SLIMES (Terraria!)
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

	var mat := _make_pixel_mat(pal)
	var eye_dark := _make_pixel_mat([Color(0.03, 0.04, 0.08), Color(0.05, 0.06, 0.10), Color(0.07, 0.08, 0.14), Color(0.10, 0.12, 0.18), Color(0.14, 0.16, 0.24)])
	var eye_glint := _make_pixel_mat(pal, null, true, Color(1.0, 0.98, 0.85))

	var body := Node3D.new()
	root.add_child(body)
	_add_part(body, MeshSculptor.build_organic_slime(0.82), mat)

	var eye := SphereMesh.new()
	eye.radius = 0.13; eye.height = 0.30; eye.radial_segments = 8; eye.rings = 5
	var glint := SphereMesh.new()
	glint.radius = 0.06; glint.height = 0.12; glint.radial_segments = 6; glint.rings = 4
	for sx in [-0.26, 0.26]:
		_add_part(body, eye, eye_dark, Vector3(sx, 0.55, 0.72))
		_add_part(body, glint, eye_glint, Vector3(sx - 0.05, 0.62, 0.82))

	enemies.append({
		"type": "slime",
		"root": root,
		"body": body,
		"home": root.position,
		"mats": [mat],
		"flash": 0.0,
		"knock_vel": Vector3.ZERO,
		"phase": xz.x * 0.5 + xz.y * 0.3,
	})

func _process(delta: float) -> void:
	_time += delta
	for e in enemies:
		var root: Node3D = e["root"]
		if not root.visible:
			continue
		if e["flash"] > 0.0:
			e["flash"] = maxf(0.0, e["flash"] - delta * 3.5)
			for m in e["mats"]:
				(m as ShaderMaterial).set_shader_parameter("flash_white", e["flash"])

		var kv: Vector3 = e["knock_vel"]
		if kv.length() > 0.1:
			root.position += kv * delta
			var kh := world_ref.sample_height_fast(root.position.x, root.position.z) if world_ref != null else WorldMath.get_height(root.position.x, root.position.z)
			root.position.y = maxf(kh, WorldMath.WATER_Y)
			e["knock_vel"] = kv.lerp(Vector3.ZERO, delta * 5.0)

		var t := _time + float(e["phase"])
		var etype: String = e["type"]

		if etype == "gator":
			var home: Vector3 = e["home"]
			var sway := sin(t * 0.5) * 3.0
			root.position.x = lerpf(root.position.x, home.x + cos(float(e["yaw"])) * sway, delta * 1.2)
			root.position.z = lerpf(root.position.z, home.z - sin(float(e["yaw"])) * sway, delta * 1.2)
			var gh := world_ref.sample_height_fast(root.position.x, root.position.z) if world_ref != null else WorldMath.get_height(root.position.x, root.position.z)
			root.position.y = maxf(gh, WorldMath.WATER_Y - 0.15) + 0.32 + sin(t * 2.0) * 0.05
			(e["head"] as Node3D).rotation_degrees.y = sin(t * 1.2) * 14.0
			(e["jaw"] as Node3D).rotation_degrees.x = 6.0 + maxf(0.0, sin(t * 2.2)) * 22.0
			(e["tail1"] as Node3D).rotation_degrees.y = sin(t * 2.8) * 16.0
			(e["tail2"] as Node3D).rotation_degrees.y = sin(t * 2.8 - 1.0) * 22.0

		elif etype == "wyrm":
			var neck: Node3D = e["neck"]
			var skull: Node3D = e["skull"]
			var jaw: Node3D = e["jaw"]
			neck.position.y = 3.5 + sin(t * 1.5) * 0.22
			neck.rotation_degrees.z = sin(t * 0.85) * 4.5
			skull.rotation_degrees.x = 6.0 + sin(t * 1.5 - 0.5) * 8.0
			skull.rotation_degrees.y = sin(t * 0.75) * 16.0
			jaw.rotation_degrees.x = 12.0 + (sin(t * 2.0) * 0.5 + 0.5) * 16.0

		elif etype == "scarecrow":
			var body: Node3D = e["body"]
			body.rotation_degrees.z = sin(t * 1.6) * 6.0
			body.rotation_degrees.y = sin(t * 0.8) * 12.0

		elif etype == "slime":
			var hop := absf(sin(t * 2.6))
			var body: Node3D = e["body"]
			body.position.y = pow(hop, 0.75) * 1.1
			var squash := 1.0 - (1.0 - hop) * 0.25
			body.scale = Vector3(1.0 / sqrt(squash), squash, 1.0 / sqrt(squash))
			if hero_ref != null:
				var to_hero := hero_ref.global_position - root.global_position
				to_hero.y = 0.0
				if to_hero.length() < 24.0 and to_hero.length() > 2.0:
					root.rotation.y = lerp_angle(root.rotation.y, atan2(to_hero.x, to_hero.z), delta * 4.0)
