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
	# [id, pt_name, color_hex, rarity, atk_sword, pick_pow, mine_spd, crit, kb, ore_id, ore_qty, style]
	["wood",     "Madeira",    "#B88952", "common",    9, 1, 1.00, 0.04, 3.6, "wood",         4, "rustic"],
	["stone",    "Pedra",      "#9CA4AE", "common",   12, 2, 1.25, 0.05, 4.0, "stone",        4, "chipped"],
	["copper",   "Cobre",      "#DF7D3E", "common",   15, 2, 1.48, 0.06, 4.3, "ore_copper",   4, "leaf"],
	["tin",      "Estanho",    "#B5AD86", "common",   17, 2, 1.60, 0.07, 4.5, "ore_tin",      4, "leaf"],
	["iron",     "Ferro",      "#C2C7CE", "uncommon", 21, 3, 1.90, 0.08, 4.9, "ore_iron",     5, "broad"],
	["lead",     "Chumbo",     "#6A7D94", "uncommon", 24, 3, 2.02, 0.09, 5.2, "ore_lead",     5, "broad"],
	["silver",   "Prata",      "#DCE6F2", "uncommon", 28, 4, 2.32, 0.11, 5.4, "ore_silver",   5, "knight"],
	["tungsten", "Tungstenio", "#8EBA9B", "rare",     31, 4, 2.52, 0.12, 5.7, "ore_tungsten", 5, "knight"],
	["gold",     "Ouro",       "#F6CE4B", "rare",     36, 5, 2.90, 0.14, 6.0, "ore_gold",     6, "royal"],
	["platinum", "Platina",    "#CBE2FA", "rare",     40, 5, 3.12, 0.16, 6.3, "ore_platinum", 6, "royal"],
	["demonite", "Demonita",   "#8A54F2", "epic",     47, 6, 3.70, 0.19, 6.8, "ore_demonite", 6, "cursed"],
	["crimtane", "Carmim",     "#E83C4E", "epic",     51, 6, 3.90, 0.20, 7.1, "ore_crimtane", 6, "cursed"],
	["demogu",   "Demogu",     "#E838F4", "epic",     66, 7, 4.75, 0.26, 8.4, "ore_demogu",   7, "demogu"],
]

