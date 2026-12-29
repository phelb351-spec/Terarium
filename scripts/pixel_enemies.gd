class_name PixelEnemies
extends Node3D

# =========================================================================
# TERARIUM v0.14 — 13 FULLY ARTICULATED 3D GAUSSIAN SPLAT CREATURES!
# Every single creature is built from CLOSED, SEPARATED 3D anatomical bones
# with true parent-child skeletal hierarchies (hair_back -> head, broom -> arm_r,
# lantern -> arm_lantern / arm_l, spinning clockwork gears, 4 quadruped legs,
# spreading wings, snapping crab claws!) and rich multi-state animations!
# =========================================================================

var enemies: Array[Dictionary] = []
var hero_ref: Node3D
var world_ref: InfiniteWorld
var _splat_shader: Shader
var _shadow_mat: ShaderMaterial
var _shadow_quad: PlaneMesh
var _spawned_chunks: Dictionary = {}
const MAX_DYNAMIC_CREATURES := 12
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

	# --- PRADO ESMERALDA & LAKEFRONT ---
	_spawn_zelda_slime(Vector2(-11.5, 45.5), 0.0)
	_spawn_seelie_spirit(Vector2(-14.5, 48.0), 0.0)
	_spawn_fox_witch(Vector2(-23.5, 49.0), 0.4)
	_spawn_cute_bird(Vector2(-16.5, 53.5), 0.7)
	_spawn_zelda_cow(Vector2(-29.5, 55.0), 1.1)
	_spawn_retro_fox(Vector2(-26.0, 41.5), 1.8)
	_spawn_mushroom_sprite(Vector2(-19.0, 39.5), 2.4)

	# --- FLORESTA DOS PINHEIROS & WESTERN TRAIL ---
	_spawn_floating_scarecrow(Vector2(-35.5, 36.5), 0.8)
	_spawn_retro_owl(Vector2(-39.5, 48.5), 1.3)
	_spawn_retro_zombie(Vector2(-48.5, 34.0), 0.5)

	# --- WATERFALL COVE, CLIFFS & ANCIENT RUINS ---
	_spawn_mech_golem(Vector2(-44.0, 43.0), 0.0)
	_spawn_skeleton_crossbow(Vector2(-53.0, 42.5), 1.6)
	_spawn_crystal_crab(Vector2(-10.5, 36.0), 0.9)

	# Secondary distant landmark spawns
	_spawn_mech_golem(Vector2(-104.0, -24.0), 2.1)
	_spawn_seelie_spirit(Vector2(-6.0, -72.0), 1.9)

func _make_splat_mat() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _splat_shader
	m.set_shader_parameter("sun_dir", WorldMath.SUN_DIR)
	m.set_shader_parameter("dither_amount", 0.82)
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

func _attach_child_bone(child: Node3D, new_parent: Node3D) -> void:
	# True hierarchical bone parenting: preserves exact world-relative offset from new_parent's pivot!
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
	var dx := root.position.x - hpos.x
	var dz := root.position.z - hpos.z
	var d2 := dx * dx + dz * dz
	if d2 < min_dist * min_dist and d2 > 0.0001:
		var d := sqrt(d2)
		var push := (min_dist - d)
		root.position.x += (dx / d) * push
		root.position.z += (dz / d) * push

# =========================================================================
# 1. ANCIENT MECHANICAL GOLEM (10 hierarchical bones + spinning gears + swinging lantern!)
# =========================================================================
func _spawn_mech_golem(pos_xz: Vector2, phase: float, is_dynamic := false) -> void:
	var root := Node3D.new()
	root.name = "AncientMechGolem"
	root.position = Vector3(pos_xz.x, _sample_ground_y(pos_xz), pos_xz.y)
	add_child(root)

	var mat := _make_splat_mat()
	var sh := _add_contact_shadow(root, 1.55, 1.35)
	var rig := Node3D.new()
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

	# Parent lantern directly to arm_lantern hand BEFORE moving upper group!
	_attach_child_bone(lantern, arm_lantern)
	for p: Node3D in [torso, gear_f, gear_b, head, bell, arm_heavy, arm_lantern]:
		_reparent_under_zero_group(p, upper)

	enemies.append({
		"type": "mech_golem", "root": root, "home": pos_xz, "phase": phase, "dynamic": is_dynamic,
		"mat": mat, "shadow": sh, "upper": upper, "gear_f": gear_f, "gear_b": gear_b,
		"head": head, "bell": bell, "arm_heavy": arm_heavy, "arm_lantern": arm_lantern,
		"lantern": lantern, "leg_l": leg_l, "leg_r": leg_r,
		"react_timer": 0.0, "walk_t": phase,
	})

# =========================================================================
# 2. CHIBI FOX WITCH (12 hierarchical bones: free hair_back, waving arm_l, broom -> arm_r!)
# =========================================================================
func _spawn_fox_witch(pos_xz: Vector2, phase: float, is_dynamic := false) -> void:
	var root := Node3D.new()
	root.name = "ChibiFoxWitch"
	root.position = Vector3(pos_xz.x, _sample_ground_y(pos_xz), pos_xz.y)
	add_child(root)

	var mat := _make_splat_mat()
	var sh := _add_contact_shadow(root, 0.90, 0.85)
	var rig := Node3D.new()
	root.add_child(rig)
	var parts := SplatBuilder.load_tsplat("res://assets/splats/fox_witch.tsplat", rig, mat)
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

	# True hierarchical parenting: ears & flowing back hair follow head; broom follows right hand!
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
# 3. ZELDA-STYLE SLIME
# =========================================================================
func _spawn_zelda_slime(pos_xz: Vector2, phase: float, is_dynamic := false) -> void:
	var root := Node3D.new()
	root.name = "ZeldaSlime"
	root.position = Vector3(pos_xz.x, _sample_ground_y(pos_xz), pos_xz.y)
	add_child(root)

	var mat := _make_splat_mat()
	var sh := _add_contact_shadow(root, 0.96, 0.96)
	var jelly := Node3D.new()
	root.add_child(jelly)
	var parts := SplatBuilder.load_tsplat("res://assets/splats/zelda_slime.tsplat", jelly, mat)
	var core := _get_part(parts, "core", jelly)
	var tendril := _get_part(parts, "tendril", jelly)

	enemies.append({
		"type": "zelda_slime", "root": root, "home": pos_xz, "phase": phase, "dynamic": is_dynamic,
		"mat": mat, "shadow": sh, "jelly": jelly, "core": core, "core_base_y": core.position.y,
		"tendril": tendril, "react_timer": 0.0, "jump_t": fmod(phase * 0.37, 1.0),
	})

