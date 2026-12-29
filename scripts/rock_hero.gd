class_name RockHero
extends CharacterBody3D

signal dashed(world_pos: Vector3)

const RADIUS := 0.56
const MOVE_SPEED := 11.5
const DASH_SPEED := 23.0
const JUMP_VELOCITY := 10.5
const GRAVITY := 25.0
const FLY_SPEED := 42.0

var world_ref: InfiniteWorld
var visual_pivot: Node3D
var rock_mesh_instance: MeshInstance3D
var shadow_disc: MeshInstance3D
var camera_rig: Node3D
var camera: Camera3D
var dust_particles: CPUParticles3D
var splash_particles: CPUParticles3D

var move_input := Vector2.ZERO
var cam_yaw := -0.14
var cam_pitch := -0.14
var cam_distance := 5.2
var fly_mode := false

var _dash_timer := 0.0
var _dash_cooldown := 0.0

func _ready() -> void:
	name = "RockHero"
	floor_max_angle = deg_to_rad(52.0)
	_build_hero_mesh()
	_build_contact_shadow()
	_build_collider()
	_build_camera_rig()
	_build_particles()

	var sx := WorldMath.PLAYER_SPAWN_XZ.x
	var sz := WorldMath.PLAYER_SPAWN_XZ.y
	var sy := _sample_h(sx, sz)
	position = Vector3(sx, sy + RADIUS + 0.12, sz)

func _sample_h(x: float, z: float) -> float:
	if world_ref != null:
		return world_ref.sample_height_fast(x, z)
	return WorldMath.get_height(x, z)

func _sample_n(x: float, z: float) -> Vector3:
	if world_ref != null:
		return world_ref.sample_normal_fast(x, z)
	return WorldMath.get_normal(x, z)

func _build_hero_mesh() -> void:
	visual_pivot = Node3D.new()
	visual_pivot.name = "VisualPivot"
	add_child(visual_pivot)

	# 100% RIGID PERFECTLY ROUND RIVER STONE (Print 3 — NEVER warps or squishes!)
	var sphere := SphereMesh.new()
	sphere.radius = RADIUS
	sphere.height = RADIUS * 2.0
	sphere.radial_segments = 24
	sphere.rings = 16

	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/hero_stone.gdshader")

	rock_mesh_instance = MeshInstance3D.new()
	rock_mesh_instance.name = "StoneMesh"
	rock_mesh_instance.mesh = sphere
	rock_mesh_instance.material_override = mat
	rock_mesh_instance.layers = 1
	rock_mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	visual_pivot.add_child(rock_mesh_instance)

	# Layer-3 depth-only occluder so pixel-art creatures NEVER render on top of the hero stone!
	var occ_mat := ShaderMaterial.new()
	occ_mat.shader = load("res://shaders/depth_occluder.gdshader")
	var occ_mesh := MeshInstance3D.new()
	occ_mesh.name = "StoneDepthOccluder"
	occ_mesh.mesh = sphere
	occ_mesh.scale = Vector3(1.03, 1.03, 1.03)
	occ_mesh.material_override = occ_mat
	occ_mesh.layers = 4
	occ_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visual_pivot.add_child(occ_mesh)

func sync_shadow_map(world: InfiniteWorld) -> void:
	if world == null or world.shadow_map == null or rock_mesh_instance == null:
		return
	var mat := rock_mesh_instance.material_override as ShaderMaterial
	if mat != null:
		mat.set_shader_parameter("shadow_map", world.shadow_map.texture)
		mat.set_shader_parameter("shadow_rect", world.shadow_map.get_origin_and_inv_size())

func _build_contact_shadow() -> void:
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	for y in range(32):
		for x in range(32):
			var d := Vector2((float(x) - 15.5) / 15.5, (float(y) - 15.5) / 15.5).length()
			var a := clampf(1.0 - d, 0.0, 1.0)
			a = a * a * 0.56
			img.set_pixel(x, y, Color(0.04, 0.11, 0.07, a))
	var tex := ImageTexture.create_from_image(img)

	var quad := PlaneMesh.new()
	quad.size = Vector2(RADIUS * 2.8, RADIUS * 3.8)
	var smat := ShaderMaterial.new()
	smat.shader = load("res://shaders/ground_shadow.gdshader")
	smat.set_shader_parameter("shadow_color", Color(0.09, 0.28, 0.28, 0.48))

	shadow_disc = MeshInstance3D.new()
	shadow_disc.mesh = quad
	shadow_disc.material_override = smat
	shadow_disc.top_level = true
	shadow_disc.layers = 1
	shadow_disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(shadow_disc)

