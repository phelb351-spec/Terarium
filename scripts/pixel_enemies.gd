class_name PixelEnemies
extends Node3D

# =========================================================================
# TERARIUM v0.11 — 100% 3D PIXEL-ART GAUSSIAN SPLAT CREATURES!
# ONLY the 5 user-designed turnaround creatures (all legacy creatures removed):
#   1. Ancient Mechanical Golem (verdigris/rust/moss/gears/lantern/bell/bird nest)
#   2. Chibi Fox Witch (orange hair/fox ears/fluffy tail/star skirt/flower broom)
#   3. Zelda-Style Slime (glossy aqua ChuChu jelly/golden orb core/bouncy tendril)
#   4. Magical Floating Scarecrow (hat/burlap/glowing heart/lantern/orbit wisps)
#   5. Seelie Spirit (luminous cyan orb/ribbon horns/fin wings/flowing comet tail)
# Every limb is a 3D Gaussian Splat cloud rendered with hard pixels, 4-band
# quantized shading, Bayer 4x4 dithering & 1px ink outline + rich multi-state AI!
# =========================================================================

var enemies: Array[Dictionary] = []
var hero_ref: Node3D
var world_ref: InfiniteWorld
var _splat_shader: Shader
var _shadow_mat: ShaderMaterial
var _shadow_quad: PlaneMesh
var _spawned_chunks: Dictionary = {}
const MAX_DYNAMIC_CREATURES := 10

func _sample_ground_y(pos: Vector2) -> float:
	if world_ref != null:
		return world_ref.sample_height_fast(pos.x, pos.y)
	return WorldMath.get_height(pos.x, pos.y)

func build_all(hero: Node3D, world: InfiniteWorld = null) -> void:
	hero_ref = hero
	world_ref = world
	_splat_shader = load("res://shaders/pixel_splat.gdshader")
	_shadow_mat = ShaderMaterial.new()
	_shadow_mat.shader = load("res://shaders/ground_shadow.gdshader")
	_shadow_mat.set_shader_parameter("shadow_color", Color(0.08, 0.24, 0.26, 0.44))
	_shadow_quad = PlaneMesh.new()
	_shadow_quad.size = Vector2(1.0, 1.0)

	# 1. Zelda-Style Slimes (Prado Esmeralda & lakeside!)
	_spawn_zelda_slime(Vector2(-11.5, 45.5), 0.0)
	_spawn_zelda_slime(Vector2(-28.0, 41.0), 2.3)

	# 2. Chibi Fox Witch (cheerfully skipping near the dirt trail & birch grove!)
	_spawn_fox_witch(Vector2(-23.5, 49.0), 0.4)

	# 3. Seelie Spirits (dancing above the meadow flowers & waterfall cove!)
	_spawn_seelie_spirit(Vector2(-14.5, 48.0), 0.0)
	_spawn_seelie_spirit(Vector2(-6.0, -72.0), 1.9)

	# 4. Magical Floating Scarecrow (levitating along the forest trail toward ruins!)
	_spawn_floating_scarecrow(Vector2(-35.5, 36.5), 0.8)

	# 5. Ancient Mechanical Golems (one overlooking the western trail, one at Ancient Ruins!)
	_spawn_mech_golem(Vector2(-44.0, 43.0), 0.0)
	_spawn_mech_golem(Vector2(-104.0, -24.0), 2.1)

func _make_splat_mat() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _splat_shader
	m.set_shader_parameter("sun_dir", WorldMath.SUN_DIR)
	m.set_shader_parameter("dither_amount", 0.88)
	return m

func _add_contact_shadow(root: Node3D, radius_x: float, radius_z: float) -> MeshInstance3D:
	var sh := MeshInstance3D.new()
	sh.name = "CreatureShadow"
	sh.mesh = _shadow_quad
	sh.material_override = _shadow_mat
	sh.scale = Vector3(radius_x * 2.0, 1.0, radius_z * 2.0)
	sh.layers = 1 # World layer shadow on terrain!
	sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(sh)
	return sh

