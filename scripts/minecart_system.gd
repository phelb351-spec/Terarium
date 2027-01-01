class_name MinecartSystem
extends Node3D

# =========================================================================
# TERARIUM — 3D TERRARIA-STYLE MINECARTS & RAIL TRACK SYSTEM!
# - Batched single-draw-call 3D Steel-and-Oak Rails (flat, sloped 45 deg,
#   curved, glowing Demogu underground guide studs & wooden bumper stops!)
# - Player-placeable `rail_item` segments that snap cleanly onto voxels AND
#   auto-link with adjacent rails!
# - Riveted 3D Iron/Oak Minecart with 4 spinning spoked wheels, Demogu nose
#   crest, bright underground brass Headlamp (OmniLight3D), rail brake sparks
#   and Terraria-style Minecart Hop (Jump)!
# - FULL 360-DEGREE FREE-AIM COMBAT WHILE RIDING (fire Shotgun/Staff/Sling,
#   reload, throw flasks, slash mobs as you speed over the Lava Citadel!)
# =========================================================================

var hero: RockHero
var chunk_manager: ChunkManager
var hud: GameHUD

# Scenic spline/polyline tracks: Array of {points: Array[Vector3], cum_len: Array[float], total_len: float, mesh: MeshInstance3D}
var _tracks: Array[Dictionary] = []
# Player-placed voxel rail cells: Vector3i -> {pos: Vector3, dir: Vector3, node: Node3D}
var _placed_rails: Dictionary = {}
# Active Minecarts in the world: Array of Dictionary
var _carts: Array[Dictionary] = []
var _ridden_cart_idx := -1

var _rail_mat: StandardMaterial3D
var _cart_mat: StandardMaterial3D
var _glow_mat: StandardMaterial3D
var _spark_mat: StandardMaterial3D

func setup(p_hero: RockHero, p_cm: ChunkManager, p_hud: GameHUD) -> void:
	name = "MinecartSystem"
	hero = p_hero
	chunk_manager = p_cm
	hud = p_hud

	var props_tex: Texture2D = load("res://assets/textures/hytale_props_atlas.png")
	_rail_mat = StandardMaterial3D.new()
	_rail_mat.albedo_texture = props_tex
	_rail_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_rail_mat.vertex_color_use_as_albedo = true
	_rail_mat.roughness = 0.78
	_rail_mat.metallic = 0.08

	_cart_mat = StandardMaterial3D.new()
	_cart_mat.albedo_texture = props_tex
	_cart_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_cart_mat.vertex_color_use_as_albedo = true
	_cart_mat.roughness = 0.82
	_cart_mat.metallic = 0.06

	_glow_mat = StandardMaterial3D.new()
	_glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_glow_mat.vertex_color_use_as_albedo = true

	_spark_mat = StandardMaterial3D.new()
	_spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_spark_mat.albedo_color = Color("#FFD658")

func is_riding() -> bool:
	return _ridden_cart_idx >= 0 and _ridden_cart_idx < _carts.size()

