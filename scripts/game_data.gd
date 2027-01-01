class_name GameData
extends RefCounted

# =========================================================================
# TERARIUM — PERSISTENT PROFILE, ACCOUNT, AVATAR, WORLDS, SETTINGS & ITEMS!
# Saves cleanly to user://terarium_profile.json (zero fake cloud stubs!)
# =========================================================================

const SAVE_PATH := "user://terarium_profile.json"

# 16 curated Hytale-inspired swatch colors (rich fantasy + vibrant accents!)
const PALETTE_SKIN: Array[Color] = [
	Color("#F9D8C0"), Color("#F2C29E"), Color("#E4A87E"), Color("#CE8D63"),
	Color("#B0714A"), Color("#8C5435"), Color("#683D26"), Color("#4B2B1C"),
	Color("#D8E6C6"), Color("#B6C8E6"), Color("#D4B8DF"), Color("#A8D8CE"),
]

const PALETTE_COLORS: Array[Color] = [
	Color("#2C2019"), Color("#5C3A22"), Color("#8F5528"), Color("#DC7A24"),
	Color("#E6C25A"), Color("#B8362E"), Color("#9B2E4A"), Color("#D4629C"),
	Color("#7D44B8"), Color("#3B5DC4"), Color("#2E6D8C"), Color("#2E8F64"),
	Color("#589E36"), Color("#7E8A98"), Color("#CFD8E4"), Color("#F4EDE0"),
]

const PALETTE_EYES: Array[Color] = [
	Color("#349CE8"), Color("#2A74C8"), Color("#2FA86E"), Color("#68B838"),
	Color("#D8962E"), Color("#7A4A28"), Color("#9856D8"), Color("#D84A6E"),
	Color("#34C8C8"), Color("#5A687A"), Color("#E86634"), Color("#E2C64A"),
]

const HAIR_NAMES := ["Aventureiro", "Longo Solto", "Rabo Alto", "Cacheado", "Curto Bob", "Trancas"]
const BEARD_NAMES := ["Nenhuma", "Cavanhaque", "Barba Cheia", "Barba Pirata"]
const TOP_NAMES := ["Flanela Xadrez", "Tunica Ranger", "Casaco Arcano", "Peitoral Ferro"]
const PANTS_NAMES := ["Calca Explorador", "Calca Jeans", "Saia Pregueada", "Grevas Ferro"]
const BOOT_NAMES := ["Bota com Pele", "Bota de Couro", "Tenis Urbano", "Botas de Ferro"]
const HAT_NAMES := ["Nenhum", "Chapeu Palha", "Gorro Tricot", "Oculos Vapor", "Chapeu Mago", "Coroa Flores"]
const ACC_NAMES := ["Nenhum", "Oculos Redondo", "Cachecol", "Capa Ranger", "Manto Real"]

# Terraria 10 Starter Ores + Workbench + Sword/Pickaxe/Axe/Shovel Catalog!
static var ITEMS: Dictionary = {}
static var RECIPES: Array = []
static var _catalog_built := false

const MATERIAL_TIERS: Array = [
	# [id, pt_name, color_hex, rarity, atk_sword, pick_pow, mine_spd, ore_id, ore_qty]
	["wood",     "Madeira",    "#B88952", "common",   10, 1, 1.0, "wood",         4],
	["stone",    "Pedra",      "#9CA4AE", "common",   13, 1, 1.25,"stone",        4],
	["copper",   "Cobre",      "#DF7D3E", "common",   16, 1, 1.5, "ore_copper",   4],
	["tin",      "Estanho",    "#B5AD86", "common",   18, 1, 1.6, "ore_tin",      4],
	["iron",     "Ferro",      "#C2C7CE", "uncommon", 22, 2, 1.9, "ore_iron",     5],
	["lead",     "Chumbo",     "#6A7D94", "uncommon", 24, 2, 2.0, "ore_lead",     5],
	["silver",   "Prata",      "#DCE6F2", "uncommon", 28, 2, 2.3, "ore_silver",   5],
	["tungsten", "Tungstenio", "#8EBA9B", "rare",     31, 3, 2.5, "ore_tungsten", 5],
	["gold",     "Ouro",       "#F6CE4B", "rare",     36, 3, 2.9, "ore_gold",     6],
	["platinum", "Platina",    "#CBE2FA", "rare",     40, 3, 3.1, "ore_platinum", 6],
	["demonite", "Demonita",   "#8A54F2", "epic",     48, 4, 3.7, "ore_demonite", 6],
	["crimtane", "Carmim",     "#E83C4E", "epic",     52, 4, 3.9, "ore_crimtane", 6],
]