# =========================================================================
# 1. ANCIENT MECHANICAL GOLEM (Orthographic Turnaround: loexo0.jpg)
# =========================================================================
func _spawn_mech_golem(pos_xz: Vector2, phase: float, is_dynamic := false) -> void:
	var root := Node3D.new()
	root.name = "AncientMechGolem"
	var y := _sample_ground_y(pos_xz)
	root.position = Vector3(pos_xz.x, y, pos_xz.y)
	add_child(root)

	var mat := _make_splat_mat()
	var sh := _add_contact_shadow(root, 1.65, 1.45)

	# Curated palette sampled directly from turnaround sheet
	var c_verdigris := Color(0.36, 0.57, 0.49)
	var c_rust := Color(0.56, 0.34, 0.21)
	var c_brass := Color(0.74, 0.51, 0.27)
	var c_dark_iron := Color(0.28, 0.26, 0.24)
	var c_moss := Color(0.32, 0.64, 0.24)
	var c_flower := Color(0.95, 0.82, 0.22)
	var c_cyan_glow := Color(0.42, 0.96, 0.88)
	var c_nest := Color(0.46, 0.31, 0.17)

	# --- BODY PIVOT (Boiler torso, moss blanket, glowing chest vent, chimney, pauldrons) ---
	var body_pivot := Node3D.new()
	body_pivot.position = Vector3(0.0, 2.35, 0.0)
	root.add_child(body_pivot)

	var sb := SplatBuilder.new(101)
	# Round verdigris-copper & rusty boiler torso with lush green moss on top!
	sb.add_ellipsoid(Vector3(0.0, 0.10, 0.0), Vector3(1.02, 1.06, 0.92), 120, 0.21, c_verdigris, false, 0.04, c_moss, 0.56)
	# Rusty weathered boiler patches across front/sides/back
	sb.add_ellipsoid(Vector3(0.52, -0.18, 0.42), Vector3(0.54, 0.56, 0.48), 32, 0.19, c_rust, false, 0.04)
	sb.add_ellipsoid(Vector3(-0.48, -0.12, -0.45), Vector3(0.58, 0.55, 0.50), 32, 0.19, c_rust, false, 0.04)
	# Corrugated waist cylinder & verdigris hip pelvis
	sb.add_cylinder(Vector3(0.0, -0.92, 0.0), Vector3(0.0, -1.25, 0.0), 0.42, 0.38, 4, 8, 0.15, c_dark_iron)
	sb.add_ellipsoid(Vector3(0.0, -1.32, 0.0), Vector3(0.58, 0.30, 0.42), 26, 0.16, c_verdigris, false, 0.03)
	# Glowing cyan-mint chest vent grille (4 luminous vertical bars on +Z front!)
	for gx: float in [-0.26, -0.09, 0.09, 0.26]:
		sb.add_cylinder(Vector3(gx, -0.46, 0.88), Vector3(gx, -0.16, 0.88), 0.055, 0.055, 3, 4, 0.085, c_cyan_glow, true)
	sb.add_ring(Vector3(0.0, -0.31, 0.84), Vector3(0.0, 0.0, 1.0), 0.36, 12, 0.09, c_dark_iron)
	# Shoulder pauldrons with moss & tiny yellow flowers!
	for side: float in [-1.0, 1.0]:
		sb.add_ellipsoid(Vector3(side * 1.15, 0.62, 0.0), Vector3(0.46, 0.36, 0.46), 28, 0.16, c_rust, false, 0.03, c_moss, 0.42)
		sb.add_splat(Vector3(side * 1.24, 0.96, 0.08), 0.11, 0.11, Vector3.UP, c_flower, false)
	sb.add_splat(Vector3(0.18, 1.22, -0.05), 0.12, 0.12, Vector3.UP, c_flower, false)
	sb.add_splat(Vector3(-0.08, 1.20, 0.12), 0.10, 0.10, Vector3.UP, c_flower, false)
	# Back chimney exhaust pipe + water boiler cylinder on back!
	sb.add_cylinder(Vector3(-0.56, 0.95, -0.22), Vector3(-0.66, 1.62, -0.34), 0.17, 0.20, 5, 7, 0.12, c_rust)
	sb.add_cylinder(Vector3(0.12, 0.10, -0.96), Vector3(0.12, 0.78, -0.96), 0.24, 0.22, 4, 7, 0.13, c_brass)
	# Hanging vine splats on torso
	sb.add_curve_ribbon([Vector3(0.70, 0.20, 0.62), Vector3(0.75, -0.35, 0.66), Vector3(0.68, -0.82, 0.54)], [0.14, 0.12, 0.08], 3, 0.11, c_moss, c_moss)
	sb.build(body_pivot, mat, "GolemTorso")

	# --- SPINNING GEARS (front & back!) ---
	var gear_front := Node3D.new()
	gear_front.position = Vector3(-0.46, 0.18, 0.90)
	body_pivot.add_child(gear_front)
	var sgf := SplatBuilder.new(102)
	sgf.add_ring(Vector3.ZERO, Vector3(0, 0, 1), 0.28, 10, 0.095, c_brass)
	sgf.add_splat(Vector3.ZERO, 0.13, 0.13, Vector3(0, 0, 1), c_dark_iron)
	sgf.build(gear_front, mat, "GearFront")

	var gear_back := Node3D.new()
	gear_back.position = Vector3(-0.34, 0.24, -0.92)
	body_pivot.add_child(gear_back)
	var sgb := SplatBuilder.new(103)
	sgb.add_ring(Vector3.ZERO, Vector3(0, 0, -1), 0.34, 12, 0.10, c_brass)
	sgb.add_splat(Vector3.ZERO, 0.14, 0.14, Vector3(0, 0, -1), c_dark_iron)
	sgb.build(gear_back, mat, "GearBack")

	# --- LANTERN-TURRET HEAD PIVOT (corrugated neck + glowing cyan eye + bird nest!) ---
	var head_pivot := Node3D.new()
	head_pivot.position = Vector3(0.20, 0.94, 0.56)
	body_pivot.add_child(head_pivot)
	var shd := SplatBuilder.new(104)
	shd.add_cylinder(Vector3(0.0, -0.34, -0.20), Vector3(0.0, 0.24, 0.14), 0.18, 0.17, 5, 6, 0.12, c_dark_iron)
	shd.add_box(Vector3(0.0, 0.50, 0.18), Vector3(0.32, 0.34, 0.32), 0.16, 0.13, c_brass)
	# Glowing cyan lantern eye lens on +Z front!
	shd.add_ellipsoid(Vector3(0.0, 0.52, 0.48), Vector3(0.18, 0.18, 0.10), 16, 0.10, c_cyan_glow, true, 0.01)
	# Wide conical verdigris/moss lantern roof + brown twig bird's nest perched on top!
	shd.add_cylinder(Vector3(0.0, 0.86, 0.18), Vector3(0.0, 1.12, 0.18), 0.54, 0.18, 4, 10, 0.14, c_verdigris)
	shd.add_ring(Vector3(0.0, 1.18, 0.18), Vector3.UP, 0.25, 10, 0.11, c_nest)
	shd.add_splat(Vector3(0.0, 1.16, 0.18), 0.18, 0.11, Vector3.UP, c_nest)
	shd.build(head_pivot, mat, "GolemHead")

	# --- DANGLING SHOULDER BELL PIVOT ---
	var bell_pivot := Node3D.new()
	bell_pivot.position = Vector3(-1.02, 1.44, -0.10)
	body_pivot.add_child(bell_pivot)
	var sbl := SplatBuilder.new(105)
	sbl.add_cylinder(Vector3(0.0, 0.0, 0.0), Vector3(0.0, -0.38, 0.0), 0.08, 0.26, 4, 7, 0.10, c_brass)
	sbl.add_splat(Vector3(0.0, -0.42, 0.0), 0.09, 0.09, Vector3.DOWN, c_dark_iron)
	sbl.build(bell_pivot, mat, "ShoulderBell")

	# --- RIGHT ARM PIVOT (Massive heavy hydraulic piston gauntlet — clear silhouette!) ---
	var arm_r := Node3D.new()
	arm_r.position = Vector3(1.38, 0.48, 0.0)
	body_pivot.add_child(arm_r)
	var sar := SplatBuilder.new(106)
	sar.add_cylinder(Vector3(0.0, 0.0, 0.0), Vector3(0.22, -0.92, 0.08), 0.22, 0.20, 5, 7, 0.14, c_brass)
	sar.add_cylinder(Vector3(0.24, -0.92, 0.10), Vector3(0.32, -1.96, 0.22), 0.44, 0.48, 6, 10, 0.18, c_rust)
	sar.add_ring(Vector3(0.26, -1.05, 0.12), Vector3.UP, 0.46, 10, 0.12, c_brass)
	sar.add_ring(Vector3(0.30, -1.82, 0.20), Vector3.UP, 0.50, 10, 0.12, c_brass)
	sar.add_box(Vector3(0.32, -2.20, 0.24), Vector3(0.32, 0.24, 0.24), 0.16, 0.14, c_verdigris)
	for fx: float in [-0.20, 0.0, 0.20]:
		sar.add_cylinder(Vector3(0.32 + fx, -2.42, 0.28), Vector3(0.30 + fx * 1.1, -2.76, 0.20), 0.08, 0.06, 3, 4, 0.09, c_dark_iron)
	sar.build(arm_r, mat, "GolemHeavyArmR")

	# --- LEFT ARM PIVOT + SWINGING GLASS LANTERN ---
	var arm_l := Node3D.new()
	arm_l.position = Vector3(-1.38, 0.48, 0.0)
	body_pivot.add_child(arm_l)
	var sal := SplatBuilder.new(107)
	sal.add_cylinder(Vector3(0.0, 0.0, 0.0), Vector3(-0.18, -1.02, 0.04), 0.19, 0.15, 5, 6, 0.13, c_brass)
	sal.add_cylinder(Vector3(-0.18, -1.02, 0.04), Vector3(-0.20, -1.96, 0.10), 0.16, 0.14, 5, 6, 0.12, c_verdigris)
	sal.add_curve_ribbon([Vector3(-0.12, -0.35, 0.14), Vector3(-0.26, -1.10, 0.18), Vector3(-0.18, -1.65, 0.14)], [0.12, 0.10, 0.08], 3, 0.10, c_moss, c_moss)
	sal.build(arm_l, mat, "GolemArmL")

	var lantern_pivot := Node3D.new()
	lantern_pivot.position = Vector3(-0.20, -2.02, 0.12)
	arm_l.add_child(lantern_pivot)
	var sln := SplatBuilder.new(108)
	sln.add_cylinder(Vector3(0.0, -0.10, 0.0), Vector3(0.0, -0.26, 0.0), 0.24, 0.16, 2, 6, 0.10, c_brass)
	sln.add_ellipsoid(Vector3(0.0, -0.52, 0.0), Vector3(0.20, 0.24, 0.20), 18, 0.12, Color(0.86, 0.98, 0.68), true, 0.02)
	sln.add_ring(Vector3(0.0, -0.76, 0.0), Vector3.UP, 0.22, 8, 0.09, c_dark_iron)
	sln.build(lantern_pivot, mat, "GolemLantern")

	# --- ARTICULATED LEGS (cleaner wide mechanical stance!) ---
	var leg_l := Node3D.new()
	leg_l.position = Vector3(-0.62, 1.15, 0.0)
	root.add_child(leg_l)
	var sll := SplatBuilder.new(109)
	sll.add_cylinder(Vector3(0.0, 0.0, 0.0), Vector3(-0.04, -0.55, 0.06), 0.22, 0.18, 4, 6, 0.14, c_verdigris)
	sll.add_cylinder(Vector3(-0.04, -0.55, 0.06), Vector3(-0.02, -1.05, 0.02), 0.19, 0.16, 4, 6, 0.14, c_rust)
	sll.add_box(Vector3(0.0, -1.06, 0.14), Vector3(0.24, 0.14, 0.36), 0.16, 0.14, c_brass)
	sll.build(leg_l, mat, "GolemLegL")

	var leg_r := Node3D.new()
	leg_r.position = Vector3(0.62, 1.15, 0.0)
	root.add_child(leg_r)
	var slr := SplatBuilder.new(110)
	slr.add_cylinder(Vector3(0.0, 0.0, 0.0), Vector3(0.04, -0.55, 0.06), 0.22, 0.18, 4, 6, 0.14, c_verdigris)
	slr.add_cylinder(Vector3(0.04, -0.55, 0.06), Vector3(0.02, -1.05, 0.02), 0.19, 0.16, 4, 6, 0.14, c_rust)
	slr.add_box(Vector3(0.0, -1.06, 0.14), Vector3(0.24, 0.14, 0.36), 0.16, 0.14, c_brass)
	slr.build(leg_r, mat, "GolemLegR")

	enemies.append({
		"type": "mech_golem",
		"root": root,
		"home": pos_xz,
		"phase": phase,
		"dynamic": is_dynamic,
		"mat": mat,
		"shadow": sh,
		"body": body_pivot,
		"head": head_pivot,
		"gear_f": gear_front,
		"gear_b": gear_back,
		"bell": bell_pivot,
		"arm_r": arm_r,
		"arm_l": arm_l,
		"lantern": lantern_pivot,
		"leg_l": leg_l,
		"leg_r": leg_r,
		"react_timer": 0.0,
		"walk_t": phase,
	})

