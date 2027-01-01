class_name VoxelIds
extends RefCounted

# =========================================================================
# WORLDGEN V2 — CENTRAL BLOCK REGISTRY, RENDER PASSES & TEXTURE2DARRAY MAP
# Maps every block ID to its Opaque / Cutout / Fluid pass and per-face
# 64x64 (2x2-block illustrated Hytale) Texture2DArray layer indices.
# =========================================================================

const AIR := 0
const EMERALD_GRASS := 1
const AUTUMN_GRASS := 2
const DIRT := 3
const SAND := 4
const LIMESTONE := 5
const DARK_SLATE := 6
const BASALT := 7
const SANDSTONE := 8
const SNOW := 9
const ICE := 10
const RUIN_MARBLE := 11
const OAK_LOG := 12
const BIRCH_LOG := 13
const PINE_LOG := 14
const LUSH_MOSS := 15
const GLOW_CRYSTAL := 16
const WATER := 17
const LAVA := 18
const OAK_LEAVES := 19
const AUTUMN_LEAVES := 20
const PINE_LEAVES := 21
const BIRCH_LEAVES := 22
const ASH_LEAVES := 23
const OBSIDIAN := 24
const MOSS_STONE := 25
const ORE_COPPER := 26
const ORE_TIN := 27
const ORE_IRON := 28
const ORE_LEAD := 29
const ORE_SILVER := 30
const ORE_TUNGSTEN := 31
const ORE_GOLD := 32
const ORE_PLATINUM := 33
const ORE_DEMONITE := 34
const ORE_CRIMTANE := 35
const WORKBENCH := 36
const ORE_COAL := 37
const ORE_DEMOGU := 38
const DEMOGU_BRICK := 39
const DEMOGU_WALL := 40
const MAGMA_STONE := 41
const CITADEL_PILLAR := 42
const COBBLESTONE_BRICK := 43
const OAK_PLANKS := 44
const COUNT := 45

const PASS_NONE := 0
const PASS_OPAQUE := 1
const PASS_CUTOUT := 2
const PASS_FLUID := 3

# Layer indices in res://worldgen_v2/data/textures/hytale_layers_64.png (47 layers)
const LAYER_EMERALD_TOP := 0
const LAYER_EMERALD_SIDE := 1
const LAYER_AUTUMN_TOP := 2
const LAYER_AUTUMN_SIDE := 3
const LAYER_DIRT_TOP := 4
const LAYER_SUBSOIL_SIDE := 5
const LAYER_SAND := 6
const LAYER_MOSS_STONE := 7
const LAYER_LIMESTONE := 8
const LAYER_DARK_SLATE := 9
const LAYER_BASALT := 10
const LAYER_SANDSTONE := 11
const LAYER_SNOW := 12
const LAYER_ICE := 13
const LAYER_RUIN_MARBLE := 14
const LAYER_OAK_BARK := 15
const LAYER_BIRCH_BARK := 16
const LAYER_PINE_BARK := 17
const LAYER_LUSH_MOSS := 18
const LAYER_GLOW_CRYSTAL := 19
const LAYER_WATER := 20
const LAYER_LAVA := 21
const LAYER_OAK_LEAVES := 22
const LAYER_AUTUMN_LEAVES := 23
const LAYER_PINE_LEAVES := 24
const LAYER_BIRCH_LEAVES := 25
const LAYER_ASH_LEAVES := 26
const LAYER_OBSIDIAN := 27
const LAYER_ORE_COPPER := 28
const LAYER_ORE_TIN := 29
const LAYER_ORE_IRON := 30
const LAYER_ORE_LEAD := 31
const LAYER_ORE_SILVER := 32
const LAYER_ORE_TUNGSTEN := 33
const LAYER_ORE_GOLD := 34
const LAYER_ORE_PLATINUM := 35
const LAYER_ORE_DEMONITE := 36
const LAYER_ORE_CRIMTANE := 37
const LAYER_WORKBENCH := 38
const LAYER_ORE_COAL := 39
const LAYER_ORE_DEMOGU := 40
const LAYER_DEMOGU_BRICK := 41
const LAYER_DEMOGU_WALL := 42
const LAYER_MAGMA_STONE := 43
const LAYER_CITADEL_PILLAR := 44
const LAYER_COBBLESTONE_BRICK := 45
const LAYER_OAK_PLANKS := 46

