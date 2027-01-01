class_name PrefabData
extends RefCounted

# =========================================================================
# WORLDGEN V2 — COMPACT 3D VOXEL PREFAB + JIGSAW DOOR SOCKETS
# Stores a dense 3D byte grid (`-1` = keep world voxel, `0` = carve AIR,
# `>0` = place VoxelIds block) + DoorSockets for modular Jigsaw dungeons!
# =========================================================================

class DoorSocket extends RefCounted:
	var offset: Vector3i
	var dir: Vector3i
	var tag: String
	func _init(off: Vector3i, d: Vector3i, t: String = "std") -> void:
		offset = off; dir = d; tag = t

var id: String = ""
var size: Vector3i = Vector3i.ONE
var anchor_offset: Vector3i = Vector3i.ZERO # Local origin aligned to placement pos
var voxels: PackedInt32Array = PackedInt32Array()
var sockets: Array[DoorSocket] = []

static var _lib: Dictionary = {}

func _init(pid: String, sz: Vector3i, a_off: Vector3i = Vector3i.ZERO) -> void:
	id = pid
	size = sz
	anchor_offset = a_off
	voxels.resize(sz.x * sz.y * sz.z)
	voxels.fill(-1)

func set_v(x: int, y: int, z: int, vid: int) -> void:
	if x < 0 or x >= size.x or y < 0 or y >= size.y or z < 0 or z >= size.z:
		return
	voxels[x + z * size.x + y * (size.x * size.z)] = vid

func get_v(x: int, y: int, z: int) -> int:
	return voxels[x + z * size.x + y * (size.x * size.z)]

func fill_box(x0: int, y0: int, z0: int, x1: int, y1: int, z1: int, vid: int) -> void:
	for y in range(y0, y1 + 1):
		for z in range(z0, z1 + 1):
			for x in range(x0, x1 + 1):
				set_v(x, y, z, vid)

func fill_sphere(cx: float, cy: float, cz: float, rx: float, ry: float, rz: float, vid: int, only_empty: bool = true) -> void:
	for y in range(size.y):
		var dy: float = (float(y) - cy) / maxf(ry, 0.1)
		for z in range(size.z):
			var dz: float = (float(z) - cz) / maxf(rz, 0.1)
			for x in range(size.x):
				var dx: float = (float(x) - cx) / maxf(rx, 0.1)
				if (dx * dx + dy * dy + dz * dz) <= 1.0:
					if (not only_empty) or get_v(x, y, z) == -1:
						set_v(x, y, z, vid)

static func get_prefab(pid: String) -> PrefabData:
	if _lib.is_empty():
		_build_library()
	return _lib.get(pid, null) as PrefabData