func build_scenic_track(waypoints: Array[Vector3], spawn_cart_at_start := true, spawn_second_cart_dist := -1.0) -> int:
	if waypoints.size() < 2:
		return -1
	# Subdivide long segments gently & round corners into crisp, drivable polyline!
	var pts: Array[Vector3] = []
	for i in range(waypoints.size()):
		var p: Vector3 = waypoints[i]
		if i > 0 and i < waypoints.size() - 1:
			var prev: Vector3 = waypoints[i - 1]
			var nxt: Vector3 = waypoints[i + 1]
			var d1 := (p - prev)
			var d2 := (nxt - p)
			var l1 := d1.length()
			var l2 := d2.length()
			if l1 > 2.2 and l2 > 2.2 and d1.normalized().dot(d2.normalized()) < 0.96:
				# Smooth 3-step beveled corner curve!
				var c0 := p - d1.normalized() * minf(1.8, l1 * 0.32)
				var c2 := p + d2.normalized() * minf(1.8, l2 * 0.32)
				var c1 := c0.lerp(c2, 0.5).lerp(p, 0.45)
				pts.append(c0)
				pts.append(c1)
				pts.append(c2)
				continue
		pts.append(p)

	var cum: Array[float] = [0.0]
	var total := 0.0
	for i in range(1, pts.size()):
		total += pts[i].distance_to(pts[i - 1])
		cum.append(total)

	# Build ONE single batched 3D Mesh for the entire rail line (oak sleepers + twin steel rails + Demogu guide studs + end bumpers!)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_glow := SurfaceTool.new()
	st_glow.begin(Mesh.PRIMITIVE_TRIANGLES)

	var rail_gauge := 0.42
	var step_m := 0.72
	var sample_n := maxi(2, int(ceil(total / step_m)))
	var prev_p := pts[0]
	var prev_r := Vector3.RIGHT
	for si in range(sample_n + 1):
		var s := minf(float(si) * step_m, total)
		var sp := _sample_track_arrays(pts, cum, total, s)
		var pos: Vector3 = sp["pos"]
		var fwd: Vector3 = sp["fwd"]
		var up: Vector3 = sp["up"]
		var right: Vector3 = fwd.cross(up).normalized()
		if right.length_squared() < 0.01:
			right = Vector3.RIGHT

		# Oak wooden crosstie sleeper + iron spikes
		var tie_col := Color("#6E4B2E") if pos.y > 22.0 else Color("#4A344E")
		_add_oriented_box(st, pos + up * 0.04, right, up, fwd, Vector3(1.16, 0.08, 0.17), tie_col)
		_add_oriented_box(st, pos + up * 0.09 + right * rail_gauge, right, up, fwd, Vector3(0.08, 0.04, 0.12), Color("#586270"))
		_add_oriented_box(st, pos + up * 0.09 - right * rail_gauge, right, up, fwd, Vector3(0.08, 0.04, 0.12), Color("#586270"))

		# Subtle glowing magenta Demogu guide stud every 3rd sleeper underground!
		if pos.y < 22.0 and (si % 3) == 0:
			_add_oriented_box(st_glow, pos + up * 0.095, right, up, fwd, Vector3(0.14, 0.04, 0.10), Color("#E84AFF"))

		if si > 0:
			var seg_v := pos - prev_p
			var seg_l := seg_v.length()
			if seg_l > 0.05:
				var seg_f := seg_v / seg_l
				var seg_r := seg_f.cross(Vector3.UP)
				if seg_r.length_squared() < 0.001:
					seg_r = prev_r
				else:
					seg_r = seg_r.normalized()
				var seg_u := seg_r.cross(seg_f).normalized()
				var mid := (prev_p + pos) * 0.5 + seg_u * 0.115
				# Twin continuous steel rail beams!
				_add_oriented_box(st, mid + seg_r * rail_gauge, seg_r, seg_u, seg_f, Vector3(0.075, 0.09, seg_l + 0.06), Color("#B4C0D0"))
				_add_oriented_box(st, mid - seg_r * rail_gauge, seg_r, seg_u, seg_f, Vector3(0.075, 0.09, seg_l + 0.06), Color("#B4C0D0"))
		prev_p = pos
		prev_r = right

	# End wooden/iron buffer bumpers at start & finish of track!
	for end_s in [0.0, total]:
		var ep := _sample_track_arrays(pts, cum, total, end_s)
		var pos: Vector3 = ep["pos"]
		var fwd: Vector3 = ep["fwd"]
		var up: Vector3 = ep["up"]
		var right: Vector3 = fwd.cross(up).normalized()
		_add_oriented_box(st, pos + up * 0.34, right, up, fwd, Vector3(1.18, 0.24, 0.18), Color("#A6382E"))
		_add_oriented_box(st, pos + up * 0.18 + right * 0.44, right, up, fwd, Vector3(0.14, 0.36, 0.16), Color("#4A525E"))
		_add_oriented_box(st, pos + up * 0.18 - right * 0.44, right, up, fwd, Vector3(0.14, 0.36, 0.16), Color("#4A525E"))

	var mi := MeshInstance3D.new()
	mi.name = "ScenicRails_%d" % _tracks.size()
	mi.mesh = st.commit()
	mi.material_override = _rail_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

	var glow_mesh := st_glow.commit()
	if glow_mesh != null and glow_mesh.get_surface_count() > 0:
		var gmi := MeshInstance3D.new()
		gmi.name = "RailGlowStuds_%d" % _tracks.size()
		gmi.mesh = glow_mesh
		gmi.material_override = _glow_mat
		gmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.add_child(gmi)

	var track_idx := _tracks.size()
	_tracks.append({
		"points": pts,
		"cum_len": cum,
		"total_len": total,
		"mesh": mi,
	})

	if spawn_cart_at_start:
		spawn_cart_on_track(track_idx, 1.8)
	if spawn_second_cart_dist > 0.0 and spawn_second_cart_dist < total - 1.5:
		spawn_cart_on_track(track_idx, spawn_second_cart_dist)
	return track_idx