# =========================================================================
# 2. CHIBI FOX WITCH (Orthographic Turnaround: dz13n3.jpg)
# =========================================================================
func _spawn_fox_witch(pos_xz: Vector2, phase: float, is_dynamic := false) -> void:
	var root := Node3D.new()
	root.name = "ChibiFoxWitch"
	var y := _sample_ground_y(pos_xz)
	root.position = Vector3(pos_xz.x, y, pos_xz.y)
	add_child(root)

	var mat := _make_splat_mat()
	var sh := _add_contact_shadow(root, 0.95, 0.90)

	# Palette sampled directly from Chibi Fox Witch sheet!
	var c_hair := Color(0.96, 0.56, 0.20)
	var c_hair_hi := Color(1.00, 0.72, 0.34)
	var c_ear_dark := Color(0.80, 0.36, 0.14)
	var c_cream := Color(0.98, 0.95, 0.88)
	var c_skin := Color(0.99, 0.87, 0.78)
	var c_blush := Color(0.98, 0.62, 0.58)
	var c_eye := Color(0.94, 0.52, 0.12)
	var c_blouse := Color(0.84, 0.31, 0.15)
	var c_skirt := Color(0.32, 0.23, 0.19)
	var c_star := Color(0.98, 0.86, 0.42)
	var c_wood := Color(0.46, 0.28, 0.17)
	var c_flower_o := Color(0.96, 0.48, 0.14)
	var c_flower_y := Color(1.00, 0.78, 0.24)

	var body_pivot := Node3D.new()
	body_pivot.position = Vector3(0.0, 0.96, 0.0)
	root.add_child(body_pivot)

	# --- SKIRT & TORSO ---
	var skirt_pivot := Node3D.new()
	body_pivot.add_child(skirt_pivot)
	var ssk := SplatBuilder.new(201)
	# Flared dark chocolate witch skirt with tiny golden stars!
	ssk.add_cylinder(Vector3(0.0, -0.02, 0.0), Vector3(0.0, -0.50, 0.0), 0.26, 0.56, 5, 11, 0.13, c_skirt)
	for si in range(7):
		var a := float(si) / 7.0 * TAU + 0.3
		ssk.add_splat(Vector3(cos(a) * 0.48, -0.34, sin(a) * 0.48), 0.055, 0.055, Vector3(cos(a), 0.2, sin(a)), c_star, true)
	# Burnt-orange blouse + cute dark bow tie on front!
	ssk.add_ellipsoid(Vector3(0.0, 0.22, 0.0), Vector3(0.30, 0.28, 0.24), 36, 0.12, c_blouse, false, 0.02)
	ssk.add_splat(Vector3(-0.08, 0.36, 0.25), 0.08, 0.06, Vector3(0, 0, 1), c_skirt)
	ssk.add_splat(Vector3(0.08, 0.36, 0.25), 0.08, 0.06, Vector3(0, 0, 1), c_skirt)
	ssk.add_splat(Vector3(0.0, 0.36, 0.27), 0.06, 0.06, Vector3(0, 0, 1), c_skirt)
	ssk.build(skirt_pivot, mat, "WitchDress")

	# --- CHIBI HEAD + LONG WAVY ORANGE HAIR + FOX EARS ---
	var head_pivot := Node3D.new()
	head_pivot.position = Vector3(0.0, 0.50, 0.0)
	body_pivot.add_child(head_pivot)

	var shd := SplatBuilder.new(202)
	# Cute round warm peach chibi face (richer contrast so eyes & blush pop cleanly!)
	shd.add_ellipsoid(Vector3(0.0, 0.36, 0.05), Vector3(0.40, 0.36, 0.36), 56, 0.13, Color(0.96, 0.80, 0.69), false, 0.015)
	# Crisp dark-rimmed anime amber eyes + tiny white catchlight + cute blush & tiny smile!
	for sx: float in [-0.15, 0.15]:
		shd.add_splat(Vector3(sx, 0.34, 0.40), 0.092, 0.105, Vector3(0, 0, 1), Color(0.22, 0.10, 0.06), false)
		shd.add_splat(Vector3(sx, 0.32, 0.42), 0.068, 0.072, Vector3(0, 0, 1), c_eye, false)
		shd.add_splat(Vector3(sx + 0.03, 0.38, 0.44), 0.034, 0.034, Vector3(0, 0, 1), c_cream, true)
		shd.add_splat(Vector3(sx * 1.45, 0.24, 0.38), 0.058, 0.038, Vector3(0, 0, 1), c_blush, false)
	shd.add_splat(Vector3(0.0, 0.22, 0.41), 0.042, 0.025, Vector3(0, 0, 1), Color(0.42, 0.22, 0.18), false)
	# Lush golden-orange crown bangs & long flowing wavy hair framing face & cascading down back!
	shd.add_ellipsoid(Vector3(0.0, 0.56, -0.04), Vector3(0.45, 0.28, 0.42), 48, 0.14, c_hair, false, 0.03, c_hair_hi, 0.5)
	for bx: float in [-0.22, -0.07, 0.07, 0.22]:
		shd.add_curve_ribbon([Vector3(bx, 0.68, 0.22), Vector3(bx * 1.08, 0.50, 0.37), Vector3(bx * 0.96, 0.42, 0.39)], [0.12, 0.11, 0.08], 3, 0.10, c_hair_hi, c_hair)
	# Flowing wavy back & side hair locks!
	for hx: float in [-0.40, -0.22, 0.0, 0.22, 0.40]:
		var z_off := -0.26 if absf(hx) < 0.30 else -0.06
		shd.add_curve_ribbon([
			Vector3(hx, 0.52, z_off),
			Vector3(hx * 1.28, 0.14, z_off - 0.14),
			Vector3(hx * 1.38, -0.28, z_off - 0.08),
			Vector3(hx * 1.24, -0.52, z_off - 0.16),
		], [0.22, 0.26, 0.24, 0.14], 3, 0.13, c_hair, c_hair_hi)
	# Tiny orange flower hairclip on right side!
	shd.add_splat(Vector3(0.36, 0.46, 0.24), 0.09, 0.09, Vector3(0.5, 0.3, 0.8), c_flower_y, true)
	shd.build(head_pivot, mat, "WitchHead")

	# Tall fluffy orange fox ears w/ cream-white inner fur (independent ear pivots!)
	var ear_l := Node3D.new()
	ear_l.position = Vector3(-0.26, 0.68, 0.02)
	head_pivot.add_child(ear_l)
	var sel := SplatBuilder.new(203)
	sel.add_cylinder(Vector3(0.0, 0.0, 0.0), Vector3(-0.08, 0.56, 0.0), 0.15, 0.04, 5, 6, 0.10, c_hair)
	sel.add_splat(Vector3(-0.08, 0.56, 0.0), 0.08, 0.10, Vector3.UP, c_ear_dark)
	sel.add_cylinder(Vector3(0.0, 0.06, 0.08), Vector3(-0.05, 0.40, 0.07), 0.08, 0.03, 3, 4, 0.075, c_cream)
	sel.build(ear_l, mat, "FoxEarL")

	var ear_r := Node3D.new()
	ear_r.position = Vector3(0.26, 0.68, 0.02)
	head_pivot.add_child(ear_r)
	var ser := SplatBuilder.new(204)
	ser.add_cylinder(Vector3(0.0, 0.0, 0.0), Vector3(0.08, 0.56, 0.0), 0.15, 0.04, 5, 6, 0.10, c_hair)
	ser.add_splat(Vector3(0.08, 0.56, 0.0), 0.08, 0.10, Vector3.UP, c_ear_dark)
	ser.add_cylinder(Vector3(0.0, 0.06, 0.08), Vector3(0.05, 0.40, 0.07), 0.08, 0.03, 3, 4, 0.075, c_cream)
	ser.build(ear_r, mat, "FoxEarR")

	# --- HUGE FLUFFY 2-SEGMENT FOX TAIL w/ CREAM WHITE TIP ---
	var tail_base := Node3D.new()
	tail_base.position = Vector3(0.0, -0.22, -0.34)
	body_pivot.add_child(tail_base)
	var stb := SplatBuilder.new(205)
	stb.add_ellipsoid(Vector3(0.0, -0.06, -0.34), Vector3(0.28, 0.26, 0.40), 34, 0.15, c_hair, false, 0.03, c_hair_hi, 0.45)
	stb.build(tail_base, mat, "FoxTailBase")

	var tail_tip := Node3D.new()
	tail_tip.position = Vector3(0.0, -0.08, -0.64)
	tail_base.add_child(tail_tip)
	var stt := SplatBuilder.new(206)
	stt.add_ellipsoid(Vector3(0.0, 0.06, -0.26), Vector3(0.24, 0.22, 0.34), 28, 0.14, c_cream, false, 0.03)
	stt.add_splat(Vector3(0.0, 0.18, -0.54), 0.11, 0.11, Vector3(0, 0.5, -0.8), c_cream)
	stt.build(tail_tip, mat, "FoxTailTip")

	# --- LEFT ARM + MARIGOLD FLOWER BROOMSTICK ---
	var arm_l := Node3D.new()
	arm_l.position = Vector3(-0.34, 0.32, 0.04)
	body_pivot.add_child(arm_l)
	var sal := SplatBuilder.new(207)
	sal.add_ellipsoid(Vector3(-0.14, -0.16, 0.06), Vector3(0.14, 0.18, 0.14), 16, 0.10, c_blouse)
	sal.add_splat(Vector3(-0.24, -0.32, 0.14), 0.085, 0.085, Vector3.FORWARD, c_skin)
	sal.build(arm_l, mat, "WitchArmL")

	var broom_pivot := Node3D.new()
	broom_pivot.position = Vector3(-0.28, -0.32, 0.16)
	arm_l.add_child(broom_pivot)
	var sbr := SplatBuilder.new(208)
	# Smooth continuous wooden broomstick pole (16 tightly overlapping rings!)
	sbr.add_cylinder(Vector3(0.0, 0.88, 0.0), Vector3(0.0, -0.40, 0.0), 0.045, 0.045, 16, 4, 0.065, c_wood)
	# Big round bouquet of vibrant orange & golden autumn flowers at bottom of broom!
	sbr.add_ellipsoid(Vector3(0.0, -0.68, 0.0), Vector3(0.32, 0.34, 0.32), 46, 0.12, c_flower_o, false, 0.04, c_flower_y, 0.25)
	sbr.add_ring(Vector3(0.0, -0.36, 0.0), Vector3.UP, 0.12, 6, 0.075, c_flower_y)
	sbr.build(broom_pivot, mat, "FlowerBroom")

	# --- RIGHT ARM ---
	var arm_r := Node3D.new()
	arm_r.position = Vector3(0.34, 0.32, 0.04)
	body_pivot.add_child(arm_r)
	var sar := SplatBuilder.new(209)
	sar.add_ellipsoid(Vector3(0.14, -0.16, 0.06), Vector3(0.14, 0.18, 0.14), 16, 0.10, c_blouse)
	sar.add_splat(Vector3(0.24, -0.32, 0.12), 0.085, 0.085, Vector3.FORWARD, c_skin)
	sar.build(arm_r, mat, "WitchArmR")

	# --- LEGS & FLOWER BOOTS ---
	var leg_l := Node3D.new()
	leg_l.position = Vector3(-0.15, 0.48, 0.0)
	root.add_child(leg_l)
	var sll := SplatBuilder.new(210)
	sll.add_cylinder(Vector3(0.0, 0.0, 0.0), Vector3(0.0, -0.26, 0.0), 0.09, 0.08, 3, 5, 0.085, c_skin)
	sll.add_cylinder(Vector3(0.0, -0.26, 0.0), Vector3(0.0, -0.44, 0.04), 0.10, 0.11, 3, 5, 0.095, c_skirt)
	sll.add_splat(Vector3(-0.08, -0.32, 0.09), 0.065, 0.065, Vector3.FORWARD, c_flower_y, true)
	sll.build(leg_l, mat, "WitchLegL")

	var leg_r := Node3D.new()
	leg_r.position = Vector3(0.15, 0.48, 0.0)
	root.add_child(leg_r)
	var slr := SplatBuilder.new(211)
	slr.add_cylinder(Vector3(0.0, 0.0, 0.0), Vector3(0.0, -0.26, 0.0), 0.09, 0.08, 3, 5, 0.085, c_skin)
	slr.add_cylinder(Vector3(0.0, -0.26, 0.0), Vector3(0.0, -0.44, 0.04), 0.10, 0.11, 3, 5, 0.095, c_skirt)
	slr.add_splat(Vector3(0.08, -0.32, 0.09), 0.065, 0.065, Vector3.FORWARD, c_flower_y, true)
	slr.build(leg_r, mat, "WitchLegR")

	enemies.append({
		"type": "fox_witch",
		"root": root,
		"home": pos_xz,
		"phase": phase,
		"dynamic": is_dynamic,
		"mat": mat,
		"shadow": sh,
		"body": body_pivot,
		"head": head_pivot,
		"ear_l": ear_l,
		"ear_r": ear_r,
		"tail_b": tail_base,
		"tail_t": tail_tip,
		"arm_l": arm_l,
		"arm_r": arm_r,
		"broom": broom_pivot,
		"leg_l": leg_l,
		"leg_r": leg_r,
		"react_timer": 0.0,
		"walk_t": phase,
	})

