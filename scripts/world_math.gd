class_name WorldMath
extends RefCounted

# =========================================================================
# TERARIUM — HYTALE ZONE 1 VOXEL WORLD GENERATION (NOT MINECRAFT!)
# - Broad, playable, gently-terraced emerald meadows (wide 6-16 block plateaus!)
# - Sweeping 1-block stepped curves with lush hanging grass edges!
# - Seamless biome transitions: Prado Esmeralda, Bosque de Outono (amber/gold!),
#   and Penhascos de Calcario (layered limestone cliffs & tall pines!).
# - Crystal-clear winding turquoise rivers & starting sanctuary lake!
# - Integer 1.0m voxel heights so Hero, Trees, Flora & all 13 Creatures
#   sit 100% flush on solid Hytale blocks!
# =========================================================================

const VOXEL_SIZE := 1.0
const CHUNK_BLOCKS := 24
const CHUNK_SIZE := 24.0
const WATER_Y := 0.0
const UPPER_WATER_Y := 14.0

# Unified Golden Afternoon Sun Direction (~31 deg elevation for dramatic Hytale shadows!)
const SUN_DIR := Vector3(0.72, 0.50, 0.48)

# Starting Sanctuary Coordinates (keeps ALL 13 existing creature spawns on scenic terrain!)
const LAKE_CENTER := Vector2(18.0, -28.0)
const WATERFALL_POS := Vector2(-6.0, -96.0)
const PLAYER_SPAWN_XZ := Vector2(-18.0, 56.0)
const BRIDGE_POS := Vector2(-62.0, 26.0)
const RUINS_CENTER := Vector2(-94.0, -20.0)
const GATOR_COVE := Vector2(78.0, -18.0)

static var _n_continent: FastNoiseLite
static var _n_meadow: FastNoiseLite
static var _n_cliff: FastNoiseLite
static var _n_biome: FastNoiseLite
static var _n_river: FastNoiseLite
static var _n_warp: FastNoiseLite
static var _n_path: FastNoiseLite
static var _initialized := false

static func ensure_init() -> void:
	if _initialized:
		return
	_initialized = true

	_n_continent = FastNoiseLite.new()
	_n_continent.seed = 104729
	_n_continent.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_n_continent.frequency = 0.0042
	_n_continent.fractal_octaves = 3

	_n_meadow = FastNoiseLite.new()
	_n_meadow.seed = 224737
	_n_meadow.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_n_meadow.frequency = 0.014
	_n_meadow.fractal_octaves = 2

	_n_cliff = FastNoiseLite.new()
	_n_cliff.seed = 611953
	_n_cliff.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_n_cliff.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	_n_cliff.frequency = 0.0055
	_n_cliff.fractal_octaves = 3

	_n_biome = FastNoiseLite.new()
	_n_biome.seed = 881723
	_n_biome.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_n_biome.frequency = 0.0038
	_n_biome.fractal_octaves = 2

	_n_river = FastNoiseLite.new()
	_n_river.seed = 492871
	_n_river.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_n_river.frequency = 0.0032
	_n_river.fractal_octaves = 2

	_n_warp = FastNoiseLite.new()
	_n_warp.seed = 731921
	_n_warp.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_n_warp.frequency = 0.0065
	_n_warp.fractal_octaves = 2

	_n_path = FastNoiseLite.new()
	_n_path.seed = 918273
	_n_path.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_n_path.frequency = 0.011
	_n_path.fractal_octaves = 2

static func _smoothstep(edge0: float, edge1: float, x: float) -> float:
	var t := clampf((x - edge0) / (edge1 - edge0), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)

static func _smin(a: float, b: float, k: float) -> float:
	var h := clampf(0.5 + 0.5 * (b - a) / k, 0.0, 1.0)
	return lerpf(b, a, h) - k * h * (1.0 - h)