func place_voxel_rail(cell: Vector3i, forward_hint: Vector3) -> bool:
	if _placed_rails.has(cell):
		return false
	var f_flat := Vector3(forward_hint.x, 0.0, forward_hint.z)
	var dir := Vector3.FORWARD
	if absf(f_flat.x) > absf(f_flat.z):
		dir = Vector3(1.0 if f_flat.x >= 0.0 else -1.0, 0.0, 0.0)
	else:
		dir = Vector3(0.0, 0.0, 1.0 if f_flat.z >= 0.0 else -1.0)

	var pos := Vector3(cell) + Vector3(0.5, 0.0, 0.5)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var up := Vector3.UP
	var right := dir.cross(up).normalized()
	for tz in [-0.30, 0.30]:
		_add_oriented_box(st, Vector3(0.0, 0.04, 0.0) + dir * tz, right, up, dir, Vector3(0.96, 0.07, 0.15), Color("#6E4B2E"))
	_add_oriented_box(st, Vector3(0.0, 0.11, 0.0) + right * 0.38, right, up, dir, Vector3(0.075, 0.085, 1.02), Color("#B4C0D0"))
	_add_oriented_box(st, Vector3(0.0, 0.11, 0.0) - right * 0.38, right, up, dir, Vector3(0.075, 0.085, 1.02), Color("#B4C0D0"))
	var mi := MeshInstance3D.new()
	mi.name = "Rail_%d_%d_%d" % [cell.x, cell.y, cell.z]
	mi.mesh = st.commit()
	mi.material_override = _rail_mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

	_placed_rails[cell] = {"pos": pos, "dir": dir, "node": mi}
	return true

func spawn_cart_on_track(track_idx: int, dist_along: float) -> int:
	if track_idx < 0 or track_idx >= _tracks.size():
		return -1
	var tr: Dictionary = _tracks[track_idx]
	var sp := _sample_track_arrays(tr["points"] as Array[Vector3], tr["cum_len"] as Array[float], float(tr["total_len"]), dist_along)
	var cart := _build_minecart_node()
	cart["track_idx"] = track_idx
	cart["dist"] = clampf(dist_along, 0.6, maxf(0.6, float(tr["total_len"]) - 0.6))
	cart["speed"] = 0.0
	cart["free_mode"] = false
	cart["hop_y"] = 0.0
	cart["hop_vy"] = 0.0
	cart["wheel_rot"] = 0.0
	var root: Node3D = cart["root"] as Node3D
	root.position = sp["pos"] as Vector3
	_orient_cart(root, sp["fwd"] as Vector3, sp["up"] as Vector3)
	_carts.append(cart)
	return _carts.size() - 1

func spawn_free_cart_at(world_pos: Vector3, forward_dir: Vector3) -> int:
	# If placed near a scenic track, snap smoothly onto it!
	var snap := _find_nearest_track_point(world_pos, 2.4)
	if bool(snap.get("found", false)):
		return spawn_cart_on_track(int(snap["track_idx"]), float(snap["dist"]))
	var cart := _build_minecart_node()
	cart["track_idx"] = -1
	cart["dist"] = 0.0
	cart["speed"] = 0.0
	cart["free_mode"] = true
	cart["free_fwd"] = Vector3(forward_dir.x, 0.0, forward_dir.z).normalized()
	if (cart["free_fwd"] as Vector3).length_squared() < 0.01:
		cart["free_fwd"] = Vector3.FORWARD
	cart["hop_y"] = 0.0
	cart["hop_vy"] = 0.0
	cart["wheel_rot"] = 0.0
	var root: Node3D = cart["root"] as Node3D
	root.position = world_pos
	_orient_cart(root, cart["free_fwd"] as Vector3, Vector3.UP)
	_carts.append(cart)
	return _carts.size() - 1