# =========================================================================
# 4. MAGICAL FLOATING SCARECROW (Separate fluttering sleeves + pendulum lantern!)
# =========================================================================
func _spawn_floating_scarecrow(pos_xz: Vector2, phase: float, is_dynamic := false) -> void:
	var root := Node3D.new()
	root.name = "FloatingScarecrow"
	root.position = Vector3(pos_xz.x, _sample_ground_y(pos_xz), pos_xz.y)
	add_child(root)

	var mat := _make_splat_mat()
	var sh := _add_contact_shadow(root, 1.05, 0.95)
	var float_p := Node3D.new()
	float_p.position = Vector3(0.0, 0.52, 0.0)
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
		var wr := 1.25 + float(wi % 2) * 0.25
		var wy := -0.45 + float(wi % 3) * 0.42
		var wc := Color(0.55, 0.92, 1.0) if (wi % 2 == 0) else Color(1.0, 0.88, 0.36)
		sw.add_splat(Vector3(cos(a) * wr, wy, sin(a) * wr), 0.10, 0.10, Vector3.UP, wc, true)
	sw.build(wisps, mat, "WispSplats")

	enemies.append({
		"type": "floating_scarecrow", "root": root, "home": pos_xz, "phase": phase, "dynamic": is_dynamic,
		"mat": mat, "shadow": sh, "float_p": float_p,
		"head": _get_part(parts, "head", float_p),
		"arm_l": arm_l, "arm_r": arm_r, "lantern": lantern,
		"wisps": wisps, "react_timer": 0.0,
	})

# =========================================================================
# 5. SEELIE SPIRIT
# =========================================================================
func _spawn_seelie_spirit(pos_xz: Vector2, phase: float, is_dynamic := false) -> void:
	var root := Node3D.new()
	root.name = "SeelieSpirit"
	root.position = Vector3(pos_xz.x, _sample_ground_y(pos_xz), pos_xz.y)
	add_child(root)

	var mat := _make_splat_mat()
	var sh := _add_contact_shadow(root, 0.65, 0.65)
	var float_p := Node3D.new()
	float_p.position = Vector3(0.0, 1.35, 0.0)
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
# 6. ZELDA-STYLE COW (True 4-leg diagonal walk + deep head grass-grazing + cowbell!)
# =========================================================================
func _spawn_zelda_cow(pos_xz: Vector2, phase: float, is_dynamic := false) -> void:
	var root := Node3D.new()
	root.name = "ZeldaCow"
	root.position = Vector3(pos_xz.x, _sample_ground_y(pos_xz), pos_xz.y)
	add_child(root)

	var mat := _make_splat_mat()
	var sh := _add_contact_shadow(root, 1.15, 1.50)
	var rig := Node3D.new()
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
		"react_timer": 0.0, "walk_t": phase,
	})

# =========================================================================
# 7. RETRO GAME ZOMBIE (Asymmetric dragging shamble + independently reaching arms!)
# =========================================================================
func _spawn_retro_zombie(pos_xz: Vector2, phase: float, is_dynamic := false) -> void:
	var root := Node3D.new()
	root.name = "RetroZombie"
	root.position = Vector3(pos_xz.x, _sample_ground_y(pos_xz), pos_xz.y)
	add_child(root)

	var mat := _make_splat_mat()
	var sh := _add_contact_shadow(root, 0.85, 0.85)
	var rig := Node3D.new()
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
		"react_timer": 0.0, "walk_t": phase,
	})

# =========================================================================
# 8. RETRO WOODLAND FOX (Quadruped trot + playful pounce-bow + fast bushy tail wag!)
# =========================================================================
func _spawn_retro_fox(pos_xz: Vector2, phase: float, is_dynamic := false) -> void:
	var root := Node3D.new()
	root.name = "RetroFox"
	root.position = Vector3(pos_xz.x, _sample_ground_y(pos_xz), pos_xz.y)
	add_child(root)

	var mat := _make_splat_mat()
	var sh := _add_contact_shadow(root, 0.65, 1.05)
	var rig := Node3D.new()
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
		"react_timer": 0.0, "walk_t": phase,
	})

# =========================================================================
# 9. SKELETON WITH CROSSBOW (Patrol stride + tactical aiming stance & recoil kick!)
# =========================================================================
func _spawn_skeleton_crossbow(pos_xz: Vector2, phase: float, is_dynamic := false) -> void:
	var root := Node3D.new()
	root.name = "SkeletonCrossbow"
	root.position = Vector3(pos_xz.x, _sample_ground_y(pos_xz), pos_xz.y)
	add_child(root)

	var mat := _make_splat_mat()
	var sh := _add_contact_shadow(root, 0.85, 0.85)
	var rig := Node3D.new()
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
		"react_timer": 0.0, "walk_t": phase,
	})

# =========================================================================
# 10. CUTE BLUE BIRD (Ground seed-pecking + cheerful hops + wide wing flutter!)
# =========================================================================
func _spawn_cute_bird(pos_xz: Vector2, phase: float, is_dynamic := false) -> void:
	var root := Node3D.new()
	root.name = "CuteBird"
	root.position = Vector3(pos_xz.x, _sample_ground_y(pos_xz), pos_xz.y)
	add_child(root)

	var mat := _make_splat_mat()
	var sh := _add_contact_shadow(root, 0.50, 0.55)
	var rig := Node3D.new()
	root.add_child(rig)
	var parts := SplatBuilder.load_tsplat("res://assets/splats/cute_bird.tsplat", rig, mat)

	enemies.append({
		"type": "cute_bird", "root": root, "home": pos_xz, "phase": phase, "dynamic": is_dynamic,
		"mat": mat, "shadow": sh, "rig": rig,
		"wing_l": _get_part(parts, "wing_l", rig),
		"wing_r": _get_part(parts, "wing_r", rig),
		"tail": _get_part(parts, "tail", rig),
		"react_timer": 0.0, "walk_t": phase,
	})

# =========================================================================
# 11. RETRO GAME OWL (110-deg wise head swivel + wide soaring wing glides!)
# =========================================================================
func _spawn_retro_owl(pos_xz: Vector2, phase: float, is_dynamic := false) -> void:
	var root := Node3D.new()
	root.name = "RetroOwl"
	root.position = Vector3(pos_xz.x, _sample_ground_y(pos_xz), pos_xz.y)
	add_child(root)

	var mat := _make_splat_mat()
	var sh := _add_contact_shadow(root, 0.65, 0.65)
	var rig := Node3D.new()
	root.add_child(rig)
	var parts := SplatBuilder.load_tsplat("res://assets/splats/retro_owl.tsplat", rig, mat)

	enemies.append({
		"type": "retro_owl", "root": root, "home": pos_xz, "phase": phase, "dynamic": is_dynamic,
		"mat": mat, "shadow": sh, "rig": rig,
		"head": _get_part(parts, "head", rig),
		"wing_l": _get_part(parts, "wing_l", rig),
		"wing_r": _get_part(parts, "wing_r", rig),
		"react_timer": 0.0, "walk_t": phase,
	})

# =========================================================================
# 12. ORIGINAL: WALKING RED MUSHROOM SPRITE (Waddle + leaf waves + cap squish!)
# =========================================================================
func _spawn_mushroom_sprite(pos_xz: Vector2, phase: float, is_dynamic := false) -> void:
	var root := Node3D.new()
	root.name = "MushroomSprite"
	root.position = Vector3(pos_xz.x, _sample_ground_y(pos_xz), pos_xz.y)
	add_child(root)

	var mat := _make_splat_mat()
	var sh := _add_contact_shadow(root, 0.72, 0.72)
	var rig := Node3D.new()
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
		"mat": mat, "shadow": sh, "upper": upper, "cap": cap, "arm_l": arm_l, "arm_r": arm_r,
		"leg_l": _get_part(parts, "leg_l", rig), "leg_r": _get_part(parts, "leg_r", rig),
		"react_timer": 0.0, "walk_t": phase,
	})

