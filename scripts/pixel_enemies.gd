class_name PixelEnemies
extends Node3D

# =========================================================================
# TERARIUM v0.12 — 4-VIEW RECONSTRUCTED 3D PIXEL-ART GAUSSIAN SPLAT CREATURES
# ONLY the 5 user-designed turnaround creatures (all legacy creatures deleted):
#   1. Ancient Mechanical Golem  (res://assets/splats/mech_golem.tsplat)
#   2. Chibi Fox Witch           (res://assets/splats/fox_witch.tsplat)
#   3. Zelda-Style Slime         (res://assets/splats/zelda_slime.tsplat)
#   4. Magical Floating Scarecrow(res://assets/splats/floating_scarecrow.tsplat)
#   5. Seelie Spirit             (res://assets/splats/seelie_spirit.tsplat)
# Every creature is carved directly from its 4 orthographic turnaround views
# into rigged per-bone 3D Gaussian Splat clouds + expressive animations!
# =========================================================================

var enemies: Array[Dictionary] = []
var hero_ref: Node3D
var world_ref: InfiniteWorld
var _splat_shader: Shader
var _shadow_mat: ShaderMaterial
var _shadow_quad: PlaneMesh
var _spawned_chunks: Dictionary = {}
const MAX_DYNAMIC_CREATURES := 10
var showcase_freeze := false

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

	# 5. Ancient Mechanical Golems (one overlooking western meadow, one at Ancient Ruins!)
	_spawn_mech_golem(Vector2(-44.0, 43.0), 0.0)
	_spawn_mech_golem(Vector2(-104.0, -24.0), 2.1)

func _make_splat_mat() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _splat_shader
	m.set_shader_parameter("sun_dir", WorldMath.SUN_DIR)
	m.set_shader_parameter("dither_amount", 0.84)
	return m

func _add_contact_shadow(root: Node3D, radius_x: float, radius_z: float) -> MeshInstance3D:
	var sh := MeshInstance3D.new()
	sh.name = "CreatureShadow"
	sh.mesh = _shadow_quad
	sh.material_override = _shadow_mat
	sh.scale = Vector3(radius_x * 2.0, 1.0, radius_z * 2.0)
	sh.position = Vector3(0.0, 0.06, 0.0)
	sh.layers = 1
	sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(sh)
	return sh

func _get_part(parts: Dictionary, key: String, fallback: Node3D) -> Node3D:
	if parts.has(key):
		return parts[key] as Node3D
	return fallback

func _reparent_keep_local(node: Node3D, new_parent: Node3D) -> void:
	if node == null or node == new_parent or node.get_parent() == new_parent:
		return
	var local_p := node.position
	node.get_parent().remove_child(node)
	new_parent.add_child(node)
	node.position = local_p

func _keep_clear_of_hero(root: Node3D, hpos: Vector3, min_dist: float) -> void:
	var dx := root.position.x - hpos.x
	var dz := root.position.z - hpos.z
	var d2 := dx * dx + dz * dz
	if d2 < min_dist * min_dist and d2 > 0.0001:
		var d := sqrt(d2)
		var push := (min_dist - d)
		root.position.x += (dx / d) * push
		root.position.z += (dz / d) * push

