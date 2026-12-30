class_name RockHero
extends CharacterBody3D

# =========================================================================
# TERARIUM — FULL HYTALE-STYLE 3D CHARACTER CONTROLLER!
# - Powered by our articulated 64px HytaleAvatar (skin, hair, eyes, clothes,
#   hats, capes, dynamic 3D right-hand equipped sword/pickaxe/axe/bow/torch!)
# - Full Hytale movement suite:
#   * Walk & Auto-Sprint (consumes Stamina gently, regenerates smoothly)
#   * Crouch / Sneak (C / Ctrl / HUD button)
#   * Jump with Coyote Time (0.12s) & Jump Buffering
#   * AUTOMATIC LEDGE MANTLE (smooth 2-hand pull-up onto 1.1..2.35m ledges!)
#   * WALL / CLIFF CLIMBING (hand-over-hand climbing on tall cliffs >2.35m!)
#   * Combat Dodge-Roll (360-deg tuck roll + dust puff + stamina cost)
#   * River Swimming & Weapon/Tool Attack Slash!
# =========================================================================

signal dashed(world_pos: Vector3)
signal vitals_changed(hp: float, max_hp: float, stamina: float, max_stamina: float)
signal state_label_changed(state_text: String)
signal melee_attack_executed(origin: Vector3, forward: Vector3, dmg_mult: float, reach: float, combo_step: int, knockback: float)
signal mine_action_requested(origin: Vector3, forward: Vector3)
signal player_damaged(amount: int, reason: String)

const HALF_SIZE := 0.0 # Feet sit flush at local Y = 0.0!
const RADIUS := 0.36
const WALK_SPEED := 5.8
const SPRINT_SPEED := 9.6
const CROUCH_SPEED := 3.1
const CLIMB_SPEED := 3.8
const ROLL_SPEED := 13.5
const JUMP_VELOCITY := 9.8
const GRAVITY := 25.0
const FLY_SPEED := 36.0

var world_ref: Node
var avatar: HytaleAvatar
var visual_pivot: Node3D
var shadow_disc: MeshInstance3D
var camera_rig: Node3D
var camera: Camera3D
var dust_particles: CPUParticles3D
var splash_particles: CPUParticles3D

var move_input := Vector2.ZERO
var sprint_held := false
var crouch_held := false
var block_held := false
var cam_yaw := -0.14
var cam_pitch := -0.18
var cam_distance := 5.4
var cam_sensitivity := 1.0
var auto_climb_enabled := true
var fly_mode := false
var controls_locked := false # Locked while inside Menu / Avatar Creator / Inventory

# Player Vitals & Combat State (Hytale-style 3-hit combo, charged strike, block, i-frames, fall damage!)
var hp := 100.0
var max_hp := 100.0
var stamina := 100.0
var max_stamina := 100.0
var _stamina_regen_delay := 0.0
var _invuln_t := 0.0
var _cam_shake := 0.0
var _combo_step := 0
var _combo_reset_t := 0.0
var _attack_cd := 0.0
var _fall_peak_y := -999.0
var _was_airborne := false
var _knock_vel := Vector3.ZERO

# Movement State Timers
var _coyote_t := 0.0
var _jump_buf_t := 0.0
var _roll_t := 0.0
var _roll_cd := 0.0
var _roll_dir := Vector3.FORWARD

# Ledge Mantle State
var _mantling := false
var _mantle_t := 0.0
var _mantle_dur := 0.34
var _mantle_from := Vector3.ZERO
var _mantle_to := Vector3.ZERO

# Wall / Cliff Climb State
var _climbing := false
var _climb_normal := Vector3.BACK
var _climb_top_y := 0.0

var _facing_yaw := 0.0
var _last_state := "idle"

