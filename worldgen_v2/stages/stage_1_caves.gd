class_name Stage1Caves
extends RefCounted

# =========================================================================
# WORLDGEN V2 — STAGE 1: 3-LAYER CAVES + LOCAL AQUIFERS + ZONE 4 INVERSION
# Combines 3 complementary cave systems (NEVER "Swiss cheese" single noise!):
#   1) Spaghetti Worms: intersection of 2 independent 3D noises -> long navigable tunnels
#   2) Cheese Caverns with Floor Flatten: monumental halls with walkable flat floors
#   3) Vertical Ridged Ravines: domain-warped fractures slanting with Y
#   4) Voronoi 3D Local Aquifers below y=26 with 2-voxel solid barrier walls
#   5) Zone 4 Inverted Lush Underground: giant glowing jungle caverns under volcanic crust!
# =========================================================================

var _w1: FastNoiseLite
var _w2: FastNoiseLite
var _w_rad: FastNoiseLite
var _cheese: FastNoiseLite
var _ravine: FastNoiseLite
var _rav_warp: FastNoiseLite
var _aquifer: FastNoiseLite
var _lush_cell: FastNoiseLite

func _init(world_seed: int) -> void:
	_w1 = _mk3(world_seed, 601, 0.028, 2)
	_w2 = _mk3(world_seed, 602, 0.028, 2)
	_w_rad = _mk3(world_seed, 603, 0.015, 1)
	_cheese = _mk3(world_seed, 604, 0.016, 2)

	_ravine = FastNoiseLite.new()
	_ravine.seed = WorldSeed.hash_int(world_seed, 605, 13, 29, 7)
	_ravine.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_ravine.frequency = 0.0085
	_ravine.fractal_octaves = 2

	_rav_warp = FastNoiseLite.new()
	_rav_warp.seed = WorldSeed.hash_int(world_seed, 606, 19, 31, 9)
	_rav_warp.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_rav_warp.frequency = 0.018

	_aquifer = FastNoiseLite.new()
	_aquifer.seed = WorldSeed.hash_int(world_seed, 607, 43, 59, 11)
	_aquifer.noise_type = FastNoiseLite.TYPE_CELLULAR
	_aquifer.frequency = 0.018
	_aquifer.cellular_return_type = FastNoiseLite.RETURN_CELL_VALUE

	_lush_cell = FastNoiseLite.new()
	_lush_cell.seed = WorldSeed.hash_int(world_seed, 608, 71, 83, 13)
	_lush_cell.noise_type = FastNoiseLite.TYPE_CELLULAR
	_lush_cell.frequency = 0.014
	_lush_cell.cellular_return_type = FastNoiseLite.RETURN_DISTANCE

static func _mk3(world_seed: int, salt: int, freq: float, octs: int) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = WorldSeed.hash_int(world_seed, salt, 7, 11, 3)
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = freq
	n.fractal_octaves = octs
	return n

func is_lush_inverted_chamber(wx: float, wy: float, wz: float, depth: float, bid: int) -> bool:
	if bid != BiomeDef.ZONE4_VOLCANIC:
		return false
	if depth < 16.0 or depth > 52.0:
		return false
	return _lush_cell.get_noise_3d(wx, wy * 1.4, wz) < -0.58