# =========================================================================
# 1. ANCIENT MECHANICAL GOLEM (4-view reconstructed from loexo0.jpg)
# =========================================================================
func _spawn_mech_golem(pos_xz: Vector2, phase: float, is_dynamic := false) -> void:
	var root := Node3D.new()
	root.name = "AncientMechGolem"
	root.position = Vector3(pos_xz.x, _sample_ground_y(pos_xz), pos_xz.y)
	add_child(root)

	var mat := _make_splat_mat()
	var sh := _add_contact_shadow(root, 1.55, 1.35)
	var rig := Node3D.new()
	rig.name = "Rig"
	root.add_child(rig)

	var parts := SplatBuilder.load_tsplat("res://assets/splats/mech_golem.tsplat", rig, mat)
	var upper := Node3D.new()
	upper.name = "UpperBody"
	rig.add_child(upper)

	var torso := _get_part(parts, "torso", rig)
	var head := _get_part(parts, "head", upper)
	var bell := _get_part(parts, "bell", upper)
	var arm_heavy := _get_part(parts, "arm_heavy", upper)
	var arm_lantern := _get_part(parts, "arm_lantern", upper)
	var leg_l := _get_part(parts, "leg_l", rig)
	var leg_r := _get_part(parts, "leg_r", rig)

	for p: Node3D in [torso, head, bell, arm_heavy, arm_lantern]:
		_reparent_keep_local(p, upper)

	enemies.append({
		"type": "mech_golem",
		"root": root,
		"home": pos_xz,
		"phase": phase,
		"dynamic": is_dynamic,
		"mat": mat,
		"shadow": sh,
		"upper": upper,
		"torso": torso,
		"head": head,
		"bell": bell,
		"arm_heavy": arm_heavy,
		"arm_lantern": arm_lantern,
		"leg_l": leg_l,
		"leg_r": leg_r,
		"react_timer": 0.0,
		"walk_t": phase,
	})

# =========================================================================
# 2. CHIBI FOX WITCH (4-view reconstructed from dz13n3.jpg)
# =========================================================================
func _spawn_fox_witch(pos_xz: Vector2, phase: float, is_dynamic := false) -> void:
	var root := Node3D.new()
	root.name = "ChibiFoxWitch"
	root.position = Vector3(pos_xz.x, _sample_ground_y(pos_xz), pos_xz.y)
	add_child(root)

	var mat := _make_splat_mat()
	var sh := _add_contact_shadow(root, 0.92, 0.88)
	var rig := Node3D.new()
	rig.name = "Rig"
	root.add_child(rig)

	var parts := SplatBuilder.load_tsplat("res://assets/splats/fox_witch.tsplat", rig, mat)
	var upper := Node3D.new()
	upper.name = "UpperBody"
	rig.add_child(upper)

	var body := _get_part(parts, "body", upper)
	var head := _get_part(parts, "head", upper)
	var ear_l := _get_part(parts, "ear_l", head)
	var ear_r := _get_part(parts, "ear_r", head)
	var tail := _get_part(parts, "tail", upper)
	var broom := _get_part(parts, "broom", upper)
	var leg_l := _get_part(parts, "leg_l", rig)
	var leg_r := _get_part(parts, "leg_r", rig)

	for p: Node3D in [body, head, tail, broom]:
		_reparent_keep_local(p, upper)
	# Parent ears cleanly onto head while preserving world-relative offset!
	for ear: Node3D in [ear_l, ear_r]:
		if ear != head and ear.get_parent() != head:
			var wp := ear.position
			ear.get_parent().remove_child(ear)
			head.add_child(ear)
			ear.position = wp - head.position

	enemies.append({
		"type": "fox_witch",
		"root": root,
		"home": pos_xz,
		"phase": phase,
		"dynamic": is_dynamic,
		"mat": mat,
		"shadow": sh,
		"upper": upper,
		"head": head,
		"ear_l": ear_l,
		"ear_r": ear_r,
		"tail": tail,
		"broom": broom,
		"leg_l": leg_l,
		"leg_r": leg_r,
		"react_timer": 0.0,
		"walk_t": phase,
	})