func _ready() -> void:
	name = "PlayerHero"
	floor_max_angle = deg_to_rad(52.0)
	_build_avatar()
	_build_contact_shadow()
	_build_collider()
	_build_camera_rig()
	_build_particles()

	var sx := WorldMath.PLAYER_SPAWN_XZ.x
	var sz := WorldMath.PLAYER_SPAWN_XZ.y
	var sy := _sample_h(sx, sz)
	position = Vector3(sx, sy, sz)

func _sample_h(x: float, z: float) -> float:
	if world_ref != null and world_ref.has_method("sample_height_fast"):
		return float(world_ref.call("sample_height_fast", x, z))
	return WorldMath.get_height(x, z)

func _build_avatar() -> void:
	visual_pivot = Node3D.new()
	visual_pivot.name = "VisualPivot"
	add_child(visual_pivot)

	avatar = HytaleAvatar.new()
	avatar.name = "HytaleAvatar"
	visual_pivot.add_child(avatar)

func apply_avatar_config(cfg: Dictionary) -> void:
	if avatar != null:
		avatar.rebuild(cfg)

func set_equipped_mesh(mesh_id: String) -> void:
	if avatar != null:
		avatar.set_equipped_mesh(mesh_id)

func _build_contact_shadow() -> void:
	var quad := PlaneMesh.new()
	quad.size = Vector2(1.05, 1.05)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/ground_shadow.gdshader")
	mat.set_shader_parameter("shadow_color", Color(0.08, 0.20, 0.24, 0.36))
	shadow_disc = MeshInstance3D.new()
	shadow_disc.name = "HeroContactShadow"
	shadow_disc.mesh = quad
	shadow_disc.material_override = mat
	shadow_disc.layers = 1
	shadow_disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(shadow_disc)

func _build_collider() -> void:
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = RADIUS
	cap.height = 1.72
	cs.shape = cap
	cs.position = Vector3(0.0, 0.86, 0.0)
	add_child(cs)

func _build_camera_rig() -> void:
	camera_rig = Node3D.new()
	camera_rig.name = "CameraRig"
	camera_rig.position = Vector3(0.0, 1.48, 0.0)
	add_child(camera_rig)

	camera = Camera3D.new()
	camera.name = "PlayerCamera"
	camera.fov = 60.0
	camera.near = 0.14
	camera.far = 340.0
	camera.cull_mask = 1
	camera_rig.add_child(camera)
	_update_camera_transform()

func _build_particles() -> void:
	var dm := StandardMaterial3D.new()
	dm.albedo_color = Color(0.84, 0.80, 0.66, 0.82)
	dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var b := BoxMesh.new(); b.size = Vector3(0.14, 0.14, 0.14)

	dust_particles = CPUParticles3D.new()
	dust_particles.mesh = b
	dust_particles.material_override = dm
	dust_particles.amount = 14
	dust_particles.lifetime = 0.40
	dust_particles.emitting = false
	dust_particles.direction = Vector3(0.0, 1.0, 0.0)
	dust_particles.spread = 58.0
	dust_particles.initial_velocity_min = 1.2
	dust_particles.initial_velocity_max = 3.0
	dust_particles.gravity = Vector3(0.0, -5.0, 0.0)
	add_child(dust_particles)

	var sm := StandardMaterial3D.new()
	sm.albedo_color = Color(0.62, 0.90, 0.98, 0.86)
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	splash_particles = CPUParticles3D.new()
	splash_particles.mesh = b
	splash_particles.material_override = sm
	splash_particles.amount = 16
	splash_particles.lifetime = 0.45
	splash_particles.emitting = false
	splash_particles.direction = Vector3(0.0, 1.0, 0.0)
	splash_particles.spread = 65.0
	splash_particles.initial_velocity_min = 1.6
	splash_particles.initial_velocity_max = 4.0
	splash_particles.gravity = Vector3(0.0, -8.5, 0.0)
	add_child(splash_particles)

func sync_shadow_map(_world: Node) -> void:
	pass # Uses real DirectionalLight3D shadows now!