static func ensure_catalog() -> void:
	if _catalog_built:
		return
	_catalog_built = true
	ITEMS = {
		# Raw & gathered materials
		"wood":         {"name": "Madeira",              "kind": "mat",    "stack": 99, "rarity": "common",   "col": "#9E6E3B", "icon": "wood"},
		"stick":        {"name": "Graveto",              "kind": "mat",    "stack": 99, "rarity": "common",   "col": "#9B7344", "icon": "stick"},
		"stone":        {"name": "Pedra",                "kind": "mat",    "stack": 99, "rarity": "common",   "col": "#8A929C", "icon": "stone"},
		"dirt":         {"name": "Terra",                "kind": "block",  "stack": 99, "rarity": "common",   "col": "#7C5A3C", "icon": "block"},
		"sand":         {"name": "Areia",                "kind": "block",  "stack": 99, "rarity": "common",   "col": "#DEC68C", "icon": "block"},
		"leaves":       {"name": "Folhagem",             "kind": "block",  "stack": 99, "rarity": "common",   "col": "#4A8C38", "icon": "fiber"},
		"coal":         {"name": "Carvao",               "kind": "mat",    "stack": 99, "rarity": "common",   "col": "#3C3E44", "icon": "coal"},
		"fiber":        {"name": "Fibra Vegetal",        "kind": "mat",    "stack": 99, "rarity": "common",   "col": "#8FB86A", "icon": "fiber"},
		"gel":          {"name": "Gel de Slime",         "kind": "mat",    "stack": 99, "rarity": "common",   "col": "#48C2E8", "icon": "gel"},
		"mushroom":     {"name": "Cogumelo Vermelho",    "kind": "food",   "stack": 30, "rarity": "common",   "col": "#D84238", "icon": "mushroom", "heal": 15},
		"apple":        {"name": "Maca Silvestre",       "kind": "food",   "stack": 30, "rarity": "common",   "col": "#D84838", "icon": "apple",    "heal": 20},
		"bread":        {"name": "Pao Assado",           "kind": "food",   "stack": 30, "rarity": "common",   "col": "#D8A252", "icon": "bread",    "heal": 30},
		"potion_hp":    {"name": "Pocao de Vida",        "kind": "potion", "stack": 20, "rarity": "uncommon", "col": "#F04258", "icon": "potion",   "heal": 50},
		# 10 Terraria Starter Ores
		"ore_copper":   {"name": "Minerio de Cobre",     "kind": "ore",    "stack": 99, "rarity": "common",   "col": "#DF7D3E", "icon": "ore"},
		"ore_tin":      {"name": "Minerio de Estanho",   "kind": "ore",    "stack": 99, "rarity": "common",   "col": "#B5AD86", "icon": "ore"},
		"ore_iron":     {"name": "Minerio de Ferro",     "kind": "ore",    "stack": 99, "rarity": "uncommon", "col": "#C2C7CE", "icon": "ore"},
		"ore_lead":     {"name": "Minerio de Chumbo",    "kind": "ore",    "stack": 99, "rarity": "uncommon", "col": "#6A7D94", "icon": "ore"},
		"ore_silver":   {"name": "Minerio de Prata",     "kind": "ore",    "stack": 99, "rarity": "uncommon", "col": "#DCE6F2", "icon": "ore"},
		"ore_tungsten": {"name": "Minerio de Tungstenio","kind": "ore",    "stack": 99, "rarity": "rare",     "col": "#8EBA9B", "icon": "ore"},
		"ore_gold":     {"name": "Minerio de Ouro",      "kind": "ore",    "stack": 99, "rarity": "rare",     "col": "#F6CE4B", "icon": "ore"},
		"ore_platinum": {"name": "Minerio de Platina",   "kind": "ore",    "stack": 99, "rarity": "rare",     "col": "#CBE2FA", "icon": "ore"},
		"ore_demonite": {"name": "Minerio de Demonita",  "kind": "ore",    "stack": 99, "rarity": "epic",     "col": "#8A54F2", "icon": "ore"},
		"ore_crimtane": {"name": "Minerio de Carmim",    "kind": "ore",    "stack": 99, "rarity": "epic",     "col": "#E83C4E", "icon": "ore"},
		# Placeable survival stations & lighting
		"torch":        {"name": "Tocha",                "kind": "torch",  "stack": 99, "rarity": "common",   "col": "#FF9E3A", "icon": "torch"},
		"campfire":     {"name": "Fogueira",             "kind": "place",  "stack": 10, "rarity": "common",   "col": "#FF762C", "icon": "campfire"},
		"workbench":    {"name": "Bancada de Trabalho",  "kind": "place",  "stack": 10, "rarity": "uncommon", "col": "#B67C42", "icon": "workbench"},
		"furnace":      {"name": "Fornalha",             "kind": "place",  "stack": 10, "rarity": "uncommon", "col": "#7C828C", "icon": "furnace"},
		"anvil":        {"name": "Bigorna",              "kind": "place",  "stack": 10, "rarity": "uncommon", "col": "#687280", "icon": "anvil"},
		"chest":        {"name": "Bau de Madeira",       "kind": "place",  "stack": 10, "rarity": "common",   "col": "#A46E3C", "icon": "chest"},
	}

	# Survival, Stations, Lighting & Consumables recipes
	RECIPES = [
		{"out": "stick",     "qty": 4, "cat": "sobrev", "req": {"wood": 1}},
		{"out": "torch",     "qty": 4, "cat": "sobrev", "req": {"stick": 1, "coal": 1}},
		{"out": "torch",     "qty": 3, "cat": "sobrev", "req": {"stick": 1, "gel": 1}},
		{"out": "campfire",  "qty": 1, "cat": "sobrev", "req": {"wood": 4, "stone": 3, "coal": 2}},
		{"out": "bread",     "qty": 1, "cat": "sobrev", "req": {"fiber": 3}},
		{"out": "potion_hp", "qty": 1, "cat": "sobrev", "req": {"gel": 2, "mushroom": 1}},
		{"out": "workbench", "qty": 1, "cat": "bancada", "req": {"wood": 6, "stick": 4}},
		{"out": "furnace",   "qty": 1, "cat": "bancada", "req": {"stone": 8, "coal": 2, "wood": 2}},
		{"out": "anvil",     "qty": 1, "cat": "bancada", "req": {"ingot_iron": 5}},
		{"out": "chest",     "qty": 1, "cat": "bancada", "req": {"wood": 8, "ingot_iron": 1}},
	]

	for t in MATERIAL_TIERS:
		var tid: String = t[0]
		var tname: String = t[1]
		var col: String = t[2]
		var rar: String = t[3]
		var atk: int = t[4]
		var ppow: int = t[5]
		var mspd: float = t[6]
		var mat_id: String = t[7]
		var mqty: int = t[8]

		var craft_mat := mat_id
		if tid != "wood" and tid != "stone":
			var ing_id := "ingot_" + tid
			ITEMS[ing_id] = {"name": "Barra de " + tname, "kind": "ingot", "stack": 99, "rarity": rar, "col": col, "icon": "ingot"}
			RECIPES.append({"out": ing_id, "qty": 1, "cat": "barras", "req": {mat_id: 2, "coal": 1}})
			craft_mat = ing_id

		var sw_id := "sword_" + tid
		var pk_id := "pickaxe_" + tid
		var ax_id := "axe_" + tid
		var sh_id := "shovel_" + tid

		ITEMS[sw_id] = {"name": "Espada de " + tname,   "kind": "sword",   "stack": 1, "rarity": rar, "col": col, "icon": "sword",   "atk": atk,              "power": ppow, "speed": mspd}
		ITEMS[pk_id] = {"name": "Picareta de " + tname, "kind": "pickaxe", "stack": 1, "rarity": rar, "col": col, "icon": "pickaxe", "atk": int(atk * 0.55),  "power": ppow, "speed": mspd}
		ITEMS[ax_id] = {"name": "Machado de " + tname,  "kind": "axe",     "stack": 1, "rarity": rar, "col": col, "icon": "axe",     "atk": int(atk * 0.80),  "power": ppow, "speed": mspd}
		ITEMS[sh_id] = {"name": "Pa de " + tname,       "kind": "shovel",  "stack": 1, "rarity": rar, "col": col, "icon": "shovel",  "atk": int(atk * 0.45),  "power": ppow, "speed": mspd}

		var bar_sw := mqty if (tid == "wood" or tid == "stone") else maxi(2, mqty - 1)
		var bar_pk := mqty if (tid == "wood" or tid == "stone") else maxi(3, mqty - 1)
		var bar_ax := maxi(2, bar_pk - 1)
		var bar_sh := maxi(1, bar_ax - 1)

		var req_sw := {craft_mat: bar_sw, "stick": 2}
		var req_pk := {craft_mat: bar_pk, "stick": 3}
		var req_ax := {craft_mat: bar_ax, "stick": 3}
		var req_sh := {craft_mat: bar_sh, "stick": 2}
		if ppow >= 3:
			req_sw["fiber"] = 2
			req_pk["fiber"] = 2

		RECIPES.append({"out": sw_id, "qty": 1, "cat": "espada",   "req": req_sw})
		RECIPES.append({"out": pk_id, "qty": 1, "cat": "picareta", "req": req_pk})
		RECIPES.append({"out": ax_id, "qty": 1, "cat": "machado",  "req": req_ax})
		RECIPES.append({"out": sh_id, "qty": 1, "cat": "pa",       "req": req_sh})

	# Terraria-inspired full Armor Sets (Helmet, Chestplate, Leggings, Boots) with real DEF stats!
	var armor_tiers: Array = [
		# [tid, pt_name, col, rar, mat_id, base_def]
		["wood",     "Madeira",  "#B88952", "common",   "wood",           1],
		["copper",   "Cobre",    "#DF7D3E", "common",   "ingot_copper",   3],
		["iron",     "Ferro",    "#C2C7CE", "uncommon", "ingot_iron",     5],
		["silver",   "Prata",    "#DCE6F2", "uncommon", "ingot_silver",   7],
		["gold",     "Ouro",     "#F6CE4B", "rare",     "ingot_gold",     9],
		["demonite", "Demonita", "#8A54F2", "epic",     "ingot_demonite", 13],
		["crimtane", "Carmim",   "#E83C4E", "epic",     "ingot_crimtane", 15],
	]
	for at in armor_tiers:
		var tid: String = at[0]
		var tname: String = at[1]
		var col: String = at[2]
		var rar: String = at[3]
		var mat_id: String = at[4]
		var bdef: int = at[5]
		var q_mul: int = 2 if tid == "wood" else 1

		var helm_id := "helmet_" + tid
		var chest_id := "chest_" + tid
		var legs_id := "legs_" + tid
		var boots_id := "boots_" + tid

		ITEMS[helm_id]  = {"name": "Elmo de " + tname,     "kind": "armor", "stack": 1, "rarity": rar, "col": col, "icon": "helmet",     "def": bdef,                "armor_slot": 0}
		ITEMS[chest_id] = {"name": "Peitoral de " + tname, "kind": "armor", "stack": 1, "rarity": rar, "col": col, "icon": "chestplate", "def": bdef + maxi(1, bdef >> 1), "armor_slot": 1}
		ITEMS[legs_id]  = {"name": "Grevas de " + tname,   "kind": "armor", "stack": 1, "rarity": rar, "col": col, "icon": "leggings",   "def": bdef,                "armor_slot": 2}
		ITEMS[boots_id] = {"name": "Botas de " + tname,    "kind": "armor", "stack": 1, "rarity": rar, "col": col, "icon": "boots",      "def": maxi(1, bdef - 1),   "armor_slot": 3}

		var req_h := {mat_id: 4 * q_mul}
		var req_c := {mat_id: 7 * q_mul}
		var req_l := {mat_id: 5 * q_mul}
		var req_b := {mat_id: 3 * q_mul}
		if tid == "wood":
			req_c["fiber"] = 3
		elif tid == "demonite" or tid == "crimtane":
			req_c["gel"] = 4
		RECIPES.append({"out": helm_id,  "qty": 1, "cat": "armadura", "req": req_h})
		RECIPES.append({"out": chest_id, "qty": 1, "cat": "armadura", "req": req_c})
		RECIPES.append({"out": legs_id,  "qty": 1, "cat": "armadura", "req": req_l})
		RECIPES.append({"out": boots_id, "qty": 1, "cat": "armadura", "req": req_b})

