class_name WorldMath
extends RefCounted

const WORLD_SIZE := 220.0
const HALF_WORLD := 110.0
const WATER_Y := 0.0
const UPPER_WATER_Y := 5.8

const LAKE_CENTER := Vector2(10.0, 6.0)
const WATERFALL_POS := Vector2(-2.0, -16.5)
const RUINS_CENTER := Vector2(-42.0, -4.0)
const GATOR_COVE := Vector2(36.0, 12.0)
const PLAYER_SPAWN_XZ := Vector2(-10.0, 32.0)
const BRIDGE_POS := Vector2(-22.0, 26.0)

static var _noise_macro: FastNoiseLite
static var _noise_detail: FastNoiseLite
static var _noise_ridge: FastNoiseLite
static var _initialized := false

static func ensure_init() -> void:
	if _initialized:
		return
	_initialized = true

	_noise_macro = FastNoiseLite.new()
	_noise_macro.seed = 4207
	_noise_macro.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise_macro.frequency = 0.014
	_noise_macro.fractal_octaves = 3

	_noise_detail = FastNoiseLite.new()
	_noise_detail.seed = 9183
	_noise_detail.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise_detail.frequency = 0.048
	_noise_detail.fractal_octaves = 2

	_noise_ridge = FastNoiseLite.new()
	_noise_ridge.seed = 1337
	_noise_ridge.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise_ridge.frequency = 0.022
	_noise_ridge.fractal_octaves = 3

static func upper_river_center_x(z: float) -> float:
	return -2.0 + sin((z + 16.5) * 0.065) * 7.5 + sin((z + 16.5) * 0.14) * 2.2

static func lower_stream_center_z(x: float) -> float:
	# Flows SW from lake edge around (-10, 18) through bridge at (-22, 26) toward (-65, 58)
	var t := (-10.0 - x)
	return 18.0 + t * 0.68 + sin(t * 0.11) * 3.8

static func lake_signed_dist(x: float, z: float) -> float:
	# Organic lake silhouette (main body + northern waterfall cove + eastern gator cove)
	var p := Vector2(x, z)
	var d_main := Vector2((p.x - 10.0) / 26.0, (p.y - 6.0) / 19.0).length() - 1.0
	var d_north := Vector2((p.x + 2.0) / 9.5, (p.y + 10.5) / 8.5).length() - 1.0
	var d_east := Vector2((p.x - 32.0) / 12.0, (p.y - 11.0) / 9.0).length() - 1.0

	# Smooth minimum of ellipses
	var d := _smin(d_main, d_north, 0.25)
	d = _smin(d, d_east, 0.25)

	# Small sandy palm/reed islet at (18, 8) (nod to Print 23!)
	var d_islet := (p - Vector2(18.5, 8.5)).length() - 5.2
	if d_islet < 0.0:
		# Push shoreline outward to form a cute sandbar island
		d = maxf(d, -d_islet * 0.055)

	# Slight organic shoreline wobble
	var wob := _noise_detail.get_noise_2d(x * 0.9, z * 0.9) * 0.08
	return d + wob

static func _smin(a: float, b: float, k: float) -> float:
	var h := clampf(0.5 + 0.5 * (b - a) / k, 0.0, 1.0)
	return lerpf(b, a, h) - k * h * (1.0 - h)

static func _smoothstep(edge0: float, edge1: float, x: float) -> float:
	var t := clampf((x - edge0) / (edge1 - edge0), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)

