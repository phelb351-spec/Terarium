class_name Stage2Layers
extends RefCounted

# =========================================================================
# WORLDGEN V2 — STAGE 2: SPACE-AND-DEPTH LAYERS, SLOPE CLIFFS & CAVE COVERS
# Inspired directly by HytaleGenerator's `SpaceAndDepth` & `Striped` nodes:
#   - Steep sky-exposed slopes expose Limestone / Sandstone / Basalt cliffs!
#   - Gentle tops get biome Surface + 1..4 Subsurface layers (Grass/Dirt, Sand/Sandstone, Snow/Ice)
#   - Horizontal noise-warped rock strata (`Striped`: Limestone -> DarkSlate -> Basalt/Obsidian)
#   - Cave floors (air above, solid below) get Lush Moss / Glow Crystals
#   - Cave ceilings (solid above, air below) get hanging DarkSlate stalactites & Glow Crystals!
# =========================================================================

var _n_strata: FastNoiseLite
var _n_ore: FastNoiseLite

func _init(world_seed: int) -> void:
	_n_strata = FastNoiseLite.new()
	_n_strata.seed = WorldSeed.hash_int(world_seed, 701, 23, 41, 5)
	_n_strata.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_n_strata.frequency = 0.032

	_n_ore = FastNoiseLite.new()
	_n_ore.seed = WorldSeed.hash_int(world_seed, 919, 77, 13, 9)
	_n_ore.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_n_ore.frequency = 0.145

func _pick_terraria_ore(world_seed: int, wx: int, wy: int, wz: int, depth: float) -> int:
	# Deterministic 3D vein blobs matching Terraria's 10 Pre-Hardmode starter ores!
	var n: float = _n_ore.get_noise_3d(float(wx), float(wy) * 1.15, float(wz))
	if n < 0.64:
		return 0
	var region_h: float = WorldSeed.hash_float01(world_seed, wx >> 3, wy >> 3, wz >> 3, 888)
	if depth < 10.0:
		if region_h < 0.28: return VoxelIds.ORE_COAL
		if region_h < 0.62: return VoxelIds.ORE_COPPER
		if region_h < 0.85: return VoxelIds.ORE_TIN
		return VoxelIds.ORE_IRON
	elif depth < 22.0:
		if region_h < 0.20: return VoxelIds.ORE_COAL
		if region_h < 0.42: return VoxelIds.ORE_COPPER
		if region_h < 0.60: return VoxelIds.ORE_TIN
		if region_h < 0.82: return VoxelIds.ORE_IRON
		return VoxelIds.ORE_LEAD
	elif depth < 36.0:
		if region_h < 0.26: return VoxelIds.ORE_IRON
		if region_h < 0.48: return VoxelIds.ORE_LEAD
		if region_h < 0.74: return VoxelIds.ORE_SILVER
		return VoxelIds.ORE_TUNGSTEN
	else:
		if region_h < 0.28: return VoxelIds.ORE_GOLD
		if region_h < 0.54: return VoxelIds.ORE_PLATINUM
		if region_h < 0.77: return VoxelIds.ORE_DEMONITE
		return VoxelIds.ORE_CRIMTANE