static var _initialized := false
static var _pass_of: PackedByteArray
static var _solid_of: PackedByteArray
static var _emissive_of: PackedByteArray
static var _top_layer: PackedInt32Array
static var _side_layer: PackedInt32Array
static var _bot_layer: PackedInt32Array
static var _cached_tex_array: Texture2DArray

static func ensure_init() -> void:
	if _initialized:
		return
	_initialized = true
	_pass_of = PackedByteArray()
	_solid_of = PackedByteArray()
	_emissive_of = PackedByteArray()
	_top_layer = PackedInt32Array()
	_side_layer = PackedInt32Array()
	_bot_layer = PackedInt32Array()
	_pass_of.resize(COUNT)
	_solid_of.resize(COUNT)
	_emissive_of.resize(COUNT)
	_top_layer.resize(COUNT)
	_side_layer.resize(COUNT)
	_bot_layer.resize(COUNT)

	_reg(AIR,               PASS_NONE,   false, false, 0, 0, 0)
	_reg(EMERALD_GRASS,     PASS_OPAQUE, true,  false, LAYER_EMERALD_TOP, LAYER_EMERALD_SIDE, LAYER_SUBSOIL_SIDE)
	_reg(AUTUMN_GRASS,      PASS_OPAQUE, true,  false, LAYER_AUTUMN_TOP,  LAYER_AUTUMN_SIDE,  LAYER_SUBSOIL_SIDE)
	_reg(DIRT,              PASS_OPAQUE, true,  false, LAYER_DIRT_TOP,    LAYER_SUBSOIL_SIDE, LAYER_SUBSOIL_SIDE)
	_reg(SAND,              PASS_OPAQUE, true,  false, LAYER_SAND,        LAYER_SAND,         LAYER_SAND)
	_reg(LIMESTONE,         PASS_OPAQUE, true,  false, LAYER_LIMESTONE,   LAYER_LIMESTONE,    LAYER_LIMESTONE)
	_reg(DARK_SLATE,        PASS_OPAQUE, true,  false, LAYER_DARK_SLATE,  LAYER_DARK_SLATE,   LAYER_DARK_SLATE)
	_reg(BASALT,            PASS_OPAQUE, true,  false, LAYER_BASALT,      LAYER_BASALT,       LAYER_BASALT)
	_reg(SANDSTONE,         PASS_OPAQUE, true,  false, LAYER_SANDSTONE,   LAYER_SANDSTONE,    LAYER_SANDSTONE)
	_reg(SNOW,              PASS_OPAQUE, true,  false, LAYER_SNOW,        LAYER_SNOW,         LAYER_LIMESTONE)
	_reg(ICE,               PASS_OPAQUE, true,  false, LAYER_ICE,         LAYER_ICE,          LAYER_ICE)
	_reg(RUIN_MARBLE,       PASS_OPAQUE, true,  false, LAYER_RUIN_MARBLE, LAYER_RUIN_MARBLE,  LAYER_RUIN_MARBLE)
	_reg(OAK_LOG,           PASS_OPAQUE, true,  false, LAYER_OAK_BARK,    LAYER_OAK_BARK,     LAYER_OAK_BARK)
	_reg(BIRCH_LOG,         PASS_OPAQUE, true,  false, LAYER_BIRCH_BARK,  LAYER_BIRCH_BARK,   LAYER_BIRCH_BARK)
	_reg(PINE_LOG,          PASS_OPAQUE, true,  false, LAYER_PINE_BARK,   LAYER_PINE_BARK,    LAYER_PINE_BARK)
	_reg(LUSH_MOSS,         PASS_OPAQUE, true,  false, LAYER_LUSH_MOSS,   LAYER_LUSH_MOSS,    LAYER_SUBSOIL_SIDE)
	_reg(GLOW_CRYSTAL,      PASS_OPAQUE, true,  true,  LAYER_GLOW_CRYSTAL, LAYER_GLOW_CRYSTAL, LAYER_GLOW_CRYSTAL)
	_reg(WATER,             PASS_FLUID,  false, false, LAYER_WATER,       LAYER_WATER,        LAYER_WATER)
	_reg(LAVA,              PASS_FLUID,  false, true,  LAYER_LAVA,        LAYER_LAVA,         LAYER_LAVA)
	_reg(OAK_LEAVES,        PASS_CUTOUT, true,  false, LAYER_OAK_LEAVES,  LAYER_OAK_LEAVES,   LAYER_OAK_LEAVES)
	_reg(AUTUMN_LEAVES,     PASS_CUTOUT, true,  false, LAYER_AUTUMN_LEAVES, LAYER_AUTUMN_LEAVES, LAYER_AUTUMN_LEAVES)
	_reg(PINE_LEAVES,       PASS_CUTOUT, true,  false, LAYER_PINE_LEAVES, LAYER_PINE_LEAVES,  LAYER_PINE_LEAVES)
	_reg(BIRCH_LEAVES,      PASS_CUTOUT, true,  false, LAYER_BIRCH_LEAVES, LAYER_BIRCH_LEAVES, LAYER_BIRCH_LEAVES)
	_reg(ASH_LEAVES,        PASS_CUTOUT, true,  true,  LAYER_ASH_LEAVES,  LAYER_ASH_LEAVES,   LAYER_ASH_LEAVES)
	_reg(OBSIDIAN,          PASS_OPAQUE, true,  false, LAYER_OBSIDIAN,    LAYER_OBSIDIAN,     LAYER_OBSIDIAN)
	_reg(MOSS_STONE,        PASS_OPAQUE, true,  false, LAYER_EMERALD_TOP, LAYER_MOSS_STONE,   LAYER_LIMESTONE)
	_reg(ORE_COPPER,        PASS_OPAQUE, true,  false, LAYER_ORE_COPPER,   LAYER_ORE_COPPER,   LAYER_ORE_COPPER)
	_reg(ORE_TIN,           PASS_OPAQUE, true,  false, LAYER_ORE_TIN,      LAYER_ORE_TIN,      LAYER_ORE_TIN)
	_reg(ORE_IRON,          PASS_OPAQUE, true,  false, LAYER_ORE_IRON,     LAYER_ORE_IRON,     LAYER_ORE_IRON)
	_reg(ORE_LEAD,          PASS_OPAQUE, true,  false, LAYER_ORE_LEAD,     LAYER_ORE_LEAD,     LAYER_ORE_LEAD)
	_reg(ORE_SILVER,        PASS_OPAQUE, true,  false, LAYER_ORE_SILVER,   LAYER_ORE_SILVER,   LAYER_ORE_SILVER)
	_reg(ORE_TUNGSTEN,      PASS_OPAQUE, true,  false, LAYER_ORE_TUNGSTEN, LAYER_ORE_TUNGSTEN, LAYER_ORE_TUNGSTEN)
	_reg(ORE_GOLD,          PASS_OPAQUE, true,  false, LAYER_ORE_GOLD,     LAYER_ORE_GOLD,     LAYER_ORE_GOLD)
	_reg(ORE_PLATINUM,      PASS_OPAQUE, true,  false, LAYER_ORE_PLATINUM, LAYER_ORE_PLATINUM, LAYER_ORE_PLATINUM)
	_reg(ORE_DEMONITE,      PASS_OPAQUE, true,  true,  LAYER_ORE_DEMONITE, LAYER_ORE_DEMONITE, LAYER_ORE_DEMONITE)
	_reg(ORE_CRIMTANE,      PASS_OPAQUE, true,  true,  LAYER_ORE_CRIMTANE, LAYER_ORE_CRIMTANE, LAYER_ORE_CRIMTANE)
	_reg(WORKBENCH,         PASS_OPAQUE, true,  false, LAYER_WORKBENCH,    LAYER_OAK_BARK,     LAYER_OAK_BARK)
	_reg(ORE_COAL,          PASS_OPAQUE, true,  false, LAYER_ORE_COAL,     LAYER_ORE_COAL,     LAYER_ORE_COAL)
	_reg(ORE_DEMOGU,        PASS_OPAQUE, true,  true,  LAYER_ORE_DEMOGU,   LAYER_ORE_DEMOGU,   LAYER_ORE_DEMOGU)
	_reg(DEMOGU_BRICK,      PASS_OPAQUE, true,  false, LAYER_DEMOGU_BRICK, LAYER_DEMOGU_BRICK, LAYER_DEMOGU_BRICK)
	_reg(DEMOGU_WALL,       PASS_OPAQUE, true,  false, LAYER_DEMOGU_WALL,  LAYER_DEMOGU_WALL,  LAYER_DEMOGU_WALL)
	_reg(MAGMA_STONE,       PASS_OPAQUE, true,  true,  LAYER_MAGMA_STONE,  LAYER_MAGMA_STONE,  LAYER_MAGMA_STONE)
	_reg(CITADEL_PILLAR,    PASS_OPAQUE, true,  true,  LAYER_DEMOGU_BRICK, LAYER_CITADEL_PILLAR, LAYER_DEMOGU_BRICK)
	_reg(COBBLESTONE_BRICK, PASS_OPAQUE, true,  false, LAYER_COBBLESTONE_BRICK, LAYER_COBBLESTONE_BRICK, LAYER_COBBLESTONE_BRICK)
	_reg(OAK_PLANKS,        PASS_OPAQUE, true,  false, LAYER_OAK_PLANKS,   LAYER_OAK_PLANKS,   LAYER_OAK_PLANKS)