var account: Dictionary = {}
var avatar: Dictionary = {}
var presets: Array = []
var worlds: Array = []
var settings: Dictionary = {}
var active_world_id: String = ""

# Live Player Inventory State (27 backpack + 9 hotbar + 4 armor)
var hotbar: Array = []
var backpack: Array = []
var armor: Array = []
var selected_hotbar: int = 0

func _init() -> void:
	ensure_catalog()
	_init_defaults()
	load_profile()

func _init_defaults() -> void:
	account = {
		"username": "Kaelos",
		"title": "Explorador de Orbis",
		"email": "local@terarium.orbis",
		"crest_color": "#349CE8",
		"registered": true,
		"play_minutes": 0,
	}
	avatar = default_avatar()
	presets = [
		default_avatar(),
		{
			"name": "Aventureira",
			"skin_idx": 1, "hair_style": 1, "hair_color": 0, "eye_color": 0,
			"beard_style": 0, "top_style": 1, "top_color": 10, "pants_style": 2,
			"pants_color": 10, "boot_style": 0, "boot_color": 1, "hat_style": 0,
			"hat_color": 4, "acc_style": 2, "acc_color": 5, "height_scale": 0.99,
		},
		{
			"name": "Arcanista",
			"skin_idx": 0, "hair_style": 2, "hair_color": 7, "eye_color": 6,
			"beard_style": 0, "top_style": 2, "top_color": 9, "pants_style": 2,
			"pants_color": 8, "boot_style": 0, "boot_color": 0, "hat_style": 4,
			"hat_color": 8, "acc_style": 4, "acc_color": 8, "height_scale": 0.98,
		},
		{
			"name": "Cavaleiro",
			"skin_idx": 3, "hair_style": 0, "hair_color": 14, "eye_color": 0,
			"beard_style": 2, "top_style": 3, "top_color": 14, "pants_style": 3,
			"pants_color": 13, "boot_style": 3, "boot_color": 13, "hat_style": 3,
			"hat_color": 3, "acc_style": 4, "acc_color": 5, "height_scale": 1.04,
		},
		{
			"name": "Viajante",
			"skin_idx": 4, "hair_style": 3, "hair_color": 4, "eye_color": 4,
			"beard_style": 1, "top_style": 0, "top_color": 5, "pants_style": 1,
			"pants_color": 9, "boot_style": 2, "boot_color": 15, "hat_style": 2,
			"hat_color": 5, "acc_style": 2, "acc_color": 4, "height_scale": 1.0,
		},
	]
	worlds = [
		{
			"id": "w_default_1",
			"name": "Vale Esmeralda",
			"seed": 1337,
			"mode": "Aventura",
			"zone": "Zona 1 - Prado Esmeralda",
			"created_at": "2026-12-29",
		},
		{
			"id": "w_default_2",
			"name": "Picos de Borea",
			"seed": 88421,
			"mode": "Criativo",
			"zone": "Zona 3 - Tundra Gelada",
			"created_at": "2026-12-29",
		},
	]
	active_world_id = "w_default_1"
	settings = {
		"shadows": true,
		"render_dist": 5,
		"fov": 60.0,
		"sensitivity": 1.0,
		"auto_climb": true,
		"show_fps": true,
		"show_coords": false,
		"master_vol": 0.85,
		"music_vol": 0.70,
		"sfx_vol": 0.90,
		"hud_scale": 1.0,
	}
	_init_starter_inventory()