# =========================================================================
# 3. ZELDA-STYLE SLIME (4-view reconstructed from zgrbjb.jpg)
# =========================================================================
func _spawn_zelda_slime(pos_xz: Vector2, phase: float, is_dynamic := false) -> void:
	var root := Node3D.new()
	root.name = "ZeldaSlime"
	root.position = Vector3(pos_xz.x, _sample_ground_y(pos_xz), pos_xz.y)
	add_child(root)

	var mat := _make_splat_mat()
	var sh := _add_contact_shadow(root, 0.96, 0.96)
	var jelly := Node3D.new()
	jelly.name = "JellyRoot"
	root.add_child(jelly)

	var parts := SplatBuilder.load_tsplat("res://assets/splats/zelda_slime.tsplat", jelly, mat)
	var core := _get_part(parts, "core", jelly)
	var tendril := _get_part(parts, "tendril", jelly)
	var core_base_y := core.position.y

	enemies.append({
		"type": "zelda_slime",
		"root": root,
		"home": pos_xz,
		"phase": phase,
		"dynamic": is_dynamic,
		"mat": mat,
		"shadow": sh,
		"jelly": jelly,
		"core": core,
		"core_base_y": core_base_y,
		"tendril": tendril,
		"react_timer": 0.0,
		"jump_t": fmod(phase * 0.37, 1.0),
	})

# =========================================================================
# 4. MAGICAL FLOATING SCARECROW (4-view reconstructed from bphclb.jpg)
# =========================================================================
func _spawn_floating_scarecrow(pos_xz: Vector2, phase: float, is_dynamic := false) -> void:
	var root := Node3D.new()
	root.name = "FloatingScarecrow"
	root.position = Vector3(pos_xz.x, _sample_ground_y(pos_xz), pos_xz.y)
	add_child(root)

	var mat := _make_splat_mat()
	var sh := _add_contact_shadow(root, 1.05, 0.95)
	var float_p := Node3D.new()
	float_p.name = "FloatRoot"
	float_p.position = Vector3(0.0, 0.52, 0.0)
	root.add_child(float_p)

	var parts := SplatBuilder.load_tsplat("res://assets/splats/floating_scarecrow.tsplat", float_p, mat)
	var head := _get_part(parts, "head", float_p)
	var arms := _get_part(parts, "arms", float_p)
	var lantern := _get_part(parts, "lantern", float_p)

	# Orbiting glowing blue & gold spirit wisps around the levitating scarecrow!
	var wisps := Node3D.new()
	wisps.name = "OrbitWisps"
	wisps.position = Vector3(0.0, 1.65, 0.0)
	float_p.add_child(wisps)
	var sw := SplatBuilder.new(409)
	for wi in range(5):
		var a := float(wi) * TAU / 5.0
		var wr := 1.25 + float(wi % 2) * 0.25
		var wy := -0.45 + float(wi % 3) * 0.42
		var wc := Color(0.55, 0.92, 1.0) if (wi % 2 == 0) else Color(1.0, 0.88, 0.36)
		sw.add_splat(Vector3(cos(a) * wr, wy, sin(a) * wr), 0.10, 0.10, Vector3.UP, wc, true)
	sw.build(wisps, mat, "WispSplats")

	enemies.append({
		"type": "floating_scarecrow",
		"root": root,
		"home": pos_xz,
		"phase": phase,
		"dynamic": is_dynamic,
		"mat": mat,
		"shadow": sh,
		"float_p": float_p,
		"head": head,
		"arms": arms,
		"lantern": lantern,
		"wisps": wisps,
		"react_timer": 0.0,
	})

# =========================================================================
# 5. SEELIE SPIRIT (4-view reconstructed from hzipnq.jpg)
# =========================================================================
func _spawn_seelie_spirit(pos_xz: Vector2, phase: float, is_dynamic := false) -> void:
	var root := Node3D.new()
	root.name = "SeelieSpirit"
	root.position = Vector3(pos_xz.x, _sample_ground_y(pos_xz), pos_xz.y)
	add_child(root)

	var mat := _make_splat_mat()
	var sh := _add_contact_shadow(root, 0.65, 0.65)
	var float_p := Node3D.new()
	float_p.name = "SeelieFloat"
	float_p.position = Vector3(0.0, 1.35, 0.0)
	root.add_child(float_p)

	var parts := SplatBuilder.load_tsplat("res://assets/splats/seelie_spirit.tsplat", float_p, mat)
	var core := _get_part(parts, "core", float_p)
	var horn_l := _get_part(parts, "horn_l", float_p)
	var horn_r := _get_part(parts, "horn_r", float_p)
	var fin_l := _get_part(parts, "fin_l", float_p)
	var fin_r := _get_part(parts, "fin_r", float_p)
	var tail := _get_part(parts, "tail", float_p)

	enemies.append({
		"type": "seelie_spirit",
		"root": root,
		"home": pos_xz,
		"phase": phase,
		"dynamic": is_dynamic,
		"mat": mat,
		"shadow": sh,
		"float_p": float_p,
		"core": core,
		"horn_l": horn_l,
		"horn_r": horn_r,
		"fin_l": fin_l,
		"fin_r": fin_r,
		"tail": tail,
		"react_timer": 0.0,
		"spin_ang": 0.0,
	})

