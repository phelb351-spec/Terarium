class_name PixelEnemies
extends Node3D

# =========================================================================
# TERARIUM — LIVING 3D PIXEL-ART CREATURES (CALIBRATED SCALES + TRUE AI!)
# - Fox Witch preserved 100% in project (fox_witch.tmesh + code), spawn disabled
#   via ENABLE_FOX_WITCH_SPAWN = false!
# - Every mob calibrated to realistic scale vs 1.0m Hytale blocks & 0.94m hero!
# - ZERO silly "waving hi" idle animations — authentic living behavior:
#   * Blue Birds & Owls PERCH ON REAL TREE BRANCHES, launch into 3D parabolic
#     flight, glide/flap across meadows, land to peck seeds & hop-walk!
#   * Cows graze deeply, wander meadows avoiding water/trunks & rest chewing!
#   * Foxes sniff trails, trot & perform agile grass dive-pounces!
#   * Mushroom Sprites scurry & tuck under their cap hiding when approached!
#   * Crystal Crabs scuttle SIDEWAYS on sandy shores & raise defensive claws!
#   * Ancient Mech Golems patrol heavily & scan with lantern (stoic guardian)!
#   * Scarecrows hover eerily still in wind & haunt-drift along treelines!
# =========================================================================

signal enemy_attack_hit(raw_dmg: int, reason: String, push_dir: Vector3, slow_dur: float)
signal enemy_projectile_fired(kind: String, origin: Vector3, dir: Vector3, dmg: int, speed: float, col: Color)

const ENABLE_FOX_WITCH_SPAWN := false
const MAX_DYNAMIC_CREATURES := 12
const NOCTURNAL_TYPES := ["retro_zombie", "skeleton_crossbow", "floating_scarecrow", "cave_spider"]
const CITADEL_TYPES := ["demogu_sentry", "demogu_skulker", "demogu_screecher"]

const MOB_SCALES := {
	"cute_bird": 0.48,
	"retro_owl": 0.48,
	"mushroom_sprite": 0.50,
	"retro_fox": 0.58,
	"zelda_slime": 0.56,
	"crystal_crab": 0.56,
	"seelie_spirit": 0.54,
	"zelda_cow": 0.74,
	"fox_witch": 0.78,
	"retro_zombie": 0.82,
	"skeleton_crossbow": 0.76,
	"floating_scarecrow": 0.72,
	"mech_golem": 0.80,
	"cave_spider": 0.68,
	"demogu_sentry": 0.84,
	"demogu_skulker": 0.74,
	"demogu_screecher": 0.78,
}

var enemies: Array[Dictionary] = []
var hero_ref: Node3D
var world_ref: Node
var day_night_ref: Node
var _splat_shader: Shader
var _mesh_shader: Shader
var _shadow_mat: ShaderMaterial
var _shadow_quad: PlaneMesh
var _spawned_chunks: Dictionary = {}
var _cached_campfires: Array[Vector3] = []
var _campfire_cache_t := 99.0
var _was_night := false
var showcase_freeze := false

func on_sound_event(world_pos: Vector3, radius := 18.0) -> void:
	for e in enemies:
		if String(e.get("type", "")) == "demogu_screecher":
			var r: Node3D = e.get("root") as Node3D
			if r != null and is_instance_valid(r) and r.visible and r.global_position.distance_to(world_pos) <= radius:
				e["heard_pos"] = world_pos
				e["alert_t"] = 5.5

func _is_night_now() -> bool:
	var dn: Node = day_night_ref
	if dn == null and get_parent() != null:
		dn = get_parent().get_node_or_null("DayNightCycle")
		day_night_ref = dn
	if dn != null and dn.has_method("is_night"):
		return bool(dn.call("is_night"))
	return false

func is_nocturnal_type(etype: String) -> bool:
	return etype in NOCTURNAL_TYPES

func mark_defeated(target_root: Node3D) -> void:
	for e in enemies:
		if e.get("root") == target_root:
			e["dead"] = true
			if is_instance_valid(target_root):
				target_root.visible = false
			return

func count_visible_nocturnal() -> int:
	var cnt := 0
	for e in enemies:
		if is_nocturnal_type(String(e.get("type", ""))):
			var r: Node3D = e.get("root") as Node3D
			if r != null and is_instance_valid(r) and r.visible:
				cnt += 1
	return cnt

func has_visible_nearby(cam: Camera3D, max_dist := 52.0) -> bool:
	if cam == null:
		return not enemies.is_empty()
	var cpos := cam.global_position
	var cfwd := -cam.global_basis.z
	cfwd.y = 0.0
	if cfwd.length_squared() > 0.001:
		cfwd = cfwd.normalized()
	var max_d2 := max_dist * max_dist
	for e in enemies:
		var r: Node3D = e.get("root") as Node3D
		if r == null or not is_instance_valid(r) or not r.visible:
			continue
		var diff := r.global_position - cpos
		var flat := Vector3(diff.x, 0.0, diff.z)
		var d2 := flat.length_squared()
		if d2 > max_d2:
			continue
		if d2 < 81.0: # Always render within 9m regardless of angle
			return true
		if (flat / sqrt(d2)).dot(cfwd) > 0.08:
			return true
	return false

func _is_near_campfire(pos_xz: Vector2, min_dist := 9.5) -> bool:
	var md2 := min_dist * min_dist
	for cp in _cached_campfires:
		var dx := pos_xz.x - cp.x
		var dz := pos_xz.y - cp.z
		if dx * dx + dz * dz < md2:
			return true
	return false

func _sea_level() -> float:
	return float(WorldGenContext.SEA_LEVEL)

func _sample_ground_y(pos: Vector2) -> float:
	if world_ref != null and world_ref.has_method("sample_height_fast"):
		return float(world_ref.call("sample_height_fast", pos.x, pos.y))
	return WorldMath.get_height(pos.x, pos.y)

func _is_clear_of_trunks(pos: Vector2, min_dist := 2.6) -> bool:
	if world_ref != null and world_ref.has_method("is_near_tree_trunk"):
		return not bool(world_ref.call("is_near_tree_trunk", pos, min_dist))
	return true

func _get_tree_perches(pos: Vector3, max_dist := 34.0) -> Array[Vector3]:
	if world_ref != null and world_ref.has_method("get_nearby_tree_perches"):
		return world_ref.call("get_nearby_tree_perches", pos, max_dist) as Array[Vector3]
	return []

func _find_clear_ground_pos(pref_xz: Vector2, allow_sand := true) -> Vector2:
	# Spiral search around preferred point to guarantee dry, flat ground clear of tree trunks!
	var sea := _sea_level()
	for rad in [0.0, 2.5, 5.0, 8.0, 12.0]:
		var steps := 1 if rad < 0.1 else 8
		for i in range(steps):
			var a := float(i) * (TAU / float(steps))
			var cand := pref_xz + Vector2(cos(a) * rad, sin(a) * rad)
			var y := _sample_ground_y(cand)
			var min_y := sea + (0.2 if allow_sand else 1.2)
			if y < min_y:
				continue
			if not _is_clear_of_trunks(cand, 2.7):
				continue
			var hl := _sample_ground_y(cand + Vector2(-1.2, 0.0))
			var hr := _sample_ground_y(cand + Vector2( 1.2, 0.0))
			var hn := _sample_ground_y(cand + Vector2( 0.0,-1.2))
			var hs := _sample_ground_y(cand + Vector2( 0.0, 1.2))
			if absf(hl - hr) + absf(hn - hs) <= 2.4:
				return cand
	return pref_xz

func build_all(hero: Node3D, world: Node = null) -> void:
	hero_ref = hero
	world_ref = world
	_splat_shader = load("res://shaders/pixel_splat.gdshader")
	_mesh_shader = load("res://shaders/pixel_mesh.gdshader")
	_shadow_mat = ShaderMaterial.new()
	_shadow_mat.shader = load("res://shaders/ground_shadow.gdshader")
	_shadow_mat.set_shader_parameter("shadow_color", Color(0.08, 0.20, 0.24, 0.42))
	_shadow_quad = PlaneMesh.new()
	_shadow_quad.size = Vector2(1.0, 1.0)

	# --- NATURAL HABITAT SPAWNS (Hytale-style ecological zoning!) ---
	# Cozy Zone 1 Starter Meadow: friendly wildlife & spirits right outside camp!
	_spawn_cute_bird(_find_clear_ground_pos(Vector2(-15.5, 51.0), true), 0.4, false, false)
	_spawn_cute_bird(_find_clear_ground_pos(Vector2(-24.5, 45.0), false), 2.1, false, true) # Starts perched on a tree branch!
	_spawn_seelie_spirit(_find_clear_ground_pos(Vector2(-16.0, 46.5), false), 0.7)
	_spawn_zelda_cow(_find_clear_ground_pos(Vector2(-27.0, 52.0), false), 1.4)
	_spawn_retro_fox(_find_clear_ground_pos(Vector2(-24.0, 39.5), false), 2.0)
	_spawn_mushroom_sprite(_find_clear_ground_pos(Vector2(-20.0, 42.5), false), 2.8)
	_spawn_retro_owl(_find_clear_ground_pos(Vector2(-32.0, 48.0), false), 1.2, false) # Woodland perch!

	# Outer meadow / shoreline hazards (never camping on the player's doorstep!)
	_spawn_zelda_slime(_find_clear_ground_pos(Vector2(-30.0, 37.0), true), 0.3)
	_spawn_crystal_crab(_find_clear_ground_pos(Vector2(-13.5, 32.5), true), 1.1)

	# Fox Witch natural spawn disabled per user request (asset & code preserved!)
	if ENABLE_FOX_WITCH_SPAWN:
		_spawn_fox_witch(_find_clear_ground_pos(Vector2(-23.5, 49.0), false), 0.4)

	# Nocturnal undead & forest-edge cave spider (HIDDEN in broad sunlight — emerge at nightfall away from campfires!)
	_spawn_floating_scarecrow(_find_clear_ground_pos(Vector2(-48.0, 28.0), false), 0.8)
	_spawn_retro_zombie(_find_clear_ground_pos(Vector2(-58.0, 24.0), false), 0.5)
	_spawn_skeleton_crossbow(_find_clear_ground_pos(Vector2(-64.0, 38.0), false), 1.6)
	var sp_p := _find_clear_ground_pos(Vector2(-54.0, 44.0), false)
	spawn_cave_spider_at(Vector3(sp_p.x, _sample_ground_y(sp_p), sp_p.y), false, 0.9)
	# Ancient Ruins Guardian (distant, dormant until approached!)
	_spawn_mech_golem(_find_clear_ground_pos(Vector2(-74.0, 18.0), false), 0.0)

	# Immediately enforce daytime visibility rules on boot (zero surface undead/spiders in daylight!)
	var night_now := _is_night_now()
	_was_night = night_now
	for e in enemies:
		if is_nocturnal_type(String(e.get("type", ""))) and not bool(e.get("underground", false)):
			(e["root"] as Node3D).visible = night_now

func _make_splat_mat() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _splat_shader
	m.set_shader_parameter("sun_dir", WorldMath.SUN_DIR)
	m.set_shader_parameter("dither_amount", 0.92)
	m.set_shader_parameter("art_pixel_scale", 2.0)
	m.set_shader_parameter("palette_steps", 6.0)
	return m

func _make_mesh_mat() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _mesh_shader
	m.set_shader_parameter("sun_dir", WorldMath.SUN_DIR)
	m.set_shader_parameter("dither_amount", 0.86)
	m.set_shader_parameter("art_pixel_scale", 2.0)
	m.set_shader_parameter("palette_steps", 6.0)
	return m

func _load_rig(cid: String, rig: Node3D) -> Dictionary:
	var mesh_path := "res://assets/meshes/" + cid + ".tmesh"
	if FileAccess.file_exists(mesh_path):
		var m := _make_mesh_mat()
		return {"mat": m, "parts": SplatBuilder.load_tmesh(mesh_path, rig, m)}
	var sm := _make_splat_mat()
	return {"mat": sm, "parts": SplatBuilder.load_tsplat("res://assets/splats/" + cid + ".tsplat", rig, sm)}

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

func _attach_child_bone(child: Node3D, new_parent: Node3D) -> void:
	if child == null or new_parent == null or child == new_parent or child.get_parent() == new_parent:
		return
	var child_pos := child.position
	var parent_pos := new_parent.position
	child.get_parent().remove_child(child)
	new_parent.add_child(child)
	child.position = child_pos - parent_pos

func _reparent_under_zero_group(node: Node3D, group_node: Node3D) -> void:
	if node == null or group_node == null or node == group_node or node.get_parent() == group_node:
		return
	var local_p := node.position
	node.get_parent().remove_child(node)
	group_node.add_child(node)
	node.position = local_p

func _keep_clear_of_hero(root: Node3D, hpos: Vector3, min_dist: float) -> void:
	# Tight physical body-contact separation ONLY (never a 2-3m invisible forcefield!)
	var eff_dist := clampf(min_dist, 0.72, 1.18)
	var dx := root.position.x - hpos.x
	var dz := root.position.z - hpos.z
	var d2 := dx * dx + dz * dz
	if d2 < eff_dist * eff_dist and d2 > 0.0001:
		var d := sqrt(d2)
		var push := (eff_dist - d) * 0.42
		root.position.x += (dx / d) * push
		root.position.z += (dz / d) * push

func _try_step_ground(root: Node3D, delta_xz: Vector2) -> bool:
	var nx := root.position.x + delta_xz.x
	var nz := root.position.z + delta_xz.y
	var next_p := Vector2(nx, nz)
	var cur_y := _sample_ground_y(Vector2(root.position.x, root.position.z))
	var next_y := _sample_ground_y(next_p)
	if next_y < _sea_level() + 0.15:
		return false
	if absf(next_y - cur_y) > 1.35:
		return false
	if not _is_clear_of_trunks(next_p, 1.55):
		return false
	root.position.x = nx
	root.position.z = nz
	return true

func _try_step_underground(root: Node3D, delta_xz: Vector2, avoid_lava := true) -> bool:
	var nx := root.position.x + delta_xz.x
	var nz := root.position.z + delta_xz.y
	if world_ref != null and world_ref.has_method("get_voxel_world"):
		var ix := floori(nx); var iy := floori(root.position.y); var iz := floori(nz)
		var v_body := int(world_ref.call("get_voxel_world", ix, iy + 1, iz))
		var v_foot := int(world_ref.call("get_voxel_world", ix, iy, iz))
		var v_below := int(world_ref.call("get_voxel_world", ix, iy - 1, iz))
		if VoxelIds.is_solid(v_body) or VoxelIds.is_solid(v_foot):
			return false
		if avoid_lava and (v_foot == VoxelIds.LAVA or v_below == VoxelIds.LAVA):
			return false
		if not VoxelIds.is_solid(v_below):
			return false
	root.position.x = nx
	root.position.z = nz
	return true

func _pick_wander_target(home: Vector2, radius: float, seed_f: float) -> Vector2:
	for k in range(6):
		var a := fmod(seed_f * 1.71 + float(k) * 1.15, TAU)
		var r := radius * (0.45 + 0.55 * fmod(absf(sin(seed_f * 3.1 + float(k) * 2.3)), 1.0))
		var cand := home + Vector2(cos(a) * r, sin(a) * r)
		if _sample_ground_y(cand) >= _sea_level() + 0.3 and _is_clear_of_trunks(cand, 2.1):
			return cand
	return home

# =========================================================================
# 1. ANCIENT MECHANICAL GOLEM (Stoic 3.0m guardian — NO waving hi!)
# =========================================================================
func _spawn_mech_golem(pos_xz: Vector2, phase: float, is_dynamic := false) -> void:
	var sc: float = MOB_SCALES["mech_golem"]
	var root := Node3D.new()
	root.name = "AncientMechGolem"
	root.position = Vector3(pos_xz.x, _sample_ground_y(pos_xz), pos_xz.y)
	add_child(root)

	var mat := _make_splat_mat()
	var sh := _add_contact_shadow(root, 1.35 * sc, 1.20 * sc)
	var rig := Node3D.new()
	rig.scale = Vector3.ONE * sc
	root.add_child(rig)
	var parts := SplatBuilder.load_tsplat("res://assets/splats/mech_golem.tsplat", rig, mat)
	var upper := Node3D.new()
	rig.add_child(upper)

	var torso := _get_part(parts, "torso", rig)
	var gear_f := _get_part(parts, "gear_f", upper)
	var gear_b := _get_part(parts, "gear_b", upper)
	var head := _get_part(parts, "head", upper)
	var bell := _get_part(parts, "bell", upper)
	var arm_heavy := _get_part(parts, "arm_heavy", upper)
	var arm_lantern := _get_part(parts, "arm_lantern", upper)
	var lantern := _get_part(parts, "lantern", arm_lantern)
	var leg_l := _get_part(parts, "leg_l", rig)
	var leg_r := _get_part(parts, "leg_r", rig)

	_attach_child_bone(lantern, arm_lantern)
	for p: Node3D in [torso, gear_f, gear_b, head, bell, arm_heavy, arm_lantern]:
		_reparent_under_zero_group(p, upper)

	enemies.append({
		"type": "mech_golem", "root": root, "home": pos_xz, "phase": phase, "dynamic": is_dynamic,
		"mat": mat, "shadow": sh, "upper": upper, "gear_f": gear_f, "gear_b": gear_b,
		"head": head, "bell": bell, "arm_heavy": arm_heavy, "arm_lantern": arm_lantern,
		"lantern": lantern, "leg_l": leg_l, "leg_r": leg_r,
		"react_timer": 0.0, "state": "patrol", "state_t": 4.5, "target": _pick_wander_target(pos_xz, 6.5, phase + 1.0),
	})

