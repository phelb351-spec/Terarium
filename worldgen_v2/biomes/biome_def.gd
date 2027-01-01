class_name BiomeDef
extends RefCounted

# =========================================================================
# WORLDGEN V2 — 4-ZONE HYTALE BIOME REGISTRY (+ INVERTED UNDERGROUND!)
# =========================================================================

const ZONE1_EMERALD := 0
const ZONE1_AUTUMN := 1
const ZONE2_DESERT := 2
const ZONE3_TUNDRA := 3
const ZONE4_VOLCANIC := 4
const OCEAN_RIVER := 5
const COUNT := 6

var id: int = 0
var display_name: String = ""
var zone: int = 1
var base_height: float = 36.0
var height_amp: float = 10.0
var overhang_strength: float = 0.35
var surface_block: int = VoxelIds.EMERALD_GRASS
var subsurface_block: int = VoxelIds.DIRT
var cliff_block: int = VoxelIds.LIMESTONE
var deep_block: int = VoxelIds.DARK_SLATE
var subsurface_depth: int = 3
var grass_tint: Color = Color(1.0, 1.0, 1.0, 1.0)
var debug_color: Color = Color(0.38, 0.76, 0.24)
var has_inverted_lush_caves: bool = false

static var _all: Array[BiomeDef] = []

static func get_all() -> Array[BiomeDef]:
	if not _all.is_empty():
		return _all
	_all.resize(COUNT)

	var b0 := BiomeDef.new()
	b0.id = ZONE1_EMERALD; b0.display_name = "Zona 1: Prado Esmeralda"; b0.zone = 1
	b0.base_height = 35.5; b0.height_amp = 14.5; b0.overhang_strength = 0.44
	b0.surface_block = VoxelIds.EMERALD_GRASS; b0.subsurface_block = VoxelIds.DIRT
	b0.cliff_block = VoxelIds.LIMESTONE; b0.deep_block = VoxelIds.DARK_SLATE
	b0.subsurface_depth = 3; b0.grass_tint = Color(1.0, 1.0, 1.0)
	b0.debug_color = Color(0.36, 0.78, 0.22)
	_all[ZONE1_EMERALD] = b0

	var b1 := BiomeDef.new()
	b1.id = ZONE1_AUTUMN; b1.display_name = "Zona 1: Bosque de Outono"; b1.zone = 1
	b1.base_height = 38.0; b1.height_amp = 16.5; b1.overhang_strength = 0.50
	b1.surface_block = VoxelIds.AUTUMN_GRASS; b1.subsurface_block = VoxelIds.DIRT
	b1.cliff_block = VoxelIds.LIMESTONE; b1.deep_block = VoxelIds.DARK_SLATE
	b1.subsurface_depth = 3; b1.grass_tint = Color(1.02, 0.96, 0.90)
	b1.debug_color = Color(0.84, 0.50, 0.18)
	_all[ZONE1_AUTUMN] = b1

	var b2 := BiomeDef.new()
	b2.id = ZONE2_DESERT; b2.display_name = "Zona 2: Canion do Deserto"; b2.zone = 2
	b2.base_height = 38.5; b2.height_amp = 21.0; b2.overhang_strength = 0.58
	b2.surface_block = VoxelIds.SAND; b2.subsurface_block = VoxelIds.SANDSTONE
	b2.cliff_block = VoxelIds.SANDSTONE; b2.deep_block = VoxelIds.DARK_SLATE
	b2.subsurface_depth = 4; b2.grass_tint = Color(1.0, 0.98, 0.92)
	b2.debug_color = Color(0.90, 0.76, 0.44)
	_all[ZONE2_DESERT] = b2

	var b3 := BiomeDef.new()
	b3.id = ZONE3_TUNDRA; b3.display_name = "Zona 3: Picos Gelados"; b3.zone = 3
	b3.base_height = 44.0; b3.height_amp = 24.0; b3.overhang_strength = 0.46
	b3.surface_block = VoxelIds.SNOW; b3.subsurface_block = VoxelIds.ICE
	b3.cliff_block = VoxelIds.LIMESTONE; b3.deep_block = VoxelIds.DARK_SLATE
	b3.subsurface_depth = 2; b3.grass_tint = Color(0.92, 0.98, 1.0)
	b3.debug_color = Color(0.82, 0.92, 0.98)
	_all[ZONE3_TUNDRA] = b3

	var b4 := BiomeDef.new()
	b4.id = ZONE4_VOLCANIC; b4.display_name = "Zona 4: Terras Vulcanicas"; b4.zone = 4
	b4.base_height = 40.0; b4.height_amp = 20.0; b4.overhang_strength = 0.62
	b4.surface_block = VoxelIds.BASALT; b4.subsurface_block = VoxelIds.BASALT
	b4.cliff_block = VoxelIds.BASALT; b4.deep_block = VoxelIds.OBSIDIAN
	b4.subsurface_depth = 3; b4.grass_tint = Color(0.90, 0.86, 0.92)
	b4.debug_color = Color(0.32, 0.22, 0.36)
	b4.has_inverted_lush_caves = true
	_all[ZONE4_VOLCANIC] = b4

	var b5 := BiomeDef.new()
	b5.id = OCEAN_RIVER; b5.display_name = "Rio / Costa Cristalina"; b5.zone = 1
	b5.base_height = 27.5; b5.height_amp = 3.5; b5.overhang_strength = 0.08
	b5.surface_block = VoxelIds.SAND; b5.subsurface_block = VoxelIds.SAND
	b5.cliff_block = VoxelIds.LIMESTONE; b5.deep_block = VoxelIds.DARK_SLATE
	b5.subsurface_depth = 3; b5.grass_tint = Color(1.0, 1.0, 1.0)
	b5.debug_color = Color(0.20, 0.62, 0.86)
	_all[OCEAN_RIVER] = b5

	return _all

static func get_def(bid: int) -> BiomeDef:
	var all := get_all()
	if bid >= 0 and bid < all.size():
		return all[bid]
	return all[0]
