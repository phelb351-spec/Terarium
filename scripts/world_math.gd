class_name WorldMath
extends RefCounted

# =========================================================================
# TERARIUM v0.9 — HYTALE EMERALD GROVE + GHIBLI INFINITE WORLD GENERATION
# - Terraced grassy plateaus & stratified cliff ledges (Hytale Zone 1!)
# - Continuous domain-warped meandering infinite river network!
# - Monumental flat-topped cliff bastions & razor-sharp alpine spires!
# - Rich scenic biome zoning: Prado Esmeralda, Bosque de Betulas,
#   Floresta dos Pinheiros, Planalto dos Penhascos, Ruinas Antigas!
# =========================================================================

const CHUNK_SIZE := 92.0
const WATER_Y := 0.0
const UPPER_WATER_Y := 17.4

# Unified 3/4 Golden Afternoon Sun Direction (matches ALL shaders, sky & cast shadows!)
const SUN_DIR := Vector3(0.68, 0.62, 0.38)

# Starting Sanctuary Vista (blends seamlessly into the infinite terraced world!)
const LAKE_CENTER := Vector2(16.0, -34.0)
const WATERFALL_POS := Vector2(-6.0, -98.0)
const PLAYER_SPAWN_XZ := Vector2(-18.0, 56.0)
const BRIDGE_POS := Vector2(-62.0, 26.0)
const RUINS_CENTER := Vector2(-114.0, -28.0)
const GATOR_COVE := Vector2(82.0, -18.0)

static var _n_continent: FastNoiseLite
static var _n_hills: FastNoiseLite
static var _n_detail: FastNoiseLite
static var _n_mountain: FastNoiseLite
static var _n_biome: FastNoiseLite
static var _n_river: FastNoiseLite
static var _n_warp: FastNoiseLite
static var _initialized := false

static func ensure_init() -> void:
	if _initialized:
		return
	_initialized = true

	_n_continent = FastNoiseLite.new()
	_n_continent.seed = 104729
	_n_continent.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_n_continent.frequency = 0.0020
	_n_continent.fractal_octaves = 3

	_n_hills = FastNoiseLite.new()
	_n_hills.seed = 224737
	_n_hills.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_n_hills.frequency = 0.0075
	_n_hills.fractal_octaves = 3

	_n_detail = FastNoiseLite.new()
	_n_detail.seed = 350377
	_n_detail.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_n_detail.frequency = 0.024
	_n_detail.fractal_octaves = 2

	_n_mountain = FastNoiseLite.new()
	_n_mountain.seed = 611953
	_n_mountain.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_n_mountain.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	_n_mountain.frequency = 0.0032
	_n_mountain.fractal_octaves = 4

	_n_biome = FastNoiseLite.new()
	_n_biome.seed = 881723
	_n_biome.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_n_biome.frequency = 0.0024
	_n_biome.fractal_octaves = 2

	_n_river = FastNoiseLite.new()
	_n_river.seed = 492871
	_n_river.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_n_river.frequency = 0.0022
	_n_river.fractal_octaves = 2

	_n_warp = FastNoiseLite.new()
	_n_warp.seed = 731921
	_n_warp.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_n_warp.frequency = 0.0045
	_n_warp.fractal_octaves = 2

static func _smoothstep(edge0: float, edge1: float, x: float) -> float:
	var t := clampf((x - edge0) / (edge1 - edge0), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)

static func _smin(a: float, b: float, k: float) -> float:
	var h := clampf(0.5 + 0.5 * (b - a) / k, 0.0, 1.0)
	return lerpf(b, a, h) - k * h * (1.0 - h)

static func _terrace(h: float, step_h: float, flat_ratio: float) -> float:
	# Hytale Zone 1 layered plateau terracing: flat grassy bluffs + crisp rocky risers!
	var s: float = h / step_h
	var f: float = floorf(s)
	var frac: float = s - f
	var rise: float = _smoothstep(flat_ratio, 1.0, frac)
	return (f + rise) * step_h

static func upper_river_center_x(z: float) -> float:
	return -6.0 + sin((z + 98.0) * 0.025) * 18.0 + sin((z + 98.0) * 0.06) * 5.0