# =========================================================================
# 2. CHIBI FOX WITCH (Preserved 100% — natural spawn disabled via flag!)
# =========================================================================
func _spawn_fox_witch(pos_xz: Vector2, phase: float, is_dynamic := false) -> void:
	var sc: float = MOB_SCALES["fox_witch"]
	var root := Node3D.new()
	root.name = "ChibiFoxWitch"
	root.position = Vector3(pos_xz.x, _sample_ground_y(pos_xz), pos_xz.y)
	add_child(root)

	var sh := _add_contact_shadow(root, 0.85 * sc, 0.80 * sc)
	var rig := Node3D.new()
	rig.scale = Vector3.ONE * sc
	root.add_child(rig)
	var loaded := _load_rig("fox_witch", rig)
	var mat: ShaderMaterial = loaded["mat"]
	var parts: Dictionary = loaded["parts"]
	var upper := Node3D.new()
	rig.add_child(upper)

	var torso := _get_part(parts, "torso", upper)
	var skirt := _get_part(parts, "skirt", upper)
	var head := _get_part(parts, "head", upper)
	var hair_back := _get_part(parts, "hair_back", head)
	var ear_l := _get_part(parts, "ear_l", head)
	var ear_r := _get_part(parts, "ear_r", head)
	var arm_l := _get_part(parts, "arm_l", upper)
	var arm_r := _get_part(parts, "arm_r", upper)
	var broom := _get_part(parts, "broom", arm_r)
	var tail := _get_part(parts, "tail", upper)
	var leg_l := _get_part(parts, "leg_l", rig)
	var leg_r := _get_part(parts, "leg_r", rig)

	_attach_child_bone(ear_l, head)
	_attach_child_bone(ear_r, head)
	_attach_child_bone(hair_back, head)
	_attach_child_bone(broom, arm_r)
	for p: Node3D in [torso, skirt, head, arm_l, arm_r, tail]:
		_reparent_under_zero_group(p, upper)

	enemies.append({
		"type": "fox_witch", "root": root, "home": pos_xz, "phase": phase, "dynamic": is_dynamic,
		"mat": mat, "shadow": sh, "upper": upper, "skirt": skirt, "head": head,
		"hair_back": hair_back, "ear_l": ear_l, "ear_r": ear_r,
		"arm_l": arm_l, "arm_r": arm_r, "broom": broom, "tail": tail,
		"leg_l": leg_l, "leg_r": leg_r,
		"react_timer": 0.0, "walk_t": phase,
	})

# =========================================================================
# 3. ZELDA-STYLE SLIME (Calibrated ~0.87m — calm rest + deliberate hops!)
# =========================================================================
func _spawn_zelda_slime(pos_xz: Vector2, phase: float, is_dynamic := false) -> void:
	var sc: float = MOB_SCALES["zelda_slime"]
	var root := Node3D.new()
	root.name = "ZeldaSlime"
	root.position = Vector3(pos_xz.x, _sample_ground_y(pos_xz), pos_xz.y)
	add_child(root)

	var mat := _make_splat_mat()
	var sh := _add_contact_shadow(root, 0.90 * sc, 0.90 * sc)
	var jelly := Node3D.new()
	jelly.scale = Vector3.ONE * sc
	root.add_child(jelly)
	var parts := SplatBuilder.load_tsplat("res://assets/splats/zelda_slime.tsplat", jelly, mat)
	var core := _get_part(parts, "core", jelly)
	var tendril := _get_part(parts, "tendril", jelly)

	enemies.append({
		"type": "zelda_slime", "root": root, "home": pos_xz, "phase": phase, "dynamic": is_dynamic,
		"scale": sc, "mat": mat, "shadow": sh, "jelly": jelly, "core": core,
		"core_base_y": core.position.y, "tendril": tendril,
		"react_timer": 0.0, "state": "rest", "state_t": 1.4 + fmod(phase, 1.5),
		"hop_u": 0.0, "hop_start": pos_xz, "hop_end": pos_xz,
	})

# =========================================================================
# 4. FLOATING SCARECROW (~2.15m eerie field sentinel — NO friendly waving!)
# =========================================================================
func _spawn_floating_scarecrow(pos_xz: Vector2, phase: float, is_dynamic := false) -> void:
	var sc: float = MOB_SCALES["floating_scarecrow"]
	var root := Node3D.new()
	root.name = "FloatingScarecrow"
	root.position = Vector3(pos_xz.x, _sample_ground_y(pos_xz), pos_xz.y)
	add_child(root)

	var mat := _make_splat_mat()
	var sh := _add_contact_shadow(root, 0.95 * sc, 0.85 * sc)
	var float_p := Node3D.new()
	float_p.position = Vector3(0.0, 0.35, 0.0)
	float_p.scale = Vector3.ONE * sc
	root.add_child(float_p)
	var parts := SplatBuilder.load_tsplat("res://assets/splats/floating_scarecrow.tsplat", float_p, mat)

	var arm_l := _get_part(parts, "arm_l", float_p)
	var arm_r := _get_part(parts, "arm_r", float_p)
	var lantern := _get_part(parts, "lantern", arm_l)
	_attach_child_bone(lantern, arm_l)

	var wisps := Node3D.new()
	wisps.position = Vector3(0.0, 1.65, 0.0)
	float_p.add_child(wisps)
	var sw := SplatBuilder.new(409)
	for wi in range(5):
		var a := float(wi) * TAU / 5.0
		var wr := 1.20 + float(wi % 2) * 0.22
		var wy := -0.40 + float(wi % 3) * 0.38
		var wc := Color(0.55, 0.92, 1.0) if (wi % 2 == 0) else Color(1.0, 0.88, 0.36)
		sw.add_splat(Vector3(cos(a) * wr, wy, sin(a) * wr), 0.10, 0.10, Vector3.UP, wc, true)
	sw.build(wisps, mat, "WispSplats")

	enemies.append({
		"type": "floating_scarecrow", "root": root, "home": pos_xz, "phase": phase, "dynamic": is_dynamic,
		"mat": mat, "shadow": sh, "float_p": float_p,
		"head": _get_part(parts, "head", float_p),
		"arm_l": arm_l, "arm_r": arm_r, "lantern": lantern,
		"wisps": wisps, "react_timer": 0.0,
		"state": "still", "state_t": 3.5, "target": _pick_wander_target(pos_xz, 6.0, phase + 2.0),
	})

# =========================================================================
# 5. SEELIE SPIRIT (~0.86m serene ruin/flower guide)
# =========================================================================
func _spawn_seelie_spirit(pos_xz: Vector2, phase: float, is_dynamic := false) -> void:
	var sc: float = MOB_SCALES["seelie_spirit"]
	var root := Node3D.new()
	root.name = "SeelieSpirit"
	root.position = Vector3(pos_xz.x, _sample_ground_y(pos_xz), pos_xz.y)
	add_child(root)

	var mat := _make_splat_mat()
	var sh := _add_contact_shadow(root, 0.62 * sc, 0.62 * sc)
	var float_p := Node3D.new()
	float_p.position = Vector3(0.0, 1.15, 0.0)
	float_p.scale = Vector3.ONE * sc
	root.add_child(float_p)
	var parts := SplatBuilder.load_tsplat("res://assets/splats/seelie_spirit.tsplat", float_p, mat)

	enemies.append({
		"type": "seelie_spirit", "root": root, "home": pos_xz, "phase": phase, "dynamic": is_dynamic,
		"mat": mat, "shadow": sh, "float_p": float_p,
		"core": _get_part(parts, "core", float_p),
		"horn_l": _get_part(parts, "horn_l", float_p),
		"horn_r": _get_part(parts, "horn_r", float_p),
		"fin_l": _get_part(parts, "fin_l", float_p),
		"fin_r": _get_part(parts, "fin_r", float_p),
		"tail": _get_part(parts, "tail", float_p),
		"react_timer": 0.0, "spin_ang": 0.0,
	})

# =========================================================================
# 6. ZELDA-STYLE COW (~1.55m pastoral grazer!)
# =========================================================================
func _spawn_zelda_cow(pos_xz: Vector2, phase: float, is_dynamic := false) -> void:
	var sc: float = MOB_SCALES["zelda_cow"]
	var root := Node3D.new()
	root.name = "ZeldaCow"
	root.position = Vector3(pos_xz.x, _sample_ground_y(pos_xz), pos_xz.y)
	add_child(root)

	var mat := _make_splat_mat()
	var sh := _add_contact_shadow(root, 1.10 * sc, 1.45 * sc)
	var rig := Node3D.new()
	rig.scale = Vector3.ONE * sc
	root.add_child(rig)
	var parts := SplatBuilder.load_tsplat("res://assets/splats/zelda_cow.tsplat", rig, mat)
	var upper := Node3D.new()
	rig.add_child(upper)
	var body := _get_part(parts, "body", upper)
	var head := _get_part(parts, "head", upper)
	var bell := _get_part(parts, "bell", upper)
	var tail := _get_part(parts, "tail", upper)
	for p: Node3D in [body, head, bell, tail]:
		_reparent_under_zero_group(p, upper)

	enemies.append({
		"type": "zelda_cow", "root": root, "home": pos_xz, "phase": phase, "dynamic": is_dynamic,
		"mat": mat, "shadow": sh, "upper": upper, "head": head, "bell": bell, "tail": tail,
		"leg_fl": _get_part(parts, "leg_fl", rig), "leg_fr": _get_part(parts, "leg_fr", rig),
		"leg_bl": _get_part(parts, "leg_bl", rig), "leg_br": _get_part(parts, "leg_br", rig),
		"react_timer": 0.0, "state": "graze", "state_t": 4.2, "target": _pick_wander_target(pos_xz, 6.5, phase + 3.0),
	})

# =========================================================================
# 7. RETRO ZOMBIE (~1.81m shambling undead)
# =========================================================================
func _spawn_retro_zombie(pos_xz: Vector2, phase: float, is_dynamic := false) -> void:
	var sc: float = MOB_SCALES["retro_zombie"]
	var root := Node3D.new()
	root.name = "RetroZombie"
	root.position = Vector3(pos_xz.x, _sample_ground_y(pos_xz), pos_xz.y)
	add_child(root)

	var mat := _make_splat_mat()
	var sh := _add_contact_shadow(root, 0.80 * sc, 0.80 * sc)
	var rig := Node3D.new()
	rig.scale = Vector3.ONE * sc
	root.add_child(rig)
	var parts := SplatBuilder.load_tsplat("res://assets/splats/retro_zombie.tsplat", rig, mat)
	var upper := Node3D.new()
	rig.add_child(upper)
	var torso := _get_part(parts, "torso", upper)
	var head := _get_part(parts, "head", upper)
	var arm_l := _get_part(parts, "arm_l", upper)
	var arm_r := _get_part(parts, "arm_r", upper)
	for p: Node3D in [torso, head, arm_l, arm_r]:
		_reparent_under_zero_group(p, upper)

	enemies.append({
		"type": "retro_zombie", "root": root, "home": pos_xz, "phase": phase, "dynamic": is_dynamic,
		"mat": mat, "shadow": sh, "upper": upper, "head": head, "arm_l": arm_l, "arm_r": arm_r,
		"leg_l": _get_part(parts, "leg_l", rig), "leg_r": _get_part(parts, "leg_r", rig),
		"react_timer": 0.0, "target": _pick_wander_target(pos_xz, 6.0, phase + 4.0), "state_t": 4.0,
		"animated_combat": true, "atk_state": "idle", "atk_u": 0.0, "atk_cd": 0.6, "atk_hit_done": false,
	})

# =========================================================================
# 8. WOODLAND FOX (~0.76m — sniffing, trotting & grass dive-pounce!)
# =========================================================================
func _spawn_retro_fox(pos_xz: Vector2, phase: float, is_dynamic := false) -> void:
	var sc: float = MOB_SCALES["retro_fox"]
	var root := Node3D.new()
	root.name = "RetroFox"
	root.position = Vector3(pos_xz.x, _sample_ground_y(pos_xz), pos_xz.y)
	add_child(root)

	var mat := _make_splat_mat()
	var sh := _add_contact_shadow(root, 0.62 * sc, 1.00 * sc)
	var rig := Node3D.new()
	rig.scale = Vector3.ONE * sc
	root.add_child(rig)
	var parts := SplatBuilder.load_tsplat("res://assets/splats/retro_fox.tsplat", rig, mat)
	var upper := Node3D.new()
	rig.add_child(upper)
	var body := _get_part(parts, "body", upper)
	var head := _get_part(parts, "head", upper)
	var tail := _get_part(parts, "tail", upper)
	for p: Node3D in [body, head, tail]:
		_reparent_under_zero_group(p, upper)

	enemies.append({
		"type": "retro_fox", "root": root, "home": pos_xz, "phase": phase, "dynamic": is_dynamic,
		"mat": mat, "shadow": sh, "upper": upper, "head": head, "tail": tail,
		"leg_fl": _get_part(parts, "leg_fl", rig), "leg_fr": _get_part(parts, "leg_fr", rig),
		"leg_bl": _get_part(parts, "leg_bl", rig), "leg_br": _get_part(parts, "leg_br", rig),
		"react_timer": 0.0, "state": "sniff", "state_t": 2.8, "pounce_u": 0.0,
		"target": _pick_wander_target(pos_xz, 7.5, phase + 5.0),
	})

# =========================================================================
# 9. SKELETON WITH CROSSBOW (~1.90m tactical archer — REAL BOLT FIRING!)
# =========================================================================
func _spawn_skeleton_crossbow(pos_xz: Vector2, phase: float, is_dynamic := false) -> void:
	var sc: float = MOB_SCALES["skeleton_crossbow"]
	var root := Node3D.new()
	root.name = "SkeletonCrossbow"
	root.position = Vector3(pos_xz.x, _sample_ground_y(pos_xz), pos_xz.y)
	add_child(root)

	var mat := _make_splat_mat()
	var sh := _add_contact_shadow(root, 0.80 * sc, 0.80 * sc)
	var rig := Node3D.new()
	rig.scale = Vector3.ONE * sc
	root.add_child(rig)
	var parts := SplatBuilder.load_tsplat("res://assets/splats/skeleton_crossbow.tsplat", rig, mat)
	var upper := Node3D.new()
	rig.add_child(upper)
	var torso := _get_part(parts, "torso", upper)
	var head := _get_part(parts, "head", upper)
	var crossbow := _get_part(parts, "crossbow", upper)
	var arm_l := _get_part(parts, "arm_l", upper)
	var arm_r := _get_part(parts, "arm_r", upper)
	for p: Node3D in [torso, head, crossbow, arm_l, arm_r]:
		_reparent_under_zero_group(p, upper)

	enemies.append({
		"type": "skeleton_crossbow", "root": root, "home": pos_xz, "phase": phase, "dynamic": is_dynamic,
		"mat": mat, "shadow": sh, "upper": upper, "head": head, "crossbow": crossbow,
		"arm_l": arm_l, "arm_r": arm_r,
		"leg_l": _get_part(parts, "leg_l", rig), "leg_r": _get_part(parts, "leg_r", rig),
		"react_timer": 0.0, "target": _pick_wander_target(pos_xz, 6.5, phase + 6.0), "state_t": 4.0,
		"animated_combat": true, "atk_state": "aim", "atk_u": 0.0, "atk_cd": 1.1, "atk_hit_done": false,
	})

# =========================================================================
# 10. BLUE SONGBIRD (~0.43m — PERCHES ON TREE BRANCHES, FLIES, PECKS & HOPS!)
# =========================================================================
func _spawn_cute_bird(pos_xz: Vector2, phase: float, is_dynamic := false, start_perched := false) -> void:
	var sc: float = MOB_SCALES["cute_bird"]
	var root := Node3D.new()
	root.name = "CuteBird"
	var start_pos := Vector3(pos_xz.x, _sample_ground_y(pos_xz), pos_xz.y)
	var init_state := "peck"
	if start_perched:
		var perches := _get_tree_perches(start_pos, 32.0)
		if not perches.is_empty():
			var best := perches[int(absf(phase * 13.0)) % perches.size()]
			start_pos = best
			init_state = "perch"
	root.position = start_pos
	add_child(root)

	var mat := _make_splat_mat()
	var sh := _add_contact_shadow(root, 0.48 * sc, 0.52 * sc)
	var rig := Node3D.new()
	rig.scale = Vector3.ONE * sc
	root.add_child(rig)
	var parts := SplatBuilder.load_tsplat("res://assets/splats/cute_bird.tsplat", rig, mat)

	enemies.append({
		"type": "cute_bird", "root": root, "home": pos_xz, "phase": phase, "dynamic": is_dynamic,
		"mat": mat, "shadow": sh, "rig": rig,
		"wing_l": _get_part(parts, "wing_l", rig),
		"wing_r": _get_part(parts, "wing_r", rig),
		"tail": _get_part(parts, "tail", rig),
		"react_timer": 0.0, "state": init_state, "state_t": 3.4 + fmod(phase, 2.0),
		"fly_from": start_pos, "fly_to": start_pos, "fly_u": 0.0, "fly_dur": 2.4, "fly_arc": 3.2,
		"dest_state": "peck", "target_xz": _pick_wander_target(pos_xz, 5.5, phase + 7.0),
	})

