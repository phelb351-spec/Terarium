class_name LavaCitadelGenerator
extends RefCounted

# =========================================================================
# WORLDGEN V2 — GUARANTEED DEEP LAVA DEMOGU CITADEL & SURFACE MINEHEAD!
# - Deterministic, thread-safe per-chunk analytical voxel stamper (O(1) skip
#   for chunks outside Citadel/Minehead bounds -> zero surface gen slowdown!)
# - Guaranteed large fortress (~54 x 15 x 54 blocks, y = 5..19) anchored in
#   the spawn region (-48, 6, 48) + repeating every 2x2 super-region!
# - Discoverable Surface Minehead at (-48, sy, 82) with a wide sloping 1:1
#   timber-framed 3D Minecart Descent Tunnel straight into the Citadel Gate!
# - Rich diagonal ORE_DEMOGU crystal veins embedded inside ruined masonry,
#   boiling LAVA moats, MAGMA_STONE ledges, CITADEL_PILLAR vaults, and a
#   curated (non-flooded!) Blueprint of rooms, mobs, pots, chests & rails!
# =========================================================================

const SPAWN_CITADEL_CENTER := Vector3i(-48, 6, 48)
const HALF_X := 27
const HALF_Z := 27
const FLOOR_Y := 8   # Main Citadel walkways/bridges sit on y=8 (player feet at y=9!)
const LAVA_Y := 6    # Boiling lava moat at y=5..6
const CEIL_Y := 19   # Vaulted obsidian/Demogu ceiling at y=18..19
const MINEHEAD_DZ := 48 # Surface entrance 48m south of Citadel center (+Z) -> clean ~45 deg ramp down to dz=+22!
const TUNNEL_END_DZ := 22

static func get_region_citadel_center(ctx: WorldGenContext, rx: int, rz: int) -> Dictionary:
	# Spawn region (-1, 0) ALWAYS hosts the primary discoverable Citadel near (-48, 6, 48)!
	if rx == -1 and rz == 0:
		var c := SPAWN_CITADEL_CENTER
		var sy := _sample_surface_y_int(ctx, c.x, c.z + MINEHEAD_DZ)
		return {"valid": true, "center": c, "minehead_y": clampi(sy, 33, 44)}
	# Infinite world: 1 guaranteed Citadel per 2x2 super-region (excluding immediate (0,0) ocean/border)
	if posmod(rx, 2) == 0 and posmod(rz, 2) == 0 and not (rx == 0 and rz == 0):
		var rox := rx * Stage4Structures.REGION_BLOCKS
		var roz := rz * Stage4Structures.REGION_BLOCKS
		var cx := rox + 64
		var cz := roz + 46
		var sy := _sample_surface_y_int(ctx, cx, cz + MINEHEAD_DZ)
		return {"valid": true, "center": Vector3i(cx, 6, cz), "minehead_y": clampi(sy, 33, 46)}
	return {"valid": false}

static func _sample_surface_y_int(ctx: WorldGenContext, wx: int, wz: int) -> int:
	if ctx == null or ctx.biome_blender == null:
		return 36
	var pt: Dictionary = ctx.biome_blender.evaluate_column_point(float(wx) + 0.5, float(wz) + 0.5)
	return int(round(float(pt["surface_y"])))

static func is_inside_spawn_citadel(pos: Vector3) -> bool:
	var c := SPAWN_CITADEL_CENTER
	return pos.y <= float(CEIL_Y + 2) and absf(pos.x - float(c.x)) <= float(HALF_X + 2) and absf(pos.z - float(c.z)) <= float(HALF_Z + 2)

