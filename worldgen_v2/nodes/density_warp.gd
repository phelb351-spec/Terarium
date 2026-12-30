class_name DensityWarp
extends DensityNode

# =========================================================================
# WORLDGEN V2 — DOMAIN WARP NODE (VectorProvider-driven 2D/3D Coordinate Warp)
# Distorts (x, y, z) using 2 or 3 independent Simplex noises before sampling
# the child node, eliminating grid/artificial noise artifacts and producing
# organic Hytale cliffs, overhanging arches and winding gorges.
# =========================================================================

var source: DensityNode
var strength: float = 14.0
var warp_y: bool = false
var _nx: FastNoiseLite
var _ny: FastNoiseLite
var _nz: FastNoiseLite

func _init(src: DensityNode, world_seed: int, salt: int, freq: float = 0.012, str_val: float = 14.0, include_y: bool = false) -> void:
	source = src
	strength = str_val
	warp_y = include_y

	_nx = FastNoiseLite.new()
	_nx.seed = WorldSeed.hash_int(world_seed, salt, 101, 202, 1)
	_nx.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_nx.frequency = freq
	_nx.fractal_octaves = 2

	_nz = FastNoiseLite.new()
	_nz.seed = WorldSeed.hash_int(world_seed, salt, 303, 404, 2)
	_nz.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_nz.frequency = freq
	_nz.fractal_octaves = 2

	if warp_y:
		_ny = FastNoiseLite.new()
		_ny.seed = WorldSeed.hash_int(world_seed, salt, 505, 606, 3)
		_ny.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		_ny.frequency = freq
		_ny.fractal_octaves = 2

func sample(x: float, y: float, z: float) -> float:
	var dx: float = _nx.get_noise_3d(x, y * 0.5, z) * strength
	var dz: float = _nz.get_noise_3d(x, y * 0.5, z) * strength
	var dy: float = (_ny.get_noise_3d(x, y * 0.5, z) * strength * 0.5) if warp_y else 0.0
	return source.sample(x + dx, y + dy, z + dz)