# =========================================================================
# 11. WOODLAND OWL (~0.60m — PERCHES HIGH ON BRANCHES & GLIDES BETWEEN TREES!)
# =========================================================================
func _spawn_retro_owl(pos_xz: Vector2, phase: float, is_dynamic := false) -> void:
	var sc: float = MOB_SCALES["retro_owl"]
	var root := Node3D.new()
	root.name = "RetroOwl"
	var start_pos := Vector3(pos_xz.x, _sample_ground_y(pos_xz), pos_xz.y)
	var init_state := "perch"
	var perches := _get_tree_perches(start_pos, 36.0)
	if not perches.is_empty():
		# Owls prefer the highest available branch perch!
		var best := perches[0]
		for p in perches:
			if p.y > best.y:
				best = p
		start_pos = best
	else:
		init_state = "ground_watch"
	root.position = start_pos
	add_child(root)

	var mat := _make_splat_mat()
	var sh := _add_contact_shadow(root, 0.62 * sc, 0.62 * sc)
	var rig := Node3D.new()
	rig.scale = Vector3.ONE * sc
	root.add_child(rig)
	var parts := SplatBuilder.load_tsplat("res://assets/splats/retro_owl.tsplat", rig, mat)

	enemies.append({
		"type": "retro_owl", "root": root, "home": pos_xz, "phase": phase, "dynamic": is_dynamic,
		"mat": mat, "shadow": sh, "rig": rig,
		"head": _get_part(parts, "head", rig),
		"wing_l": _get_part(parts, "wing_l", rig),
		"wing_r": _get_part(parts, "wing_r", rig),
		"react_timer": 0.0, "state": init_state, "state_t": 5.0 + fmod(phase, 3.0),
		"fly_from": start_pos, "fly_to": start_pos, "fly_u": 0.0, "fly_dur": 3.4, "fly_arc": 4.2,
	})

# =========================================================================
# 12. WALKING RED MUSHROOM SPRITE (~0.70m — scurries & HIDES IN CAP!)
# =========================================================================
func _spawn_mushroom_sprite(pos_xz: Vector2, phase: float, is_dynamic := false) -> void:
	var sc: float = MOB_SCALES["mushroom_sprite"]
	var root := Node3D.new()
	root.name = "MushroomSprite"
	root.position = Vector3(pos_xz.x, _sample_ground_y(pos_xz), pos_xz.y)
	add_child(root)

	var mat := _make_splat_mat()
	var sh := _add_contact_shadow(root, 0.70 * sc, 0.70 * sc)
	var rig := Node3D.new()
	rig.scale = Vector3.ONE * sc
	root.add_child(rig)
	var parts := SplatBuilder.load_tsplat("res://assets/splats/mushroom_sprite.tsplat", rig, mat)
	var upper := Node3D.new()
	rig.add_child(upper)
	var body := _get_part(parts, "body", upper)
	var cap := _get_part(parts, "cap", upper)
	var arm_l := _get_part(parts, "arm_l", upper)
	var arm_r := _get_part(parts, "arm_r", upper)
	for p: Node3D in [body, cap, arm_l, arm_r]:
		_reparent_under_zero_group(p, upper)

	enemies.append({
		"type": "mushroom_sprite", "root": root, "home": pos_xz, "phase": phase, "dynamic": is_dynamic,
		"mat": mat, "shadow": sh, "rig": rig, "upper": upper, "cap": cap, "arm_l": arm_l, "arm_r": arm_r,
		"leg_l": _get_part(parts, "leg_l", rig), "leg_r": _get_part(parts, "leg_r", rig),
		"react_timer": 0.0, "state": "forage", "state_t": 3.5, "hide_t": 0.0,
		"target": _pick_wander_target(pos_xz, 5.5, phase + 8.0),
	})

# =========================================================================
# 13. AMETHYST CRYSTAL CRAB (~0.95m — true SIDEWAYS crab scuttle!)
# =========================================================================
func _spawn_crystal_crab(pos_xz: Vector2, phase: float, is_dynamic := false) -> void:
	var sc: float = MOB_SCALES["crystal_crab"]
	var root := Node3D.new()
	root.name = "CrystalCrab"
	root.position = Vector3(pos_xz.x, _sample_ground_y(pos_xz), pos_xz.y)
	add_child(root)

	var mat := _make_splat_mat()
	var sh := _add_contact_shadow(root, 0.98 * sc, 0.88 * sc)
	var rig := Node3D.new()
	rig.scale = Vector3.ONE * sc
	root.add_child(rig)
	var parts := SplatBuilder.load_tsplat("res://assets/splats/crystal_crab.tsplat", rig, mat)

	enemies.append({
		"type": "crystal_crab", "root": root, "home": pos_xz, "phase": phase, "dynamic": is_dynamic,
		"mat": mat, "shadow": sh, "rig": rig,
		"shell": _get_part(parts, "shell", rig),
		"claw_l": _get_part(parts, "claw_l", rig),
		"claw_r": _get_part(parts, "claw_r", rig),
		"legs_l": _get_part(parts, "legs_l", rig),
		"legs_r": _get_part(parts, "legs_r", rig),
		"react_timer": 0.0, "state": "scuttle", "state_t": 3.2,
		"target": _pick_wander_target(pos_xz, 5.5, phase + 9.0),
	})

# =========================================================================
# 14. CAVE SPIDER (Caves & Night Forest Edges ONLY — NEVER sunny meadows!)
# =========================================================================
func spawn_cave_spider_at(world_pos: Vector3, underground := true, phase := 0.0) -> Dictionary:
	var sc: float = MOB_SCALES["cave_spider"]
	var root := Node3D.new()
	root.name = "CaveSpider"
	root.position = world_pos
	add_child(root)

	var mat := _make_splat_mat()
	var sh := _add_contact_shadow(root, 1.05 * sc, 1.15 * sc)
	var rig := Node3D.new()
	rig.scale = Vector3.ONE * sc
	root.add_child(rig)
	var parts := SplatBuilder.load_tsplat("res://assets/splats/cave_spider.tsplat", rig, mat)

	var rec := {
		"type": "cave_spider", "root": root, "home": Vector2(world_pos.x, world_pos.z), "home_y": world_pos.y,
		"phase": phase, "dynamic": false, "underground": underground, "animated_combat": true,
		"mat": mat, "shadow": sh, "rig": rig,
		"abdomen": _get_part(parts, "abdomen", rig),
		"head": _get_part(parts, "head", rig),
		"legs_l1": _get_part(parts, "legs_l1", rig), "legs_l2": _get_part(parts, "legs_l2", rig),
		"legs_r1": _get_part(parts, "legs_r1", rig), "legs_r2": _get_part(parts, "legs_r2", rig),
		"react_timer": 0.0, "state": "prowl", "state_t": 2.4, "atk_state": "idle", "atk_u": 0.0,
		"atk_cd": 0.9, "atk_hit_done": false, "pounce_dir": Vector2.ZERO,
		"target": Vector2(world_pos.x, world_pos.z),
	}
	enemies.append(rec)
	return rec

# =========================================================================
# 15-17. DEEP LAVA DEMOGU CITADEL MOBS (Curated Citadel Spawns ONLY!)
# =========================================================================
func spawn_citadel_mob(kind: String, world_pos: Vector3, phase := 0.0) -> Dictionary:
	match kind:
		"demogu_sentry":    return _spawn_demogu_sentry(world_pos, phase)
		"demogu_skulker":   return _spawn_demogu_skulker(world_pos, phase)
		"demogu_screecher": return _spawn_demogu_screecher(world_pos, phase)
		"cave_spider":      return spawn_cave_spider_at(world_pos, true, phase)
	return {}

func _spawn_demogu_sentry(world_pos: Vector3, phase: float) -> Dictionary:
	var sc: float = MOB_SCALES["demogu_sentry"]
	var root := Node3D.new()
	root.name = "DemoguSentry"
	root.position = world_pos
	add_child(root)

	var mat := _make_splat_mat()
	var sh := _add_contact_shadow(root, 0.95 * sc, 0.95 * sc)
	var rig := Node3D.new()
	rig.scale = Vector3.ONE * sc
	root.add_child(rig)
	var parts := SplatBuilder.load_tsplat("res://assets/splats/demogu_sentry.tsplat", rig, mat)
	var upper := Node3D.new()
	rig.add_child(upper)
	var torso := _get_part(parts, "torso", upper)
	var head := _get_part(parts, "head", upper)
	var arm_spear := _get_part(parts, "arm_spear", upper)
	var spear := _get_part(parts, "spear", arm_spear)
	var arm_l := _get_part(parts, "arm_l", upper)
	_attach_child_bone(spear, arm_spear)
	for p: Node3D in [torso, head, arm_spear, arm_l]:
		_reparent_under_zero_group(p, upper)

	var rec := {
		"type": "demogu_sentry", "root": root, "home": Vector2(world_pos.x, world_pos.z), "home_y": world_pos.y,
		"phase": phase, "dynamic": false, "underground": true, "citadel": true, "animated_combat": true,
		"mat": mat, "shadow": sh, "upper": upper, "head": head,
		"arm_spear": arm_spear, "spear": spear, "arm_l": arm_l,
		"leg_l": _get_part(parts, "leg_l", rig), "leg_r": _get_part(parts, "leg_r", rig),
		"react_timer": 0.0, "state": "guard", "state_t": 3.5, "atk_state": "idle", "atk_u": 0.0,
		"atk_cd": 0.8, "atk_hit_done": false, "target": Vector2(world_pos.x, world_pos.z),
	}
	enemies.append(rec)
	return rec

func _spawn_demogu_skulker(world_pos: Vector3, phase: float) -> Dictionary:
	var sc: float = MOB_SCALES["demogu_skulker"]
	var root := Node3D.new()
	root.name = "DemoguSkulker"
	root.position = world_pos
	add_child(root)

	var mat := _make_splat_mat()
	var sh := _add_contact_shadow(root, 0.82 * sc, 0.82 * sc)
	var rig := Node3D.new()
	rig.scale = Vector3.ONE * sc
	root.add_child(rig)
	var parts := SplatBuilder.load_tsplat("res://assets/splats/demogu_skulker.tsplat", rig, mat)
	var upper := Node3D.new()
	rig.add_child(upper)
	var torso := _get_part(parts, "torso", upper)
	var head := _get_part(parts, "head", upper)
	var orb := _get_part(parts, "orb", upper)
	var arm_claw := _get_part(parts, "arm_claw", upper)
	for p: Node3D in [torso, head, orb, arm_claw]:
		_reparent_under_zero_group(p, upper)

	var rec := {
		"type": "demogu_skulker", "root": root, "home": Vector2(world_pos.x, world_pos.z), "home_y": world_pos.y,
		"phase": phase, "dynamic": false, "underground": true, "citadel": true, "animated_combat": true,
		"mat": mat, "shadow": sh, "upper": upper, "head": head, "orb": orb, "arm_claw": arm_claw,
		"leg_l": _get_part(parts, "leg_l", rig), "leg_r": _get_part(parts, "leg_r", rig),
		"react_timer": 0.0, "state": "skulk", "state_t": 2.8, "atk_state": "idle", "atk_u": 0.0,
		"atk_cd": 1.2, "atk_hit_done": false, "target": Vector2(world_pos.x, world_pos.z),
	}
	enemies.append(rec)
	return rec

func _spawn_demogu_screecher(world_pos: Vector3, phase: float) -> Dictionary:
	var sc: float = MOB_SCALES["demogu_screecher"]
	var root := Node3D.new()
	root.name = "DemoguScreecher"
	root.position = world_pos
	add_child(root)

	var mat := _make_splat_mat()
	var sh := _add_contact_shadow(root, 0.88 * sc, 0.88 * sc)
	var rig := Node3D.new()
	rig.scale = Vector3.ONE * sc
	root.add_child(rig)
	var parts := SplatBuilder.load_tsplat("res://assets/splats/demogu_screecher.tsplat", rig, mat)

	var rec := {
		"type": "demogu_screecher", "root": root, "home": Vector2(world_pos.x, world_pos.z), "home_y": world_pos.y,
		"phase": phase, "dynamic": false, "underground": true, "citadel": true, "animated_combat": true,
		"mat": mat, "shadow": sh, "rig": rig,
		"head": _get_part(parts, "head", rig),
		"wing_l": _get_part(parts, "wing_l", rig), "wing_r": _get_part(parts, "wing_r", rig),
		"tail": _get_part(parts, "tail", rig),
		"react_timer": 0.0, "alert_t": 0.0, "heard_pos": world_pos,
		"atk_state": "orbit", "atk_u": 0.0, "atk_cd": 1.4, "atk_hit_done": false,
	}
	enemies.append(rec)
	return rec

func on_hero_dash(world_pos: Vector3) -> void:
	on_sound_event(world_pos, 14.0)
	for e in enemies:
		var root: Node3D = e["root"]
		if root.global_position.distance_to(world_pos) < 11.0:
			e["react_timer"] = 1.65

# =========================================================================
# INFINITE WORLDGEN V2 BIOME-BASED SPAWNER (SEA_LEVEL = 32, NO FOX WITCH!)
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

	var sea := _sea_level()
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
			if absf(float(cx * 64) + 28.0) < 52.0 and absf(float(cz * 64) - 44.0) < 52.0:
				continue

			var h_val: int = absi((cx * 73856093) ^ (cz * 19349663))
			if (h_val % 10) > 5:
				continue
			var raw_p := Vector2(float(cx) * 64.0 + 18.0 + float(h_val % 28), float(cz) * 64.0 + 18.0 + float((h_val / 7) % 28))
			var p := _find_clear_ground_pos(raw_p, true)
			var wy := _sample_ground_y(p)
			if wy < sea + 0.6:
				continue

			var bname := ""
			if world_ref != null and world_ref.has_method("get_biome_name_at"):
				bname = String(world_ref.call("get_biome_name_at", Vector3(p.x, wy, p.y)))
			var ph := float(h_val % 6)
			var pick: int = h_val % 4

			var is_night_sp := _is_night_now()
			if bname.contains("Vulc") or bname.contains("Deserto"):
				if pick == 0: _spawn_mech_golem(p, ph, true)
				elif pick == 1 and is_night_sp: _spawn_skeleton_crossbow(p, ph, true)
				elif pick == 2 or not is_night_sp: _spawn_crystal_crab(p, ph, true)
				else: _spawn_retro_zombie(p, ph, true)
			elif bname.contains("Tundra") or bname.contains("Gelo"):
				if pick == 0: _spawn_retro_owl(p, ph, true)
				elif pick == 1: _spawn_retro_fox(p, ph, true)
				elif pick == 2 and is_night_sp: _spawn_skeleton_crossbow(p, ph, true)
				elif is_night_sp: _spawn_floating_scarecrow(p, ph, true)
				else: _spawn_retro_owl(p, ph, true)
			elif bname.contains("Outono"):
				if pick == 0: _spawn_retro_fox(p, ph, true)
				elif pick == 1 and is_night_sp: _spawn_floating_scarecrow(p, ph, true)
				elif pick == 2: _spawn_mushroom_sprite(p, ph, true)
				else: _spawn_cute_bird(p, ph, true, true)
			else:
				if pick == 0: _spawn_cute_bird(p, ph, true, true)
				elif pick == 1: _spawn_zelda_cow(p, ph, true)
				elif pick == 2: _spawn_zelda_slime(p, ph, true)
				else: _spawn_mushroom_sprite(p, ph, true)
			dyn_count += 1

# =========================================================================
# LIVING STATE-MACHINE ANIMATION ENGINE (REALISTIC SPECIES BEHAVIORS!)
# =========================================================================
func trigger_hit_react(target_root: Node3D) -> void:
	for e in enemies:
		if e.get("root") == target_root:
			e["react_timer"] = 1.65
			var mat: ShaderMaterial = e.get("mat") as ShaderMaterial
			if mat != null:
				mat.set_shader_parameter("flash_white", 0.56)
			return

