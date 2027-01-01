class_name Stage0Terrain
extends RefCounted

# =========================================================================
# WORLDGEN V2 — STAGE 0: 3D DENSITY TERRAIN (5x5x5 -> 16x16x16 UPSAMPLING!)
# Evaluates the JSON 3D Density Node Graph ONLY on the 5x5x5 coarse grid
# (stride = 4, 125 evaluations = ~32x faster!) and fills 16x16x16 voxels
# via trilinear interpolation. Supports true 3D overhangs, natural stone
# arches, steep terraced bluffs & sky-floating islands!
# =========================================================================

const GRID_N := 5
const STRIDE := 4

static func run(ctx: WorldGenContext, chunk: ChunkData, col: ColumnCache) -> void:
	var cy: int = chunk.chunk_pos.y
	var oy: int = cy * 16

	# Instant microsecond rejection for pure-air sky chunks!
	if col.is_definitely_air_chunk(cy) and oy > WorldGenContext.SEA_LEVEL:
		chunk.fill_uniform(VoxelIds.AIR)
		return

	# Deep underground chunks far below min surface start uniform solid stone (Stage 1 carves caves!)
	if float(oy + 16) < (col.min_surface_y - 14.0):
		chunk.fill_uniform(VoxelIds.LIMESTONE)
		return

	var ox: int = chunk.chunk_pos.x * 16
	var oz: int = chunk.chunk_pos.z * 16

	# Sample 5x5x5 coarse 3D density grid (125 total graph evaluations!)
	var g := PackedFloat32Array()
	g.resize(GRID_N * GRID_N * GRID_N)
	var all_solid: bool = true
	var all_air: bool = true

	for gy in range(GRID_N):
		var wy: float = float(oy + gy * STRIDE)
		for gz in range(GRID_N):
			var lz_off: int = gz * STRIDE
			var wz: float = float(oz + lz_off)
			for gx in range(GRID_N):
				var lx_off: int = gx * STRIDE
				var wx: float = float(ox + lx_off)
				var sy: float
				var bdef: BiomeDef
				if lx_off < 16 and lz_off < 16:
					sy = col.get_surface_y(lx_off, lz_off)
					bdef = BiomeDef.get_def(col.get_biome(lx_off, lz_off))
				else:
					var ncx: int = chunk.chunk_pos.x + (1 if lx_off >= 16 else 0)
					var ncz: int = chunk.chunk_pos.z + (1 if lz_off >= 16 else 0)
					var nlx: int = lx_off & 15
					var nlz: int = lz_off & 15
					var ncol: ColumnCache = ctx.get_or_build_column(ncx, ncz)
					sy = ncol.get_surface_y(nlx, nlz)
					bdef = BiomeDef.get_def(ncol.get_biome(nlx, nlz))

				# Base vertical signed distance + 3D JSON graph overhangs/arches/floating islands!
				var base_d: float = (sy - wy) * 0.12
				var g3d: float = ctx.terrain_graph.sample(wx, wy, wz)
				# Scale 3D overhang amplitude near cliffs/highlands while keeping spawn meadows smooth
				var band_weight: float = clampf(1.0 - absf(wy - sy) / 22.0, 0.0, 1.0)
				var island_boost: float = clampf((wy - 52.0) / 16.0, 0.0, 1.0) * 0.45
				var d: float = base_d + g3d * (bdef.overhang_strength * band_weight + island_boost)

				var gi: int = gx + gz * GRID_N + gy * (GRID_N * GRID_N)
				g[gi] = d
				if d > 0.0:
					all_air = false
				else:
					all_solid = false

	if all_solid:
		chunk.fill_uniform(VoxelIds.LIMESTONE)
		return
	if all_air and oy > WorldGenContext.SEA_LEVEL:
		chunk.fill_uniform(VoxelIds.AIR)
		return

	# Fast trilinear upsampling from 5x5x5 coarse grid -> 16x16x16 voxels!
	var inv_s: float = 1.0 / float(STRIDE)
	for cz_c in range(4):
		var z0: int = cz_c * STRIDE
		for cy_c in range(4):
			var y0: int = cy_c * STRIDE
			for cx_c in range(4):
				var x0: int = cx_c * STRIDE
				var i000: int = cx_c + cz_c * GRID_N + cy_c * 25
				var d000: float = g[i000]
				var d100: float = g[i000 + 1]
				var d001: float = g[i000 + GRID_N]
				var d101: float = g[i000 + GRID_N + 1]
				var d010: float = g[i000 + 25]
				var d110: float = g[i000 + 26]
				var d011: float = g[i000 + 25 + GRID_N]
				var d111: float = g[i000 + 26 + GRID_N]

				for dy in range(STRIDE):
					var ty: float = float(dy) * inv_s
					var wy_i: int = oy + y0 + dy
					var ly: int = y0 + dy
					for dz in range(STRIDE):
						var tz: float = float(dz) * inv_s
						var lz: int = z0 + dz
						var a0: float = lerpf(lerpf(d000, d010, ty), lerpf(d001, d011, ty), tz)
						var a1: float = lerpf(lerpf(d100, d110, ty), lerpf(d101, d111, ty), tz)
						for dx in range(STRIDE):
							var tx: float = float(dx) * inv_s
							var val: float = lerpf(a0, a1, tx)
							var lx: int = x0 + dx
							if val > 0.0:
								chunk.set_voxel(lx, ly, lz, VoxelIds.LIMESTONE)
							elif wy_i <= WorldGenContext.SEA_LEVEL:
								chunk.set_voxel(lx, ly, lz, VoxelIds.WATER)

	chunk.compact()
