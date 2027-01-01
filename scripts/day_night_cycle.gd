class_name DayNightCycle
extends Node3D

# =========================================================================
# TERARIUM — AUTHENTIC HYTALE DAY / NIGHT CYCLE (48 MINUTES REAL-TIME!)
# Exact Hypixel Studios WorldConfig defaults:
#   - Daytime (06:00 -> 18:00):   1,728 s (~28.8 min, 60% of cycle)
#   - Nighttime (18:00 -> 06:00): 1,151 s (~19.2 min, 40% of cycle)
#   - Total cycle: 2,879 s (48 real-world minutes)
#   - 5 Moon Phases: Nova -> Cheia -> Gibosa -> Quarto -> Crescente
#   - East -> West Sun & Moon orbit, twinkling starfield, hour-keyed sky,
#     fog, directional shadow angle, and avatar/terrain color temperature!
# =========================================================================

signal time_updated(hour: float, day_number: int, is_night: bool, clock_text: String)

const DAY_DURATION_SEC := 1728.0
const NIGHT_DURATION_SEC := 1151.0
const MOON_PHASES := ["Lua Nova", "Lua Cheia", "Lua Gibosa", "Quarto Minguante", "Lua Crescente"]

var current_hour: float = 10.25 # Starts on bright sunlit morning (~10:15)
var day_number: int = 1
var time_scale: float = 1.0 # 1.0 = exact 48-min Hytale pace
var paused := false

var _sun_light: DirectionalLight3D
var _world_env: WorldEnvironment
var _sky_mat: Material
var _follow_target: Node3D
var _hero_ref: Node3D
var _chunk_manager_ref: Node
var _dynamic_grass_ref: Node

var _celestial_root: Node3D
var _sun_mesh: MeshInstance3D
var _sun_mat: StandardMaterial3D
var _moon_mesh: MeshInstance3D
var _moon_mat: StandardMaterial3D
var _stars_mesh: MeshInstance3D
var _stars_mat: StandardMaterial3D

var _hud_emit_timer := 0.0

func setup(sun_light: DirectionalLight3D, world_env: WorldEnvironment, follow_target: Node3D, hero_ref: Node3D = null, chunk_mgr: Node = null, dyn_grass: Node = null) -> void:
	_sun_light = sun_light
	_world_env = world_env
	_follow_target = follow_target
	_hero_ref = hero_ref
	_chunk_manager_ref = chunk_mgr
	_dynamic_grass_ref = dyn_grass

	if _world_env != null and _world_env.environment != null:
		var env := _world_env.environment
		if env.sky == null:
			env.sky = Sky.new()
		if env.sky.sky_material is ShaderMaterial or env.sky.sky_material is ProceduralSkyMaterial:
			_sky_mat = env.sky.sky_material
		else:
			var sm := ShaderMaterial.new()
			sm.shader = load("res://shaders/stylized_sky.gdshader")
			env.sky.sky_material = sm
			_sky_mat = sm
		env.background_mode = Environment.BG_SKY
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR

	_build_celestial_dome()
	_apply_lighting()