func _process(delta: float) -> void:
	if showcase_freeze:
		return
	var t := float(Time.get_ticks_msec()) * 0.001
	var hpos := hero_ref.global_position if hero_ref != null else Vector3.ZERO

	# Cache lit campfire positions every 0.5s (avoids get_nodes_in_group per mob per frame!)
	_campfire_cache_t += delta
	if _campfire_cache_t >= 0.5:
		_campfire_cache_t = 0.0
		_cached_campfires.clear()
		if is_inside_tree():
			for cf in get_tree().get_nodes_in_group("campfires"):
				if cf is Node3D and is_instance_valid(cf):
					_cached_campfires.append((cf as Node3D).global_position)

	# Enforce Hytale Day/Night Undead lifecycle: ZERO zombies/skeletons/scarecrows in sunlight!
	var is_night := _is_night_now()
	var night_started := is_night and not _was_night
	_was_night = is_night
	var noc_idx := 0
	for e in enemies:
		var etype_n: String = String(e["type"])
		if not is_nocturnal_type(etype_n) or bool(e.get("underground", false)):
			continue
		var r_n: Node3D = e["root"]
		if bool(e.get("dead", false)):
			r_n.visible = false
			continue
		if not is_night:
			if r_n.visible:
				r_n.visible = false
		else:
			if not r_n.visible or night_started:
				# Emerge cleanly 22-34m away from hero, strictly outside campfire safe zones!
				var base_a := float(noc_idx) * 2.15 + fmod(t * 0.3, TAU)
				var placed_ok := false
				for attempt in range(6):
					var ang := base_a + float(attempt) * 1.05
					var dist_s := 24.0 + float(noc_idx % 3) * 4.5
					var cand := _find_clear_ground_pos(Vector2(hpos.x + cos(ang) * dist_s, hpos.z + sin(ang) * dist_s), true)
					if not _is_near_campfire(cand, 10.5):
						r_n.position = Vector3(cand.x, _sample_ground_y(cand), cand.y)
						e["home"] = cand
						e["target"] = cand
						placed_ok = true
						break
				if not placed_ok:
					var fallback_xz := e["home"] as Vector2
					r_n.position = Vector3(fallback_xz.x, _sample_ground_y(fallback_xz), fallback_xz.y)
				r_n.visible = true
			noc_idx += 1

	for e in enemies:
		var root: Node3D = e["root"]
		if not root.visible:
			continue

		var d_hero := root.global_position.distance_to(hpos)
		# CPU LOD: skip bone animation & ground sampling for distant creatures (> 52m)
		if d_hero > 52.0:
			continue

		var etype: String = e["type"]
		var phase: float = e["phase"]
		var home: Vector2 = e["home"]
		var rt: float = maxf(0.0, float(e.get("react_timer", 0.0)) - delta)
		e["react_timer"] = rt
		var mat: ShaderMaterial = e["mat"]
		mat.set_shader_parameter("flash_white", clampf((rt - 1.30) * 1.8, 0.0, 0.52))

		# Nocturnal surface undead stay clear of lit campfires (cozy campfire safe-haven!)
		if is_nocturnal_type(etype) and not bool(e.get("underground", false)) and not _cached_campfires.is_empty():
			for cp in _cached_campfires:
				var away := Vector2(root.position.x - cp.x, root.position.z - cp.z)
				var d_cf := away.length()
				if d_cf < 9.5 and d_cf > 0.05:
					_try_step_ground(root, (away / d_cf) * 2.6 * delta)
					break

		match etype:
			"mech_golem": _anim_mech_golem(e, root, home, phase, t, delta, hpos, d_hero, rt)
			"fox_witch": _anim_fox_witch(e, root, home, phase, t, delta, hpos, d_hero, rt)
			"zelda_slime": _anim_zelda_slime(e, root, home, phase, t, delta, hpos, d_hero, rt)
			"floating_scarecrow": _anim_floating_scarecrow(e, root, home, phase, t, delta, hpos, d_hero, rt)
			"seelie_spirit": _anim_seelie_spirit(e, root, home, phase, t, delta, hpos, d_hero, rt)
			"zelda_cow": _anim_zelda_cow(e, root, home, phase, t, delta, hpos, d_hero, rt)
			"retro_zombie": _anim_retro_zombie(e, root, home, phase, t, delta, hpos, d_hero, rt)
			"retro_fox": _anim_retro_fox(e, root, home, phase, t, delta, hpos, d_hero, rt)
			"skeleton_crossbow": _anim_skeleton_crossbow(e, root, home, phase, t, delta, hpos, d_hero, rt)
			"cute_bird": _anim_cute_bird(e, root, home, phase, t, delta, hpos, d_hero, rt)
			"retro_owl": _anim_retro_owl(e, root, home, phase, t, delta, hpos, d_hero, rt)
			"mushroom_sprite": _anim_mushroom_sprite(e, root, home, phase, t, delta, hpos, d_hero, rt)
			"crystal_crab": _anim_crystal_crab(e, root, home, phase, t, delta, hpos, d_hero, rt)
			"cave_spider": _anim_cave_spider(e, root, home, phase, t, delta, hpos, d_hero, rt)
			"demogu_sentry": _anim_demogu_sentry(e, root, home, phase, t, delta, hpos, d_hero, rt)
			"demogu_skulker": _anim_demogu_skulker(e, root, home, phase, t, delta, hpos, d_hero, rt)
			"demogu_screecher": _anim_demogu_screecher(e, root, home, phase, t, delta, hpos, d_hero, rt)

func _anim_mech_golem(e: Dictionary, root: Node3D, home: Vector2, phase: float, t: float, delta: float, hpos: Vector3, d_hero: float, rt: float) -> void:
	var upper: Node3D = e["upper"]; var gear_f: Node3D = e["gear_f"]; var gear_b: Node3D = e["gear_b"]
	var head: Node3D = e["head"]; var bell: Node3D = e["bell"]
	var arm_heavy: Node3D = e["arm_heavy"]; var arm_lantern: Node3D = e["arm_lantern"]
	var lantern: Node3D = e["lantern"]; var leg_l: Node3D = e["leg_l"]; var leg_r: Node3D = e["leg_r"]

	var gspd := 3.6 if rt > 0.0 else 1.5
	gear_f.rotation.z += delta * gspd
	gear_b.rotation.z -= delta * gspd * 0.85

	if rt > 0.0:
		# Heavy stone-fist defensive slam when hero dashes close!
		var slam := sin(clampf(rt / 1.65, 0.0, 1.0) * PI)
		upper.position.y = slam * 0.14
		upper.rotation.x = 0.16 * slam
		arm_heavy.rotation.x = lerpf(0.2, -1.05, slam)
		arm_heavy.rotation.z = -0.14
		arm_lantern.rotation.x = -0.35
		lantern.rotation.x = -arm_lantern.rotation.x + sin(rt * 10.0) * 0.35
		bell.rotation.z = sin(rt * 14.0) * 0.45
		return

	if d_hero > 24.0 and rt <= 0.0:
		# Dormant ancient ruins sentinel: rests motionless until an intruder approaches!
		gear_f.rotation.z -= delta * gspd * 0.92
		gear_b.rotation.z += delta * gspd * 0.80
		leg_l.rotation.x = lerpf(leg_l.rotation.x, 0.0, delta * 3.0)
		leg_r.rotation.x = lerpf(leg_r.rotation.x, 0.0, delta * 3.0)
		upper.position.y = lerpf(upper.position.y, -0.06, delta * 3.0)
		upper.rotation.x = lerpf(upper.rotation.x, 0.16, delta * 3.0)
		head.rotation.x = lerpf(head.rotation.x, 0.24, delta * 3.0)
		arm_heavy.rotation.x = lerpf(arm_heavy.rotation.x, 0.08, delta * 3.0)
		arm_lantern.rotation.x = lerpf(arm_lantern.rotation.x, -0.10, delta * 3.0)
		bell.rotation.z = lerpf(bell.rotation.z, 0.0, delta * 3.0)
		return
	head.rotation.x = lerpf(head.rotation.x, 0.0, delta * 4.0)

	if d_hero < 11.0:
		# Stoic guard survey: plants feet, turns torso toward intruder & holds glowing lantern out to scan!
		var to_h := Vector2(hpos.x - root.position.x, hpos.z - root.position.z)
		root.rotation.y = lerp_angle(root.rotation.y, atan2(to_h.x, to_h.y), delta * 2.8)
		_keep_clear_of_hero(root, hpos, 3.0)
		root.position.y = _sample_ground_y(Vector2(root.position.x, root.position.z))
		leg_l.rotation.x = lerpf(leg_l.rotation.x, -0.10, delta * 4.0)
		leg_r.rotation.x = lerpf(leg_r.rotation.x,  0.10, delta * 4.0)
		upper.position.y = sin(t * 1.8 + phase) * 0.03
		upper.rotation.z = lerpf(upper.rotation.z, 0.0, delta * 4.0)
		upper.rotation.x = lerpf(upper.rotation.x, 0.05, delta * 3.0)
		head.rotation.y = sin(t * 0.9 + phase) * 0.22
		head.rotation.z = 0.0
		# Heavy arm stays lowered & ready (ZERO waving hi!)
		arm_heavy.rotation.x = lerpf(arm_heavy.rotation.x, 0.12 + sin(t * 1.8) * 0.04, delta * 4.0)
		arm_heavy.rotation.z = lerpf(arm_heavy.rotation.z, -0.10, delta * 4.0)
		# Lantern arm raises calmly forward to cast light on hero
		arm_lantern.rotation.x = lerpf(arm_lantern.rotation.x, -0.62 + sin(t * 1.6) * 0.05, delta * 3.5)
		arm_lantern.rotation.z = 0.10
		lantern.rotation.x = -arm_lantern.rotation.x + sin(t * 2.4) * 0.10
		bell.rotation.z = sin(t * 2.4) * 0.08
		return

	e["state_t"] = float(e["state_t"]) - delta
	if float(e["state_t"]) <= 0.0:
		if String(e["state"]) == "patrol":
			e["state"] = "survey"
			e["state_t"] = 3.2 + fmod(t, 2.0)
		else:
			e["state"] = "patrol"
			e["state_t"] = 5.0 + fmod(t, 3.0)
			e["target"] = _pick_wander_target(home, 7.5, t + phase)

	if String(e["state"]) == "patrol":
		var tgt: Vector2 = e["target"]
		var dir := tgt - Vector2(root.position.x, root.position.z)
		if dir.length() > 0.4:
			root.rotation.y = lerp_angle(root.rotation.y, atan2(dir.x, dir.y), delta * 2.4)
			if not _try_step_ground(root, dir.normalized() * 1.45 * delta):
				e["target"] = _pick_wander_target(home, 7.5, t + phase + 2.0)
		else:
			e["state"] = "survey"; e["state_t"] = 3.0
		_keep_clear_of_hero(root, hpos, 3.0)
		root.position.y = _sample_ground_y(Vector2(root.position.x, root.position.z))
		var stride := sin(t * 2.6 + phase)
		var stomp := absf(cos(t * 2.6 + phase))
		leg_l.rotation.x = stride * 0.44; leg_r.rotation.x = -stride * 0.44
		arm_heavy.rotation.x = -stride * 0.34; arm_heavy.rotation.z = -0.08
		arm_lantern.rotation.x = stride * 0.24 - 0.18; arm_lantern.rotation.z = 0.08
		lantern.rotation.x = -arm_lantern.rotation.x * 0.8 + sin(t * 3.6 + phase) * 0.18
		lantern.rotation.z = cos(t * 2.6 + phase) * 0.12
		upper.position.y = stomp * 0.10; upper.rotation.z = stride * 0.05; upper.rotation.x = 0.05
		head.rotation.y = sin(t * 0.9 + phase) * 0.25; head.rotation.z = 0.0
		bell.rotation.z = sin(t * 5.2 + phase) * 0.24
	else:
		leg_l.rotation.x = lerpf(leg_l.rotation.x, 0.0, delta * 4.0)
		leg_r.rotation.x = lerpf(leg_r.rotation.x, 0.0, delta * 4.0)
		arm_heavy.rotation.x = lerpf(arm_heavy.rotation.x, 0.05, delta * 4.0)
		arm_lantern.rotation.x = lerpf(arm_lantern.rotation.x, -0.35, delta * 4.0)
		lantern.rotation.x = -arm_lantern.rotation.x + sin(t * 2.0) * 0.08
		head.rotation.y = sin(t * 0.8 + phase) * 0.52
		upper.position.y = sin(t * 1.6 + phase) * 0.03
		bell.rotation.z = sin(t * 2.0) * 0.06

func _anim_fox_witch(e: Dictionary, root: Node3D, home: Vector2, phase: float, t: float, delta: float, hpos: Vector3, _d_hero: float, _rt: float) -> void:
	# Preserved intact (natural spawn disabled via ENABLE_FOX_WITCH_SPAWN = false)
	var upper: Node3D = e["upper"]; var skirt: Node3D = e["skirt"]; var head: Node3D = e["head"]
	var hair_back: Node3D = e["hair_back"]; var ear_l: Node3D = e["ear_l"]; var ear_r: Node3D = e["ear_r"]
	var arm_l: Node3D = e["arm_l"]; var arm_r: Node3D = e["arm_r"]; var broom: Node3D = e["broom"]
	var tail: Node3D = e["tail"]; var leg_l: Node3D = e["leg_l"]; var leg_r: Node3D = e["leg_r"]
	e["walk_t"] = float(e["walk_t"]) + delta * 0.55
	var wt: float = e["walk_t"]
	var tx := home.x + cos(wt) * 4.8; var tz := home.y + sin(wt * 1.2) * 4.0
	var dir := Vector2(tx - root.position.x, tz - root.position.z)
	if dir.length() > 0.05:
		root.rotation.y = lerp_angle(root.rotation.y, atan2(dir.x, dir.y), delta * 4.5)
		_try_step_ground(root, dir.normalized() * minf(dir.length(), 2.4 * delta))
	_keep_clear_of_hero(root, hpos, 2.2)
	var sw := sin(t * 5.8 + phase)
	root.position.y = _sample_ground_y(Vector2(root.position.x, root.position.z))
	upper.position.y = absf(cos(t * 5.8 + phase)) * 0.07
	leg_l.rotation.x = sw * 0.55; leg_r.rotation.x = -sw * 0.55
	arm_l.rotation.x = -sw * 0.45; arm_l.rotation.z = -0.12
	arm_r.rotation.x = sw * 0.25 - 0.14; arm_r.rotation.z = 0.06
	broom.rotation.x = -sw * 0.14
	hair_back.rotation.x = 0.20 + absf(sw) * 0.12; skirt.rotation.z = sw * 0.10
	head.rotation.y = sin(t * 1.4 + phase) * 0.18
	tail.rotation.y = sin(t * 5.8 + phase) * 0.42
	ear_l.rotation.z = pow(maxf(0.0, sin(t * 2.1 + phase * 3.0)), 14.0) * 0.28
	ear_r.rotation.z = -pow(maxf(0.0, sin(t * 1.7 + phase * 5.0 + 1.4)), 14.0) * 0.28

func _anim_zelda_slime(e: Dictionary, root: Node3D, home: Vector2, phase: float, t: float, delta: float, hpos: Vector3, d_hero: float, rt: float) -> void:
	var jelly: Node3D = e["jelly"]; var core: Node3D = e["core"]
	var core_base_y: float = e["core_base_y"]; var tendril: Node3D = e["tendril"]
	var sh: MeshInstance3D = e["shadow"]
	var sc: float = e["scale"]
	var state: String = e["state"]
	var sx := 1.0; var sy := 1.0; var arc_y := 0.0; var tp := 0.0

	if state == "rest":
		e["state_t"] = float(e["state_t"]) - delta
		var br := sin(t * 3.2 + phase)
		sx = 1.0 + br * 0.07; sy = 1.0 - br * 0.07
		root.position.y = _sample_ground_y(Vector2(root.position.x, root.position.z))
		if float(e["state_t"]) <= 0.0 or rt > 0.0:
			var tgt := _pick_wander_target(home, 5.5, t + phase)
			# Reactive Slime AI: leaps TOWARD hero when provoked or hunting nearby!
			if (rt > 0.0 or d_hero < 10.5) and d_hero > 1.8:
				var toward := Vector2(hpos.x - root.position.x, hpos.z - root.position.z).normalized()
				var hop_c := Vector2(root.position.x, root.position.z) + toward * 2.9
				if _sample_ground_y(hop_c) >= _sea_level() + 0.3 and _is_clear_of_trunks(hop_c, 1.4):
					tgt = hop_c
			var d := tgt - Vector2(root.position.x, root.position.z)
			if d.length() > 3.2:
				tgt = Vector2(root.position.x, root.position.z) + d.normalized() * 3.0
			e["hop_start"] = Vector2(root.position.x, root.position.z)
			e["hop_end"] = tgt
			e["hop_u"] = 0.0
			e["state"] = "hop"
	else:
		var spd := 1.35 if rt > 0.0 else 0.92
		e["hop_u"] = float(e["hop_u"]) + delta * spd
		var u: float = e["hop_u"]
		var hs: Vector2 = e["hop_start"]; var he: Vector2 = e["hop_end"]
		var dir := he - hs
		if dir.length() > 0.05:
			root.rotation.y = lerp_angle(root.rotation.y, atan2(dir.x, dir.y), delta * 7.0)
		if u < 0.24:
			# Anticipation squash before launch
			var k := sin((u / 0.24) * PI)
			sx = 1.0 + k * 0.26; sy = 1.0 - k * 0.30; tp = k * 0.40
		elif u < 0.78:
			# Parabolic airborne arc!
			var k := (u - 0.24) / 0.54
			var pos2 := hs.lerp(he, k)
			if _sample_ground_y(pos2) >= _sea_level() + 0.2:
				root.position.x = pos2.x; root.position.z = pos2.y
			arc_y = sin(k * PI) * (1.55 if rt > 0.0 else 1.05)
			sx = 1.0 - sin(k * PI) * 0.20; sy = 1.0 + sin(k * PI) * 0.28; tp = -cos(k * PI) * 0.55
		elif u < 1.0:
			# Landing wobble settle
			var k := (u - 0.78) / 0.22
			var jig := sin(k * TAU * 1.5) * exp(-k * 3.5)
			sx = 1.0 + jig * 0.24; sy = 1.0 - jig * 0.22; tp = jig * 0.65
		else:
			e["state"] = "rest"
			e["state_t"] = (0.75 if d_hero < 10.5 else 1.8) + fmod(absf(sin(t * 2.1 + phase)) * 1.6, 1.6)
		_keep_clear_of_hero(root, hpos, 1.65)
		root.position.y = _sample_ground_y(Vector2(root.position.x, root.position.z)) + arc_y

	sh.position.y = -arc_y + 0.06
	sh.scale = Vector3(1.80 * sc * sx, 1.0, 1.80 * sc * sx) * clampf(1.0 - arc_y * 0.22, 0.45, 1.15)
	jelly.scale = Vector3(sc * sx, sc * sy, sc * sx)
	core.position.y = core_base_y + sin(t * 3.8 + phase) * 0.05
	tendril.rotation.x = tp + sin(t * 4.5 + phase) * 0.14
	tendril.rotation.z = cos(t * 3.6 + phase) * 0.18

