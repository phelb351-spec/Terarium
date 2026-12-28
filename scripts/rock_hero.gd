class_name RockHero
extends CharacterBody3D

signal dashed(world_pos: Vector3)

const RADIUS := 0.72
const MOVE_SPEED := 10.5
const DASH_SPEED := 20.0
const JUMP_VELOCITY := 10.2
const GRAVITY := 24.0
const FLY_SPEED := 22.0

var visual_pivot: Node3D
var rock_mesh_instance: MeshInstance3D
var camera_rig: Node3D
var camera: Camera3D
var dust_particles: CPUParticles3D
var splash_particles: CPUParticles3D

var move_input := Vector2.ZERO
var cam_yaw := -0.18 # Facing NNE from spawn hill straight across the lake & waterfall!
var cam_pitch := -0.24
var cam_distance := 7.2
var fly_mode := false

var _dash_timer := 0.0
var _dash_cooldown := 0.0
var _squash := Vector3.ONE
var _was_on_floor := true

func _ready() -> void:
	name = "RockHero"
	floor_max_angle = deg_to_rad(52.0)
	_build_hero_mesh()
	_build_collider()
	_build_camera_rig()
	_build_particles()

	var sx := WorldMath.PLAYER_SPAWN_XZ.x
	var sz := WorldMath.PLAYER_SPAWN_XZ.y
	var sy := WorldMath.get_height(sx, sz)
	position = Vector3(sx, sy + RADIUS + 0.25, sz)

func _build_hero_mesh() -> void:
	visual_pivot = Node3D.new()
	visual_pivot.name = "VisualPivot"
	add_child(visual_pivot)

	# Sculpted organic warm-cream stone boulder ("The Hero. For Now." - Print 3!)
	var sphere := SphereMesh.new()
	sphere.radius = RADIUS
	sphere.height = RADIUS * 2.0
	sphere.radial_segments = 14
	sphere.rings = 9
	var arr := ArrayMesh.new()
	arr.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, sphere.get_mesh_arrays())

	var mdt := MeshDataTool.new()
	mdt.create_from_surface(arr, 0)
	for i in range(mdt.get_vertex_count()):
		var v := mdt.get_vertex(i)
		var n := v.normalized()
		# Subtle organic river-stone asymmetry so you SEE it physically rolling!
		var lump := 0.92 + 0.10 * sin(n.x * 4.2 + 0.8) * cos(n.y * 3.8) + 0.06 * sin(n.z * 5.5)
		v *= lump
		mdt.set_vertex(i, v)
	var rock_mesh := ArrayMesh.new()
	mdt.commit_to_surface(rock_mesh)

	var st := SurfaceTool.new()
	st.create_from(rock_mesh, 0)
	st.generate_normals()
	rock_mesh = st.commit()

	# Crisp procedural warm beige-gray stone texture (Print 3 iconic boulder!)
	var tex := _generate_hero_stone_texture()
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/hero_stone.gdshader")
	mat.set_shader_parameter("albedo_tex", tex)

	rock_mesh_instance = MeshInstance3D.new()
	rock_mesh_instance.name = "StoneMesh"
	rock_mesh_instance.mesh = rock_mesh
	rock_mesh_instance.material_override = mat
	rock_mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	visual_pivot.add_child(rock_mesh_instance)

func _generate_hero_stone_texture() -> ImageTexture:
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 31415
	for y in range(64):
		for x in range(64):
			var n := sin(float(x) * 0.24) * cos(float(y) * 0.20) * 0.5 + 0.5
			var n2 := sin(float(x + y) * 0.42) * 0.5 + 0.5
			var base := Color(0.50, 0.47, 0.42).lerp(Color(0.68, 0.64, 0.57), n * 0.65 + n2 * 0.35)
			var speck := rng.randf()
			if speck < 0.10:
				base = base.darkened(0.26)
			elif speck > 0.93:
				base = base.lightened(0.10)
			if x > 14 and x < 26 and y > 22 and y < 34 and rng.randf() > 0.35:
				base = Color(0.24, 0.44, 0.19)
			img.set_pixel(x, y, base)
	return ImageTexture.create_from_image(img)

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
	camera.fov = 62.0
	camera.near = 0.15
	camera.far = 320.0
	camera_rig.add_child(camera)
	camera.make_current()

func _build_particles() -> void:
	# Chunky pixel dust puffs when rolling fast or jumping!
	dust_particles = CPUParticles3D.new()
	dust_particles.emitting = false
	dust_particles.amount = 18
	dust_particles.lifetime = 0.45
	dust_particles.direction = Vector3(0.0, 1.0, 0.0)
	dust_particles.spread = 55.0
	dust_particles.initial_velocity_min = 1.6
	dust_particles.initial_velocity_max = 3.8
	dust_particles.gravity = Vector3(0.0, -4.0, 0.0)
	dust_particles.scale_amount_min = 0.18
	dust_particles.scale_amount_max = 0.35
	var box := BoxMesh.new()
	box.size = Vector3(0.28, 0.28, 0.28)
	var dmat := StandardMaterial3D.new()
	dmat.albedo_color = Color(0.88, 0.85, 0.76)
	dmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	box.material = dmat
	dust_particles.mesh = box
	dust_particles.position = Vector3(0.0, -RADIUS * 0.75, 0.0)
	add_child(dust_particles)

	# White water splash puffs when rolling through shallow water!
	splash_particles = CPUParticles3D.new()
	splash_particles.emitting = false
	splash_particles.amount = 22
	splash_particles.lifetime = 0.50
	splash_particles.direction = Vector3(0.0, 1.0, 0.0)
	splash_particles.spread = 65.0
	splash_particles.initial_velocity_min = 2.5
	splash_particles.initial_velocity_max = 5.2
	splash_particles.gravity = Vector3(0.0, -11.0, 0.0)
	var sbox := BoxMesh.new()
	sbox.size = Vector3(0.22, 0.22, 0.22)
	var smat := StandardMaterial3D.new()
	smat.albedo_color = Color(0.90, 0.97, 1.0)
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sbox.material = smat
	splash_particles.mesh = sbox
	splash_particles.position = Vector3(0.0, -RADIUS * 0.5, 0.0)
	add_child(splash_particles)