static func get_spawn_citadel_blueprint(ctx: WorldGenContext) -> Dictionary:
	var c := SPAWN_CITADEL_CENTER
	var cx := float(c.x) + 0.5
	var cz := float(c.z) + 0.5
	var fy := float(FLOOR_Y + 1) # Standing floor Y = 9.0!
	var mh_z := c.z + MINEHEAD_DZ
	var sy := clampi(_sample_surface_y_int(ctx, c.x, mh_z), 33, 44)

	# Continuous 3D Terraria Minecart Track:
	# Surface Minehead -> Sloping Timber Tunnel (dz=+48 -> dz=+22) -> North Gatehouse -> Grand Lava Viaduct
	# -> West Ruined Ore Gallery Loop -> South Inner Sanctum Overlook!
	var rail_pts: Array[Vector3] = []
	rail_pts.append(Vector3(cx, float(sy + 1), float(mh_z + 5) + 0.5))
	rail_pts.append(Vector3(cx, float(sy + 1), float(mh_z) + 0.5))
	rail_pts.append(Vector3(cx, fy, float(c.z + TUNNEL_END_DZ) + 0.5))
	# Through Gatehouse straight onto the Central Grand Lava Viaduct!
	rail_pts.append(Vector3(cx, fy, cz + 14.0))
	rail_pts.append(Vector3(cx, fy, cz))
	# Smooth scenic swing West through the Ruined Demogu Ore Gallery!
	rail_pts.append(Vector3(cx - 16.0, fy, cz))
	rail_pts.append(Vector3(cx - 16.0, fy, cz - 11.0))
	# Curve back East along the Inner Sanctum overlook bridge!
	rail_pts.append(Vector3(cx, fy, cz - 11.0))
	rail_pts.append(Vector3(cx + 14.0, fy, cz - 11.0))

	# Curated Room-by-Room Ecological Encounters (ONLY 8 Citadel mobs — ZERO flooding!)
	var mobs: Array[Dictionary] = [
		{"type": "demogu_sentry",    "pos": Vector3(cx + 2.5,  fy, cz + 16.5), "phase": 0.2}, # North Gatehouse Guard
		{"type": "demogu_skulker",   "pos": Vector3(cx - 2.2,  fy, cz + 2.8),  "phase": 1.1}, # Central Viaduct Skirmisher
		{"type": "demogu_skulker",   "pos": Vector3(cx - 18.5, fy, cz + 5.5),  "phase": 2.0}, # West Ore Gallery Lookout
		{"type": "demogu_sentry",    "pos": Vector3(cx - 19.0, fy, cz - 7.5),  "phase": 2.9}, # West Ore Gallery Warden
		{"type": "demogu_screecher", "pos": Vector3(cx + 18.0, fy + 4.2, cz),  "phase": 0.7}, # East High Vault Ceiling Bat (sound-reactive!)
		{"type": "cave_spider",      "pos": Vector3(cx + 19.5, fy, cz + 8.5),  "phase": 1.8}, # East Dark Alcove Cave Spider
		{"type": "demogu_sentry",    "pos": Vector3(cx - 4.5,  fy + 1.0, cz - 17.5), "phase": 3.5}, # Inner Sanctum Honor Guard
		{"type": "demogu_skulker",   "pos": Vector3(cx + 4.5,  fy + 1.0, cz - 18.0), "phase": 4.2}, # Inner Sanctum Ritualist
	]

	# High-Reward Ornate Citadel Treasure Chests (4 curated spots!)
	var chests: Array[Dictionary] = [
		{"kind": "citadel_chest", "pos": Vector3(cx - 22.0, fy, cz + 10.0),       "rot_y": PI * 0.5},  # West Ore Gallery North Alcove
		{"kind": "citadel_chest", "pos": Vector3(cx + 21.5, fy, cz - 8.5),        "rot_y": -PI * 0.5}, # East High Vault Alcove
		{"kind": "citadel_chest", "pos": Vector3(cx - 3.0,  fy + 2.0, cz - 21.0), "rot_y": 0.0},       # Inner Sanctum Dais West
		{"kind": "citadel_chest", "pos": Vector3(cx + 3.0,  fy + 2.0, cz - 21.0), "rot_y": 0.0},       # Inner Sanctum Dais East
		{"kind": "ruin_chest",    "pos": Vector3(cx + 3.2,  float(sy + 1), float(mh_z + 2) + 0.5), "rot_y": -PI * 0.5}, # Surface Minehead Supply Chest!
	]

	# Breakable Terraria Pots tucked cleanly beside pillars, bridge piers & sanctum corners!
	var pots: Array[Dictionary] = [
		{"kind": "demogu_pot", "pos": Vector3(cx - 5.5,  fy, cz + 19.5)},
		{"kind": "demogu_pot", "pos": Vector3(cx - 4.4,  fy, cz + 20.1)},
		{"kind": "demogu_pot", "pos": Vector3(cx + 5.5,  fy, cz + 19.5)},
		{"kind": "demogu_pot", "pos": Vector3(cx - 4.2,  fy, cz + 4.2)},
		{"kind": "demogu_pot", "pos": Vector3(cx + 4.2,  fy, cz + 4.2)},
		{"kind": "demogu_pot", "pos": Vector3(cx - 4.2,  fy, cz - 4.2)},
		{"kind": "demogu_pot", "pos": Vector3(cx + 4.2,  fy, cz - 4.2)},
		{"kind": "demogu_pot", "pos": Vector3(cx - 21.5, fy, cz + 2.5)},
		{"kind": "demogu_pot", "pos": Vector3(cx - 21.5, fy, cz - 2.5)},
		{"kind": "demogu_pot", "pos": Vector3(cx - 14.0, fy, cz - 12.0)},
		{"kind": "demogu_pot", "pos": Vector3(cx + 15.0, fy, cz + 4.0)},
		{"kind": "demogu_pot", "pos": Vector3(cx + 21.0, fy, cz - 1.5)},
		{"kind": "demogu_pot", "pos": Vector3(cx - 7.5,  fy + 1.0, cz - 18.5)},
		{"kind": "demogu_pot", "pos": Vector3(cx + 7.5,  fy + 1.0, cz - 18.5)},
		{"kind": "demogu_pot", "pos": Vector3(cx - 5.2,  fy + 2.0, cz - 21.4)},
		{"kind": "demogu_pot", "pos": Vector3(cx + 5.2,  fy + 2.0, cz - 21.4)},
		# Surface Minehead Terracotta Pots!
		{"kind": "clay_pot", "pos": Vector3(cx - 2.8, float(sy + 1), float(mh_z + 2) + 0.5)},
		{"kind": "clay_pot", "pos": Vector3(cx - 3.6, float(sy + 1), float(mh_z + 3) + 0.5)},
	]

	# Atmospheric Citadel Demogu Torches + Strategic Warm Lava Glow Lights (shadow-free!)
	var torches: Array[Vector3] = [
		Vector3(cx - 3.2, float(sy + 1), float(mh_z + 4) + 0.5),
		Vector3(cx + 3.2, float(sy + 1), float(mh_z + 4) + 0.5),
		Vector3(cx - 4.5, fy, cz + 14.5),
		Vector3(cx + 4.5, fy, cz + 14.5),
		Vector3(cx - 14.5, fy, cz + 3.5),
		Vector3(cx + 14.5, fy, cz + 3.5),
		Vector3(cx - 6.0, fy + 2.0, cz - 19.5),
		Vector3(cx + 6.0, fy + 2.0, cz - 19.5),
	]

	var lava_lights: Array[Vector3] = [
		Vector3(cx, fy + 2.6, cz + 8.0),
		Vector3(cx, fy + 2.8, cz - 2.0),
		Vector3(cx - 16.5, fy + 2.8, cz),
		Vector3(cx + 16.5, fy + 3.6, cz),
		Vector3(cx, fy + 3.8, cz - 18.0),
	]

	return {
		"center": Vector3(cx, fy, cz),
		"minehead_pos": Vector3(cx, float(sy + 1), float(mh_z + 4) + 0.5),
		"rail_points": rail_pts,
		"mobs": mobs,
		"chests": chests,
		"pots": pots,
		"torches": torches,
		"lava_lights": lava_lights,
	}