func _anim_floating_scarecrow(e: Dictionary, root: Node3D, home: Vector2, phase: float, t: float, delta: float, hpos: Vector3, d_hero: float, rt: float) -> void:
	var float_p: Node3D = e["float_p"]; var head: Node3D = e["head"]
	var arm_l: Node3D = e["arm_l"]; var arm_r: Node3D = e["arm_r"]
	var lantern: Node3D = e["lantern"]; var wisps: Node3D = e["wisps"]

	e["state_t"] = float(e["state_t"]) - delta
	if float(e["state_t"]) <= 0.0:
		if String(e["state"]) == "still":
			e["state"] = "drift"
			e["state_t"] = 4.2 + fmod(t, 2.5)
			e["target"] = _pick_wander_target(home, 6.5, t + phase)
		else:
			e["state"] = "still"
			e["state_t"] = 4.5 + fmod(t, 3.0)

	if String(e["state"]) == "drift" or rt > 0.0:
		var tgt: Vector2 = e["target"]
		var dir := tgt - Vector2(root.position.x, root.position.z)
		if dir.length() > 0.4:
			_try_step_ground(root, dir.normalized() * (2.6 if rt > 0.0 else 1.55) * delta)
			if d_hero > 15.0:
				root.rotation.y = lerp_angle(root.rotation.y, atan2(dir.x, dir.y), delta * 2.4)
		else:
			e["state"] = "still"; e["state_t"] = 4.0
	if d_hero < 15.0:
		# Uncanny slow stare tracking the hero while hovering motionless in the wind
		root.rotation.y = lerp_angle(root.rotation.y, atan2(hpos.x - root.position.x, hpos.z - root.position.z), delta * 2.8)
	_keep_clear_of_hero(root, hpos, 2.6)
	root.position.y = _sample_ground_y(Vector2(root.position.x, root.position.z))

	float_p.position.y = 0.38 + sin(t * 1.9 + phase) * 0.24 + (0.45 if rt > 0.0 else 0.0)
	float_p.rotation.z = sin(t * 1.3 + phase) * 0.09
	float_p.rotation.x = 0.04 + cos(t * 1.1 + phase) * 0.05
	head.rotation.z = 0.16 * sin(t * 1.1 + phase) # Creepy crooked scarecrow head tilt
	head.rotation.y = sin(t * 0.8 + phase) * 0.22
	arm_l.rotation.z = sin(t * 2.6 + phase) * 0.16
	arm_r.rotation.z = -sin(t * 2.6 + phase + 0.5) * 0.18
	lantern.rotation.z = -float_p.rotation.z - arm_l.rotation.z + sin(t * 3.1 + phase) * 0.28
	lantern.rotation.x = cos(t * 2.6 + phase) * 0.18
	wisps.rotation.y = t * (3.2 if rt > 0.0 else 1.3) + phase

func _anim_seelie_spirit(e: Dictionary, root: Node3D, home: Vector2, phase: float, t: float, delta: float, hpos: Vector3, d_hero: float, rt: float) -> void:
	var float_p: Node3D = e["float_p"]; var core: Node3D = e["core"]
	var horn_l: Node3D = e["horn_l"]; var horn_r: Node3D = e["horn_r"]
	var fin_l: Node3D = e["fin_l"]; var fin_r: Node3D = e["fin_r"]; var tail: Node3D = e["tail"]
	# Cozy Seelie AI: attracted gently to nearby lit campfires for magical night ambiance!
	var orbit_c := home
	for cp in _cached_campfires:
		if Vector2(cp.x - root.position.x, cp.z - root.position.z).length() < 18.0:
			orbit_c = Vector2(cp.x, cp.z)
			break
	var tx := orbit_c.x + cos(t * 0.42 + phase) * 2.6
	var tz := orbit_c.y + sin(t * 0.48 + phase) * 2.6
	root.position.x = lerpf(root.position.x, tx, delta * 0.85)
	root.position.z = lerpf(root.position.z, tz, delta * 0.85)
	_keep_clear_of_hero(root, hpos, 0.85)
	root.position.y = _sample_ground_y(Vector2(root.position.x, root.position.z))
	# Gently face the hero when nearby, otherwise face drift direction smoothly — NEVER spin!
	var face_dx := (hpos.x - root.position.x) if d_hero < 12.0 else (tx - root.position.x)
	var face_dz := (hpos.z - root.position.z) if d_hero < 12.0 else (tz - root.position.z)
	if absf(face_dx) + absf(face_dz) > 0.05:
		root.rotation.y = lerp_angle(root.rotation.y, atan2(face_dx, face_dz), delta * 2.2)
	e["spin_ang"] = 0.0
	# Upright serene levitation with gentle bobbing and soft idle sway (NO barrel-roll!)
	var bob := sin(t * 2.0 + phase) * 0.18 + (0.28 * sin(minf(rt, 1.0) * PI) if rt > 0.0 else 0.0)
	float_p.position.y = 1.10 + bob
	float_p.rotation.x = sin(t * 1.3 + phase) * 0.05
	float_p.rotation.z = sin(t * 1.1 + phase) * 0.06
	var cp := 1.0 + sin(t * 3.2 + phase) * 0.06
	core.scale = Vector3(cp, cp, cp)
	var flap := sin(t * 3.8 + phase)
	fin_l.rotation.z = flap * 0.22
	fin_r.rotation.z = -flap * 0.22
	horn_l.rotation.x = sin(t * 2.4 + phase) * 0.10
	horn_r.rotation.x = sin(t * 2.4 + phase + 0.5) * 0.10
	tail.rotation.y = sin(t * 2.6 + phase) * 0.18

func _anim_zelda_cow(e: Dictionary, root: Node3D, home: Vector2, phase: float, t: float, delta: float, hpos: Vector3, d_hero: float, rt: float) -> void:
	var upper: Node3D = e["upper"]; var head: Node3D = e["head"]; var bell: Node3D = e["bell"]; var tail: Node3D = e["tail"]
	var lfl: Node3D = e["leg_fl"]; var lfr: Node3D = e["leg_fr"]; var lbl: Node3D = e["leg_bl"]; var lbr: Node3D = e["leg_br"]

	if rt > 0.0:
		# Startled buck & cowbell jingle
		var hop := absf(sin(rt * 7.0)) * 0.20
		root.position.y = _sample_ground_y(Vector2(root.position.x, root.position.z)) + hop
		head.rotation.x = -0.28; bell.rotation.z = sin(rt * 18.0) * 0.55; tail.rotation.z = sin(rt * 14.0) * 0.55
		lfl.rotation.x = -0.35; lfr.rotation.x = -0.35; lbl.rotation.x = 0.35; lbr.rotation.x = 0.35
		return

	e["state_t"] = float(e["state_t"]) - delta
	if float(e["state_t"]) <= 0.0:
		var prev: String = e["state"]
		if prev == "graze":
			e["state"] = "wander"
			e["state_t"] = 4.5 + fmod(t, 3.0)
			e["target"] = _pick_wander_target(home, 7.0, t + phase)
		elif prev == "wander":
			e["state"] = "rest"
			e["state_t"] = 3.2 + fmod(t, 2.5)
		else:
			e["state"] = "graze"
			e["state_t"] = 4.8 + fmod(t, 3.5)

	var state: String = e["state"]
	if state == "graze":
		lfl.rotation.x = lerpf(lfl.rotation.x, 0.0, delta * 5.0); lfr.rotation.x = lerpf(lfr.rotation.x, 0.0, delta * 5.0)
		lbl.rotation.x = lerpf(lbl.rotation.x, 0.0, delta * 5.0); lbr.rotation.x = lerpf(lbr.rotation.x, 0.0, delta * 5.0)
		upper.position.y = lerpf(upper.position.y, -0.04, delta * 4.0)
		head.rotation.x = lerpf(head.rotation.x, 0.62 + sin(t * 5.8) * 0.09, delta * 3.2)
		head.rotation.y = sin(t * 1.2 + phase) * 0.14
		bell.rotation.z = sin(t * 3.4) * 0.18
		tail.rotation.z = sin(t * 4.2 + phase) * 0.42
		root.position.y = _sample_ground_y(Vector2(root.position.x, root.position.z))
	elif state == "rest":
		lfl.rotation.x = lerpf(lfl.rotation.x, 0.0, delta * 5.0); lfr.rotation.x = lerpf(lfr.rotation.x, 0.0, delta * 5.0)
		lbl.rotation.x = lerpf(lbl.rotation.x, 0.0, delta * 5.0); lbr.rotation.x = lerpf(lbr.rotation.x, 0.0, delta * 5.0)
		upper.position.y = lerpf(upper.position.y, sin(t * 1.6) * 0.02, delta * 4.0)
		head.rotation.x = lerpf(head.rotation.x, sin(t * 4.2) * 0.06, delta * 3.5)
		head.rotation.y = lerpf(head.rotation.y, sin(t * 0.7 + phase) * 0.42, delta * 2.5)
		bell.rotation.z = sin(t * 2.0) * 0.08
		tail.rotation.z = pow(maxf(0.0, sin(t * 1.8 + phase)), 6.0) * 0.65
		root.position.y = _sample_ground_y(Vector2(root.position.x, root.position.z))
	else:
		var tgt: Vector2 = e["target"]
		var dir := tgt - Vector2(root.position.x, root.position.z)
		if dir.length() > 0.4:
			root.rotation.y = lerp_angle(root.rotation.y, atan2(dir.x, dir.y), delta * 2.2)
			if not _try_step_ground(root, dir.normalized() * 1.45 * delta):
				e["state"] = "graze"; e["state_t"] = 4.0
		else:
			e["state"] = "graze"; e["state_t"] = 4.5
		if d_hero < 1.15:
			_keep_clear_of_hero(root, hpos, 1.10)
		root.position.y = _sample_ground_y(Vector2(root.position.x, root.position.z))
		var st := sin(t * 4.0 + phase)
		lfl.rotation.x = st * 0.42; lbr.rotation.x = st * 0.42
		lfr.rotation.x = -st * 0.42; lbl.rotation.x = -st * 0.42
		upper.position.y = absf(cos(t * 4.0 + phase)) * 0.05
		head.rotation.x = lerpf(head.rotation.x, sin(t * 2.0 + phase) * 0.08, delta * 4.0)
		head.rotation.y = sin(t * 1.1 + phase) * 0.20
		bell.rotation.z = st * 0.34
		tail.rotation.z = sin(t * 4.8 + phase) * 0.36

func _anim_retro_zombie(e: Dictionary, root: Node3D, home: Vector2, phase: float, t: float, delta: float, hpos: Vector3, d_hero: float, rt: float) -> void:
	var upper: Node3D = e["upper"]; var head: Node3D = e["head"]
	var arm_l: Node3D = e["arm_l"]; var arm_r: Node3D = e["arm_r"]
	var leg_l: Node3D = e["leg_l"]; var leg_r: Node3D = e["leg_r"]
	e["atk_cd"] = maxf(0.0, float(e.get("atk_cd", 0.0)) - delta)
	var atk_st: String = String(e.get("atk_state", "idle"))

	# Real 3-phase Zombie Melee Attack (Windup -> Slam Swipe -> Recovery!)
	if atk_st == "swing":
		var u := clampf(float(e.get("atk_u", 0.0)) + delta / 0.88, 0.0, 1.0)
		e["atk_u"] = u
		var to_h := Vector2(hpos.x - root.position.x, hpos.z - root.position.z)
		root.rotation.y = lerp_angle(root.rotation.y, atan2(to_h.x, to_h.y), delta * 7.0)
		root.position.y = _sample_ground_y(Vector2(root.position.x, root.position.z))
		if u < 0.36:
			# Windup: rear torso back, hoist both clawed arms high overhead!
			var k := u / 0.36
			upper.rotation.x = lerpf(0.12, -0.34, k)
			head.rotation.x = lerpf(0.0, -0.32, k)
			arm_l.rotation.x = lerpf(-0.14, -1.65, k); arm_l.rotation.z = -0.22 * k
			arm_r.rotation.x = lerpf(-0.14, -1.55, k); arm_r.rotation.z =  0.22 * k
		elif u < 0.64:
			# Strike: explosive downward double-arm lunge & hit emission!
			var k := (u - 0.36) / 0.28
			upper.rotation.x = lerpf(-0.34, 0.44, k)
			head.rotation.x = lerpf(-0.32, 0.24, k)
			arm_l.rotation.x = lerpf(-1.65, 0.45, k); arm_l.rotation.z = -0.10
			arm_r.rotation.x = lerpf(-1.55, 0.40, k); arm_r.rotation.z =  0.10
			if not bool(e.get("atk_hit_done", false)) and k >= 0.38:
				e["atk_hit_done"] = true
				if d_hero <= 2.55:
					var push := (hpos - root.global_position).normalized()
					enemy_attack_hit.emit(14, "Zumbi", push, 0.0)
		else:
			# Recovery back to shambling stance
			var k := (u - 0.64) / 0.36
			upper.rotation.x = lerpf(0.44, 0.12, k)
			head.rotation.x = lerpf(0.24, 0.0, k)
			arm_l.rotation.x = lerpf(0.45, -0.14, k); arm_l.rotation.z = lerpf(-0.10, 0.0, k)
			arm_r.rotation.x = lerpf(0.40, -0.14, k); arm_r.rotation.z = lerpf( 0.10, 0.0, k)
		if u >= 1.0:
			e["atk_state"] = "idle"
			e["atk_cd"] = 1.15
		return

	if d_hero <= 2.25 and float(e["atk_cd"]) <= 0.0 and rt <= 0.0:
		e["atk_state"] = "swing"
		e["atk_u"] = 0.0
		e["atk_hit_done"] = false
		return

	var chase := d_hero < 15.0 and d_hero > 1.35 and rt <= 0.0
	if not chase:
		e["state_t"] = float(e["state_t"]) - delta
		if float(e["state_t"]) <= 0.0:
			e["state_t"] = 4.5 + fmod(t, 3.0)
			e["target"] = _pick_wander_target(home, 6.5, t + phase)
	var tgt := Vector2(hpos.x, hpos.z) if chase else (e["target"] as Vector2)
	var dir := tgt - Vector2(root.position.x, root.position.z)
	if dir.length() > 0.35:
		root.rotation.y = lerp_angle(root.rotation.y, atan2(dir.x, dir.y), delta * 3.6)
		var spd := (2.6 if chase else 1.25) * (0.25 if rt > 0.0 else 1.0)
		if not _try_step_ground(root, dir.normalized() * spd * delta) and not chase:
			e["target"] = _pick_wander_target(home, 6.5, t + phase + 1.7)
	_keep_clear_of_hero(root, hpos, 0.95)
	root.position.y = _sample_ground_y(Vector2(root.position.x, root.position.z))
	var shamble := sin(t * (5.6 if chase else 3.4) + phase)
	leg_l.rotation.x = shamble * 0.52
	leg_r.rotation.x = -shamble * 0.28 + 0.10
	upper.position.y = absf(shamble) * 0.06
	upper.rotation.z = 0.07 + shamble * 0.14; upper.rotation.x = 0.12 + absf(shamble) * 0.06
	head.rotation.z = -0.16 - shamble * 0.18; head.rotation.x = sin(t * 2.2) * 0.12
	var arm_reach := -0.68 if chase else -0.14
	arm_l.rotation.x = sin(t * 4.8 + phase) * 0.26 + arm_reach; arm_l.rotation.z = 0.0
	arm_r.rotation.x = -sin(t * 4.8 + phase) * 0.26 + arm_reach; arm_r.rotation.z = 0.0