func on_hero_dash(world_pos: Vector3) -> void:
	for e in enemies:
		var root: Node3D = e["root"]
		if root.global_position.distance_to(world_pos) < 11.0:
			e["react_timer"] = 1.65

# =========================================================================
# INFINITE WORLD BIOME-BASED CREATURE SPAWNER (ONLY THE 5 CREATURES!)
# =========================================================================
func update_biome_spawns(hero_pos: Vector3) -> void:
	var pcx := int(floorf(hero_pos.x / 64.0))
	var pcz := int(floorf(hero_pos.z / 64.0))

	var dyn_count := 0
	for i in range(enemies.size() - 1, -1, -1):
		var e: Dictionary = enemies[i]
		if e.get("dynamic", false):
			var r: Node3D = e["root"]
			if r.global_position.distance_to(hero_pos) > 135.0:
				r.queue_free()
				enemies.remove_at(i)
			else:
				dyn_count += 1

	for dz in range(-1, 2):
		for dx in range(-1, 2):
			if dyn_count >= MAX_DYNAMIC_CREATURES:
				return
			var cx := pcx + dx
			var cz := pcz + dz
			var key := Vector2i(cx, cz)
			if _spawned_chunks.has(key):
				continue
			_spawned_chunks[key] = true
			if absf(float(cx * 64) + 22.0) < 48.0 and absf(float(cz * 64) - 42.0) < 48.0:
				continue

			var h_val: int = absi((cx * 73856093) ^ (cz * 19349663))
			if (h_val % 10) > 4:
				continue
			var wx := float(cx) * 64.0 + 18.0 + float(h_val % 28)
			var wz := float(cz) * 64.0 + 18.0 + float((h_val / 7) % 28)
			var wy := _sample_ground_y(Vector2(wx, wz))
			if wy < WorldMath.WATER_Y + 0.8:
				continue

			var bname := WorldMath.get_biome_name(Vector3(wx, wy, wz))
			var pick: int = h_val % 3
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
# EXPRESSIVE MULTI-STATE PROCEDURAL ANIMATION ENGINE!
# =========================================================================
func _process(delta: float) -> void:
	if showcase_freeze:
		return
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
	var upper: Node3D = e["upper"]
	var head: Node3D = e["head"]
	var bell: Node3D = e["bell"]
	var arm_heavy: Node3D = e["arm_heavy"]
	var arm_lantern: Node3D = e["arm_lantern"]
	var leg_l: Node3D = e["leg_l"]
	var leg_r: Node3D = e["leg_r"]

	var curious := d_hero < 13.0 and rt <= 0.0
	var moving := not curious and rt <= 0.0

	if moving:
		e["walk_t"] = float(e["walk_t"]) + delta * 0.34
		var wt: float = e["walk_t"]
		var tx := home.x + cos(wt) * 5.2
		var tz := home.y + sin(wt * 0.7) * 4.0
		var dir := Vector2(tx - root.position.x, tz - root.position.z)
		if dir.length() > 0.04:
			root.rotation.y = lerp_angle(root.rotation.y, atan2(dir.x, dir.y), delta * 3.0)
			var step_v := dir.normalized() * minf(dir.length(), 1.8 * delta)
			root.position.x += step_v.x
			root.position.z += step_v.y
		_keep_clear_of_hero(root, hpos, 3.0)
		root.position.y = _sample_ground_y(Vector2(root.position.x, root.position.z))

		var stride := sin(t * 3.0 + phase)
		var stomp := absf(cos(t * 3.0 + phase))
		leg_l.rotation.x = stride * 0.36
		leg_r.rotation.x = -stride * 0.36
		arm_heavy.rotation.x = -stride * 0.28
		arm_heavy.rotation.z = -0.05 # Slight outward clearance (NEVER clips torso!)
		arm_lantern.rotation.x = stride * 0.26
		arm_lantern.rotation.z = 0.05
		upper.position.y = stomp * 0.11
		upper.rotation.z = stride * 0.05
		upper.rotation.x = 0.04
		head.rotation.y = sin(t * 1.1 + phase) * 0.20
		head.rotation.z = -stride * 0.05
		bell.rotation.z = sin(t * 6.0 + phase) * 0.24
	elif curious:
		# Turns gently toward Rock Hero, tilts lantern head & waves heavy piston arm OUTWARD!
		var to_h := Vector2(hpos.x - root.position.x, hpos.z - root.position.z)
		root.rotation.y = lerp_angle(root.rotation.y, atan2(to_h.x, to_h.y), delta * 3.5)
		_keep_clear_of_hero(root, hpos, 3.0)
		root.position.y = _sample_ground_y(Vector2(root.position.x, root.position.z))
		leg_l.rotation.x = lerpf(leg_l.rotation.x, 0.0, delta * 5.0)
		leg_r.rotation.x = lerpf(leg_r.rotation.x, 0.0, delta * 5.0)
		upper.position.y = sin(t * 2.2) * 0.05
		upper.rotation.z = lerpf(upper.rotation.z, 0.0, delta * 4.0)
		upper.rotation.x = lerpf(upper.rotation.x, 0.06, delta * 3.0)
		head.rotation.y = sin(t * 1.6) * 0.14
		head.rotation.z = 0.16 * sin(t * 1.3)
		# arm_heavy is at -X hanging down (-Y): negative rotation.z swings strictly OUTWARD (-X)!
		arm_heavy.rotation.x = lerpf(arm_heavy.rotation.x, -1.65, delta * 4.2)
		arm_heavy.rotation.z = -0.32 + sin(t * 4.8) * 0.18
		arm_lantern.rotation.x = lerpf(arm_lantern.rotation.x, -0.18 + sin(t * 2.4) * 0.10, delta * 4.0)
		arm_lantern.rotation.z = 0.08
		bell.rotation.z = sin(t * 3.2) * 0.10
	else:
		var p := sin(rt * 9.0)
		upper.position.y = absf(sin(rt * 5.0)) * 0.22
		upper.rotation.x = -0.12 * sin(rt * 4.0)
		arm_heavy.rotation.x = -1.2 + sin(rt * 8.0) * 0.65
		arm_heavy.rotation.z = -0.38
		arm_lantern.rotation.x = -0.4 + p * 0.35
		arm_lantern.rotation.z = 0.22
		bell.rotation.z = p * 0.55