func set_joystick_input(vec: Vector2) -> void:
	move_input = vec

func rotate_camera(dx: float, dy: float) -> void:
	if controls_locked:
		return
	var s := 0.0056 * cam_sensitivity
	cam_yaw -= dx * s
	cam_pitch = clampf(cam_pitch - dy * s, deg_to_rad(-55.0), deg_to_rad(32.0))

func request_jump() -> void:
	if controls_locked:
		return
	if _climbing:
		# Kick off the wall upward & slightly backward!
		_climbing = false
		velocity = _climb_normal * 4.5 + Vector3(0.0, JUMP_VELOCITY * 0.88, 0.0)
		return
	_jump_buf_t = 0.16

func request_dash() -> void:
	# Combat Dodge-Roll (replaces old rock dash!)
	if controls_locked or _mantling or _climbing:
		return
	if _roll_cd > 0.0 or stamina < 18.0:
		return
	stamina = maxf(0.0, stamina - 20.0)
	_stamina_regen_delay = 0.65
	_roll_t = 0.42
	_roll_cd = 0.72
	var fwd := Vector3(sin(_facing_yaw), 0.0, cos(_facing_yaw)).normalized()
	_roll_dir = fwd
	dust_particles.emitting = true
	dashed.emit(global_position)

func request_attack() -> void:
	if controls_locked or avatar == null or _attack_cd > 0.0:
		return
	_combo_step = (_combo_step % 3) + 1
	_combo_reset_t = 0.92
	_attack_cd = 0.34 if _combo_step == 3 else 0.24
	var aim := get_aim_origin_and_dir()
	var orig: Vector3 = aim[0]
	var fwd: Vector3 = aim[1]
	_facing_yaw = atan2(fwd.x, fwd.z)
	var step_dir := Vector3(fwd.x, 0.0, fwd.z)
	if step_dir.length_squared() > 0.001:
		_knock_vel += step_dir.normalized() * (3.8 if _combo_step == 3 else 2.2)
	_cam_shake = maxf(_cam_shake, 0.28 if _combo_step == 3 else 0.14)
	var mult := 1.8 if _combo_step == 3 else 1.0
	var kb := 8.5 if _combo_step == 3 else 4.2
	var trail_c := Color(1.0, 0.86, 0.42, 0.86) if _combo_step == 3 else Color(0.92, 0.96, 1.0, 0.72)
	avatar.trigger_attack(_combo_step, trail_c)
	melee_attack_executed.emit(orig, fwd, mult, 2.85, _combo_step, kb)
	mine_action_requested.emit(orig, fwd)
	dashed.emit(global_position)

func toggle_crouch() -> void:
	crouch_held = not crouch_held

func toggle_fly_mode() -> void:
	fly_mode = not fly_mode
	_climbing = false
	_mantling = false
	velocity = Vector3.ZERO

func _read_keyboard_input() -> Vector2:
	if controls_locked:
		return Vector2.ZERO
	var v := Vector2.ZERO
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP): v.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN): v.y += 1.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT): v.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT): v.x += 1.0
	return v.normalized() if v.length() > 1.0 else v