func _build_minecart_node() -> Dictionary:
	var root := Node3D.new()
	root.name = "Minecart3D_%d" % _carts.size()
	add_child(root)

	var body_pivot := Node3D.new()
	body_pivot.name = "BodyPivot"
	root.add_child(body_pivot)

	# Sculpted Riveted Iron + Honey Oak 3D Terraria Minecart Tub mapped onto hytale_props_atlas.png!
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var iron_dark := Color(0.86, 0.90, 0.96)
	var iron_rim := Color(1.04, 1.08, 1.14)
	var oak_side := Color(1.02, 0.96, 0.90)
	var brass := Color(1.08, 0.96, 0.72)

	# Heavy undercarriage chassis frame + floor deck
	_add_box_st(st, Vector3(0.0, 0.28, 0.0), Vector3(0.96, 0.12, 1.44), iron_dark, 1, 0)
	_add_box_st(st, Vector3(0.0, 0.35, 0.0), Vector3(0.92, 0.06, 1.38), oak_side, 2, 0)
	# Hollow 4-sided cart tub walls (player sits comfortably INSIDE!)
	_add_box_st(st, Vector3(-0.46, 0.64, 0.0), Vector3(0.10, 0.56, 1.42), oak_side, 2, 0)
	_add_box_st(st, Vector3( 0.46, 0.64, 0.0), Vector3(0.10, 0.56, 1.42), oak_side, 2, 0)
	_add_box_st(st, Vector3(0.0, 0.64, -0.68), Vector3(0.98, 0.56, 0.10), oak_side, 2, 0) # Front nose
	_add_box_st(st, Vector3(0.0, 0.64,  0.68), Vector3(0.98, 0.56, 0.10), oak_side, 2, 0) # Back wall
	# Reinforced iron top lip & corner straps + brass rivets!
	_add_box_st(st, Vector3(-0.48, 0.94, 0.0), Vector3(0.14, 0.08, 1.50), iron_rim, 1, 0)
	_add_box_st(st, Vector3( 0.48, 0.94, 0.0), Vector3(0.14, 0.08, 1.50), iron_rim, 1, 0)
	_add_box_st(st, Vector3(0.0, 0.94, -0.70), Vector3(1.06, 0.08, 0.14), iron_rim, 1, 0)
	_add_box_st(st, Vector3(0.0, 0.94,  0.70), Vector3(1.06, 0.08, 0.14), iron_rim, 1, 0)
	for cx in [-0.47, 0.47]:
		for cz in [-0.66, 0.0, 0.66]:
			_add_box_st(st, Vector3(cx, 0.64, cz), Vector3(0.13, 0.58, 0.09), iron_dark, 1, 0)
	# Front iron bumper & brass headlamp housing!
	_add_box_st(st, Vector3(0.0, 0.34, -0.78), Vector3(0.86, 0.14, 0.12), iron_rim, 1, 0)
	_add_box_st(st, Vector3(0.0, 0.78, -0.76), Vector3(0.24, 0.22, 0.16), brass, 1, 1)
	# Internal dark walnut bench seat
	_add_box_st(st, Vector3(0.0, 0.45, 0.14), Vector3(0.76, 0.14, 0.44), Color(0.96, 0.88, 0.80), 3, 0)

	var bmi := MeshInstance3D.new()
	bmi.mesh = st.commit()
	bmi.material_override = _cart_mat
	bmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body_pivot.add_child(bmi)

	# Glowing Brass Headlamp Lens + Demogu Magenta Crest Accent on front nose!
	var g_st := SurfaceTool.new()
	g_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_box_st(g_st, Vector3(0.0, 0.78, -0.85), Vector3(0.16, 0.14, 0.04), Color("#FFF0A6"))
	_add_box_st(g_st, Vector3(0.0, 0.56, -0.74), Vector3(0.22, 0.12, 0.05), Color("#F048FF"))
	var gmi := MeshInstance3D.new()
	gmi.mesh = g_st.commit()
	gmi.material_override = _glow_mat
	gmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body_pivot.add_child(gmi)

	# Headlamp OmniLight3D (illuminates dark tunnels & Citadel tracks while riding!)
	var lamp := OmniLight3D.new()
	lamp.name = "Headlamp"
	lamp.position = Vector3(0.0, 0.95, -1.35)
	lamp.light_color = Color("#FFCA74")
	lamp.light_energy = 1.65
	lamp.omni_range = 14.5
	lamp.omni_attenuation = 1.65
	lamp.visible = false
	body_pivot.add_child(lamp)

	# 4 Spinning Spoked Iron Wheels!
	var wheels: Array[Node3D] = []
	var w_cyl := CylinderMesh.new()
	w_cyl.top_radius = 0.20; w_cyl.bottom_radius = 0.20; w_cyl.height = 0.10; w_cyl.radial_segments = 10
	var hub_box := BoxMesh.new(); hub_box.size = Vector3(0.12, 0.28, 0.07)
	var w_mat := StandardMaterial3D.new(); w_mat.albedo_color = Color("#3A424E"); w_mat.metallic = 0.45; w_mat.roughness = 0.42
	var h_mat := StandardMaterial3D.new(); h_mat.albedo_color = Color("#C4CEDC"); h_mat.metallic = 0.55; h_mat.roughness = 0.35
	for wp in [Vector3(-0.42, 0.22, -0.44), Vector3(0.42, 0.22, -0.44), Vector3(-0.42, 0.22, 0.44), Vector3(0.42, 0.22, 0.44)]:
		var wn := Node3D.new()
		wn.position = wp
		var wmi := MeshInstance3D.new(); wmi.mesh = w_cyl; wmi.material_override = w_mat; wmi.rotation.z = PI * 0.5
		wmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		wn.add_child(wmi)
		var hmi := MeshInstance3D.new(); hmi.mesh = hub_box; hmi.material_override = h_mat
		hmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		wn.add_child(hmi)
		body_pivot.add_child(wn)
		wheels.append(wn)

	# Rear Rail Sparks Particle Burst (lights up at speed & braking!)
	var sparks := CPUParticles3D.new()
	var sb := BoxMesh.new(); sb.size = Vector3(0.06, 0.06, 0.06)
	sparks.mesh = sb; sparks.material_override = _spark_mat
	sparks.emitting = false; sparks.amount = 14; sparks.lifetime = 0.38
	sparks.position = Vector3(0.0, 0.16, 0.55)
	sparks.direction = Vector3(0.0, 0.65, 1.0); sparks.spread = 32.0
	sparks.initial_velocity_min = 2.4; sparks.initial_velocity_max = 5.2
	sparks.gravity = Vector3(0.0, -14.0, 0.0)
	sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body_pivot.add_child(sparks)

	return {
		"root": root,
		"body": body_pivot,
		"wheels": wheels,
		"lamp": lamp,
		"sparks": sparks,
	}

