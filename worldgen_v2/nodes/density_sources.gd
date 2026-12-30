class_name DensitySources
extends RefCounted

# =========================================================================
# WORLDGEN V2 — SOURCE DENSITY NODES
# Constant, CoordY, CoordGradient, Noise2D, Noise3D, Cellular2D, Cellular3D
# Encapsulates FastNoiseLite so the graph engine never couples directly.
# =========================================================================

class ConstantNode extends DensityNode:
	var value: float = 0.0
	func _init(v: float) -> void:
		value = v
	func sample(_x: float, _y: float, _z: float) -> float:
		return value

class CoordYNode extends DensityNode:
	var scale: float = 1.0
	var offset: float = 0.0
	func _init(sc: float = 1.0, off: float = 0.0) -> void:
		scale = sc
		offset = off
	func sample(_x: float, y: float, _z: float) -> float:
		return y * scale + offset

class CoordGradientNode extends DensityNode:
	var from_y: float = 96.0
	var to_y: float = 24.0
	var from_val: float = -1.0
	var to_val: float = 1.0
	func _init(fy: float, ty: float, fv: float, tv: float) -> void:
		from_y = fy; to_y = ty; from_val = fv; to_val = tv
	func sample(_x: float, y: float, _z: float) -> float:
		var denom: float = to_y - from_y
		if absf(denom) < 0.0001:
			return to_val
		var t: float = clampf((y - from_y) / denom, 0.0, 1.0)
		return lerpf(from_val, to_val, t)

class Noise2DNode extends DensityNode:
	var _noise: FastNoiseLite
	var scale: float = 1.0
	func _init(world_seed: int, salt: int, freq: float, octaves: int = 3, ridged: bool = false, sc: float = 1.0) -> void:
		scale = sc
		_noise = FastNoiseLite.new()
		_noise.seed = WorldSeed.hash_int(world_seed, salt, 11, 23, 7)
		_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		_noise.frequency = freq
		_noise.fractal_octaves = octaves
		_noise.fractal_type = FastNoiseLite.FRACTAL_RIDGED if ridged else FastNoiseLite.FRACTAL_FBM
	func sample(x: float, _y: float, z: float) -> float:
		return _noise.get_noise_2d(x, z) * scale

class Noise3DNode extends DensityNode:
	var _noise: FastNoiseLite
	var y_scale: float = 1.0
	var scale: float = 1.0
	func _init(world_seed: int, salt: int, freq: float, octaves: int = 3, ys: float = 1.0, sc: float = 1.0) -> void:
		y_scale = ys
		scale = sc
		_noise = FastNoiseLite.new()
		_noise.seed = WorldSeed.hash_int(world_seed, salt, 31, 47, 13)
		_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		_noise.frequency = freq
		_noise.fractal_octaves = octaves
		_noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	func sample(x: float, y: float, z: float) -> float:
		return _noise.get_noise_3d(x, y * y_scale, z) * scale

class CellularNode extends DensityNode:
	var _noise: FastNoiseLite
	var is_3d: bool = false
	var y_scale: float = 1.0
	func _init(world_seed: int, salt: int, freq: float, use_3d: bool = false, return_distance: bool = true, ys: float = 1.0) -> void:
		is_3d = use_3d
		y_scale = ys
		_noise = FastNoiseLite.new()
		_noise.seed = WorldSeed.hash_int(world_seed, salt, 71, 89, 19)
		_noise.noise_type = FastNoiseLite.TYPE_CELLULAR
		_noise.frequency = freq
		_noise.cellular_distance_function = FastNoiseLite.DISTANCE_EUCLIDEAN
		_noise.cellular_return_type = FastNoiseLite.RETURN_DISTANCE if return_distance else FastNoiseLite.RETURN_CELL_VALUE
	func sample(x: float, y: float, z: float) -> float:
		if is_3d:
			return _noise.get_noise_3d(x, y * y_scale, z)
		return _noise.get_noise_2d(x, z)