func _anim_fox_witch(e: Dictionary, root: Node3D, home: Vector2, phase: float, t: float, delta: float, hpos: Vector3, d_hero: float, rt: float) -> void:
	var upper: Node3D = e["upper"]
	var head: Node3D = e["head"]
	var ear_l: Node3D = e["ear_l"]
	var ear_r: Node3D = e["ear_r"]
	var tail: Node3D = e["tail"]
	var broom: Node3D = e["broom"]
	var leg_l: Node3D = e["leg_l"]
	var leg_r: Node3D = e["leg_r"]
	var sh: MeshInstance3D = e["shadow"]

	var excited := d_hero < 10.5 and rt <= 0.0
	var hover_spin := rt > 0.0

	if hover_spin:
		var lift := sin(clampf(rt / 1.65, 0.0, 1.0) * PI) * 1.35
		var gy := _sample_ground_y(Vector2(root.position.x, root.position.z))
		root.position.y = gy + lift
		root.rotation.y += delta * 6.2
		sh.position.y = -lift + 0.06
		upper.position.y = sin(t * 9.0) * 0.05
		broom.rotation.x = 0.32
		broom.rotation.z = 0.14
		tail.rotation.y = sin(t * 11.0) * 0.45
	elif excited:
		_keep_clear_of_hero(root, hpos, 2.5)
		var gy := _sample_ground_y(Vector2(root.position.x, root.position.z))
		var hop := absf(sin(t * 6.0 + phase)) * 0.22
		root.position.y = gy + hop
		sh.position.y = -hop + 0.06
		var to_h := Vector2(hpos.x - root.position.x, hpos.z - root.position.z)
		root.rotation.y = lerp_angle(root.rotation.y, atan2(to_h.x, to_h.y), delta * 6.0)
		upper.position.y = 0.0
		upper.rotation.z = sin(t * 6.0 + phase) * 0.06
		head.rotation.z = sin(t * 3.0 + phase) * 0.12
		broom.rotation.z = 0.06 + sin(t * 5.2) * 0.16
		broom.rotation.x = -0.15 + cos(t * 5.2) * 0.10
		leg_l.rotation.x = sin(t * 6.0 + phase) * 0.22
		leg_r.rotation.x = -sin(t * 6.0 + phase) * 0.22
		tail.rotation.y = sin(t * 9.0 + phase) * 0.45
	else:
		e["walk_t"] = float(e["walk_t"]) + delta * 0.65
		var wt: float = e["walk_t"]
		var tx := home.x + cos(wt) * 4.8
		var tz := home.y + sin(wt * 1.3) * 4.2
		var dir := Vector2(tx - root.position.x, tz - root.position.z)
		if dir.length() > 0.05:
			root.rotation.y = lerp_angle(root.rotation.y, atan2(dir.x, dir.y), delta * 5.0)
			var step_v := dir.normalized() * minf(dir.length(), 3.0 * delta)
			root.position.x += step_v.x
			root.position.z += step_v.y
		_keep_clear_of_hero(root, hpos, 2.5)
		var gy := _sample_ground_y(Vector2(root.position.x, root.position.z))
		var skip := absf(sin(t * 6.6 + phase))
		root.position.y = gy + skip * 0.20
		sh.position.y = -skip * 0.20 + 0.06

		var sw := sin(t * 6.6 + phase)
		leg_l.rotation.x = sw * 0.48
		leg_r.rotation.x = -sw * 0.48
		broom.rotation.x = -sw * 0.16
		broom.rotation.z = 0.05 + sw * 0.06
		upper.position.y = 0.0
		upper.rotation.z = sw * 0.05
		head.rotation.z = -sw * 0.05
		tail.rotation.y = sin(t * 5.2 + phase) * 0.34

	# Cute independent fox ear twitches!
	var flick_l := pow(maxf(0.0, sin(t * 2.1 + phase * 3.0)), 14.0)
	var flick_r := pow(maxf(0.0, sin(t * 1.7 + phase * 5.0 + 1.4)), 14.0)
	ear_l.rotation.z = flick_l * 0.28
	ear_r.rotation.z = -flick_r * 0.28