func try_interact_nearest_cart(max_dist := 3.6) -> bool:
	if hero == null:
		return false
	if is_riding():
		dismount_cart()
		return true
	var best_i := -1
	var best_d := max_dist
	for i in range(_carts.size()):
		var r: Node3D = _carts[i]["root"] as Node3D
		if r == null or not is_instance_valid(r):
			continue
		var d := r.global_position.distance_to(hero.global_position)
		if d < best_d:
			best_d = d
			best_i = i
	if best_i >= 0:
		mount_cart(best_i)
		return true
	return false

func mount_cart(cart_idx: int) -> void:
	if hero == null or cart_idx < 0 or cart_idx >= _carts.size():
		return
	_ridden_cart_idx = cart_idx
	hero.riding_cart = true
	hero.is_sitting = false
	hero.velocity = Vector3.ZERO
	var c: Dictionary = _carts[cart_idx]
	var lamp: OmniLight3D = c.get("lamp") as OmniLight3D
	if lamp != null:
		lamp.visible = true
	_sync_hero_to_cart(c, 0.016)
	if hud != null:
		hud.show_toast("Carrinho de Mina! W/S acelerar · Pular salta · Usar sai", Color("#FFD86A"))

func dismount_cart() -> void:
	if not is_riding():
		return
	var c: Dictionary = _carts[_ridden_cart_idx]
	var root: Node3D = c["root"] as Node3D
	var lamp: OmniLight3D = c.get("lamp") as OmniLight3D
	if lamp != null:
		lamp.visible = false
	var sparks: CPUParticles3D = c.get("sparks") as CPUParticles3D
	if sparks != null:
		sparks.emitting = false
	c["speed"] = float(c.get("speed", 0.0)) * 0.25
	_ridden_cart_idx = -1
	if hero != null:
		hero.riding_cart = false
		if root != null:
			var side := root.global_basis.x.normalized() * 1.15
			var cand := root.global_position + side + Vector3(0.0, 0.35, 0.0)
			if chunk_manager != null and VoxelIds.is_solid(chunk_manager.get_voxel_world(floori(cand.x), floori(cand.y + 0.4), floori(cand.z))):
				cand = root.global_position + Vector3(0.0, 1.15, 0.0)
			hero.position = cand
			hero.velocity = Vector3(0.0, 2.5, 0.0)
	if hud != null:
		hud.show_toast("Saiu do Carrinho de Mina.", Color("#B8D4E8"))