# =========================================================================
# 13. ORIGINAL: AMETHYST CRYSTAL ROCK CRAB (Crab scuttle + fierce snapping claws!)
# =========================================================================
func _spawn_crystal_crab(pos_xz: Vector2, phase: float, is_dynamic := false) -> void:
	var root := Node3D.new()
	root.name = "CrystalCrab"
	root.position = Vector3(pos_xz.x, _sample_ground_y(pos_xz), pos_xz.y)
	add_child(root)

	var mat := _make_splat_mat()
	var sh := _add_contact_shadow(root, 1.05, 0.95)
	var rig := Node3D.new()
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
		"react_timer": 0.0, "walk_t": phase,
	})

func on_hero_dash(world_pos: Vector3) -> void:
	for e in enemies:
		var root: Node3D = e["root"]
		if root.global_position.distance_to(world_pos) < 11.0:
			e["react_timer"] = 1.65

# =========================================================================
# INFINITE WORLD BIOME-BASED CREATURE SPAWNER (ALL 13 CREATURES!)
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
			if absf(float(cx * 64) + 28.0) < 52.0 and absf(float(cz * 64) - 44.0) < 52.0:
				continue

			var h_val: int = absi((cx * 73856093) ^ (cz * 19349663))
			if (h_val % 10) > 5:
				continue
			var wx := float(cx) * 64.0 + 18.0 + float(h_val % 28)
			var wz := float(cz) * 64.0 + 18.0 + float((h_val / 7) % 28)
			var wy := _sample_ground_y(Vector2(wx, wz))
			if wy < WorldMath.WATER_Y + 0.8:
				continue

			var bname := WorldMath.get_biome_name(Vector3(wx, wy, wz))
			var ph := float(h_val % 6)
			var pick: int = h_val % 4
			if bname == "Ruinas Antigas" or bname == "Planalto dos Penhascos" or bname == "Picos Alpinos":
				if pick == 0: _spawn_mech_golem(Vector2(wx, wz), ph, true)
				elif pick == 1: _spawn_skeleton_crossbow(Vector2(wx, wz), ph, true)
				elif pick == 2: _spawn_crystal_crab(Vector2(wx, wz), ph, true)
				else: _spawn_seelie_spirit(Vector2(wx, wz), ph, true)
			elif bname == "Floresta dos Pinheiros":
				if pick == 0: _spawn_floating_scarecrow(Vector2(wx, wz), ph, true)
				elif pick == 1: _spawn_retro_zombie(Vector2(wx, wz), ph, true)
				elif pick == 2: _spawn_retro_owl(Vector2(wx, wz), ph, true)
				else: _spawn_skeleton_crossbow(Vector2(wx, wz), ph, true)
			elif bname == "Bosque de Betulas":
				if pick == 0: _spawn_fox_witch(Vector2(wx, wz), ph, true)
				elif pick == 1: _spawn_retro_fox(Vector2(wx, wz), ph, true)
				elif pick == 2: _spawn_mushroom_sprite(Vector2(wx, wz), ph, true)
				else: _spawn_retro_owl(Vector2(wx, wz), ph, true)
			else:
				if pick == 0: _spawn_zelda_slime(Vector2(wx, wz), ph, true)
				elif pick == 1: _spawn_zelda_cow(Vector2(wx, wz), ph, true)
				elif pick == 2: _spawn_cute_bird(Vector2(wx, wz), ph, true)
				else: _spawn_mushroom_sprite(Vector2(wx, wz), ph, true)
			dyn_count += 1

# =========================================================================
# EXPRESSIVE FULL-BODY ARTICULATED ANIMATION ENGINE (ALL 13 CREATURES!)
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

func _anim_mech_golem(e: Dictionary, root: Node3D, home: Vector2, phase: float, t: float, delta: float, hpos: Vector3, d_hero: float, rt: float) -> void:
	var upper: Node3D = e["upper"]
	var gear_f: Node3D = e["gear_f"]
	var gear_b: Node3D = e["gear_b"]
	var head: Node3D = e["head"]
	var bell: Node3D = e["bell"]
	var arm_heavy: Node3D = e["arm_heavy"]
	var arm_lantern: Node3D = e["arm_lantern"]
	var lantern: Node3D = e["lantern"]
	var leg_l: Node3D = e["leg_l"]
	var leg_r: Node3D = e["leg_r"]

	# Continuous meshing clockwork gears!
	var gspd := 3.8 if rt > 0.0 else 1.8
	gear_f.rotation.z += delta * gspd
	gear_b.rotation.z -= delta * gspd * 0.85

	var curious := d_hero < 13.0 and rt <= 0.0
	var moving := not curious and rt <= 0.0
	if moving:
		e["walk_t"] = float(e["walk_t"]) + delta * 0.36
		var wt: float = e["walk_t"]
		var tx := home.x + cos(wt) * 5.2
		var tz := home.y + sin(wt * 0.7) * 4.2
		var dir := Vector2(tx - root.position.x, tz - root.position.z)
		if dir.length() > 0.04:
			root.rotation.y = lerp_angle(root.rotation.y, atan2(dir.x, dir.y), delta * 3.0)
			var step_v := dir.normalized() * minf(dir.length(), 1.9 * delta)
			root.position.x += step_v.x; root.position.z += step_v.y
		_keep_clear_of_hero(root, hpos, 3.0)
		root.position.y = _sample_ground_y(Vector2(root.position.x, root.position.z))
		var stride := sin(t * 3.2 + phase)
		var stomp := absf(cos(t * 3.2 + phase))
		leg_l.rotation.x = stride * 0.50; leg_r.rotation.x = -stride * 0.50
		arm_heavy.rotation.x = -stride * 0.40; arm_heavy.rotation.z = -0.08
		arm_lantern.rotation.x = stride * 0.34; arm_lantern.rotation.z = 0.08
		lantern.rotation.x = -arm_lantern.rotation.x * 0.8 + sin(t * 4.2 + phase) * 0.24
		lantern.rotation.z = cos(t * 3.2 + phase) * 0.16
		upper.position.y = stomp * 0.14; upper.rotation.z = stride * 0.07; upper.rotation.x = 0.06
		head.rotation.y = sin(t * 1.1 + phase) * 0.28; head.rotation.z = -stride * 0.06
		bell.rotation.z = sin(t * 6.4 + phase) * 0.30
	elif curious:
		var to_h := Vector2(hpos.x - root.position.x, hpos.z - root.position.z)
		root.rotation.y = lerp_angle(root.rotation.y, atan2(to_h.x, to_h.y), delta * 3.8)
		_keep_clear_of_hero(root, hpos, 3.0)
		root.position.y = _sample_ground_y(Vector2(root.position.x, root.position.z))
		leg_l.rotation.x = lerpf(leg_l.rotation.x, 0.0, delta * 5.0)
		leg_r.rotation.x = lerpf(leg_r.rotation.x, 0.0, delta * 5.0)
		upper.position.y = sin(t * 2.2) * 0.05; upper.rotation.z = lerpf(upper.rotation.z, 0.0, delta * 4.0)
		upper.rotation.x = lerpf(upper.rotation.x, 0.06, delta * 3.0)
		head.rotation.y = sin(t * 1.6) * 0.18; head.rotation.z = 0.18 * sin(t * 1.3)
		# Friendly outward mechanical wave with heavy arm + holds glowing lantern forward to inspect hero!
		arm_heavy.rotation.x = lerpf(arm_heavy.rotation.x, -1.75, delta * 4.2)
		arm_heavy.rotation.z = -0.36 + sin(t * 5.0) * 0.22
		arm_lantern.rotation.x = lerpf(arm_lantern.rotation.x, -0.52 + sin(t * 2.2) * 0.08, delta * 4.0)
		arm_lantern.rotation.z = 0.12
		lantern.rotation.x = -arm_lantern.rotation.x + sin(t * 3.0) * 0.14
		bell.rotation.z = sin(t * 3.2) * 0.14
	else:
		var p := sin(rt * 9.0)
		upper.position.y = absf(sin(rt * 5.0)) * 0.24
		arm_heavy.rotation.x = -1.3 + sin(rt * 8.0) * 0.70; arm_heavy.rotation.z = -0.40
		arm_lantern.rotation.x = -0.5 + p * 0.40; arm_lantern.rotation.z = 0.24
		lantern.rotation.x = -arm_lantern.rotation.x + p * 0.55
		bell.rotation.z = p * 0.65

