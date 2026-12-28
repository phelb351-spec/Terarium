class_name WorldMath
extends RefCounted

# =========================================================================
# INFINITE PROCEDURAL WORLD MATH (True Open-World Scale!)
# - Rock Hero diameter: ~1.1m
# - Tall Pine trees: 16m - 26m
# - Starting Lake: ~150m wide!
# - Waterfall cliff drop: 18m sheer rocky cascade!
# - Mountain peaks: 95m - 190m towering into the clouds!
# - Infinite seamless streaming in ALL directions (-inf .. +inf)
# =========================================================================

const CHUNK_SIZE := 92.0
const WATER_Y := 0.0
const UPPER_WATER_Y := 17.2

# Iconic Starting Sanctuary landmarks around origin (blends seamlessly into infinite world!)
const LAKE_CENTER := Vector2(18.0, -35.0)
const WATERFALL_POS := Vector2(-6.0, -98.0)
const PLAYER_SPAWN_XZ := Vector2(-18.0, 58.0)
const BRIDGE_POS := Vector2(-62.0, 26.0)
const RUINS_CENTER := Vector2(-115.0, -30.0)
const GATOR_COVE := Vector2(82.0, -18.0)

static var _n_continent: FastNoiseLite
static var _n_hills: FastNoiseLite
static var _n_detail: FastNoiseLite
static var _n_mountain: FastNoiseLite
static var _n_biome: FastNoiseLite
static var _initialized := false

static func ensure_init() -> void:
	if _initialized:
		return
	_initialized = true

	_n_continent = FastNoiseLite.new()
	_n_continent.seed = 104729
	_n_continent.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_n_continent.frequency = 0.0022
	_n_continent.fractal_octaves = 3

	_n_hills = FastNoiseLite.new()
	_n_hills.seed = 224737
	_n_hills.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_n_hills.frequency = 0.0085
	_n_hills.fractal_octaves = 3

	_n_detail = FastNoiseLite.new()
	_n_detail.seed = 350377
	_n_detail.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_n_detail.frequency = 0.028
	_n_detail.fractal_octaves = 2

	_n_mountain = FastNoiseLite.new()
	_n_mountain.seed = 611953
	_n_mountain.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_n_mountain.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	_n_mountain.frequency = 0.0034
	_n_mountain.fractal_octaves = 4

	_n_biome = FastNoiseLite.new()
	_n_biome.seed = 881723
	_n_biome.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_n_biome.frequency = 0.0018
	_n_biome.fractal_octaves = 2

static func _smoothstep(edge0: float, edge1: float, x: float) -> float:
	var t := clampf((x - edge0) / (edge1 - edge0), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)

static func _smin(a: float, b: float, k: float) -> float:
	var h := clampf(0.5 + 0.5 * (b - a) / k, 0.0, 1.0)
	return lerpf(b, a, h) - k * h * (1.0 - h)

static func upper_river_center_x(z: float) -> float:
	return -6.0 + sin((z + 98.0) * 0.025) * 18.0 + sin((z + 98.0) * 0.06) * 5.0

static func lake_signed_dist(x: float, z: float) -> float:
	var p := Vector2(x, z)
	# Sweeping wide alpine lake (~155m across, Print 2 & Print 3 scale!)
	var d_main := Vector2((p.x - 18.0) / 76.0, (p.y + 34.0) / 56.0).length() - 1.0
	var d_north := Vector2((p.x + 6.0) / 26.0, (p.y + 82.0) / 22.0).length() - 1.0
	var d_east := Vector2((p.x - 84.0) / 34.0, (p.y + 20.0) / 26.0).length() - 1.0
	var d := _smin(d_main, d_north, 0.25)
	d = _smin(d, d_east, 0.25)
	var wob := _n_detail.get_noise_2d(x * 0.65, z * 0.65) * 0.09
	return d + wob

static func get_infinite_height(x: float, z: float) -> float:
	# Pure infinite procedural terrain for anywhere in the endless world
	var cont := _n_continent.get_noise_2d(x, z) # -1..1
	var hills := _n_hills.get_noise_2d(x, z)
	var detail := _n_detail.get_noise_2d(x, z)
	var mtn_raw := clampf(_n_mountain.get_noise_2d(x, z), 0.0, 1.0)

	# Rolling meadows + natural valleys that dip below WATER_Y to form infinite lakes!
	var base_h := 8.5 + cont * 16.0 + hills * 6.5 + detail * 1.4

	# Dramatic alpine mountain ranges where continent + mountain mask peak (Prints 1, 2, 4!)
	var mtn_mask := _smoothstep(0.18, 0.68, cont + 0.12 * _n_biome.get_noise_2d(x, z))
	var peaks := pow(mtn_raw, 1.55) * 145.0 * mtn_mask
	return base_h + peaks