func _build_celestial_dome() -> void:
	if _celestial_root != null:
		_celestial_root.queue_free()
	_celestial_root = Node3D.new()
	_celestial_root.name = "CelestialDome"
	add_child(_celestial_root)

	# Stylized Hytale square Sun disc + warm glow
	var sun_box := BoxMesh.new()
	sun_box.size = Vector3(18.0, 18.0, 2.0)
	_sun_mat = StandardMaterial3D.new()
	_sun_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_sun_mat.albedo_color = Color(1.0, 0.96, 0.78)
	_sun_mat.disable_fog = true
	_sun_mesh = MeshInstance3D.new()
	_sun_mesh.mesh = sun_box
	_sun_mesh.material_override = _sun_mat
	_sun_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_celestial_root.add_child(_sun_mesh)

	# Stylized Hytale Moon disc
	var moon_box := BoxMesh.new()
	moon_box.size = Vector3(14.0, 14.0, 2.0)
	_moon_mat = StandardMaterial3D.new()
	_moon_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_moon_mat.albedo_color = Color(0.84, 0.91, 1.0)
	_moon_mat.disable_fog = true
	_moon_mesh = MeshInstance3D.new()
	_moon_mesh.mesh = moon_box
	_moon_mesh.material_override = _moon_mat
	_moon_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_celestial_root.add_child(_moon_mesh)

	# Crisp Hytale Night Starfield (180 stars distributed across upper sky hemisphere!)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261229
	for _i in range(180):
		var az := rng.randf_range(0.0, TAU)
		var el := rng.randf_range(0.16, PI * 0.48)
		var r := 195.0
		var p := Vector3(cos(el) * cos(az) * r, sin(el) * r, cos(el) * sin(az) * r)
		var right := Vector3(-sin(az), 0.0, cos(az))
		var up := p.cross(right).normalized()
		var sz := rng.randf_range(0.55, 1.25)
		var p0 := p - right * sz - up * sz
		var p1 := p + right * sz - up * sz
		var p2 := p + right * sz + up * sz
		var p3 := p - right * sz + up * sz
		st.add_vertex(p0); st.add_vertex(p1); st.add_vertex(p2)
		st.add_vertex(p0); st.add_vertex(p2); st.add_vertex(p3)
	_stars_mat = StandardMaterial3D.new()
	_stars_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_stars_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_stars_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_stars_mat.albedo_color = Color(0.92, 0.96, 1.0, 0.0)
	_stars_mat.disable_fog = true
	_stars_mesh = MeshInstance3D.new()
	_stars_mesh.mesh = st.commit()
	_stars_mesh.material_override = _stars_mat
	_stars_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_celestial_root.add_child(_stars_mesh)

func set_hour(h: float) -> void:
	current_hour = fposmod(h, 24.0)
	_apply_lighting()
	_emit_clock()

func is_night() -> bool:
	return current_hour < 6.0 or current_hour >= 18.5

func get_moon_phase_name() -> String:
	return MOON_PHASES[(day_number - 1) % MOON_PHASES.size()]

func get_clock_string() -> String:
	var hh := int(floor(current_hour)) % 24
	var mm := int(floor((current_hour - floor(current_hour)) * 60.0)) % 60
	return "%02d:%02d · Dia %d" % [hh, mm, day_number]

func _process(delta: float) -> void:
	if _follow_target != null and _celestial_root != null:
		_celestial_root.global_position = _follow_target.global_position
	if paused:
		return

	# Exact Hytale asymmetric speed: 12 daytime hours in 1728s, 12 nighttime hours in 1151s!
	var is_daytime := current_hour >= 6.0 and current_hour < 18.0
	var hours_per_sec := (12.0 / DAY_DURATION_SEC) if is_daytime else (12.0 / NIGHT_DURATION_SEC)
	var prev := current_hour
	current_hour += delta * hours_per_sec * time_scale
	if current_hour >= 24.0:
		current_hour -= 24.0
		day_number += 1
	elif prev < 6.0 and current_hour >= 6.0:
		pass

	_hud_emit_timer += delta
	if _hud_emit_timer >= 0.25:
		_hud_emit_timer = 0.0
		_apply_lighting()
		_emit_clock()

func _emit_clock() -> void:
	time_updated.emit(current_hour, day_number, is_night(), get_clock_string())

static func _sample_curve(h: float, keys: Array) -> Color:
	# keys = [[hour, Color], ...] sorted 0..24
	for i in range(keys.size() - 1):
		var h0: float = float(keys[i][0])
		var h1: float = float(keys[i + 1][0])
		if h >= h0 and h <= h1:
			var t := clampf((h - h0) / maxf(h1 - h0, 0.001), 0.0, 1.0)
			return (keys[i][1] as Color).lerp(keys[i + 1][1] as Color, smoothstep(0.0, 1.0, t))
	return keys[0][1] as Color