func _anim_fox_witch(e: Dictionary, root: Node3D, home: Vector2, phase: float, t: float, delta: float, hpos: Vector3, d_hero: float, rt: float) -> void:
	var upper: Node3D = e["upper"]; var skirt: Node3D = e["skirt"]; var head: Node3D = e["head"]
	var hair_back: Node3D = e["hair_back"]; var ear_l: Node3D = e["ear_l"]; var ear_r: Node3D = e["ear_r"]
	var arm_l: Node3D = e["arm_l"]; var arm_r: Node3D = e["arm_r"]; var broom: Node3D = e["broom"]
	var tail: Node3D = e["tail"]; var leg_l: Node3D = e["leg_l"]; var leg_r: Node3D = e["leg_r"]
	var sh: MeshInstance3D = e["shadow"]

	if rt > 0.0:
		# Joyful flying-broom hover twirl with flowing hair & skirt flare!
		var lift := sin(clampf(rt / 1.65, 0.0, 1.0) * PI) * 1.45
		root.position.y = _sample_ground_y(Vector2(root.position.x, root.position.z)) + lift
		root.rotation.y += delta * 6.5; sh.position.y = -lift + 0.06
		arm_l.rotation.z = -1.95; arm_l.rotation.x = -0.25
		arm_r.rotation.x = -0.45; arm_r.rotation.z = 0.20
		broom.rotation.x = 0.35
		hair_back.rotation.x = 0.55 + sin(t * 14.0) * 0.14
		skirt.rotation.z = sin(t * 12.0) * 0.12
		tail.rotation.y = sin(t * 13.0) * 0.58
		leg_l.rotation.x = 0.32; leg_r.rotation.x = -0.28
	elif d_hero < 10.5:
		# Stops to face RockHero, enthusiastically waves her FREE left arm & wags fluffy tail!
		_keep_clear_of_hero(root, hpos, 2.5)
		root.position.y = _sample_ground_y(Vector2(root.position.x, root.position.z))
		sh.position.y = 0.06
		var to_h := Vector2(hpos.x - root.position.x, hpos.z - root.position.z)
		root.rotation.y = lerp_angle(root.rotation.y, atan2(to_h.x, to_h.y), delta * 6.0)
		var pulse := sin(t * 5.0 + phase)
		upper.position.y = absf(pulse) * 0.06
		upper.rotation.z = pulse * 0.07
		head.rotation.z = sin(t * 2.5 + phase) * 0.16
		head.rotation.y = sin(t * 1.8) * 0.12
		# Big cheerful wave with her free left arm (-X -> negative Z rotates arm UP & OUTWARD!)
		arm_l.rotation.z = lerpf(arm_l.rotation.z, -2.05 + sin(t * 9.5) * 0.38, delta * 8.0)
		arm_l.rotation.x = lerpf(arm_l.rotation.x, -0.35, delta * 6.0)
		# Right arm sways the flower broom gently!
		arm_r.rotation.x = lerpf(arm_r.rotation.x, -0.18 + sin(t * 3.8) * 0.16, delta * 6.0)
		arm_r.rotation.z = lerpf(arm_r.rotation.z, 0.10 + cos(t * 3.8) * 0.10, delta * 6.0)
		broom.rotation.z = sin(t * 3.8 - 0.5) * 0.10
		hair_back.rotation.x = 0.12 + absf(pulse) * 0.16
		hair_back.rotation.z = -pulse * 0.14
		skirt.rotation.z = pulse * 0.08
		leg_l.rotation.x = lerpf(leg_l.rotation.x, 0.0, delta * 6.0)
		leg_r.rotation.x = lerpf(leg_r.rotation.x, 0.0, delta * 6.0)
		tail.rotation.y = sin(t * 10.5 + phase) * 0.55
	else:
		# True articulated meadow walk/skip with alternating legs, swinging arm, flowing hair & tail!
		e["walk_t"] = float(e["walk_t"]) + delta * 0.65
		var wt: float = e["walk_t"]
		var tx := home.x + cos(wt) * 5.2; var tz := home.y + sin(wt * 1.3) * 4.4
		var dir := Vector2(tx - root.position.x, tz - root.position.z)
		if dir.length() > 0.05:
			root.rotation.y = lerp_angle(root.rotation.y, atan2(dir.x, dir.y), delta * 5.0)
			var step_v := dir.normalized() * minf(dir.length(), 2.9 * delta)
			root.position.x += step_v.x; root.position.z += step_v.y
		_keep_clear_of_hero(root, hpos, 2.5)
		var sw := sin(t * 6.4 + phase)
		var lift_step := absf(cos(t * 6.4 + phase)) * 0.09
		root.position.y = _sample_ground_y(Vector2(root.position.x, root.position.z))
		sh.position.y = 0.06
		upper.position.y = lift_step
		leg_l.rotation.x = sw * 0.62; leg_r.rotation.x = -sw * 0.62
		arm_l.rotation.x = -sw * 0.58; arm_l.rotation.z = lerpf(arm_l.rotation.z, -0.14, delta * 6.0)
		arm_r.rotation.x = sw * 0.30 - 0.14; arm_r.rotation.z = lerpf(arm_r.rotation.z, 0.06, delta * 6.0)
		broom.rotation.x = -sw * 0.16; broom.rotation.z = 0.0
		upper.rotation.z = sw * 0.06; head.rotation.z = -sw * 0.07; head.rotation.y = sin(t * 1.8 + phase) * 0.16
		# Back hair trails & bounces freely behind her shoulders!
		hair_back.rotation.x = 0.26 + lift_step * 2.0
		hair_back.rotation.z = -sw * 0.18
		skirt.rotation.z = sw * 0.12
		tail.rotation.y = sin(t * 6.4 + phase) * 0.44
	ear_l.rotation.z = pow(maxf(0.0, sin(t * 2.1 + phase * 3.0)), 14.0) * 0.32
	ear_r.rotation.z = -pow(maxf(0.0, sin(t * 1.7 + phase * 5.0 + 1.4)), 14.0) * 0.32