static func get_height(x: float, z: float) -> float:
	ensure_init()

	var inf_h := get_infinite_height(x, z)
	var dist_origin := Vector2(x, z).length()

	# Beyond 320m from origin, 100% pure infinite procedural terrain!
	if dist_origin > 340.0:
		return inf_h

	# Smoothly blend the handcrafted Starting Sanctuary Valley (0..220m) into the infinite world (220..340m)
	var sanctuary_weight := 1.0 - _smoothstep(210.0, 335.0, dist_origin)

	var hills := _n_hills.get_noise_2d(x, z)
	var detail := _n_detail.get_noise_2d(x, z)

	# Gentle sweeping sunlit Ghibli meadow (Print 3 & 4!)
	var h := 6.5 + hills * 5.2 + detail * 1.1

	# Northern Highland Plateau (z < -98) so the river plunges down an 18m rocky waterfall!
	var cliff_z := -98.0 + sin(x * 0.022) * 14.0 + detail * 5.0
	var highland_t := 1.0 - _smoothstep(cliff_z - 12.0, cliff_z + 10.0, z)
	h += highland_t * 17.5

	# Upper Highland River carving toward waterfall lip
	if z < -90.0 and z > -290.0:
		var rx := upper_river_center_x(z)
		var rdist := absf(x - rx)
		var rwidth := 11.0 + sin(z * 0.03) * 2.5
		var rcut := 1.0 - _smoothstep(rwidth * 0.45, rwidth * 1.45, rdist)
		var bed := UPPER_WATER_Y - 2.4
		var lip_t := _smoothstep(-104.0, -93.0, z)
		bed = lerpf(bed, -5.5, lip_t)
		h = lerpf(h, bed, rcut * (1.0 - _smoothstep(-96.0, -90.0, z) * 0.3))

	# Sweeping Alpine Lake Basin (Prints 1, 2, 3, 5!)
	var ld := lake_signed_dist(x, z)
	if ld < 0.36:
		var lake_t := 1.0 - _smoothstep(-0.22, 0.34, ld)
		var depth_extra := clampf(-ld * 10.0, 0.0, 7.2)
		var lake_bed := -2.0 - depth_extra
		h = lerpf(h, lake_bed, lake_t)

	# Scenic Starting Meadow Hill (sweeping sunlit hill overlooking lake, waterfall & spires!)
	var d_spawn := (Vector2(x, z) - PLAYER_SPAWN_XZ).length()
	if d_spawn < 58.0:
		var sp_t := 1.0 - _smoothstep(18.0, 56.0, d_spawn)
		h = lerpf(h, 6.2 + detail * 0.42, sp_t * 0.78)

	# Western Ancient Ruins Sanctuary Plateau
	var d_ruins := (Vector2(x, z) - RUINS_CENTER).length()
	if d_ruins < 44.0:
		var r_t := 1.0 - _smoothstep(16.0, 42.0, d_ruins)
		h = lerpf(h, 14.5 + detail * 0.3, r_t)

	# Monumental Sharp Sculpted Alpine Spires & Mesas (Prints 1, 2, 4, 5!)
	var peaks := [
		# [center_xz, radius, height, plateau_cap, sharpness]
		[Vector2(-8.0, -210.0), 66.0, 128.0, 0.0, 1.55],   # Razor-sharp central spire (Print 1 & 4!)
		[Vector2(58.0, -220.0), 60.0, 102.0, 0.14, 1.45],  # Flanking eastern spire
		[Vector2(-86.0, -205.0), 70.0, 68.0, 0.34, 1.05],  # Flat-topped cliff shoulder (Print 4!)
		[Vector2(158.0, -182.0), 76.0, 118.0, 0.12, 1.42], # Dramatic eastern lake wall (Print 2!)
		[Vector2(220.0, -102.0), 72.0, 96.0, 0.24, 1.28],
		[Vector2(-190.0, -172.0), 74.0, 108.0, 0.16, 1.38],
	]
	for pk in peaks:
		var pc: Vector2 = pk[0]
		var prad: float = pk[1]
		var ph: float = pk[2]
		var pflat: float = pk[3]
		var psharp: float = pk[4]
		var pd := (Vector2(x, z) - pc).length()
		if pd < prad:
			var t := 1.0 - pd / prad
			var ridge := 0.78 + 0.32 * clampf(_n_mountain.get_noise_2d(x * 1.6, z * 1.6), 0.0, 1.0)
			var rise := pow(t, psharp) * ph * ridge
			if pflat > 0.0:
				var cap := ph * (1.0 - pflat * 0.28)
				rise = minf(rise, cap)
			h += rise

	return lerpf(inf_h, h, sanctuary_weight)

static func get_normal(x: float, z: float, eps := 1.0) -> Vector3:
	var hl := get_height(x - eps, z)
	var hr := get_height(x + eps, z)
	var hd := get_height(x, z - eps)
	var hu := get_height(x, z + eps)
	return Vector3(hl - hr, 2.0 * eps, hd - hu).normalized()

static func is_in_water(x: float, z: float) -> bool:
	var h := get_height(x, z)
	if h < WATER_Y + 0.35:
		return true
	if z < -92.0 and z > -290.0:
		var rx := upper_river_center_x(z)
		if absf(x - rx) < 12.5 and h < UPPER_WATER_Y + 0.35:
			return true
	return false

static func get_biome_value(x: float, z: float) -> float:
	ensure_init()
	return _n_biome.get_noise_2d(x, z)

static func get_forest_density(x: float, z: float) -> float:
	ensure_init()
	var n := _n_hills.get_noise_2d(x * 0.30 + 91.0, z * 0.30 - 47.0)
	return clampf(n * 0.5 + 0.5, 0.0, 1.0)

static func get_biome_name(pos: Vector3) -> String:
	var p := Vector2(pos.x, pos.z)
	if (p - RUINS_CENTER).length() < 34.0:
		return "Ruinas Antigas"
	if (p - GATOR_COVE).length() < 36.0:
		return "Enseada do Jacare"
	if (p - WATERFALL_POS).length() < 38.0:
		return "Cachoeira Cristal"
	if pos.y > 46.0:
		return "Picos Alpinos"
	if pos.y < 1.5:
		return "Margem do Lago"
	var bv := get_biome_value(pos.x, pos.z)
	if bv > 0.25:
		return "Floresta dos Pinheiros"
	if bv < -0.25:
		return "Planicie Infinita"
	return "Prado das Flores"