func _build_collider() -> void:
	var col := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = RADIUS
	col.shape = sph
	add_child(col)

func _build_camera_rig() -> void:
	camera_rig = Node3D.new()
	camera_rig.name = "CameraRig"
	camera_rig.top_level = true
	add_child(camera_rig)

	camera = Camera3D.new()
	camera.name = "HeroCamera"
	camera.fov = 55.0
	camera.near = 0.15
	camera.far = 650.0
	camera.cull_mask = 1
	camera_rig.add_child(camera)
	camera.make_current()

func _build_particles() -> void:
	dust_particles = CPUParticles3D.new()
	dust_particles.emitting = false
	dust_particles.amount = 14
	dust_particles.lifetime = 0.42
	dust_particles.direction = Vector3(0.0, 1.0, 0.0)
	dust_particles.spread = 48.0
	dust_particles.initial_velocity_min = 1.4
	dust_particles.initial_velocity_max = 3.0
	dust_particles.gravity = Vector3(0.0, -3.5, 0.0)
	var sph := SphereMesh.new()
	sph.radius = 0.11
	sph.height = 0.22
	sph.radial_segments = 6
	sph.rings = 3
	var dmat := StandardMaterial3D.new()
	dmat.albedo_color = Color(0.92, 0.89, 0.80)
	dmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sph.material = dmat
	dust_particles.mesh = sph
	dust_particles.layers = 1
	dust_particles.position = Vector3(0.0, -RADIUS * 0.78, 0.0)
	add_child(dust_particles)

	splash_particles = CPUParticles3D.new()
	splash_particles.emitting = false
	splash_particles.amount = 16
	splash_particles.lifetime = 0.48
	splash_particles.direction = Vector3(0.0, 1.0, 0.0)
	splash_particles.spread = 58.0
	splash_particles.initial_velocity_min = 2.2
	splash_particles.initial_velocity_max = 4.4
	splash_particles.gravity = Vector3(0.0, -10.5, 0.0)
	var ssph := SphereMesh.new()
	ssph.radius = 0.10
	ssph.height = 0.20
	ssph.radial_segments = 6
	ssph.rings = 3
	var smat := StandardMaterial3D.new()
	smat.albedo_color = Color(0.92, 0.98, 1.0)
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ssph.material = smat
	splash_particles.mesh = ssph
	splash_particles.layers = 1
	splash_particles.position = Vector3(0.0, -RADIUS * 0.5, 0.0)
	add_child(splash_particles)

func request_jump() -> void:
	if fly_mode:
		velocity.y = FLY_SPEED * 0.65
		return
	if is_on_floor() or position.y < WorldMath.WATER_Y + RADIUS + 0.15:
		velocity.y = JUMP_VELOCITY
		dust_particles.emitting = true

func request_dash() -> void:
	if _dash_cooldown > 0.0:
		return
	_dash_timer = 0.32
	_dash_cooldown = 0.85
	var dir := _get_camera_move_dir()
	if dir.length() < 0.1:
		dir = -Basis(Vector3.UP, cam_yaw).z
	velocity.x = dir.x * DASH_SPEED
	velocity.z = dir.z * DASH_SPEED
	if not fly_mode and is_on_floor():
		velocity.y = 3.2
	dashed.emit(global_position)

func toggle_fly_mode() -> bool:
	fly_mode = not fly_mode
	if fly_mode:
		velocity = Vector3.ZERO
		position.y = maxf(position.y + 8.0, _sample_h(position.x, position.z) + 12.0)
	return fly_mode

func rotate_camera(delta_x: float, delta_y: float) -> void:
	cam_yaw -= delta_x * 0.0055
	cam_pitch = clampf(cam_pitch - delta_y * 0.0045, -1.10, 0.45)

func _get_camera_move_dir() -> Vector3:
	var kb := Vector2.ZERO
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		kb.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		kb.y += 1.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		kb.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		kb.x += 1.0

	var inp := move_input if move_input.length() > 0.05 else kb
	if inp.length() > 1.0:
		inp = inp.normalized()

	var cam_basis := Basis(Vector3.UP, cam_yaw)
	return (cam_basis.x * inp.x - (-cam_basis.z) * inp.y)

