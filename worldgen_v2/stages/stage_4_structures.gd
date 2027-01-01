class_name Stage4Structures
extends RefCounted

# =========================================================================
# WORLDGEN V2 — STAGE 4: 8x8 REGION ANCHORS, HYTALE TREES, RUINS & DUNGEONS
# Zero recursive neighbor chunk loads! Each 8x8-chunk (128x128 block) region
# plans its StructureAnchors deterministically using only BiomeBlender.
# Stage 4 clips matching region anchors strictly to the active 16x16x16 chunk!
# =========================================================================

const REGION_CHUNKS := 8
const REGION_BLOCKS := 128

static func chunk_to_region(c: int) -> int:
	return int(floor(float(c) / float(REGION_CHUNKS)))

static func plan_region_anchors(ctx: WorldGenContext, rx: int, rz: int) -> Array[StructureAnchor]:
	var anchors: Array[StructureAnchor] = []
	var rox: int = rx * REGION_BLOCKS
	var roz: int = rz * REGION_BLOCKS

	# 1) SCENIC HYTALE TREES (Oak, Golden Autumn, Birch, Spruce Pine) on 12-block jittered grid!
	for gz in range(0, REGION_BLOCKS, 12):
		for gx in range(0, REGION_BLOCKS, 12):
			var jx: int = WorldSeed.hash_range_int(ctx.world_seed, rox + gx, 1, roz + gz, 1001, 2, 9)
			var jz: int = WorldSeed.hash_range_int(ctx.world_seed, rox + gx, 2, roz + gz, 1002, 2, 9)
			var wx: int = rox + gx + jx
			var wz: int = roz + gz + jz

			# Keep immediate hero spawn, creature meadow & Surface Minehead portal clear!
			if Vector2(float(wx) + 18.0, float(wz) - 56.0).length() < 12.0:
				continue
			if wx > -32 and wx < -8 and wz > 36 and wz < 58:
				continue
			if Vector2(float(wx) - float(LavaCitadelGenerator.SPAWN_CITADEL_CENTER.x), float(wz) - float(LavaCitadelGenerator.SPAWN_CITADEL_CENTER.z + LavaCitadelGenerator.MINEHEAD_DZ)).length() < 9.5:
				continue

			var roll: float = WorldSeed.hash_float01(ctx.world_seed, wx, 0, wz, 1003)
			if roll > 0.34:
				continue

			var pt: Dictionary = ctx.biome_blender.evaluate_column_point(float(wx) + 0.5, float(wz) + 0.5)
			var sy: int = int(round(float(pt["surface_y"])))
			var bid: int = int(pt["biome_id"])
			if sy <= WorldGenContext.SEA_LEVEL + 1 or sy >= 56:
				continue
			if bid == BiomeDef.ZONE2_DESERT or bid == BiomeDef.ZONE4_VOLCANIC or bid == BiomeDef.OCEAN_RIVER:
				continue

			var tr: float = WorldSeed.hash_float01(ctx.world_seed, wx, sy, wz, 1004)
			var pid: String = "hytale_oak"
			if bid == BiomeDef.ZONE1_AUTUMN:
				pid = "hytale_autumn" if tr < 0.72 else "hytale_oak"
			elif bid == BiomeDef.ZONE3_TUNDRA:
				pid = "hytale_pine"
			else:
				if tr < 0.45:
					pid = "hytale_oak"
				elif tr < 0.68:
					pid = "hytale_autumn"
				elif tr < 0.86:
					pid = "hytale_birch"
				else:
					pid = "hytale_pine"

			anchors.append(StructureAnchor.new(pid, Vector3i(wx, sy, wz), false))

	# 2) ANCIENT WHITE-MARBLE HYTALE RUIN ROTUNDAS & BIOME LANDMARKS (3 per 128x128 region!)
	for ri in range(3):
		var rwx: int = rox + WorldSeed.hash_range_int(ctx.world_seed, rx, ri, rz, 1010, 14, REGION_BLOCKS - 14)
		var rwz: int = roz + WorldSeed.hash_range_int(ctx.world_seed, rx, ri + 7, rz, 1011, 14, REGION_BLOCKS - 14)
		# Keep immediate hero spawn clearing unobstructed
		if Vector2(float(rwx) + 18.0, float(rwz) - 56.0).length() < 16.0:
			continue
		var pt: Dictionary = ctx.biome_blender.evaluate_column_point(float(rwx) + 0.5, float(rwz) + 0.5)
		var sy: int = int(round(float(pt["surface_y"])))
		var bid: int = int(pt["biome_id"])
		if sy > WorldGenContext.SEA_LEVEL + 2 and sy < 52:
			var lpid: String = "hytale_ruin"
			if bid == BiomeDef.ZONE2_DESERT:
				lpid = "desert_arch"
			elif bid == BiomeDef.ZONE3_TUNDRA:
				lpid = "ice_obelisk"
			elif bid == BiomeDef.ZONE4_VOLCANIC:
				lpid = "basalt_gate"
			elif ri == 1:
				lpid = "wayshrine_torii"
			anchors.append(StructureAnchor.new(lpid, Vector3i(rwx, sy - 1, rwz), true))

	# 3) MODULAR 6-ROOM JIGSAW UNDERGROUND DUNGEON (1 per 128x128 region, depth ~ y=10..16!)
	var dgx: int = rox + WorldSeed.hash_range_int(ctx.world_seed, rx, 99, rz, 1020, 28, REGION_BLOCKS - 28)
	var dgz: int = roz + WorldSeed.hash_range_int(ctx.world_seed, rx, 100, rz, 1021, 28, REGION_BLOCKS - 28)
	var dgy: int = WorldSeed.hash_range_int(ctx.world_seed, rx, 101, rz, 1022, 10, 16)
	var dg_rooms: Array[StructureAnchor] = DungeonBuilder.build_jigsaw_dungeon(ctx.world_seed, Vector3i(dgx, dgy, dgz), 6)
	for rm in dg_rooms:
		anchors.append(rm)

	return anchors