# =========================================================================
# 3. ZELDA-STYLE SLIME (Orthographic Turnaround: zgrbjb.jpg)
# =========================================================================
func _spawn_zelda_slime(pos_xz: Vector2, phase: float, is_dynamic := false) -> void:
	var root := Node3D.new()
	root.name = "ZeldaStyleSlime"
	var y := _sample_ground_y(pos_xz)
	root.position = Vector3(pos_xz.x, y, pos_xz.y)
	add_child(root)

	var mat := _make_splat_mat()
	var sh := _add_contact_shadow(root, 1.05, 1.05)

	var c_aqua := Color(0.32, 0.78, 0.94)
	var c_aqua_hi := Color(0.68, 0.95, 1.00)
	var c_aqua_deep := Color(0.18, 0.56, 0.80)
	var c_spec := Color(0.96, 1.00, 1.00)
	var c_gold_core := Color(1.00, 0.74, 0.20)
	var c_smile := Color(0.10, 0.28, 0.44)

	var jelly_pivot := Node3D.new()
	root.add_child(jelly_pivot)

	var sj := SplatBuilder.new(301)
	# Plump bell-shaped aqua jelly dome!
	sj.add_ellipsoid(Vector3(0.0, 0.62, 0.0), Vector3(0.72, 0.68, 0.72), 95, 0.17, c_aqua, false, 0.03, c_aqua_hi, 0.55)
	# Wavy ruffled jelly puddle skirt around the bottom (8 scalloped lobes!)
	for i in range(10):
		var a := float(i) / 10.0 * TAU
		var rad := 0.74 + 0.12 * sin(float(i) * 2.5)
		sj.add_ellipsoid(Vector3(cos(a) * rad, 0.14, sin(a) * rad), Vector3(0.24, 0.14, 0.24), 10, 0.13, c_aqua_deep, false, 0.02, c_aqua, 0.2)
	# Glossy white jelly specular highlights + suspended tiny bubbles!
	sj.add_splat(Vector3(-0.34, 1.02, 0.48), 0.16, 0.11, Vector3(-0.4, 0.7, 0.6), c_spec, true)
	sj.add_splat(Vector3(-0.44, 0.82, 0.56), 0.09, 0.08, Vector3(-0.4, 0.4, 0.8), c_spec, true)
	sj.add_splat(Vector3(0.46, 0.44, 0.58), 0.09, 0.09, Vector3(0.5, 0.2, 0.8), c_aqua_hi, true)
	sj.add_splat(Vector3(-0.48, 0.36, 0.54), 0.08, 0.08, Vector3(-0.5, 0.2, 0.8), c_aqua_hi, true)
	# Cute curved happy smile on +Z front!
	for sx: float in [-0.18, -0.09, 0.0, 0.09, 0.18]:
		var sy := 0.84 + sx * sx * 1.4
		sj.add_splat(Vector3(sx, sy, 0.71), 0.055, 0.045, Vector3(0, 0, 1), c_smile)
	sj.build(jelly_pivot, mat, "SlimeJelly")

	# --- ONE SINGLE RADIANT GOLDEN ORB CORE INSIDE THE BELLY (visible cleanly from ALL 360°!) ---
	var core_pivot := Node3D.new()
	core_pivot.position = Vector3(0.0, 0.46, 0.0)
	jelly_pivot.add_child(core_pivot)
	var sc := SplatBuilder.new(302)
	sc.add_splat(Vector3.ZERO, 0.24, 0.24, Vector3.UP, c_gold_core, true, true)
	sc.build(core_pivot, mat, "SlimeGoldenCore")

	# --- BOUNCY CURLED TOP DROPLET TENDRIL ---
	var tendril_pivot := Node3D.new()
	tendril_pivot.position = Vector3(0.0, 1.24, 0.0)
	jelly_pivot.add_child(tendril_pivot)
	var st := SplatBuilder.new(303)
	st.add_curve_ribbon([
		Vector3(0.0, 0.0, 0.0),
		Vector3(0.04, 0.24, 0.02),
		Vector3(0.18, 0.42, 0.06),
		Vector3(0.32, 0.46, 0.08),
	], [0.16, 0.11, 0.10, 0.16], 4, 0.10, c_aqua, c_aqua_hi)
	st.add_splat(Vector3(0.32, 0.48, 0.10), 0.08, 0.08, Vector3.UP, c_spec, true)
	st.build(tendril_pivot, mat, "SlimeTendril")

	enemies.append({
		"type": "zelda_slime",
		"root": root,
		"home": pos_xz,
		"phase": phase,
		"dynamic": is_dynamic,
		"mat": mat,
		"shadow": sh,
		"jelly": jelly_pivot,
		"core": core_pivot,
		"tendril": tendril_pivot,
		"vel_xz": Vector2.ZERO,
		"jump_t": phase,
		"react_timer": 0.0,
	})