static func stamp_chunk(ctx: WorldGenContext, chunk: ChunkData) -> bool:
	var cpos: Vector3i = chunk.chunk_pos
	var cmin := cpos * 16
	var cmax := cmin + Vector3i(15, 15, 15)

	# Check primary region + immediate neighbors so Citadel/Minehead crossing region edges never clips!
	var rx := Stage4Structures.chunk_to_region(cpos.x)
	var rz := Stage4Structures.chunk_to_region(cpos.z)
	var modified := false

	for rxi in [rx - 1, rx, rx + 1]:
		for rzi in [rz - 1, rz, rz + 1]:
			var info := get_region_citadel_center(ctx, rxi, rzi)
			if not bool(info.get("valid", false)):
				continue
			var center: Vector3i = info["center"]
			var mh_y: int = int(info["minehead_y"])

			# Fast AABB rejection for Citadel + Minehead + Sloping Tunnel combined!
			var bx0 := center.x - HALF_X
			var bx1 := center.x + HALF_X
			var by0 := 4
			var by1 := mh_y + 8
			var bz0 := center.z - HALF_Z
			var bz1 := center.z + MINEHEAD_DZ + 8
			if cmax.x < bx0 or cmin.x > bx1 or cmax.y < by0 or cmin.y > by1 or cmax.z < bz0 or cmin.z > bz1:
				continue

			# 1. Stamp Citadel Main Underground Fortress (y = 4..19)
			if cmin.y <= CEIL_Y and cmax.y >= 4 and cmin.z <= center.z + HALF_Z and cmax.z >= center.z - HALF_Z:
				if _stamp_citadel_body(ctx.world_seed, chunk, cmin, cmax, center):
					modified = true

			# 2. Stamp Sloping Minecart Descent Tunnel + Discoverable Surface Minehead Portal!
			if cmax.x >= center.x - 5 and cmin.x <= center.x + 5 and cmax.z >= center.z + 14 and cmin.z <= center.z + MINEHEAD_DZ + 7:
				if _stamp_minehead_and_tunnel(chunk, cmin, cmax, center, mh_y):
					modified = true

	return modified