func request_jump() -> void:
	if fly_mode:
		velocity.y = FLY_SPEED * 0.75
		return
	if is_on_floor() or position.y < WorldMath.WATER_Y + RADIUS + 0.15:
		velocity.y = JUMP_VELOCITY
		_squash = Vector3(0.78, 1.28, 0.78)
		dust_particles.emitting = true

func request_dash() -> void:
	if _dash_cooldown > 0.0:
		return
	_dash_timer = 0.30
	_dash_cooldown = 0.85
	var dir := _get_camera_move_dir()
	if dir.length() < 0.1:
		dir = -Basis(Vector3.UP, cam_yaw).z
	velocity.x = dir.x * DASH_SPEED
	velocity.z = dir.z * DASH_SPEED
	if not fly_mode and is_on_floor():
		velocity.y = 3.2
	_squash = Vector3(1.25, 0.78, 1.25)
	dashed.emit(global_position)

func toggle_fly_mode() -> bool:
	fly_mode = not fly_mode
	if fly_mode:
		velocity = Vector3.ZERO
		position.y = maxf(position.y + 4.5, WorldMath.get_height(position.x, position.z) + 6.0)
	return fly_mode

func rotate_camera(delta_x: float, delta_y: float) -> void:
	cam_yaw -= delta_x * 0.0055
	cam_pitch = clampf(cam_pitch - delta_y * 0.0045, -1.15, 0.45)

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
	var forward := -cam_basis.z
	var right := cam_basis.x
	return (right * inp.x - forward * inp.y)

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
		var fly_fwd := (Basis(Vector3.UP, cam_yaw) * Basis(Vector3.RIGHT, cam_pitch))
		var target := (-fly_fwd.z * (-move_input.y) + fly_fwd.x * move_input.x) * FLY_SPEED
		if move_input.length() < 0.05:
			target = move_dir * FLY_SPEED
		if Input.is_key_pressed(KEY_SHIFT):
			target.y -= FLY_SPEED * 0.65
		velocity = velocity.lerp(target, delta * 6.0)
		position += velocity * delta
		position.x = clampf(position.x, -95.0, 95.0)
		position.z = clampf(position.z, -95.0, 95.0)
		position.y = clampf(position.y, WorldMath.get_height(position.x, position.z) + 1.5, 58.0)
		dust_particles.emitting = false
		splash_particles.emitting = false
	else:
		# Gravity & Buoyancy in water so the stone skips/floats playfully across the lake!
		var in_water := position.y < WorldMath.WATER_Y + 0.15
		if in_water:
			velocity.y += (4.8 - velocity.y * 2.8) * delta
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

		# Keep inside playable valley
		position.x = clampf(position.x, -92.0, 92.0)
		position.z = clampf(position.z, -90.0, 88.0)

		# Safety floor clamp in case of rapid drop
		var gh := WorldMath.get_height(position.x, position.z)
		if position.y < gh + RADIUS * 0.6:
			position.y = gh + RADIUS
			if velocity.y < 0.0:
				velocity.y = 0.0

		# Landing squash!
		if is_on_floor() and not _was_on_floor:
			_squash = Vector3(1.24, 0.76, 1.24)
		_was_on_floor = is_on_floor()

		# True physical rolling rotation matching horizontal velocity!
		var horiz := Vector3(velocity.x, 0.0, velocity.z)
		var speed := horiz.length()
		if speed > 0.12:
			var roll_axis := Vector3.UP.cross(horiz.normalized()).normalized()
			var angle := (speed * delta) / RADIUS
			if roll_axis.length() > 0.5:
				rock_mesh_instance.global_rotate(roll_axis, angle)

		dust_particles.emitting = (is_on_floor() and not in_water and speed > 6.5) or _dash_timer > 0.0
		splash_particles.emitting = in_water and speed > 1.8

	# Smooth squash-and-stretch recovery
	_squash = _squash.lerp(Vector3.ONE, delta * 10.0)
	visual_pivot.scale = _squash

	_update_camera(delta)

func _update_camera(delta: float) -> void:
	var target_fov := 70.0 if _dash_timer > 0.0 else (66.0 if fly_mode else 60.0)
	camera.fov = lerpf(camera.fov, target_fov, delta * 7.0)

	var anchor := global_position + Vector3(0.0, 1.15 if not fly_mode else 0.5, 0.0)
	var dist := 5.2 if fly_mode else cam_distance
	var cam_rot := Basis(Vector3.UP, cam_yaw) * Basis(Vector3.RIGHT, cam_pitch)
	var desired_pos := anchor + cam_rot.z * dist

	# Prevent camera from clipping below terrain surface
	var min_cam_y := WorldMath.get_height(desired_pos.x, desired_pos.z) + 1.1
	if desired_pos.y < min_cam_y:
		desired_pos.y = min_cam_y

	camera_rig.global_position = camera_rig.global_position.lerp(desired_pos, minf(1.0, delta * 12.0))
	camera_rig.look_at(anchor + Vector3(0.0, 0.35, 0.0), Vector3.UP)