# =========================================================================
# 4. MAGICAL FLOATING SCARECROW (Orthographic Turnaround: bphclb.jpg)
# =========================================================================
func _spawn_floating_scarecrow(pos_xz: Vector2, phase: float, is_dynamic := false) -> void:
	var root := Node3D.new()
	root.name = "MagicalScarecrow"
	var y := _sample_ground_y(pos_xz)
	root.position = Vector3(pos_xz.x, y, pos_xz.y)
	add_child(root)

	var mat := _make_splat_mat()
	var sh := _add_contact_shadow(root, 1.25, 1.15)

	var c_coat := Color(0.28, 0.34, 0.44)
	var c_burgundy := Color(0.48, 0.25, 0.28)
	var c_burlap := Color(0.76, 0.62, 0.44)
	var c_hat := Color(0.46, 0.34, 0.24)
	var c_wood := Color(0.44, 0.28, 0.16)
	var c_straw := Color(0.84, 0.68, 0.34)
	var c_gold_glow := Color(1.00, 0.76, 0.22)
	var c_blue_wisp := Color(0.46, 0.88, 1.00)

	var float_pivot := Node3D.new()
	float_pivot.position = Vector3(0.0, 2.05, 0.0)
	root.add_child(float_pivot)

	var cloak := SplatBuilder.new(401)
	cloak.add_cylinder(Vector3(0.0, -0.35, 0.0), Vector3(0.0, -1.25, 0.0), 0.11, 0.08, 6, 5, 0.095, c_wood)
	cloak.add_cylinder(Vector3(0.0, 0.48, 0.0), Vector3(0.0, -0.68, 0.0), 0.34, 0.72, 7, 11, 0.16, c_coat)
	cloak.add_ellipsoid(Vector3(0.28, -0.25, 0.44), Vector3(0.26, 0.30, 0.16), 14, 0.12, c_burgundy)
	cloak.add_ellipsoid(Vector3(-0.34, -0.36, 0.38), Vector3(0.22, 0.24, 0.16), 12, 0.12, c_burlap)
	cloak.add_ellipsoid(Vector3(0.18, -0.30, -0.48), Vector3(0.28, 0.32, 0.18), 14, 0.12, c_burgundy)
	cloak.add_ring(Vector3(0.0, 0.04, 0.0), Vector3.UP, 0.44, 14, 0.095, c_burlap)
	cloak.add_curve_ribbon([Vector3(0.24, 0.02, 0.40), Vector3(0.48, -0.26, 0.38), Vector3(0.64, -0.52, 0.34)], [0.08, 0.07, 0.06], 3, 0.08, c_burlap, c_burlap)
	cloak.add_ellipsoid(Vector3(0.0, 0.30, 0.42), Vector3(0.16, 0.20, 0.10), 14, 0.095, c_gold_glow, true, 0.01)
	for fi in range(6):
		var a := float(fi) / 6.0 * TAU
		cloak.add_curve_ribbon([Vector3(cos(a) * 0.56, -0.58, sin(a) * 0.56), Vector3(cos(a) * 0.72, -0.95, sin(a) * 0.72)], [0.16, 0.06], 3, 0.10, c_coat, c_burgundy)
	cloak.build(float_pivot, mat, "ScarecrowCloak")

	var arms_pivot := Node3D.new()
	arms_pivot.position = Vector3(0.0, 0.46, 0.0)
	float_pivot.add_child(arms_pivot)
	var sa := SplatBuilder.new(402)
	sa.add_cylinder(Vector3(-1.42, 0.0, 0.0), Vector3(1.42, 0.0, 0.0), 0.085, 0.085, 10, 5, 0.085, c_wood)
	for side: float in [-1.0, 1.0]:
		sa.add_cylinder(Vector3(side * 0.35, 0.0, 0.0), Vector3(side * 1.12, -0.04, 0.0), 0.24, 0.28, 5, 8, 0.14, c_coat)
		sa.add_ellipsoid(Vector3(side * 1.24, 0.0, 0.0), Vector3(0.18, 0.14, 0.14), 10, 0.09, c_straw)
	sa.build(arms_pivot, mat, "ScarecrowArms")

	var lantern_pivot := Node3D.new()
	lantern_pivot.position = Vector3(-1.05, -0.22, 0.12)
	arms_pivot.add_child(lantern_pivot)
	var sln := SplatBuilder.new(403)
	sln.add_cylinder(Vector3(0.0, 0.0, 0.0), Vector3(0.0, -0.24, 0.0), 0.05, 0.20, 3, 6, 0.085, c_wood)
	sln.add_ellipsoid(Vector3(0.0, -0.46, 0.0), Vector3(0.18, 0.22, 0.18), 16, 0.11, c_gold_glow, true, 0.01)
	sln.add_ring(Vector3(0.0, -0.68, 0.0), Vector3.UP, 0.18, 8, 0.08, c_wood)
	sln.build(lantern_pivot, mat, "ScarecrowLantern")

	var head_pivot := Node3D.new()
	head_pivot.position = Vector3(0.0, 0.68, 0.0)
	float_pivot.add_child(head_pivot)
	var shd := SplatBuilder.new(404)
	shd.add_ring(Vector3(0.0, 0.0, 0.0), Vector3.UP, 0.32, 10, 0.13, c_burlap)
	shd.add_ellipsoid(Vector3(0.0, 0.36, 0.0), Vector3(0.36, 0.34, 0.34), 48, 0.13, c_burlap, false, 0.02)
	shd.add_splat(Vector3(-0.13, 0.40, 0.35), 0.09, 0.09, Vector3(0, 0, 1), c_gold_glow, true)
	shd.add_splat(Vector3(0.13, 0.40, 0.35), 0.09, 0.09, Vector3(0, 0, 1), c_gold_glow, true)
	for mx: float in [-0.16, -0.08, 0.0, 0.08, 0.16]:
		shd.add_splat(Vector3(mx, 0.24 + mx * mx * 1.2, 0.35), 0.045, 0.045, Vector3(0, 0, 1), c_wood)
	shd.add_ring(Vector3(0.0, 0.62, 0.0), Vector3.UP, 0.56, 16, 0.15, c_hat)
	shd.add_ring(Vector3(0.0, 0.64, 0.0), Vector3.UP, 0.36, 12, 0.14, c_hat)
	shd.add_curve_ribbon([
		Vector3(0.0, 0.68, 0.0),
		Vector3(0.06, 1.02, -0.04),
		Vector3(0.24, 1.28, -0.10),
		Vector3(0.40, 1.22, -0.12),
	], [0.46, 0.34, 0.18, 0.08], 4, 0.14, c_hat, c_hat)
	shd.add_splat(Vector3(-0.34, 0.78, 0.14), 0.10, 0.10, Vector3(-0.5, 0.5, 0.5), c_straw)
	shd.build(head_pivot, mat, "ScarecrowHead")

	var wisps_pivot := Node3D.new()
	float_pivot.add_child(wisps_pivot)
	var sw := SplatBuilder.new(405)
	sw.add_splat(Vector3(0.95, -0.35, 0.52), 0.11, 0.13, Vector3.UP, c_blue_wisp, true)
	sw.add_splat(Vector3(-0.78, -0.82, 0.62), 0.10, 0.12, Vector3.UP, c_blue_wisp, true)
	sw.add_splat(Vector3(0.75, 0.45, -0.45), 0.09, 0.11, Vector3.UP, c_gold_glow, true)
	sw.build(wisps_pivot, mat, "ScarecrowWisps")

	enemies.append({
		"type": "floating_scarecrow",
		"root": root,
		"home": pos_xz,
		"phase": phase,
		"dynamic": is_dynamic,
		"mat": mat,
		"shadow": sh,
		"float_p": float_pivot,
		"head": head_pivot,
		"arms": arms_pivot,
		"lantern": lantern_pivot,
		"wisps": wisps_pivot,
		"react_timer": 0.0,
	})