func _apply_lighting() -> void:
	var h := current_hour
	# Sun elevation angle: rises East at 06:00 (0 rad), peaks at 12:00 (PI/2), sets West at 18:00 (PI)
	var sun_angle := ((h - 6.0) / 24.0) * TAU
	var sun_dir := Vector3(cos(sun_angle), sin(sun_angle), 0.28).normalized()
	var moon_dir := (-sun_dir).normalized()

	if _sun_mesh != null:
		_sun_mesh.position = sun_dir * 200.0
		_sun_mesh.look_at(_celestial_root.global_position, Vector3.UP)
		_sun_mesh.visible = sun_dir.y > -0.14
	if _moon_mesh != null:
		_moon_mesh.position = moon_dir * 198.0
		_moon_mesh.look_at(_celestial_root.global_position, Vector3.UP)
		_moon_mesh.visible = moon_dir.y > -0.14

	var sky_top := _sample_curve(h, [
		[0.0,  Color("#02050C")],
		[5.0,  Color("#060D1E")],
		[6.5,  Color("#3B69A8")],
		[9.0,  Color("#2F85DE")],
		[15.5, Color("#2E84DC")],
		[17.8, Color("#3B558E")],
		[19.2, Color("#0A1224")],
		[21.0, Color("#03060E")],
		[24.0, Color("#02050C")],
	])
	var sky_hor := _sample_curve(h, [
		[0.0,  Color("#060C18")],
		[5.2,  Color("#201D36")],
		[6.3,  Color("#F29B63")],
		[8.0,  Color("#98D4F6")],
		[15.8, Color("#9BD6F6")],
		[17.8, Color("#F48A4E")],
		[18.8, Color("#A83C48")],
		[20.2, Color("#0B1324")],
		[24.0, Color("#060C18")],
	])
	var light_col := _sample_curve(h, [
		[0.0,  Color("#38588A")],
		[5.5,  Color("#566C96")],
		[6.6,  Color("#FFB876")],
		[8.5,  Color("#FFF6E4")],
		[15.8, Color("#FFF4DE")],
		[18.0, Color("#FF9452")],
		[19.2, Color("#405A88")],
		[24.0, Color("#38588A")],
	])
	var amb_col := _sample_curve(h, [
		[0.0,  Color("#080E1A")],
		[5.5,  Color("#182034")],
		[7.0,  Color("#7D8CA8")],
		[10.0, Color("#7FA6C8")],
		[16.0, Color("#82A4C4")],
		[18.2, Color("#563B4E")],
		[20.0, Color("#0A1120")],
		[24.0, Color("#080E1A")],
	])

	# Authentic Hytale Torch-Required Night Curve (sRGB source_color uniforms!):
	# Unlit ground at midnight drops to moody deep indigo-black so torches & campfires REALLY matter!
	var tod_light := _sample_curve(h, [
		[0.0,  Color(0.11, 0.16, 0.28)],
		[5.0,  Color(0.14, 0.19, 0.30)],
		[6.4,  Color(1.04, 0.72, 0.48)],
		[8.5,  Color(1.02, 0.98, 0.88)],
		[15.8, Color(1.02, 0.97, 0.86)],
		[17.8, Color(1.08, 0.68, 0.42)],
		[19.0, Color(0.36, 0.28, 0.40)],
		[20.4, Color(0.12, 0.17, 0.29)],
		[24.0, Color(0.11, 0.16, 0.28)],
	])
	var tod_shadow := _sample_curve(h, [
		[0.0,  Color(0.03, 0.05, 0.10)],
		[5.0,  Color(0.04, 0.07, 0.13)],
		[6.4,  Color(0.24, 0.22, 0.34)],
		[8.5,  Color(0.40, 0.50, 0.62)],
		[15.8, Color(0.40, 0.50, 0.62)],
		[17.8, Color(0.28, 0.22, 0.36)],
		[19.0, Color(0.08, 0.10, 0.18)],
		[20.4, Color(0.035, 0.055, 0.11)],
		[24.0, Color(0.03, 0.05, 0.10)],
	])
	var fog_col := _sample_curve(h, [
		[0.0,  Color(0.04, 0.065, 0.12)],
		[5.0,  Color(0.07, 0.10, 0.18)],
		[6.4,  Color(0.84, 0.62, 0.48)],
		[8.5,  Color(0.56, 0.82, 0.96)],
		[15.8, Color(0.56, 0.82, 0.96)],
		[17.8, Color(0.84, 0.52, 0.38)],
		[19.0, Color(0.20, 0.16, 0.28)],
		[20.4, Color(0.045, 0.07, 0.13)],
		[24.0, Color(0.04, 0.065, 0.12)],
	])

	var day_factor := clampf(smoothstep(-0.08, 0.22, sun_dir.y), 0.0, 1.0)
	var night_factor := 1.0 - day_factor

	if _sky_mat is ShaderMaterial:
		var ssm := _sky_mat as ShaderMaterial
		ssm.set_shader_parameter("zenith_color", sky_top)
		ssm.set_shader_parameter("mid_sky_color", sky_top.lerp(sky_hor, 0.42))
		ssm.set_shader_parameter("horizon_color", sky_hor)
		ssm.set_shader_parameter("sun_color", light_col.lerp(Color(1.0, 0.98, 0.88), 0.4))
		ssm.set_shader_parameter("sun_halo_color", sky_hor.lerp(light_col, 0.55))
		ssm.set_shader_parameter("cloud_color", Color(0.18, 0.24, 0.38).lerp(Color(1.0, 0.98, 0.94), day_factor))
		ssm.set_shader_parameter("day_factor", day_factor)
	elif _sky_mat is ProceduralSkyMaterial:
		var psm := _sky_mat as ProceduralSkyMaterial
		psm.sky_top_color = sky_top
		psm.sky_horizon_color = sky_hor
		psm.ground_horizon_color = sky_hor.darkened(0.32)
		psm.ground_bottom_color = sky_top.darkened(0.70)
	if _world_env != null and _world_env.environment != null:
		var env := _world_env.environment
		env.ambient_light_color = amb_col
		env.ambient_light_energy = lerpf(0.52, 0.09, night_factor)
		env.fog_light_color = fog_col
		env.fog_density = lerpf(0.0022, 0.0068, night_factor)

	if _stars_mat != null:
		_stars_mat.albedo_color.a = clampf(smoothstep(0.28, 0.78, night_factor), 0.0, 1.0)
		_stars_mesh.visible = _stars_mat.albedo_color.a > 0.02

	if _sun_light != null:
		# Directional light smoothly tracks Sun during day, and Moon during night (real moonlit shadows!)
		var active_dir := sun_dir if day_factor >= 0.15 else moon_dir
		var elev := maxf(active_dir.y, 0.22)
		var aim_dir := Vector3(active_dir.x, elev, active_dir.z).normalized()
		var base_pos := _follow_target.global_position if _follow_target != null else Vector3.ZERO
		_sun_light.look_at_from_position(base_pos + aim_dir * 40.0, base_pos, Vector3.UP)
		_sun_light.light_color = light_col
		_sun_light.light_energy = lerpf(0.16, 1.48, day_factor)

	if _chunk_manager_ref != null and _chunk_manager_ref.has_method("set_time_of_day_colors"):
		_chunk_manager_ref.set_time_of_day_colors(tod_light, tod_shadow, fog_col)
	if _dynamic_grass_ref != null and _dynamic_grass_ref.has_method("set_time_of_day_colors"):
		_dynamic_grass_ref.set_time_of_day_colors(tod_light, tod_shadow, fog_col)

	if _hero_ref != null and _hero_ref.has_method("set_day_night_lighting"):
		var av_sun := Color(0.18, 0.24, 0.38).lerp(light_col.lerp(Color(1.06, 1.02, 0.94), 0.5), day_factor)
		var av_amb := Color(0.06, 0.09, 0.16).lerp(Color(0.60, 0.66, 0.76), day_factor)
		_hero_ref.set_day_night_lighting(av_sun, av_amb)

	if is_inside_tree():
		var lantern_energy := lerpf(0.06, 2.35, clampf(smoothstep(0.12, 0.80, night_factor), 0.0, 1.0))
		for ln in get_tree().get_nodes_in_group("night_lanterns"):
			if ln is OmniLight3D:
				(ln as OmniLight3D).light_energy = lantern_energy