static func get_drop_item_id(id: int) -> String:
	match id:
		OAK_LOG, BIRCH_LOG, PINE_LOG: return "wood"
		OAK_PLANKS: return "oak_planks"
		EMERALD_GRASS, AUTUMN_GRASS, DIRT, LUSH_MOSS: return "dirt"
		SAND: return "sand"
		LIMESTONE, DARK_SLATE, BASALT, SANDSTONE, MOSS_STONE, RUIN_MARBLE, OBSIDIAN: return "stone"
		COBBLESTONE_BRICK: return "cobble_brick"
		DEMOGU_BRICK: return "demogu_brick"
		DEMOGU_WALL:  return "demogu_wall"
		MAGMA_STONE:  return "magma_stone"
		CITADEL_PILLAR: return "citadel_pillar"
		ORE_COAL:     return "coal"
		ORE_COPPER:   return "ore_copper"
		ORE_TIN:      return "ore_tin"
		ORE_IRON:     return "ore_iron"
		ORE_LEAD:     return "ore_lead"
		ORE_SILVER:   return "ore_silver"
		ORE_TUNGSTEN: return "ore_tungsten"
		ORE_GOLD:     return "ore_gold"
		ORE_PLATINUM: return "ore_platinum"
		ORE_DEMONITE: return "ore_demonite"
		ORE_CRIMTANE: return "ore_crimtane"
		ORE_DEMOGU:   return "ore_demogu"
		OAK_LEAVES, AUTUMN_LEAVES, PINE_LEAVES, BIRCH_LEAVES, ASH_LEAVES: return "leaves"
		WORKBENCH:    return "workbench"
		GLOW_CRYSTAL: return "amethyst_gem"
		_:            return ""