func _anim_retro_fox(e: Dictionary, root: Node3D, home: Vector2, phase: float, t: float, delta: float, hpos: Vector3, d_hero: float, rt: float) -> void:
	var upper: Node3D = e["upper"]; var head: Node3D = e["head"]; var tail: Node3D = e["tail"]
	var lfl: Node3D = e["leg_fl"]; var lfr: Node3D = e["leg_fr"]; var lbl: Node3D = e["leg_bl"]; var lbr: Node3D = e["leg_br"]
	var sh: MeshInstance3D = e["shadow"]

	# If hero rushes very close, dart gracefully away through the meadow!
	if rt > 0.0 or d_hero < 2.1:
		var away := Vector2(root.position.x - hpos.x, root.position.z - hpos.z)
		if away.length() < 0.05:
			away = Vector2(1.0, 0.0)
		away = away.normalized()
		root.rotation.y = lerp_angle(root.rotation.y, atan2(away.x, away.y), delta * 7.0)
		_try_step_ground(root, away * 4.2 * delta)
		var st := sin(t * 11.0 + phase)
		var bound := maxf(0.0, cos(t * 11.0 + phase)) * 0.24
		root.position.y = _sample_ground_y(Vector2(root.position.x, root.position.z)) + bound
		sh.position.y = -bound + 0.06
		lfl.rotation.x = st * 0.72; lfr.rotation.x = st * 0.65
		lbl.rotation.x = -st * 0.72; lbr.rotation.x = -st * 0.65
		upper.rotation.x = -st * 0.14; head.rotation.x = 0.0
		tail.rotation.y = sin(t * 10.0) * 0.35; tail.rotation.x = 0.05
		return

	e["state_t"] = float(e["state_t"]) - delta
	if float(e["state_t"]) <= 0.0:
		var prev: String = e["state"]
		if prev == "sniff":
			e["state"] = "pounce" if fmod(absf(sin(t * 3.7 + phase)), 1.0) > 0.55 else "trot"
			e["state_t"] = 1.35 if String(e["state"]) == "pounce" else 3.8 + fmod(t, 2.5)
			e["pounce_u"] = 0.0
			e["target"] = _pick_wander_target(home, 8.0, t + phase)
		elif prev == "pounce":
			e["state"] = "trot"; e["state_t"] = 3.5; e["target"] = _pick_wander_target(home, 8.0, t + phase + 1.3)
		else:
			e["state"] = "sniff"; e["state_t"] = 2.6 + fmod(t, 2.0)

	var state: String = e["state"]
	if state == "sniff":
		# Lowers snout into tall grass sniffing a trail, ears twitching!
		root.position.y = _sample_ground_y(Vector2(root.position.x, root.position.z))
		sh.position.y = 0.06
		lfl.rotation.x = lerpf(lfl.rotation.x, 0.0, delta * 6.0); lfr.rotation.x = lerpf(lfr.rotation.x, 0.0, delta * 6.0)
		lbl.rotation.x = lerpf(lbl.rotation.x, 0.0, delta * 6.0); lbr.rotation.x = lerpf(lbr.rotation.x, 0.0, delta * 6.0)
		upper.rotation.x = lerpf(upper.rotation.x, 0.16, delta * 5.0)
		head.rotation.x = lerpf(head.rotation.x, 0.42 + sin(t * 9.0) * 0.07, delta * 6.0)
		head.rotation.y = sin(t * 2.4 + phase) * 0.38
		tail.rotation.y = sin(t * 4.5 + phase) * 0.28
	elif state == "pounce":
		# Authentic woodland fox crouch -> dive-pounce into meadow grass!
		e["pounce_u"] = clampf(float(e["pounce_u"]) + delta / 1.35, 0.0, 1.0)
		var u: float = e["pounce_u"]
		var leap_y := 0.0
		if u < 0.38:
			# Stealth crouch coiling hind legs
			upper.rotation.x = lerpf(upper.rotation.x, 0.28, delta * 7.0)
			head.rotation.x = -0.18
			lfl.rotation.x = -0.35; lfr.rotation.x = -0.35; lbl.rotation.x = 0.30; lbr.rotation.x = 0.30
			tail.rotation.y = sin(t * 14.0) * 0.20; tail.rotation.x = 0.10
		elif u < 0.82:
			var k := (u - 0.38) / 0.44
			leap_y = sin(k * PI) * 0.92
			var fwd := Vector2(sin(root.rotation.y), cos(root.rotation.y))
			_try_step_ground(root, fwd * 2.8 * delta)
			upper.rotation.x = lerpf(-0.42, 0.55, k)
			head.rotation.x = lerpf(-0.20, 0.35, k)
			lfl.rotation.x = -0.75; lfr.rotation.x = -0.75; lbl.rotation.x = 0.72; lbr.rotation.x = 0.72
			tail.rotation.x = 0.35
		else:
			upper.rotation.x = lerpf(upper.rotation.x, 0.10, delta * 8.0)
			head.rotation.x = 0.30
			lfl.rotation.x = 0.0; lfr.rotation.x = 0.0; lbl.rotation.x = 0.0; lbr.rotation.x = 0.0
		root.position.y = _sample_ground_y(Vector2(root.position.x, root.position.z)) + leap_y
		sh.position.y = -leap_y + 0.06
	else:
		var tgt: Vector2 = e["target"]
		var dir := tgt - Vector2(root.position.x, root.position.z)
		if dir.length() > 0.35:
			root.rotation.y = lerp_angle(root.rotation.y, atan2(dir.x, dir.y), delta * 5.0)
			if not _try_step_ground(root, dir.normalized() * 2.75 * delta):
				e["state"] = "sniff"; e["state_t"] = 2.5
		else:
			e["state"] = "sniff"; e["state_t"] = 2.8
		var st := sin(t * 8.4 + phase)
		var hop := maxf(0.0, cos(t * 8.4 + phase)) * 0.07
		root.position.y = _sample_ground_y(Vector2(root.position.x, root.position.z)) + hop
		sh.position.y = -hop + 0.06
		lfl.rotation.x = st * 0.58; lfr.rotation.x = sin(t * 8.4 + phase + 0.5) * 0.54
		lbl.rotation.x = -st * 0.58; lbr.rotation.x = -sin(t * 8.4 + phase + 0.5) * 0.54
		upper.rotation.x = -st * 0.08; head.rotation.x = 0.0
		head.rotation.y = sin(t * 2.2 + phase) * 0.24
		tail.rotation.y = sin(t * 6.8 + phase) * 0.42; tail.rotation.x = 0.10

func _anim_skeleton_crossbow(e: Dictionary, root: Node3D, home: Vector2, phase: float, t: float, delta: float, hpos: Vector3, d_hero: float, rt: float) -> void:
	var upper: Node3D = e["upper"]; var head: Node3D = e["head"]; var crossbow: Node3D = e["crossbow"]
	var arm_l: Node3D = e["arm_l"]; var arm_r: Node3D = e["arm_r"]
	var leg_l: Node3D = e["leg_l"]; var leg_r: Node3D = e["leg_r"]
	e["atk_cd"] = maxf(0.0, float(e.get("atk_cd", 0.0)) - delta)

	var in_range := d_hero < 16.5 and rt <= 0.0
	if in_range:
		var to_h := Vector2(hpos.x - root.position.x, hpos.z - root.position.z)
		root.rotation.y = lerp_angle(root.rotation.y, atan2(to_h.x, to_h.y), delta * 6.0)
		# Tactical archer spacing: backpedal if hero closes within 4.8m!
		if d_hero < 4.8 and to_h.length() > 0.1:
			_try_step_ground(root, -to_h.normalized() * 1.9 * delta)
			var st_b := sin(t * 7.0 + phase)
			leg_l.rotation.x = -st_b * 0.40; leg_r.rotation.x = st_b * 0.40
		else:
			leg_l.rotation.x = lerpf(leg_l.rotation.x, -0.22, delta * 5.0)
			leg_r.rotation.x = lerpf(leg_r.rotation.x,  0.22, delta * 5.0)
		_keep_clear_of_hero(root, hpos, 0.92)
		root.position.y = _sample_ground_y(Vector2(root.position.x, root.position.z))

		# Real 3-stage Crossbow Cycle: Aim/Draw (0..0.42) -> Fire Physical 3D Bolt! -> Recoil & Reload Crank (0.42..1.0)!
		var u := clampf(float(e.get("atk_u", 0.0)) + delta / 2.05, 0.0, 1.0)
		e["atk_u"] = u
		if u < 0.42:
			var k := u / 0.42
			crossbow.rotation.x = lerpf(0.28, -0.22, k)
			arm_l.rotation.x = lerpf(0.18, -0.32, k); arm_r.rotation.x = lerpf(0.18, -0.32, k)
			upper.rotation.x = lerpf(0.08, -0.05, k)
			head.rotation.y = 0.0
		elif u < 0.58:
			if not bool(e.get("atk_hit_done", false)):
				e["atk_hit_done"] = true
				var shoot_orig := root.global_position + Vector3(0.0, 1.18, 0.0) + Vector3(sin(root.rotation.y), 0.0, cos(root.rotation.y)) * 0.55
				var target_p := hpos + Vector3(0.0, 1.05, 0.0)
				enemy_projectile_fired.emit("enemy_bolt", shoot_orig, (target_p - shoot_orig).normalized(), 15, 22.0, Color("#FFE288"))
			var k := (u - 0.42) / 0.16
			var rec := sin(k * PI)
			crossbow.rotation.x = -0.22 - rec * 0.42
			arm_l.rotation.x = -0.32 - rec * 0.30; arm_r.rotation.x = -0.32 - rec * 0.30
			upper.rotation.x = -0.05 - rec * 0.18
		else:
			# Dip crossbow down & crank bowstring reload!
			var k := (u - 0.58) / 0.42
			var crank := sin(k * PI)
			crossbow.rotation.x = lerpf(-0.22, 0.34, crank)
			arm_l.rotation.x = -0.10 + crank * 0.38
			arm_r.rotation.x = -0.10 + crank * 0.18 + sin(k * TAU * 2.0) * 0.12
			upper.rotation.x = crank * 0.16
		if u >= 1.0:
			e["atk_u"] = 0.0
			e["atk_hit_done"] = false
	else:
		e["atk_u"] = 0.0; e["atk_hit_done"] = false
		e["state_t"] = float(e["state_t"]) - delta
		if float(e["state_t"]) <= 0.0:
			e["state_t"] = 4.5 + fmod(t, 2.5)
			e["target"] = _pick_wander_target(home, 6.5, t + phase)
		var tgt: Vector2 = e["target"]
		var dir := tgt - Vector2(root.position.x, root.position.z)
		if dir.length() > 0.35:
			root.rotation.y = lerp_angle(root.rotation.y, atan2(dir.x, dir.y), delta * 3.8)
			if not _try_step_ground(root, dir.normalized() * 2.1 * delta):
				e["target"] = _pick_wander_target(home, 6.5, t + phase + 2.1)
		_keep_clear_of_hero(root, hpos, 0.92)
		root.position.y = _sample_ground_y(Vector2(root.position.x, root.position.z))
		var st := sin(t * 5.0 + phase)
		leg_l.rotation.x = st * 0.50; leg_r.rotation.x = -st * 0.50
		upper.position.y = absf(cos(t * 5.0 + phase)) * 0.08
		crossbow.rotation.x = sin(t * 2.5 + phase) * 0.08
		arm_l.rotation.x = sin(t * 2.5 + phase) * 0.08; arm_r.rotation.x = sin(t * 2.5 + phase) * 0.08
		head.rotation.y = sin(t * 1.3 + phase) * 0.32

# =========================================================================
# BLUE BIRD LIVING AI: PERCH ON REAL BRANCHES -> FLY -> PECK -> HOP WALK!
# =========================================================================
func _launch_bird_flight(e: Dictionary, root: Node3D, home: Vector2, t: float, phase: float, prefer_branch: bool) -> void:
	var start_p := root.position
	var perches := _get_tree_perches(start_p, 34.0)
	var dest_p := start_p
	var dest_state := "peck"

	if prefer_branch and not perches.is_empty():
		# Pick a different branch at least 3m away so the bird visibly flies between trees!
		var cands: Array[Vector3] = []
		for p in perches:
			if p.distance_to(start_p) > 3.2:
				cands.append(p)
		if cands.is_empty():
			cands = perches
		var idx := int(absf(sin(t * 5.7 + phase * 3.1) * 97.0)) % cands.size()
		dest_p = cands[idx]
		dest_state = "perch"
	else:
		var g_xz := _pick_wander_target(home, 9.0, t + phase * 2.1)
		dest_p = Vector3(g_xz.x, _sample_ground_y(g_xz), g_xz.y)
		dest_state = "peck"

	var dist := start_p.distance_to(dest_p)
	e["fly_from"] = start_p
	e["fly_to"] = dest_p
	e["fly_u"] = 0.0
	e["fly_dur"] = clampf(dist / 5.4, 1.35, 3.8)
	e["fly_arc"] = clampf(1.8 + dist * 0.22, 2.2, 5.2)
	e["dest_state"] = dest_state
	e["state"] = "fly"

func _anim_cute_bird(e: Dictionary, root: Node3D, home: Vector2, phase: float, t: float, delta: float, hpos: Vector3, d_hero: float, rt: float) -> void:
	var rig: Node3D = e["rig"]; var wing_l: Node3D = e["wing_l"]; var wing_r: Node3D = e["wing_r"]; var tail: Node3D = e["tail"]
	var sh: MeshInstance3D = e["shadow"]
	var state: String = e["state"]

	# Startle into flight toward a real tree branch if hero steps right up to it!
	if (state == "peck" or state == "hop_walk") and (rt > 0.0 or d_hero < 2.1):
		_launch_bird_flight(e, root, home, t, phase, true)
		state = "fly"

	if state == "fly":
		var dur: float = maxf(0.5, float(e["fly_dur"]))
		e["fly_u"] = float(e["fly_u"]) + delta / dur
		var u: float = clampf(float(e["fly_u"]), 0.0, 1.0)
		var p0: Vector3 = e["fly_from"]; var p1: Vector3 = e["fly_to"]
		var arc: float = float(e["fly_arc"])
		# Smooth ease-in-out horizontal + graceful parabolic flight arc!
		var su := u * u * (3.0 - 2.0 * u)
		var pos := p0.lerp(p1, su)
		pos.y += sin(u * PI) * arc
		var vel := (pos - root.position) / maxf(delta, 0.001)
		root.position = pos
		if Vector2(vel.x, vel.z).length() > 0.2:
			root.rotation.y = lerp_angle(root.rotation.y, atan2(vel.x, vel.z), delta * 8.0)
		# Rapid songbird flapping burst followed by brief wing-tuck glide!
		var glide_phase := sin(t * 3.8 + phase) > 0.65 and u > 0.25 and u < 0.78
		var flap := sin(t * 26.0 + phase)
		if glide_phase:
			wing_l.rotation.z = lerpf(wing_l.rotation.z, -0.78, delta * 12.0)
			wing_r.rotation.z = lerpf(wing_r.rotation.z,  0.78, delta * 12.0)
		else:
			wing_l.rotation.z = -0.65 - flap * 0.85
			wing_r.rotation.z =  0.65 + flap * 0.85
		rig.rotation.x = clampf(-vel.y * 0.08 + 0.18, -0.35, 0.45)
		rig.rotation.z = sin(u * TAU) * 0.16
		tail.rotation.x = -0.18 + sin(t * 14.0) * 0.12
		var gy := _sample_ground_y(Vector2(pos.x, pos.z))
		sh.position.y = gy - pos.y + 0.06
		sh.visible = (pos.y - gy) < 7.5
		if u >= 1.0:
			root.position = p1
			e["state"] = String(e["dest_state"])
			e["state_t"] = 3.6 + fmod(absf(sin(t * 4.3 + phase)) * 3.2, 3.2)
			rig.rotation.z = 0.0
	elif state == "perch":
		# Perched comfortably on a REAL tree branch: folded wings, head tilt, curious look-around!
		e["state_t"] = float(e["state_t"]) - delta
		wing_l.rotation.z = lerpf(wing_l.rotation.z, 0.0, delta * 8.0)
		wing_r.rotation.z = lerpf(wing_r.rotation.z, 0.0, delta * 8.0)
		var chirp_bob := pow(maxf(0.0, sin(t * 4.2 + phase)), 8.0)
		rig.rotation.x = lerpf(rig.rotation.x, -0.10 * chirp_bob, delta * 6.0)
		rig.rotation.y = sin(t * 1.4 + phase) * 0.48 # Looking around from the branch!
		rig.rotation.z = sin(t * 2.3 + phase) * 0.16 # Cute bird head-tilt
		tail.rotation.x = sin(t * 3.6 + phase) * 0.22
		sh.visible = false
		if float(e["state_t"]) <= 0.0 or rt > 0.0:
			rig.rotation.y = 0.0; rig.rotation.z = 0.0
			var to_branch := fmod(absf(sin(t * 7.1 + phase)), 1.0) > 0.48
			_launch_bird_flight(e, root, home, t, phase, to_branch)
	elif state == "peck":
		# Ground seed-pecking bursts + tail flick!
		e["state_t"] = float(e["state_t"]) - delta
		root.position.y = _sample_ground_y(Vector2(root.position.x, root.position.z))
		sh.position.y = 0.06; sh.visible = true
		var burst := sin(t * 1.8 + phase) > -0.15
		var peck := pow(maxf(0.0, sin(t * 11.0 + phase)), 5.0) if burst else 0.0
		rig.rotation.x = lerpf(rig.rotation.x, peck * 0.68, delta * 14.0)
		rig.rotation.y = 0.0 if burst else sin(t * 3.2 + phase) * 0.55
		wing_l.rotation.z = -peck * 0.18; wing_r.rotation.z = peck * 0.18
		tail.rotation.x = -peck * 0.42
		if float(e["state_t"]) <= 0.0:
			rig.rotation.y = 0.0
			if fmod(absf(sin(t * 6.3 + phase)), 1.0) > 0.42:
				_launch_bird_flight(e, root, home, t, phase, true) # Fly up onto a tree branch!
			else:
				e["state"] = "hop_walk"
				e["state_t"] = 2.6 + fmod(t, 2.0)
				e["target_xz"] = _pick_wander_target(home, 6.5, t + phase)
	else:
		# Brisk little songbird ground hops foraging for seeds
		e["state_t"] = float(e["state_t"]) - delta
		var tgt: Vector2 = e["target_xz"]
		var dir := tgt - Vector2(root.position.x, root.position.z)
		if dir.length() > 0.35:
			root.rotation.y = lerp_angle(root.rotation.y, atan2(dir.x, dir.y), delta * 7.5)
			if not _try_step_ground(root, dir.normalized() * 1.85 * delta):
				e["state"] = "peck"; e["state_t"] = 2.5
		else:
			e["state"] = "peck"; e["state_t"] = 3.0
		var hop := absf(sin(t * 8.5 + phase)) * 0.22
		root.position.y = _sample_ground_y(Vector2(root.position.x, root.position.z)) + hop
		sh.position.y = -hop + 0.06; sh.visible = true
		wing_l.rotation.z = -0.18 if hop > 0.08 else 0.0
		wing_r.rotation.z =  0.18 if hop > 0.08 else 0.0
		rig.rotation.x = 0.12 + hop * 0.45
		tail.rotation.x = sin(t * 8.5 + phase) * 0.25
		if float(e["state_t"]) <= 0.0:
			e["state"] = "peck"; e["state_t"] = 3.0