func run(ctx: WorldGenContext, chunk: ChunkData, col: ColumnCache, caves: Stage1Caves) -> void:
	if chunk.mode == ChunkData.MODE_UNIFORM_EMPTY:
		return

	var ox: int = chunk.chunk_pos.x * 16
	var oy: int = chunk.chunk_pos.y * 16
	var oz: int = chunk.chunk_pos.z * 16

	for lz in range(16):
		var wz: int = oz + lz
		for lx in range(16):
			var wx: int = ox + lx
			var sy: float = col.get_surface_y(lx, lz)
			var bid: int = col.get_biome(lx, lz)
			if bid == BiomeDef.OCEAN_RIVER and sy > float(WorldGenContext.SEA_LEVEL) + 2.5:
				bid = BiomeDef.ZONE1_EMERALD
			var bdef: BiomeDef = BiomeDef.get_def(bid)

			# Estimate local slope from adjacent columns inside ColumnCache
			var h_l: float = col.get_surface_y(maxi(lx - 1, 0), lz)
			var h_r: float = col.get_surface_y(mini(lx + 1, 15), lz)
			var h_n: float = col.get_surface_y(lx, maxi(lz - 1, 0))
			var h_s: float = col.get_surface_y(lx, mini(lz + 1, 15))
			var slope: float = maxf(absf(h_r - h_l), absf(h_s - h_n)) * 0.5
			var steep_cliff: bool = slope > 1.32

			# Scan top-to-bottom within chunk to track SpaceAndDepth cleanly!
			var depth_into_floor: int = 0
			for ly in range(15, -1, -1):
				var wy: int = oy + ly
				var cur: int = chunk.get_voxel(lx, ly, lz)
				if cur == VoxelIds.AIR or VoxelIds.is_fluid(cur):
					depth_into_floor = 0
					continue
				if cur != VoxelIds.LIMESTONE:
					continue

				var above: int
				if ly < 15:
					above = chunk.get_voxel(lx, ly + 1, lz)
				else:
					var ay: float = float(wy + 1)
					var ad_base: float = (sy - ay) * 0.12
					var ag3d: float = ctx.terrain_graph.sample(float(wx), ay, float(wz))
					var aband: float = clampf(1.0 - absf(ay - sy) / 22.0, 0.0, 1.0)
					var aisland: float = clampf((ay - 52.0) / 16.0, 0.0, 1.0) * 0.45
					var ad: float = ad_base + ag3d * (bdef.overhang_strength * aband + aisland)
					above = VoxelIds.LIMESTONE if ad > 0.0 else (VoxelIds.WATER if (wy + 1) <= WorldGenContext.SEA_LEVEL else VoxelIds.AIR)
				var below: int = chunk.get_voxel(lx, ly - 1, lz) if ly > 0 else VoxelIds.LIMESTONE
				var exposed_above: bool = (above == VoxelIds.AIR or VoxelIds.is_fluid(above))
				var exposed_below: bool = (below == VoxelIds.AIR)

				var depth_from_sky: float = sy - float(wy)
				var near_sky: bool = (depth_from_sky < 7.5)

				if exposed_above:
					depth_into_floor = 1
					if near_sky:
						if wy <= WorldGenContext.SEA_LEVEL + 1:
							chunk.set_voxel(lx, ly, lz, VoxelIds.SAND)
						elif steep_cliff:
							var cliff_ore: int = _pick_terraria_ore(ctx.world_seed, wx, wy, wz, maxf(depth_from_sky, 2.0))
							if cliff_ore != 0:
								chunk.set_voxel(lx, ly, lz, cliff_ore)
							else:
								chunk.set_voxel(lx, ly, lz, VoxelIds.MOSS_STONE if bid == BiomeDef.ZONE1_EMERALD else bdef.cliff_block)
						elif wy >= 66 and bid != BiomeDef.ZONE2_DESERT and bid != BiomeDef.ZONE4_VOLCANIC:
							chunk.set_voxel(lx, ly, lz, VoxelIds.SNOW)
						else:
							var surf_ore: int = 0
							if slope > 1.05 and WorldSeed.hash_float01(ctx.world_seed, wx, wy, wz, 733) > 0.94:
								surf_ore = VoxelIds.ORE_COAL if (wy & 1) == 0 else VoxelIds.ORE_COPPER
							chunk.set_voxel(lx, ly, lz, surf_ore if surf_ore != 0 else bdef.surface_block)
					else:
						# CAVE FLOOR COVER! (Lush Moss in Zone 1 & Zone 4 inverted chambers + occasional Glow Crystals!)
						var lush: bool = (bid == BiomeDef.ZONE1_EMERALD) or caves.is_lush_inverted_chamber(float(wx), float(wy), float(wz), depth_from_sky, bid)
						var h_r0: float = WorldSeed.hash_float01(ctx.world_seed, wx, wy, wz, 710)
						if lush:
							if h_r0 > 0.94:
								chunk.set_voxel(lx, ly, lz, VoxelIds.GLOW_CRYSTAL)
							elif h_r0 > 0.25:
								chunk.set_voxel(lx, ly, lz, VoxelIds.LUSH_MOSS)
							else:
								chunk.set_voxel(lx, ly, lz, VoxelIds.DIRT)
						elif h_r0 > 0.96:
							chunk.set_voxel(lx, ly, lz, VoxelIds.GLOW_CRYSTAL)
						else:
							chunk.set_voxel(lx, ly, lz, bdef.deep_block)
				elif depth_into_floor > 0 and depth_into_floor <= bdef.subsurface_depth and near_sky:
					depth_into_floor += 1
					if not steep_cliff:
						chunk.set_voxel(lx, ly, lz, bdef.subsurface_block)
					else:
						chunk.set_voxel(lx, ly, lz, bdef.cliff_block)
				elif exposed_below and not near_sky:
					# CAVE CEILING COVER: hanging stalactites & luminous cave crystals!
					var c_r: float = WorldSeed.hash_float01(ctx.world_seed, wx, wy, wz, 720)
					if c_r > 0.93:
						chunk.set_voxel(lx, ly, lz, VoxelIds.GLOW_CRYSTAL)
						if ly > 0 and chunk.get_voxel(lx, ly - 1, lz) == VoxelIds.AIR and c_r > 0.965:
							chunk.set_voxel(lx, ly - 1, lz, VoxelIds.GLOW_CRYSTAL)
					elif c_r < 0.08 and ly > 1 and chunk.get_voxel(lx, ly - 1, lz) == VoxelIds.AIR:
						chunk.set_voxel(lx, ly - 1, lz, VoxelIds.DARK_SLATE)
				else:
					# DEEP HORIZONTAL STRATIGRAPHY + 10 TERRARIA STARTER ORE VEINS!
					var ore_id: int = _pick_terraria_ore(ctx.world_seed, wx, wy, wz, depth_from_sky)
					if ore_id != 0:
						chunk.set_voxel(lx, ly, lz, ore_id)
						continue
					var strata_y: float = float(wy) + _n_strata.get_noise_2d(float(wx), float(wz)) * 6.0
					if bid == BiomeDef.ZONE4_VOLCANIC:
						var band_v: int = int(floorf(strata_y / 7.0)) & 3
						chunk.set_voxel(lx, ly, lz, VoxelIds.OBSIDIAN if band_v == 0 else VoxelIds.BASALT)
					elif bid == BiomeDef.ZONE2_DESERT and wy > 22:
						chunk.set_voxel(lx, ly, lz, VoxelIds.SANDSTONE)
					else:
						var band: int = int(floorf(strata_y / 8.0)) & 3
						if wy < 14 or band == 1:
							chunk.set_voxel(lx, ly, lz, VoxelIds.DARK_SLATE)
						elif band == 3 and wy < 24:
							chunk.set_voxel(lx, ly, lz, VoxelIds.BASALT)
						else:
							chunk.set_voxel(lx, ly, lz, VoxelIds.LIMESTONE)

	chunk.compact()