func _physics_process(delta: float) -> void:
	_dash_timer = maxf(0.0, _dash_timer - delta)
	_dash_cooldown = maxf(0.0, _dash_cooldown - delta)

	if Input.is_key_pressed(KEY_SPACE):
		if fly_mode:
			velocity.y = FLY_SPEED * 0.65
		elif is_on_floor():
			request_jump()

	var move_dir := _get_camera_move_dir()

	if fly_mode:
		var fly_basis := Basis(Vector3.UP, cam_yaw) * Basis(Vector3.RIGHT, cam_pitch)
		var target := (-fly_basis.z * (-move_input.y) + fly_basis.x * move_input.x) * FLY_SPEED
		if move_input.length() < 0.05:
			target = move_dir * FLY_SPEED
		if Input.is_key_pressed(KEY_SHIFT):
			target.y -= FLY_SPEED * 0.6
		velocity = velocity.lerp(target, delta * 6.0)
		position += velocity * delta
		var gh := _sample_h(position.x, position.z)
		position.y = maxf(position.y, gh + 2.0)
		dust_particles.emitting = false
		splash_particles.emitting = false
		shadow_disc.visible = false
	else:
		shadow_disc.visible = true
		var in_water := position.y < WorldMath.WATER_Y + 0.15
		if in_water:
			velocity.y += (5.2 - velocity.y * 2.8) * delta
			velocity.y = clampf(velocity.y, -4.0, 5.0)
		elif not is_on_floor():
			velocity.y -= GRAVITY * delta

		var target_speed := DASH_SPEED if _dash_timer > 0.0 else MOVE_SPEED
		if in_water:
			target_speed *= 0.72
		var accel := 9.5 if is_on_floor() else 4.2
		if _dash_timer <= 0.0:
			velocity.x = lerpf(velocity.x, move_dir.x * target_speed, delta * accel)
			velocity.z = lerpf(velocity.z, move_dir.z * target_speed, delta * accel)

		move_and_slide()

		var gh := _sample_h(position.x, position.z)
		if position.y < gh + RADIUS * 0.65:
			position.y = gh + RADIUS
			if velocity.y < 0.0:
				velocity.y = 0.0

		var horiz := Vector3(velocity.x, 0.0, velocity.z)
		var speed := horiz.length()
		if speed > 0.12:
			var roll_axis := Vector3.UP.cross(horiz.normalized()).normalized()
			var angle := (speed * delta) / RADIUS
			if roll_axis.length() > 0.5:
				rock_mesh_instance.global_rotate(roll_axis, angle)

		dust_particles.emitting = (is_on_floor() and not in_water and speed > 6.5) or _dash_timer > 0.0
		splash_particles.emitting = in_water and speed > 1.8

		# Cast hero shadow opposite SUN_DIR.xz (0.68, 0.38) => (-0.36, -0.20)
		var sh_x := position.x - 0.36
		var sh_z := position.z - 0.20
		var sh_y := _sample_h(sh_x, sh_z)
		shadow_disc.global_position = Vector3(sh_x, sh_y + 0.06, sh_z)
		var gn := _sample_n(sh_x, sh_z)
		var sun_flat := Vector3(-0.873, 0.0, -0.488)
		var sz := (sun_flat - gn * sun_flat.dot(gn)).normalized()
		var sx := gn.cross(sz).normalized()
		shadow_disc.global_basis = Basis(sx, gn, sz)

	visual_pivot.scale = Vector3.ONE
	_update_camera(delta)

func _update_camera(delta: float) -> void:
	var target_fov := 63.0 if _dash_timer > 0.0 else (61.0 if fly_mode else 55.0)
	camera.fov = lerpf(camera.fov, target_fov, delta * 7.0)

	var anchor := global_position + Vector3(0.0, 0.82 if not fly_mode else 0.5, 0.0)
	var dist := 6.0 if fly_mode else cam_distance
	var cam_rot := Basis(Vector3.UP, cam_yaw) * Basis(Vector3.RIGHT, cam_pitch)
	var desired_pos := anchor + cam_rot.z * dist

	var min_cam_y := _sample_h(desired_pos.x, desired_pos.z) + 1.0
	if desired_pos.y < min_cam_y:
		desired_pos.y = min_cam_y

	camera_rig.global_position = camera_rig.global_position.lerp(desired_pos, minf(1.0, delta * 12.0))
	camera_rig.look_at(anchor + Vector3(0.0, 0.42, 0.0), Vector3.UP)