static func _stamp_citadel_body(wseed: int, chunk: ChunkData, cmin: Vector3i, cmax: Vector3i, c: Vector3i) -> bool:
	var x0 := maxi(cmin.x, c.x - HALF_X)
	var x1 := mini(cmax.x, c.x + HALF_X)
	var y0 := maxi(cmin.y, 4)
	var y1 := mini(cmax.y, CEIL_Y)
	var z0 := maxi(cmin.z, c.z - HALF_Z)
	var z1 := mini(cmax.z, c.z + HALF_Z)
	if x0 > x1 or y0 > y1 or z0 > z1:
		return false

	var mod := false
	for wy in range(y0, y1 + 1):
		var ly := wy - cmin.y
		for wz in range(z0, z1 + 1):
			var lz := wz - cmin.z
			var dz := wz - c.z
			var adz := absi(dz)
			for wx in range(x0, x1 + 1):
				var lx := wx - cmin.x
				var dx := wx - c.x
				var adx := absi(dx)
				var vid := _eval_citadel_voxel(wseed, dx, wy, dz, adx, adz)
				if vid >= 0:
					chunk.set_voxel(lx, ly, lz, vid)
					mod = true
	return mod

static func _eval_citadel_voxel(wseed: int, dx: int, wy: int, dz: int, adx: int, adz: int) -> int:
	# Bedrock seal under lava reservoir
	if wy == 4:
		return VoxelIds.OBSIDIAN

	# Outer fortress perimeter walls (thick carved Demogu masonry + embedded ORE_DEMOGU diagonal veins!)
	var on_outer := (adx >= HALF_X - 1 or adz >= HALF_Z - 1)
	if on_outer:
		# Leave clean doorway opening at North Minecart Entry (dx in -2..2, dz == +HALF_Z-1..+HALF_Z, wy in 9..13)
		if dz >= HALF_Z - 2 and adx <= 2 and wy >= FLOOR_Y + 1 and wy <= FLOOR_Y + 5:
			return VoxelIds.AIR
		if wy == CEIL_Y:
			return VoxelIds.OBSIDIAN
		if (adx == HALF_X - 1 or adz == HALF_Z - 1) and ((dx + dz) % 6 == 0) and wy >= 6 and wy <= 17:
			return VoxelIds.CITADEL_PILLAR
		# Diagonal glowing ORE_DEMOGU veins streaking across ruined outer Citadel walls!
		if wy >= 8 and wy <= 14:
			var diag_h := WorldSeed.hash_float01(wseed, (dx + wy) >> 1, wy >> 1, (dz - wy) >> 1, 771)
			if diag_h > 0.87:
				return VoxelIds.ORE_DEMOGU
		if wy <= 7:
			return VoxelIds.MAGMA_STONE if ((dx + dz) & 3) == 0 else VoxelIds.OBSIDIAN
		return VoxelIds.DEMOGU_WALL if ((wy + dx + dz) & 1) == 0 else VoxelIds.DEMOGU_BRICK

	# Vaulted ceiling (y = 18..19) with hanging obsidian stalactites & occasional glowing ceiling Demogu veins!
	if wy == CEIL_Y:
		return VoxelIds.OBSIDIAN
	if wy == CEIL_Y - 1:
		# Keep East High Vault extra tall (open air at y=18!) for the flying Screecher!
		if dx >= 12 and dx <= 23 and adz <= 13:
			if ((dx + dz) % 7 == 0) and WorldSeed.hash_float01(wseed, dx, wy, dz, 775) > 0.72:
				return VoxelIds.ORE_DEMOGU
			return VoxelIds.AIR
		# Ribbed ceiling arches every 6 blocks
		if (adx % 6 == 0) or (adz % 6 == 0):
			return VoxelIds.DEMOGU_BRICK
		if WorldSeed.hash_float01(wseed, dx, wy, dz, 776) > 0.94:
			return VoxelIds.ORE_DEMOGU
		return VoxelIds.DEMOGU_WALL if ((dx + dz) & 2) == 0 else VoxelIds.BASALT

	# 1. NORTH GATEHOUSE & ARRIVAL STATION (dx in -9..+9, dz in +13..+25)
	if dz >= 13 and adx <= 9:
		if wy <= FLOOR_Y:
			if adx == 9 or (dz == 13 and adx >= 5):
				return VoxelIds.MAGMA_STONE if wy == FLOOR_Y else VoxelIds.OBSIDIAN
			if wy == FLOOR_Y:
				return VoxelIds.DEMOGU_BRICK
			return VoxelIds.OBSIDIAN
		# Monumental Gatehouse Pillars & Archway at dz == 13!
		if dz == 13 and (adx == 5 or adx == 8) and wy <= 17:
			return VoxelIds.CITADEL_PILLAR
		if dz == 13 and adx <= 5 and wy >= 15 and wy <= 17:
			return VoxelIds.ORE_DEMOGU if (wy == 16 and adx <= 1) else VoxelIds.DEMOGU_BRICK
		return VoxelIds.AIR

	# 2. SOUTH GRAND INNER SANCTUM & STEPPED THRONE DAIS (dx in -14..+14, dz in -25..-13)
	if dz <= -13 and adx <= 14:
		var dais_lvl := FLOOR_Y
		if dz <= -15 and dz >= -23 and adx <= 9:
			dais_lvl = FLOOR_Y + 1
		if dz <= -18 and dz >= -23 and adx <= 6:
			dais_lvl = FLOOR_Y + 2
		# Crescent lava channel surrounding the throne dais!
		var in_sanctum_moat := (dz <= -14 and dz >= -24 and adx >= 10 and adx <= 12)
		if in_sanctum_moat:
			if wy <= LAVA_Y:
				return VoxelIds.LAVA
			return VoxelIds.AIR
		if wy <= dais_lvl:
			if wy == dais_lvl:
				if adx == 6 and dz <= -18:
					return VoxelIds.MAGMA_STONE
				return VoxelIds.DEMOGU_BRICK
			return VoxelIds.OBSIDIAN if wy <= 6 else VoxelIds.MAGMA_STONE
		# Twin Monumental Glowing ORE_DEMOGU Crystal Monoliths flanking the Sanctum Chests!
		if dz == -19 and (adx == 5 or adx == 6) and wy >= dais_lvl + 1 and wy <= dais_lvl + 4:
			if adx == 6 or wy <= dais_lvl + 3:
				return VoxelIds.ORE_DEMOGU
		# Towering Sanctum Colonnade Pillars
		if (dz == -14 or dz == -22) and (adx == 8 or adx == 13) and wy <= 17:
			return VoxelIds.CITADEL_PILLAR
		# Back Sanctum Ruined Demogu Ore Shrine Wall (dz == -24)
		if dz == -24 and adx <= 8 and wy >= dais_lvl + 1 and wy <= 16:
			if (adx == 0 or adx == 4) and wy >= 11 and wy <= 14:
				return VoxelIds.ORE_DEMOGU
			return VoxelIds.DEMOGU_BRICK
		return VoxelIds.AIR

	# 3. WEST RUINED ORE GALLERY (dx in -25..-12, dz in -14..+14) — RICHEST DEMOGU VEINS!
	if dx <= -12 and adz <= 14:
		var is_lava_trench := (dx >= -14 and dx <= -13 and adz >= 4 and adz <= 11)
		if is_lava_trench:
			return VoxelIds.LAVA if wy <= LAVA_Y else VoxelIds.AIR
		if wy <= FLOOR_Y:
			if wy == FLOOR_Y:
				if dx == -12 or dx == -15:
					return VoxelIds.MAGMA_STONE
				return VoxelIds.DEMOGU_BRICK
			return VoxelIds.OBSIDIAN
		# Ruined stone ribs & diagonal ORE_DEMOGU crystal seams sticking out of broken masonry!
		if (dz == 6 or dz == -6) and dx <= -19 and wy >= FLOOR_Y + 1 and wy <= 15:
			var diag_v := (dx + wy) % 3 == 0
			if diag_v and wy >= 10 and wy <= 13:
				return VoxelIds.ORE_DEMOGU
			if wy <= 13 or dx <= -22:
				return VoxelIds.DEMOGU_WALL
		# Massive West Wall embedded Demogu Crystal Clusters (dx == -24..-23)!
		if dx <= -23 and (adz == 0 or adz == 8 or adz == 12) and wy >= FLOOR_Y + 1 and wy <= 14:
			if wy >= 9 and wy <= 12 and (dx == -24 or wy <= 11):
				return VoxelIds.ORE_DEMOGU
			return VoxelIds.OBSIDIAN
		# Ruined gallery pillars
		if (dx == -14 or dx == -21) and (adz == 4 or adz == 12) and wy <= 17:
			if wy == 11 and dx == -21 and adz == 4:
				return VoxelIds.ORE_DEMOGU
			return VoxelIds.CITADEL_PILLAR
		return VoxelIds.AIR

	# 4. EAST HIGH ABYSSAL VAULT (dx in +12..+25, dz in -14..+14) — SCREECHER & SPIDER CAVERN!
	if dx >= 12 and adz <= 14:
		var is_lava_pit := (dx >= 15 and dx <= 20 and adz <= 5)
		if is_lava_pit:
			return VoxelIds.LAVA if wy <= LAVA_Y else VoxelIds.AIR
		if wy <= FLOOR_Y:
			if wy == FLOOR_Y:
				return VoxelIds.MAGMA_STONE if (dx == 14 or dx == 21) else VoxelIds.DEMOGU_BRICK
			return VoxelIds.OBSIDIAN
		if (dx == 14 or dx == 22) and (adz == 6 or adz == 12) and wy <= 17:
			return VoxelIds.CITADEL_PILLAR
		# Embedded Demogu veins along east ruin ledges
		if dx >= 23 and (adz == 3 or adz == 9) and wy >= 9 and wy <= 12:
			return VoxelIds.ORE_DEMOGU
		return VoxelIds.AIR

	# 5. CENTRAL GRAND LAVA VIADUCT & RUINED NAVE (dx in -11..+11, dz in -12..+12)
	var on_ns_bridge := (adx <= 3)
	var on_ew_bridge := (adz <= 3)
	var on_south_loop := (dz >= -12 and dz <= -9 and adx <= 12)
	var on_plaza := (adx <= 5 and adz <= 5 and (adx + adz) <= 8)
	if on_ns_bridge or on_ew_bridge or on_south_loop or on_plaza:
		if wy == FLOOR_Y:
			var edge := (on_ns_bridge and adx == 3 and not on_plaza and not on_ew_bridge) or (on_ew_bridge and adz == 3 and not on_plaza and not on_ns_bridge)
			if edge:
				return VoxelIds.MAGMA_STONE
			return VoxelIds.DEMOGU_BRICK
		elif wy == FLOOR_Y - 1:
			return VoxelIds.OBSIDIAN
		elif wy <= LAVA_Y:
			# Bridge support piers plunging into the lava every 6 blocks!
			if (adx == 3 and (adz % 6 == 0)) or (adz == 3 and (adx % 6 == 0)):
				return VoxelIds.CITADEL_PILLAR
			return VoxelIds.LAVA
		# Corner Nave Pillars flanking the Central Plaza with glowing Demogu crystal veins!
		if adx == 5 and adz == 5 and wy >= FLOOR_Y + 1 and wy <= 17:
			return VoxelIds.ORE_DEMOGU if wy == 11 else VoxelIds.CITADEL_PILLAR
		# Bridge low crenellated battlements every 4 blocks (gives Hytale depth & prevents accidental lava walk-off!)
		if wy == FLOOR_Y + 1:
			if (on_ns_bridge and adx == 3 and adz >= 6 and (adz % 4 == 0)) or (on_ew_bridge and adz == 3 and adx >= 6 and (adx % 4 == 0)):
				return VoxelIds.DEMOGU_BRICK
		return VoxelIds.AIR

	# 6. MASSIVE BOILING LAVA MOAT & STANDING RUINED PILLARS IN OPEN CAVERN!
	if (adx == 8 and (adz == 8 or adz == 12)) or (adx == 11 and adz == 7):
		if wy <= 16:
			# Diagonal glowing Demogu crystal embedded right on the volcanic pillar base!
			if wy == 9 or wy == 10:
				return VoxelIds.ORE_DEMOGU if (dx < 0) else VoxelIds.CITADEL_PILLAR
			return VoxelIds.CITADEL_PILLAR
		return VoxelIds.AIR
	if wy <= LAVA_Y:
		return VoxelIds.LAVA
	return VoxelIds.AIR