static func ensure_catalog() -> void:
	if _catalog_built:
		return
	_catalog_built = true
	ITEMS = {
		# Raw, gathered & mob-drop materials
		"wood":           {"name": "Madeira",               "kind": "block",  "stack": 99, "rarity": "common",   "col": "#9E6E3B", "icon": "wood"},
		"oak_planks":     {"name": "Tabuas de Carvalho",    "kind": "block",  "stack": 99, "rarity": "common",   "col": "#B8844A", "icon": "planks"},
		"stick":          {"name": "Graveto",               "kind": "mat",    "stack": 99, "rarity": "common",   "col": "#9B7344", "icon": "stick"},
		"stone":          {"name": "Pedra",                 "kind": "block",  "stack": 99, "rarity": "common",   "col": "#8A929C", "icon": "stone"},
		"cobble_brick":   {"name": "Tijolo de Pedra",       "kind": "block",  "stack": 99, "rarity": "common",   "col": "#9AA2AE", "icon": "brick"},
		"dirt":           {"name": "Terra",                 "kind": "block",  "stack": 99, "rarity": "common",   "col": "#7C5A3C", "icon": "block"},
		"sand":           {"name": "Areia",                 "kind": "block",  "stack": 99, "rarity": "common",   "col": "#DEC68C", "icon": "block"},
		"leaves":         {"name": "Folhagem",              "kind": "block",  "stack": 99, "rarity": "common",   "col": "#4A8C38", "icon": "fiber"},
		"coal":           {"name": "Carvao",                "kind": "mat",    "stack": 99, "rarity": "common",   "col": "#3C3E44", "icon": "coal"},
		"fiber":          {"name": "Fibra Vegetal",         "kind": "mat",    "stack": 99, "rarity": "common",   "col": "#8FB86A", "icon": "fiber"},
		"gel":            {"name": "Gel de Slime",          "kind": "mat",    "stack": 99, "rarity": "common",   "col": "#48C2E8", "icon": "gel"},
		"leather":        {"name": "Couro Curtido",         "kind": "mat",    "stack": 99, "rarity": "common",   "col": "#9C6238", "icon": "leather"},
		"spider_silk":    {"name": "Teia de Aranha",        "kind": "mat",    "stack": 99, "rarity": "uncommon", "col": "#E6EEF8", "icon": "silk"},
		"venom_gland":    {"name": "Glandula de Veneno",    "kind": "mat",    "stack": 99, "rarity": "uncommon", "col": "#68D848", "icon": "venom"},
		"bone":           {"name": "Osso Antigo",           "kind": "mat",    "stack": 99, "rarity": "common",   "col": "#ECE6D4", "icon": "bone"},
		"feather":        {"name": "Pena Azul",             "kind": "mat",    "stack": 99, "rarity": "common",   "col": "#58A8F2", "icon": "feather"},
		"glass_bottle":   {"name": "Frasco de Vidro",       "kind": "mat",    "stack": 99, "rarity": "common",   "col": "#B8E4F8", "icon": "bottle"},
		"demogu_shard":   {"name": "Estilhaco de Demogu",   "kind": "mat",    "stack": 99, "rarity": "epic",     "col": "#E838F4", "icon": "demogu_shard"},
		"abyssal_core":   {"name": "Nucleo Abissal",        "kind": "mat",    "stack": 30, "rarity": "epic",     "col": "#FF48E8", "icon": "abyssal_core"},
		"ammo_shell":     {"name": "Cartucho Abissal",      "kind": "ammo",   "stack": 99, "rarity": "rare",     "col": "#E8A63A", "icon": "shell"},
		"gold_coin":      {"name": "Moeda de Ouro",         "kind": "mat",    "stack": 999,"rarity": "uncommon", "col": "#F6CE4B", "icon": "coin"},
		"coin_silver":    {"name": "Moeda de Prata",        "kind": "mat",    "stack": 999,"rarity": "common",   "col": "#D8E4F0", "icon": "coin"},
		"coin_copper":    {"name": "Moeda de Cobre",        "kind": "mat",    "stack": 999,"rarity": "common",   "col": "#DF8648", "icon": "coin"},
		"ruby_gem":       {"name": "Rubi Bruto",            "kind": "mat",    "stack": 99, "rarity": "rare",     "col": "#F03854", "icon": "gem"},
		"amethyst_gem":   {"name": "Ametista Luminosa",     "kind": "mat",    "stack": 99, "rarity": "rare",     "col": "#B858F8", "icon": "gem"},
		# New Citadel & Construction Blocks
		"demogu_brick":   {"name": "Tijolo de Demogu",      "kind": "block",  "stack": 99, "rarity": "epic",     "col": "#56386E", "icon": "demogu_brick"},
		"demogu_wall":    {"name": "Muro Abissal",          "kind": "block",  "stack": 99, "rarity": "epic",     "col": "#482B5E", "icon": "demogu_brick"},
		"magma_stone":    {"name": "Rocha de Magma",        "kind": "block",  "stack": 99, "rarity": "rare",     "col": "#F86C24", "icon": "magma_stone"},
		"citadel_pillar": {"name": "Pilar da Cidadela",     "kind": "block",  "stack": 99, "rarity": "epic",     "col": "#7C3CA8", "icon": "demogu_brick"},
		# Foods (Raw + Cooked via Furnace/Campfire!)
		"mushroom":       {"name": "Cogumelo Vermelho",     "kind": "food",   "stack": 30, "rarity": "common",   "col": "#D84238", "icon": "mushroom", "heal": 14, "hunger": 14},
		"apple":          {"name": "Maca Silvestre",        "kind": "food",   "stack": 30, "rarity": "common",   "col": "#D84838", "icon": "apple",    "heal": 18, "hunger": 20},
		"raw_beef":       {"name": "Carne Crua de Vaca",    "kind": "food",   "stack": 30, "rarity": "common",   "col": "#C8484A", "icon": "meat_raw", "heal": 10, "hunger": 16},
		"cooked_steak":   {"name": "Bife Assado",           "kind": "food",   "stack": 30, "rarity": "uncommon", "col": "#9C4E28", "icon": "steak",    "heal": 46, "hunger": 50, "stamina": 35, "buff": "well_fed", "buff_dur": 45.0},
		"raw_poultry":    {"name": "Ave Crua",              "kind": "food",   "stack": 30, "rarity": "common",   "col": "#E4A898", "icon": "meat_raw", "heal": 8,  "hunger": 14},
		"roasted_bird":   {"name": "Ave Assada",            "kind": "food",   "stack": 30, "rarity": "common",   "col": "#C47634", "icon": "steak",    "heal": 32, "hunger": 40, "stamina": 25},
		"bread":          {"name": "Pao Assado",            "kind": "food",   "stack": 30, "rarity": "common",   "col": "#D8A252", "icon": "bread",    "heal": 28, "hunger": 34, "stamina": 20},
		"berry_jam":      {"name": "Geleia de Frutas",      "kind": "food",   "stack": 30, "rarity": "uncommon", "col": "#C82858", "icon": "jam",      "heal": 26, "hunger": 28, "stamina": 45},
		"hearty_stew":    {"name": "Ensopado do Explorador","kind": "food",   "stack": 20, "rarity": "rare",     "col": "#D47832", "icon": "stew",     "heal": 68, "hunger": 70, "stamina": 60, "buff": "regen", "buff_dur": 22.0},
		"golden_apple":   {"name": "Maca Dourada",          "kind": "food",   "stack": 16, "rarity": "epic",     "col": "#F8D246", "icon": "golden_apple", "heal": 85, "hunger": 85, "stamina": 80, "buff": "ironskin", "buff_dur": 25.0},
		# Drinkable Potions (1P Drinking animation + Buffs!)
		"potion_hp":      {"name": "Pocao de Vida",         "kind": "potion", "stack": 20, "rarity": "uncommon", "col": "#F03E58", "icon": "potion",   "heal": 55},
		"potion_swift":   {"name": "Pocao de Velocidade",   "kind": "potion", "stack": 20, "rarity": "uncommon", "col": "#38D4F8", "icon": "potion",   "buff": "swiftness", "buff_dur": 28.0},
		"potion_iron":    {"name": "Pocao Pele de Ferro",   "kind": "potion", "stack": 20, "rarity": "rare",     "col": "#E6C24C", "icon": "potion",   "buff": "ironskin",  "buff_dur": 38.0},
		"potion_fire_res":{"name": "Pocao Anti-Lava",       "kind": "potion", "stack": 20, "rarity": "rare",     "col": "#FF7828", "icon": "potion",   "buff": "fire_res",  "buff_dur": 50.0},
		"potion_mana":    {"name": "Pocao Arcana",          "kind": "potion", "stack": 20, "rarity": "uncommon", "col": "#6E58FF", "icon": "potion",   "stamina": 90},
		# Throwable Splash Potions & Terraria Mining Bombs!
		"splash_fire":    {"name": "Frasco de Fogo",        "kind": "throwable", "stack": 20, "rarity": "rare",     "col": "#FF5E1C", "icon": "splash", "atk": 32, "effect": "burn",   "radius": 3.4},
		"splash_poison":  {"name": "Frasco de Veneno",      "kind": "throwable", "stack": 20, "rarity": "uncommon", "col": "#5AE038", "icon": "splash", "atk": 22, "effect": "poison", "radius": 3.6},
		"splash_heal":    {"name": "Pocao Curativa Jogavel","kind": "throwable", "stack": 20, "rarity": "rare",     "col": "#FF6A92", "icon": "splash", "heal": 45, "atk": 34, "effect": "holy_heal", "radius": 3.6},
		"bomb_demogu":    {"name": "Bomba de Mineracao",    "kind": "throwable", "stack": 25, "rarity": "rare",     "col": "#38364A", "icon": "bomb",   "atk": 52, "effect": "bomb",   "radius": 2.6},
		# Signature Ranged & Magic Weapons (Terraria x Hytale!)
		"slingshot_wood":   {"name": "Estilingue de Madeira",     "kind": "slingshot", "stack": 1, "rarity": "common", "col": "#A67642", "icon": "slingshot", "atk": 18, "speed": 1.25, "crit": 0.14},
		"slingshot_demogu": {"name": "Estilingue de Demogu",      "kind": "slingshot", "stack": 1, "rarity": "epic",   "col": "#E838F4", "icon": "slingshot", "atk": 46, "speed": 1.65, "crit": 0.30},
		"staff_demogu":     {"name": "Cajado Abissal de Demogu",  "kind": "staff",     "stack": 1, "rarity": "epic",   "col": "#F042FF", "icon": "staff",     "atk": 48, "speed": 1.50, "crit": 0.22, "mana_cost": 16},
		"shotgun_demogu":   {"name": "Escopeta Abissal de Demogu","kind": "shotgun",   "stack": 1, "rarity": "epic",   "col": "#D842E8", "icon": "shotgun",   "atk": 18, "pellets": 6, "mag": 2, "speed": 1.20, "crit": 0.20},
		# 10 Terraria Starter Ores + Deep Abyssal DEMOGU ORE!
		"ore_copper":     {"name": "Minerio de Cobre",      "kind": "ore",    "stack": 99, "rarity": "common",   "col": "#DF7D3E", "icon": "ore"},
		"ore_tin":        {"name": "Minerio de Estanho",    "kind": "ore",    "stack": 99, "rarity": "common",   "col": "#B5AD86", "icon": "ore"},
		"ore_iron":       {"name": "Minerio de Ferro",      "kind": "ore",    "stack": 99, "rarity": "uncommon", "col": "#C2C7CE", "icon": "ore"},
		"ore_lead":       {"name": "Minerio de Chumbo",     "kind": "ore",    "stack": 99, "rarity": "uncommon", "col": "#6A7D94", "icon": "ore"},
		"ore_silver":     {"name": "Minerio de Prata",      "kind": "ore",    "stack": 99, "rarity": "uncommon", "col": "#DCE6F2", "icon": "ore"},
		"ore_tungsten":   {"name": "Minerio de Tungstenio", "kind": "ore",    "stack": 99, "rarity": "rare",     "col": "#8EBA9B", "icon": "ore"},
		"ore_gold":       {"name": "Minerio de Ouro",       "kind": "ore",    "stack": 99, "rarity": "rare",     "col": "#F6CE4B", "icon": "ore"},
		"ore_platinum":   {"name": "Minerio de Platina",    "kind": "ore",    "stack": 99, "rarity": "rare",     "col": "#CBE2FA", "icon": "ore"},
		"ore_demonite":   {"name": "Minerio de Demonita",   "kind": "ore",    "stack": 99, "rarity": "epic",     "col": "#8A54F2", "icon": "ore"},
		"ore_crimtane":   {"name": "Minerio de Carmim",     "kind": "ore",    "stack": 99, "rarity": "epic",     "col": "#E83C4E", "icon": "ore"},
		"ore_demogu":     {"name": "Minerio de Demogu",     "kind": "ore",    "stack": 99, "rarity": "epic",     "col": "#E838F4", "icon": "demogu_ore"},
		# Placeable Survival Stations, Lighting & 3D Minecart Rails!
		"torch":          {"name": "Tocha",                 "kind": "torch",  "stack": 99, "rarity": "common",   "col": "#FF9E3A", "icon": "torch"},
		"demogu_torch":   {"name": "Tocha de Demogu",       "kind": "torch",  "stack": 99, "rarity": "epic",     "col": "#E848FF", "icon": "demogu_torch"},
		"campfire":       {"name": "Fogueira",              "kind": "place",  "stack": 10, "rarity": "common",   "col": "#FF762C", "icon": "campfire"},
		"workbench":      {"name": "Bancada de Trabalho",   "kind": "place",  "stack": 10, "rarity": "uncommon", "col": "#B67C42", "icon": "workbench"},
		"furnace":        {"name": "Fornalha",              "kind": "place",  "stack": 10, "rarity": "uncommon", "col": "#7C828C", "icon": "furnace"},
		"anvil":          {"name": "Bigorna",               "kind": "place",  "stack": 10, "rarity": "uncommon", "col": "#687280", "icon": "anvil"},
		"alchemy_table":  {"name": "Mesa de Alquimia",      "kind": "place",  "stack": 10, "rarity": "rare",     "col": "#9858E8", "icon": "alchemy_table"},
		"chest":          {"name": "Bau de Madeira",        "kind": "place",  "stack": 10, "rarity": "common",   "col": "#A46E3C", "icon": "chest"},
		"rail_item":      {"name": "Trilho de Mina",        "kind": "place",  "stack": 99, "rarity": "uncommon", "col": "#8A96A8", "icon": "rail"},
		"minecart_item":  {"name": "Carrinho de Mina",      "kind": "place",  "stack": 5,  "rarity": "rare",     "col": "#768292", "icon": "minecart"},
	}

	# Survival, Cooking, Alchemy, Stations, Building & Special Weapon Recipes (station-gated!)
	RECIPES = [
		# Basic Survival (Hand / Workbench)
		{"out": "stick",          "qty": 4, "cat": "sobrev",   "station": "",          "req": {"wood": 1}},
		{"out": "oak_planks",     "qty": 4, "cat": "blocos",   "station": "",          "req": {"wood": 1}},
		{"out": "cobble_brick",   "qty": 4, "cat": "blocos",   "station": "workbench", "req": {"stone": 2}},
		{"out": "demogu_brick",   "qty": 4, "cat": "blocos",   "station": "furnace",   "req": {"stone": 4, "demogu_shard": 1}},
		{"out": "torch",          "qty": 4, "cat": "sobrev",   "station": "",          "req": {"stick": 1, "coal": 1}},
		{"out": "torch",          "qty": 3, "cat": "sobrev",   "station": "",          "req": {"stick": 1, "gel": 1}},
		{"out": "demogu_torch",   "qty": 4, "cat": "sobrev",   "station": "",          "req": {"stick": 1, "demogu_shard": 1}},
		{"out": "campfire",       "qty": 1, "cat": "sobrev",   "station": "",          "req": {"wood": 4, "stone": 3}},
		{"out": "glass_bottle",   "qty": 3, "cat": "sobrev",   "station": "furnace",   "req": {"sand": 3, "coal": 1}},
		{"out": "rail_item",      "qty": 8, "cat": "blocos",   "station": "anvil",     "req": {"ingot_iron": 2, "wood": 2}},
		{"out": "minecart_item",  "qty": 1, "cat": "blocos",   "station": "anvil",     "req": {"ingot_iron": 5, "wood": 3}},
		# Stations (Progression Gates!)
		{"out": "workbench",      "qty": 1, "cat": "blocos",   "station": "",          "req": {"wood": 4}},
		{"out": "furnace",        "qty": 1, "cat": "blocos",   "station": "workbench", "req": {"stone": 10, "coal": 2, "wood": 2}},
		{"out": "anvil",          "qty": 1, "cat": "blocos",   "station": "workbench", "req": {"ingot_iron": 5}},
		{"out": "alchemy_table",  "qty": 1, "cat": "blocos",   "station": "workbench", "req": {"wood": 6, "glass_bottle": 3, "amethyst_gem": 1}},
		{"out": "chest",          "qty": 1, "cat": "blocos",   "station": "workbench", "req": {"oak_planks": 8, "ingot_iron": 1}},
		# Cooking & Alchemy (Furnace / Campfire / Alchemy Table)
		{"out": "cooked_steak",   "qty": 1, "cat": "alquimia", "station": "cook",      "req": {"raw_beef": 1, "coal": 1}},
		{"out": "roasted_bird",   "qty": 1, "cat": "alquimia", "station": "cook",      "req": {"raw_poultry": 1}},
		{"out": "bread",          "qty": 1, "cat": "alquimia", "station": "cook",      "req": {"fiber": 3}},
		{"out": "berry_jam",      "qty": 2, "cat": "alquimia", "station": "cook",      "req": {"apple": 2, "glass_bottle": 1}},
		{"out": "hearty_stew",    "qty": 1, "cat": "alquimia", "station": "cook",      "req": {"cooked_steak": 1, "mushroom": 2, "apple": 1}},
		{"out": "golden_apple",   "qty": 1, "cat": "alquimia", "station": "anvil",     "req": {"apple": 1, "ingot_gold": 3}},
		{"out": "potion_hp",      "qty": 2, "cat": "alquimia", "station": "alchemy",   "req": {"glass_bottle": 1, "gel": 2, "mushroom": 2}},
		{"out": "potion_swift",   "qty": 2, "cat": "alquimia", "station": "alchemy",   "req": {"glass_bottle": 1, "feather": 2, "fiber": 2}},
		{"out": "potion_iron",    "qty": 2, "cat": "alquimia", "station": "alchemy",   "req": {"glass_bottle": 1, "ore_iron": 2, "mushroom": 1}},
		{"out": "potion_fire_res","qty": 2, "cat": "alquimia", "station": "alchemy",   "req": {"glass_bottle": 1, "magma_stone": 1, "gel": 2}},
		{"out": "potion_mana",    "qty": 2, "cat": "alquimia", "station": "alchemy",   "req": {"glass_bottle": 1, "amethyst_gem": 1, "gel": 1}},
		{"out": "splash_fire",    "qty": 3, "cat": "alquimia", "station": "alchemy",   "req": {"glass_bottle": 1, "coal": 3, "gel": 2}},
		{"out": "splash_poison",  "qty": 3, "cat": "alquimia", "station": "alchemy",   "req": {"glass_bottle": 1, "venom_gland": 2, "spider_silk": 1}},
		{"out": "splash_heal",    "qty": 2, "cat": "alquimia", "station": "alchemy",   "req": {"potion_hp": 1, "amethyst_gem": 1}},
		{"out": "bomb_demogu",    "qty": 3, "cat": "armas",    "station": "anvil",     "req": {"ingot_iron": 2, "coal": 3, "gel": 2}},
		# Special Ranged, Magic & Demogu Arsenal!
		{"out": "slingshot_wood",   "qty": 1,  "cat": "armas", "station": "workbench", "req": {"wood": 4, "fiber": 4, "leather": 1}},
		{"out": "ammo_shell",       "qty": 12, "cat": "armas", "station": "anvil",     "req": {"ingot_copper": 1, "coal": 2, "demogu_shard": 1}},
		{"out": "slingshot_demogu", "qty": 1,  "cat": "armas", "station": "anvil",     "req": {"ingot_demogu": 4, "spider_silk": 4, "demogu_shard": 3}},
		{"out": "staff_demogu",     "qty": 1,  "cat": "armas", "station": "anvil",     "req": {"ingot_demogu": 5, "abyssal_core": 2, "amethyst_gem": 2}},
		{"out": "shotgun_demogu",   "qty": 1,  "cat": "armas", "station": "anvil",     "req": {"ingot_demogu": 6, "ingot_iron": 4, "abyssal_core": 2, "wood": 3}},
	]

	for t in MATERIAL_TIERS:
		var tid: String = t[0]
		var tname: String = t[1]
		var col: String = t[2]
		var rar: String = t[3]
		var atk: int = t[4]
		var ppow: int = t[5]
		var mspd: float = t[6]
		var crit_c: float = t[7]
		var kb_v: float = t[8]
		var mat_id: String = t[9]
		var mqty: int = t[10]
		var mstyle: String = t[11]

		var craft_mat := mat_id
		if tid != "wood" and tid != "stone":
			var ing_id := "ingot_" + tid
			var ing_icon := "demogu_ingot" if tid == "demogu" else "ingot"
			ITEMS[ing_id] = {"name": "Barra de " + tname, "kind": "ingot", "stack": 99, "rarity": rar, "col": col, "icon": ing_icon}
			var smelt_req := {mat_id: (3 if tid == "demogu" else 2), "coal": (2 if ppow >= 6 else 1)}
			RECIPES.append({"out": ing_id, "qty": 1, "cat": "barras", "station": "furnace", "req": smelt_req})
			craft_mat = ing_id

		var sw_id := "sword_" + tid
		var pk_id := "pickaxe_" + tid
		var ax_id := "axe_" + tid
		var sh_id := "shovel_" + tid

		var sw_title := "Montante de " + tname if tid == "demogu" else ("Espada de " + tname)
		ITEMS[sw_id] = {"name": sw_title,              "kind": "sword",   "stack": 1, "rarity": rar, "col": col, "icon": "sword",   "atk": atk,              "power": ppow, "speed": mspd, "crit": crit_c, "kb": kb_v, "style": mstyle}
		ITEMS[pk_id] = {"name": "Picareta de " + tname,"kind": "pickaxe", "stack": 1, "rarity": rar, "col": col, "icon": "pickaxe", "atk": int(atk * 0.55),  "power": ppow, "speed": mspd, "crit": crit_c * 0.5, "kb": kb_v * 0.7, "style": mstyle}
		ITEMS[ax_id] = {"name": "Machado de " + tname, "kind": "axe",     "stack": 1, "rarity": rar, "col": col, "icon": "axe",     "atk": int(atk * 0.82),  "power": ppow, "speed": mspd, "crit": crit_c * 0.75, "kb": kb_v * 0.9, "style": mstyle}
		ITEMS[sh_id] = {"name": "Pa de " + tname,      "kind": "shovel",  "stack": 1, "rarity": rar, "col": col, "icon": "shovel",  "atk": int(atk * 0.45),  "power": ppow, "speed": mspd, "crit": crit_c * 0.4, "kb": kb_v * 0.6, "style": mstyle}

		var bar_sw := mqty if (tid == "wood" or tid == "stone") else maxi(2, mqty - 1)
		var bar_pk := mqty if (tid == "wood" or tid == "stone") else maxi(3, mqty - 1)
		var bar_ax := maxi(2, bar_pk - 1)
		var bar_sh := maxi(1, bar_ax - 1)

		var req_sw := {craft_mat: bar_sw, "stick": 2}
		var req_pk := {craft_mat: bar_pk, "stick": 3}
		var req_ax := {craft_mat: bar_ax, "stick": 3}
		var req_sh := {craft_mat: bar_sh, "stick": 2}
		if ppow >= 4:
			req_sw["leather"] = 1
			req_pk["fiber"] = 2
		if tid == "demogu":
			req_sw["abyssal_core"] = 1
			req_pk["demogu_shard"] = 3

		var st_req := "workbench" if ppow <= 2 else "anvil"
		RECIPES.append({"out": sw_id, "qty": 1, "cat": "espada",   "station": st_req, "req": req_sw})
		RECIPES.append({"out": pk_id, "qty": 1, "cat": "picareta", "station": st_req, "req": req_pk})
		RECIPES.append({"out": ax_id, "qty": 1, "cat": "machado",  "station": st_req, "req": req_ax})
		RECIPES.append({"out": sh_id, "qty": 1, "cat": "pa",       "station": st_req, "req": req_sh})

	# Terraria-inspired full Armor Sets (Wood -> Copper -> Iron -> Silver -> Gold -> Demonite -> Crimtane -> DEMOGU!)
	var armor_tiers: Array = [
		["wood",     "Madeira",  "#B88952", "common",   "wood",           1, "workbench"],
		["copper",   "Cobre",    "#DF7D3E", "common",   "ingot_copper",   3, "workbench"],
		["iron",     "Ferro",    "#C2C7CE", "uncommon", "ingot_iron",     5, "anvil"],
		["silver",   "Prata",    "#DCE6F2", "uncommon", "ingot_silver",   7, "anvil"],
		["gold",     "Ouro",     "#F6CE4B", "rare",     "ingot_gold",    10, "anvil"],
		["demonite", "Demonita", "#8A54F2", "epic",     "ingot_demonite",14, "anvil"],
		["crimtane", "Carmim",   "#E83C4E", "epic",     "ingot_crimtane",16, "anvil"],
		["demogu",   "Demogu",   "#E838F4", "epic",     "ingot_demogu",  21, "anvil"],
	]
	for at in armor_tiers:
		var tid: String = at[0]
		var tname: String = at[1]
		var col: String = at[2]
		var rar: String = at[3]
		var mat_id: String = at[4]
		var bdef: int = at[5]
		var ast: String = at[6]
		var q_mul: int = 2 if tid == "wood" else 1

		var helm_id := "helmet_" + tid
		var chest_id := "chest_" + tid
		var legs_id := "legs_" + tid
		var boots_id := "boots_" + tid

		ITEMS[helm_id]  = {"name": "Elmo de " + tname,     "kind": "armor", "stack": 1, "rarity": rar, "col": col, "icon": "helmet",     "def": bdef,                   "armor_slot": 0}
		ITEMS[chest_id] = {"name": "Peitoral de " + tname, "kind": "armor", "stack": 1, "rarity": rar, "col": col, "icon": "chestplate", "def": bdef + maxi(1, bdef >> 1), "armor_slot": 1}
		ITEMS[legs_id]  = {"name": "Grevas de " + tname,   "kind": "armor", "stack": 1, "rarity": rar, "col": col, "icon": "leggings",   "def": bdef,                   "armor_slot": 2}
		ITEMS[boots_id] = {"name": "Botas de " + tname,    "kind": "armor", "stack": 1, "rarity": rar, "col": col, "icon": "boots",      "def": maxi(1, bdef - 1),      "armor_slot": 3}

		var req_h := {mat_id: 4 * q_mul}
		var req_c := {mat_id: 7 * q_mul}
		var req_l := {mat_id: 5 * q_mul}
		var req_b := {mat_id: 3 * q_mul}
		if tid == "wood":
			req_c["fiber"] = 3
		elif tid == "demonite" or tid == "crimtane":
			req_c["gel"] = 4
		elif tid == "demogu":
			req_c["abyssal_core"] = 2
			req_h["demogu_shard"] = 2
		RECIPES.append({"out": helm_id,  "qty": 1, "cat": "armadura", "station": ast, "req": req_h})
		RECIPES.append({"out": chest_id, "qty": 1, "cat": "armadura", "station": ast, "req": req_c})
		RECIPES.append({"out": legs_id,  "qty": 1, "cat": "armadura", "station": ast, "req": req_l})
		RECIPES.append({"out": boots_id, "qty": 1, "cat": "armadura", "station": ast, "req": req_b})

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
		"shadows": not OS.has_feature("mobile"),
		"render_dist": 3,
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
	_init_empty_survival_inventory()

