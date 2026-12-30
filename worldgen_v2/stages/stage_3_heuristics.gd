class_name Stage3Heuristics
extends RefCounted

# =========================================================================
# WORLDGEN V2 — STAGE 3: ENVIRONMENTAL HEURISTICS (Scanner + Pattern!)
# Declarative terrain-reading rules inspired by HytaleGenerator:
#   1) CAVE-INDICATOR ASH TREE: scans underground beneath firm grass; if >= 4
#      vertical blocks of cave air exist 6..18 blocks below, grows a glowing
#      magical blue-violet Ash Tree signaling the hidden cavern to explorers!
#   2) RIVER LOG BRIDGE: on riverbanks next to WATER, casts cardinal rays
#      3..7 blocks searching for an opposite solid shore at the same height,
#      spanning a fallen Oak Log bridge across the river!
# =========================================================================

static func run(ctx: WorldGenContext, chunk: ChunkData, col: ColumnCache, caves: Stage1Caves) -> void:
	if chunk.mode == ChunkData.MODE_UNIFORM_EMPTY or chunk.mode == ChunkData.MODE_UNIFORM_SOLID:
		return

	var ox: int = chunk.chunk_pos.x * 16
	var oy: int = chunk.chunk_pos.y * 16
	var oz: int = chunk.chunk_pos.z * 16

	# Only run surface heuristics on chunks intersecting surface height
	if float(oy) > col.max_surface_y + 4.0 or float(oy + 16) < col.min_surface_y - 4.0:
		return

	# --- HEURISTIC 1: RIVER LOG BRIDGES (Scanner ray 3..7 blocks across WATER!) ---
	if oy <= WorldGenContext.SEA_LEVEL + 2 and (oy + 16) >= WorldGenContext.SEA_LEVEL:
		var ly_w: int = WorldGenContext.SEA_LEVEL - oy
		if ly_w >= 1 and ly_w < 15:
			for lz in range(2, 14, 3):
				for lx in range(2, 14, 3):
					var b_here: int = chunk.get_voxel(lx, ly_w, lz)
					if not VoxelIds.is_solid(b_here):
						continue
					if WorldSeed.hash_float01(ctx.world_seed, ox + lx, oy + ly_w, oz + lz, 801) > 0.25:
						continue
					# Try cardinal +X and +Z rays across water (3..7 blocks)
					for dir in [Vector2i(1, 0), Vector2i(0, 1)]:
						var span: int = _scan_water_gap(chunk, lx, ly_w, lz, dir.x, dir.y)
						if span >= 3 and span <= 7:
							for step in range(1, span):
								chunk.set_voxel(lx + dir.x * step, ly_w, lz + dir.y * step, VoxelIds.OAK_LOG)
							break

	# --- HEURISTIC 2: CAVE-INDICATOR ASH TREE (underground cave air scanner!) ---
	for lz in range(3, 13, 5):
		for lx in range(3, 13, 5):
			var wx: int = ox + lx
			var wz: int = oz + lz
			var sy: int = int(round(col.get_surface_y(lx, lz)))
			var ly: int = sy - oy
			if ly < 1 or ly > 8:
				continue
			var surf: int = chunk.get_voxel(lx, ly, lz)
			if surf != VoxelIds.EMERALD_GRASS and surf != VoxelIds.AUTUMN_GRASS:
				continue
			if chunk.get_voxel(lx, ly + 1, lz) != VoxelIds.AIR:
				continue
			if WorldSeed.hash_float01(ctx.world_seed, wx, sy, wz, 815) > 0.14:
				continue

			# Scanner: check if >= 4 vertical blocks of cave air exist between sy-6 and sy-18!
			var air_run: int = 0
			var max_run: int = 0
			for d in range(6, 19):
				var test_y: float = float(sy - d)
				var n1: float = caves._w1.get_noise_3d(float(wx), test_y * 1.25, float(wz))
				var n2: float = caves._w2.get_noise_3d(float(wx), test_y * 1.25, float(wz))
				var ch: float = caves._cheese.get_noise_3d(float(wx), test_y * 1.15, float(wz))
				if (n1 * n1 + n2 * n2) < 0.025 or ch > 0.48:
					air_run += 1
					if air_run > max_run:
						max_run = air_run
				else:
					air_run = 0

			if max_run >= 4:
				_place_ash_cave_marker_tree(chunk, lx, ly + 1, lz)
				return

static func _scan_water_gap(chunk: ChunkData, lx: int, ly: int, lz: int, dx: int, dz: int) -> int:
	var saw_water: bool = false
	for step in range(1, 8):
		var nx: int = lx + dx * step
		var nz: int = lz + dz * step
		if nx < 0 or nx >= 16 or nz < 0 or nz >= 16:
			return 0
		var v: int = chunk.get_voxel(nx, ly, nz)
		if v == VoxelIds.WATER:
			saw_water = true
		elif VoxelIds.is_solid(v):
			return step if saw_water else 0
		else:
			return 0
	return 0

static func _place_ash_cave_marker_tree(chunk: ChunkData, cx: int, base_y: int, cz: int) -> void:
	# Place glowing crystal root beacon in the voxel grid; ChunkManager detects this
	# heuristic marker and renders the sculpted Hytale Ash Tree (thick pale roots, branches & lavender leaf cards)!
	if base_y < 16:
		chunk.set_voxel(cx, base_y, cz, VoxelIds.GLOW_CRYSTAL)