static func _terrace_smooth(h: float, step_h: float, flat_ratio: float) -> float:
	var s := h / step_h
	var f := floorf(s)
	var frac := s - f
	return (f + _smoothstep(flat_ratio, 1.0, frac)) * step_h

static func lake_signed_dist(x: float, z: float) -> float:
	var d_main := Vector2((x - 16.0) / 48.0, (z + 24.0) / 34.0).length() - 1.0
	var d_arm := Vector2((x + 12.0) / 18.0, (z + 52.0) / 22.0).length() - 1.0
	var d := _smin(d_main, d_arm, 0.25)
	var wob := _n_meadow.get_noise_2d(x * 0.9, z * 0.9) * 0.14
	return d + wob

static func get_river_carve(x: float, z: float) -> float:
	var wx := x + _n_warp.get_noise_2d(x, z) * 32.0
	var wz := z + _n_warp.get_noise_2d(x + 280.0, z - 170.0) * 32.0
	var rn := absf(_n_river.get_noise_2d(wx, wz))
	return 1.0 - _smoothstep(0.018, 0.068, rn)

static func get_biome_value(x: float, z: float) -> float:
	ensure_init()
	# Spawn meadow (-18, 56) starts in lush Emerald Meadow, transitioning cleanly
	# to Golden Autumn Grove to the West/Southwest & Limestone Pine Cliffs to the North/East!
	var n := _n_biome.get_noise_2d(x, z)
	var d_spawn := Vector2(x - PLAYER_SPAWN_XZ.x, z - PLAYER_SPAWN_XZ.y).length()
	var spawn_calm := 1.0 - _smoothstep(24.0, 62.0, d_spawn)
	return lerpf(n, -0.05, spawn_calm * 0.65)

static func get_biome_id(x: float, z: float) -> int:
	# 0 = Prado Esmeralda (Hytale Zone 1), 1 = Bosque de Outono (amber/gold), 2 = Penhascos & Pinheiros
	var bv := get_biome_value(x, z)
	if bv < -0.26:
		return 1 # Autumn Amber Forest!
	if bv > 0.28:
		return 2 # Limestone Cliffs & Pines!
	return 0     # Emerald Meadow!

static func get_biome_name(pos: Vector3) -> String:
	var h := get_voxel_height(int(floor(pos.x)), int(floor(pos.z)))
	if h < 0:
		return "Rio Cristalino"
	if h >= 18:
		return "Picos de Calcario"
	var bid := get_biome_id(pos.x, pos.z)
	if bid == 1:
		return "Bosque de Outono"
	if bid == 2:
		return "Penhascos dos Pinheiros"
	return "Prado Esmeralda"

static func is_dirt_path(x: float, z: float) -> bool:
	ensure_init()
	# Winding natural Hytale dirt trail leading from spawn across meadows toward the ruins & forest
	var h := get_voxel_height(int(floor(x)), int(floor(z)))
	if h <= 1 or h >= 12:
		return false
	var pn := absf(_n_path.get_noise_2d(x + 40.0, z - 25.0))
	return pn < 0.036