var world_inventories: Dictionary = {} # world_id -> {hotbar, backpack, armor}

func _init_empty_survival_inventory() -> void:
	ensure_catalog()
	hotbar.clear()
	for _h in range(9):
		hotbar.append(null)
	backpack.clear()
	for _i in range(27):
		backpack.append(null)
	armor = [null, null, null, null]
	selected_hotbar = 0

func _init_creative_inventory() -> void:
	ensure_catalog()
	hotbar = [
		{"id": "sword_iron",   "qty": 1},
		{"id": "pickaxe_gold", "qty": 1},
		{"id": "axe_iron",     "qty": 1},
		{"id": "shovel_iron",  "qty": 1},
		{"id": "torch",        "qty": 32},
		{"id": "oak_planks",   "qty": 64},
		{"id": "cobble_brick", "qty": 64},
		{"id": "workbench",    "qty": 1},
		{"id": "campfire",     "qty": 2},
	]
	backpack.clear()
	for _i in range(27):
		backpack.append(null)
	armor = [null, null, null, null]
	selected_hotbar = 0

func load_or_init_world_inventory(world_id: String, mode: String) -> void:
	active_world_id = world_id
	if mode == "Criativo":
		_init_creative_inventory()
		return
	if world_inventories.has(world_id) and typeof(world_inventories[world_id]) == TYPE_DICTIONARY:
		var saved: Dictionary = world_inventories[world_id] as Dictionary
		var sh: Array = saved.get("hotbar", [])
		var sb: Array = saved.get("backpack", [])
		var sa: Array = saved.get("armor", [])
		if sh.size() == 9 and sb.size() == 27 and sa.size() == 4:
			hotbar = sh.duplicate(true)
			backpack = sb.duplicate(true)
			armor = sa.duplicate(true)
			selected_hotbar = clampi(int(saved.get("selected_hotbar", 0)), 0, 8)
			return
	_init_empty_survival_inventory()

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