func _physics_process(delta: float) -> void:
	_roll_cd = maxf(0.0, _roll_cd - delta)
	_jump_buf_t = maxf(0.0, _jump_buf_t - delta)
	_stamina_regen_delay = maxf(0.0, _stamina_regen_delay - delta)

	if controls_locked:
		velocity = Vector3.ZERO
		if avatar != null:
			avatar.update_animation("preview", 0.0, delta)
		return

	var kb := _read_keyboard_input()
	var inp := move_input if move_input.length() > 0.05 else kb
	var want_sprint := (sprint_held or Input.is_key_pressed(KEY_SHIFT) or move_input.length() > 0.84) and not crouch_held and stamina > 4.0
	var want_crouch := crouch_held or Input.is_key_pressed(KEY_C) or Input.is_key_pressed(KEY_CTRL)
	var sea := float(WorldGenContext.SEA_LEVEL)

	var cam_fwd := Vector3(-sin(cam_yaw), 0.0, -cos(cam_yaw)).normalized()
	var cam_right := Vector3(cos(cam_yaw), 0.0, -sin(cam_yaw)).normalized()
	var wish_dir := cam_right * inp.x - cam_fwd * inp.y
	if wish_dir.length() > 1.0:
		wish_dir = wish_dir.normalized()

	var anim_state := "idle"
	var climb_vec := Vector2.ZERO
	var roll_u := 0.0
	var mantle_u := 0.0

	# --- 1. ACTIVE LEDGE MANTLE (smooth 2-hand climb-up onto 1.1..2.35m ledge!) ---
	if _mantling:
		_mantle_t += delta / _mantle_dur
		mantle_u = clampf(_mantle_t, 0.0, 1.0)
		var su := mantle_u * mantle_u * (3.0 - 2.0 * mantle_u)
		# Vertical lift first, then horizontal vault over rim!
		var horiz_u := smoothstep(0.32, 1.0, mantle_u)
		var vert_u := smoothstep(0.0, 0.72, mantle_u)
		position = Vector3(
			lerpf(_mantle_from.x, _mantle_to.x, horiz_u),
			lerpf(_mantle_from.y, _mantle_to.y, vert_u),
			lerpf(_mantle_from.z, _mantle_to.z, horiz_u)
		)
		velocity = Vector3.ZERO
		anim_state = "mantle"
		if mantle_u >= 1.0:
			_mantling = false
			position = _mantle_to
	# --- 2. ACTIVE WALL / CLIFF CLIMBING (hand-over-hand climbing!) ---
	elif _climbing:
		var climb_up := -inp.y
		var climb_side := inp.x
		climb_vec = Vector2(climb_side, climb_up)
		if climb_vec.length() > 0.1:
			stamina = maxf(0.0, stamina - 12.0 * delta)
			_stamina_regen_delay = 0.5
		var side_dir := Vector3.UP.cross(_climb_normal).normalized()
		position += Vector3(0.0, climb_up * CLIMB_SPEED * delta, 0.0) + side_dir * (climb_side * CLIMB_SPEED * 0.75 * delta)
		_facing_yaw = lerp_angle(_facing_yaw, atan2(-_climb_normal.x, -_climb_normal.z), delta * 10.0)
		anim_state = "climb"

		# Reached top of cliff -> automatic silky Ledge Mantle onto the plateau!
		if position.y >= _climb_top_y - 0.95:
			_climbing = false
			var rim_pos := position - _climb_normal * 0.95
			rim_pos.y = _sample_h(rim_pos.x, rim_pos.z)
			_start_mantle(rim_pos)
		elif position.y <= _sample_h(position.x, position.z) + 0.05 and climb_up < -0.1:
			_climbing = false
		elif stamina <= 0.5:
			_climbing = false
	# --- 3. FLY MODE (Creative / Explorer flight) ---
	elif fly_mode:
		var v_up := 0.0
		if Input.is_key_pressed(KEY_SPACE): v_up += 1.0
		if Input.is_key_pressed(KEY_SHIFT) or Input.is_key_pressed(KEY_CTRL): v_up -= 1.0
		velocity = velocity.lerp(wish_dir * FLY_SPEED + Vector3(0.0, v_up * 24.0, 0.0), delta * 7.0)
		position += velocity * delta
		if wish_dir.length() > 0.1:
			_facing_yaw = lerp_angle(_facing_yaw, atan2(wish_dir.x, wish_dir.z), delta * 8.0)
		anim_state = "fall"
	# --- 4. GROUND / AIR / SWIM / ROLL MOVEMENT ---
	else:
		var ground_y := _sample_h(position.x, position.z)
		var in_water := ground_y < sea - 0.25 and position.y <= sea + 0.15
		var on_ground := position.y <= ground_y + 0.12 and velocity.y <= 0.1 and not in_water

		if on_ground:
			_coyote_t = 0.12
		else:
			_coyote_t = maxf(0.0, _coyote_t - delta)

		if _roll_t > 0.0:
			_roll_t = maxf(0.0, _roll_t - delta)
			roll_u = 1.0 - (_roll_t / 0.42)
			velocity.x = _roll_dir.x * ROLL_SPEED
			velocity.z = _roll_dir.z * ROLL_SPEED
			anim_state = "roll"
		else:
			var tgt_spd := CROUCH_SPEED if want_crouch else (SPRINT_SPEED if want_sprint else WALK_SPEED)
			if in_water:
				tgt_spd = WALK_SPEED * 0.78
			var accel := 12.0 if on_ground else 5.5
			velocity.x = lerpf(velocity.x, wish_dir.x * tgt_spd, clampf(delta * accel, 0.0, 1.0))
			velocity.z = lerpf(velocity.z, wish_dir.z * tgt_spd, clampf(delta * accel, 0.0, 1.0))

			if wish_dir.length() > 0.08:
				_facing_yaw = lerp_angle(_facing_yaw, atan2(wish_dir.x, wish_dir.z), clampf(delta * 11.0, 0.0, 1.0))
				if want_sprint and on_ground:
					stamina = maxf(0.0, stamina - 11.0 * delta)
					_stamina_regen_delay = 0.55

		# Check ahead for step-up (<=1.08m), Ledge Mantle (1.08..2.35m), or Wall Climb (>2.35m)!
		var step_x := position.x + velocity.x * delta
		var step_z := position.z + velocity.z * delta
		var probe_dir := Vector3(velocity.x, 0.0, velocity.z)
		var blocked := false
		if probe_dir.length() > 0.35 and not in_water:
			var fwd_n := probe_dir.normalized()
			var ahead_x := position.x + fwd_n.x * 0.78
			var ahead_z := position.z + fwd_n.z * 0.78
			var ahead_y := _sample_h(ahead_x, ahead_z)
			var rise := ahead_y - position.y
			if rise > 1.08 and rise <= 2.38 and auto_climb_enabled and _roll_t <= 0.0:
				# AUTOMATIC HYTALE LEDGE MANTLE!
				_start_mantle(Vector3(ahead_x, ahead_y, ahead_z))
				blocked = true
			elif rise > 2.38 and rise <= 14.0 and auto_climb_enabled and stamina > 12.0 and wish_dir.length() > 0.35 and _roll_t <= 0.0:
				# LATCH ONTO CLIFF FACE FOR WALL CLIMBING!
				_climbing = true
				_climb_normal = -fwd_n
				_climb_top_y = ahead_y
				velocity = Vector3.ZERO
				blocked = true
			elif rise > 1.08:
				# Slide softly along steep wall without phasing through!
				velocity.x *= 0.1
				velocity.z *= 0.1
				blocked = true

		if not blocked and not _mantling and not _climbing:
			position.x = step_x
			position.z = step_z

		if not _mantling and not _climbing:
			var new_gy := _sample_h(position.x, position.z)
			if in_water:
				var swim_y := sea - 0.55
				position.y = lerpf(position.y, swim_y, clampf(delta * 6.0, 0.0, 1.0))
				velocity.y = 0.0
				if _jump_buf_t > 0.0:
					_jump_buf_t = 0.0
					velocity.y = JUMP_VELOCITY * 0.85
					position.y = sea + 0.18
				anim_state = "swim"
			else:
				if _jump_buf_t > 0.0 and _coyote_t > 0.0:
					_jump_buf_t = 0.0
					_coyote_t = 0.0
					velocity.y = JUMP_VELOCITY
					dust_particles.emitting = true
				velocity.y -= GRAVITY * delta
				position.y += velocity.y * delta
				if position.y > new_gy + 0.25:
					if not _was_airborne:
						_was_airborne = true
						_fall_peak_y = position.y
					else:
						_fall_peak_y = maxf(_fall_peak_y, position.y)
				if position.y <= new_gy:
					if _was_airborne:
						var drop := _fall_peak_y - new_gy
						if avatar != null and drop > 0.45:
							avatar.trigger_land_squash(clampf(drop / 4.2, 0.35, 1.0))
						if drop > 1.2 and dust_particles != null:
							dust_particles.emitting = true
						if drop > 4.6:
							var fall_dmg := int(round((drop - 4.2) * 8.5))
							if _roll_t > 0.0:
								fall_dmg = int(round(fall_dmg * 0.45)) # Hytale fall-roll reduces damage!
							if fall_dmg > 0:
								take_damage(fall_dmg, "Queda")
						_was_airborne = false
						_fall_peak_y = new_gy
					position.y = new_gy
					velocity.y = 0.0
				var hspd := Vector2(velocity.x, velocity.z).length()
				if _roll_t > 0.0:
					anim_state = "roll"
				elif position.y > new_gy + 0.18:
					anim_state = "jump" if velocity.y > 0.0 else "fall"
				elif want_crouch:
					anim_state = "crouch"
				elif hspd > 6.6:
					anim_state = "sprint"
				elif hspd > 0.45:
					anim_state = "walk"
				else:
					anim_state = "idle"

		# Apply knockback decay
		if _knock_vel.length_squared() > 0.04:
			position.x += _knock_vel.x * delta
			position.z += _knock_vel.z * delta
			_knock_vel = _knock_vel.lerp(Vector3.ZERO, clampf(delta * 8.0, 0.0, 1.0))

		# Particles
		var hspd_now := Vector2(velocity.x, velocity.z).length()
		dust_particles.emitting = (anim_state == "sprint" or anim_state == "roll") and not in_water
		splash_particles.emitting = in_water and hspd_now > 1.0

	# Combat timers & stamina regeneration (paused while blocking!)
	_invuln_t = maxf(0.0, _invuln_t - delta)
	_attack_cd = maxf(0.0, _attack_cd - delta)
	_cam_shake = maxf(0.0, _cam_shake - delta * 2.8)
	if _combo_reset_t > 0.0:
		_combo_reset_t -= delta
		if _combo_reset_t <= 0.0:
			_combo_step = 0
	if _stamina_regen_delay <= 0.0 and not block_held and stamina < max_stamina:
		stamina = minf(max_stamina, stamina + 24.0 * delta)

	# Update visual pivot, HytaleAvatar animations, shadow disc & camera!
	visual_pivot.rotation.y = _facing_yaw
	if avatar != null:
		avatar.set_blocking(block_held)
		avatar.update_animation(anim_state, Vector2(velocity.x, velocity.z).length(), delta, climb_vec, roll_u, mantle_u)

	var gy_sh := _sample_h(position.x, position.z)
	var height_above := maxf(0.0, position.y - gy_sh)
	shadow_disc.position = Vector3(0.0, gy_sh - position.y + 0.05, 0.0)
	shadow_disc.visible = height_above < 4.0 and not _climbing
	var sc_sh := clampf(1.0 - height_above * 0.18, 0.4, 1.0)
	shadow_disc.scale = Vector3(sc_sh, 1.0, sc_sh)

	_update_camera_transform()
	vitals_changed.emit(hp, max_hp, stamina, max_stamina)
	if anim_state != _last_state:
		_last_state = anim_state
		state_label_changed.emit(anim_state)