static func _get_continuous_height(x: float, z: float) -> float:
	ensure_init()

	var cont := _n_continent.get_noise_2d(x, z)    # -1..1
	var meadow := _n_meadow.get_noise_2d(x, z)     # -1..1
	var cliff := clampf(_n_cliff.get_noise_2d(x, z), 0.0, 1.0)
	var bv := get_biome_value(x, z)

	# Broad, flat Hytale meadow terraces (gentle 1-block steps every 8-18 blocks!)
	var base_h := 3.6 + cont * 5.2 + meadow * 2.1

	# Dramatic multi-block terraced Hytale limestone bluffs in highlands & distant mountains!
	var bluff_mask := _smoothstep(0.16, 0.56, cont + maxf(0.0, bv) * 0.45)
	if bluff_mask > 0.001:
		var raw_bluff := pow(cliff, 1.35) * 28.0 * bluff_mask
		var terraced_bluff := _terrace_smooth(raw_bluff, 5.0, 0.58)
		base_h += terraced_bluff

	# Meandering crystal-clear river cut cleanly 2 blocks below water level
	var r_carve := get_river_carve(x, z)
	if r_carve > 0.001:
		var allow := 1.0 - _smoothstep(10.0, 20.0, base_h)
		base_h = lerpf(base_h, -2.1, r_carve * allow)

	# Starting Hytale Sanctuary composition around spawn (-18, 56) & scenic lake (16, -24):
	# Broad playable stepped Emerald Meadow with a crisp river/lake vista & dramatic distant cliffs!
	var d_origin := Vector2(x + 8.0, z - 12.0).length()
	if d_origin < 135.0:
		var blend := 1.0 - _smoothstep(78.0, 135.0, d_origin)
		var sx := x - PLAYER_SPAWN_XZ.x
		var sz := z - PLAYER_SPAWN_XZ.y
		var d_spawn := Vector2(sx, sz).length()

		# Gentle terraced sanctuary meadow (flat 2-4m terraces around spawn & creatures!)
		var s_h := 2.4 + meadow * 1.45 + _smoothstep(18.0, 58.0, absf(x + 26.0)) * 2.2
		# Flatten immediate spawn clearing nicely at height 3 so player & Fox Witch/Slime look heroic!
		s_h = lerpf(s_h, 3.0, 1.0 - _smoothstep(8.0, 22.0, d_spawn))

		# Scenic Lake in front of spawn (towards -Z / +X)!
		var ld := lake_signed_dist(x, z)
		if ld < 0.25:
			var lake_t := 1.0 - _smoothstep(-0.18, 0.22, ld)
			s_h = lerpf(s_h, -2.0, lake_t)

		# Dramatic Hytale terraced limestone cliffs framing the far north behind the lake (z < -62)!
		if z < -54.0:
			var north_t := _smoothstep(-54.0, -82.0, z)
			var cliff_top := 12.0 + 7.0 * clampf(_n_cliff.get_noise_2d(x * 1.1, z * 1.1), 0.0, 1.0)
			s_h = maxf(s_h, lerpf(s_h, _terrace_smooth(cliff_top, 4.0, 0.55), north_t))

		# Scenic raised grass terrace on the left (west of spawn) like ref 1 (8eolob.jpg)!
		if x < -27.0 and z > 22.0 and z < 74.0:
			var west_step := _smoothstep(-27.0, -33.0, x)
			s_h += west_step * 1.35

		base_h = lerpf(base_h, s_h, blend)

	return base_h

static func get_voxel_height(ix: int, iz: int) -> int:
	# Exact integer 1.0m voxel column height for block (ix, iz)
	var h := _get_continuous_height(float(ix) + 0.5, float(iz) + 0.5)
	return int(round(h))

static func get_height(x: float, z: float) -> float:
	# Exact voxel block top surface Y for world coordinate (x, z)
	return float(get_voxel_height(int(floor(x)), int(floor(z))))

static func get_normal(x: float, z: float, _eps := 1.0) -> Vector3:
	# Smooth slope estimate from neighboring blocks (used for contact shadows & camera)
	var ix := int(floor(x))
	var iz := int(floor(z))
	var hl := float(get_voxel_height(ix - 1, iz))
	var hr := float(get_voxel_height(ix + 1, iz))
	var hd := float(get_voxel_height(ix, iz - 1))
	var hu := float(get_voxel_height(ix, iz + 1))
	return Vector3(hl - hr, 2.5, hd - hu).normalized()

static func is_flat_for_prop(ix: int, iz: int, radius := 1) -> bool:
	var h0 := get_voxel_height(ix, iz)
	if h0 <= 0:
		return false
	for dz in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			if absi(get_voxel_height(ix + dx, iz + dz) - h0) > 1:
				return false
	return true