static func run(ctx: WorldGenContext, chunk: ChunkData) -> void:
	var cpos: Vector3i = chunk.chunk_pos
	var rx: int = chunk_to_region(cpos.x)
	var rz: int = chunk_to_region(cpos.z)

	# Check current region + immediate neighbor regions if chunk sits near a region edge
	var local_cx: int = posmod(cpos.x, REGION_CHUNKS)
	var local_cz: int = posmod(cpos.z, REGION_CHUNKS)
	var rx_list: Array[int] = [rx]
	var rz_list: Array[int] = [rz]
	if local_cx == 0:
		rx_list.append(rx - 1)
	elif local_cx == REGION_CHUNKS - 1:
		rx_list.append(rx + 1)
	if local_cz == 0:
		rz_list.append(rz - 1)
	elif local_cz == REGION_CHUNKS - 1:
		rz_list.append(rz + 1)

	var cmin := cpos * 16
	var cmax := cmin + Vector3i(15, 15, 15)
	var modified: bool = false

	for rxi in rx_list:
		for rzi in rz_list:
			var anchors: Array[StructureAnchor] = ctx.get_or_build_region_anchors(rxi, rzi)
			for anc in anchors:
				# Trees are rendered via Hytale scalloped leaf-card TreeMeshes in ChunkManager
				# (never blocky Minecraft leaf cubes!), while ruins & Jigsaw dungeons stamp voxels!
				if anc.prefab_id.begins_with("hytale_") and anc.prefab_id != "hytale_ruin":
					continue
				if not anc.intersects_chunk(cpos):
					continue
				var pref := PrefabData.get_prefab(anc.prefab_id)
				if pref == null:
					continue
				var x0: int = maxi(cmin.x, anc.world_min.x)
				var y0: int = maxi(cmin.y, anc.world_min.y)
				var z0: int = maxi(cmin.z, anc.world_min.z)
				var x1: int = mini(cmax.x, anc.world_max.x)
				var y1: int = mini(cmax.y, anc.world_max.y)
				var z1: int = mini(cmax.z, anc.world_max.z)

				for wy in range(y0, y1 + 1):
					var py: int = wy - anc.world_min.y
					var ly: int = wy - cmin.y
					for wz in range(z0, z1 + 1):
						var pz: int = wz - anc.world_min.z
						var lz: int = wz - cmin.z
						for wx in range(x0, x1 + 1):
							var px: int = wx - anc.world_min.x
							var vid: int = pref.get_v(px, py, pz)
							if vid < 0:
								continue
							var lx: int = wx - cmin.x
							if not anc.overwrite_solid:
								var cur: int = chunk.get_voxel(lx, ly, lz)
								if cur != VoxelIds.AIR and not VoxelIds.is_fluid(cur):
									continue
							chunk.set_voxel(lx, ly, lz, vid)
							modified = true

	# 4) GUARANTEED LARGE DEEP LAVA DEMOGU CITADEL & SURFACE MINEHEAD TUNNEL!
	if LavaCitadelGenerator.stamp_chunk(ctx, chunk):
		modified = true

	if modified:
		chunk.compact()