func _init_starter_inventory() -> void:
	ensure_catalog()
	# Starter Terraria/Hytale adventurer kit: Tools + TORCHES for dark nights + Workbench + survival mats!
	hotbar = [
		{"id": "sword_copper",   "qty": 1},
		{"id": "pickaxe_copper", "qty": 1},
		{"id": "axe_copper",     "qty": 1},
		{"id": "shovel_copper",  "qty": 1},
		{"id": "torch",          "qty": 12},
		{"id": "workbench",      "qty": 1},
		{"id": "potion_hp",      "qty": 3},
		{"id": "dirt",           "qty": 32},
		{"id": "wood",           "qty": 24},
	]
	backpack.clear()
	for _i in range(27):
		backpack.append(null)
	backpack[0] = {"id": "stone",    "qty": 24}
	backpack[1] = {"id": "stick",    "qty": 12}
	backpack[2] = {"id": "sand",     "qty": 16}
	backpack[3] = {"id": "coal",     "qty": 10}
	backpack[4] = {"id": "fiber",    "qty": 8}
	backpack[5] = {"id": "gel",      "qty": 6}
	backpack[6] = {"id": "mushroom", "qty": 4}
	backpack[7] = {"id": "ore_iron", "qty": 8}
	backpack[8] = {"id": "ore_gold", "qty": 6}
	armor = [null, null, null, null]