static func get_station_label(st: String) -> String:
	match st:
		"workbench": return "Bancada"
		"furnace":   return "Fornalha"
		"anvil":     return "Bigorna"
		"alchemy":   return "Mesa de Alquimia ou Bancada"
		"cook":      return "Fornalha ou Fogueira"
		_:           return "Maos"

func has_station(st_req: String, nearby_stations: Array[String] = []) -> bool:
	if st_req == "" or nearby_stations.has("all"):
		return true
	if st_req == "cook":
		return nearby_stations.has("furnace") or nearby_stations.has("campfire")
	if st_req == "alchemy":
		return nearby_stations.has("alchemy_table") or nearby_stations.has("workbench")
	return nearby_stations.has(st_req)

func can_craft(recipe: Dictionary, nearby_stations: Array[String] = []) -> bool:
	var st_req := String(recipe.get("station", ""))
	if st_req != "" and not has_station(st_req, nearby_stations):
		return false
	var req: Dictionary = recipe["req"]
	for k in req.keys():
		if count_item(String(k)) < int(req[k]):
			return false
	return true

func craft_recipe(recipe: Dictionary, nearby_stations: Array[String] = []) -> bool:
	if not can_craft(recipe, nearby_stations):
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
	if active_world_id != "":
		world_inventories[active_world_id] = {
			"hotbar": hotbar.duplicate(true),
			"backpack": backpack.duplicate(true),
			"armor": armor.duplicate(true),
			"selected_hotbar": selected_hotbar,
		}
	var payload := {
		"schema_ver": 3,
		"account": account,
		"avatar": avatar,
		"presets": presets,
		"worlds": worlds,
		"active_world_id": active_world_id,
		"settings": settings,
		"world_inventories": world_inventories,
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
	if int(d.get("schema_ver", 1)) >= 3 and d.has("world_inventories") and typeof(d["world_inventories"]) == TYPE_DICTIONARY:
		world_inventories = (d["world_inventories"] as Dictionary).duplicate(true)