static func get_preferred_tool(id: int) -> String:
	match id:
		OAK_LOG, BIRCH_LOG, PINE_LOG, OAK_PLANKS, WORKBENCH: return "axe"
		EMERALD_GRASS, AUTUMN_GRASS, DIRT, SAND, SNOW, LUSH_MOSS: return "shovel"
		OAK_LEAVES, AUTUMN_LEAVES, PINE_LEAVES, BIRCH_LEAVES, ASH_LEAVES: return "axe"
		_: return "pickaxe"

static func get_hardness(id: int) -> float:
	# Distinct Terraria-inspired hardness ladder per material tier!
	match id:
		OAK_LEAVES, AUTUMN_LEAVES, PINE_LEAVES, BIRCH_LEAVES, ASH_LEAVES: return 0.30
		SAND, SNOW: return 0.78
		EMERALD_GRASS, AUTUMN_GRASS, DIRT, LUSH_MOSS: return 0.98
		ICE: return 1.20
		OAK_PLANKS: return 1.85
		OAK_LOG, BIRCH_LOG, PINE_LOG, WORKBENCH: return 2.35
		ORE_COAL: return 2.65
		LIMESTONE, SANDSTONE, MOSS_STONE, RUIN_MARBLE, COBBLESTONE_BRICK: return 3.10
		ORE_COPPER: return 3.45
		ORE_TIN: return 3.75
		ORE_IRON: return 4.45
		ORE_LEAD, DARK_SLATE: return 4.85
		ORE_SILVER: return 5.55
		ORE_TUNGSTEN, BASALT: return 6.05
		ORE_GOLD: return 6.85
		ORE_PLATINUM: return 7.35
		MAGMA_STONE, DEMOGU_WALL, DEMOGU_BRICK, CITADEL_PILLAR: return 7.80
		ORE_DEMONITE: return 8.60
		ORE_CRIMTANE, OBSIDIAN: return 9.10
		ORE_DEMOGU: return 12.20
		GLOW_CRYSTAL: return 1.85
		_: return 1.60