func _anim_zelda_slime(e: Dictionary, root: Node3D, home: Vector2, phase: float, t: float, delta: float, hpos: Vector3, d_hero: float, rt: float) -> void:
	var jelly: Node3D = e["jelly"]; var core: Node3D = e["core"]
	var core_base_y: float = e["core_base_y"]; var tendril: Node3D = e["tendril"]
	var sh: MeshInstance3D = e["shadow"]
	var cycle_speed := 1.40 if rt > 0.0 else (1.00 if d_hero < 11.5 else 0.70)
	e["jump_t"] = fmod(float(e["jump_t"]) + delta * cycle_speed, 1.0)
	var jt: float = e["jump_t"]
	var arc_y := 0.0; var sx := 1.0; var sy := 1.0; var tp := 0.0
	if jt < 0.26:
		var u := sin((jt / 0.26) * PI); sx = 1.0 + u * 0.28; sy = 1.0 - u * 0.32; tp = u * 0.45
	elif jt < 0.76:
		var u := (jt - 0.26) / 0.50; arc_y = sin(u * PI) * (2.2 if rt > 0.0 else 1.25)
		sx = 1.0 - sin(u * PI) * 0.22; sy = 1.0 + sin(u * PI) * 0.32; tp = -cos(u * PI) * 0.62
		var tgt := Vector2(hpos.x, hpos.z) if (d_hero < 12.0 and d_hero > 3.2) else (home + Vector2(cos(t * 0.45 + phase), sin(t * 0.38 + phase)) * 4.2)
		var dir := tgt - Vector2(root.position.x, root.position.z)
		if dir.length() > 0.15:
			root.rotation.y = lerp_angle(root.rotation.y, atan2(dir.x, dir.y), delta * 6.0)
			var mv := dir.normalized() * (3.2 if rt > 0.0 else 2.2) * delta
			if _sample_ground_y(Vector2(root.position.x + mv.x, root.position.z + mv.y)) > 0.6:
				root.position.x += mv.x; root.position.z += mv.y
		_keep_clear_of_hero(root, hpos, 2.4)
	else:
		var u := (jt - 0.76) / 0.24; var jig := sin(u * TAU * 1.5) * exp(-u * 3.5)
		sx = 1.0 + jig * 0.26; sy = 1.0 - jig * 0.24; tp = jig * 0.80
	root.position.y = _sample_ground_y(Vector2(root.position.x, root.position.z)) + arc_y
	sh.position.y = -arc_y + 0.06
	sh.scale = Vector3(1.92 * sx, 1.0, 1.92 * sx) * clampf(1.0 - arc_y * 0.18, 0.5, 1.15)
	jelly.scale = Vector3(sx, sy, sx)
	core.position.y = core_base_y + sin(t * 4.2 + phase) * 0.06
	var cp := 1.0 + sin(t * 5.2 + phase) * 0.08; core.scale = Vector3(cp, cp, cp)
	tendril.rotation.x = tp + sin(t * 5.5 + phase) * 0.16; tendril.rotation.z = cos(t * 4.0 + phase) * 0.24

func _anim_floating_scarecrow(e: Dictionary, root: Node3D, home: Vector2, phase: float, t: float, delta: float, hpos: Vector3, d_hero: float, rt: float) -> void:
	var float_p: Node3D = e["float_p"]; var head: Node3D = e["head"]
	var arm_l: Node3D = e["arm_l"]; var arm_r: Node3D = e["arm_r"]
	var lantern: Node3D = e["lantern"]; var wisps: Node3D = e["wisps"]
	var orbit_r := 4.8 if rt <= 0.0 else 6.2; var spd := 0.52 if rt <= 0.0 else 2.0
	var tx := home.x + sin(t * spd + phase) * orbit_r; var tz := home.y + sin(t * spd * 2.0 + phase) * (orbit_r * 0.55)
	var vx := tx - root.position.x; var vz := tz - root.position.z
	root.position.x = lerpf(root.position.x, tx, delta * 2.2); root.position.z = lerpf(root.position.z, tz, delta * 2.2)
	_keep_clear_of_hero(root, hpos, 2.8)
	root.position.y = _sample_ground_y(Vector2(root.position.x, root.position.z))
	if d_hero < 18.0:
		root.rotation.y = lerp_angle(root.rotation.y, atan2(hpos.x - root.position.x, hpos.z - root.position.z), delta * 3.8)
	elif absf(vx) + absf(vz) > 0.05:
		root.rotation.y = lerp_angle(root.rotation.y, atan2(vx, vz), delta * 2.5)
	float_p.position.y = 0.55 + sin(t * 2.3 + phase) * 0.34 + (0.60 if rt > 0.0 else 0.0)
	float_p.rotation.z = sin(t * 1.8 + phase) * 0.12; float_p.rotation.x = 0.06 + cos(t * 1.5 + phase) * 0.07
	head.rotation.z = sin(t * 1.9 + phase) * 0.28; head.rotation.y = sin(t * 1.3 + phase) * 0.35
	# Independently fluttering T-pose sleeves + true counter-swinging pendulum lantern!
	arm_l.rotation.z = sin(t * 3.2 + phase) * 0.20; arm_l.rotation.y = sin(t * 2.1 + phase) * 0.14
	arm_r.rotation.z = -sin(t * 3.2 + phase + 0.6) * 0.24; arm_r.rotation.y = -sin(t * 2.1 + phase) * 0.16
	lantern.rotation.z = -float_p.rotation.z - arm_l.rotation.z + sin(t * 3.8 + phase) * 0.36
	lantern.rotation.x = cos(t * 3.2 + phase) * 0.24
	wisps.rotation.y = t * (3.6 if rt > 0.0 else 1.5) + phase; wisps.position.y = 1.65 + sin(t * 3.5 + phase) * 0.18

func _anim_seelie_spirit(e: Dictionary, root: Node3D, home: Vector2, phase: float, t: float, delta: float, hpos: Vector3, d_hero: float, rt: float) -> void:
	var float_p: Node3D = e["float_p"]; var core: Node3D = e["core"]
	var horn_l: Node3D = e["horn_l"]; var horn_r: Node3D = e["horn_r"]
	var fin_l: Node3D = e["fin_l"]; var fin_r: Node3D = e["fin_r"]; var tail: Node3D = e["tail"]
	var anchor := Vector2(hpos.x, hpos.z) if d_hero < 12.0 else home
	var rad := 3.6 if d_hero < 12.0 else 6.2; var spd := 1.40 if (d_hero < 12.0 or rt > 0.0) else 0.72
	var tx := anchor.x + cos(t * spd + phase) * rad; var tz := anchor.y + sin(t * spd * 1.25 + phase) * rad
	var dx := tx - root.position.x; var dz := tz - root.position.z
	root.position.x = lerpf(root.position.x, tx, delta * 2.6); root.position.z = lerpf(root.position.z, tz, delta * 2.6)
	_keep_clear_of_hero(root, hpos, 2.4)
	root.position.y = _sample_ground_y(Vector2(root.position.x, root.position.z))
	if absf(dx) + absf(dz) > 0.03:
		root.rotation.y = lerp_angle(root.rotation.y, atan2(dx, dz), delta * 5.0)
	if rt > 0.0 or d_hero < 5.5: e["spin_ang"] = float(e["spin_ang"]) + delta * 6.8
	else: e["spin_ang"] = lerpf(float(e["spin_ang"]), 0.0, delta * 3.0)
	float_p.position.y = 1.45 + sin(t * 2.8 + phase) * 0.45 + (0.65 if rt > 0.0 else 0.0)
	float_p.rotation.x = 0.16 + cos(t * 2.8 + phase) * 0.14
	float_p.rotation.z = sin(t * spd + phase) * 0.24 + float(e["spin_ang"])
	var cp := 1.0 + sin(t * 5.5 + phase) * 0.10; core.scale = Vector3(cp, cp, cp)
	var flap := sin(t * 7.6 + phase); fin_l.rotation.z = flap * 0.48; fin_r.rotation.z = -flap * 0.48
	horn_l.rotation.x = sin(t * 5.0 + phase) * 0.28; horn_r.rotation.x = sin(t * 5.0 + phase + 0.5) * 0.28
	tail.rotation.y = sin(t * 6.2 + phase) * 0.44; tail.rotation.x = cos(t * 4.2 + phase) * 0.26