func _anim_zelda_slime(e: Dictionary, root: Node3D, home: Vector2, phase: float, t: float, delta: float, hpos: Vector3, d_hero: float, rt: float) -> void:
	var jelly: Node3D = e["jelly"]
	var core: Node3D = e["core"]
	var core_base_y: float = e["core_base_y"]
	var tendril: Node3D = e["tendril"]
	var sh: MeshInstance3D = e["shadow"]

	var cycle_speed := 1.40 if rt > 0.0 else (1.00 if d_hero < 11.5 else 0.70)
	e["jump_t"] = fmod(float(e["jump_t"]) + delta * cycle_speed, 1.0)
	var jt: float = e["jump_t"]

	var arc_y := 0.0
	var sx := 1.0
	var sy := 1.0
	var tendril_pitch := 0.0

	if jt < 0.26:
		var u := sin((jt / 0.26) * PI)
		sx = 1.0 + u * 0.26
		sy = 1.0 - u * 0.30
		tendril_pitch = u * 0.40
	elif jt < 0.76:
		var u := (jt - 0.26) / 0.50
		var jump_h := 2.2 if rt > 0.0 else 1.25
		arc_y = sin(u * PI) * jump_h
		var stretch := sin(u * PI)
		sx = 1.0 - stretch * 0.20
		sy = 1.0 + stretch * 0.30
		tendril_pitch = -cos(u * PI) * 0.58

		var target_xz := Vector2(hpos.x, hpos.z) if (d_hero < 12.0 and d_hero > 3.2) else (home + Vector2(cos(t * 0.45 + phase), sin(t * 0.38 + phase)) * 4.2)
		var dir := target_xz - Vector2(root.position.x, root.position.z)
		if dir.length() > 0.15:
			root.rotation.y = lerp_angle(root.rotation.y, atan2(dir.x, dir.y), delta * 6.0)
			var mv := dir.normalized() * (3.2 if rt > 0.0 else 2.2) * delta
			var nx := root.position.x + mv.x
			var nz := root.position.z + mv.y
			if _sample_ground_y(Vector2(nx, nz)) > 0.6:
				root.position.x = nx
				root.position.z = nz
		_keep_clear_of_hero(root, hpos, 2.4)
	else:
		var u := (jt - 0.76) / 0.24
		var jiggle := sin(u * TAU * 1.5) * exp(-u * 3.5)
		sx = 1.0 + jiggle * 0.24
		sy = 1.0 - jiggle * 0.22
		tendril_pitch = jiggle * 0.75

	var gy := _sample_ground_y(Vector2(root.position.x, root.position.z))
	root.position.y = gy + arc_y
	sh.position.y = -arc_y + 0.06
	sh.scale = Vector3(1.92 * sx, 1.0, 1.92 * sx) * clampf(1.0 - arc_y * 0.18, 0.5, 1.15)

	jelly.scale = Vector3(sx, sy, sx)
	core.position.y = core_base_y + sin(t * 4.2 + phase) * 0.06
	var cpulse := 1.0 + sin(t * 5.2 + phase) * 0.08
	core.scale = Vector3(cpulse, cpulse, cpulse)
	tendril.rotation.x = tendril_pitch + sin(t * 5.5 + phase) * 0.14
	tendril.rotation.z = cos(t * 4.0 + phase) * 0.20