static func is_grass_top(id: int) -> bool:
	return id == EMERALD_GRASS or id == AUTUMN_GRASS or id == LUSH_MOSS

static func get_min_pick_power(id: int) -> int:
	# True Terraria progression: Wood(1)->Copper(2)->Iron(3)->Silver(4)->Gold(5)->Demonite(6)->Demogu(7)!
	match id:
		ORE_COPPER, ORE_TIN: return 1
		ORE_IRON, ORE_LEAD: return 2
		ORE_SILVER, ORE_TUNGSTEN: return 3
		ORE_GOLD, ORE_PLATINUM: return 4
		ORE_DEMONITE, ORE_CRIMTANE, OBSIDIAN, DEMOGU_BRICK, DEMOGU_WALL, CITADEL_PILLAR, MAGMA_STONE: return 5
		ORE_DEMOGU: return 6
		_: return 0

static func get_particle_color(id: int) -> Color:
	match id:
		EMERALD_GRASS, LUSH_MOSS: return Color("#569E3B")
		AUTUMN_GRASS: return Color("#C48A34")
		DIRT: return Color("#7C5333")
		SAND, SANDSTONE: return Color("#D9BE84")
		OAK_LOG, PINE_LOG, OAK_PLANKS, WORKBENCH: return Color("#6E4B2B")
		BIRCH_LOG: return Color("#D8D4C8")
		OAK_LEAVES, PINE_LEAVES, BIRCH_LEAVES: return Color("#4A8C38")
		AUTUMN_LEAVES: return Color("#D07A28")
		SNOW, ICE: return Color("#E2EEF8")
		ORE_COPPER: return Color("#E28040")
		ORE_TIN: return Color("#B8B088")
		ORE_IRON: return Color("#C2CAD2")
		ORE_LEAD: return Color("#6E829A")
		ORE_SILVER: return Color("#DCE6F2")
		ORE_TUNGSTEN: return Color("#8EBA9B")
		ORE_GOLD: return Color("#F6CE4B")
		ORE_PLATINUM: return Color("#CBE2FA")
		ORE_DEMONITE: return Color("#8A54F2")
		ORE_CRIMTANE: return Color("#E83C4E")
		ORE_DEMOGU, CITADEL_PILLAR: return Color("#E838F4")
		DEMOGU_BRICK, DEMOGU_WALL: return Color("#48345C")
		MAGMA_STONE: return Color("#FF7424")
		_: return Color("#8A929A")