func _anim_zelda_cow(e: Dictionary, root: Node3D, home: Vector2, phase: float, t: float, delta: float, hpos: Vector3, d_hero: float, rt: float) -> void:
	var upper: Node3D = e["upper"]; var head: Node3D = e["head"]; var bell: Node3D = e["bell"]; var tail: Node3D = e["tail"]
	var lfl: Node3D = e["leg_fl"]; var lfr: Node3D = e["leg_fr"]; var lbl: Node3D = e["leg_bl"]; var lbr: Node3D = e["leg_br"]
	var grazing := sin(t * 0.45 + phase) > 0.30 and rt <= 0.0 and d_hero > 7.5
	if rt > 0.0:
		# Startled moo-kick & frantic cowbell jingle!
		var hop := absf(sin(rt * 7.5)) * 0.28
		root.position.y = _sample_ground_y(Vector2(root.position.x, root.position.z)) + hop
		head.rotation.x = -0.32; bell.rotation.z = sin(rt * 20.0) * 0.65; tail.rotation.z = sin(rt * 15.0) * 0.65
		lfl.rotation.x = -0.45; lfr.rotation.x = -0.45; lbl.rotation.x = 0.45; lbr.rotation.x = 0.45
	elif grazing:
		# Deep grass grazing: lowers head all the way to chew emerald meadow grass!
		lfl.rotation.x = lerpf(lfl.rotation.x, 0.0, delta * 5.0); lfr.rotation.x = lerpf(lfr.rotation.x, 0.0, delta * 5.0)
		lbl.rotation.x = lerpf(lbl.rotation.x, 0.0, delta * 5.0); lbr.rotation.x = lerpf(lbr.rotation.x, 0.0, delta * 5.0)
		upper.position.y = lerpf(upper.position.y, -0.04, delta * 4.0)
		head.rotation.x = lerpf(head.rotation.x, 0.62 + sin(t * 6.5) * 0.10, delta * 3.5)
		head.rotation.y = sin(t * 1.5 + phase) * 0.16
		bell.rotation.z = sin(t * 4.0) * 0.22
		tail.rotation.z = sin(t * 5.0 + phase) * 0.48
	else:
		# True 4-leg diagonal quadruped walk!
		e["walk_t"] = float(e["walk_t"]) + delta * 0.34
		var wt: float = e["walk_t"]
		var tx := home.x + cos(wt) * 5.4; var tz := home.y + sin(wt * 0.8) * 4.6
		var dir := Vector2(tx - root.position.x, tz - root.position.z)
		if dir.length() > 0.05:
			root.rotation.y = lerp_angle(root.rotation.y, atan2(dir.x, dir.y), delta * 2.6)
			var mv := dir.normalized() * minf(dir.length(), 1.7 * delta)
			root.position.x += mv.x; root.position.z += mv.y
		_keep_clear_of_hero(root, hpos, 2.8)
		root.position.y = _sample_ground_y(Vector2(root.position.x, root.position.z))
		var st := sin(t * 4.4 + phase)
		lfl.rotation.x = st * 0.48; lbr.rotation.x = st * 0.48
		lfr.rotation.x = -st * 0.48; lbl.rotation.x = -st * 0.48
		upper.position.y = absf(cos(t * 4.4 + phase)) * 0.06
		head.rotation.x = lerpf(head.rotation.x, sin(t * 2.2 + phase) * 0.10, delta * 4.0)
		head.rotation.y = sin(t * 1.4 + phase) * 0.24
		bell.rotation.z = st * 0.38
		tail.rotation.z = sin(t * 5.5 + phase) * 0.40

func _anim_retro_zombie(e: Dictionary, root: Node3D, home: Vector2, phase: float, t: float, delta: float, hpos: Vector3, d_hero: float, rt: float) -> void:
	var upper: Node3D = e["upper"]; var head: Node3D = e["head"]
	var arm_l: Node3D = e["arm_l"]; var arm_r: Node3D = e["arm_r"]
	var leg_l: Node3D = e["leg_l"]; var leg_r: Node3D = e["leg_r"]
	var chase := d_hero < 14.0 and d_hero > 2.7 and rt <= 0.0
	var tgt := Vector2(hpos.x, hpos.z) if chase else (home + Vector2(cos(t * 0.32 + phase) * 4.5, sin(t * 0.25 + phase) * 4.0))
	var dir := tgt - Vector2(root.position.x, root.position.z)
	if dir.length() > 0.08:
		root.rotation.y = lerp_angle(root.rotation.y, atan2(dir.x, dir.y), delta * 3.2)
		var spd := (2.7 if chase else 1.5) * (0.25 if rt > 0.0 else 1.0)
		var mv := dir.normalized() * minf(dir.length(), spd * delta)
		root.position.x += mv.x; root.position.z += mv.y
	_keep_clear_of_hero(root, hpos, 2.5)
	root.position.y = _sample_ground_y(Vector2(root.position.x, root.position.z))
	# Asymmetric undead limp-shamble & independently clawing outstretched arms!
	var shamble := sin(t * (5.5 if chase else 3.6) + phase)
	leg_l.rotation.x = shamble * 0.56
	leg_r.rotation.x = -shamble * 0.30 + 0.12 # Dragging injured right foot!
	upper.position.y = absf(shamble) * 0.07
	upper.rotation.z = 0.08 + shamble * 0.16; upper.rotation.x = 0.14 + absf(shamble) * 0.08
	head.rotation.z = -0.18 - shamble * 0.22; head.rotation.x = sin(t * 2.4) * 0.14
	arm_l.rotation.x = sin(t * 5.2 + phase) * 0.30 - 0.12
	arm_r.rotation.x = -sin(t * 5.2 + phase) * 0.30 - 0.12
	arm_l.rotation.y = sin(t * 3.0) * 0.16; arm_r.rotation.y = -sin(t * 3.0) * 0.16