static func get_height(x: float, z: float) -> float:
	ensure_init()

	# Base rolling Ghibli meadow
	var n_macro := _noise_macro.get_noise_2d(x, z)
	var n_detail := _noise_detail.get_noise_2d(x, z)
	var h := 2.4 + n_macro * 3.0 + n_detail * 0.75

	# Highland terrace in the North (z < -16.5) so the river cascades down a waterfall!
	# Steep rocky cliff shelf right around z = -17.5 .. -15.0 (except curving north on the east/west)
	var cliff_z := -16.8 + sin(x * 0.045) * 3.8 + _noise_detail.get_noise_2d(x * 1.4, 0.0) * 1.8
	var highland_t := 1.0 - _smoothstep(cliff_z - 3.6, cliff_z + 2.4, z)
	h += highland_t * 5.8

	# Carve the Upper Highland River channel (north of waterfall)
	if z < -14.5:
		var rx := upper_river_center_x(z)
		var rdist := absf(x - rx)
		var river_width := 4.4 + sin(z * 0.08) * 0.8
		var river_cut := 1.0 - _smoothstep(river_width * 0.45, river_width * 1.35, rdist)
		var target_river_bed := UPPER_WATER_Y - 1.25
		# Smooth lip drop right at the waterfall edge (z between -18.5 and -14.5)
		var lip_t := _smoothstep(-18.5, -14.8, z)
		target_river_bed = lerpf(target_river_bed, -2.2, lip_t)
		h = lerpf(h, target_river_bed, river_cut * (1.0 - _smoothstep(-16.0, -13.5, z) * 0.25))

	# Carve the Main Lake basin
	var ld := lake_signed_dist(x, z)
	if ld < 0.28:
		var lake_t := 1.0 - _smoothstep(-0.22, 0.24, ld)
		var depth_extra := clampf(-ld * 4.5, 0.0, 2.8)
		var lake_bed := -1.1 - depth_extra
		# Keep small gentle sandy islet poking slightly above water (Print 23!)
		var d_islet := (Vector2(x, z) - Vector2(18.5, 8.5)).length()
		if d_islet < 7.5:
			var isl_t := 1.0 - _smoothstep(1.5, 7.2, d_islet)
			lake_bed = lerpf(lake_bed, 0.58 + n_detail * 0.14, isl_t)
		h = lerpf(h, lake_bed, lake_t)

	# Carve the Lower Winding Stream (SW out of lake, under wooden bridge)
	if x < -6.0 and x > -72.0 and z > 10.0 and z < 70.0:
		var sz := lower_stream_center_z(x)
		var sdist := absf(z - sz)
		var stream_t := 1.0 - _smoothstep(2.4, 6.2, sdist)
		var fade_ends := _smoothstep(-70.0, -56.0, x) * (1.0 - _smoothstep(-12.0, -6.5, x))
		h = lerpf(h, -1.15, stream_t * fade_ends)

	# Ancient Ruins Plateau (West at (-42, -4)) — elevated flat-ish sanctuary
	var d_ruins := (Vector2(x, z) - RUINS_CENTER).length()
	if d_ruins < 24.0:
		var ruins_t := 1.0 - _smoothstep(10.0, 23.0, d_ruins)
		h = lerpf(h, 6.6 + n_detail * 0.22, ruins_t)

	# Gentle scenic Spawn Hill (South-West overlooking lake + waterfall!)
	var d_spawn := (Vector2(x, z) - PLAYER_SPAWN_XZ).length()
	if d_spawn < 22.0:
		var sp_t := 1.0 - _smoothstep(6.0, 21.0, d_spawn)
		h = lerpf(h, 3.6 + n_detail * 0.28, sp_t * 0.72)

	# Gentle outer valley hills (leaves sky open for sculptural mountain peaks!)
	var edge_dist := maxf(absf(x), absf(z))
	if edge_dist > 84.0:
		var rim_t := _smoothstep(84.0, 110.0, edge_dist)
		var ridge := absf(_noise_ridge.get_noise_2d(x * 1.1, z * 1.1))
		h += rim_t * rim_t * (5.0 + ridge * 7.5)

	return h

static func get_normal(x: float, z: float, eps := 0.5) -> Vector3:
	var hl := get_height(x - eps, z)
	var hr := get_height(x + eps, z)
	var hd := get_height(x, z - eps)
	var hu := get_height(x, z + eps)
	return Vector3(hl - hr, 2.0 * eps, hd - hu).normalized()

static func is_in_water(x: float, z: float) -> bool:
	var h := get_height(x, z)
	if h < WATER_Y + 0.15:
		return true
	if z < -16.0:
		var rx := upper_river_center_x(z)
		if absf(x - rx) < 4.5 and h < UPPER_WATER_Y + 0.2:
			return true
	return false

static func get_biome_name(pos: Vector3) -> String:
	if (Vector2(pos.x, pos.z) - RUINS_CENTER).length() < 19.0:
		return "Ruinas Antigas"
	if (Vector2(pos.x, pos.z) - GATOR_COVE).length() < 16.0:
		return "Enseada do Jacare"
	if (Vector2(pos.x, pos.z) - WATERFALL_POS).length() < 15.0:
		return "Cachoeira Cristal"
	if pos.z < -20.0:
		return "Planalto do Rio"
	if lake_signed_dist(pos.x, pos.z) < 0.15:
		return "Lago Azul"
	return "Prado das Flores"