func request_cart_jump() -> void:
	if not is_riding():
		return
	var c: Dictionary = _carts[_ridden_cart_idx]
	if float(c.get("hop_y", 0.0)) <= 0.05:
		c["hop_vy"] = 8.4
		var sparks: CPUParticles3D = c.get("sparks") as CPUParticles3D
		if sparks != null:
			sparks.emitting = true

func _physics_process(delta: float) -> void:
	if hero == null or hero.controls_locked:
		return
	if not is_riding():
		# Gently coast any unmounted moving carts to a smooth stop
		for c in _carts:
			var spd := float(c.get("speed", 0.0))
			if absf(spd) > 0.08:
				spd = lerpf(spd, 0.0, 1.0 - exp(-2.4 * delta))
				c["speed"] = spd
				_advance_cart(c, delta, 0.0)
		return

	var c: Dictionary = _carts[_ridden_cart_idx]
	# Read forward/reverse throttle from Keyboard OR Mobile Joystick!
	var thr := 0.0
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		thr += 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		thr -= 1.0
	if absf(hero.move_input.y) > 0.12:
		thr = clampf(-hero.move_input.y, -1.0, 1.0)

	# Crouch/Ctrl cleanly dismounts!
	if hero.crouch_held or Input.is_key_pressed(KEY_C) or Input.is_key_pressed(KEY_CTRL):
		hero.crouch_held = false
		dismount_cart()
		return
	if Input.is_key_pressed(KEY_SPACE):
		request_cart_jump()

	_advance_cart(c, delta, thr)
	_sync_hero_to_cart(c, delta)

func _advance_cart(c: Dictionary, delta: float, thr: float) -> void:
	var root: Node3D = c["root"] as Node3D
	var body: Node3D = c["body"] as Node3D
	var speed := float(c.get("speed", 0.0))

	# Hop physics (Terraria Minecart Jump!)
	var hop_y := float(c.get("hop_y", 0.0))
	var hop_vy := float(c.get("hop_vy", 0.0))
	if hop_y > 0.0 or hop_vy > 0.0:
		hop_vy -= 22.0 * delta
		hop_y += hop_vy * delta
		if hop_y <= 0.0:
			hop_y = 0.0
			hop_vy = 0.0
	c["hop_y"] = hop_y
	c["hop_vy"] = hop_vy

	var fwd_vec := -root.global_basis.z
	if not bool(c.get("free_mode", false)):
		var tidx := int(c.get("track_idx", -1))
		if tidx >= 0 and tidx < _tracks.size():
			var tr: Dictionary = _tracks[tidx]
			var pts: Array[Vector3] = tr["points"]
			var cum: Array[float] = tr["cum_len"]
			var total := float(tr["total_len"])
			var dist := float(c.get("dist", 0.0))
			var sp0 := _sample_track_arrays(pts, cum, total, dist)
			var slope_y: float = (sp0["fwd"] as Vector3).y

			# Natural gravity boost downhill + responsive Terraria engine acceleration!
			var grav_accel := -slope_y * 9.5
			if absf(thr) > 0.05:
				speed += thr * 11.5 * delta
			else:
				speed = lerpf(speed, 0.0, 1.0 - exp(-0.85 * delta))
			speed = clampf(speed + grav_accel * delta, -11.5, 14.5)
			dist += speed * delta
			if dist <= 0.55:
				dist = 0.55
				if speed < 0.0: speed = -speed * 0.25
			elif dist >= total - 0.55:
				dist = total - 0.55
				if speed > 0.0: speed = -speed * 0.25
			c["dist"] = dist
			c["speed"] = speed

			var sp := _sample_track_arrays(pts, cum, total, dist)
			fwd_vec = sp["fwd"] as Vector3
			root.position = (sp["pos"] as Vector3) + Vector3(0.0, hop_y, 0.0)
			_orient_cart(root, fwd_vec, sp["up"] as Vector3)
	else:
		# Free player-placed rail cart mode!
		var ff: Vector3 = c.get("free_fwd", Vector3.FORWARD)
		if absf(thr) > 0.05:
			speed = clampf(speed + thr * 10.0 * delta, -9.0, 11.0)
		else:
			speed = lerpf(speed, 0.0, 1.0 - exp(-2.2 * delta))
		var np := root.position + ff * speed * delta
		var ncell := Vector3i(floori(np.x), floori(np.y + 0.1), floori(np.z))
		if _placed_rails.has(ncell):
			var rinfo: Dictionary = _placed_rails[ncell]
			var rdir: Vector3 = rinfo["dir"]
			if rdir.dot(ff) < 0.0:
				rdir = -rdir
			ff = ff.lerp(rdir, 0.35).normalized()
			c["free_fwd"] = ff
			root.position = Vector3(np.x, float(ncell.y) + hop_y, np.z)
		else:
			# End of placed rail -> stop gently!
			speed *= 0.35
		c["speed"] = speed
		fwd_vec = ff
		_orient_cart(root, fwd_vec, Vector3.UP)

	# Spin all 4 spoked wheels proportional to speed & kick sparks at speed/braking!
	var wrot := float(c.get("wheel_rot", 0.0)) + (speed * delta) / 0.20
	c["wheel_rot"] = wrot
	for w in (c.get("wheels", []) as Array):
		(w as Node3D).rotation.x = -wrot
	if body != null:
		body.position.y = sin(wrot * 2.0) * 0.012 if absf(speed) > 1.5 and hop_y <= 0.01 else 0.0
	var sparks: CPUParticles3D = c.get("sparks") as CPUParticles3D
	if sparks != null:
		sparks.emitting = (absf(speed) > 6.2 or (absf(speed) > 2.2 and signf(thr) == -signf(speed))) and hop_y <= 0.05