func set_day_night_lighting(sun_t: Color, amb_t: Color) -> void:
	if avatar != null:
		avatar.set_day_night_lighting(sun_t, amb_t)

func get_aim_origin_and_dir() -> Array:
	var orig := position + Vector3(0.0, 1.38, 0.0)
	var fwd := Vector3(sin(_facing_yaw), 0.0, cos(_facing_yaw)).normalized()
	if camera != null:
		var cf := -camera.global_basis.z
		if cf.length_squared() > 0.01:
			fwd = cf.normalized()
	return [orig, fwd]

func request_heavy_attack() -> void:
	if controls_locked or _attack_cd > 0.0 or stamina < 20.0:
		return
	stamina = maxf(0.0, stamina - 20.0)
	_stamina_regen_delay = 0.85
	_attack_cd = 0.48
	_combo_step = 0
	var aim := get_aim_origin_and_dir()
	var fwd: Vector3 = aim[1]
	_facing_yaw = atan2(fwd.x, fwd.z)
	_knock_vel += Vector3(fwd.x, 0.0, fwd.z).normalized() * 6.5 # Forward lunge!
	if avatar != null:
		avatar.trigger_attack(4, Color(1.0, 0.84, 0.36, 0.86))
	melee_attack_executed.emit(aim[0] as Vector3, fwd, 2.2, 3.2, 4, 10.5)