static func _stamp_minehead_and_tunnel(chunk: ChunkData, cmin: Vector3i, cmax: Vector3i, c: Vector3i, mh_y: int) -> bool:
	var mh_z := c.z + MINEHEAD_DZ
	var top_floor := mh_y # Standing surface is mh_y + 1
	var bot_floor := FLOOR_Y # Standing Citadel floor is FLOOR_Y + 1 = 9
	var tunnel_end_z := c.z + TUNNEL_END_DZ
	var run_z := maxi(1, mh_z - tunnel_end_z)

	var x0 := maxi(cmin.x, c.x - 4)
	var x1 := mini(cmax.x, c.x + 4)
	var z0 := maxi(cmin.z, tunnel_end_z)
	var z1 := mini(cmax.z, mh_z + 6)
	var y0 := maxi(cmin.y, bot_floor - 1)
	var y1 := mini(cmax.y, top_floor + 6)
	if x0 > x1 or y0 > y1 or z0 > z1:
		return false

	var mod := false
	for wz in range(z0, z1 + 1):
		var lz := wz - cmin.z
		# Compute exact continuous sloping floor height along the descent tunnel!
		var floor_here := top_floor
		if wz < mh_z:
			var u := clampf(float(wz - tunnel_end_z) / float(run_z), 0.0, 1.0)
			floor_here = int(round(lerpf(float(bot_floor), float(top_floor), u)))
		var is_minehead := (wz >= mh_z and wz <= mh_z + 5)
		var is_rib := (posmod(wz, 5) == 0)

		for wy in range(y0, y1 + 1):
			var ly := wy - cmin.y
			var rel_y := wy - floor_here
			if rel_y < -1 or rel_y > 6:
				continue
			for wx in range(x0, x1 + 1):
				var lx := wx - cmin.x
				var dx := wx - c.x
				var adx := absi(dx)

				if is_minehead:
					# Discoverable Surface Minehead Timber & Stone Portal!
					if rel_y == 0 and adx <= 3:
						chunk.set_voxel(lx, ly, lz, VoxelIds.COBBLESTONE_BRICK if adx <= 2 else VoxelIds.OAK_PLANKS)
						mod = true
					elif rel_y == -1 and adx <= 3:
						chunk.set_voxel(lx, ly, lz, VoxelIds.COBBLESTONE_BRICK)
						mod = true
					elif wz == mh_z + 1 and adx == 3 and rel_y >= 1 and rel_y <= 4:
						chunk.set_voxel(lx, ly, lz, VoxelIds.CITADEL_PILLAR if rel_y == 1 else VoxelIds.OAK_LOG)
						mod = true
					elif wz == mh_z + 1 and adx <= 3 and rel_y == 5:
						chunk.set_voxel(lx, ly, lz, VoxelIds.ORE_DEMOGU if dx == 0 else VoxelIds.DEMOGU_BRICK)
						mod = true
					elif wz == mh_z and adx == 3 and rel_y >= 1 and rel_y <= 4:
						chunk.set_voxel(lx, ly, lz, VoxelIds.COBBLESTONE_BRICK)
						mod = true
					elif wz == mh_z and adx <= 3 and rel_y == 5:
						chunk.set_voxel(lx, ly, lz, VoxelIds.COBBLESTONE_BRICK)
						mod = true
					elif adx <= 2 and rel_y >= 1 and rel_y <= 4:
						chunk.set_voxel(lx, ly, lz, VoxelIds.AIR)
						mod = true
				else:
					# Underground Sloping 3D Minecart Tunnel!
					if rel_y == 0 and adx <= 2:
						var fvid := VoxelIds.DEMOGU_BRICK if wz < c.z + 28 else VoxelIds.COBBLESTONE_BRICK
						chunk.set_voxel(lx, ly, lz, fvid)
						mod = true
					elif rel_y == -1 and adx <= 2:
						chunk.set_voxel(lx, ly, lz, VoxelIds.OBSIDIAN if wz < c.z + 28 else VoxelIds.DARK_SLATE)
						mod = true
					elif adx <= 2 and rel_y >= 1 and rel_y <= 4:
						# Timber / Citadel rib arches every 5 blocks!
						if is_rib and (adx == 2 or rel_y == 4):
							var rvid := VoxelIds.CITADEL_PILLAR if wz < c.z + 28 else VoxelIds.OAK_LOG
							chunk.set_voxel(lx, ly, lz, rvid)
						else:
							chunk.set_voxel(lx, ly, lz, VoxelIds.AIR)
						mod = true
					elif adx == 3 and rel_y >= 0 and rel_y <= 4:
						chunk.set_voxel(lx, ly, lz, VoxelIds.DEMOGU_WALL if wz < c.z + 28 else VoxelIds.COBBLESTONE_BRICK)
						mod = true
					elif adx <= 3 and rel_y == 5:
						chunk.set_voxel(lx, ly, lz, VoxelIds.DEMOGU_BRICK if wz < c.z + 28 else VoxelIds.DARK_SLATE)
						mod = true

	return mod