# =========================================================================
# 5. SEELIE SPIRIT (Orthographic Turnaround: hzipnq.jpg)
# =========================================================================
func _spawn_seelie_spirit(pos_xz: Vector2, phase: float, is_dynamic := false) -> void:
	var root := Node3D.new()
	root.name = "SeelieSpirit"
	var y := _sample_ground_y(pos_xz)
	root.position = Vector3(pos_xz.x, y, pos_xz.y)
	add_child(root)

	var mat := _make_splat_mat()
	var sh := _add_contact_shadow(root, 0.52, 0.52)

	var c_cyan := Color(0.24, 0.72, 0.94)
	var c_cyan_pale := Color(0.62, 0.94, 1.00)
	var c_cyan_deep := Color(0.14, 0.48, 0.76)
	var c_white_core := Color(0.92, 1.00, 1.00)

	var body_pivot := Node3D.new()
	body_pivot.position = Vector3(0.0, 2.25, 0.0)
	body_pivot.scale = Vector3(0.74, 0.74, 0.74) # Graceful fairy spirit scale!
	root.add_child(body_pivot)

	# --- RICH AQUA SPHERICAL BODY + ONE SINGLE RADIANT CENTRAL PEARL CORE! ---
	var sb := SplatBuilder.new(501)
	sb.add_ellipsoid(Vector3(0.0, 0.0, 0.0), Vector3(0.44, 0.44, 0.48), 64, 0.13, c_cyan, false, 0.02, c_cyan_pale, 0.55)
	sb.add_splat(Vector3.ZERO, 0.21, 0.21, Vector3.UP, c_white_core, true, true)
	sb.build(body_pivot, mat, "SeelieOrb")

	# --- TWO SWEEPING RIBBON-LIKE HORNS ---
	var horn_l := Node3D.new()
	horn_l.position = Vector3(-0.22, 0.34, -0.02)
	body_pivot.add_child(horn_l)
	var shl := SplatBuilder.new(502)
	shl.add_curve_ribbon([
		Vector3(0.0, 0.0, 0.0),
		Vector3(-0.18, 0.28, -0.18),
		Vector3(-0.14, 0.56, -0.38),
		Vector3(-0.28, 0.78, -0.52),
	], [0.13, 0.13, 0.09, 0.05], 4, 0.085, c_cyan_deep, c_cyan_pale, false)
	shl.build(horn_l, mat, "SeelieHornL")

	var horn_r := Node3D.new()
	horn_r.position = Vector3(0.22, 0.34, -0.02)
	body_pivot.add_child(horn_r)
	var shr := SplatBuilder.new(503)
	shr.add_curve_ribbon([
		Vector3(0.0, 0.0, 0.0),
		Vector3(0.18, 0.28, -0.18),
		Vector3(0.14, 0.56, -0.38),
		Vector3(0.28, 0.78, -0.52),
	], [0.13, 0.13, 0.09, 0.05], 4, 0.085, c_cyan_deep, c_cyan_pale, false)
	shr.build(horn_r, mat, "SeelieHornR")

	# --- TWO GRACEFUL TRANSLUCENT FIN-WINGS ---
	var fin_l := Node3D.new()
	fin_l.position = Vector3(-0.38, -0.06, -0.06)
	body_pivot.add_child(fin_l)
	var sfl := SplatBuilder.new(504)
	sfl.add_curve_ribbon([
		Vector3(0.0, 0.0, 0.0),
		Vector3(-0.24, -0.18, -0.16),
		Vector3(-0.44, -0.42, -0.26),
	], [0.16, 0.20, 0.09], 4, 0.09, c_cyan_deep, c_cyan_pale, false)
	sfl.build(fin_l, mat, "SeelieFinL")

	var fin_r := Node3D.new()
	fin_r.position = Vector3(0.38, -0.06, -0.06)
	body_pivot.add_child(fin_r)
	var sfr := SplatBuilder.new(505)
	sfr.add_curve_ribbon([
		Vector3(0.0, 0.0, 0.0),
		Vector3(0.24, -0.18, -0.16),
		Vector3(0.44, -0.42, -0.26),
	], [0.16, 0.20, 0.09], 4, 0.09, c_cyan_deep, c_cyan_pale, false)
	sfr.build(fin_r, mat, "SeelieFinR")

	# --- FLOWING 2-SEGMENT MULTI-TENDRIL COMET TAIL + SPIRIT DROPLETS ---
	var tail_mid := Node3D.new()
	tail_mid.position = Vector3(0.0, -0.32, -0.24)
	body_pivot.add_child(tail_mid)
	var stm := SplatBuilder.new(506)
	stm.add_curve_ribbon([Vector3(0.0, 0.0, 0.0), Vector3(0.06, -0.26, -0.36), Vector3(-0.04, -0.46, -0.68)], [0.24, 0.18, 0.12], 4, 0.105, c_cyan, c_cyan_pale)
	stm.build(tail_mid, mat, "SeelieTailMid")

	var tail_tip := Node3D.new()
	tail_tip.position = Vector3(-0.04, -0.46, -0.68)
	tail_mid.add_child(tail_tip)
	var stt := SplatBuilder.new(507)
	stt.add_curve_ribbon([Vector3(0.0, 0.0, 0.0), Vector3(-0.14, -0.24, -0.32), Vector3(0.04, -0.48, -0.56)], [0.12, 0.09, 0.05], 4, 0.08, c_cyan, c_cyan_pale, false)
	stt.add_curve_ribbon([Vector3(0.08, 0.02, 0.0), Vector3(0.24, -0.18, -0.24), Vector3(0.18, -0.38, -0.42)], [0.09, 0.06, 0.04], 3, 0.07, c_cyan_deep, c_cyan_pale, false)
	stt.add_splat(Vector3(-0.22, -0.32, -0.48), 0.06, 0.075, Vector3.UP, c_white_core, true)
	stt.add_splat(Vector3(0.26, -0.28, -0.36), 0.055, 0.07, Vector3.UP, c_white_core, true)
	stt.build(tail_tip, mat, "SeelieTailTip")

	enemies.append({
		"type": "seelie_spirit",
		"root": root,
		"home": pos_xz,
		"phase": phase,
		"dynamic": is_dynamic,
		"mat": mat,
		"shadow": sh,
		"body": body_pivot,
		"horn_l": horn_l,
		"horn_r": horn_r,
		"fin_l": fin_l,
		"fin_r": fin_r,
		"tail_m": tail_mid,
		"tail_t": tail_tip,
		"react_timer": 0.0,
		"spin_ang": 0.0,
	})

# =========================================================================
# PLAYER DASH REACTION (Expressive interactive response from every creature!)
# =========================================================================
func on_hero_dash(world_pos: Vector3) -> void:
	for e in enemies:
		var root: Node3D = e["root"]
		if root.global_position.distance_to(world_pos) < 11.0:
			e["react_timer"] = 1.65

# =========================================================================
# INFINITE BIOME SPAWNER (ONLY THESE 5 CREATURES — ZERO FLOOD!)
# =========================================================================
func update_biome_spawns(player_pos: Vector3) -> void:
	if world_ref == null:
		return
	for i in range(enemies.size() - 1, -1, -1):
		var e: Dictionary = enemies[i]
		if bool(e.get("dynamic", false)):
			var root: Node3D = e["root"]
			if root.global_position.distance_to(player_pos) > 150.0:
				root.queue_free()
				enemies.remove_at(i)

	var dyn_count := 0
	for e in enemies:
		if bool(e.get("dynamic", false)):
			dyn_count += 1
	if dyn_count >= MAX_DYNAMIC_CREATURES:
		return

	var pc := InfiniteWorld.world_to_chunk(player_pos)
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			if dyn_count >= MAX_DYNAMIC_CREATURES:
				return
			var cc := Vector2i(pc.x + dx, pc.y + dz)
			if _spawned_chunks.has(cc):
				continue
			_spawned_chunks[cc] = true
			var h_val := absi(cc.x * 73856093 ^ cc.y * 19349663)
			if (h_val % 100) > 60:
				continue
			var wx := (float(cc.x) + 0.25 + float(h_val % 50) / 100.0) * WorldMath.CHUNK_SIZE
			var wz := (float(cc.y) + 0.25 + float((h_val / 50) % 50) / 100.0) * WorldMath.CHUNK_SIZE
			if (Vector2(wx, wz) - WorldMath.PLAYER_SPAWN_XZ).length() < 46.0:
				continue
			var wy := _sample_ground_y(Vector2(wx, wz))
			if wy < 1.2 or wy > 42.0:
				continue
			var bname := WorldMath.get_biome_name(Vector3(wx, wy, wz))
			var pick := h_val % 3
			if bname == "Ruinas Antigas" or bname == "Planalto dos Penhascos" or bname == "Picos Alpinos":
				if pick < 2:
					_spawn_mech_golem(Vector2(wx, wz), float(h_val % 6), true)
				else:
					_spawn_seelie_spirit(Vector2(wx, wz), float(h_val % 6), true)
			elif bname == "Floresta dos Pinheiros":
				if pick < 2:
					_spawn_floating_scarecrow(Vector2(wx, wz), float(h_val % 6), true)
				else:
					_spawn_fox_witch(Vector2(wx, wz), float(h_val % 6), true)
			elif bname == "Bosque de Betulas":
				if pick < 2:
					_spawn_fox_witch(Vector2(wx, wz), float(h_val % 6), true)
				else:
					_spawn_seelie_spirit(Vector2(wx, wz), float(h_val % 6), true)
			else:
				if pick == 0:
					_spawn_zelda_slime(Vector2(wx, wz), float(h_val % 6), true)
				elif pick == 1:
					_spawn_seelie_spirit(Vector2(wx, wz), float(h_val % 6), true)
				else:
					_spawn_fox_witch(Vector2(wx, wz), float(h_val % 6), true)
			dyn_count += 1

# =========================================================================
# RICH MULTI-STATE PROCEDURAL ANIMATION ENGINE (SUPER LIVELY!)
# =========================================================================
func _process(delta: float) -> void:
	var t := float(Time.get_ticks_msec()) * 0.001
	var hpos := hero_ref.global_position if hero_ref != null else Vector3.ZERO

	for e in enemies:
		var root: Node3D = e["root"]
		if not root.visible:
			continue

		var etype: String = e["type"]
		var phase: float = e["phase"]
		var home: Vector2 = e["home"]
		var rt: float = maxf(0.0, float(e.get("react_timer", 0.0)) - delta)
		e["react_timer"] = rt
		var mat: ShaderMaterial = e["mat"]
		mat.set_shader_parameter("flash_white", clampf((rt - 1.30) * 2.5, 0.0, 0.75))

		var d_hero := root.global_position.distance_to(hpos)

		match etype:
			"mech_golem":
				_anim_mech_golem(e, root, home, phase, t, delta, hpos, d_hero, rt)
			"fox_witch":
				_anim_fox_witch(e, root, home, phase, t, delta, hpos, d_hero, rt)
			"zelda_slime":
				_anim_zelda_slime(e, root, home, phase, t, delta, hpos, d_hero, rt)
			"floating_scarecrow":
				_anim_floating_scarecrow(e, root, home, phase, t, delta, hpos, d_hero, rt)
			"seelie_spirit":
				_anim_seelie_spirit(e, root, home, phase, t, delta, hpos, d_hero, rt)