func set_blocking(active: bool) -> void:
	block_held = active and stamina > 4.0

func take_damage(amount: int, reason := "Ataque", knock_dir := Vector3.ZERO) -> void:
	if amount <= 0 or _invuln_t > 0.0 or _roll_t > 0.0:
		return
	var eff := amount
	if block_held and reason != "Queda" and stamina >= 8.0:
		eff = maxi(1, int(round(amount * 0.25)))
		stamina = maxf(0.0, stamina - 12.0)
		_stamina_regen_delay = 0.9
		reason = "Bloqueado"
	hp = maxf(0.0, hp - float(eff))
	_invuln_t = 0.45
	_cam_shake = clampf(float(eff) * 0.02, 0.14, 0.45)
	if knock_dir.length_squared() > 0.01:
		_knock_vel += Vector3(knock_dir.x, 0.0, knock_dir.z).normalized() * 7.5
	if avatar != null:
		avatar.trigger_hit_flash()
	player_damaged.emit(eff, reason)
	if hp <= 0.0:
		# Clean respawn at world origin with full vitals!
		hp = max_hp
		stamina = max_stamina
		var sx := WorldMath.PLAYER_SPAWN_XZ.x
		var sz := WorldMath.PLAYER_SPAWN_XZ.y
		position = Vector3(sx, _sample_h(sx, sz) + 0.5, sz)
		velocity = Vector3.ZERO
		_was_airborne = false
		player_damaged.emit(0, "Renascido no Vale!")