func _sync_hero_to_cart(c: Dictionary, _delta: float) -> void:
	if hero == null:
		return
	var root: Node3D = c["root"] as Node3D
	var speed := float(c.get("speed", 0.0))
	var fwd := -root.global_basis.z
	# Seat hero cleanly inside the Minecart tub with shoulders & held weapons rising clearly above cart rim!
	hero.position = root.global_position + Vector3(0.0, 0.48, 0.0)
	hero.velocity = fwd * speed
	hero._facing_yaw = atan2(fwd.x, fwd.z)
	if hero.visual_pivot != null:
		hero.visual_pivot.rotation.y = hero._facing_yaw

func _orient_cart(root: Node3D, fwd: Vector3, up: Vector3) -> void:
	var f := fwd.normalized()
	if f.length_squared() < 0.001:
		return
	var r := f.cross(up)
	if r.length_squared() < 0.001:
		r = Vector3.RIGHT
	else:
		r = r.normalized()
	var u := r.cross(f).normalized()
	# Godot forward is -Z!
	root.basis = Basis(r, u, -f)

func _find_nearest_track_point(pos: Vector3, max_dist: float) -> Dictionary:
	var best_d := max_dist
	var best_t := -1
	var best_s := 0.0
	for ti in range(_tracks.size()):
		var tr: Dictionary = _tracks[ti]
		var pts: Array[Vector3] = tr["points"]
		var cum: Array[float] = tr["cum_len"]
		var total := float(tr["total_len"])
		var s := 0.0
		while s <= total:
			var sp := _sample_track_arrays(pts, cum, total, s)
			var d := pos.distance_to(sp["pos"] as Vector3)
			if d < best_d:
				best_d = d
				best_t = ti
				best_s = s
			s += 1.0
	return {"found": best_t >= 0, "track_idx": best_t, "dist": best_s}

static func _sample_track_arrays(pts: Array[Vector3], cum: Array[float], total: float, s: float) -> Dictionary:
	var sc := clampf(s, 0.0, maxf(total, 0.001))
	var idx := 0
	for i in range(1, cum.size()):
		if sc <= cum[i] or i == cum.size() - 1:
			idx = i - 1
			break
	var s0 := cum[idx]
	var s1 := cum[idx + 1]
	var u := clampf((sc - s0) / maxf(s1 - s0, 0.0001), 0.0, 1.0)
	var p0 := pts[idx]
	var p1 := pts[idx + 1]
	var pos := p0.lerp(p1, u)
	var fwd := (p1 - p0).normalized()
	if fwd.length_squared() < 0.001:
		fwd = Vector3.FORWARD
	var right := fwd.cross(Vector3.UP)
	if right.length_squared() < 0.001:
		right = Vector3.RIGHT
	else:
		right = right.normalized()
	var up := right.cross(fwd).normalized()
	return {"pos": pos, "fwd": fwd, "up": up}