static func default_avatar() -> Dictionary:
	# Iconic Hytale adventurer look matching user's reference v8ng2y.jpg!
	return {
		"name": "Aventureiro",
		"skin_idx": 1,
		"hair_style": 0,
		"hair_color": 2,
		"eye_color": 0,
		"beard_style": 0,
		"top_style": 0,
		"top_color": 3,
		"pants_style": 0,
		"pants_color": 1,
		"boot_style": 0,
		"boot_color": 0,
		"hat_style": 0,
		"hat_color": 3,
		"acc_style": 0,
		"acc_color": 10,
		"height_scale": 1.0,
	}

func randomize_avatar(rng_seed: int) -> Dictionary:
	var h := absi(rng_seed * 1664525 + 1013904223)
	var pick := func(mod_v: int, salt: int) -> int:
		return absi((h ^ (salt * 2654435761)) >> 3) % mod_v
	return {
		"name": String(avatar.get("name", "Aventureiro")),
		"skin_idx": pick.call(8, 1),
		"hair_style": pick.call(HAIR_NAMES.size(), 2),
		"hair_color": pick.call(PALETTE_COLORS.size(), 3),
		"eye_color": pick.call(PALETTE_EYES.size(), 4),
		"beard_style": pick.call(BEARD_NAMES.size(), 5) if pick.call(3, 19) == 0 else 0,
		"top_style": pick.call(TOP_NAMES.size(), 6),
		"top_color": pick.call(PALETTE_COLORS.size(), 7),
		"pants_style": pick.call(PANTS_NAMES.size(), 8),
		"pants_color": pick.call(PALETTE_COLORS.size(), 9),
		"boot_style": pick.call(BOOT_NAMES.size(), 10),
		"boot_color": pick.call(8, 11),
		"hat_style": pick.call(HAT_NAMES.size(), 12) if pick.call(2, 23) == 0 else 0,
		"hat_color": pick.call(PALETTE_COLORS.size(), 13),
		"acc_style": pick.call(ACC_NAMES.size(), 14),
		"acc_color": pick.call(PALETTE_COLORS.size(), 15),
		"height_scale": 0.96 + float(pick.call(9, 16)) * 0.01,
	}