func _anim_mech_golem(e: Dictionary, root: Node3D, home: Vector2, phase: float, t: float, delta: float, hpos: Vector3, d_hero: float, rt: float) -> void:
	var body: Node3D = e["body"]
	var head: Node3D = e["head"]
	var gear_f: Node3D = e["gear_f"]
	var gear_b: Node3D = e["gear_b"]
	var bell: Node3D = e["bell"]
	var arm_r: Node3D = e["arm_r"]
	var arm_l: Node3D = e["arm_l"]
	var lantern: Node3D = e["lantern"]
	var leg_l: Node3D = e["leg_l"]
	var leg_r: Node3D = e["leg_r"]

	# Continuous meshing clockwork gears!
	var gear_spd := 3.6 if rt > 0.0 else 1.4
	gear_f.rotation.z += delta * gear_spd
	gear_b.rotation.z -= delta * gear_spd * 0.85

	var curious := d_hero < 14.0 and rt <= 0.0
	var moving := not curious and rt <= 0.0

	if moving:
		e["walk_t"] = float(e["walk_t"]) + delta * 0.34
		var wt: float = e["walk_t"]
		var tx := home.x + cos(wt) * 5.5
		var tz := home.y + sin(wt * 0.7) * 4.2
		var dir := Vector2(tx - root.position.x, tz - root.position.z)
		if dir.length() > 0.04:
			var target_yaw := atan2(dir.x, dir.y)
			root.rotation.y = lerp_angle(root.rotation.y, target_yaw, delta * 3.0)
			var step_v := dir.normalized() * minf(dir.length(), 1.9 * delta)
			root.position.x += step_v.x
			root.position.z += step_v.y
		root.position.y = _sample_ground_y(Vector2(root.position.x, root.position.z))

		var stride := sin(t * 3.2 + phase)
		var stomp := absf(cos(t * 3.2 + phase))
		leg_l.rotation.x = stride * 0.42
		leg_r.rotation.x = -stride * 0.42
		arm_r.rotation.x = -stride * 0.34
		arm_l.rotation.x = stride * 0.30
		arm_r.rotation.z = -0.06
		body.position.y = 2.35 + stomp * 0.14
		body.rotation.z = stride * 0.08
		body.rotation.x = 0.06
		head.rotation.y = sin(t * 1.1 + phase) * 0.25
		head.rotation.z = -stride * 0.06
		bell.rotation.z = sin(t * 6.4 + phase) * 0.28
		lantern.rotation.x = -stride * 0.35 + sin(t * 4.0) * 0.14
	elif curious:
		# Pauses to curiously inspect the little Rock Hero & wave its big piston hand!
		var to_h := Vector2(hpos.x - root.position.x, hpos.z - root.position.z)
		root.rotation.y = lerp_angle(root.rotation.y, atan2(to_h.x, to_h.y), delta * 3.5)
		leg_l.rotation.x = lerpf(leg_l.rotation.x, 0.0, delta * 5.0)
		leg_r.rotation.x = lerpf(leg_r.rotation.x, 0.0, delta * 5.0)
		body.position.y = 2.35 + sin(t * 2.4) * 0.06
		body.rotation.z = lerpf(body.rotation.z, 0.0, delta * 4.0)
		body.rotation.x = lerpf(body.rotation.x, 0.10, delta * 3.0)
		head.rotation.y = sin(t * 1.8) * 0.14
		head.rotation.z = 0.22 * sin(t * 1.4) # Cute curious head tilt!
		# Friendly giant mechanical wave!
		arm_r.rotation.x = lerpf(arm_r.rotation.x, -2.15, delta * 4.5)
		arm_r.rotation.z = -0.35 + sin(t * 5.2) * 0.28
		arm_l.rotation.x = lerpf(arm_l.rotation.x, 0.15, delta * 4.0)
		bell.rotation.z = sin(t * 3.0) * 0.10
		lantern.rotation.x = sin(t * 2.6) * 0.18
	else:
		# Startled bell-ring & dramatic heavy ground-thump reaction!
		var p := sin(rt * 9.0)
		body.position.y = 2.35 + absf(sin(rt * 5.0)) * 0.26
		body.rotation.x = -0.18 * sin(rt * 4.0)
		arm_r.rotation.x = -1.6 + sin(rt * 8.0) * 0.9
		arm_r.rotation.z = -0.45
		bell.rotation.z = p * 0.65
		lantern.rotation.x = p * 0.55

func _anim_fox_witch(e: Dictionary, root: Node3D, home: Vector2, phase: float, t: float, delta: float, hpos: Vector3, d_hero: float, rt: float) -> void:
	var body: Node3D = e["body"]
	var head: Node3D = e["head"]
	var ear_l: Node3D = e["ear_l"]
	var ear_r: Node3D = e["ear_r"]
	var tail_b: Node3D = e["tail_b"]
	var tail_t: Node3D = e["tail_t"]
	var arm_l: Node3D = e["arm_l"]
	var arm_r: Node3D = e["arm_r"]
	var broom: Node3D = e["broom"]
	var leg_l: Node3D = e["leg_l"]
	var leg_r: Node3D = e["leg_r"]
	var sh: MeshInstance3D = e["shadow"]

	var excited := d_hero < 11.5 and rt <= 0.0
	var hover_spin := rt > 0.0

	if hover_spin:
		# Magical broom-hover joyful twirl when player dashes near!
		var lift := sin(clampf(rt / 1.65, 0.0, 1.0) * PI) * 1.45
		var gy := _sample_ground_y(Vector2(root.position.x, root.position.z))
		root.position.y = gy + lift
		root.rotation.y += delta * 6.5
		sh.position.y = -lift + 0.06
		body.position.y = 0.96 + sin(t * 10.0) * 0.06
		arm_r.rotation.z = 0.85 + sin(t * 12.0) * 0.25
		arm_l.rotation.x = -0.55
		broom.rotation.x = 0.45
		tail_b.rotation.y = sin(t * 12.0) * 0.55
		tail_t.rotation.y = sin(t * 12.0 - 0.8) * 0.65
	elif excited:
		# Turns toward Rock Hero, hops excitedly & waves with fast fluffy tail wag!
		var gy := _sample_ground_y(Vector2(root.position.x, root.position.z))
		var hop := absf(sin(t * 6.2 + phase)) * 0.26
		root.position.y = gy + hop
		sh.position.y = -hop + 0.06
		var to_h := Vector2(hpos.x - root.position.x, hpos.z - root.position.z)
		root.rotation.y = lerp_angle(root.rotation.y, atan2(to_h.x, to_h.y), delta * 6.0)
		body.position.y = 0.96
		body.rotation.z = sin(t * 6.2 + phase) * 0.08
		head.rotation.z = sin(t * 3.1 + phase) * 0.14
		arm_r.rotation.x = -1.75
		arm_r.rotation.z = 0.35 + sin(t * 11.0) * 0.32 # Cute waving!
		arm_l.rotation.x = -0.20 + sin(t * 6.2) * 0.12
		broom.rotation.z = sin(t * 4.2) * 0.15
		leg_l.rotation.x = sin(t * 6.2 + phase) * 0.22
		leg_r.rotation.x = -sin(t * 6.2 + phase) * 0.22
		tail_b.rotation.y = sin(t * 9.5 + phase) * 0.50
		tail_t.rotation.y = sin(t * 9.5 + phase - 0.8) * 0.58
	else:
		# Cheerful bouncy skip-patrol through the meadow & birch grove!
		e["walk_t"] = float(e["walk_t"]) + delta * 0.68
		var wt: float = e["walk_t"]
		var tx := home.x + cos(wt) * 5.2
		var tz := home.y + sin(wt * 1.3) * 4.4
		var dir := Vector2(tx - root.position.x, tz - root.position.z)
		if dir.length() > 0.05:
			root.rotation.y = lerp_angle(root.rotation.y, atan2(dir.x, dir.y), delta * 5.0)
			var step_v := dir.normalized() * minf(dir.length(), 3.2 * delta)
			root.position.x += step_v.x
			root.position.z += step_v.y
		var gy := _sample_ground_y(Vector2(root.position.x, root.position.z))
		var skip := absf(sin(t * 6.8 + phase))
		root.position.y = gy + skip * 0.24
		sh.position.y = -skip * 0.24 + 0.06

		var sw := sin(t * 6.8 + phase)
		leg_l.rotation.x = sw * 0.55
		leg_r.rotation.x = -sw * 0.55
		arm_r.rotation.x = -sw * 0.45
		arm_r.rotation.z = 0.18
		arm_l.rotation.x = sw * 0.25 - 0.15
		broom.rotation.x = -sw * 0.18
		broom.rotation.z = 0.08
		body.position.y = 0.96
		body.rotation.z = sw * 0.07
		head.rotation.z = -sw * 0.06
		tail_b.rotation.y = sin(t * 5.4 + phase) * 0.38
		tail_t.rotation.y = sin(t * 5.4 + phase - 0.7) * 0.46

	# Cute independent fox ear twitches!
	var flick := pow(maxf(0.0, sin(t * 2.1 + phase * 3.0)), 14.0)
	ear_l.rotation.z = 0.08 + flick * 0.34
	ear_r.rotation.z = -0.08 - pow(maxf(0.0, sin(t * 1.7 + phase * 5.0 + 1.4)), 14.0) * 0.34

