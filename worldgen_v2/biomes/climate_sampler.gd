class_name ClimateSampler
extends RefCounted

# =========================================================================
# WORLDGEN V2 — 5D CONTINUOUS CLIMATE + WEIRDNESS + 3D DEPTH SAMPLER
# 5 low-frequency 2D maps: Continentalness, Erosion, PeaksValleys,
# Temperature, Humidity + Weirdness (rare arches/anomalies) + Depth.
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
	_n_cont = _mk(world_seed, 11, 0.0028, 3, false)
	_n_erosion = _mk(world_seed, 22, 0.0036, 3, false)
	_n_pv = _mk(world_seed, 33, 0.0062, 3, true)
	_n_temp = _mk(world_seed, 44, 0.0024, 2, false)
	_n_humid = _mk(world_seed, 55, 0.0026, 2, false)
	_n_weird = _mk(world_seed, 66, 0.0052, 2, false)
	_n_river = _mk(world_seed, 77, 0.0032, 2, false)
	_n_warp = _mk(world_seed, 88, 0.0060, 2, false)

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
	# Subtle domain warp so biome transitions curve organically (never straight lines!)
	var wx: float = x + _n_warp.get_noise_2d(x, z) * 26.0
	var wz: float = z + _n_warp.get_noise_2d(x + 211.0, z - 173.0) * 26.0

	var cont: float = _n_cont.get_noise_2d(wx, wz)
	var eros: float = _n_erosion.get_noise_2d(wx, wz)
	var pv: float = clampf(_n_pv.get_noise_2d(wx, wz), 0.0, 1.0)
	var temp: float = _n_temp.get_noise_2d(wx, wz)
	var humid: float = _n_humid.get_noise_2d(wx, wz)
	var weird: float = _n_weird.get_noise_2d(wx, wz)

	# Continuous meandering river ribbon carved cleanly through inland lowlands
	var rn: float = absf(_n_river.get_noise_2d(wx, wz))
	var river: float = 1.0 - _smoothstep(0.018, 0.062, rn)

	# Calm starting Hytale Zone 1 Emerald Sanctuary around (-18, 56) so player spawns
	# in a lush terraced emerald meadow with a nearby crystal river & autumn forest!
	var d_spawn: float = Vector2(x + 18.0, z - 56.0).length()
	if d_spawn < 96.0:
		var calm: float = 1.0 - _smoothstep(32.0, 96.0, d_spawn)
		cont = lerpf(cont, 0.16, calm * 0.72)
		eros = lerpf(eros, 0.25, calm * 0.65)
		temp = lerpf(temp, 0.05, calm * 0.85)
		humid = lerpf(humid, 0.28, calm * 0.85)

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
	var cont: float = float(c["cont"])
	var temp: float = float(c["temp"])
	var humid: float = float(c["humid"])
	var weird: float = float(c["weird"])
	var river: float = float(c["river"])

	if cont < -0.34 or (river > 0.62 and cont < 0.34):
		return BiomeDef.OCEAN_RIVER
	if temp > 0.32 and weird > 0.14:
		return BiomeDef.ZONE4_VOLCANIC
	if temp > 0.26 and humid < -0.04:
		return BiomeDef.ZONE2_DESERT
	if temp < -0.26:
		return BiomeDef.ZONE3_TUNDRA
	if humid < -0.10 or (temp > 0.08 and humid < 0.14):
		return BiomeDef.ZONE1_AUTUMN
	return BiomeDef.ZONE1_EMERALD