# =========================================================================
# WOODLAND OWL LIVING AI: HIGH BRANCH PERCH -> SILENT GLIDE BETWEEN TREES!
# =========================================================================
func _anim_retro_owl(e: Dictionary, root: Node3D, home: Vector2, phase: float, t: float, delta: float, hpos: Vector3, d_hero: float, rt: float) -> void:
	var rig: Node3D = e["rig"]; var head: Node3D = e["head"]
	var wing_l: Node3D = e["wing_l"]; var wing_r: Node3D = e["wing_r"]
	var sh: MeshInstance3D = e["shadow"]
	var state: String = e["state"]

	if state == "soar":
		var dur: float = maxf(0.8, float(e["fly_dur"]))
		e["fly_u"] = float(e["fly_u"]) + delta / dur
		var u: float = clampf(float(e["fly_u"]), 0.0, 1.0)
		var p0: Vector3 = e["fly_from"]; var p1: Vector3 = e["fly_to"]
		var su := u * u * (3.0 - 2.0 * u)
		var pos := p0.lerp(p1, su)
		pos.y += sin(u * PI) * float(e["fly_arc"])
		var vel := (pos - root.position) / maxf(delta, 0.001)
		root.position = pos
		if Vector2(vel.x, vel.z).length() > 0.2:
			root.rotation.y = lerp_angle(root.rotation.y, atan2(vel.x, vel.z), delta * 5.0)
		# Broad silent owl glide with slow powerful flaps!
		var flap := sin(t * 6.5 + phase) * 0.62
		wing_l.rotation.z = -0.74 - flap; wing_r.rotation.z = 0.74 + flap
		rig.rotation.x = 0.20; head.rotation.y = sin(t * 1.6) * 0.18; head.rotation.z = 0.0
		var gy := _sample_ground_y(Vector2(pos.x, pos.z))
		sh.position.y = gy - pos.y + 0.06
		sh.visible = (pos.y - gy) < 8.5
		if u >= 1.0:
			root.position = p1
			e["state"] = "perch"
			e["state_t"] = 5.5 + fmod(t, 4.0)
	else:
		e["state_t"] = float(e["state_t"]) - delta
		if d_hero < 16.0:
			root.rotation.y = lerp_angle(root.rotation.y, atan2(hpos.x - root.position.x, hpos.z - root.position.z), delta * 2.5)
		wing_l.rotation.z = lerpf(wing_l.rotation.z, 0.0, delta * 6.0)
		wing_r.rotation.z = lerpf(wing_r.rotation.z, 0.0, delta * 6.0)
		rig.rotation.x = lerpf(rig.rotation.x, 0.0, delta * 5.0)
		# Classic wise owl 110-deg head swivel & curious tilt!
		head.rotation.y = sin(t * 1.1 + phase) * 0.92
		head.rotation.z = sin(t * 1.8 + phase) * 0.24
		sh.visible = (state == "ground_watch")
		if float(e["state_t"]) <= 0.0 or rt > 0.0:
			var perches := _get_tree_perches(root.position, 42.0)
			var dest := root.position + Vector3(cos(t + phase) * 10.0, 2.5, sin(t + phase) * 10.0)
			dest.y = _sample_ground_y(Vector2(dest.x, dest.z)) + 4.5
			if not perches.is_empty():
				var cands: Array[Vector3] = []
				for p in perches:
					if p.distance_to(root.position) > 4.0:
						cands.append(p)
				if cands.is_empty():
					cands = perches
				dest = cands[int(absf(sin(t * 3.3 + phase) * 53.0)) % cands.size()]
			e["fly_from"] = root.position
			e["fly_to"] = dest
			e["fly_u"] = 0.0
			e["fly_dur"] = clampf(root.position.distance_to(dest) / 4.8, 1.8, 4.2)
			e["fly_arc"] = 3.2
			e["state"] = "soar"

func _anim_mushroom_sprite(e: Dictionary, root: Node3D, home: Vector2, phase: float, t: float, delta: float, hpos: Vector3, d_hero: float, rt: float) -> void:
	var rig: Node3D = e["rig"]; var upper: Node3D = e["upper"]; var cap: Node3D = e["cap"]
	var arm_l: Node3D = e["arm_l"]; var arm_r: Node3D = e["arm_r"]
	var leg_l: Node3D = e["leg_l"]; var leg_r: Node3D = e["leg_r"]
	var sh: MeshInstance3D = e["shadow"]
	var sc: float = MOB_SCALES["mushroom_sprite"]

	var hiding := d_hero < 4.6 and rt <= 0.0
	e["hide_t"] = lerpf(float(e["hide_t"]), 1.0 if hiding else 0.0, delta * 7.0)
	var ht: float = e["hide_t"]

	if ht > 0.45:
		# Shy forest mushroom tucks completely down under its cap pretending to be a normal mushroom!
		root.position.y = _sample_ground_y(Vector2(root.position.x, root.position.z))
		sh.position.y = 0.06
		rig.scale = Vector3(sc * (1.0 + ht * 0.14), sc * (1.0 - ht * 0.44), sc * (1.0 + ht * 0.14))
		upper.position.y = -0.18 * ht
		leg_l.rotation.x = 0.0; leg_r.rotation.x = 0.0
		arm_l.rotation.z = 0.0; arm_r.rotation.z = 0.0
		cap.rotation.z = sin(t * 2.0) * 0.03
		return

	rig.scale = Vector3.ONE * sc
	upper.position.y = 0.0
	e["state_t"] = float(e["state_t"]) - delta
	if float(e["state_t"]) <= 0.0:
		e["state_t"] = 3.4 + fmod(t, 2.5)
		e["target"] = _pick_wander_target(home, 6.0, t + phase)
	var tgt: Vector2 = e["target"]
	var dir := tgt - Vector2(root.position.x, root.position.z)
	if dir.length() > 0.35:
		root.rotation.y = lerp_angle(root.rotation.y, atan2(dir.x, dir.y), delta * 5.0)
		if not _try_step_ground(root, dir.normalized() * 2.1 * delta):
			e["target"] = _pick_wander_target(home, 6.0, t + phase + 2.5)
	_keep_clear_of_hero(root, hpos, 2.0)
	var st := sin(t * 7.2 + phase)
	var bounce := absf(cos(t * 7.2 + phase)) * (0.35 if rt > 0.0 else 0.08)
	root.position.y = _sample_ground_y(Vector2(root.position.x, root.position.z)) + bounce
	sh.position.y = -bounce + 0.06
	leg_l.rotation.x = st * 0.56; leg_r.rotation.x = -st * 0.56
	var sq := sin(t * 7.2 + phase - 0.5) * 0.09
	cap.scale = Vector3(1.0 + sq, 1.0 - sq, 1.0 + sq)
	cap.rotation.z = st * 0.10
	arm_l.rotation.z = -0.20 + sin(t * 7.2 + phase) * 0.28
	arm_r.rotation.z =  0.20 - sin(t * 7.2 + phase) * 0.28
	upper.rotation.z = st * 0.08

func _anim_crystal_crab(e: Dictionary, root: Node3D, home: Vector2, phase: float, t: float, delta: float, hpos: Vector3, d_hero: float, rt: float) -> void:
	var shell: Node3D = e["shell"]; var claw_l: Node3D = e["claw_l"]; var claw_r: Node3D = e["claw_r"]
	var legs_l: Node3D = e["legs_l"]; var legs_r: Node3D = e["legs_r"]

	e["state_t"] = float(e["state_t"]) - delta
	if float(e["state_t"]) <= 0.0:
		if String(e["state"]) == "scuttle":
			e["state"] = "rest"; e["state_t"] = 2.6 + fmod(t, 2.0)
		else:
			e["state"] = "scuttle"; e["state_t"] = 3.2 + fmod(t, 2.5)
			e["target"] = _pick_wander_target(home, 6.0, t + phase)

	if d_hero < 8.0 or rt > 0.0:
		# Defensive river-crab stance facing threat with raised snapping pincers!
		root.rotation.y = lerp_angle(root.rotation.y, atan2(hpos.x - root.position.x, hpos.z - root.position.z), delta * 5.0)
		# Sideways defensive sidestep!
		var side := Vector2(cos(root.rotation.y), -sin(root.rotation.y)) * sin(t * 1.4 + phase)
		_try_step_ground(root, side * 1.4 * delta)
		_keep_clear_of_hero(root, hpos, 2.4)
		root.position.y = _sample_ground_y(Vector2(root.position.x, root.position.z))
		var sc := sin(t * 12.0 + phase)
		legs_l.rotation.z = sc * 0.24; legs_r.rotation.z = -sc * 0.24
		shell.rotation.z = sc * 0.06
		var snap := sin(t * 10.5 + phase)
		claw_l.rotation.x = -0.35 + snap * 0.34; claw_l.rotation.y = snap * 0.28
		claw_r.rotation.x = -0.35 - snap * 0.34; claw_r.rotation.y = -snap * 0.28
	elif String(e["state"]) == "scuttle":
		# TRUE SIDEWAYS CRAB SCUTTLE (facing 90 deg from movement direction!)
		var tgt: Vector2 = e["target"]
		var dir := tgt - Vector2(root.position.x, root.position.z)
		if dir.length() > 0.35:
			root.rotation.y = lerp_angle(root.rotation.y, atan2(dir.x, dir.y) + PI * 0.5, delta * 4.5)
			if not _try_step_ground(root, dir.normalized() * 1.85 * delta):
				e["state"] = "rest"; e["state_t"] = 2.4
		else:
			e["state"] = "rest"; e["state_t"] = 2.5
		root.position.y = _sample_ground_y(Vector2(root.position.x, root.position.z))
		var sc := sin(t * 13.0 + phase)
		legs_l.rotation.z = sc * 0.28; legs_r.rotation.z = -sc * 0.28
		shell.rotation.z = sc * 0.07
		claw_l.rotation.x = -0.10 + sin(t * 4.0) * 0.10; claw_r.rotation.x = -0.10 - sin(t * 4.0) * 0.10
	else:
		# Tucking low resting calmly on sandy riverbank
		root.position.y = _sample_ground_y(Vector2(root.position.x, root.position.z))
		legs_l.rotation.z = lerpf(legs_l.rotation.z, 0.0, delta * 6.0)
		legs_r.rotation.z = lerpf(legs_r.rotation.z, 0.0, delta * 6.0)
		shell.rotation.z = sin(t * 1.8 + phase) * 0.02
		claw_l.rotation.x = lerpf(claw_l.rotation.x, 0.05, delta * 5.0)
		claw_r.rotation.x = lerpf(claw_r.rotation.x, 0.05, delta * 5.0)

# =========================================================================
# 14. CAVE SPIDER AI (8-Leg Skitter -> Telegraph Hiss -> Pounce OR Venom Spit!)
# =========================================================================
func _anim_cave_spider(e: Dictionary, root: Node3D, home: Vector2, phase: float, t: float, delta: float, hpos: Vector3, d_hero: float, rt: float) -> void:
	var rig: Node3D = e["rig"]; var abd: Node3D = e["abdomen"]; var head: Node3D = e["head"]
	var ll1: Node3D = e["legs_l1"]; var ll2: Node3D = e["legs_l2"]
	var lr1: Node3D = e["legs_r1"]; var lr2: Node3D = e["legs_r2"]
	var sh: MeshInstance3D = e["shadow"]
	var is_ug := bool(e.get("underground", false))
	var base_y := float(e.get("home_y", root.position.y)) if is_ug else _sample_ground_y(Vector2(root.position.x, root.position.z))
	e["atk_cd"] = maxf(0.0, float(e.get("atk_cd", 0.0)) - delta)
	var atk_st: String = String(e.get("atk_state", "idle"))

	if atk_st == "pounce":
		var u := clampf(float(e.get("atk_u", 0.0)) + delta / 0.86, 0.0, 1.0)
		e["atk_u"] = u
		var leap_y := 0.0
		if u < 0.30:
			# Coil abdomen & hiss rearing front legs!
			var k := u / 0.30
			rig.rotation.x = lerpf(0.0, -0.34, k)
			abd.rotation.x = lerpf(0.0, 0.25, k)
			ll1.rotation.z = 0.35 * k; lr1.rotation.z = -0.35 * k
		elif u < 0.78:
			var k := (u - 0.30) / 0.48
			leap_y = sin(k * PI) * 0.88
			var pdir: Vector2 = e.get("pounce_dir", Vector2.ZERO) as Vector2
			if pdir.length_squared() > 0.01:
				if is_ug:
					_try_step_underground(root, pdir * 5.6 * delta)
				else:
					_try_step_ground(root, pdir * 5.6 * delta)
			rig.rotation.x = lerpf(-0.34, 0.28, k)
			ll1.rotation.z = 0.45; lr1.rotation.z = -0.45
			ll2.rotation.z = -0.35; lr2.rotation.z = 0.35
			if not bool(e.get("atk_hit_done", false)) and d_hero < 2.2:
				e["atk_hit_done"] = true
				enemy_attack_hit.emit(16, "Aranha das Cavernas", (hpos - root.global_position).normalized(), 2.2)
		else:
			var k := (u - 0.78) / 0.22
			rig.rotation.x = lerpf(0.28, 0.0, k); abd.rotation.x = lerpf(0.25, 0.0, k)
		root.position.y = (float(e.get("home_y", root.position.y)) if is_ug else _sample_ground_y(Vector2(root.position.x, root.position.z))) + leap_y
		sh.position.y = -leap_y + 0.06
		if u >= 1.0:
			e["atk_state"] = "idle"; e["atk_cd"] = 1.6
		return
	elif atk_st == "spit":
		var u := clampf(float(e.get("atk_u", 0.0)) + delta / 0.76, 0.0, 1.0)
		e["atk_u"] = u
		var to_h := Vector2(hpos.x - root.position.x, hpos.z - root.position.z)
		root.rotation.y = lerp_angle(root.rotation.y, atan2(to_h.x, to_h.y), delta * 8.0)
		root.position.y = base_y
		rig.rotation.x = -sin(u * PI) * 0.26
		head.rotation.x = -sin(u * PI) * 0.35
		if not bool(e.get("atk_hit_done", false)) and u >= 0.46:
			e["atk_hit_done"] = true
			var orig := root.global_position + Vector3(0.0, 0.55, 0.0) + Vector3(sin(root.rotation.y), 0.0, cos(root.rotation.y)) * 0.55
			var dir3 := ((hpos + Vector3(0.0, 0.95, 0.0)) - orig).normalized() + Vector3(0.0, 0.08, 0.0)
			enemy_projectile_fired.emit("enemy_venom", orig, dir3.normalized(), 12, 16.5, Color("#76F05A"))
		if u >= 1.0:
			e["atk_state"] = "idle"; e["atk_cd"] = 2.4
		return

	var aggro := d_hero < 13.5 and absf(hpos.y - root.position.y) < 5.5 and rt <= 0.0
	if aggro:
		var to_h := Vector2(hpos.x - root.position.x, hpos.z - root.position.z)
		root.rotation.y = lerp_angle(root.rotation.y, atan2(to_h.x, to_h.y), delta * 6.5)
		if float(e["atk_cd"]) <= 0.0:
			if d_hero <= 5.2:
				e["atk_state"] = "pounce"; e["atk_u"] = 0.0; e["atk_hit_done"] = false
				e["pounce_dir"] = to_h.normalized()
				return
			elif d_hero <= 11.5:
				e["atk_state"] = "spit"; e["atk_u"] = 0.0; e["atk_hit_done"] = false
				return
		if to_h.length() > 1.8:
			var step := to_h.normalized() * 3.1 * delta
			if is_ug:
				_try_step_underground(root, step)
			else:
				_try_step_ground(root, step)
	else:
		e["state_t"] = float(e["state_t"]) - delta
		if float(e["state_t"]) <= 0.0:
			e["state_t"] = 2.8 + fmod(t, 2.2)
			var ang := fmod(t * 2.1 + phase * 3.3, TAU)
			e["target"] = home + Vector2(cos(ang), sin(ang)) * 3.6
		var tgt: Vector2 = e["target"]
		var dir := tgt - Vector2(root.position.x, root.position.z)
		if dir.length() > 0.35:
			root.rotation.y = lerp_angle(root.rotation.y, atan2(dir.x, dir.y), delta * 5.0)
			var step := dir.normalized() * 1.9 * delta
			if is_ug:
				_try_step_underground(root, step)
			else:
				_try_step_ground(root, step)

	_keep_clear_of_hero(root, hpos, 0.90)
	root.position.y = float(e.get("home_y", root.position.y)) if is_ug else _sample_ground_y(Vector2(root.position.x, root.position.z))
	sh.position.y = 0.06
	var sk := sin(t * (14.5 if aggro else 8.5) + phase)
	ll1.rotation.z = sk * 0.28; lr2.rotation.z = -sk * 0.28
	ll2.rotation.z = -sk * 0.28; lr1.rotation.z = sk * 0.28
	abd.rotation.x = sin(t * 3.8 + phase) * 0.09
	rig.rotation.x = lerpf(rig.rotation.x, 0.0, delta * 8.0)

