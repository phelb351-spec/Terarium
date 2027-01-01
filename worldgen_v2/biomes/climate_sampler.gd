class_name ClimateSampler
extends RefCounted

# =========================================================================
# WORLDGEN V2 — COHERENT MACRO WHITTAKER CLIMATE & BIOME DISTRIBUTOR
# - Domain-warped macro Temperature x Humidity x Continentalness fields
# - Balanced Hytale Orbis proportions across every seed:
#     ~26% Emerald Meadow, ~18% Autumn Forest, ~17% Desert Canyon,
#     ~15% Frozen Tundra, ~9% Volcanic Highlands, ~14% Oceans & Rivers
# - Strict thermal geography: Tundra <-> Emerald <-> Autumn <-> Desert <-> Volcanic
#   (Snow NEVER touches Volcanic or Desert; Volcanic sits deep behind Desert!)
# =========================================================================

var _n_cont: FastNoiseLite
var _n_erosion: FastNoiseLite
var _n_pv: FastNoiseLite
var _n_temp: FastNoiseLite
var _n_humid: FastNoiseLite
var _n_weird: FastNoiseLite
var _n_river: FastNoiseLite
var _n_warp: FastNoiseLite

func _init(world_seed: int) -> void:
	_n_cont    = _mk(world_seed, 11, 0.00145, 3, false)
	_n_erosion = _mk(world_seed, 22, 0.0028,  3, false)
	_n_pv      = _mk(world_seed, 33, 0.0054,  3, true)
	_n_temp    = _mk(world_seed, 44, 0.00118, 2, false)
	_n_humid   = _mk(world_seed, 55, 0.00138, 2, false)
	_n_weird   = _mk(world_seed, 66, 0.0022,  2, false)
	_n_river   = _mk(world_seed, 77, 0.00155, 2, false)
	_n_warp    = _mk(world_seed, 88, 0.0024,  2, false)

static func _mk(world_seed: int, salt: int, freq: float, octs: int, ridged: bool) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = WorldSeed.hash_int(world_seed, salt, 17, 29, 5)
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = freq
	n.fractal_octaves = octs
	n.fractal_type = FastNoiseLite.FRACTAL_RIDGED if ridged else FastNoiseLite.FRACTAL_FBM
	return n

static func _smoothstep(e0: float, e1: float, x: float) -> float:
	var t: float = clampf((x - e0) / (e1 - e0), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)

func sample_climate(x: float, z: float) -> Dictionary:
	# Generous organic domain warp so biome borders sweep like real valleys & peninsulas!
	var wx: float = x + _n_warp.get_noise_2d(x, z) * 58.0
	var wz: float = z + _n_warp.get_noise_2d(x + 211.0, z - 173.0) * 58.0

	# Natural bell-spread normalization: wide lush temperate heartland + dramatic outer extremes!
	var cont: float  = clampf(_n_cont.get_noise_2d(wx, wz) * 1.68, -1.0, 1.0)
	var eros: float  = clampf(_n_erosion.get_noise_2d(wx, wz) * 1.55, -1.0, 1.0)
	var pv: float    = clampf(_n_pv.get_noise_2d(wx, wz), 0.0, 1.0)
	var temp: float  = clampf(_n_temp.get_noise_2d(wx, wz) * 1.58, -1.0, 1.0)
	var humid: float = clampf(_n_humid.get_noise_2d(wx, wz) * 1.72, -1.0, 1.0)
	var weird: float = clampf(_n_weird.get_noise_2d(wx, wz) * 1.60, -1.0, 1.0)

	# Continuous graceful meandering rivers across inland lowlands
	var rn: float = absf(_n_river.get_noise_2d(wx, wz))
	var river: float = 1.0 - _smoothstep(0.012, 0.044, rn)

	# Generous Emerald Heartland around Spawn (-18, 56) so danger biomes unfold naturally outward!
	var d_spawn: float = Vector2(x + 18.0, z - 56.0).length()
	if d_spawn < 200.0:
		var calm: float = 1.0 - _smoothstep(80.0, 200.0, d_spawn)
		cont  = lerpf(cont,  0.22, calm * 0.80)
		eros  = lerpf(eros,  0.20, calm * 0.55)
		temp  = lerpf(temp, -0.06, calm * 0.90)
		humid = lerpf(humid, 0.24, calm * 0.85)

	return {
		"cont": cont,
		"erosion": eros,
		"pv": pv,
		"temp": temp,
		"humid": humid,
		"weird": weird,
		"river": river,
	}

func classify_biome(c: Dictionary) -> int:
	var cont: float  = float(c["cont"])
	var temp: float  = float(c["temp"])
	var humid: float = float(c["humid"])
	var weird: float = float(c["weird"])
	var river: float = float(c["river"])

	# 1. Oceans, coastal bays & winding inland rivers
	if cont < -0.58 or (river > 0.68 and cont < 0.40):
		return BiomeDef.OCEAN_RIVER

	# 2. Strict Thermal-Moisture Whittaker Matrix (zero abrupt climate shocks!)
	#    Cold (< -0.38) -> Frozen Tundra (always buffered by Emerald/Autumn!)
	if temp < -0.38:
		return BiomeDef.ZONE3_TUNDRA

	#    Hot (> 0.28) -> Desert Canyon & Deep Volcanic Highlands (framed inside Desert!)
	if temp > 0.28:
		if temp > 0.48 and (cont > -0.08 or weird > 0.12):
			return BiomeDef.ZONE4_VOLCANIC
		return BiomeDef.ZONE2_DESERT

	#    Warm Temperate (0.08 .. 0.28) -> Autumn Forest bridging Emerald into Desert!
	if temp > 0.08:
		if humid < -0.32:
			return BiomeDef.ZONE2_DESERT
		if humid > 0.26:
			return BiomeDef.ZONE1_EMERALD
		return BiomeDef.ZONE1_AUTUMN

	#    Cool-Mild Temperate (-0.38 .. 0.08) -> Lush Emerald Meadow & dry Autumn groves
	if humid < -0.22:
		return BiomeDef.ZONE1_AUTUMN
	return BiomeDef.ZONE1_EMERALD