func _anim_floating_scarecrow(e: Dictionary, root: Node3D, home: Vector2, phase: float, t: float, delta: float, hpos: Vector3, d_hero: float, rt: float) -> void:
	var float_p: Node3D = e["float_p"]
	var head: Node3D = e["head"]
	var arms: Node3D = e["arms"]
	var lantern: Node3D = e["lantern"]
	var wisps: Node3D = e["wisps"]

	var orbit_r := 4.6 if rt <= 0.0 else 6.0
	var spd := 0.52 if rt <= 0.0 else 2.0
	var tx := home.x + sin(t * spd + phase) * orbit_r
	var tz := home.y + sin(t * spd * 2.0 + phase) * (orbit_r * 0.55)
	var vx := tx - root.position.x
	var vz := tz - root.position.z
	root.position.x = lerpf(root.position.x, tx, delta * 2.2)
	root.position.z = lerpf(root.position.z, tz, delta * 2.2)
	_keep_clear_of_hero(root, hpos, 2.8)
	root.position.y = _sample_ground_y(Vector2(root.position.x, root.position.z))

	if d_hero < 18.0:
		var to_h := Vector2(hpos.x - root.position.x, hpos.z - root.position.z)
		root.rotation.y = lerp_angle(root.rotation.y, atan2(to_h.x, to_h.y), delta * 3.8)
	elif absf(vx) + absf(vz) > 0.05:
		root.rotation.y = lerp_angle(root.rotation.y, atan2(vx, vz), delta * 2.5)

	var hover := sin(t * 2.3 + phase) * 0.32 + (0.60 if rt > 0.0 else 0.0)
	float_p.position.y = 0.52 + hover
	float_p.rotation.z = sin(t * 1.8 + phase) * 0.10
	float_p.rotation.x = 0.06 + cos(t * 1.5 + phase) * 0.06

	head.rotation.z = sin(t * 1.9 + phase) * 0.20
	head.rotation.y = sin(t * 1.3 + phase) * 0.26
	arms.rotation.z = sin(t * 3.0 + phase) * 0.12
	arms.rotation.y = sin(t * 2.2 + phase) * 0.10
	lantern.rotation.z = -float_p.rotation.z + sin(t * 3.8 + phase) * 0.30
	lantern.rotation.x = cos(t * 3.2 + phase) * 0.20
	wisps.rotation.y = t * (3.6 if rt > 0.0 else 1.5) + phase
	wisps.position.y = 1.65 + sin(t * 3.5 + phase) * 0.16