static func lake_signed_dist(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var d_main := Vector2((p.x - 16.0) / 76.0, (p.y + 34.0) / 56.0).length() - 1.0
	var d_north := Vector2((p.x + 6.0) / 26.0, (p.y + 82.0) / 22.0).length() - 1.0
	var d_east := Vector2((p.x - 84.0) / 34.0, (p.y + 20.0) / 26.0).length() - 1.0
	var d := _smin(d_main, d_north, 0.25)
	d = _smin(d, d_east, 0.25)
	var wob := _n_detail.get_noise_2d(x * 0.65, z * 0.65) * 0.09
	return d + wob

static func get_river_carve(x: float, z: float) -> float:
	# Continuous domain-warped meandering river ribbon across the infinite world (0=dry, 1=channel center)
	var wx := x + _n_warp.get_noise_2d(x, z) * 48.0
	var wz := z + _n_warp.get_noise_2d(x + 310.0, z - 190.0) * 48.0
	var rn := absf(_n_river.get_noise_2d(wx, wz))
	return 1.0 - _smoothstep(0.022, 0.088, rn)

static func get_infinite_height(x: float, z: float) -> float:
	# Hytale Emerald Grove infinite procedural terrain:
	# Rolling pastel valleys + terraced grassy plateaus + meandering rivers + monumental spires!
	var cont := _n_continent.get_noise_2d(x, z) # -1..1
	var hills := _n_hills.get_noise_2d(x, z)
	var detail := _n_detail.get_noise_2d(x, z)
	var bv := _n_biome.get_noise_2d(x, z)
	var mtn_raw := clampf(_n_mountain.get_noise_2d(x, z), 0.0, 1.0)

	# Base rolling plains + elevated highland plateaus
	var raw_h := 7.5 + cont * 18.0 + hills * 7.2 + detail * 1.15

	# Apply Hytale terraced bluff shaping to elevated hills (flat scenic tops + crisp rock walls!)
	var terraced := _terrace(raw_h, 9.5, 0.56)
	var plateau_mask := _smoothstep(4.5, 22.0, raw_h) * _smoothstep(-0.35, 0.30, bv + 0.25)
	var h := lerpf(raw_h, terraced + detail * 0.65, plateau_mask * 0.78)

	# Carve continuous winding rivers & natural lakes through low/mid lands!
	var r_carve := get_river_carve(x, z)
	if r_carve > 0.001:
		var valley_allow := 1.0 - _smoothstep(24.0, 48.0, h)
		var r_bed := -3.2 + detail * 0.45
		h = lerpf(h, r_bed, r_carve * valley_allow)

	# Monumental faceted alpine spires & flat-topped cliff bastions (Print 2 & 4!)
	var mtn_mask := _smoothstep(0.20, 0.68, cont + 0.16 * bv)
	if mtn_mask > 0.001:
		var spire := pow(mtn_raw, 1.50) * 142.0 * mtn_mask
		# Flat-topped mesa shoulders in some mountain zones (exact Print 2 & 4 look!)
		var mesa_t := _smoothstep(0.05, 0.45, _n_warp.get_noise_2d(x * 0.45, z * 0.45))
		var mesa_cap := minf(spire, 52.0 + 18.0 * _n_hills.get_noise_2d(x * 0.5, z * 0.5))
		h += lerpf(spire, mesa_cap, mesa_t * 0.48)

	return h

static func get_height(x: float, z: float) -> float:
	ensure_init()

	var inf_h := get_infinite_height(x, z)
	var dist_origin := Vector2(x, z).length()

	if dist_origin > 345.0:
		return inf_h

	var sanctuary_weight := 1.0 - _smoothstep(215.0, 340.0, dist_origin)

	var hills := _n_hills.get_noise_2d(x, z)
	var detail := _n_detail.get_noise_2d(x, z)

	# Lush sunlit rolling Emerald Meadow (Print 3 & 4 + Hytale!)
	var h := 5.6 + hills * 4.4 + detail * 0.85

	# Crisp Hytale 2-tier Terraced Grassy Bluffs flanking the east & west sides of the valley!
	var bluff_w := _smoothstep(44.0, 112.0, absf(x + 6.0)) * _smoothstep(-35.0, 82.0, z)
	if bluff_w > 0.01:
		var bh := _terrace(h + 11.5 + hills * 7.2, 8.2, 0.50)
		h = lerpf(h, bh + detail * 0.45, bluff_w * 0.82)

	# Northern Highland Cliff Terrace (z < -98) so the river plunges down an 18m rocky waterfall!
	var cliff_z := -98.0 + sin(x * 0.022) * 13.0 + detail * 4.2
	var highland_t := 1.0 - _smoothstep(cliff_z - 9.0, cliff_z + 8.0, z)
	h += highland_t * 17.8

	# Upper Highland River carving toward waterfall lip
	if z < -90.0 and z > -290.0:
		var rx := upper_river_center_x(z)
		var rdist := absf(x - rx)
		var rwidth := 11.2 + sin(z * 0.03) * 2.5
		var rcut := 1.0 - _smoothstep(rwidth * 0.45, rwidth * 1.45, rdist)
		var bed := UPPER_WATER_Y - 2.4
		var lip_t := _smoothstep(-104.0, -93.0, z)
		bed = lerpf(bed, -5.5, lip_t)
		h = lerpf(h, bed, rcut * (1.0 - _smoothstep(-96.0, -90.0, z) * 0.3))

	# Sweeping Crystal Alpine Lake Basin + scenic south-east winding outflow river!
	var ld := lake_signed_dist(x, z)
	if ld < 0.36:
		var lake_t := 1.0 - _smoothstep(-0.22, 0.34, ld)
		var depth_extra := clampf(-ld * 10.0, 0.0, 7.2)
		var lake_bed := -2.0 - depth_extra
		h = lerpf(h, lake_bed, lake_t)

	if z > 12.0 and z < 260.0:
		var out_x := 64.0 + sin((z - 12.0) * 0.028) * 28.0 + cos(z * 0.014) * 12.0
		var odist := absf(x - out_x)
		var owidth := 10.5 + sin(z * 0.04) * 2.2
		if odist < owidth * 1.65:
			var ocut := 1.0 - _smoothstep(owidth * 0.42, owidth * 1.55, odist)
			h = lerpf(h, -2.8 + detail * 0.35, ocut * _smoothstep(12.0, 32.0, z))

	# Scenic Sunlit Starting Meadow Overlook (gentle slope framing lake, waterfall & spires!)
	var d_spawn := (Vector2(x, z) - PLAYER_SPAWN_XZ).length()
	if d_spawn < 58.0:
		var sp_t := 1.0 - _smoothstep(18.0, 56.0, d_spawn)
		h = lerpf(h, 5.8 + detail * 0.38, sp_t * 0.80)

	# Western Ancient Ruins Terraced Sanctuary Plateau
	var d_ruins := (Vector2(x, z) - RUINS_CENTER).length()
	if d_ruins < 44.0:
		var r_t := 1.0 - _smoothstep(16.0, 40.0, d_ruins)
		h = lerpf(h, 14.5 + detail * 0.25, r_t)

	# Monumental Sharp Sculpted Alpine Spires & Flat-Topped Cliff Bastions (Prints 1, 2, 4!)
	var peaks := [
		# [center_xz, radius, height, plateau_cap, sharpness]
		[Vector2(-8.0, -208.0), 66.0, 134.0, 0.0, 1.58],    # Razor-sharp central Ghibli spire (Print 1 & 4!)
		[Vector2(60.0, -218.0), 62.0, 108.0, 0.14, 1.46],   # Flanking eastern spire
		[Vector2(-86.0, -202.0), 72.0, 72.0, 0.36, 1.02],   # Flat-topped rocky cliff bastion (Print 4!)
		[Vector2(156.0, -178.0), 76.0, 122.0, 0.14, 1.44],  # Dramatic eastern lake mountain wall (Print 2!)
		[Vector2(218.0, -98.0), 72.0, 98.0, 0.26, 1.24],
		[Vector2(-188.0, -168.0), 74.0, 110.0, 0.18, 1.36],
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
			var ridge := 0.78 + 0.34 * clampf(_n_mountain.get_noise_2d(x * 1.65, z * 1.65), 0.0, 1.0)
			var rise := pow(t, psharp) * ph * ridge
			if pflat > 0.0:
				var cap := ph * (1.0 - pflat * 0.30)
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
	# Distinct scenic groves & open sunlit meadow clearings (Hytale Emerald Grove zoning!)
	var n := _n_hills.get_noise_2d(x * 0.28 + 91.0, z * 0.28 - 47.0)
	return clampf(n * 0.5 + 0.5, 0.0, 1.0)

static func get_grove_type(x: float, z: float) -> int:
	# 0 = Oak/Meadow mixed, 1 = Hytale Birch Grove, 2 = Alpine Pine Forest
	ensure_init()
	var bv := _n_biome.get_noise_2d(x, z)
	var wv := _n_warp.get_noise_2d(x * 0.6, z * 0.6)
	if bv > 0.16:
		return 2 # Alpine Pines
	if wv > 0.08:
		return 1 # Hytale Pastel Birch Grove
	return 0 # Ghibli Meadow Oaks

static func get_trail_mask(x: float, z: float) -> float:
	# Cozy winding meadow path curving from near spawn along the lakeshore to the Western Ruins Torii!
	if x < -108.0 or x > -16.0 or z < -34.0 or z > 70.0:
		return 0.0
	# Parametric curve from (-25, 62) -> (-52, 34) -> (-101, -28)
	var t := clampf((62.0 - z) / 90.0, 0.0, 1.0)
	var cx := lerpf(-26.0, -101.0, t) + sin(t * PI) * 14.0 + sin(z * 0.09) * 2.4
	var d := absf(x - cx)
	var fade_ends := _smoothstep(68.0, 56.0, z) * _smoothstep(-32.0, -22.0, z)
	return (1.0 - _smoothstep(1.4, 3.3, d)) * fade_ends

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
	if pos.y > 22.0:
		return "Planalto dos Penhascos"
	var gt := get_grove_type(pos.x, pos.z)
	if gt == 2:
		return "Floresta dos Pinheiros"
	if gt == 1:
		return "Bosque de Betulas"
	return "Prado Esmeralda"