static func _build_library() -> void:
	# 1. HYTALE EMERALD OAK (organic flared trunk + branches + sculpted leafy crown!)
	var oak := PrefabData.new("hytale_oak", Vector3i(9, 12, 9), Vector3i(4, 0, 4))
	oak.fill_box(4, 0, 4, 4, 6, 4, VoxelIds.OAK_LOG)
	oak.set_v(3, 0, 4, VoxelIds.OAK_LOG); oak.set_v(5, 0, 4, VoxelIds.OAK_LOG); oak.set_v(4, 0, 3, VoxelIds.OAK_LOG)
	oak.set_v(3, 4, 4, VoxelIds.OAK_LOG); oak.set_v(5, 5, 4, VoxelIds.OAK_LOG); oak.set_v(4, 5, 5, VoxelIds.OAK_LOG)
	oak.fill_sphere(4.0, 7.2, 4.0, 3.6, 2.6, 3.6, VoxelIds.OAK_LEAVES, true)
	oak.fill_sphere(2.5, 6.2, 4.5, 2.2, 1.8, 2.2, VoxelIds.OAK_LEAVES, true)
	oak.fill_sphere(5.6, 6.4, 3.5, 2.2, 1.8, 2.2, VoxelIds.OAK_LEAVES, true)
	oak.fill_sphere(4.0, 9.6, 4.0, 2.4, 1.9, 2.4, VoxelIds.OAK_LEAVES, true)
	_lib["hytale_oak"] = oak

	# 2. HYTALE GOLDEN AUTUMN OAK (thick gnarled trunk + wide fiery amber canopy!)
	var aut := PrefabData.new("hytale_autumn", Vector3i(11, 13, 11), Vector3i(5, 0, 5))
	aut.fill_box(5, 0, 5, 5, 7, 5, VoxelIds.OAK_LOG)
	for off in [Vector2i(4, 5), Vector2i(6, 5), Vector2i(5, 4), Vector2i(5, 6)]:
		aut.set_v(off.x, 0, off.y, VoxelIds.OAK_LOG)
		aut.set_v(off.x, 1, off.y, VoxelIds.OAK_LOG)
	aut.fill_box(3, 5, 5, 7, 5, 5, VoxelIds.OAK_LOG)
	aut.fill_box(5, 6, 3, 5, 6, 7, VoxelIds.OAK_LOG)
	aut.fill_sphere(5.0, 7.8, 5.0, 4.4, 2.8, 4.4, VoxelIds.AUTUMN_LEAVES, true)
	aut.fill_sphere(3.0, 6.5, 5.5, 2.4, 2.0, 2.4, VoxelIds.AUTUMN_LEAVES, true)
	aut.fill_sphere(7.0, 6.8, 4.5, 2.4, 2.0, 2.4, VoxelIds.AUTUMN_LEAVES, true)
	aut.fill_sphere(5.0, 10.4, 5.0, 2.8, 2.0, 2.8, VoxelIds.AUTUMN_LEAVES, true)
	_lib["hytale_autumn"] = aut

	# 3. HYTALE TALL BIRCH (slender silvery trunk + airy upright lime-gold crown!)
	var bir := PrefabData.new("hytale_birch", Vector3i(7, 13, 7), Vector3i(3, 0, 3))
	bir.fill_box(3, 0, 3, 3, 8, 3, VoxelIds.BIRCH_LOG)
	bir.fill_sphere(3.0, 7.0, 3.0, 2.4, 2.4, 2.4, VoxelIds.BIRCH_LEAVES, true)
	bir.fill_sphere(3.0, 9.6, 3.0, 2.2, 2.2, 2.2, VoxelIds.BIRCH_LEAVES, true)
	bir.fill_sphere(3.0, 11.4, 3.0, 1.4, 1.4, 1.4, VoxelIds.BIRCH_LEAVES, true)
	_lib["hytale_birch"] = bir

	# 4. HYTALE TIERED SPRUCE PINE (conical 4-tier evergreen spruce!)
	var pin := PrefabData.new("hytale_pine", Vector3i(9, 15, 9), Vector3i(4, 0, 4))
	pin.fill_box(4, 0, 4, 4, 12, 4, VoxelIds.PINE_LOG)
	pin.fill_sphere(4.0, 4.5, 4.0, 3.5, 1.4, 3.5, VoxelIds.PINE_LEAVES, true)
	pin.fill_sphere(4.0, 7.2, 4.0, 2.9, 1.4, 2.9, VoxelIds.PINE_LEAVES, true)
	pin.fill_sphere(4.0, 9.8, 4.0, 2.2, 1.3, 2.2, VoxelIds.PINE_LEAVES, true)
	pin.fill_sphere(4.0, 12.2, 4.0, 1.5, 1.3, 1.5, VoxelIds.PINE_LEAVES, true)
	pin.set_v(4, 14, 4, VoxelIds.PINE_LEAVES)
	_lib["hytale_pine"] = pin

	# 5. ANCIENT WHITE-MARBLE RUIN ROTUNDA (Hytale Zone 1 landmark with moss plinths & altar!)
	var ruin := PrefabData.new("hytale_ruin", Vector3i(9, 9, 9), Vector3i(4, 0, 4))
	ruin.fill_box(0, 0, 0, 8, 0, 8, VoxelIds.MOSS_STONE)
	ruin.fill_box(1, 1, 1, 7, 1, 7, VoxelIds.LIMESTONE)
	ruin.fill_box(2, 1, 2, 6, 1, 6, VoxelIds.RUIN_MARBLE)
	# Corner columns + broken archways
	for sx in [1, 7]:
		for sz in [1, 7]:
			ruin.fill_box(sx, 2, sz, sx, 6, sz, VoxelIds.RUIN_MARBLE)
	ruin.fill_box(1, 6, 1, 7, 6, 7, VoxelIds.RUIN_MARBLE)
	ruin.fill_box(2, 6, 2, 6, 6, 6, VoxelIds.AIR)
	# Broken silhouette notches for ancient hand-crafted feel
	ruin.set_v(4, 6, 1, VoxelIds.AIR); ruin.set_v(7, 6, 4, VoxelIds.AIR)
	ruin.set_v(1, 7, 1, VoxelIds.MOSS_STONE); ruin.set_v(7, 7, 7, VoxelIds.RUIN_MARBLE)
	ruin.set_v(1, 7, 7, VoxelIds.GLOW_CRYSTAL); ruin.set_v(7, 7, 1, VoxelIds.GLOW_CRYSTAL)
	# Glowing crystal shrine altar at center
	ruin.set_v(4, 2, 4, VoxelIds.DARK_SLATE)
	ruin.set_v(4, 3, 4, VoxelIds.GLOW_CRYSTAL)
	_lib["hytale_ruin"] = ruin

	# 5b. ZONE 1 FANTASY WAYSHRINE / TORII GATE (inspired by sanctuary reference!)
	var shrine := PrefabData.new("wayshrine_torii", Vector3i(9, 8, 7), Vector3i(4, 0, 3))
	shrine.fill_box(0, 0, 0, 8, 0, 6, VoxelIds.MOSS_STONE)
	shrine.fill_box(2, 0, 1, 6, 0, 5, VoxelIds.LIMESTONE)
	shrine.fill_box(2, 1, 3, 2, 5, 3, VoxelIds.OAK_LOG)
	shrine.fill_box(6, 1, 3, 6, 5, 3, VoxelIds.OAK_LOG)
	shrine.fill_box(1, 4, 3, 7, 4, 3, VoxelIds.OAK_LOG)
	shrine.fill_box(0, 6, 3, 8, 6, 3, VoxelIds.RUIN_MARBLE)
	shrine.set_v(1, 7, 3, VoxelIds.DARK_SLATE); shrine.set_v(7, 7, 3, VoxelIds.DARK_SLATE)
	shrine.fill_box(2, 7, 3, 6, 7, 3, VoxelIds.DARK_SLATE)
	# Twin glowing stone lanterns flanking the path
	for lx in [1, 7]:
		shrine.set_v(lx, 1, 1, VoxelIds.LIMESTONE)
		shrine.set_v(lx, 2, 1, VoxelIds.GLOW_CRYSTAL)
		shrine.set_v(lx, 3, 1, VoxelIds.DARK_SLATE)
	_lib["wayshrine_torii"] = shrine

	# 5c. ZONE 2 DESERT SANDSTONE ARCH (ancient sun relic with crystal cache!)
	var darch := PrefabData.new("desert_arch", Vector3i(9, 8, 5), Vector3i(4, 0, 2))
	darch.fill_box(0, 0, 0, 8, 0, 4, VoxelIds.SANDSTONE)
	darch.fill_box(1, 1, 1, 2, 5, 3, VoxelIds.SANDSTONE)
	darch.fill_box(6, 1, 1, 7, 5, 3, VoxelIds.SANDSTONE)
	darch.fill_box(2, 5, 1, 6, 6, 3, VoxelIds.SANDSTONE)
	darch.fill_box(3, 6, 1, 5, 7, 3, VoxelIds.RUIN_MARBLE)
	darch.set_v(4, 1, 2, VoxelIds.ORE_GOLD)
	darch.set_v(4, 2, 2, VoxelIds.GLOW_CRYSTAL)
	_lib["desert_arch"] = darch

	# 5d. ZONE 3 TUNDRA ICE OBELISK (crystalline spire piercing the frost!)
	var ice_ob := PrefabData.new("ice_obelisk", Vector3i(7, 11, 7), Vector3i(3, 0, 3))
	ice_ob.fill_box(0, 0, 0, 6, 0, 6, VoxelIds.SNOW)
	ice_ob.fill_box(1, 0, 1, 5, 0, 5, VoxelIds.ICE)
	ice_ob.fill_box(2, 1, 2, 4, 4, 4, VoxelIds.RUIN_MARBLE)
	ice_ob.fill_box(3, 1, 3, 3, 9, 3, VoxelIds.ICE)
	ice_ob.set_v(3, 5, 3, VoxelIds.GLOW_CRYSTAL)
	ice_ob.set_v(3, 10, 3, VoxelIds.GLOW_CRYSTAL)
	for c in [Vector2i(1, 1), Vector2i(5, 1), Vector2i(1, 5), Vector2i(5, 5)]:
		ice_ob.fill_box(c.x, 1, c.y, c.x, 2, c.y, VoxelIds.ICE)
	_lib["ice_obelisk"] = ice_ob

	# 5e. ZONE 4 VOLCANIC BASALT GATE (obsidian portal with glowing core!)
	var bgate := PrefabData.new("basalt_gate", Vector3i(9, 9, 5), Vector3i(4, 0, 2))
	bgate.fill_box(0, 0, 0, 8, 0, 4, VoxelIds.BASALT)
	bgate.fill_box(1, 1, 2, 2, 7, 2, VoxelIds.OBSIDIAN)
	bgate.fill_box(6, 1, 2, 7, 7, 2, VoxelIds.OBSIDIAN)
	bgate.fill_box(1, 7, 2, 7, 8, 2, VoxelIds.BASALT)
	bgate.set_v(2, 4, 2, VoxelIds.ORE_DEMONITE); bgate.set_v(6, 4, 2, VoxelIds.ORE_CRIMTANE)
	bgate.set_v(4, 1, 2, VoxelIds.OBSIDIAN)
	bgate.set_v(4, 2, 2, VoxelIds.GLOW_CRYSTAL)
	bgate.set_v(4, 7, 2, VoxelIds.GLOW_CRYSTAL)
	_lib["basalt_gate"] = bgate

	# 6. MODULAR JIGSAW DUNGEON ROOMS (with exact DoorSockets!)
	_lib["dg_start"] = _make_room("dg_start", Vector3i(9, 6, 9), VoxelIds.DARK_SLATE, VoxelIds.RUIN_MARBLE, true, [
		DoorSocket.new(Vector3i(4, 1, 0), Vector3i(0, 0, -1)),
		DoorSocket.new(Vector3i(4, 1, 8), Vector3i(0, 0, 1)),
		DoorSocket.new(Vector3i(0, 1, 4), Vector3i(-1, 0, 0)),
		DoorSocket.new(Vector3i(8, 1, 4), Vector3i(1, 0, 0)),
	])
	_lib["dg_hall"] = _make_room("dg_hall", Vector3i(11, 7, 11), VoxelIds.LIMESTONE, VoxelIds.DARK_SLATE, true, [
		DoorSocket.new(Vector3i(5, 1, 0), Vector3i(0, 0, -1)),
		DoorSocket.new(Vector3i(5, 1, 10), Vector3i(0, 0, 1)),
		DoorSocket.new(Vector3i(0, 1, 5), Vector3i(-1, 0, 0)),
		DoorSocket.new(Vector3i(10, 1, 5), Vector3i(1, 0, 0)),
	])
	_lib["dg_corr_x"] = _make_room("dg_corr_x", Vector3i(9, 5, 5), VoxelIds.DARK_SLATE, VoxelIds.LIMESTONE, false, [
		DoorSocket.new(Vector3i(0, 1, 2), Vector3i(-1, 0, 0)),
		DoorSocket.new(Vector3i(8, 1, 2), Vector3i(1, 0, 0)),
	])
	_lib["dg_corr_z"] = _make_room("dg_corr_z", Vector3i(5, 5, 9), VoxelIds.DARK_SLATE, VoxelIds.LIMESTONE, false, [
		DoorSocket.new(Vector3i(2, 1, 0), Vector3i(0, 0, -1)),
		DoorSocket.new(Vector3i(2, 1, 8), Vector3i(0, 0, 1)),
	])
	_lib["dg_vault"] = _make_room("dg_vault", Vector3i(11, 7, 11), VoxelIds.OBSIDIAN, VoxelIds.BASALT, true, [
		DoorSocket.new(Vector3i(5, 1, 0), Vector3i(0, 0, -1)),
		DoorSocket.new(Vector3i(5, 1, 10), Vector3i(0, 0, 1)),
		DoorSocket.new(Vector3i(0, 1, 5), Vector3i(-1, 0, 0)),
		DoorSocket.new(Vector3i(10, 1, 5), Vector3i(1, 0, 0)),
	])
	# Add glowing obsidian shrine altar, marble mosaic floor & corner ore trim inside boss vault
	var vault: PrefabData = _lib["dg_vault"]
	vault.fill_box(3, 0, 3, 7, 0, 7, VoxelIds.RUIN_MARBLE)
	vault.fill_box(4, 1, 4, 6, 1, 6, VoxelIds.OBSIDIAN)
	vault.set_v(5, 2, 5, VoxelIds.GLOW_CRYSTAL)
	vault.set_v(4, 2, 4, VoxelIds.ORE_DEMONITE); vault.set_v(6, 2, 6, VoxelIds.ORE_CRIMTANE)
	vault.set_v(4, 2, 6, VoxelIds.ORE_GOLD);     vault.set_v(6, 2, 4, VoxelIds.ORE_PLATINUM)