func _anim_seelie_spirit(e: Dictionary, root: Node3D, home: Vector2, phase: float, t: float, delta: float, hpos: Vector3, d_hero: float, rt: float) -> void:
	var float_p: Node3D = e["float_p"]
	var core: Node3D = e["core"]
	var horn_l: Node3D = e["horn_l"]
	var horn_r: Node3D = e["horn_r"]
	var fin_l: Node3D = e["fin_l"]
	var fin_r: Node3D = e["fin_r"]
	var tail: Node3D = e["tail"]

	var anchor := Vector2(hpos.x, hpos.z) if d_hero < 12.0 else home
	var rad := 3.6 if d_hero < 12.0 else 6.2
	var spd := 1.40 if (d_hero < 12.0 or rt > 0.0) else 0.72
	var tx := anchor.x + cos(t * spd + phase) * rad
	var tz := anchor.y + sin(t * spd * 1.25 + phase) * rad

	var dx := tx - root.position.x
	var dz := tz - root.position.z
	root.position.x = lerpf(root.position.x, tx, delta * 2.6)
	root.position.z = lerpf(root.position.z, tz, delta * 2.6)
	_keep_clear_of_hero(root, hpos, 2.4)
	root.position.y = _sample_ground_y(Vector2(root.position.x, root.position.z))

	if absf(dx) + absf(dz) > 0.03:
		root.rotation.y = lerp_angle(root.rotation.y, atan2(dx, dz), delta * 5.0)

	if rt > 0.0 or d_hero < 5.5:
		e["spin_ang"] = float(e["spin_ang"]) + delta * 6.8
	else:
		e["spin_ang"] = lerpf(float(e["spin_ang"]), 0.0, delta * 3.0)

	float_p.position.y = 1.45 + sin(t * 2.8 + phase) * 0.45 + (0.65 if rt > 0.0 else 0.0)
	float_p.rotation.x = 0.16 + cos(t * 2.8 + phase) * 0.14
	float_p.rotation.z = sin(t * spd + phase) * 0.24 + float(e["spin_ang"])

	var cp := 1.0 + sin(t * 5.5 + phase) * 0.10
	core.scale = Vector3(cp, cp, cp)
	var flap := sin(t * 7.2 + phase)
	fin_l.rotation.z = flap * 0.36
	fin_r.rotation.z = -flap * 0.36
	horn_l.rotation.x = sin(t * 5.0 + phase) * 0.24
	horn_r.rotation.x = sin(t * 5.0 + phase + 0.5) * 0.24
	tail.rotation.y = sin(t * 6.2 + phase) * 0.38
	tail.rotation.x = cos(t * 4.2 + phase) * 0.22