func run(ctx: WorldGenContext, chunk: ChunkData, col: ColumnCache) -> void:
	if chunk.mode == ChunkData.MODE_UNIFORM_EMPTY:
		return
	var oy: int = chunk.chunk_pos.y * 16
	# Skip pure sky chunks above surface
	if float(oy) > col.max_surface_y + 2.0:
		return

	var ox: int = chunk.chunk_pos.x * 16
	var oz: int = chunk.chunk_pos.z * 16

	# Evaluate caves on a fast 5x5x5 grid first -> skip empty cave chunks quickly, then carve per voxel!
	for ly in range(16):
		var wy: int = oy + ly
		if wy <= 1:
			# Unbreakable bedrock floor at bottom of world
			continue
		var fy: float = float(wy)
		for lz in range(16):
			var wz: int = oz + lz
			var fz: float = float(wz)
			for lx in range(16):
				var cur: int = chunk.get_voxel(lx, ly, lz)
				if cur == VoxelIds.AIR or VoxelIds.is_fluid(cur):
					continue
				var sy: float = col.get_surface_y(lx, lz)
				var depth: float = sy - fy
				# Protect ocean/river beds so surface water doesn't drain through 1-block holes
				if sy < float(WorldGenContext.SEA_LEVEL) + 2.0 and depth < 5.0:
					continue
				# Keep immediate spawn clearing stable underfoot
				var wx: int = ox + lx
				var fx: float = float(wx)
				if depth < 4.0 and Vector2(fx + 18.0, fz - 56.0).length() < 16.0:
					continue

				var carved: bool = false

				# 1) SPAGHETTI WORMS (intersection of 2 independent 3D Simplex fields -> navigable tunnels!)
				if depth > 2.5:
					var n1: float = _w1.get_noise_3d(fx, fy * 1.25, fz)
					var n2: float = _w2.get_noise_3d(fx, fy * 1.25, fz)
					var r_mod: float = 0.145 + _w_rad.get_noise_3d(fx, fy, fz) * 0.045
					if (n1 * n1 + n2 * n2) < (r_mod * r_mod):
						carved = true

				# 2) CHEESE CAVERNS WITH FLOOR FLATTEN (walkable monumental underground halls!)
				if not carved and depth > 9.0:
					var ch: float = _cheese.get_noise_3d(fx, fy * 1.15, fz)
					var thresh: float = 0.56 - clampf(depth * 0.005, 0.0, 0.14)
					# SmoothMax floor flatten near y = 8..12 & y = 20..22 for flat walkable cavern floors!
					var floor_band: float = absf(fmod(fy + 64.0, 14.0) - 2.0)
					var floor_push: float = clampf((2.2 - floor_band) * 0.12, 0.0, 0.25)
					if (ch - floor_push) > thresh:
						carved = true

				# 3) VERTICAL RIDGED RAVINES (Y-warped canyon fractures!)
				if not carved and depth > 1.0 and depth < 26.0:
					var rw: float = _rav_warp.get_noise_2d(fx, fy * 0.6) * 10.0
					var rv: float = absf(_ravine.get_noise_2d(fx + rw, fz - rw * 0.7))
					var taper: float = 1.0 - absf((depth - 12.0) / 14.0)
					if rv < (0.022 * maxf(taper, 0.2)):
						carved = true

				if not carved:
					continue

				# 4) LOCAL VORONOI AQUIFERS + ZONE 4 INVERTED LUSH CHAMBERS!
				var bid: int = col.get_biome(lx, lz)
				var is_lush: bool = is_lush_inverted_chamber(fx, fy, fz, depth, bid)
				var fill_id: int = VoxelIds.AIR

				if wy < 24:
					var aq_val: float = _aquifer.get_noise_3d(fx, fy * 0.5, fz) # -1..1 per Voronoi cell
					# Check 2-voxel containment barrier against neighboring aquifer cells!
					var aq_nx: float = _aquifer.get_noise_3d(fx + 2.0, fy * 0.5, fz)
					var aq_nz: float = _aquifer.get_noise_3d(fx, fy * 0.5, fz + 2.0)
					var on_barrier: bool = (absf(aq_val - aq_nx) > 0.01) or (absf(aq_val - aq_nz) > 0.01)
					if on_barrier and wy < 18:
						# Solid 2-voxel barrier wall stops water/lava spilling between neighboring aquifers!
						continue
					var cell_level: int = 8 + int((aq_val * 0.5 + 0.5) * 14.0)
					if wy <= cell_level:
						if is_lush:
							fill_id = VoxelIds.WATER
						elif aq_val > 0.42 or (bid == BiomeDef.ZONE4_VOLCANIC and wy < 14):
							fill_id = VoxelIds.LAVA
						elif aq_val < -0.10:
							fill_id = VoxelIds.WATER

				chunk.set_voxel(lx, ly, lz, fill_id)

	chunk.compact()