func _anim_zelda_slime(e: Dictionary, root: Node3D, home: Vector2, phase: float, t: float, delta: float, hpos: Vector3, d_hero: float, rt: float) -> void:
	var jelly: Node3D = e["jelly"]
	var core: Node3D = e["core"]
	var tendril: Node3D = e["tendril"]
	var sh: MeshInstance3D = e["shadow"]

	# Elastic Zelda ChuChu jump cycle: 0..0.32 wind-up squash, 0.32..0.80 high arc leap, 0.80..1.0 landing jiggle!
	var cycle_speed := 1.45 if rt > 0.0 else (1.05 if d_hero < 12.0 else 0.72)
	e["jump_t"] = fmod(float(e["jump_t"]) + delta * cycle_speed, 1.0)
	var jt: float = e["jump_t"]

	var arc_y := 0.0
	var sx := 1.0
	var sy := 1.0
	var tendril_pitch := 0.0

	if jt < 0.26:
		# Anticipation squash wide & flat before jump!
		var u := sin((jt / 0.26) * PI)
		sx = 1.0 + u * 0.30
		sy = 1.0 - u * 0.34
		tendril_pitch = u * 0.45
	elif jt < 0.76:
		# Elastic upward leap!
		var u := (jt - 0.26) / 0.50
		var jump_h := 2.4 if rt > 0.0 else 1.35
		arc_y = sin(u * PI) * jump_h
		var stretch := sin(u * PI)
		sx = 1.0 - stretch * 0.24
		sy = 1.0 + stretch * 0.36
		tendril_pitch = -cos(u * PI) * 0.65

		# Hop gently toward player if curious, else wander around home meadow
		var target_xz := Vector2(hpos.x, hpos.z) if (d_hero < 13.0 and d_hero > 2.8) else (home + Vector2(cos(t * 0.45 + phase), sin(t * 0.38 + phase)) * 4.5)
		var dir := target_xz - Vector2(root.position.x, root.position.z)
		if dir.length() > 0.15:
			root.rotation.y = lerp_angle(root.rotation.y, atan2(dir.x, dir.y), delta * 6.0)
			var mv := dir.normalized() * (3.4 if rt > 0.0 else 2.4) * delta
			var nx := root.position.x + mv.x
			var nz := root.position.z + mv.y
			if _sample_ground_y(Vector2(nx, nz)) > 0.6:
				root.position.x = nx
				root.position.z = nz
	else:
		# Damped jelly landing wobble!
		var u := (jt - 0.76) / 0.24
		var jiggle := sin(u * TAU * 1.5) * exp(-u * 3.5)
		sx = 1.0 + jiggle * 0.28
		sy = 1.0 - jiggle * 0.26
		tendril_pitch = jiggle * 0.85

	var gy := _sample_ground_y(Vector2(root.position.x, root.position.z))
	root.position.y = gy + arc_y
	sh.position.y = -arc_y + 0.06
	sh.scale = Vector3(2.1 * sx, 1.0, 2.1 * sx) * clampf(1.0 - arc_y * 0.18, 0.5, 1.15)

	jelly.scale = Vector3(sx, sy, sx)
	# Floating golden orb core bobs softly inside belly out of phase!
	core.position.y = 0.48 + sin(t * 4.2 + phase) * 0.08
	var cpulse := 1.0 + sin(t * 5.2 + phase) * 0.10
	core.scale = Vector3(cpulse, cpulse, cpulse)
	# Bouncy top droplet antenna whips & sways!
	tendril.rotation.x = tendril_pitch + sin(t * 5.5 + phase) * 0.16
	tendril.rotation.z = cos(t * 4.0 + phase) * 0.22

func _anim_floating_scarecrow(e: Dictionary, root: Node3D, home: Vector2, phase: float, t: float, delta: float, hpos: Vector3, d_hero: float, rt: float) -> void:
	var float_p: Node3D = e["float_p"]
	var head: Node3D = e["head"]
	var arms: Node3D = e["arms"]
	var lantern: Node3D = e["lantern"]
	var wisps: Node3D = e["wisps"]

	# Hypnotic figure-8 floating patrol (or dramatic vortex swoop when dashed!)
	var orbit_r := 4.8 if rt <= 0.0 else 6.2
	var spd := 0.55 if rt <= 0.0 else 2.2
	var tx := home.x + sin(t * spd + phase) * orbit_r
	var tz := home.y + sin(t * spd * 2.0 + phase) * (orbit_r * 0.55)
	var vx := tx - root.position.x
	var vz := tz - root.position.z
	root.position.x = lerpf(root.position.x, tx, delta * 2.4)
	root.position.z = lerpf(root.position.z, tz, delta * 2.4)
	root.position.y = _sample_ground_y(Vector2(root.position.x, root.position.z))

	# Smoothly face player when near, else face glide direction
	if d_hero < 18.0:
		var to_h := Vector2(hpos.x - root.position.x, hpos.z - root.position.z)
		root.rotation.y = lerp_angle(root.rotation.y, atan2(to_h.x, to_h.y), delta * 3.8)
	elif absf(vx) + absf(vz) > 0.05:
		root.rotation.y = lerp_angle(root.rotation.y, atan2(vx, vz), delta * 2.5)

	var hover := sin(t * 2.4 + phase) * 0.36 + (0.65 if rt > 0.0 else 0.0)
	float_p.position.y = 2.05 + hover
	float_p.rotation.z = sin(t * 1.8 + phase) * 0.14
	float_p.rotation.x = 0.10 + cos(t * 1.5 + phase) * 0.08

	# Eerie curious head tilt & slight jitter look!
	head.rotation.z = sin(t * 1.9 + phase) * 0.24
	head.rotation.y = sin(t * 1.3 + phase) * 0.32
	# Fluttering crossbeam arms & pendulum swinging brass lantern!
	arms.rotation.z = sin(t * 3.1 + phase) * 0.16
	arms.rotation.y = sin(t * 2.2 + phase) * 0.12
	lantern.rotation.z = -float_p.rotation.z - arms.rotation.z + sin(t * 3.8 + phase) * 0.34
	lantern.rotation.x = cos(t * 3.2 + phase) * 0.22
	# Orbiting glowing blue & gold spirit wisps!
	wisps.rotation.y = t * (3.8 if rt > 0.0 else 1.6) + phase
	wisps.position.y = sin(t * 3.5 + phase) * 0.18

func _anim_seelie_spirit(e: Dictionary, root: Node3D, home: Vector2, phase: float, t: float, delta: float, hpos: Vector3, d_hero: float, rt: float) -> void:
	var body: Node3D = e["body"]
	var horn_l: Node3D = e["horn_l"]
	var horn_r: Node3D = e["horn_r"]
	var fin_l: Node3D = e["fin_l"]
	var fin_r: Node3D = e["fin_r"]
	var tail_m: Node3D = e["tail_m"]
	var tail_t: Node3D = e["tail_t"]

	# Sweeping ribbon flight (dances playfully around the player if close!)
	var anchor := Vector2(hpos.x, hpos.z) if d_hero < 12.0 else home
	var rad := 3.6 if d_hero < 12.0 else 6.5
	var spd := 1.45 if (d_hero < 12.0 or rt > 0.0) else 0.72
	var tx := anchor.x + cos(t * spd + phase) * rad
	var tz := anchor.y + sin(t * spd * 1.25 + phase) * rad

	var dx := tx - root.position.x
	var dz := tz - root.position.z
	root.position.x = lerpf(root.position.x, tx, delta * 2.8)
	root.position.z = lerpf(root.position.z, tz, delta * 2.8)
	root.position.y = _sample_ground_y(Vector2(root.position.x, root.position.z))

	if absf(dx) + absf(dz) > 0.03:
		root.rotation.y = lerp_angle(root.rotation.y, atan2(dx, dz), delta * 5.0)

	# Joyful Genshin-Seelie loop-de-loop spin when player dashes or approaches closely!
	if rt > 0.0 or d_hero < 6.0:
		e["spin_ang"] = float(e["spin_ang"]) + delta * 7.2
	else:
		e["spin_ang"] = lerpf(float(e["spin_ang"]), 0.0, delta * 3.0)

	var glide_y := 2.35 + sin(t * 2.8 + phase) * 0.52 + (0.75 if rt > 0.0 else 0.0)
	body.position.y = glide_y
	body.rotation.x = 0.24 + cos(t * 2.8 + phase) * 0.16
	body.rotation.z = sin(t * spd + phase) * 0.30 + float(e["spin_ang"])

	# Rhythmic swimming fin-wings, flowing ribbon horns & 2-segment snaking comet tail!
	var flap := sin(t * 7.4 + phase)
	fin_l.rotation.z = 0.22 + flap * 0.42
	fin_r.rotation.z = -0.22 - flap * 0.42
	horn_l.rotation.x = sin(t * 5.2 + phase) * 0.28
	horn_r.rotation.x = sin(t * 5.2 + phase + 0.5) * 0.28
	tail_m.rotation.y = sin(t * 6.4 + phase) * 0.36
	tail_m.rotation.x = cos(t * 4.4 + phase) * 0.22
	tail_t.rotation.y = sin(t * 6.4 + phase - 1.1) * 0.52
	tail_t.rotation.x = cos(t * 4.4 + phase - 0.9) * 0.30