static func _add_box_st(st: SurfaceTool, c: Vector3, sz: Vector3, col: Color, acol := 1, arow := 0) -> void:
	_add_oriented_box(st, c, Vector3.RIGHT, Vector3.UP, Vector3.FORWARD, sz, col, acol, arow)

static func _add_oriented_box(st: SurfaceTool, c: Vector3, rx: Vector3, ry: Vector3, rz: Vector3, sz: Vector3, col: Color, acol := -1, arow := 0) -> void:
	var tc := acol
	var tr := arow
	if tc < 0:
		# Auto-pick Honey Oak (2,0) for warm wood tints, Forged Iron (1,0) for steel/grey, Terracotta/Brass (1,1) for gold/red
		if col.r > col.b + 0.14 and col.g > 0.28 and col.g < 0.72:
			tc = 2; tr = 0
		elif col.r > 0.75 and col.g > 0.62 and col.b < 0.45:
			tc = 1; tr = 1
		else:
			tc = 1; tr = 0
	var pad_u := 1.5 / 512.0
	var pad_v := 1.5 / 256.0
	var u0 := float(tc) * 0.25 + pad_u
	var u1 := float(tc + 1) * 0.25 - pad_u
	var v0 := float(tr) * 0.50 + pad_v
	var v1 := float(tr + 1) * 0.50 - pad_v
	var hx := sz.x * 0.5; var hy := sz.y * 0.5; var hz := sz.z * 0.5
	var b := Basis(rx, ry, rz)
	var faces := [
		[Vector3.UP,      Vector3(-hx, hy,-hz), Vector3( hx, hy,-hz), Vector3( hx, hy, hz), Vector3(-hx, hy, hz), 1.06],
		[Vector3.DOWN,    Vector3(-hx,-hy, hz), Vector3( hx,-hy, hz), Vector3( hx,-hy,-hz), Vector3(-hx,-hy,-hz), 0.68],
		[Vector3.BACK,    Vector3(-hx,-hy, hz), Vector3( hx,-hy, hz), Vector3( hx, hy, hz), Vector3(-hx, hy, hz), 0.94],
		[Vector3.FORWARD, Vector3( hx,-hy,-hz), Vector3(-hx,-hy,-hz), Vector3(-hx, hy,-hz), Vector3( hx, hy,-hz), 0.86],
		[Vector3.RIGHT,   Vector3( hx,-hy, hz), Vector3( hx,-hy,-hz), Vector3( hx, hy,-hz), Vector3( hx, hy, hz), 0.90],
		[Vector3.LEFT,    Vector3(-hx,-hy,-hz), Vector3(-hx,-hy, hz), Vector3(-hx, hy, hz), Vector3(-hx, hy,-hz), 0.82],
	]
	for f in faces:
		var n := (b * (f[0] as Vector3)).normalized()
		var fc := Color(col.r * float(f[5]), col.g * float(f[5]), col.b * float(f[5]), 1.0)
		st.set_normal(n); st.set_color(fc)
		var p0 := c + b * (f[1] as Vector3); var p1 := c + b * (f[2] as Vector3)
		var p2 := c + b * (f[3] as Vector3); var p3 := c + b * (f[4] as Vector3)
		if (p1 - p0).cross(p2 - p0).dot(n) <= 0.0:
			st.set_uv(Vector2(u0, v1)); st.add_vertex(p0)
			st.set_uv(Vector2(u1, v1)); st.add_vertex(p1)
			st.set_uv(Vector2(u1, v0)); st.add_vertex(p2)
			st.set_uv(Vector2(u0, v1)); st.add_vertex(p0)
			st.set_uv(Vector2(u1, v0)); st.add_vertex(p2)
			st.set_uv(Vector2(u0, v0)); st.add_vertex(p3)
		else:
			st.set_uv(Vector2(u0, v1)); st.add_vertex(p0)
			st.set_uv(Vector2(u1, v0)); st.add_vertex(p2)
			st.set_uv(Vector2(u1, v1)); st.add_vertex(p1)
			st.set_uv(Vector2(u0, v1)); st.add_vertex(p0)
			st.set_uv(Vector2(u0, v0)); st.add_vertex(p3)
			st.set_uv(Vector2(u1, v0)); st.add_vertex(p2)