static func get_place_voxel_id(item_id: String) -> int:
	match item_id:
		"dirt": return DIRT
		"stone": return LIMESTONE
		"wood": return OAK_LOG
		"oak_planks": return OAK_PLANKS
		"cobble_brick": return COBBLESTONE_BRICK
		"sand": return SAND
		"leaves": return OAK_LEAVES
		"demogu_brick": return DEMOGU_BRICK
		"demogu_wall": return DEMOGU_WALL
		"magma_stone": return MAGMA_STONE
		"citadel_pillar": return CITADEL_PILLAR
		_: return AIR

static func _reg(id: int, rpass: int, solid: bool, emissive: bool, top_l: int, side_l: int, bot_l: int) -> void:
	_pass_of[id] = rpass
	_solid_of[id] = 1 if solid else 0
	_emissive_of[id] = 1 if emissive else 0
	_top_layer[id] = top_l
	_side_layer[id] = side_l
	_bot_layer[id] = bot_l

static func get_pass(id: int) -> int:
	return _pass_of[id] if (id >= 0 and id < COUNT) else PASS_NONE

static func is_solid(id: int) -> bool:
	return _solid_of[id] == 1 if (id >= 0 and id < COUNT) else false

static func is_opaque(id: int) -> bool:
	return _pass_of[id] == PASS_OPAQUE if (id >= 0 and id < COUNT) else false

static func is_fluid(id: int) -> bool:
	return _pass_of[id] == PASS_FLUID if (id >= 0 and id < COUNT) else false

static func is_emissive(id: int) -> bool:
	return _emissive_of[id] == 1 if (id >= 0 and id < COUNT) else false

static func get_face_layer(id: int, face_dir: int) -> int:
	# face_dir: 0=+Y top, 1=-Y bottom, 2..5=sides
	if id < 0 or id >= COUNT:
		return 0
	if face_dir == 0:
		return _top_layer[id]
	if face_dir == 1:
		return _bot_layer[id]
	return _side_layer[id]

static func get_texture_array() -> Texture2DArray:
	if _cached_tex_array != null:
		return _cached_tex_array
	var path := "res://worldgen_v2/data/textures/hytale_layers_64.png"
	var raw_bytes := FileAccess.get_file_as_bytes(path)
	var strip := Image.new()
	if raw_bytes.size() > 0:
		strip.load_png_from_buffer(raw_bytes)
	else:
		var res_tex: Texture2D = load(path)
		if res_tex != null:
			strip = res_tex.get_image()
	if strip.is_empty():
		push_error("VoxelIds: failed to load Hytale Texture2DArray strip at " + path)
		return Texture2DArray.new()

	var layer_w: int = strip.get_width()
	var n_layers: int = strip.get_height() / layer_w
	var slices: Array[Image] = []
	for i in range(n_layers):
		var sl := Image.create(layer_w, layer_w, false, Image.FORMAT_RGBA8)
		sl.blit_rect(strip, Rect2i(0, i * layer_w, layer_w, layer_w), Vector2i.ZERO)
		slices.append(sl)

	var tarr := Texture2DArray.new()
	tarr.create_from_images(slices)
	_cached_tex_array = tarr
	return tarr