func _anim_retro_fox(e: Dictionary, root: Node3D, home: Vector2, phase: float, t: float, delta: float, hpos: Vector3, d_hero: float, rt: float) -> void:
	var upper: Node3D = e["upper"]; var head: Node3D = e["head"]; var tail: Node3D = e["tail"]
	var lfl: Node3D = e["leg_fl"]; var lfr: Node3D = e["leg_fr"]; var lbl: Node3D = e["leg_bl"]; var lbr: Node3D = e["leg_br"]
	var sh: MeshInstance3D = e["shadow"]
	var playful_bow := d_hero < 8.5 and rt <= 0.0
	if playful_bow:
		# Adorable playful fox pounce-bow (front chest dips low, bushy tail wags furiously!)
		_keep_clear_of_hero(root, hpos, 2.4)
		root.position.y = _sample_ground_y(Vector2(root.position.x, root.position.z))
		sh.position.y = 0.06
		root.rotation.y = lerp_angle(root.rotation.y, atan2(hpos.x - root.position.x, hpos.z - root.position.z), delta * 6.0)
		upper.rotation.x = lerpf(upper.rotation.x, 0.28, delta * 6.0)
		head.rotation.x = lerpf(head.rotation.x, -0.24, delta * 6.0)
		head.rotation.z = sin(t * 3.2) * 0.22
		lfl.rotation.x = -0.35; lfr.rotation.x = -0.35; lbl.rotation.x = 0.15; lbr.rotation.x = 0.15
		tail.rotation.y = sin(t * 14.0 + phase) * 0.65; tail.rotation.x = 0.32
	else:
		# Crisp 4-leg bounding woodland fox trot!
		e["walk_t"] = float(e["walk_t"]) + delta * (1.25 if rt > 0.0 else 0.72)
		var wt: float = e["walk_t"]
		var tx := home.x + cos(wt) * 5.8; var tz := home.y + sin(wt * 1.4) * 4.8
		var dir := Vector2(tx - root.position.x, tz - root.position.z)
		if dir.length() > 0.06:
			root.rotation.y = lerp_angle(root.rotation.y, atan2(dir.x, dir.y), delta * 5.5)
			var mv := dir.normalized() * minf(dir.length(), (4.6 if rt > 0.0 else 3.0) * delta)
			root.position.x += mv.x; root.position.z += mv.y
		_keep_clear_of_hero(root, hpos, 2.3)
		var st := sin(t * 8.6 + phase)
		var gallop := maxf(0.0, cos(t * 8.6 + phase)) * (0.28 if rt > 0.0 else 0.08)
		root.position.y = _sample_ground_y(Vector2(root.position.x, root.position.z)) + gallop
		sh.position.y = -gallop + 0.06
		lfl.rotation.x = st * 0.65; lfr.rotation.x = sin(t * 8.6 + phase + 0.5) * 0.60
		lbl.rotation.x = -st * 0.65; lbr.rotation.x = -sin(t * 8.6 + phase + 0.5) * 0.60
		upper.rotation.x = -st * 0.10
		head.rotation.x = 0.0; head.rotation.y = sin(t * 2.4 + phase) * 0.26; head.rotation.z = sin(t * 1.8 + phase) * 0.10
		tail.rotation.y = sin(t * 7.5 + phase) * 0.48; tail.rotation.x = 0.10 + cos(t * 6.0) * 0.16

func _anim_skeleton_crossbow(e: Dictionary, root: Node3D, home: Vector2, phase: float, t: float, delta: float, hpos: Vector3, d_hero: float, rt: float) -> void:
	var upper: Node3D = e["upper"]; var head: Node3D = e["head"]; var crossbow: Node3D = e["crossbow"]
	var arm_l: Node3D = e["arm_l"]; var arm_r: Node3D = e["arm_r"]
	var leg_l: Node3D = e["leg_l"]; var leg_r: Node3D = e["leg_r"]
	var aiming := d_hero < 15.0 and rt <= 0.0
	if aiming:
		var to_h := Vector2(hpos.x - root.position.x, hpos.z - root.position.z)
		root.rotation.y = lerp_angle(root.rotation.y, atan2(to_h.x, to_h.y), delta * 5.2)
		_keep_clear_of_hero(root, hpos, 3.0)
		root.position.y = _sample_ground_y(Vector2(root.position.x, root.position.z))
		# Archer brace stance + dramatic crossbow aim & recoil kick!
		leg_l.rotation.x = lerpf(leg_l.rotation.x, -0.22, delta * 5.0)
		leg_r.rotation.x = lerpf(leg_r.rotation.x, 0.22, delta * 5.0)
		var recoil := pow(maxf(0.0, sin(t * 2.4 + phase)), 16.0)
		crossbow.rotation.x = -0.18 - recoil * 0.36
		arm_l.rotation.x = -0.24 - recoil * 0.28; arm_r.rotation.x = -0.24 - recoil * 0.28
		upper.rotation.x = -recoil * 0.14
		head.rotation.y = sin(t * 1.6) * 0.12
	else:
		e["walk_t"] = float(e["walk_t"]) + delta * 0.48
		var wt: float = e["walk_t"]
		var tx := home.x + cos(wt) * 5.0; var tz := home.y + sin(wt * 0.9) * 4.5
		var dir := Vector2(tx - root.position.x, tz - root.position.z)
		if dir.length() > 0.05:
			root.rotation.y = lerp_angle(root.rotation.y, atan2(dir.x, dir.y), delta * 4.0)
			var mv := dir.normalized() * minf(dir.length(), 2.3 * delta)
			root.position.x += mv.x; root.position.z += mv.y
		_keep_clear_of_hero(root, hpos, 2.8)
		root.position.y = _sample_ground_y(Vector2(root.position.x, root.position.z))
		var st := sin(t * 5.4 + phase)
		leg_l.rotation.x = st * 0.55; leg_r.rotation.x = -st * 0.55
		upper.position.y = absf(cos(t * 5.4 + phase)) * 0.09; upper.rotation.z = st * 0.06
		crossbow.rotation.x = sin(t * 2.7 + phase) * 0.10
		arm_l.rotation.x = sin(t * 2.7 + phase) * 0.10; arm_r.rotation.x = sin(t * 2.7 + phase) * 0.10
		head.rotation.y = sin(t * 1.5 + phase) * 0.34

func _anim_cute_bird(e: Dictionary, root: Node3D, home: Vector2, phase: float, t: float, delta: float, hpos: Vector3, d_hero: float, rt: float) -> void:
	var rig: Node3D = e["rig"]; var wing_l: Node3D = e["wing_l"]; var wing_r: Node3D = e["wing_r"]; var tail: Node3D = e["tail"]
	var sh: MeshInstance3D = e["shadow"]
	var pecking := sin(t * 0.65 + phase) > 0.35 and rt <= 0.0
	if pecking:
		# Adorable rapid seed-pecking on the ground & tail bob!
		root.position.y = _sample_ground_y(Vector2(root.position.x, root.position.z))
		sh.position.y = 0.06
		var peck := pow(maxf(0.0, sin(t * 9.5 + phase)), 4.0)
		rig.rotation.x = peck * 0.65
		wing_l.rotation.z = -peck * 0.25; wing_r.rotation.z = peck * 0.25
		tail.rotation.x = -peck * 0.38
	else:
		# Cheerful wing-flapping flutter hops!
		e["walk_t"] = float(e["walk_t"]) + delta * (1.6 if rt > 0.0 else 0.95)
		var wt: float = e["walk_t"]
		var tx := home.x + cos(wt) * 3.8; var tz := home.y + sin(wt * 1.5) * 3.5
		var dir := Vector2(tx - root.position.x, tz - root.position.z)
		if dir.length() > 0.04:
			root.rotation.y = lerp_angle(root.rotation.y, atan2(dir.x, dir.y), delta * 6.5)
			var mv := dir.normalized() * minf(dir.length(), (3.8 if rt > 0.0 else 2.1) * delta)
			root.position.x += mv.x; root.position.z += mv.y
		_keep_clear_of_hero(root, hpos, 2.2)
		var hop := absf(sin(t * 7.2 + phase)) * (1.15 if rt > 0.0 else 0.42)
		root.position.y = _sample_ground_y(Vector2(root.position.x, root.position.z)) + hop
		sh.position.y = -hop + 0.06
		var flap := sin(t * (22.0 if rt > 0.0 else 15.0) + phase)
		var spread := 0.95 if hop > 0.12 else 0.14
		wing_l.rotation.z = -absf(flap) * spread - 0.15
		wing_r.rotation.z = absf(flap) * spread + 0.15
		rig.rotation.x = 0.14 + sin(t * 7.2 + phase) * 0.18
		tail.rotation.x = sin(t * 9.0 + phase) * 0.32