func _start_mantle(target_pos: Vector3) -> void:
	_mantling = true
	_mantle_t = 0.0
	_mantle_from = position
	_mantle_to = target_pos
	stamina = maxf(0.0, stamina - 6.0)
	_stamina_regen_delay = 0.45

func _update_camera_transform() -> void:
	if camera_rig == null or camera == null or not is_inside_tree():
		return
	var target_h := 1.18 if crouch_held else 1.48
	camera_rig.position.y = lerpf(camera_rig.position.y, target_h, 0.2)
	var shake_off := Vector3(sin(Time.get_ticks_msec() * 0.09), cos(Time.get_ticks_msec() * 0.11), 0.0) * (_cam_shake * 0.18)
	camera_rig.rotation = Vector3(cam_pitch, cam_yaw, 0.0)
	var dist := cam_distance + (0.65 if _last_state == "sprint" else 0.0)
	var desired_local := Vector3(0.0, 0.26, dist) + shake_off
	var world_cam := camera_rig.to_global(desired_local)
	var cam_gy := _sample_h(world_cam.x, world_cam.z)
	if world_cam.y < cam_gy + 0.65:
		desired_local.y += (cam_gy + 0.65 - world_cam.y)
	camera.position = desired_local
	camera.look_at(camera_rig.global_position + Vector3(0.0, 0.14, 0.0), Vector3.UP)