func create_world(w_name: String, w_seed: int, w_mode: String, w_zone: String) -> Dictionary:
	var clean_name := w_name.strip_edges()
	if clean_name == "":
		clean_name = "Mundo #%d" % (worlds.size() + 1)
	var entry := {
		"id": "w_%d_%d" % [Time.get_ticks_msec(), worlds.size()],
		"name": clean_name,
		"seed": w_seed,
		"mode": w_mode,
		"zone": w_zone,
		"created_at": Time.get_date_string_from_system(),
	}
	worlds.push_front(entry)
	active_world_id = String(entry["id"])
	save_profile()
	return entry

func delete_world(wid: String) -> void:
	for i in range(worlds.size() - 1, -1, -1):
		if String((worlds[i] as Dictionary).get("id", "")) == wid:
			worlds.remove_at(i)
	if worlds.is_empty():
		create_world("Vale Esmeralda", 1337, "Aventura", "Zona 1 - Prado Esmeralda")
	elif active_world_id == wid:
		active_world_id = String((worlds[0] as Dictionary)["id"])
	save_profile()

func get_active_world() -> Dictionary:
	for w in worlds:
		if String((w as Dictionary).get("id", "")) == active_world_id:
			return w as Dictionary
	return worlds[0] as Dictionary

func get_selected_item_id() -> String:
	if selected_hotbar >= 0 and selected_hotbar < hotbar.size() and hotbar[selected_hotbar] != null:
		return String((hotbar[selected_hotbar] as Dictionary).get("id", ""))
	return ""