func _anim_retro_owl(e: Dictionary, root: Node3D, home: Vector2, phase: float, t: float, delta: float, hpos: Vector3, d_hero: float, rt: float) -> void:
	var rig: Node3D = e["rig"]; var head: Node3D = e["head"]; var wing_l: Node3D = e["wing_l"]; var wing_r: Node3D = e["wing_r"]
	var sh: MeshInstance3D = e["shadow"]
	var gliding := (sin(t * 0.42 + phase) > 0.10) or rt > 0.0
	if gliding:
		e["walk_t"] = float(e["walk_t"]) + delta * 0.85
		var wt: float = e["walk_t"]
		var tx := home.x + cos(wt) * 5.8; var tz := home.y + sin(wt * 1.1) * 5.0
		var dir := Vector2(tx - root.position.x, tz - root.position.z)
		if dir.length() > 0.05:
			root.rotation.y = lerp_angle(root.rotation.y, atan2(dir.x, dir.y), delta * 4.5)
			var mv := dir.normalized() * minf(dir.length(), 3.6 * delta)
			root.position.x += mv.x; root.position.z += mv.y
		var lift := 1.60 + sin(t * 2.8 + phase) * 0.38 + (0.65 if rt > 0.0 else 0.0)
		root.position.y = _sample_ground_y(Vector2(root.position.x, root.position.z)) + lift
		sh.position.y = -lift + 0.06
		# Wide dramatic owl wing-flaps!
		var flap := sin(t * 8.2 + phase) * 0.72
		wing_l.rotation.z = -0.68 - flap; wing_r.rotation.z = 0.68 + flap
		rig.rotation.x = 0.22; head.rotation.y = sin(t * 2.0) * 0.20; head.rotation.z = 0.0
	else:
		if d_hero < 15.0:
			root.rotation.y = lerp_angle(root.rotation.y, atan2(hpos.x - root.position.x, hpos.z - root.position.z), delta * 3.0)
		root.position.y = lerpf(root.position.y, _sample_ground_y(Vector2(root.position.x, root.position.z)), delta * 4.0)
		sh.position.y = 0.06
		wing_l.rotation.z = lerpf(wing_l.rotation.z, 0.0, delta * 5.0); wing_r.rotation.z = lerpf(wing_r.rotation.z, 0.0, delta * 5.0)
		rig.rotation.x = lerpf(rig.rotation.x, 0.0, delta * 4.0)
		# Classic wise owl curious 110-deg head swivel & head-tilt!
		head.rotation.y = sin(t * 1.3 + phase) * 0.85; head.rotation.z = sin(t * 2.1 + phase) * 0.26

func _anim_mushroom_sprite(e: Dictionary, root: Node3D, home: Vector2, phase: float, t: float, delta: float, hpos: Vector3, d_hero: float, rt: float) -> void:
	var upper: Node3D = e["upper"]; var cap: Node3D = e["cap"]
	var arm_l: Node3D = e["arm_l"]; var arm_r: Node3D = e["arm_r"]
	var leg_l: Node3D = e["leg_l"]; var leg_r: Node3D = e["leg_r"]
	var sh: MeshInstance3D = e["shadow"]
	e["walk_t"] = float(e["walk_t"]) + delta * 0.72
	var wt: float = e["walk_t"]
	var tx := home.x + cos(wt) * 4.6; var tz := home.y + sin(wt * 1.2) * 4.0
	var dir := Vector2(tx - root.position.x, tz - root.position.z)
	if dir.length() > 0.04:
		root.rotation.y = lerp_angle(root.rotation.y, atan2(dir.x, dir.y), delta * 5.0)
		var mv := dir.normalized() * minf(dir.length(), 2.5 * delta)
		root.position.x += mv.x; root.position.z += mv.y
	_keep_clear_of_hero(root, hpos, 2.3)
	var st := sin(t * 7.2 + phase)
	var bounce := absf(cos(t * 7.2 + phase)) * (0.45 if rt > 0.0 else 0.12)
	root.position.y = _sample_ground_y(Vector2(root.position.x, root.position.z)) + bounce
	sh.position.y = -bounce + 0.06
	leg_l.rotation.x = st * 0.62; leg_r.rotation.x = -st * 0.62
	var sq := sin(t * 7.2 + phase - 0.5) * 0.12
	cap.scale = Vector3(1.0 + sq, 1.0 - sq, 1.0 + sq)
	cap.rotation.z = st * 0.14
	arm_l.rotation.z = -0.30 + sin(t * 8.2 + phase) * 0.48
	arm_r.rotation.z = 0.30 - sin(t * 8.2 + phase) * 0.48
	upper.rotation.z = st * 0.10

func _anim_crystal_crab(e: Dictionary, root: Node3D, home: Vector2, phase: float, t: float, delta: float, hpos: Vector3, d_hero: float, rt: float) -> void:
	var shell: Node3D = e["shell"]; var claw_l: Node3D = e["claw_l"]; var claw_r: Node3D = e["claw_r"]
	var legs_l: Node3D = e["legs_l"]; var legs_r: Node3D = e["legs_r"]
	e["walk_t"] = float(e["walk_t"]) + delta * 0.58
	var wt: float = e["walk_t"]
	var tx := home.x + cos(wt) * 4.5; var tz := home.y + sin(wt * 0.85) * 3.8
	var dir := Vector2(tx - root.position.x, tz - root.position.z)
	if dir.length() > 0.05:
		if d_hero < 12.0:
			root.rotation.y = lerp_angle(root.rotation.y, atan2(hpos.x - root.position.x, hpos.z - root.position.z), delta * 4.5)
		else:
			root.rotation.y = lerp_angle(root.rotation.y, atan2(dir.x, dir.y), delta * 3.5)
		var mv := dir.normalized() * minf(dir.length(), 2.1 * delta)
		root.position.x += mv.x; root.position.z += mv.y
	_keep_clear_of_hero(root, hpos, 2.7)
	root.position.y = _sample_ground_y(Vector2(root.position.x, root.position.z))
	# Fast crab leg scuttle + fierce rhythmic pincer snaps!
	var sc := sin(t * 12.5 + phase)
	legs_l.rotation.z = sc * 0.28; legs_r.rotation.z = -sc * 0.28
	shell.rotation.z = sc * 0.08
	var snap := sin(t * (10.5 if (d_hero < 11.0 or rt > 0.0) else 5.0) + phase)
	claw_l.rotation.x = -0.22 + snap * 0.36; claw_l.rotation.y = snap * 0.32
	claw_r.rotation.x = -0.22 - snap * 0.36; claw_r.rotation.y = -snap * 0.32