# =========================================================================
# 15. DEMOGU MELTDOWN SENTRY AI (Citadel Guard -> Spear Windup -> Thrust Lunge!)
# =========================================================================
func _anim_demogu_sentry(e: Dictionary, root: Node3D, home: Vector2, phase: float, t: float, delta: float, hpos: Vector3, d_hero: float, rt: float) -> void:
	var upper: Node3D = e["upper"]; var head: Node3D = e["head"]
	var arm_sp: Node3D = e["arm_spear"]; var spear: Node3D = e["spear"]; var arm_l: Node3D = e["arm_l"]
	var leg_l: Node3D = e["leg_l"]; var leg_r: Node3D = e["leg_r"]
	e["atk_cd"] = maxf(0.0, float(e.get("atk_cd", 0.0)) - delta)
	var atk_st: String = String(e.get("atk_state", "idle"))
	var base_y: float = float(e.get("home_y", root.position.y))

	if atk_st == "thrust":
		var u := clampf(float(e.get("atk_u", 0.0)) + delta / 0.96, 0.0, 1.0)
		e["atk_u"] = u
		var to_h := Vector2(hpos.x - root.position.x, hpos.z - root.position.z)
		root.rotation.y = lerp_angle(root.rotation.y, atan2(to_h.x, to_h.y), delta * 6.0)
		if u < 0.40:
			# Telegraph: coil spear arm far back & tilt corroded iron spear level forward!
			var k := u / 0.40
			upper.rotation.y = lerpf(0.0, -0.48, k)
			upper.rotation.x = lerpf(0.0, -0.14, k)
			arm_sp.rotation.x = lerpf(-0.15, -0.85, k)
			spear.rotation.x = lerpf(0.0, 1.18, k)
			arm_l.rotation.x = lerpf(0.0, -0.45, k)
		elif u < 0.68:
			# Explosive forward spear lunge!
			var k := (u - 0.40) / 0.28
			if to_h.length() > 1.25:
				_try_step_underground(root, to_h.normalized() * 4.4 * delta)
			upper.rotation.y = lerpf(-0.48, 0.36, k)
			upper.rotation.x = lerpf(-0.14, 0.24, k)
			arm_sp.rotation.x = lerpf(-0.85, 0.55, k)
			spear.rotation.x = lerpf(1.18, 0.95, k)
			if not bool(e.get("atk_hit_done", false)) and k >= 0.35:
				e["atk_hit_done"] = true
				if d_hero <= 3.35:
					enemy_attack_hit.emit(26, "Sentinela Demogu", (hpos - root.global_position).normalized(), 0.0)
		else:
			var k := (u - 0.68) / 0.32
			upper.rotation.y = lerpf(0.36, 0.0, k); upper.rotation.x = lerpf(0.24, 0.0, k)
			arm_sp.rotation.x = lerpf(0.55, -0.15, k); spear.rotation.x = lerpf(0.95, 0.0, k)
			arm_l.rotation.x = lerpf(-0.45, 0.0, k)
		root.position.y = base_y
		if u >= 1.0:
			e["atk_state"] = "idle"; e["atk_cd"] = 1.45
		return

	var aggro := d_hero < 13.5 and absf(hpos.y - root.position.y) < 5.0 and rt <= 0.0
	if aggro and d_hero <= 3.2 and float(e["atk_cd"]) <= 0.0:
		e["atk_state"] = "thrust"; e["atk_u"] = 0.0; e["atk_hit_done"] = false
		return

	var moving := false
	if aggro:
		var to_h := Vector2(hpos.x - root.position.x, hpos.z - root.position.z)
		root.rotation.y = lerp_angle(root.rotation.y, atan2(to_h.x, to_h.y), delta * 4.2)
		if to_h.length() > 2.4:
			moving = _try_step_underground(root, to_h.normalized() * 2.25 * delta)
	else:
		e["state_t"] = float(e["state_t"]) - delta
		if float(e["state_t"]) <= 0.0:
			e["state_t"] = 3.8 + fmod(t, 2.5)
			var a := fmod(t * 1.3 + phase * 2.7, TAU)
			e["target"] = home + Vector2(cos(a), sin(a)) * 3.2
		var dir := (e["target"] as Vector2) - Vector2(root.position.x, root.position.z)
		if dir.length() > 0.45:
			root.rotation.y = lerp_angle(root.rotation.y, atan2(dir.x, dir.y), delta * 2.8)
			moving = _try_step_underground(root, dir.normalized() * 1.25 * delta)

	_keep_clear_of_hero(root, hpos, 1.05)
	root.position.y = base_y
	if moving:
		var st := sin(t * (5.2 if aggro else 3.2) + phase)
		leg_l.rotation.x = st * 0.46; leg_r.rotation.x = -st * 0.46
		upper.position.y = absf(cos(t * (5.2 if aggro else 3.2) + phase)) * 0.06
		arm_sp.rotation.x = -0.22 + st * 0.16; spear.rotation.x = 0.25 if aggro else 0.0
		arm_l.rotation.x = -st * 0.30
	else:
		leg_l.rotation.x = lerpf(leg_l.rotation.x, 0.0, delta * 6.0)
		leg_r.rotation.x = lerpf(leg_r.rotation.x, 0.0, delta * 6.0)
		upper.position.y = sin(t * 2.0 + phase) * 0.03
		arm_sp.rotation.x = lerpf(arm_sp.rotation.x, -0.15, delta * 5.0)
		spear.rotation.x = lerpf(spear.rotation.x, 0.0, delta * 5.0)
	head.rotation.y = sin(t * 1.4 + phase) * 0.24

# =========================================================================
# 16. DEMOGU MUTATED SKULKER AI (Strafes & Peeks -> Charges Orb -> Hurls Plasma!)
# =========================================================================
func _anim_demogu_skulker(e: Dictionary, root: Node3D, home: Vector2, phase: float, t: float, delta: float, hpos: Vector3, d_hero: float, rt: float) -> void:
	var upper: Node3D = e["upper"]; var head: Node3D = e["head"]
	var orb: Node3D = e["orb"]; var claw: Node3D = e["arm_claw"]
	var leg_l: Node3D = e["leg_l"]; var leg_r: Node3D = e["leg_r"]
	e["atk_cd"] = maxf(0.0, float(e.get("atk_cd", 0.0)) - delta)
	var base_y: float = float(e.get("home_y", root.position.y))
	var atk_st: String = String(e.get("atk_state", "idle"))

	if atk_st == "cast":
		var u := clampf(float(e.get("atk_u", 0.0)) + delta / 1.15, 0.0, 1.0)
		e["atk_u"] = u
		var to_h := Vector2(hpos.x - root.position.x, hpos.z - root.position.z)
		root.rotation.y = lerp_angle(root.rotation.y, atan2(to_h.x, to_h.y), delta * 7.0)
		root.position.y = base_y
		if u < 0.56:
			var k := u / 0.56
			var sc_o := 1.0 + k * 0.55
			orb.scale = Vector3(sc_o, sc_o, sc_o)
			upper.rotation.x = lerpf(0.0, -0.22, k)
			claw.rotation.x = lerpf(0.0, -0.95, k)
		else:
			if not bool(e.get("atk_hit_done", false)):
				e["atk_hit_done"] = true
				var orig := root.global_position + Vector3(0.0, 0.82, 0.0) + Vector3(sin(root.rotation.y), 0.0, cos(root.rotation.y)) * 0.5
				var d3 := ((hpos + Vector3(0.0, 1.0, 0.0)) - orig).normalized()
				enemy_projectile_fired.emit("enemy_plasma", orig, d3, 20, 17.5, Color("#F044FF"))
			var k := (u - 0.56) / 0.44
			orb.scale = Vector3.ONE.lerp(Vector3(1.2, 1.2, 1.2), 1.0 - k)
			upper.rotation.x = lerpf(0.32, 0.0, k)
			claw.rotation.x = lerpf(0.45, 0.0, k)
		if u >= 1.0:
			e["atk_state"] = "idle"; e["atk_cd"] = 2.2
			orb.scale = Vector3.ONE
		return

	var aggro := d_hero < 15.0 and absf(hpos.y - root.position.y) < 5.5 and rt <= 0.0
	if aggro:
		var to_h := Vector2(hpos.x - root.position.x, hpos.z - root.position.z)
		root.rotation.y = lerp_angle(root.rotation.y, atan2(to_h.x, to_h.y), delta * 6.0)
		if d_hero < 2.2 and float(e["atk_cd"]) <= 0.0:
			# Cornered mutated claw swipe!
			e["atk_cd"] = 1.2
			claw.rotation.x = -1.1
			enemy_attack_hit.emit(16, "Skulker Demogu", (hpos - root.global_position).normalized(), 0.0)
		elif d_hero < 5.0 and to_h.length() > 0.1:
			# Skulks backward nervously away from melee!
			_try_step_underground(root, -to_h.normalized() * 2.4 * delta)
		elif d_hero <= 13.5 and float(e["atk_cd"]) <= 0.0:
			e["atk_state"] = "cast"; e["atk_u"] = 0.0; e["atk_hit_done"] = false
			return
		else:
			# Eerie lateral strafe!
			var side := Vector2(-to_h.y, to_h.x).normalized() * sin(t * 1.6 + phase)
			_try_step_underground(root, side * 1.6 * delta)
	else:
		var ang := t * 0.7 + phase
		var tgt := home + Vector2(cos(ang), sin(ang)) * 2.4
		var dir := tgt - Vector2(root.position.x, root.position.z)
		if dir.length() > 0.35:
			root.rotation.y = lerp_angle(root.rotation.y, atan2(dir.x, dir.y), delta * 4.0)
			_try_step_underground(root, dir.normalized() * 1.35 * delta)

	_keep_clear_of_hero(root, hpos, 0.90)
	root.position.y = base_y
	var sk := sin(t * 6.8 + phase)
	leg_l.rotation.x = sk * 0.44; leg_r.rotation.x = -sk * 0.44
	upper.position.y = absf(cos(t * 6.8 + phase)) * 0.06
	var p := 1.0 + sin(t * 4.5 + phase) * 0.12
	orb.scale = Vector3(p, p, p)
	claw.rotation.x = lerpf(claw.rotation.x, -0.22 + sin(t * 3.4 + phase) * 0.18, delta * 6.0)
	head.rotation.z = sin(t * 2.4 + phase) * 0.14

# =========================================================================
# 17. DEMOGU BLIND SCREECHER AI (Sound-Reactive Bat Flyer -> Sonic Rings!)
# =========================================================================
func _anim_demogu_screecher(e: Dictionary, root: Node3D, home: Vector2, phase: float, t: float, delta: float, hpos: Vector3, d_hero: float, rt: float) -> void:
	var rig: Node3D = e["rig"]; var head: Node3D = e["head"]
	var wing_l: Node3D = e["wing_l"]; var wing_r: Node3D = e["wing_r"]; var tail: Node3D = e["tail"]
	var sh: MeshInstance3D = e["shadow"]
	e["atk_cd"] = maxf(0.0, float(e.get("atk_cd", 0.0)) - delta)
	e["alert_t"] = maxf(0.0, float(e.get("alert_t", 0.0)) - delta)

	# Blind bat detects hero within 9.5m (footsteps!) OR alerted by loud sounds up to 20m!
	if d_hero < 9.5 and absf(hpos.y - root.position.y) < 7.5:
		e["alert_t"] = maxf(float(e["alert_t"]), 2.5)
		e["heard_pos"] = hpos

	var alerted := float(e["alert_t"]) > 0.0 and rt <= 0.0
	var base_y: float = float(e.get("home_y", root.position.y))
	var hover_y := base_y + 2.5 + sin(t * 2.8 + phase) * 0.45
	var atk_st: String = String(e.get("atk_state", "orbit"))

	if atk_st == "screech":
		var u := clampf(float(e.get("atk_u", 0.0)) + delta / 0.92, 0.0, 1.0)
		e["atk_u"] = u
		var heard: Vector3 = e.get("heard_pos", hpos) as Vector3
		var to_h := Vector2(heard.x - root.position.x, heard.z - root.position.z)
		root.rotation.y = lerp_angle(root.rotation.y, atan2(to_h.x, to_h.y), delta * 8.0)
		root.position.y = lerpf(root.position.y, base_y + 2.2, delta * 5.0)
		var fl := sin(t * 22.0 + phase)
		wing_l.rotation.y = fl * 0.52; wing_r.rotation.y = -fl * 0.52
		rig.rotation.x = -sin(u * PI) * 0.34
		head.rotation.x = -sin(u * PI) * 0.48
		if not bool(e.get("atk_hit_done", false)) and u >= 0.48:
			e["atk_hit_done"] = true
			var orig := root.global_position + Vector3(0.0, 0.65, 0.0) + Vector3(sin(root.rotation.y), 0.0, cos(root.rotation.y)) * 0.6
			var d3 := ((heard + Vector3(0.0, 0.95, 0.0)) - orig).normalized()
			enemy_projectile_fired.emit("enemy_sonic", orig, d3, 19, 15.0, Color("#E456FF"))
		if u >= 1.0:
			e["atk_state"] = "orbit"; e["atk_cd"] = 2.6
		sh.position.y = base_y - root.position.y + 0.06
		return

	if alerted:
		var heard: Vector3 = e.get("heard_pos", hpos) as Vector3
		var to_h := Vector2(heard.x - root.position.x, heard.z - root.position.z)
		root.rotation.y = lerp_angle(root.rotation.y, atan2(to_h.x, to_h.y), delta * 6.0)
		if to_h.length() > 6.0:
			var step := to_h.normalized() * 3.4 * delta
			root.position.x += step.x; root.position.z += step.y
		if d_hero <= 13.5 and float(e["atk_cd"]) <= 0.0:
			e["atk_state"] = "screech"; e["atk_u"] = 0.0; e["atk_hit_done"] = false
			return
	else:
		# Calm subterranean figure-8 ceiling patrol listening for sound!
		var ox := home.x + cos(t * 0.85 + phase) * 3.4
		var oz := home.y + sin(t * 1.15 + phase) * 2.8
		var dir := Vector2(ox - root.position.x, oz - root.position.z)
		if dir.length() > 0.15:
			root.rotation.y = lerp_angle(root.rotation.y, atan2(dir.x, dir.y), delta * 4.0)
			root.position.x = lerpf(root.position.x, ox, delta * 1.8)
			root.position.z = lerpf(root.position.z, oz, delta * 1.8)

	root.position.y = lerpf(root.position.y, hover_y, delta * 4.0)
	sh.position.y = base_y - root.position.y + 0.06
	var flap := sin(t * (14.0 if alerted else 9.5) + phase)
	wing_l.rotation.y = -0.18 + flap * 0.68
	wing_r.rotation.y =  0.18 - flap * 0.68
	rig.rotation.x = 0.16 + flap * 0.08
	head.rotation.y = sin(t * 3.2 + phase) * 0.35
	tail.rotation.x = sin(t * 6.5 + phase) * 0.25