func count_item(item_id: String) -> int:
	var total := 0
	for arr in [hotbar, backpack]:
		for s in arr:
			if s != null and String((s as Dictionary).get("id", "")) == item_id:
				total += int((s as Dictionary).get("qty", 0))
	return total

func can_craft(recipe: Dictionary) -> bool:
	var req: Dictionary = recipe["req"]
	for k in req.keys():
		if count_item(String(k)) < int(req[k]):
			return false
	return true

func craft_recipe(recipe: Dictionary) -> bool:
	if not can_craft(recipe):
		return false
	var req: Dictionary = recipe["req"]
	for k in req.keys():
		_consume_item(String(k), int(req[k]))
	add_item(String(recipe["out"]), int(recipe["qty"]))
	return true

func _consume_item(item_id: String, qty: int) -> void:
	var rem := qty
	for arr in [backpack, hotbar]:
		for i in range(arr.size()):
			if rem <= 0:
				return
			var s = arr[i]
			if s != null and String((s as Dictionary).get("id", "")) == item_id:
				var take := mini(rem, int((s as Dictionary)["qty"]))
				(s as Dictionary)["qty"] = int((s as Dictionary)["qty"]) - take
				rem -= take
				if int((s as Dictionary)["qty"]) <= 0:
					arr[i] = null

func add_item(item_id: String, qty: int) -> void:
	if not ITEMS.has(item_id):
		return
	var max_s: int = int((ITEMS[item_id] as Dictionary).get("stack", 1))
	var rem := qty
	if max_s > 1:
		for arr in [hotbar, backpack]:
			for s in arr:
				if rem <= 0:
					return
				if s != null and String((s as Dictionary)["id"]) == item_id:
					var space := max_s - int((s as Dictionary)["qty"])
					if space > 0:
						var put := mini(space, rem)
						(s as Dictionary)["qty"] = int((s as Dictionary)["qty"]) + put
						rem -= put
	for arr in [hotbar, backpack]:
		for i in range(arr.size()):
			if rem <= 0:
				return
			if arr[i] == null:
				var put := mini(max_s, rem)
				arr[i] = {"id": item_id, "qty": put}
				rem -= put

func get_total_attack() -> int:
	var base := 10
	var id := get_selected_item_id()
	if id != "" and ITEMS.has(id):
		base += int((ITEMS[id] as Dictionary).get("atk", 0))
	return base

func get_total_defense() -> int:
	var def := 12
	for s in armor:
		if s != null and ITEMS.has(String((s as Dictionary)["id"])):
			def += int((ITEMS[String((s as Dictionary)["id"])] as Dictionary).get("def", 0))
	return def

func save_profile() -> void:
	var payload := {
		"account": account,
		"avatar": avatar,
		"presets": presets,
		"worlds": worlds,
		"active_world_id": active_world_id,
		"settings": settings,
	}
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(payload, "\t"))
		f.close()

func load_profile() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var txt := FileAccess.get_file_as_string(SAVE_PATH)
	var parsed = JSON.parse_string(txt)
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var d: Dictionary = parsed
	if d.has("account") and typeof(d["account"]) == TYPE_DICTIONARY:
		account.merge(d["account"] as Dictionary, true)
	if d.has("avatar") and typeof(d["avatar"]) == TYPE_DICTIONARY:
		avatar.merge(d["avatar"] as Dictionary, true)
	if d.has("presets") and typeof(d["presets"]) == TYPE_ARRAY and not (d["presets"] as Array).is_empty():
		presets = d["presets"] as Array
	if d.has("worlds") and typeof(d["worlds"]) == TYPE_ARRAY and not (d["worlds"] as Array).is_empty():
		worlds = d["worlds"] as Array
	if d.has("active_world_id"):
		active_world_id = String(d["active_world_id"])
	if d.has("settings") and typeof(d["settings"]) == TYPE_DICTIONARY:
		settings.merge(d["settings"] as Dictionary, true)