static func _make_room(pid: String, sz: Vector3i, wall_id: int, floor_id: int, pillars: bool, d_socks: Array[DoorSocket]) -> PrefabData:
	var p := PrefabData.new(pid, sz, Vector3i.ZERO)
	p.fill_box(0, 0, 0, sz.x - 1, sz.y - 1, sz.z - 1, wall_id)
	p.fill_box(1, 1, 1, sz.x - 2, sz.y - 2, sz.z - 2, VoxelIds.AIR)
	p.fill_box(0, 0, 0, sz.x - 1, 0, sz.z - 1, floor_id)
	if pillars and sz.x >= 9 and sz.z >= 9:
		for px in [2, sz.x - 3]:
			for pz in [2, sz.z - 3]:
				p.fill_box(px, 1, pz, px, sz.y - 2, pz, VoxelIds.RUIN_MARBLE)
				p.set_v(px, sz.y - 2, pz, VoxelIds.GLOW_CRYSTAL)
	# Carve 3-block-high doorway openings at each DoorSocket!
	for s in d_socks:
		p.sockets.append(s)
		var o := s.offset
		for dy in range(3):
			p.set_v(o.x, o.y + dy, o.z, VoxelIds.AIR)
			if s.dir.x == 0:
				p.set_v(o.x - 1, o.y + dy, o.z, VoxelIds.AIR)
				p.set_v(o.x + 1, o.y + dy, o.z, VoxelIds.AIR)
			else:
				p.set_v(o.x, o.y + dy, o.z - 1, VoxelIds.AIR)
				p.set_v(o.x, o.y + dy, o.z + 1, VoxelIds.AIR)
	return p
