class_name GameplaySystems
extends Node3D

# =========================================================================
# TERARIUM — UNIFIED MINING, 3D WORKBENCH, HYTALE COMBAT & DAMAGE NUMBERS!
# - Live voxel raycast selection wireframe + progressive block breaking
# - Tool-type effectiveness (Pickaxe/Axe/Shovel) & Pickaxe Power vs Terraria Ores
# - 3D Workbench prop at spawn + placeable Workbench blocks
# - Hytale 3-hit melee combo hit detection, knockback, mob HP, loot drops
# - Hostile mob counter-attacks & floating 3D combat damage numbers!
# =========================================================================

var hero: RockHero
var chunk_manager: ChunkManager
var pixel_enemies: PixelEnemies
var dynamic_grass_ref: DynamicGrass
var game_data: GameData
var hud: GameHUD
var inventory_ui: InventoryUI
var minecart_sys: MinecartSystem
var _citadel_populated := false
var _animated_chests: Array[Dictionary] = []
var _citadel_lights: Array[Node3D] = []

var _sel_box: MeshInstance3D
var _crack_box: MeshInstance3D
var _crack_mats: Array[StandardMaterial3D] = []
var _mine_target: Vector3i = Vector3i(999999, 999999, 999999)
var _mine_target_kind := "" # "voxel" | "tree" | "prop" | "flora"
var _mine_tree_key := Vector2i(999999, 999999)
var _mine_tree_idx := -1
var _mine_prop_idx := -1
var _mine_flora_cell := Vector2i(999999, 999999)
var _mine_progress := 0.0
var _mine_chip_timer := 0.0
var _mine_swing_timer := 0.0
var _hitstop_t := 0.0
var attack_held := false
var _mob_hp: Dictionary = {} # instance_id -> {hp, max_hp, cd}
var _mob_bars: Dictionary = {} # instance_id -> Node3D
var _float_texts: Array[Dictionary] = [] # active floating labels
var _float_pool: Array[Label3D] = []
var _debris_bursts: Array[Dictionary] = [] # active particle nodes
var _debris_pool: Array[CPUParticles3D] = []
var _debris_mesh: BoxMesh
var _ground_drops: Array[Dictionary] = [] # real physical 3D textured items resting on voxel ground!
var _drop_pool: Array[Node3D] = []
var _drop_card_mesh: QuadMesh
var _drop_block_mesh: BoxMesh
var _drop_mats: Dictionary = {} # item_id -> StandardMaterial3D (cached ItemIcons 64x64 sprite!)
var _drop_shadow_mesh: PlaneMesh
var _drop_shadow_mat: StandardMaterial3D
var _ambient_motes: CPUParticles3D
var _ambient_mat: StandardMaterial3D
var _workbench_props: Array[Node3D] = []
var _placed_props: Array[Dictionary] = [] # [{node, kind, pos, radius, height}]
var _projectiles: Array[Dictionary] = [] # 3D pellets, magma orbs, slingshot shards, splash flasks, bombs, enemy bolts!
var _shells: Array[Dictionary] = [] # spinning physical ejected brass shotgun shells!
var _mob_dots: Dictionary = {} # instance_id -> {burn_t, poison_t, tick_t, root, e}
var _shared_prop_mat: StandardMaterial3D
var _shared_ember_mat: StandardMaterial3D
var _shared_flame_mat: StandardMaterial3D
var _soft_circle_tex: ImageTexture
var _shared_cozy_fire_mat: ShaderMaterial

func _get_soft_circle_tex() -> ImageTexture:
	if _soft_circle_tex == null:
		var sz := 32
		var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
		var c := float(sz - 1) * 0.5
		for y in range(sz):
			for x in range(sz):
				var dx := (float(x) - c) / c
				var dy := (float(y) - c) / c
				var d := sqrt(dx * dx + dy * dy)
				var a := clampf(1.0 - smoothstep(0.18, 1.0, d), 0.0, 1.0)
				img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a * a))
		_soft_circle_tex = ImageTexture.create_from_image(img)
	return _soft_circle_tex

func _get_cozy_fire_mat() -> ShaderMaterial:
	if _shared_cozy_fire_mat == null:
		_shared_cozy_fire_mat = ShaderMaterial.new()
		_shared_cozy_fire_mat.shader = load("res://shaders/cozy_fire.gdshader")
	return _shared_cozy_fire_mat

func _get_prop_mat() -> StandardMaterial3D:
	if _shared_prop_mat == null:
		_shared_prop_mat = StandardMaterial3D.new()
		_shared_prop_mat.albedo_texture = load("res://assets/textures/hytale_props_atlas.png")
		_shared_prop_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		_shared_prop_mat.vertex_color_use_as_albedo = true
		_shared_prop_mat.roughness = 0.88
		_shared_prop_mat.metallic = 0.0
	return _shared_prop_mat

func _get_ember_atlas_mat() -> StandardMaterial3D:
	if _shared_ember_mat == null:
		_shared_ember_mat = StandardMaterial3D.new()
		_shared_ember_mat.albedo_texture = load("res://assets/textures/hytale_props_atlas.png")
		_shared_ember_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		_shared_ember_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_shared_ember_mat.vertex_color_use_as_albedo = true
	return _shared_ember_mat

func _get_flame_mat() -> StandardMaterial3D:
	if _shared_flame_mat == null:
		_shared_flame_mat = StandardMaterial3D.new()
		_shared_flame_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_shared_flame_mat.albedo_color = Color(1.0, 0.82, 0.34)
	return _shared_flame_mat

func _is_block_drop(item_id: String) -> bool:
	var info: Dictionary = GameData.ITEMS.get(item_id, {})
	var k := String(info.get("kind", ""))
	var ic := String(info.get("icon", ""))
	return k == "block" or k == "ore" or ic in ["wood", "stone", "planks", "brick", "demogu_brick", "magma_stone", "furnace", "chest"]

func _get_drop_icon_mat(item_id: String, fallback_col: Color) -> StandardMaterial3D:
	if _drop_mats.has(item_id):
		return _drop_mats[item_id] as StandardMaterial3D
	var mat := StandardMaterial3D.new()
	var tex: Texture2D = ItemIcons.get_icon(item_id)
	mat.albedo_texture = tex
	mat.albedo_color = Color.WHITE if tex != null else fallback_col
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	if _is_block_drop(item_id):
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
		mat.roughness = 0.88
		mat.metallic = 0.0
	else:
		# Crisp Terraria x Hytale pixel-art ground sprite card: unshaded true colors (zero white additive washout!) + Y-billboard so never vanishes edge-on!
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		mat.alpha_scissor_threshold = 0.35
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_drop_mats[item_id] = mat
	return mat

const HOSTILE_TYPES := {
	"zelda_slime": 8,
	"crystal_crab": 10,
	"retro_zombie": 14,
	"skeleton_crossbow": 15,
	"floating_scarecrow": 16,
	"cave_spider": 16,
	"demogu_skulker": 20,
	"demogu_screecher": 19,
	"demogu_sentry": 26,
	"mech_golem": 22,
}

const MOB_MAX_HP := {
	"zelda_slime": 45,
	"zelda_cow": 55,
	"zelda_fox": 40,
	"zelda_bird": 24,
	"crystal_crab": 65,
	"retro_zombie": 78,
	"skeleton_crossbow": 72,
	"floating_scarecrow": 90,
	"cave_spider": 88,
	"demogu_skulker": 125,
	"demogu_screecher": 115,
	"demogu_sentry": 190,
	"mech_golem": 240,
}

func setup(p_hero: RockHero, p_cm: ChunkManager, p_enemies: PixelEnemies, p_data: GameData, p_hud: GameHUD, p_inv: InventoryUI, p_grass: DynamicGrass = null) -> void:
	hero = p_hero
	chunk_manager = p_cm
	pixel_enemies = p_enemies
	dynamic_grass_ref = p_grass
	game_data = p_data
	hud = p_hud
	inventory_ui = p_inv

	_init_pools()
	_init_ambient_motes()
	_build_selection_box()
	_build_crack_overlay()
	# Place a handsome 3D Hytale Workbench right beside the spawn meadow!
	var wb_x := hero.position.x + 2.6
	var wb_z := hero.position.z - 1.8
	var wb_y := chunk_manager.sample_height_fast(wb_x, wb_z)
	spawn_workbench_prop(Vector3(wb_x, wb_y, wb_z))

	hero.melee_attack_executed.connect(_on_melee_attack)
	hero.ranged_weapon_fired.connect(_on_ranged_weapon_fired)
	hero.shotgun_shells_ejected.connect(_on_shotgun_shells_ejected)
	hero.mine_action_requested.connect(_on_mine_block)
	hero.use_action_requested.connect(_on_use_or_place)
	if pixel_enemies != null:
		pixel_enemies.enemy_attack_hit.connect(apply_enemy_hit_to_hero)
		pixel_enemies.enemy_projectile_fired.connect(spawn_enemy_projectile)
	hero.player_damaged.connect(func(amt: int, reason: String):
		if hud != null:
			hud.flash_damage(amt, reason)
		if amt > 0:
			spawn_damage_number(hero.position + Vector3(0.0, 2.05, 0.0), "-%d" % amt, Color("#FF5A5A"))
	)

func _get_dynamic_grass() -> DynamicGrass:
	if dynamic_grass_ref == null and get_parent() != null:
		dynamic_grass_ref = get_parent().get_node_or_null("HytaleFloraCarpet") as DynamicGrass
	return dynamic_grass_ref

func _init_ambient_motes() -> void:
	# Soft glowing Hytale meadow pollen by day, warm golden fireflies at night (billboard circles, zero square boxes!)
	_ambient_motes = CPUParticles3D.new()
	_ambient_motes.name = "AmbientFantasyMotes"
	var q := QuadMesh.new()
	q.size = Vector2(0.11, 0.11)
	_ambient_mat = StandardMaterial3D.new()
	_ambient_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ambient_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ambient_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_ambient_mat.albedo_texture = _get_soft_circle_tex()
	_ambient_mat.albedo_color = Color(1.0, 0.94, 0.62, 0.68)
	_ambient_motes.mesh = q
	_ambient_motes.material_override = _ambient_mat
	_ambient_motes.amount = 18
	_ambient_motes.lifetime = 5.5
	_ambient_motes.preprocess = 2.0
	_ambient_motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_ambient_motes.emission_box_extents = Vector3(13.0, 3.4, 13.0)
	_ambient_motes.direction = Vector3(0.2, 0.35, 0.1)
	_ambient_motes.spread = 180.0
	_ambient_motes.initial_velocity_min = 0.14
	_ambient_motes.initial_velocity_max = 0.45
	_ambient_motes.gravity = Vector3(0.0, 0.05, 0.0)
	_ambient_motes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ambient_motes)

func _create_drop_node() -> Node3D:
	var root := Node3D.new()
	root.visible = false
	var card := MeshInstance3D.new()
	card.name = "Cube"
	card.mesh = _drop_card_mesh
	card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(card)
	var sh := MeshInstance3D.new()
	sh.name = "Shadow"
	sh.mesh = _drop_shadow_mesh
	sh.material_override = _drop_shadow_mat
	sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(sh)
	add_child(root)
	return root

func _init_pools() -> void:
	_debris_mesh = BoxMesh.new()
	_debris_mesh.size = Vector3(0.09, 0.09, 0.09)
	_drop_card_mesh = QuadMesh.new()
	_drop_card_mesh.size = Vector2(0.54, 0.54)
	_drop_block_mesh = BoxMesh.new()
	_drop_block_mesh.size = Vector3(0.30, 0.30, 0.30)
	_drop_shadow_mesh = PlaneMesh.new()
	_drop_shadow_mesh.size = Vector2(0.44, 0.44)
	_drop_shadow_mat = StandardMaterial3D.new()
	_drop_shadow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_drop_shadow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_drop_shadow_mat.albedo_texture = _get_soft_circle_tex()
	_drop_shadow_mat.albedo_color = Color(0.04, 0.08, 0.12, 0.42)

	for _k in range(28):
		_drop_pool.append(_create_drop_node())
	for _i in range(6):
		var p := CPUParticles3D.new()
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		p.mesh = _debris_mesh
		p.material_override = mat
		p.amount = 16
		p.one_shot = true
		p.explosiveness = 0.94
		p.lifetime = 0.46
		p.direction = Vector3(0.0, 1.0, 0.0)
		p.spread = 80.0
		p.gravity = Vector3(0.0, -14.0, 0.0)
		p.emitting = false
		p.visible = false
		add_child(p)
		_debris_pool.append(p)
	for _j in range(6):
		var lbl := Label3D.new()
		lbl.font_size = 42
		lbl.outline_size = 10
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.no_depth_test = true
		lbl.visible = false
		add_child(lbl)
		_float_pool.append(lbl)

func _build_crack_overlay() -> void:
	# Generate 5 crisp pixel-art block cracking textures (stages 1..5)
	_crack_mats.clear()
	var rng := RandomNumberGenerator.new()
	for stage in range(5):
		var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
		img.fill(Color(0, 0, 0, 0))
		rng.seed = 4200 + stage * 131
		var cracks := (stage + 1) * 3
		for c in range(cracks):
			var px := 7 + rng.randi_range(-2, 2)
			var py := 7 + rng.randi_range(-2, 2)
			var len_steps := 4 + stage * 2
			var dx := rng.randi_range(-1, 1)
			var dy := rng.randi_range(-1, 1)
			if dx == 0 and dy == 0: dx = 1
			for s in range(len_steps):
				if px >= 0 and px < 16 and py >= 0 and py < 16:
					img.set_pixel(px, py, Color(0.04, 0.03, 0.02, 0.94))
					if px + 1 < 16:
						img.set_pixel(px + 1, py, Color(0.08, 0.06, 0.04, 0.82))
					if stage >= 2 and py + 1 < 16:
						img.set_pixel(px, py + 1, Color(0.06, 0.04, 0.03, 0.72))
				px += dx if rng.randf() < 0.7 else rng.randi_range(-1, 1)
				py += dy if rng.randf() < 0.7 else rng.randi_range(-1, 1)
		var tex := ImageTexture.create_from_image(img)
		var m := StandardMaterial3D.new()
		m.albedo_texture = tex
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.no_depth_test = false
		_crack_mats.append(m)

	var bm := BoxMesh.new()
	bm.size = Vector3(1.022, 1.022, 1.022)
	_crack_box = MeshInstance3D.new()
	_crack_box.name = "VoxelCrackOverlay"
	_crack_box.mesh = bm
	_crack_box.visible = false
	_crack_box.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_crack_box)

func _spawn_debris_burst(world_pos: Vector3, col: Color, amount := 12, speed := 3.6) -> void:
	var p: CPUParticles3D
	if not _debris_pool.is_empty():
		p = _debris_pool.pop_back()
	else:
		p = CPUParticles3D.new()
		var mat_new := StandardMaterial3D.new()
		mat_new.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		p.mesh = _debris_mesh
		p.material_override = mat_new
		p.one_shot = true
		p.explosiveness = 0.94
		p.lifetime = 0.46
		p.direction = Vector3(0.0, 1.0, 0.0)
		p.spread = 80.0
		p.gravity = Vector3(0.0, -14.0, 0.0)
		add_child(p)
	var mat := p.material_override as StandardMaterial3D
	if mat != null:
		mat.albedo_color = col
	p.amount = clampi(amount, 4, 24)
	p.initial_velocity_min = speed * 0.45
	p.initial_velocity_max = speed
	p.position = world_pos
	p.visible = true
	p.restart()
	p.emitting = true
	_debris_bursts.append({"node": p, "t": 0.62})

func spawn_ground_drop(world_pos: Vector3, item_id: String, qty := 1, col := Color(-1.0, 0.0, 0.0, 0.0), scatter_dir := Vector3.ZERO) -> void:
	if item_id == "coin_gold":
		item_id = "gold_coin"
	elif item_id == "potion_heal":
		item_id = "potion_hp"
	if item_id.is_empty() or qty <= 0:
		return
	var info: Dictionary = GameData.ITEMS.get(item_id, {})
	var drop_col := col if col.r >= 0.0 else Color(String(info.get("col", "#C8C8C8")))
	# Cap simultaneous physical drops gracefully (auto-collect oldest so items are never lost)
	if _ground_drops.size() >= 36:
		var oldest: Dictionary = _ground_drops[0]
		_collect_ground_drop(0, oldest)
	var node: Node3D = _drop_pool.pop_back() if not _drop_pool.is_empty() else _create_drop_node()
	var is_blk := _is_block_drop(item_id)
	var card := node.get_node_or_null("Cube") as MeshInstance3D
	if card != null:
		card.mesh = _drop_block_mesh if is_blk else _drop_card_mesh
		card.material_override = _get_drop_icon_mat(item_id, drop_col)
		card.position = Vector3(0.0, 0.06 if is_blk else 0.12, 0.0)
		card.rotation = Vector3.ZERO
	var sh := node.get_node_or_null("Shadow") as MeshInstance3D
	if sh != null:
		sh.position = Vector3(0.0, -0.18, 0.0)
	var seed_f := float(Time.get_ticks_usec() % 10000) * 0.001 + float(_ground_drops.size()) * 1.73
	var ang := fposmod(seed_f * 3.7, TAU)
	var horiz := Vector3(cos(ang), 0.0, sin(ang)) * randf_range(1.35, 2.55)
	if scatter_dir.length_squared() > 0.01:
		var sd := Vector3(scatter_dir.x, 0.0, scatter_dir.z).normalized()
		horiz = sd * randf_range(1.6, 3.0) + Vector3(-sd.z, 0.0, sd.x) * randf_range(-1.1, 1.1)
	node.position = world_pos + Vector3(0.0, 0.35, 0.0)
	node.visible = true
	_ground_drops.append({
		"node": node,
		"item_id": item_id,
		"qty": qty,
		"is_blk": is_blk,
		"vel": Vector3(horiz.x, randf_range(4.0, 5.2), horiz.z),
		"age": 0.0,
		"grounded": false,
		"ground_y": world_pos.y,
		"phase": ang,
	})

func _collect_ground_drop(idx: int, gd: Dictionary) -> void:
	var item_id: String = String(gd["item_id"])
	var qty: int = int(gd["qty"])
	var node: Node3D = gd["node"] as Node3D
	if is_instance_valid(node):
		node.visible = false
		_drop_pool.append(node)
	_ground_drops.remove_at(idx)
	if game_data != null:
		game_data.add_item(item_id, qty)
	if hud != null:
		hud.refresh_hotbar()
		var dname := String((GameData.ITEMS.get(item_id, {}) as Dictionary).get("name", item_id))
		hud.show_toast("+%d %s" % [qty, dname], Color("#9EE8A4"))

func _build_selection_box() -> void:
	var im := ImmediateMesh.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.92, 0.55, 0.90)
	var s := 0.51
	var corners := [
		Vector3(-s,-s,-s), Vector3( s,-s,-s), Vector3( s,-s, s), Vector3(-s,-s, s),
		Vector3(-s, s,-s), Vector3( s, s,-s), Vector3( s, s, s), Vector3(-s, s, s),
	]
	var edges := [
		[0,1],[1,2],[2,3],[3,0], [4,5],[5,6],[6,7],[7,4], [0,4],[1,5],[2,6],[3,7],
	]
	im.surface_begin(Mesh.PRIMITIVE_LINES, mat)
	for e in edges:
		im.surface_add_vertex(corners[e[0]])
		im.surface_add_vertex(corners[e[1]])
	im.surface_end()
	_sel_box = MeshInstance3D.new()
	_sel_box.name = "VoxelSelectionBox"
	_sel_box.mesh = im
	_sel_box.visible = false
	_sel_box.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_sel_box)

func spawn_workbench_prop(pos: Vector3) -> Node3D:
	# Authentic Hytale Carpentry Workbench using Gemini hytale_props_atlas.png (4x2)!
	# Atlas tiles: (0,0)=Hearth Stone, (1,0)=Hammered Iron, (2,0)=Honey Oak, (3,0)=Dark Walnut, (0,1)=Glowing Coals, (1,1)=Terracotta/Brass, (2,1)=Demogu Brick, (3,1)=Castle Stone
	var root := Node3D.new()
	root.name = "Workbench3D"
	root.position = pos
	add_child(root)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Thick multi-board Honey Oak tabletop + beveled walnut apron
	_add_atlas_box(st, Vector3(0.0, 0.86, 0.0), Vector3(1.56, 0.14, 0.94), 2, 0, Color(1.04, 0.98, 0.92))
	_add_atlas_box(st, Vector3(0.0, 0.76, 0.0), Vector3(1.38, 0.09, 0.78), 3, 0, Color(0.95, 0.90, 0.85))
	# Heavy Aged Dark Walnut legs with forged iron corner strap collars
	for lx in [-0.62, 0.62]:
		for lz in [-0.34, 0.34]:
			_add_atlas_box(st, Vector3(lx, 0.40, lz), Vector3(0.16, 0.80, 0.16), 3, 0, Color(0.96, 0.92, 0.88))
			_add_atlas_box(st, Vector3(lx, 0.86, lz), Vector3(0.19, 0.16, 0.19), 1, 0, Color(0.92, 0.95, 1.0))
			_add_atlas_box(st, Vector3(lx, 0.07, lz), Vector3(0.20, 0.14, 0.20), 1, 0, Color(0.84, 0.88, 0.92))
	# Lower Honey Oak storage shelf + stacked spare oak boards underneath
	_add_atlas_box(st, Vector3(0.0, 0.24, 0.0), Vector3(1.24, 0.08, 0.68), 2, 0, Color(0.92, 0.86, 0.80))
	_add_atlas_rot_box(st, Vector3(-0.22, 0.32, 0.04), Vector3(0.54, 0.08, 0.24), Vector3(0.0, 0.12, 0.0), 2, 0, Color(1.0, 0.92, 0.82))
	# Front Carpenter's wooden screw-vise jaw + iron screw handle!
	_add_atlas_box(st, Vector3(0.36, 0.79, 0.49), Vector3(0.38, 0.14, 0.09), 3, 0, Color(0.98, 0.90, 0.82))
	_add_atlas_box(st, Vector3(0.36, 0.79, 0.56), Vector3(0.07, 0.07, 0.12), 1, 0, Color(0.95, 0.98, 1.0))
	_add_atlas_box(st, Vector3(0.36, 0.79, 0.61), Vector3(0.28, 0.045, 0.045), 1, 0, Color(0.90, 0.94, 0.98))
	# Unrolled parchment blueprint with dark walnut scroll ends on left side
	_add_atlas_rot_box(st, Vector3(-0.32, 0.945, 0.04), Vector3(0.54, 0.025, 0.44), Vector3(0.0, 0.08, 0.0), 3, 1, Color("#E6DFC8"))
	_add_atlas_rot_box(st, Vector3(-0.32, 0.960, 0.04), Vector3(0.46, 0.015, 0.36), Vector3(0.0, 0.08, 0.0), 3, 1, Color("#4D79A8"))
	_add_atlas_rot_box(st, Vector3(-0.58, 0.960, 0.02), Vector3(0.06, 0.06, 0.46), Vector3(0.0, 0.08, 0.0), 3, 0, Color(0.92, 0.82, 0.72))
	# Tabletop mini forged-iron anvil, carpenter's hammer & brass oilcan!
	_add_atlas_box(st, Vector3(0.40, 0.98, -0.10), Vector3(0.32, 0.12, 0.20), 1, 0, Color(0.96, 0.98, 1.02))
	_add_atlas_rot_box(st, Vector3(0.16, 0.95, 0.20), Vector3(0.32, 0.045, 0.055), Vector3(0.0, -0.45, 0.0), 2, 0, Color(1.0, 0.94, 0.86))
	_add_atlas_rot_box(st, Vector3(0.28, 0.97, 0.13), Vector3(0.09, 0.09, 0.15), Vector3(0.0, -0.45, 0.0), 1, 0, Color(1.0, 1.02, 1.05))
	_add_atlas_box(st, Vector3(0.58, 1.00, 0.20), Vector3(0.13, 0.14, 0.13), 1, 1, Color(1.05, 0.92, 0.72))
	# Forged iron hanging lantern post & cage on back-left corner
	_add_atlas_box(st, Vector3(-0.62, 1.18, -0.34), Vector3(0.09, 0.56, 0.09), 1, 0, Color(0.86, 0.88, 0.92))
	_add_atlas_box(st, Vector3(-0.54, 1.43, -0.34), Vector3(0.26, 0.07, 0.08), 1, 0, Color(0.88, 0.90, 0.94))
	_add_atlas_box(st, Vector3(-0.46, 1.32, -0.34), Vector3(0.20, 0.05, 0.20), 1, 0, Color(0.90, 0.92, 0.96))
	_add_atlas_box(st, Vector3(-0.46, 1.08, -0.34), Vector3(0.20, 0.05, 0.20), 1, 0, Color(0.90, 0.92, 0.96))

	var wb_mesh := st.commit()
	var mi := MeshInstance3D.new()
	mi.mesh = wb_mesh
	mi.material_override = _get_prop_mat()
	mi.layers = 1
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	root.add_child(mi)
	var occ_mi := MeshInstance3D.new()
	occ_mi.mesh = wb_mesh
	var occ_m := ShaderMaterial.new()
	occ_m.shader = load("res://shaders/depth_occluder.gdshader")
	occ_mi.material_override = occ_m
	occ_mi.layers = 4
	occ_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(occ_mi)

	# Glowing amber lantern glass inside iron cage + warm OmniLight3D!
	var lan_box := BoxMesh.new()
	lan_box.size = Vector3(0.14, 0.19, 0.14)
	var lan_mi := MeshInstance3D.new()
	lan_mi.mesh = lan_box
	lan_mi.material_override = _get_flame_mat()
	lan_mi.position = Vector3(-0.46, 1.20, -0.34)
	lan_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(lan_mi)

	var omni := OmniLight3D.new()
	omni.name = "WorkbenchLanternLight"
	omni.position = Vector3(-0.46, 1.30, -0.34)
	omni.light_color = Color(1.0, 0.64, 0.26)
	omni.light_energy = 0.08
	omni.omni_range = 7.8
	omni.omni_attenuation = 1.65
	omni.add_to_group("night_lanterns")
	root.add_child(omni)

	_workbench_props.append(root)
	_placed_props.append({"node": root, "kind": "workbench", "pos": pos, "radius": 0.80, "height": 1.25})
	return root

static func _add_atlas_rot_box(st: SurfaceTool, c: Vector3, sz: Vector3, rot_euler: Vector3, acol: int, arow: int, col: Color) -> void:
	# Maps onto 4x2 hytale_props_atlas.png (512x256, 128x128 tiles)
	var b := Basis.from_euler(rot_euler)
	var pad_u := 1.5 / 512.0
	var pad_v := 1.5 / 256.0
	var u0 := float(acol) * 0.25 + pad_u
	var u1 := float(acol + 1) * 0.25 - pad_u
	var v0 := float(arow) * 0.50 + pad_v
	var v1 := float(arow + 1) * 0.50 - pad_v
	var hx := sz.x * 0.5; var hy := sz.y * 0.5; var hz := sz.z * 0.5
	var faces := [
		[Vector3.UP,      Vector3(-hx, hy,-hz), Vector3( hx, hy,-hz), Vector3( hx, hy, hz), Vector3(-hx, hy, hz), 1.04],
		[Vector3.DOWN,    Vector3(-hx,-hy, hz), Vector3( hx,-hy, hz), Vector3( hx,-hy,-hz), Vector3(-hx,-hy,-hz), 0.72],
		[Vector3.BACK,    Vector3(-hx,-hy, hz), Vector3( hx,-hy, hz), Vector3( hx, hy, hz), Vector3(-hx, hy, hz), 0.94],
		[Vector3.FORWARD, Vector3( hx,-hy,-hz), Vector3(-hx,-hy,-hz), Vector3(-hx, hy,-hz), Vector3( hx, hy,-hz), 0.86],
		[Vector3.RIGHT,   Vector3( hx,-hy, hz), Vector3( hx,-hy,-hz), Vector3( hx, hy,-hz), Vector3( hx, hy, hz), 0.90],
		[Vector3.LEFT,    Vector3(-hx,-hy,-hz), Vector3(-hx,-hy, hz), Vector3(-hx, hy, hz), Vector3(-hx, hy,-hz), 0.84],
	]
	for f in faces:
		var n: Vector3 = (b * (f[0] as Vector3)).normalized()
		var fc := Color(col.r * float(f[5]), col.g * float(f[5]), col.b * float(f[5]), 1.0)
		st.set_normal(n); st.set_color(fc)
		var p0 := c + b * (f[1] as Vector3); var p1 := c + b * (f[2] as Vector3)
		var p2 := c + b * (f[3] as Vector3); var p3 := c + b * (f[4] as Vector3)
		if (p1 - p0).cross(p2 - p0).dot(n) <= 0.0:
			st.set_uv(Vector2(u0, v1)); st.add_vertex(p0)
			st.set_uv(Vector2(u1, v1)); st.add_vertex(p1)
			st.set_uv(Vector2(u1, v0)); st.add_vertex(p2)
			st.set_uv(Vector2(u0, v1)); st.add_vertex(p0)
			st.set_uv(Vector2(u1, v0)); st.add_vertex(p2)
			st.set_uv(Vector2(u0, v0)); st.add_vertex(p3)
		else:
			st.set_uv(Vector2(u0, v1)); st.add_vertex(p0)
			st.set_uv(Vector2(u1, v0)); st.add_vertex(p2)
			st.set_uv(Vector2(u1, v1)); st.add_vertex(p1)
			st.set_uv(Vector2(u0, v1)); st.add_vertex(p0)
			st.set_uv(Vector2(u0, v0)); st.add_vertex(p3)
			st.set_uv(Vector2(u1, v0)); st.add_vertex(p2)

static func _add_atlas_box(st: SurfaceTool, c: Vector3, sz: Vector3, acol: int, arow: int, col: Color) -> void:
	_add_atlas_rot_box(st, c, sz, Vector3.ZERO, acol, arow, col)

static func _map_legacy_tile(tcol: int, trow: int) -> Vector2i:
	if tcol == 1 and trow == 0:
		return Vector2i(2, 0) # Honey Oak
	if tcol == 1 and trow == 1:
		return Vector2i(1, 0) # Forged Iron
	if tcol == 0 and trow == 1:
		return Vector2i(3, 0) # Dark Walnut
	return Vector2i(0, 0) # Hearth Stone

static func _add_uv_box(st: SurfaceTool, c: Vector3, sz: Vector3, tcol: int, trow: int, col: Color) -> void:
	var m := _map_legacy_tile(tcol, trow)
	_add_atlas_rot_box(st, c, sz, Vector3.ZERO, m.x, m.y, col)

func _raycast_placed_prop(origin: Vector3, dir: Vector3, max_dist := 5.4) -> Dictionary:
	var d := dir.normalized()
	var best_t := max_dist + 1.0
	var best_idx := -1
	for i in range(_placed_props.size()):
		var pr: Dictionary = _placed_props[i]
		var n: Node3D = pr["node"] as Node3D
		if n == null or not is_instance_valid(n):
			continue
		var p: Vector3 = pr["pos"]
		var rad: float = float(pr["radius"])
		var h: float = float(pr["height"])
		var center := Vector3(p.x, p.y + h * 0.5, p.z)
		var oc := center - origin
		var proj := oc.dot(d)
		if proj < 0.1 or proj > max_dist:
			continue
		var closest := origin + d * proj
		var dx := closest.x - p.x
		var dz := closest.z - p.z
		var dy := closest.y - center.y
		if dx * dx + dz * dz <= rad * rad and absf(dy) <= h * 0.55:
			if proj < best_t:
				best_t = proj
				best_idx = i
	if best_idx >= 0:
		return {"hit": true, "idx": best_idx, "prop": _placed_props[best_idx], "dist": best_t}
	return {"hit": false}

func _get_tool_speed_mult(pref_tool: String, sel_id: String) -> float:
	var info: Dictionary = GameData.ITEMS.get(sel_id, {})
	var tool_kind := String(info.get("kind", ""))
	var tool_spd := float(info.get("speed", 1.0))
	if tool_kind == pref_tool and pref_tool != "":
		return maxf(1.2, tool_spd * 1.65)
	if tool_kind == "sword" and pref_tool == "axe":
		return 1.05
	return 1.0 # bare hand or mismatched tool = realistic base break time!

func _reset_mining() -> void:
	_mine_progress = 0.0
	_mine_target_kind = ""
	_mine_target = Vector3i(999999, 999999, 999999)
	_mine_tree_idx = -1
	_mine_prop_idx = -1
	_mine_flora_cell = Vector2i(999999, 999999)
	if _crack_box != null:
		_crack_box.visible = false
	if hud != null:
		hud.update_mining_progress(0.0)

func _spawn_flora_drop(kind: String, fpos: Vector3) -> void:
	var burst_col := Color("#5EA844") if kind == "grass" else (Color("#D64B4B") if kind == "bush" else (Color("#F2F0DC") if kind == "daisy" else Color("#B484E8")))
	_spawn_debris_burst(fpos + Vector3(0.0, 0.35, 0.0), burst_col, 8, 2.8)
	if kind == "bush":
		spawn_ground_drop(fpos, "apple", 1, Color("#D84838"))
		spawn_ground_drop(fpos, "leaves", 1, Color("#4A8C38"))
	elif kind == "daisy" or kind == "lavender":
		spawn_ground_drop(fpos, "fiber", 1, burst_col)
	else:
		spawn_ground_drop(fpos, "fiber", 1, Color("#6AB44E"))

func _process(delta: float) -> void:
	if hero == null or chunk_manager == null:
		return

	if _hitstop_t > 0.0:
		_hitstop_t = maxf(0.0, _hitstop_t - delta)

	# 1. Unified Raycast: Voxels + Solid Breakable Tree Trunks + Interactive Props + Breakable Flora!
	var target_state := "idle" # "idle" | "block" | "mob"
	var hit_vox: Dictionary = {"hit": false}
	var hit_tree: Dictionary = {"hit": false}
	var hit_prop: Dictionary = {"hit": false}
	var hit_flora: Dictionary = {"hit": false}
	var closest_kind := ""
	var closest_dist := 99.0

	if not hero.controls_locked:
		var aim := hero.get_aim_origin_and_dir()
		var orig: Vector3 = aim[0]
		var fwd: Vector3 = aim[1]
		hit_vox = chunk_manager.raycast_voxel(orig, fwd, 5.6)
		hit_tree = chunk_manager.raycast_tree_trunk(orig, fwd, 5.2)
		hit_prop = _raycast_placed_prop(orig, fwd, 5.2)
		var dg := _get_dynamic_grass()
		if dg != null:
			hit_flora = dg.raycast_flora(orig, fwd, 4.6)

		if bool(hit_vox.get("hit", false)):
			var d := float(hit_vox["dist"])
			if d < closest_dist:
				closest_dist = d; closest_kind = "voxel"
		if bool(hit_tree.get("hit", false)):
			var d := float(hit_tree["dist"])
			if d < closest_dist:
				closest_dist = d; closest_kind = "tree"
		if bool(hit_prop.get("hit", false)):
			var d := float(hit_prop["dist"])
			if d < closest_dist:
				closest_dist = d; closest_kind = "prop"
		if bool(hit_flora.get("hit", false)):
			var d := float(hit_flora["dist"])
			# Prefer tall grass / flowers / bushes sitting right on top of the aimed ground voxel!
			if d <= closest_dist + 0.28:
				closest_dist = d; closest_kind = "flora"

		if hero.is_sitting:
			_sel_box.visible = false
		elif closest_kind == "voxel":
			var cell: Vector3i = hit_vox["pos"]
			_sel_box.scale = Vector3.ONE
			_sel_box.position = Vector3(cell) + Vector3(0.5, 0.5, 0.5)
			_sel_box.visible = true
			target_state = "block"
		elif closest_kind == "tree":
			var hw: Vector3 = hit_tree["hit_world"]
			_sel_box.scale = Vector3(1.18, 1.45, 1.18)
			_sel_box.position = Vector3((hit_tree["pos"] as Vector3).x, clampf(hw.y, (hit_tree["pos"] as Vector3).y + 0.7, (hit_tree["pos"] as Vector3).y + 3.2), (hit_tree["pos"] as Vector3).z)
			_sel_box.visible = true
			target_state = "block"
		elif closest_kind == "prop":
			var pr: Dictionary = hit_prop["prop"]
			var pp: Vector3 = pr["pos"]
			var ph: float = float(pr["height"])
			var prad: float = float(pr["radius"])
			_sel_box.scale = Vector3(prad * 1.9, ph, prad * 1.9)
			_sel_box.position = Vector3(pp.x, pp.y + ph * 0.5, pp.z)
			_sel_box.visible = true
			target_state = "block"
		elif closest_kind == "flora":
			var fp: Vector3 = hit_flora["pos"]
			var fkind: String = String(hit_flora["kind"])
			var fsc := 0.85 if fkind == "bush" else 0.58
			_sel_box.scale = Vector3(fsc, fsc, fsc)
			_sel_box.position = fp + Vector3(0.0, fsc * 0.5, 0.0)
			_sel_box.visible = true
			target_state = "block"
		else:
			_sel_box.visible = false

		# Check if crosshair is aimed at a mob inside melee reach
		if pixel_enemies != null:
			var flat_fwd := Vector3(fwd.x, 0.0, fwd.z).normalized()
			for e in pixel_enemies.enemies:
				var eroot: Node3D = e.get("root") as Node3D
				if eroot == null or not is_instance_valid(eroot) or not eroot.visible:
					continue
				var tm := eroot.global_position - hero.global_position
				var md := Vector2(tm.x, tm.z).length()
				if md <= 3.8 and absf(tm.y) <= 2.4:
					var md_xz := Vector3(tm.x, 0.0, tm.z).normalized()
					if md < 0.8 or md_xz.dot(flat_fwd) > 0.55:
						target_state = "mob"
						break

		# 1b. TRUE TIME-BASED CONTINUOUS BREAKING (holding Attack/Mine or Left Mouse Button!)
		var sel_id := game_data.get_selected_item_id()
		var sel_kind := String((GameData.ITEMS.get(sel_id, {}) as Dictionary).get("kind", ""))
		var holding_sword := sel_id.begins_with("sword_")
		var holding_ranged := sel_kind in ["shotgun", "staff", "slingshot", "throwable"]
		if attack_held and holding_ranged:
			_reset_mining()
			hero.request_attack(false)
		elif attack_held and closest_kind == "flora" and target_state != "mob":
			# Grass, flowers & bushes break swiftly in one crisp swing!
			if holding_sword:
				hero.request_attack(false)
			else:
				_mine_swing_timer -= delta
				if _mine_swing_timer <= 0.0:
					_mine_swing_timer = 0.24
					hero.trigger_fp_swing(4, 0.24)
					if hero.avatar != null:
						hero.avatar.trigger_mine_swing()
			if dg != null:
				var brk := dg.break_flora_at(hit_flora["cell"] as Vector2i)
				if bool(brk.get("broken", false)):
					_spawn_flora_drop(String(brk["kind"]), brk["pos"] as Vector3)
					hero.add_camera_punch(0.04)
			_reset_mining()
		elif attack_held and holding_sword:
			# Swords ALWAYS perform real Hytale 3-hit directional slash combos (NEVER mining piston bob!)
			_reset_mining()
			hero.request_attack(false)
		elif attack_held and closest_kind != "" and target_state != "mob":
			var same_target := false
			var base_time := 1.0
			var pref_tool := ""
			var chip_col := Color("#9A846A")
			var chip_pos := _sel_box.position

			if closest_kind == "voxel":
				var cell: Vector3i = hit_vox["pos"]
				var vid: int = int(hit_vox["id"])
				same_target = (_mine_target_kind == "voxel" and cell == _mine_target)
				if not same_target:
					_mine_target_kind = "voxel"; _mine_target = cell; _mine_progress = 0.0
				# Check Pickaxe power gate for high-tier ores!
				var min_pow := VoxelIds.get_min_pick_power(vid)
				var sinfo: Dictionary = GameData.ITEMS.get(sel_id, {})
				if min_pow > 0 and (String(sinfo.get("kind", "")) != "pickaxe" or int(sinfo.get("power", 0)) < min_pow):
					_mine_chip_timer -= delta
					if _mine_chip_timer <= 0.0:
						_mine_chip_timer = 0.75
						if hud != null:
							hud.show_toast("Precisa de Picareta Poder %d+" % min_pow, Color("#FF9A5A"))
					base_time = 9999.0
				else:
					base_time = VoxelIds.get_hardness(vid)
					pref_tool = VoxelIds.get_preferred_tool(vid)
					chip_col = VoxelIds.get_particle_color(vid)
					chip_pos = Vector3(cell) + Vector3(0.5, 0.5, 0.5)
			elif closest_kind == "tree":
				var tk: Vector2i = hit_tree["col"]
				var ti: int = int(hit_tree["rec_idx"])
				same_target = (_mine_target_kind == "tree" and tk == _mine_tree_key and ti == _mine_tree_idx)
				if not same_target:
					_mine_target_kind = "tree"; _mine_tree_key = tk; _mine_tree_idx = ti; _mine_progress = 0.0
				base_time = 2.35
				pref_tool = "axe"
				chip_col = Color("#6E4B2B")
				chip_pos = hit_tree["hit_world"]
			else:
				var pi: int = int(hit_prop["idx"])
				same_target = (_mine_target_kind == "prop" and pi == _mine_prop_idx)
				if not same_target:
					_mine_target_kind = "prop"; _mine_prop_idx = pi; _mine_progress = 0.0
				base_time = 0.85
				pref_tool = "axe"
				chip_col = Color("#A87A48")
				chip_pos = _sel_box.position

			var eff_spd := _get_tool_speed_mult(pref_tool, sel_id)
			if base_time < 100.0:
				_mine_progress += (delta * eff_spd) / maxf(base_time, 0.16)
				_mine_swing_timer -= delta
				if _mine_swing_timer <= 0.0:
					_mine_swing_timer = 0.26
					hero.trigger_fp_swing(4, 0.26)
					if hero.avatar != null:
						hero.avatar.trigger_mine_swing()
				_mine_chip_timer -= delta
				if _mine_chip_timer <= 0.0:
					_mine_chip_timer = 0.17
					_spawn_debris_burst(chip_pos, chip_col, 6, 2.5)
					if closest_kind == "tree" and chunk_manager.has_method("shake_tree_trunk"):
						chunk_manager.call("shake_tree_trunk", hit_tree["col"] as Vector2i, int(hit_tree["rec_idx"]), fwd)
						_spawn_debris_burst(chip_pos + Vector3(0.0, 2.8, 0.0), Color("#4E9A38"), 4, 1.9)
					hero.add_camera_punch(0.05)

				if _crack_box != null and _crack_mats.size() == 5 and _mine_progress > 0.02:
					var st_idx := clampi(int(floor(_mine_progress * 5.0)), 0, 4)
					_crack_box.scale = _sel_box.scale * 1.015
					_crack_box.position = _sel_box.position
					_crack_box.material_override = _crack_mats[st_idx]
					_crack_box.visible = true
				if hud != null:
					hud.update_mining_progress(_mine_progress)

				if _mine_progress >= 1.0:
					_complete_mining(closest_kind, hit_vox, hit_tree, hit_prop, chip_pos, chip_col)
		elif attack_held and target_state == "mob":
			_reset_mining()
			hero.request_attack(false)
		else:
			if _mine_progress > 0.0 or _mine_target_kind != "":
				_reset_mining()
	else:
		_sel_box.visible = false
		_reset_mining()

	if hud != null:
		hud.set_crosshair_state(target_state, hero.first_person and not hero.controls_locked)

	# 2. Update Floating 3D Damage Numbers (pooled!)
	for i in range(_float_texts.size() - 1, -1, -1):
		var ft := _float_texts[i]
		ft["t"] = float(ft["t"]) - delta
		var lbl: Label3D = ft["node"]
		lbl.position += (ft["vel"] as Vector3) * delta
		lbl.modulate.a = clampf(float(ft["t"]) / 0.85, 0.0, 1.0)
		if float(ft["t"]) <= 0.0:
			lbl.visible = false
			_float_pool.append(lbl)
			_float_texts.remove_at(i)

	# 2b. Return finished debris bursts to pool!
	for i in range(_debris_bursts.size() - 1, -1, -1):
		var db := _debris_bursts[i]
		db["t"] = float(db["t"]) - delta
		if float(db["t"]) <= 0.0:
			var pn: CPUParticles3D = db["node"] as CPUParticles3D
			if is_instance_valid(pn):
				pn.emitting = false
				pn.visible = false
				_debris_pool.append(pn)
			_debris_bursts.remove_at(i)

	# 2c. Physical 3D Ground Item Drops (arc -> bounce on ground -> bob & spin -> pickup when hero walks within 2.15m!)
	var hero_chest := hero.global_position + Vector3(0.0, 0.95, 0.0)
	for i in range(_ground_drops.size() - 1, -1, -1):
		var gd: Dictionary = _ground_drops[i]
		var node: Node3D = gd["node"] as Node3D
		if not is_instance_valid(node):
			_ground_drops.remove_at(i)
			continue
		gd["age"] = float(gd["age"]) + delta
		var age := float(gd["age"])
		var vel: Vector3 = gd["vel"]
		var grounded: bool = bool(gd["grounded"])
		var cube := node.get_node_or_null("Cube") as Node3D
		var sh := node.get_node_or_null("Shadow") as Node3D

		if age > 180.0:
			node.visible = false
			_drop_pool.append(node)
			_ground_drops.remove_at(i)
			continue

		var to_h := hero_chest - node.position
		var dist_h := to_h.length()
		var can_pickup := age >= 0.55 and not hero.controls_locked

		if can_pickup and dist_h < 2.15:
			# Brisk magnetic pull into hero once player walks close!
			if dist_h < 0.62:
				_collect_ground_drop(i, gd)
				continue
			var pull_spd := 7.8 + (2.15 - dist_h) * 3.5
			node.position += (to_h / maxf(dist_h, 0.001)) * pull_spd * delta
			if sh != null:
				sh.visible = false
		elif not grounded:
			vel.y -= 16.5 * delta
			node.position += vel * delta
			var gy := _sample_floor_below(node.position)
			gd["ground_y"] = gy
			if node.position.y <= gy + 0.22:
				node.position.y = gy + 0.22
				if absf(vel.y) > 1.65:
					vel.y = -vel.y * 0.34
					vel.x *= 0.48
					vel.z *= 0.48
				else:
					vel = Vector3.ZERO
					gd["grounded"] = true
			gd["vel"] = vel
			if sh != null:
				sh.visible = true
				sh.position.y = gy - node.position.y + 0.04
		else:
			# Resting visibly on ground with gentle Hytale/Minecraft bob & spin!
			var gy: float = float(gd["ground_y"])
			var bob := sin(age * 3.4 + float(gd["phase"])) * 0.075
			node.position.y = gy + 0.24 + bob
			if sh != null:
				sh.visible = true
				sh.position.y = gy - node.position.y + 0.04
		if cube != null and bool(gd.get("is_blk", false)):
			cube.rotate_y(delta * 2.6)

	# 2d. Ambient Hytale meadow pollen (day) / glowing golden fireflies (night)
	if _ambient_motes != null:
		_ambient_motes.position = hero.global_position + Vector3(0.0, 2.2, 0.0)
		var dn_node := get_parent().get_node_or_null("DayNightCycle") if get_parent() != null else null
		if dn_node != null and dn_node.has_method("is_night") and _ambient_mat != null:
			var is_nt := bool(dn_node.call("is_night"))
			var target_col := Color(0.68, 1.0, 0.52, 0.90) if is_nt else Color(1.0, 0.96, 0.72, 0.52)
			_ambient_mat.albedo_color = _ambient_mat.albedo_color.lerp(target_col, clampf(delta * 2.0, 0.0, 1.0))

	# 3. Animated crackling Campfires, Furnaces, Forges & Torches + Warm HP/Stamina regen when resting nearby!
	var now_t := float(Time.get_ticks_msec()) * 0.001
	for pr in _placed_props:
		var pkind := String(pr["kind"])
		if pkind != "campfire" and pkind != "torch" and pkind != "demogu_torch" and pkind != "furnace" and pkind != "anvil":
			continue
		var pnode: Node3D = pr["node"] as Node3D
		if pnode == null or not is_instance_valid(pnode):
			continue
		var ph := float(pr.get("phase", 0.0))
		var base_e := float(pr.get("base_energy", 2.4))
		var flick := 0.88 + 0.16 * sin(now_t * 11.0 + ph) + 0.08 * cos(now_t * 17.5 + ph * 1.7)
		var lnode := pnode.get_node_or_null("FireLight") as OmniLight3D
		if lnode != null:
			lnode.light_energy = base_e * flick
		var fm := pnode.get_node_or_null("FlameMain") as Node3D
		if fm != null:
			fm.scale = Vector3(0.95 + 0.10 * sin(now_t * 13.0 + ph), 0.90 + 0.24 * absf(sin(now_t * 9.5 + ph)), 0.95 + 0.10 * cos(now_t * 12.0 + ph))
			fm.rotation.z = sin(now_t * 7.5 + ph) * 0.08
		if pkind == "campfire":
			var fl_l := pnode.get_node_or_null("FlameL") as Node3D
			var fl_r := pnode.get_node_or_null("FlameR") as Node3D
			if fl_l != null:
				fl_l.scale = Vector3(1.0, 0.82 + 0.30 * absf(cos(now_t * 12.5 + ph)), 1.0)
				fl_l.rotation.z = 0.18 + sin(now_t * 9.0 + ph) * 0.10
			if fl_r != null:
				fl_r.scale = Vector3(1.0, 0.80 + 0.32 * absf(sin(now_t * 14.0 + ph + 1.1)), 1.0)
				fl_r.rotation.z = -0.16 + cos(now_t * 8.5 + ph) * 0.10

	if not hero.controls_locked:
		for pr in _placed_props:
			if String(pr["kind"]) == "campfire" and (pr["pos"] as Vector3).distance_to(hero.global_position) < 5.0:
				var mult := 2.2 if hero.is_sitting else 1.0
				if hero.hp < hero.max_hp:
					hero.hp = minf(hero.max_hp, hero.hp + delta * 4.5 * mult)
				if hero.stamina < hero.max_stamina:
					hero.stamina = minf(hero.max_stamina, hero.stamina + delta * 14.0 * mult)
				break

	# 3b. Animate Hinged Treasure Chest Lids (smooth spring ease!) & lazy-populate Lava Citadel!
	for ci in range(_animated_chests.size() - 1, -1, -1):
		var ac: Dictionary = _animated_chests[ci]
		var lp: Node3D = ac.get("lid_pivot") as Node3D
		if lp == null or not is_instance_valid(lp):
			_animated_chests.remove_at(ci)
			continue
		var u := clampf(float(ac.get("u", 0.0)) + delta * 2.4, 0.0, 1.0)
		ac["u"] = u
		# Crisp overshoot spring ease!
		var ease_k := 1.0 - pow(1.0 - u, 3.0) + sin(u * PI) * 0.14
		lp.rotation.x = -1.36 * clampf(ease_k, 0.0, 1.12)
		if u >= 1.0:
			lp.rotation.x = -1.36
			_animated_chests.remove_at(ci)

	if not _citadel_populated and hero != null and chunk_manager != null:
		var c_pos := Vector3(float(LavaCitadelGenerator.SPAWN_CITADEL_CENTER.x), hero.position.y, float(LavaCitadelGenerator.SPAWN_CITADEL_CENTER.z + 24))
		if hero.global_position.distance_to(c_pos) < 76.0:
			populate_spawn_citadel()

	# 3c. Tick 3D Projectiles, Spinning Ejected Brass Shells & Mob Burn/Poison DoTs!
	_tick_projectiles_and_shells(delta)
	_tick_mob_dots(delta)

	# 4. Hostile Mob Counter-Attacks during active gameplay (mitigated by equipped Armor + Buff DEF!)
	if not hero.controls_locked and pixel_enemies != null and not pixel_enemies.showcase_freeze:
		var total_def := (game_data.get_total_defense() if game_data != null else 0) + hero.get_buff_def_bonus()
		for e in pixel_enemies.enemies:
			var etype: String = String(e.get("type", ""))
			if not HOSTILE_TYPES.has(etype):
				continue
			# Mobs with real telegraphed attack animations (Phase 2) deal damage via enemy_attack_hit signal!
			if bool(e.get("animated_combat", false)):
				continue
			var root: Node3D = e.get("root") as Node3D
			if root == null or not is_instance_valid(root) or not root.visible:
				continue
			var eid := root.get_instance_id()
			var max_h := int(MOB_MAX_HP.get(etype, 60))
			var st: Dictionary = _mob_hp.get(eid, {"hp": max_h, "max_hp": max_h, "cd": 0.0})
			st["cd"] = maxf(0.0, float(st["cd"]) - delta)
			var dist := root.global_position.distance_to(hero.global_position)
			if dist < 1.85 and float(st["cd"]) <= 0.0:
				st["cd"] = 1.45
				var push := (hero.global_position - root.global_position).normalized()
				var raw_dmg := int(HOSTILE_TYPES[etype])
				var mitigated := maxi(1, raw_dmg - int(floor(float(total_def) * 0.35)))
				hero.take_damage(mitigated, etype.capitalize(), push)
			_mob_hp[eid] = st

func apply_enemy_hit_to_hero(raw_dmg: int, reason: String, push_dir: Vector3, slow_dur := 0.0) -> void:
	if hero == null or hero.controls_locked:
		return
	var total_def := (game_data.get_total_defense() if game_data != null else 0) + hero.get_buff_def_bonus()
	var mitigated := maxi(1, raw_dmg - int(floor(float(total_def) * 0.35)))
	hero.take_damage(mitigated, reason, push_dir)
	if slow_dur > 0.0 and hud != null:
		hud.show_toast("Envenenado por Teia!", Color("#88E866"))

func _update_mob_hp_bar(root: Node3D, hp: int, max_hp: int) -> void:
	var eid := root.get_instance_id()
	var bar_root: Node3D = _mob_bars.get(eid, null) as Node3D
	if hp <= 0:
		if bar_root != null and is_instance_valid(bar_root):
			bar_root.queue_free()
		_mob_bars.erase(eid)
		return
	if bar_root == null or not is_instance_valid(bar_root):
		var bar_y := 1.65
		var nm_l := root.name.to_lower()
		if "slime" in nm_l or "crab" in nm_l or "bird" in nm_l or "mushroom" in nm_l or "spider" in nm_l:
			bar_y = 1.05
		elif "cow" in nm_l or "fox" in nm_l or "owl" in nm_l or "skulker" in nm_l:
			bar_y = 1.32
		elif "golem" in nm_l or "sentry" in nm_l:
			bar_y = 2.45
		bar_root = Node3D.new()
		bar_root.name = "MobHPBar"
		bar_root.position = Vector3(0.0, bar_y, 0.0)
		var bg_q := QuadMesh.new(); bg_q.size = Vector2(0.86, 0.12)
		var bg_m := StandardMaterial3D.new()
		bg_m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		bg_m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		bg_m.no_depth_test = true
		bg_m.albedo_color = Color(0.08, 0.08, 0.12, 0.88)
		var bg_mi := MeshInstance3D.new(); bg_mi.mesh = bg_q; bg_mi.material_override = bg_m
		bg_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bar_root.add_child(bg_mi)

		var fg_q := QuadMesh.new(); fg_q.size = Vector2(0.80, 0.075)
		var fg_m := StandardMaterial3D.new()
		fg_m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		fg_m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		fg_m.no_depth_test = true
		fg_m.albedo_color = Color("#7CE896")
		var fg_mi := MeshInstance3D.new(); fg_mi.name = "Fill"; fg_mi.mesh = fg_q; fg_mi.material_override = fg_m
		fg_mi.position = Vector3(0.0, 0.0, 0.01)
		fg_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bar_root.add_child(fg_mi)
		root.add_child(bar_root)
		_mob_bars[eid] = bar_root
	var ratio := clampf(float(hp) / float(maxi(max_hp, 1)), 0.02, 1.0)
	var fill_mi := bar_root.get_node_or_null("Fill") as MeshInstance3D
	if fill_mi != null:
		fill_mi.scale = Vector3(ratio, 1.0, 1.0)
		fill_mi.position.x = -0.40 * (1.0 - ratio)
		var fm := fill_mi.material_override as StandardMaterial3D
		if fm != null:
			fm.albedo_color = Color("#7CE896") if ratio > 0.55 else (Color("#FFD858") if ratio > 0.25 else Color("#FF5A5A"))

func _spawn_mob_drops(etype: String, drop_pos: Vector3, scatter_dir: Vector3) -> void:
	match etype:
		"zelda_cow":
			spawn_ground_drop(drop_pos, "raw_beef", 2, Color("#D8524A"), scatter_dir)
			spawn_ground_drop(drop_pos, "leather", 1, Color("#966238"), -scatter_dir)
		"zelda_bird":
			spawn_ground_drop(drop_pos, "raw_poultry", 1, Color("#E49272"), scatter_dir)
			spawn_ground_drop(drop_pos, "feather", 2, Color("#F4F0E2"), -scatter_dir)
		"zelda_fox":
			spawn_ground_drop(drop_pos, "raw_beef", 1, Color("#D8524A"), scatter_dir)
			spawn_ground_drop(drop_pos, "leather", 1, Color("#966238"), -scatter_dir)
		"zelda_slime":
			spawn_ground_drop(drop_pos, "gel", 3, Color("#48D6FF"), scatter_dir)
			spawn_ground_drop(drop_pos, "coin_silver", 1, Color("#D8E4F0"), -scatter_dir)
		"retro_zombie":
			spawn_ground_drop(drop_pos, "coal", 2, Color("#3A3A44"), scatter_dir)
			spawn_ground_drop(drop_pos, "ore_iron", 1, Color("#C2C7CE"), -scatter_dir)
			spawn_ground_drop(drop_pos, "coin_silver", 2, Color("#D8E4F0"), scatter_dir)
		"skeleton_crossbow":
			spawn_ground_drop(drop_pos, "bone", 2, Color("#ECE8DC"), scatter_dir)
			spawn_ground_drop(drop_pos, "ammo_shell", 3, Color("#E8B848"), -scatter_dir)
			spawn_ground_drop(drop_pos, "coin_silver", 2, Color("#D8E4F0"), scatter_dir)
		"cave_spider":
			spawn_ground_drop(drop_pos, "spider_silk", 2, Color("#E8EEF8"), scatter_dir)
			spawn_ground_drop(drop_pos, "venom_gland", 1, Color("#68E452"), -scatter_dir)
			spawn_ground_drop(drop_pos, "coin_silver", 2, Color("#D8E4F0"), scatter_dir)
		"demogu_sentry":
			spawn_ground_drop(drop_pos, "demogu_shard", 2, Color("#F044FF"), scatter_dir)
			spawn_ground_drop(drop_pos, "abyssal_core", 1, Color("#FF46B8"), -scatter_dir)
			spawn_ground_drop(drop_pos, "gold_coin", 2, Color("#FFD644"), scatter_dir)
		"demogu_skulker":
			spawn_ground_drop(drop_pos, "demogu_shard", 2, Color("#F044FF"), scatter_dir)
			spawn_ground_drop(drop_pos, "potion_mana", 1, Color("#4C88FF"), -scatter_dir)
			spawn_ground_drop(drop_pos, "gold_coin", 2, Color("#FFD644"), scatter_dir)
		"demogu_screecher":
			spawn_ground_drop(drop_pos, "demogu_shard", 2, Color("#F044FF"), scatter_dir)
			spawn_ground_drop(drop_pos, "ammo_shell", 4, Color("#E8B848"), -scatter_dir)
			spawn_ground_drop(drop_pos, "gold_coin", 1, Color("#FFD644"), scatter_dir)
		"mech_golem":
			spawn_ground_drop(drop_pos, "ore_gold", 2, Color("#F6CE4B"), scatter_dir)
			spawn_ground_drop(drop_pos, "ore_iron", 2, Color("#C2C7CE"), -scatter_dir)
			spawn_ground_drop(drop_pos, "gold_coin", 2, Color("#FFD644"), scatter_dir)
		_:
			spawn_ground_drop(drop_pos, "coin_silver", 1, Color("#D8E4F0"), scatter_dir)
			spawn_ground_drop(drop_pos, "mushroom", 1, Color("#D65446"), -scatter_dir)

func _apply_damage_to_mob(e: Dictionary, dmg: int, knock_dir: Vector3, knockback: float, is_crit := false, hit_col := Color.WHITE, apply_hitstop := false) -> void:
	var root: Node3D = e.get("root") as Node3D
	if root == null or not is_instance_valid(root) or not root.visible:
		return
	var etype: String = String(e.get("type", ""))
	var eid := root.get_instance_id()
	var max_h := int(MOB_MAX_HP.get(etype, 60))
	var st: Dictionary = _mob_hp.get(eid, {"hp": max_h, "max_hp": max_h, "cd": 0.4})
	st["hp"] = maxi(0, int(st["hp"]) - dmg)
	st["cd"] = maxf(float(st["cd"]), 0.45)
	_mob_hp[eid] = st

	if pixel_enemies != null:
		pixel_enemies.trigger_hit_react(root)
	var dir_xz := Vector3(knock_dir.x, 0.0, knock_dir.z)
	if dir_xz.length_squared() > 0.001 and knockback > 0.01:
		dir_xz = dir_xz.normalized()
		var next_p := root.position + dir_xz * (knockback * 0.18)
		var blocked := false
		if chunk_manager != null and chunk_manager.has_method("get_voxel_world"):
			var vid := int(chunk_manager.get_voxel_world(floori(next_p.x), floori(next_p.y + 0.6), floori(next_p.z)))
			blocked = VoxelIds.is_solid(vid)
		if not blocked:
			root.position.x = next_p.x
			root.position.z = next_p.z
			var surf_y := chunk_manager.sample_height_fast(root.position.x, root.position.z)
			if absf(root.position.y - surf_y) < 3.0 and not bool(e.get("underground", false)):
				root.position.y = surf_y
	_update_mob_hp_bar(root, int(st["hp"]), int(st["max_hp"]))
	if apply_hitstop:
		_hitstop_t = 0.045
		hero.trigger_hitstop(0.055 if is_crit else 0.040)
	_spawn_debris_burst(root.global_position + Vector3(0.0, 1.0, 0.0), hit_col, 10 if is_crit else 7, 4.4)
	var num_col := Color("#FFD858") if is_crit else hit_col
	spawn_damage_number(root.global_position + Vector3(0.0, 1.65, 0.0), "%d%s" % [dmg, "!" if is_crit else ""], num_col)

	if int(st["hp"]) <= 0:
		var drop_pos := root.global_position
		_spawn_debris_burst(drop_pos + Vector3(0.0, 0.9, 0.0), Color("#F088FF") if etype.begins_with("demogu_") else Color("#A8F0FF"), 18, 5.2)
		_mob_dots.erase(eid)
		if pixel_enemies != null:
			pixel_enemies.mark_defeated(root)
		_spawn_mob_drops(etype, drop_pos, dir_xz if dir_xz.length_squared() > 0.01 else Vector3.RIGHT)

func _apply_mob_status(e: Dictionary, kind: String, dur: float) -> void:
	var root: Node3D = e.get("root") as Node3D
	if root == null or not is_instance_valid(root):
		return
	var eid := root.get_instance_id()
	var d: Dictionary = _mob_dots.get(eid, {"burn_t": 0.0, "poison_t": 0.0, "tick_t": 0.35, "root": root, "e": e})
	if kind == "burn":
		d["burn_t"] = maxf(float(d["burn_t"]), dur)
	elif kind == "poison":
		d["poison_t"] = maxf(float(d["poison_t"]), dur)
	_mob_dots[eid] = d

func _tick_mob_dots(delta: float) -> void:
	for eid in _mob_dots.keys():
		var d: Dictionary = _mob_dots[eid]
		var root: Node3D = d["root"] as Node3D
		if root == null or not is_instance_valid(root) or not root.visible:
			_mob_dots.erase(eid)
			continue
		var bt := maxf(0.0, float(d["burn_t"]) - delta)
		var pt := maxf(0.0, float(d["poison_t"]) - delta)
		d["burn_t"] = bt
		d["poison_t"] = pt
		if bt <= 0.0 and pt <= 0.0:
			_mob_dots.erase(eid)
			continue
		var tt := float(d["tick_t"]) - delta
		if tt <= 0.0:
			tt = 0.65
			var e: Dictionary = d["e"] as Dictionary
			if bt > 0.0:
				_apply_damage_to_mob(e, 7, Vector3.ZERO, 0.0, false, Color("#FF7A28"), false)
			if pt > 0.0 and is_instance_valid(root) and root.visible:
				_apply_damage_to_mob(e, 6, Vector3.ZERO, 0.0, false, Color("#66E854"), false)
		d["tick_t"] = tt
		_mob_dots[eid] = d

func _on_melee_attack(origin: Vector3, forward: Vector3, dmg_mult: float, reach: float, combo_step: int, knockback: float) -> void:
	var flat_fwd := Vector3(forward.x, 0.0, forward.z).normalized()
	if flat_fwd.length_squared() < 0.01:
		flat_fwd = Vector3.FORWARD

	# Sword swings slice tall grass/flowers/bushes right in front of the player (Zelda / Hytale feel!)
	var dg := _get_dynamic_grass()
	var sel_id := game_data.get_selected_item_id() if game_data != null else ""
	if dg != null and sel_id.begins_with("sword_"):
		var cut_list := dg.break_flora_in_arc(hero.global_position, Vector2(flat_fwd.x, flat_fwd.z), 2.75)
		for cf in cut_list:
			_spawn_flora_drop(String(cf["kind"]), cf["pos"] as Vector3)

	# Break Terraria Clay & Demogu Pots in 1 crisp melee swing!
	for pi in range(_placed_props.size() - 1, -1, -1):
		var pr: Dictionary = _placed_props[pi]
		var pk := String(pr.get("kind", ""))
		if pk != "clay_pot" and pk != "demogu_pot":
			continue
		var ppos: Vector3 = pr["pos"] as Vector3
		var to_p := ppos - hero.global_position
		var dist_p := Vector2(to_p.x, to_p.z).length()
		if dist_p <= reach + 0.55 and absf(to_p.y) < 2.2:
			var dir_p := Vector3(to_p.x, 0.0, to_p.z).normalized()
			if dist_p <= 0.95 or dir_p.dot(flat_fwd) >= 0.20:
				_shatter_pot(pi)

	if pixel_enemies == null:
		return
	var base_atk := game_data.get_total_attack()
	var sinfo: Dictionary = GameData.ITEMS.get(sel_id, {})
	var crit_pct := float(sinfo.get("crit", 6.0)) + (16.0 if combo_step >= 3 else 0.0)
	var is_demogu := sel_id.ends_with("_demogu")

	for e in pixel_enemies.enemies:
		var root: Node3D = e.get("root") as Node3D
		if root == null or not is_instance_valid(root) or not root.visible:
			continue
		var to_mob := root.global_position - hero.global_position
		var dist := Vector2(to_mob.x, to_mob.z).length()
		if dist > reach or absf(to_mob.y) > 2.6:
			continue
		var dir_xz := Vector3(to_mob.x, 0.0, to_mob.z).normalized()
		if dist > 0.75 and dir_xz.dot(flat_fwd) < 0.28:
			continue
		var is_crit := (combo_step >= 3) or (randf() * 100.0 < crit_pct)
		var dmg := maxi(4, int(round(float(base_atk) * dmg_mult * (1.45 if (is_crit and combo_step < 3) else 1.0))))
		hero.add_camera_punch(0.28 if is_crit else 0.16)
		var hcol := Color("#F068FF") if is_demogu else (Color("#FFE27A") if is_crit else Color.WHITE)
		_apply_damage_to_mob(e, dmg, dir_xz, knockback, is_crit, hcol, true)
		if is_demogu:
			_apply_mob_status(e, "burn", 3.0)

func _make_projectile_visual(kind: String, col: Color, sz: float) -> Node3D:
	var n := Node3D.new()
	var mi := MeshInstance3D.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = col
	if kind == "demogu_orb" or kind == "enemy_plasma" or kind == "enemy_venom":
		var sm := SphereMesh.new()
		sm.radius = sz; sm.height = sz * 2.0; sm.radial_segments = 10; sm.rings = 6
		mi.mesh = sm
		var l := OmniLight3D.new()
		l.light_color = col; l.light_energy = 2.0; l.omni_range = 6.5
		n.add_child(l)
	elif kind == "enemy_bolt":
		var bm := BoxMesh.new(); bm.size = Vector3(0.06, 0.06, 0.54)
		mi.mesh = bm
	elif kind == "enemy_sonic":
		var tm := TorusMesh.new(); tm.inner_radius = 0.26; tm.outer_radius = 0.42; tm.rings = 10; tm.ring_segments = 6
		mi.mesh = tm; mi.rotation.x = PI * 0.5
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(col.r, col.g, col.b, 0.85)
	elif kind == "buckshot":
		var bm := BoxMesh.new(); bm.size = Vector3(0.065, 0.065, 0.26)
		mi.mesh = bm
	else:
		var bm := BoxMesh.new(); bm.size = Vector3(sz, sz, sz)
		mi.mesh = bm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(mi)
	add_child(n)
	return n

func _on_ranged_weapon_fired(weapon_id: String, origin: Vector3, dir: Vector3) -> void:
	var fwd := dir.normalized()
	var right := fwd.cross(Vector3.UP)
	if right.length_squared() < 0.001:
		right = Vector3.RIGHT
	else:
		right = right.normalized()
	var up := right.cross(fwd).normalized()
	var spawn_p := origin + fwd * 0.72 + right * 0.14 - up * 0.08
	var info: Dictionary = GameData.ITEMS.get(weapon_id, {})
	var wkind := String(info.get("kind", ""))
	if pixel_enemies != null and (wkind == "shotgun" or wkind == "staff" or weapon_id == "bomb_demogu"):
		pixel_enemies.on_sound_event(origin, 22.0)

	if wkind == "shotgun":
		# 6 glowing high-impact Demogu buckshot pellets in a tight punchy cone!
		var pellet_dmg := maxi(16, int(round(float(info.get("atk", 26)) * 0.78)))
		for pi in range(6):
			var ang := float(pi) * (TAU / 6.0) + randf_range(-0.2, 0.2)
			var spr := 0.022 if pi == 0 else randf_range(0.038, 0.082)
			var pdir := (fwd + right * (cos(ang) * spr) + up * (sin(ang) * spr)).normalized()
			var pnode := _make_projectile_visual("buckshot", Color("#FFAA44") if (pi % 2) == 0 else Color("#FF56FF"), 0.09)
			pnode.position = spawn_p
			pnode.look_at(spawn_p + pdir, Vector3.UP)
			_projectiles.append({
				"node": pnode, "kind": "buckshot", "from_enemy": false,
				"vel": pdir * 46.0, "gravity": 1.6, "life": 0.95,
				"dmg": pellet_dmg, "kb": 4.2, "col": Color("#FF9A3C"), "bounces": 0, "aoe": 0.0,
			})
		_spawn_debris_burst(spawn_p + fwd * 1.45, Color("#FFAA44"), 6, 3.6)
	elif wkind == "staff":
		# Homing explosive Demogu Magma-Crystal Orb!
		var orb_dmg := int(info.get("atk", 54))
		var pnode := _make_projectile_visual("demogu_orb", Color("#F444FF"), 0.24)
		pnode.position = spawn_p + fwd * 0.45
		_projectiles.append({
			"node": pnode, "kind": "demogu_orb", "from_enemy": false,
			"vel": fwd * 22.0, "gravity": 0.4, "life": 2.6,
			"dmg": orb_dmg, "kb": 7.5, "col": Color("#F444FF"), "bounces": 0, "aoe": 3.4, "homing": true,
		})
		_spawn_debris_burst(spawn_p + fwd * 1.10, Color("#FF64FF"), 5, 2.8)
	elif wkind == "slingshot":
		var is_dm := weapon_id.ends_with("_demogu")
		var sdmg := int(info.get("atk", 42 if is_dm else 16))
		var scol := Color("#FF52FF") if is_dm else Color("#C4CCD8")
		var pnode := _make_projectile_visual("sling_shard", scol, 0.14 if is_dm else 0.12)
		pnode.position = spawn_p
		_projectiles.append({
			"node": pnode, "kind": "sling_shard", "from_enemy": false,
			"vel": fwd * (36.0 if is_dm else 28.0) + up * 1.6, "gravity": 8.5, "life": 2.2,
			"dmg": sdmg, "kb": 6.0 if is_dm else 3.2, "col": scol, "bounces": 1 if is_dm else 0, "aoe": 0.0,
		})
	elif wkind == "throwable":
		if game_data != null and game_data.count_item(weapon_id) <= 0:
			return
		if game_data != null:
			game_data._consume_item(weapon_id, 1)
			if hud != null:
				hud.refresh_hotbar()
		var tcol := Color(String(info.get("col", "#FF7A28")))
		var pnode := _make_projectile_visual(weapon_id, tcol, 0.22 if weapon_id == "bomb_demogu" else 0.18)
		pnode.position = spawn_p
		var is_bomb := (weapon_id == "bomb_demogu")
		_projectiles.append({
			"node": pnode, "kind": weapon_id, "from_enemy": false,
			"vel": fwd * (15.5 if is_bomb else 18.5) + up * 4.4, "gravity": 16.5,
			"life": 1.40 if is_bomb else 2.8,
			"dmg": int(info.get("atk", 30)), "kb": 8.5 if is_bomb else 4.0,
			"col": tcol, "bounces": 4 if is_bomb else 0, "aoe": 3.8, "fuse_bomb": is_bomb,
		})

func _on_shotgun_shells_ejected(origin: Vector3, right_dir: Vector3, up_dir: Vector3) -> void:
	# Spawn 2 physical spinning brass+crimson shotgun shells arcing to the right & bouncing on ground!
	var sh_cyl := CylinderMesh.new()
	sh_cyl.top_radius = 0.020; sh_cyl.bottom_radius = 0.020; sh_cyl.height = 0.088; sh_cyl.radial_segments = 8
	var brass_m := StandardMaterial3D.new()
	brass_m.albedo_color = Color("#F5C846"); brass_m.roughness = 0.30
	brass_m.emission_enabled = true; brass_m.emission = Color("#FF8844"); brass_m.emission_energy_multiplier = 0.45
	var hull_m := StandardMaterial3D.new()
	hull_m.albedo_color = Color("#D8264A"); hull_m.emission_enabled = true; hull_m.emission = Color("#FF46AA"); hull_m.emission_energy_multiplier = 0.45
	for si in range(2):
		var root := Node3D.new()
		var b := MeshInstance3D.new(); b.mesh = sh_cyl; b.material_override = brass_m; b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var h := MeshInstance3D.new()
		var hc := CylinderMesh.new(); hc.top_radius = 0.019; hc.bottom_radius = 0.019; hc.height = 0.056; hc.radial_segments = 8
		h.mesh = hc; h.material_override = hull_m; h.position = Vector3(0.0, 0.044, 0.0); h.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(b); root.add_child(h)
		root.position = origin + right_dir * (0.04 * float(si))
		add_child(root)
		var v := right_dir * randf_range(2.2, 3.4) + up_dir * randf_range(2.4, 3.6) + Vector3(randf_range(-0.6, 0.6), 0.0, randf_range(-0.6, 0.6))
		_shells.append({
			"node": root, "vel": v,
			"ang": Vector3(randf_range(9.0, 16.0), randf_range(-10.0, 10.0), randf_range(8.0, 15.0)),
			"life": 3.4, "bounces": 0,
		})

func spawn_enemy_projectile(kind: String, origin: Vector3, dir: Vector3, dmg: int, speed := 18.0, col := Color("#FF52FF")) -> void:
	var fwd := dir.normalized()
	var pnode := _make_projectile_visual(kind, col, 0.20 if kind != "enemy_sonic" else 0.42)
	pnode.position = origin
	if fwd.length_squared() > 0.001:
		pnode.look_at(origin + fwd, Vector3.UP)
	_projectiles.append({
		"node": pnode, "kind": kind, "from_enemy": true,
		"vel": fwd * speed, "gravity": 2.4 if kind == "enemy_venom" else (0.6 if kind == "enemy_bolt" else 0.0),
		"life": 3.2, "dmg": dmg, "kb": 4.0, "col": col, "bounces": 0, "aoe": 0.0,
	})

func _detonate_projectile(p: Dictionary, pos: Vector3) -> void:
	var kind: String = String(p["kind"])
	var col: Color = p["col"] as Color
	var aoe: float = float(p.get("aoe", 3.5))
	var dmg: int = int(p.get("dmg", 30))
	_spawn_debris_burst(pos, col, 22, 6.2)

	if kind == "splash_heal":
		if hero != null and hero.global_position.distance_to(pos) <= aoe + 1.0:
			hero.hp = minf(hero.max_hp, hero.hp + 45.0)
			spawn_damage_number(hero.global_position + Vector3(0.0, 2.0, 0.0), "+45", Color("#6CFF88"))
			if hud != null:
				hud.show_toast("Pocao Sagrada +45 Vida!", Color("#6CFF88"))
		if pixel_enemies != null:
			for e in pixel_enemies.enemies:
				var etype := String(e.get("type", ""))
				if etype in ["retro_zombie", "skeleton_crossbow", "demogu_sentry", "demogu_skulker", "demogu_screecher"]:
					var r: Node3D = e.get("root") as Node3D
					if r != null and is_instance_valid(r) and r.visible and r.global_position.distance_to(pos) <= aoe:
						_apply_damage_to_mob(e, 38, r.global_position - pos, 5.0, true, Color("#FFE878"), false)
		return

	if kind == "bomb_demogu" and chunk_manager != null:
		# Carve stone/dirt/ores cleanly in 2.4m radius & spawn real ore drops!
		hero.add_camera_punch(0.42)
		var c := Vector3i(floori(pos.x), floori(pos.y), floori(pos.z))
		for dy in range(-2, 3):
			for dz in range(-2, 3):
				for dx in range(-2, 3):
					if dx * dx + dy * dy + dz * dz > 6:
						continue
					var wx := c.x + dx; var wy := c.y + dy; var wz := c.z + dz
					if wy <= 2:
						continue
					var vid := chunk_manager.get_voxel_world(wx, wy, wz)
					if vid == VoxelIds.AIR or VoxelIds.is_fluid(vid):
						continue
					if VoxelIds.get_min_pick_power(vid) >= 6:
						continue # True Demogu Ore still demands a Demonite/Crimtane+ Pickaxe!
					chunk_manager.set_voxel_world(wx, wy, wz, VoxelIds.AIR)
					var did := VoxelIds.get_drop_item_id(vid)
					if did != "" and (did.begins_with("ore_") or did == "coal" or (absi(wx + wz) % 3) == 0):
						spawn_ground_drop(Vector3(wx, wy, wz) + Vector3(0.5, 0.3, 0.5), did, 1)

	if pixel_enemies != null:
		for e in pixel_enemies.enemies:
			var r: Node3D = e.get("root") as Node3D
			if r == null or not is_instance_valid(r) or not r.visible:
				continue
			if r.global_position.distance_to(pos) <= aoe:
				_apply_damage_to_mob(e, dmg, r.global_position - pos, float(p.get("kb", 6.0)), kind == "bomb_demogu" or kind == "demogu_orb", col, false)
				if kind == "splash_fire" or kind == "demogu_orb":
					_apply_mob_status(e, "burn", 4.5)
				elif kind == "splash_poison":
					_apply_mob_status(e, "poison", 6.5)

func _tick_projectiles_and_shells(delta: float) -> void:
	# 1. Update 3D Projectiles
	for i in range(_projectiles.size() - 1, -1, -1):
		var p: Dictionary = _projectiles[i]
		var node: Node3D = p["node"] as Node3D
		if node == null or not is_instance_valid(node):
			_projectiles.remove_at(i)
			continue
		p["life"] = float(p["life"]) - delta
		var vel: Vector3 = p["vel"] as Vector3
		vel.y -= float(p.get("gravity", 0.0)) * delta

		# Subtle homing for Demogu Crystal Staff Orb!
		if bool(p.get("homing", false)) and pixel_enemies != null:
			var best_d := 11.0
			var best_dir := Vector3.ZERO
			for e in pixel_enemies.enemies:
				var etype := String(e.get("type", ""))
				if not HOSTILE_TYPES.has(etype): continue
				var r: Node3D = e.get("root") as Node3D
				if r == null or not is_instance_valid(r) or not r.visible: continue
				var d := r.global_position.distance_to(node.position)
				if d < best_d:
					best_d = d
					best_dir = ((r.global_position + Vector3(0.0, 0.9, 0.0)) - node.position).normalized()
			if best_dir.length_squared() > 0.01:
				vel = vel.normalized().lerp(best_dir, clampf(delta * 4.8, 0.0, 1.0)).normalized() * vel.length()

		var next_pos := node.position + vel * delta
		var kind: String = String(p["kind"])
		var hit_done := false
		var from_enemy: bool = bool(p.get("from_enemy", false))

		# Sonic wave grows visibly as it travels!
		if kind == "enemy_sonic":
			node.scale += Vector3.ONE * (delta * 2.2)

		# Check solid voxel collision
		var hit_vox := false
		if chunk_manager != null and chunk_manager.has_method("get_voxel_world"):
			var vid := chunk_manager.get_voxel_world(floori(next_pos.x), floori(next_pos.y), floori(next_pos.z))
			hit_vox = VoxelIds.is_solid(vid)
		if hit_vox:
			var b_left := int(p.get("bounces", 0))
			if b_left > 0:
				p["bounces"] = b_left - 1
				if absf(vel.y) > 2.0 and chunk_manager.get_voxel_world(floori(node.position.x), floori(next_pos.y), floori(node.position.z)) != VoxelIds.AIR:
					vel.y = -vel.y * 0.56
					vel.x *= 0.78; vel.z *= 0.78
				else:
					vel.x = -vel.x * 0.72; vel.z = -vel.z * 0.72
				next_pos = node.position + vel * delta * 0.4
				_spawn_debris_burst(node.position, p["col"] as Color, 5, 2.8)
			else:
				if float(p.get("aoe", 0.0)) > 0.1 or kind.begins_with("splash_"):
					_detonate_projectile(p, node.position)
				else:
					_spawn_debris_burst(node.position, p["col"] as Color, 6, 3.2)
				hit_done = true

		# Check entity hits
		if not hit_done and not bool(p.get("fuse_bomb", false)):
			if from_enemy and hero != null and not hero.controls_locked:
				var h_center := hero.global_position + Vector3(0.0, 0.95, 0.0)
				if next_pos.distance_to(h_center) < (1.15 if kind == "enemy_sonic" else 0.78):
					var reason := "Flecha Esqueleto" if kind == "enemy_bolt" else ("Teia Venenosa" if kind == "enemy_venom" else ("Onda Sonica" if kind == "enemy_sonic" else "Plasma Demogu"))
					apply_enemy_hit_to_hero(int(p["dmg"]), reason, vel.normalized(), 3.0 if kind == "enemy_venom" else 0.0)
					_spawn_debris_burst(next_pos, p["col"] as Color, 8, 3.6)
					hit_done = true
			elif not from_enemy:
				# Check 1-hit shatter against Breakable Terraria Pots!
				for pi in range(_placed_props.size() - 1, -1, -1):
					var pr: Dictionary = _placed_props[pi]
					var pk := String(pr.get("kind", ""))
					if pk != "clay_pot" and pk != "demogu_pot":
						continue
					var ppos: Vector3 = (pr["pos"] as Vector3) + Vector3(0.0, 0.36, 0.0)
					if next_pos.distance_to(ppos) < 0.82:
						_shatter_pot(pi)
						if float(p.get("aoe", 0.0)) > 0.1:
							_detonate_projectile(p, next_pos)
						hit_done = true
						break
				if not hit_done and pixel_enemies != null:
					for e in pixel_enemies.enemies:
						var r: Node3D = e.get("root") as Node3D
						if r == null or not is_instance_valid(r) or not r.visible:
							continue
						if next_pos.distance_to(r.global_position + Vector3(0.0, 0.95, 0.0)) < 1.15:
							if float(p.get("aoe", 0.0)) > 0.1 or kind.begins_with("splash_"):
								_detonate_projectile(p, next_pos)
							else:
								var is_c := (kind == "sling_shard" and randf() < 0.28)
								var dval := int(round(float(p["dmg"]) * (1.45 if is_c else 1.0)))
								_apply_damage_to_mob(e, dval, vel.normalized(), float(p.get("kb", 4.0)), is_c, p["col"] as Color, false)
							hit_done = true
							break

		if not hit_done and float(p["life"]) <= 0.0:
			if bool(p.get("fuse_bomb", false)):
				_detonate_projectile(p, node.position)
			hit_done = true

		if hit_done:
			node.queue_free()
			_projectiles.remove_at(i)
		else:
			p["vel"] = vel
			node.position = next_pos
			if kind == "sling_shard" or kind.begins_with("splash_") or kind == "bomb_demogu":
				node.rotate_x(delta * 9.0); node.rotate_y(delta * 7.0)
			elif vel.length_squared() > 0.05 and kind != "enemy_sonic":
				node.look_at(next_pos + vel.normalized(), Vector3.UP)

	# 2. Update Spinning Physical Ejected Brass Shotgun Shells!
	for i in range(_shells.size() - 1, -1, -1):
		var sh: Dictionary = _shells[i]
		var node: Node3D = sh["node"] as Node3D
		if node == null or not is_instance_valid(node):
			_shells.remove_at(i)
			continue
		sh["life"] = float(sh["life"]) - delta
		if float(sh["life"]) <= 0.0:
			node.queue_free()
			_shells.remove_at(i)
			continue
		var vel: Vector3 = sh["vel"] as Vector3
		var ang: Vector3 = sh["ang"] as Vector3
		vel.y -= 15.5 * delta
		var np := node.position + vel * delta
		var gy := _sample_floor_below(np)
		if np.y <= gy + 0.03:
			np.y = gy + 0.03
			if absf(vel.y) > 1.2:
				vel.y = -vel.y * 0.42
				vel.x *= 0.58; vel.z *= 0.58
				ang *= 0.55
			else:
				vel = Vector3.ZERO
				ang = Vector3.ZERO
		node.position = np
		node.rotation += ang * delta
		sh["vel"] = vel
		sh["ang"] = ang

func _sample_floor_below(pos: Vector3) -> float:
	if chunk_manager != null and chunk_manager.has_method("get_voxel_world"):
		var wx := floori(pos.x)
		var wz := floori(pos.z)
		var sy0 := floori(pos.y + 0.12)
		var sy_min := maxi(2, sy0 - 12)
		for wy in range(sy0, sy_min - 1, -1):
			if VoxelIds.is_solid(chunk_manager.get_voxel_world(wx, wy, wz)):
				return float(wy + 1)
	if chunk_manager != null and pos.y > 26.0:
		return chunk_manager.sample_height_fast(pos.x, pos.z)
	return maxf(5.0, pos.y - 4.0)

func spawn_torch_prop(pos: Vector3) -> Node3D:
	var root := Node3D.new()
	root.name = "Torch3D"
	root.position = pos
	add_child(root)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_uv_box(st, Vector3(0.0, 0.36, 0.0), Vector3(0.11, 0.72, 0.11), 1, 0, Color(0.92, 0.80, 0.68))
	_add_uv_box(st, Vector3(0.0, 0.66, 0.0), Vector3(0.15, 0.10, 0.15), 1, 1, Color("#4E4A46"))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = _get_prop_mat()
	mi.layers = 1
	root.add_child(mi)

	var fl := Node3D.new()
	fl.name = "FlameMain"
	fl.position = Vector3(0.0, 0.85, 0.0)
	var t_fmat := _get_cozy_fire_mat().duplicate() as ShaderMaterial
	t_fmat.set_shader_parameter("pixel_steps", 12.0)
	t_fmat.set_shader_parameter("flicker_speed", 6.0)
	t_fmat.set_shader_parameter("phase_offset", fposmod(pos.x * 2.1 + pos.z * 1.3, 10.0))
	for ry in [0.0, PI * 0.5]:
		var fq := QuadMesh.new(); fq.size = Vector2(0.32, 0.42)
		var fmi := MeshInstance3D.new()
		fmi.mesh = fq; fmi.material_override = t_fmat; fmi.rotation.y = ry
		fmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fl.add_child(fmi)
	root.add_child(fl)

	var omni := OmniLight3D.new()
	omni.name = "FireLight"
	omni.position = Vector3(0.0, 1.05, 0.0)
	omni.light_color = Color(1.0, 0.56, 0.20)
	omni.light_energy = 1.45
	omni.omni_range = 9.5
	omni.omni_attenuation = 1.9
	root.add_child(omni)
	_placed_props.append({"node": root, "kind": "torch", "pos": pos, "radius": 0.30, "height": 0.95, "base_energy": 1.45, "phase": fposmod(pos.x * 1.7 + pos.z * 2.3, TAU)})
	return root

static func _add_uv_rot_box(st: SurfaceTool, c: Vector3, sz: Vector3, rot_euler: Vector3, tcol: int, trow: int, col: Color) -> void:
	var m := _map_legacy_tile(tcol, trow)
	_add_atlas_rot_box(st, c, sz, rot_euler, m.x, m.y, col)

func spawn_log_bench_prop(pos: Vector3, rot_y := 0.0) -> Node3D:
	# Cozy split-log campsite bench beside the campfire!
	var root := Node3D.new()
	root.name = "LogBench3D"
	root.position = pos
	root.rotation.y = rot_y
	add_child(root)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Thick bark log body + lighter split top plank + 2 short stub legs
	_add_atlas_rot_box(st, Vector3(0.0, 0.25, 0.0), Vector3(1.42, 0.26, 0.34), Vector3.ZERO, 3, 0, Color(0.92, 0.84, 0.76))
	_add_atlas_rot_box(st, Vector3(0.0, 0.37, 0.0), Vector3(1.40, 0.06, 0.30), Vector3.ZERO, 2, 0, Color(1.04, 0.96, 0.88))
	_add_atlas_rot_box(st, Vector3(-0.48, 0.11, 0.0), Vector3(0.22, 0.22, 0.36), Vector3(0.0, 0.14, 0.0), 3, 0, Color(0.84, 0.76, 0.68))
	_add_atlas_rot_box(st, Vector3( 0.48, 0.11, 0.0), Vector3(0.22, 0.22, 0.36), Vector3(0.0, -0.10, 0.0), 3, 0, Color(0.84, 0.76, 0.68))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit(); mi.material_override = _get_prop_mat(); mi.layers = 1
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	root.add_child(mi)
	_placed_props.append({"node": root, "kind": "bench", "pos": pos, "radius": 0.72, "height": 0.44})
	return root

func spawn_campfire_prop(pos: Vector3) -> Node3D:
	var root := Node3D.new()
	root.name = "Campfire3D"
	root.position = pos
	root.add_to_group("campfires")
	add_child(root)

	# Clear tall grass/flowers around campfire ring so flora never pokes through the flames!
	var dg := get_parent().get_node_or_null("HytaleFloraCarpet") if get_parent() != null else null
	if dg != null and dg.has_method("add_clearing"):
		dg.call("add_clearing", pos, 1.45)

	# 1a. Continuous irregular ring of 10 overlapping matte river stones using Hearth Stone masonry tile (0,0)
	var st_stone := SurfaceTool.new()
	st_stone.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stone_cols := [Color(0.94, 0.94, 0.96), Color(0.82, 0.84, 0.88), Color(1.0, 0.98, 0.94), Color(0.88, 0.88, 0.92)]
	for i in range(10):
		var a := float(i) * (TAU / 10.0) + sin(float(i) * 2.3) * 0.08
		var sr := 0.50 + sin(float(i) * 3.1) * 0.032
		var sw := 0.31 + cos(float(i) * 2.7) * 0.035
		var sh := 0.16 + absf(sin(float(i) * 1.9)) * 0.06
		var sd := 0.24 + sin(float(i) * 4.1) * 0.025
		var tilt := Vector3(sin(float(i) * 2.1) * 0.09, -a + PI * 0.5, cos(float(i) * 1.7) * 0.08)
		_add_atlas_rot_box(st_stone, Vector3(cos(a) * sr, sh * 0.40, sin(a) * sr), Vector3(sw, sh, sd), tilt, 0, 0, stone_cols[i % stone_cols.size()])
	_add_atlas_rot_box(st_stone, Vector3(0.0, 0.025, 0.0), Vector3(0.86, 0.07, 0.86), Vector3.ZERO, 0, 0, Color(0.42, 0.38, 0.36))
	var stone_mi := MeshInstance3D.new()
	stone_mi.mesh = st_stone.commit(); stone_mi.material_override = _get_prop_mat(); stone_mi.layers = 1
	stone_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	root.add_child(stone_mi)

	# 1b. 5 tilted split-walnut firewood logs meeting in a genuine 3D teepee cone!
	var st_wood := SurfaceTool.new()
	st_wood.begin(Mesh.PRIMITIVE_TRIANGLES)
	for li in range(5):
		var la := float(li) * (TAU / 5.0) + 0.28
		var log_len := 0.56 + (0.06 if (li % 2) == 0 else 0.0)
		var r_mid := 0.17
		var lpos := Vector3(cos(la) * r_mid, 0.20, sin(la) * r_mid)
		var lrot := Vector3(0.0, -la, -0.64)
		var lcol := Color(0.95, 0.88, 0.82) if (li % 2) == 0 else Color(0.82, 0.74, 0.68)
		_add_atlas_rot_box(st_wood, lpos, Vector3(log_len, 0.11, 0.11), lrot, 3, 0, lcol)
	_add_atlas_rot_box(st_wood, Vector3(-0.04, 0.09, 0.05), Vector3(0.54, 0.09, 0.10), Vector3(0.0, 0.62, 0.06), 3, 0, Color(0.62, 0.52, 0.46))
	var wood_mi := MeshInstance3D.new()
	wood_mi.mesh = st_wood.commit(); wood_mi.material_override = _get_prop_mat(); wood_mi.layers = 1
	wood_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	root.add_child(wood_mi)

	# 2. Glowing textured ember coals tucked beneath the teepee logs (tile 0,1)
	var est := SurfaceTool.new(); est.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_atlas_rot_box(est, Vector3(0.0, 0.065, 0.0), Vector3(0.46, 0.06, 0.46), Vector3(0.0, 0.35, 0.0), 0, 1, Color(1.05, 0.96, 0.86))
	for ei in range(6):
		var ea := float(ei) * (TAU / 6.0) + 0.4
		var er := 0.11 + (0.08 if (ei % 2) == 0 else 0.02)
		_add_atlas_rot_box(est, Vector3(cos(ea) * er, 0.095, sin(ea) * er), Vector3(0.11, 0.06, 0.10), Vector3(0.15, ea, -0.12), 0, 1, Color(1.08, 0.94, 0.82))
	var emb_mi := MeshInstance3D.new()
	emb_mi.mesh = est.commit(); emb_mi.material_override = _get_ember_atlas_mat()
	emb_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(emb_mi)

	# 3. Tall, lush animated Hytale shader flames rising proudly above the teepee logs!
	var flame_root := Node3D.new()
	flame_root.name = "FlameMain"
	flame_root.position = Vector3(0.0, 0.56, 0.0)
	root.add_child(flame_root)
	var ph_base := fposmod(pos.x * 1.3 + pos.z * 1.9, TAU)
	var q_configs := [
		[Vector2(0.92, 1.12), 0.0,        Vector3(0.0, 0.0, 0.0),    5.2, 0.0],
		[Vector2(0.86, 1.04), PI * 0.38,  Vector3(0.0, -0.02, 0.0),  5.8, 2.7],
		[Vector2(0.76, 0.92), PI * 0.72,  Vector3(0.0, -0.05, 0.0),  6.4, 5.1],
	]
	for qc in q_configs:
		var qm := QuadMesh.new(); qm.size = qc[0] as Vector2
		var fm := _get_cozy_fire_mat().duplicate() as ShaderMaterial
		fm.set_shader_parameter("flicker_speed", float(qc[3]))
		fm.set_shader_parameter("phase_offset", ph_base + float(qc[4]))
		fm.set_shader_parameter("intensity", 1.12)
		var fmi := MeshInstance3D.new()
		fmi.mesh = qm; fmi.material_override = fm
		fmi.rotation.y = float(qc[1])
		fmi.position = qc[2] as Vector3
		fmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		flame_root.add_child(fmi)

	# 4. Soft glowing circular ember sparks rising upward!
	var sparks := CPUParticles3D.new()
	var sq := QuadMesh.new(); sq.size = Vector2(0.075, 0.075)
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	sm.albedo_texture = _get_soft_circle_tex()
	sm.albedo_color = Color(1.0, 0.76, 0.26, 0.95)
	sparks.mesh = sq; sparks.material_override = sm
	sparks.amount = 18; sparks.lifetime = 2.0
	sparks.position = Vector3(0.0, 0.50, 0.0)
	sparks.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE; sparks.emission_sphere_radius = 0.22
	sparks.direction = Vector3(0.08, 1.0, 0.04); sparks.spread = 24.0
	sparks.initial_velocity_min = 0.65; sparks.initial_velocity_max = 1.60
	sparks.gravity = Vector3(0.0, 0.28, 0.0)
	sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(sparks)

	# 5. Soft wispy circular smoke puffs drifting gently upward
	var smoke := CPUParticles3D.new()
	var smq := QuadMesh.new(); smq.size = Vector2(0.46, 0.46)
	var smm := StandardMaterial3D.new()
	smm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	smm.albedo_texture = _get_soft_circle_tex()
	smm.albedo_color = Color(0.76, 0.74, 0.84, 0.16)
	smoke.mesh = smq; smoke.material_override = smm
	smoke.amount = 8; smoke.lifetime = 3.4
	smoke.position = Vector3(0.0, 1.08, 0.0)
	smoke.direction = Vector3(0.16, 1.0, 0.08); smoke.spread = 14.0
	smoke.initial_velocity_min = 0.42; smoke.initial_velocity_max = 0.78
	smoke.gravity = Vector3(0.0, 0.16, 0.0)
	smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(smoke)

	# 6. Warm gentle cozy OmniLight3D — rich peach-amber glow keeping grass rich forest green!
	var omni := OmniLight3D.new()
	omni.name = "FireLight"
	omni.position = Vector3(0.0, 0.96, 0.0)
	omni.light_color = Color(1.0, 0.56, 0.24)
	omni.light_energy = 1.45
	omni.omni_range = 10.5
	omni.omni_attenuation = 2.1
	root.add_child(omni)
	_placed_props.append({"node": root, "kind": "campfire", "pos": pos, "radius": 0.62, "height": 0.78, "base_energy": 1.45, "phase": ph_base})
	return root

func get_nearby_stations(radius := 5.8) -> Array[String]:
	var res: Array[String] = []
	if hero == null:
		return res
	var hp := hero.global_position
	for pr in _placed_props:
		var pk := String(pr.get("kind", ""))
		if pk in ["workbench", "furnace", "anvil", "alchemy_table", "campfire"]:
			if (pr["pos"] as Vector3).distance_to(hp) <= radius:
				if not res.has(pk):
					res.append(pk)
	return res

func spawn_demogu_torch_prop(pos: Vector3) -> Node3D:
	# Hytale Carved Obsidian-Plum Pedestal + Forged Iron 4-Prong Claw Brazier cradling a Faceted Demogu Crystal!
	var root := Node3D.new()
	root.name = "DemoguTorch3D"
	root.position = pos
	add_child(root)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Stepped carved obsidian stone foot + riveted forged-iron pole + brass ring collar
	_add_atlas_box(st, Vector3(0.0, 0.07, 0.0), Vector3(0.32, 0.14, 0.32), 2, 1, Color(0.95, 0.92, 1.0))
	_add_atlas_box(st, Vector3(0.0, 0.17, 0.0), Vector3(0.22, 0.08, 0.22), 1, 0, Color(0.88, 0.90, 0.96))
	_add_atlas_box(st, Vector3(0.0, 0.48, 0.0), Vector3(0.11, 0.56, 0.11), 1, 0, Color(0.86, 0.88, 0.95))
	_add_atlas_box(st, Vector3(0.0, 0.72, 0.0), Vector3(0.22, 0.07, 0.22), 1, 1, Color(1.02, 0.90, 0.72))
	# 4 angled forged-iron claw prongs cradling the glowing crystal shard!
	for ci in range(4):
		var ca := float(ci) * (PI * 0.5) + PI * 0.25
		var cx := cos(ca) * 0.11
		var cz := sin(ca) * 0.11
		_add_atlas_rot_box(st, Vector3(cx, 0.84, cz), Vector3(0.045, 0.24, 0.045), Vector3(sin(ca) * 0.28, 0.0, -cos(ca) * 0.28), 1, 0, Color(0.92, 0.94, 1.0))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit(); mi.material_override = _get_prop_mat(); mi.layers = 1
	root.add_child(mi)

	# Faceted glowing Demogu crystal (outer orchid prism + bright pale-violet inner core)
	var cr_root := Node3D.new()
	cr_root.name = "FlameMain"
	cr_root.position = Vector3(0.0, 0.94, 0.0)
	var c_outer := StandardMaterial3D.new()
	c_outer.albedo_color = Color(0.88, 0.34, 0.98, 0.88)
	c_outer.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	c_outer.emission_enabled = true
	c_outer.emission = Color("#D84AFF")
	c_outer.emission_energy_multiplier = 0.85
	c_outer.roughness = 0.22
	var c_inner := StandardMaterial3D.new()
	c_inner.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	c_inner.albedo_color = Color("#FFE2FF")
	var pm := PrismMesh.new()
	pm.size = Vector3(0.18, 0.20, 0.18)
	var p_top := MeshInstance3D.new(); p_top.mesh = pm; p_top.material_override = c_outer; p_top.position = Vector3(0.0, 0.09, 0.0); p_top.rotation.y = PI * 0.25
	p_top.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var p_bot := MeshInstance3D.new(); p_bot.mesh = pm; p_bot.material_override = c_outer; p_bot.position = Vector3(0.0, -0.09, 0.0); p_bot.rotation = Vector3(PI, PI * 0.25, 0.0)
	p_bot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var p_core := MeshInstance3D.new(); var cb := BoxMesh.new(); cb.size = Vector3(0.075, 0.16, 0.075); p_core.mesh = cb; p_core.material_override = c_inner; p_core.rotation.y = PI * 0.25
	p_core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cr_root.add_child(p_top); cr_root.add_child(p_bot); cr_root.add_child(p_core)
	root.add_child(cr_root)

	var omni := OmniLight3D.new()
	omni.name = "FireLight"
	omni.position = Vector3(0.0, 1.12, 0.0)
	omni.light_color = Color("#C468FF")
	omni.light_energy = 1.05
	omni.omni_range = 9.0
	omni.omni_attenuation = 2.0
	root.add_child(omni)
	_placed_props.append({"node": root, "kind": "demogu_torch", "pos": pos, "radius": 0.34, "height": 1.12, "base_energy": 1.05, "phase": fposmod(pos.x * 1.9 + pos.z * 2.1, TAU)})
	return root

func _build_batched_alchemy_flasks(parent: Node3D, opaque_st: SurfaceTool, specs: Array) -> void:
	# Batches ALL 6 sculpted translucent glass flasks & elixirs into just 2 MeshInstance3Ds (-28 draw calls!)
	var glass_st := SurfaceTool.new()
	glass_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var liq_st := SurfaceTool.new()
	liq_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tmp_st := SurfaceTool.new()

	for f in specs:
		var pos: Vector3 = f[0] as Vector3
		var radius: float = float(f[1])
		var neck_h: float = float(f[2])
		var lcol: Color = f[3] as Color

		var bulb_s := SphereMesh.new()
		bulb_s.radius = radius; bulb_s.height = radius * 1.85; bulb_s.radial_segments = 10; bulb_s.rings = 6
		glass_st.append_from(bulb_s, 0, Transform3D(Basis.IDENTITY, pos + Vector3(0.0, radius * 0.92, 0.0)))

		var neck_c := CylinderMesh.new()
		neck_c.top_radius = radius * 0.34; neck_c.bottom_radius = radius * 0.38; neck_c.height = neck_h; neck_c.radial_segments = 8
		glass_st.append_from(neck_c, 0, Transform3D(Basis.IDENTITY, pos + Vector3(0.0, radius * 1.72 + neck_h * 0.45, 0.0)))

		var rim_c := CylinderMesh.new()
		rim_c.top_radius = radius * 0.46; rim_c.bottom_radius = radius * 0.46; rim_c.height = 0.028; rim_c.radial_segments = 8
		glass_st.append_from(rim_c, 0, Transform3D(Basis.IDENTITY, pos + Vector3(0.0, radius * 1.72 + neck_h * 0.92, 0.0)))

		# Colored elixir bulb baked with vertex color into 1 shared liquid mesh!
		var liq_s := SphereMesh.new()
		liq_s.radius = radius * 0.78; liq_s.height = radius * 1.38; liq_s.radial_segments = 10; liq_s.rings = 5
		tmp_st.clear()
		tmp_st.create_from(liq_s, 0)
		var l_arr := tmp_st.commit_to_arrays()
		var verts: PackedVector3Array = l_arr[Mesh.ARRAY_VERTEX]
		var norms: PackedVector3Array = l_arr[Mesh.ARRAY_NORMAL]
		var idx: PackedInt32Array = l_arr[Mesh.ARRAY_INDEX]
		var l_off := pos + Vector3(0.0, radius * 0.78, 0.0)
		for k in range(idx.size()):
			var vi := idx[k]
			var n := norms[vi] if vi < norms.size() else Vector3.UP
			var sh := 0.85 + maxf(n.y, 0.0) * 0.25
			liq_st.set_normal(n)
			liq_st.set_color(Color(clampf(lcol.r * sh, 0.0, 1.0), clampf(lcol.g * sh, 0.0, 1.0), clampf(lcol.b * sh, 0.0, 1.0), 1.0))
			liq_st.add_vertex(verts[vi] + l_off)

		# Cork stopper merged directly into the table's opaque atlas SurfaceTool (0 extra draw calls!)
		_add_atlas_box(opaque_st, pos + Vector3(0.0, radius * 1.72 + neck_h + 0.025, 0.0), Vector3(radius * 0.56, 0.065, radius * 0.56), 2, 0, Color(0.74, 0.54, 0.36))

	var liq_m := StandardMaterial3D.new()
	liq_m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	liq_m.vertex_color_use_as_albedo = true
	var liq_mi := MeshInstance3D.new()
	liq_mi.mesh = liq_st.commit(); liq_mi.material_override = liq_m
	liq_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(liq_mi)

	var glass_m := StandardMaterial3D.new()
	glass_m.albedo_color = Color(0.86, 0.96, 1.0, 0.44)
	glass_m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass_m.roughness = 0.14
	glass_m.metallic = 0.05
	glass_m.cull_mode = BaseMaterial3D.CULL_BACK
	var glass_mi := MeshInstance3D.new()
	glass_mi.mesh = glass_st.commit(); glass_mi.material_override = glass_m
	glass_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(glass_mi)

func spawn_station_prop(kind: String, pos: Vector3) -> Node3D:
	# Authentic Multi-Part Hytale Crafting Stations using Gemini hytale_props_atlas.png (4x2)!
	var root := Node3D.new()
	root.name = kind.capitalize() + "3D"
	root.position = pos
	add_child(root)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ph_base := fposmod(pos.x * 1.7 + pos.z * 2.3, TAU)
	var prop_rad := 0.82
	var prop_h := 1.25
	var base_e := 0.0

	if kind == "furnace":
		# HYTALE STEPPED STONE HEARTH & KILN FURNACE (deep recessed firebox + roaring shader fire + iron straps + chimney + smoke!)
		prop_rad = 0.84; prop_h = 1.80; base_e = 1.50
		var st_col := Color(0.98, 0.98, 0.96)
		var trim_stone := Color(1.02, 1.01, 0.98)
		var iron_c := Color(0.90, 0.93, 0.98)
		# Wide stepped hearth stone base plinth + projecting front stone ash hearth ledge
		_add_atlas_box(st, Vector3(0.0, 0.09, 0.0), Vector3(1.50, 0.18, 1.02), 0, 0, st_col)
		_add_atlas_box(st, Vector3(0.0, 0.07, 0.56), Vector3(1.06, 0.14, 0.24), 3, 1, trim_stone)
		# Left & Right heavy masonry jamb piers + solid back hearth wall -> REAL DEEPLY RECESSED FIREBOX!
		_add_atlas_box(st, Vector3(-0.52, 0.53, 0.02), Vector3(0.38, 0.72, 0.88), 0, 0, st_col)
		_add_atlas_box(st, Vector3( 0.52, 0.53, 0.02), Vector3(0.38, 0.72, 0.88), 0, 0, st_col)
		_add_atlas_box(st, Vector3(0.0, 0.56, -0.32), Vector3(1.38, 0.78, 0.28), 0, 0, Color(0.84, 0.82, 0.80))
		# Stepped upper arch corbels framing the firebox opening
		_add_atlas_box(st, Vector3(-0.29, 0.77, 0.14), Vector3(0.14, 0.16, 0.62), 3, 1, trim_stone)
		_add_atlas_box(st, Vector3( 0.29, 0.77, 0.14), Vector3(0.14, 0.16, 0.62), 3, 1, trim_stone)
		# Heavy overhanging carved stone mantle lintel + hammered iron reinforcement corner bands!
		_add_atlas_box(st, Vector3(0.0, 0.96, 0.04), Vector3(1.56, 0.18, 1.04), 3, 1, trim_stone)
		for sx in [-0.73, 0.73]:
			_add_atlas_box(st, Vector3(sx, 0.54, 0.44), Vector3(0.09, 0.76, 0.09), 1, 0, iron_c)
			_add_atlas_box(st, Vector3(sx, 0.96, 0.54), Vector3(0.14, 0.20, 0.10), 1, 0, iron_c)
		# 3 forged-iron hearth grate bars across lower firebox mouth + horizontal crossbar
		_add_atlas_box(st, Vector3(0.0, 0.28, 0.42), Vector3(0.70, 0.045, 0.05), 1, 0, iron_c)
		for gx in [-0.20, 0.0, 0.20]:
			_add_atlas_box(st, Vector3(gx, 0.36, 0.42), Vector3(0.04, 0.22, 0.045), 1, 0, iron_c)
		# Stepped narrowing stone kiln hood + tapering rectangular chimney stack + beveled slate cap!
		_add_atlas_box(st, Vector3(0.0, 1.17, -0.02), Vector3(1.22, 0.26, 0.84), 0, 0, st_col)
		_add_atlas_box(st, Vector3(0.0, 1.40, -0.07), Vector3(0.86, 0.24, 0.68), 0, 0, st_col)
		_add_atlas_box(st, Vector3(0.0, 1.64, -0.11), Vector3(0.54, 0.30, 0.54), 3, 1, Color(0.92, 0.92, 0.94))
		_add_atlas_box(st, Vector3(0.0, 1.82, -0.11), Vector3(0.66, 0.09, 0.66), 1, 0, Color(0.76, 0.78, 0.82))
		# Small decorative stacked firewood bundle resting beside the right side of the kiln!
		_add_atlas_rot_box(st, Vector3(0.86, 0.12, 0.06), Vector3(0.24, 0.14, 0.46), Vector3(0.0, 0.08, 0.0), 3, 0, Color(0.94, 0.86, 0.78))
		_add_atlas_rot_box(st, Vector3(0.84, 0.24, 0.04), Vector3(0.18, 0.13, 0.44), Vector3(0.0, -0.06, 0.0), 2, 0, Color(0.98, 0.90, 0.80))

		# Real textured Glowing Coal & Ember Bed INSIDE the recessed firebox (tile 0,1)!
		var est := SurfaceTool.new(); est.begin(Mesh.PRIMITIVE_TRIANGLES)
		_add_atlas_box(est, Vector3(0.0, 0.22, 0.06), Vector3(0.64, 0.10, 0.54), 0, 1, Color(1.08, 0.96, 0.86))
		_add_atlas_rot_box(est, Vector3(-0.14, 0.28, 0.08), Vector3(0.22, 0.09, 0.20), Vector3(0.12, 0.4, -0.08), 0, 1, Color(1.12, 0.98, 0.84))
		_add_atlas_rot_box(est, Vector3( 0.15, 0.27, 0.04), Vector3(0.20, 0.08, 0.18), Vector3(-0.08, -0.5, 0.10), 0, 1, Color(1.06, 0.92, 0.80))
		var coal_mi := MeshInstance3D.new()
		coal_mi.mesh = est.commit(); coal_mi.material_override = _get_ember_atlas_mat()
		coal_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(coal_mi)

		# Roaring animated cozy_fire.gdshader flames tucked cleanly inside the recessed firebox!
		var f_root := Node3D.new(); f_root.name = "FlameMain"; f_root.position = Vector3(0.0, 0.50, 0.08)
		root.add_child(f_root)
		for fcfg in [[Vector2(0.56, 0.52), 0.0, 5.4, 0.0], [Vector2(0.50, 0.46), PI * 0.36, 6.2, 2.4]]:
			var qm := QuadMesh.new(); qm.size = fcfg[0] as Vector2
			var fm := _get_cozy_fire_mat().duplicate() as ShaderMaterial
			fm.set_shader_parameter("flicker_speed", float(fcfg[2]))
			fm.set_shader_parameter("phase_offset", ph_base + float(fcfg[3]))
			fm.set_shader_parameter("intensity", 1.15)
			var fmi := MeshInstance3D.new()
			fmi.mesh = qm; fmi.material_override = fm; fmi.rotation.y = float(fcfg[1])
			fmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			f_root.add_child(fmi)

		# Wispy chimney smoke puffs rising gently from the top flue!
		var smoke := CPUParticles3D.new()
		var smq := QuadMesh.new(); smq.size = Vector2(0.42, 0.42)
		var smm := StandardMaterial3D.new()
		smm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		smm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		smm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		smm.albedo_texture = _get_soft_circle_tex()
		smm.albedo_color = Color(0.76, 0.78, 0.84, 0.22)
		smoke.mesh = smq; smoke.material_override = smm
		smoke.amount = 7; smoke.lifetime = 3.0
		smoke.position = Vector3(0.0, 1.92, -0.11)
		smoke.direction = Vector3(0.14, 1.0, 0.06); smoke.spread = 14.0
		smoke.initial_velocity_min = 0.42; smoke.initial_velocity_max = 0.76
		smoke.gravity = Vector3(0.0, 0.14, 0.0)
		smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(smoke)

		var fo := OmniLight3D.new(); fo.name = "FireLight"
		fo.position = Vector3(0.0, 0.56, 0.58)
		fo.light_color = Color(1.0, 0.54, 0.20); fo.light_energy = base_e; fo.omni_range = 8.5; fo.omni_attenuation = 1.9
		root.add_child(fo)

	elif kind == "anvil":
		# HYTALE COMPOSITE BLACKSMITH'S ANVIL STATION (Tapered Horn Anvil + Walnut Stump + Attached Stone Coal Forge Brazier!)
		prop_rad = 0.86; prop_h = 1.12; base_e = 0.95
		var iron_hi := Color(1.02, 1.05, 1.10)
		var iron_mid := Color(0.88, 0.92, 0.98)
		var wal := Color(0.96, 0.90, 0.84)
		# Left 2/3: Thick dark walnut chopping-block base bound with forged iron bands
		_add_atlas_box(st, Vector3(-0.24, 0.15, 0.02), Vector3(0.76, 0.30, 0.54), 3, 0, wal)
		_add_atlas_box(st, Vector3(-0.24, 0.09, 0.02), Vector3(0.80, 0.06, 0.58), 1, 0, iron_mid)
		_add_atlas_box(st, Vector3(-0.24, 0.24, 0.02), Vector3(0.80, 0.06, 0.58), 1, 0, iron_mid)
		# Sculpted cast-iron anvil foot, narrow waist, wide flat workface & square hardy-hole heel
		_add_atlas_box(st, Vector3(-0.24, 0.36, 0.02), Vector3(0.60, 0.12, 0.40), 1, 0, iron_mid)
		_add_atlas_box(st, Vector3(-0.24, 0.52, 0.02), Vector3(0.36, 0.22, 0.26), 1, 0, Color(0.80, 0.84, 0.90))
		_add_atlas_box(st, Vector3(-0.22, 0.70, 0.02), Vector3(0.68, 0.16, 0.36), 1, 0, iron_hi)
		_add_atlas_box(st, Vector3( 0.18, 0.72, 0.02), Vector3(0.18, 0.12, 0.30), 1, 0, iron_hi) # Square right heel
		# Multi-step tapered blacksmith horn extending left!
		_add_atlas_box(st, Vector3(-0.62, 0.71, 0.02), Vector3(0.16, 0.13, 0.28), 1, 0, iron_hi)
		_add_atlas_box(st, Vector3(-0.75, 0.72, 0.02), Vector3(0.14, 0.10, 0.20), 1, 0, iron_hi)
		_add_atlas_box(st, Vector3(-0.86, 0.73, 0.02), Vector3(0.11, 0.07, 0.12), 1, 0, iron_hi)
		# Forging hammer resting diagonally across the anvil face
		_add_atlas_rot_box(st, Vector3(-0.34, 0.81, 0.08), Vector3(0.34, 0.045, 0.05), Vector3(0.0, 0.38, 0.0), 2, 0, Color(1.0, 0.94, 0.86))
		_add_atlas_rot_box(st, Vector3(-0.20, 0.83, 0.02), Vector3(0.10, 0.09, 0.16), Vector3(0.0, 0.38, 0.0), 1, 0, iron_hi)
		# Rear dark walnut tool rack frame holding forged tongs
		_add_atlas_box(st, Vector3(-0.56, 0.54, -0.32), Vector3(0.09, 1.08, 0.09), 3, 0, wal)
		_add_atlas_box(st, Vector3( 0.10, 0.54, -0.32), Vector3(0.09, 1.08, 0.09), 3, 0, wal)
		_add_atlas_box(st, Vector3(-0.23, 1.02, -0.32), Vector3(0.78, 0.09, 0.10), 3, 0, wal)
		_add_atlas_box(st, Vector3(-0.36, 0.86, -0.28), Vector3(0.05, 0.30, 0.04), 1, 0, iron_hi)
		_add_atlas_box(st, Vector3(-0.10, 0.88, -0.28), Vector3(0.06, 0.26, 0.04), 1, 0, iron_hi)
		# Right 1/3: Attached Hytale Stone Coal Forge Brazier Box!
		_add_atlas_box(st, Vector3(0.56, 0.26, 0.0), Vector3(0.58, 0.52, 0.58), 0, 0, Color(0.96, 0.96, 0.94))
		_add_atlas_box(st, Vector3(0.56, 0.56, -0.24), Vector3(0.60, 0.14, 0.12), 3, 1, Color(1.0, 0.98, 0.96))
		_add_atlas_box(st, Vector3(0.56, 0.56,  0.24), Vector3(0.60, 0.14, 0.12), 3, 1, Color(1.0, 0.98, 0.96))
		_add_atlas_box(st, Vector3(0.32, 0.56, 0.0), Vector3(0.12, 0.14, 0.42), 3, 1, Color(1.0, 0.98, 0.96))
		_add_atlas_box(st, Vector3(0.80, 0.56, 0.0), Vector3(0.12, 0.14, 0.42), 3, 1, Color(1.0, 0.98, 0.96))
		_add_atlas_box(st, Vector3(0.56, 0.46, 0.0), Vector3(0.64, 0.08, 0.64), 1, 0, iron_mid)

		# Glowing coal bed inside forge brazier + glowing hot iron billet resting on anvil!
		var est := SurfaceTool.new(); est.begin(Mesh.PRIMITIVE_TRIANGLES)
		_add_atlas_box(est, Vector3(0.56, 0.56, 0.0), Vector3(0.38, 0.08, 0.38), 0, 1, Color(1.10, 0.96, 0.84))
		_add_atlas_rot_box(est, Vector3(-0.02, 0.80, -0.06), Vector3(0.22, 0.04, 0.08), Vector3(0.0, -0.22, 0.0), 0, 1, Color(1.15, 0.90, 0.62))
		var coal_mi := MeshInstance3D.new()
		coal_mi.mesh = est.commit(); coal_mi.material_override = _get_ember_atlas_mat()
		coal_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(coal_mi)

		var sparks := CPUParticles3D.new()
		var sq := QuadMesh.new(); sq.size = Vector2(0.065, 0.065)
		var sm := StandardMaterial3D.new()
		sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		sm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		sm.albedo_texture = _get_soft_circle_tex()
		sm.albedo_color = Color(1.0, 0.72, 0.24, 0.92)
		sparks.mesh = sq; sparks.material_override = sm
		sparks.amount = 10; sparks.lifetime = 1.6
		sparks.position = Vector3(0.56, 0.66, 0.0)
		sparks.direction = Vector3(0.0, 1.0, 0.0); sparks.spread = 28.0
		sparks.initial_velocity_min = 0.45; sparks.initial_velocity_max = 1.05
		sparks.gravity = Vector3(0.0, 0.15, 0.0)
		sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(sparks)

		var fo := OmniLight3D.new(); fo.name = "FireLight"
		fo.position = Vector3(0.56, 0.88, 0.0)
		fo.light_color = Color(1.0, 0.56, 0.22); fo.light_energy = base_e; fo.omni_range = 6.2; fo.omni_attenuation = 2.0
		root.add_child(fo)

	elif kind == "alchemy_table":
		# HYTALE ALCHEMIST'S WORKBENCH (Carved Castle Stone T-Pedestal + Sculpted Glass Flasks + Curved Copper Alembic Coil + Grimoire!)
		prop_rad = 0.84; prop_h = 1.32
		var stone_top := Color(1.02, 1.02, 1.0)
		var stone_leg := Color(0.95, 0.95, 0.94)
		var copper := Color(1.08, 0.86, 0.64)
		# Carved olive-grey castle stone slab tabletop + beveled hearth stone apron
		_add_atlas_box(st, Vector3(0.0, 0.78, 0.0), Vector3(1.54, 0.15, 0.86), 3, 1, stone_top)
		_add_atlas_box(st, Vector3(0.0, 0.67, 0.0), Vector3(1.36, 0.09, 0.70), 0, 0, stone_leg)
		# Twin heavy sculpted stone T-pedestal legs + stepped plinth feet + stone stretcher beam
		for lx in [-0.50, 0.50]:
			_add_atlas_box(st, Vector3(lx, 0.08, 0.0), Vector3(0.32, 0.16, 0.72), 0, 0, stone_leg)
			_add_atlas_box(st, Vector3(lx, 0.40, 0.0), Vector3(0.24, 0.52, 0.48), 3, 1, stone_top)
		_add_atlas_box(st, Vector3(0.0, 0.24, 0.0), Vector3(0.86, 0.14, 0.22), 0, 0, stone_leg)
		# Dark walnut flask ring stand on left (x=-0.46, z=0.08) + brass burner ring center (x=0.02, z=-0.10)
		_add_atlas_box(st, Vector3(-0.46, 0.88, 0.08), Vector3(0.26, 0.05, 0.26), 3, 0, Color(0.94, 0.88, 0.82))
		_add_atlas_box(st, Vector3( 0.02, 0.88, -0.10), Vector3(0.28, 0.06, 0.28), 1, 1, copper)
		# Curved multi-segment hammered copper/brass Alembic Condenser Coil arching from center flask -> right ruby flask!
		_add_atlas_box(st, Vector3(0.02, 1.30, -0.10), Vector3(0.055, 0.16, 0.055), 1, 1, copper)
		_add_atlas_rot_box(st, Vector3(0.14, 1.38, -0.09), Vector3(0.24, 0.05, 0.05), Vector3(0.0, 0.0, 0.26), 1, 1, copper)
		_add_atlas_rot_box(st, Vector3(0.32, 1.34, -0.08), Vector3(0.22, 0.05, 0.05), Vector3(0.0, 0.0, -0.45), 1, 1, copper)
		_add_atlas_box(st, Vector3(0.42, 1.21, -0.06), Vector3(0.045, 0.20, 0.045), 1, 1, copper)
		# Honey-oak 3-vial potion rack on back-left
		_add_atlas_box(st, Vector3(-0.22, 0.89, -0.28), Vector3(0.40, 0.05, 0.14), 2, 0, Color(1.0, 0.94, 0.86))
		_add_atlas_box(st, Vector3(-0.40, 0.98, -0.28), Vector3(0.05, 0.22, 0.12), 3, 0, Color(0.95, 0.88, 0.82))
		_add_atlas_box(st, Vector3(-0.04, 0.98, -0.28), Vector3(0.05, 0.22, 0.12), 3, 0, Color(0.95, 0.88, 0.82))
		_add_atlas_box(st, Vector3(-0.22, 1.04, -0.28), Vector3(0.38, 0.04, 0.08), 2, 0, Color(1.0, 0.94, 0.86))
		# Open leather-bound Alchemy Grimoire on front-right (cream pages + walnut spine)
		_add_atlas_rot_box(st, Vector3(0.38, 0.875, 0.22), Vector3(0.42, 0.04, 0.30), Vector3(0.0, -0.18, 0.0), 3, 0, Color(0.86, 0.70, 0.60))
		_add_atlas_rot_box(st, Vector3(0.28, 0.900, 0.23), Vector3(0.18, 0.03, 0.26), Vector3(0.0, -0.18, 0.09), 3, 1, Color("#ECE4CC"))
		_add_atlas_rot_box(st, Vector3(0.47, 0.900, 0.20), Vector3(0.18, 0.03, 0.26), Vector3(0.0, -0.18, -0.09), 3, 1, Color("#ECE4CC"))
		# Small carved stone mortar & wooden pestle on back-far-left
		_add_atlas_box(st, Vector3(-0.56, 0.92, -0.22), Vector3(0.18, 0.13, 0.18), 0, 0, stone_top)
		_add_atlas_rot_box(st, Vector3(-0.54, 1.01, -0.20), Vector3(0.045, 0.18, 0.045), Vector3(0.25, 0.0, -0.35), 2, 0, Color(1.0, 0.92, 0.84))

		# Sculpted Translucent Glass Flasks batched into just 2 draw calls (-28 draw calls!)
		_build_batched_alchemy_flasks(root, st, [
			[Vector3(-0.46, 0.90,  0.08), 0.115, 0.11, Color("#34E878")],
			[Vector3( 0.02, 0.90, -0.10), 0.135, 0.14, Color("#38D8FF")],
			[Vector3( 0.42, 0.86, -0.06), 0.095, 0.10, Color("#FF4668")],
			[Vector3(-0.31, 0.91, -0.28), 0.042, 0.07, Color("#FF485A")],
			[Vector3(-0.22, 0.91, -0.28), 0.042, 0.07, Color("#C458FF")],
			[Vector3(-0.13, 0.91, -0.28), 0.042, 0.07, Color("#FFD244")],
		])

		var ao := OmniLight3D.new()
		ao.position = Vector3(0.0, 1.28, 0.05)
		ao.light_color = Color("#5AE8C8"); ao.light_energy = 0.55; ao.omni_range = 4.8; ao.omni_attenuation = 2.0
		root.add_child(ao)

	else: # Storage Chest (Honey Oak planks + forged iron bands + domed lid + brass clasp)
		prop_rad = 0.68; prop_h = 0.84
		_add_atlas_box(st, Vector3(0.0, 0.28, 0.0), Vector3(1.04, 0.54, 0.72), 2, 0, Color(1.02, 0.96, 0.88))
		_add_atlas_box(st, Vector3(0.0, 0.62, 0.0), Vector3(1.08, 0.18, 0.76), 2, 0, Color(1.04, 0.98, 0.90))
		_add_atlas_box(st, Vector3(0.0, 0.73, 0.0), Vector3(0.94, 0.08, 0.58), 2, 0, Color(1.00, 0.94, 0.86))
		for cx in [-0.46, 0.46]:
			_add_atlas_box(st, Vector3(cx, 0.40, 0.0), Vector3(0.12, 0.72, 0.78), 1, 0, Color(0.94, 0.96, 1.0))
		_add_atlas_box(st, Vector3(0.0, 0.50, 0.37), Vector3(0.18, 0.20, 0.08), 1, 1, Color(1.08, 0.96, 0.70))

	var mi := MeshInstance3D.new()
	mi.mesh = st.commit(); mi.material_override = _get_prop_mat(); mi.layers = 1
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if OS.has_feature("mobile") else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	root.add_child(mi)
	_placed_props.append({"node": root, "kind": kind, "pos": pos, "radius": prop_rad, "height": prop_h, "base_energy": base_e, "phase": ph_base})
	return root

func _complete_mining(kind: String, hit_vox: Dictionary, hit_tree: Dictionary, hit_prop: Dictionary, center_w: Vector3, chip_col: Color) -> void:
	_reset_mining()
	_spawn_debris_burst(center_w, chip_col, 20, 4.4)
	hero.add_camera_punch(0.18)

	if kind == "voxel":
		var cell: Vector3i = hit_vox["pos"]
		var vid: int = int(hit_vox["id"])
		chunk_manager.set_voxel_world(cell.x, cell.y, cell.z, VoxelIds.AIR)
		var drop_id := VoxelIds.get_drop_item_id(vid)
		if drop_id != "":
			var d_col := Color(String((GameData.ITEMS.get(drop_id, {}) as Dictionary).get("col", "#C8C8C8")))
			spawn_ground_drop(center_w, drop_id, 1, d_col)
	elif kind == "tree":
		var tp_raw: Vector3 = hit_tree["pos"]
		var fall_dir := (tp_raw - hero.global_position)
		fall_dir.y = 0.0
		var info := chunk_manager.break_tree_trunk(hit_tree["col"] as Vector2i, int(hit_tree["rec_idx"]), fall_dir)
		if not info.is_empty():
			var tp: Vector3 = info["pos"]
			var fdir: Vector3 = info.get("fall_dir", Vector3.RIGHT)
			_spawn_debris_burst(tp + Vector3(0.0, 2.2, 0.0), Color("#4A8C38"), 22, 5.0)
			# Scatter real physical logs, sticks, leaves & occasional apples along the fallen trunk!
			for wi in range(4):
				var lp := tp + fdir * (0.9 + float(wi) * 0.72) + Vector3(0.0, 0.45, 0.0)
				spawn_ground_drop(lp, "wood", 1, Color("#9E6E3B"), fdir)
			spawn_ground_drop(tp + fdir * 1.9 + Vector3(0.0, 0.55, 0.0), "stick", 2, Color("#B4844C"), fdir)
			spawn_ground_drop(tp + fdir * 3.1 + Vector3(0.0, 0.65, 0.0), "leaves", 2, Color("#4E923C"), fdir)
			if int(Time.get_ticks_msec()) % 3 == 0:
				spawn_ground_drop(tp + fdir * 3.4 + Vector3(0.0, 0.85, 0.0), "apple", 1, Color("#D84838"), fdir)
	elif kind == "prop":
		var pi: int = int(hit_prop["idx"])
		if pi >= 0 and pi < _placed_props.size():
			var pr: Dictionary = _placed_props[pi]
			var pnode: Node3D = pr["node"] as Node3D
			var pkind := String(pr["kind"])
			if is_instance_valid(pnode):
				pnode.queue_free()
			_placed_props.remove_at(pi)
			var p_col := Color(String((GameData.ITEMS.get(pkind, {}) as Dictionary).get("col", "#FFD87A")))
			spawn_ground_drop(center_w, pkind, 1, p_col)

func _on_mine_block(origin: Vector3, forward: Vector3) -> void:
	# Single tap breaks grass/flowers/bushes immediately OR gives a tactile chip pulse on solid blocks/trees!
	var sel_id := game_data.get_selected_item_id()
	var hit_vox := chunk_manager.raycast_voxel(origin, forward, 5.6)
	var hit_tree := chunk_manager.raycast_tree_trunk(origin, forward, 5.2)
	var hit_prop := _raycast_placed_prop(origin, forward, 5.2)
	var dg := _get_dynamic_grass()
	var hit_flora: Dictionary = dg.raycast_flora(origin, forward, 4.6) if dg != null else {"hit": false}

	var kind := ""
	var best_d := 99.0
	if bool(hit_vox.get("hit", false)) and float(hit_vox["dist"]) < best_d:
		best_d = float(hit_vox["dist"]); kind = "voxel"
	if bool(hit_tree.get("hit", false)) and float(hit_tree["dist"]) < best_d:
		best_d = float(hit_tree["dist"]); kind = "tree"
	if bool(hit_prop.get("hit", false)) and float(hit_prop["dist"]) < best_d:
		best_d = float(hit_prop["dist"]); kind = "prop"
	if bool(hit_flora.get("hit", false)) and float(hit_flora["dist"]) <= best_d + 0.28:
		best_d = float(hit_flora["dist"]); kind = "flora"
	if kind == "":
		return

	if kind == "flora" and dg != null:
		var brk := dg.break_flora_at(hit_flora["cell"] as Vector2i)
		if bool(brk.get("broken", false)):
			_spawn_flora_drop(String(brk["kind"]), brk["pos"] as Vector3)
			hero.add_camera_punch(0.04)
		return

	var base_time := 1.0
	var pref_tool := ""
	var chip_col := Color("#9A846A")
	var chip_pos := origin + forward * 2.0
	if kind == "voxel":
		var cell: Vector3i = hit_vox["pos"]
		var vid: int = int(hit_vox["id"])
		var min_pow := VoxelIds.get_min_pick_power(vid)
		var info: Dictionary = GameData.ITEMS.get(sel_id, {})
		if min_pow > 0 and (String(info.get("kind", "")) != "pickaxe" or int(info.get("power", 0)) < min_pow):
			if hud != null:
				hud.show_toast("Precisa de Picareta Poder %d+!" % min_pow, Color("#FF9A5A"))
			return
		if _mine_target_kind != "voxel" or cell != _mine_target:
			_mine_target_kind = "voxel"; _mine_target = cell; _mine_progress = 0.0
		base_time = VoxelIds.get_hardness(vid)
		pref_tool = VoxelIds.get_preferred_tool(vid)
		chip_col = VoxelIds.get_particle_color(vid)
		chip_pos = Vector3(cell) + Vector3(0.5, 0.5, 0.5)
	elif kind == "tree":
		var tk: Vector2i = hit_tree["col"]
		var ti: int = int(hit_tree["rec_idx"])
		if _mine_target_kind != "tree" or tk != _mine_tree_key or ti != _mine_tree_idx:
			_mine_target_kind = "tree"; _mine_tree_key = tk; _mine_tree_idx = ti; _mine_progress = 0.0
		base_time = 2.35
		pref_tool = "axe"
		chip_col = Color("#6E4B2B")
		chip_pos = hit_tree["hit_world"]
	else:
		var pi: int = int(hit_prop["idx"])
		if pi >= 0 and pi < _placed_props.size():
			var pkind_m := String((_placed_props[pi] as Dictionary).get("kind", ""))
			if pkind_m == "clay_pot" or pkind_m == "demogu_pot":
				_shatter_pot(pi)
				return
			if pkind_m == "ruin_chest" or pkind_m == "citadel_chest":
				open_reward_chest(_placed_props[pi] as Dictionary)
				return
		if _mine_target_kind != "prop" or pi != _mine_prop_idx:
			_mine_target_kind = "prop"; _mine_prop_idx = pi; _mine_progress = 0.0
		base_time = 0.85
		pref_tool = "axe"
		chip_col = Color("#A87A48")
		chip_pos = _sel_box.position

	var eff_spd := _get_tool_speed_mult(pref_tool, sel_id)
	_mine_progress += (0.20 * eff_spd) / maxf(base_time, 0.18)
	_spawn_debris_burst(chip_pos, chip_col, 7, 2.7)
	if kind == "tree" and chunk_manager.has_method("shake_tree_trunk"):
		chunk_manager.call("shake_tree_trunk", hit_tree["col"] as Vector2i, int(hit_tree["rec_idx"]), forward)
		_spawn_debris_burst(chip_pos + Vector3(0.0, 2.8, 0.0), Color("#4E9A38"), 5, 2.0)
	hero.add_camera_punch(0.06)
	if hud != null:
		hud.update_mining_progress(_mine_progress)
	if _mine_progress >= 1.0:
		_complete_mining(kind, hit_vox, hit_tree, hit_prop, chip_pos, chip_col)

func _on_use_or_place(origin: Vector3, forward: Vector3) -> void:
	var sel_id := game_data.get_selected_item_id()
	var sinfo: Dictionary = GameData.ITEMS.get(sel_id, {})
	var skind := String(sinfo.get("kind", ""))

	# 1. Interact with Workbench / Furnace / Anvil / Alchemy Table / Reward Chest / Campfire!
	var hp := _raycast_placed_prop(origin, forward, 4.6)
	if bool(hp.get("hit", false)):
		var pr: Dictionary = hp["prop"] as Dictionary
		var pk := String(pr["kind"])
		if pk == "ruin_chest" or pk == "citadel_chest":
			open_reward_chest(pr)
			return
		if pk == "campfire":
			hero.toggle_sit()
			if hud != null:
				hud.show_toast("Aquecendo-se na fogueira! (Regen+)" if hero.is_sitting else "Levantou-se da fogueira.", Color("#FFB85A"))
			return
		if pk in ["workbench", "furnace", "anvil", "alchemy_table", "chest"]:
			if inventory_ui != null:
				hero.controls_locked = true
				hero.move_input = Vector2.ZERO
				if hud != null: hud.visible = false
				var tab := "barras" if pk == "furnace" else ("espada" if pk == "anvil" else ("alquimia" if pk == "alchemy_table" else "sobrev"))
				var near := get_nearby_stations()
				if not near.has(pk):
					near.append(pk)
				inventory_ui.open_inventory(tab, near)
				return

	# 2. Drink Potions & Eat Foods (restores Hunger + HP + Stamina + Buffs, works even in Minecart!)
	if skind == "food" or skind == "potion":
		var heal_amt := int(sinfo.get("heal", 0))
		var hunger_amt := int(sinfo.get("hunger", 0))
		var stam_amt := int(sinfo.get("stamina", 0))
		var buff_id := String(sinfo.get("buff", ""))
		var buff_dur := float(sinfo.get("buff_dur", 0.0))
		var useful := (hunger_amt > 0 and hero.hunger < hero.max_hunger - 1.0) or (heal_amt > 0 and hero.hp < hero.max_hp) or (stam_amt > 0 and hero.stamina < hero.max_stamina) or (buff_id != "")
		if useful:
			if hunger_amt > 0:
				hero.hunger = minf(hero.max_hunger, hero.hunger + float(hunger_amt))
			if heal_amt > 0:
				hero.hp = minf(hero.max_hp, hero.hp + float(heal_amt))
				spawn_damage_number(hero.position + Vector3(0.0, 2.0, 0.0), "+%d" % heal_amt, Color("#6CFF88"))
			if stam_amt > 0:
				hero.stamina = minf(hero.max_stamina, hero.stamina + float(stam_amt))
			if buff_id != "" and buff_dur > 0.0:
				hero.apply_buff(buff_id, buff_dur)
			game_data._consume_item(sel_id, 1)
			game_data.save_profile()
			var bcol := Color(String(sinfo.get("col", "#6CFF88")))
			_spawn_debris_burst(hero.global_position + Vector3(0.0, 1.35, 0.0), bcol, 10, 3.0)
			if hud != null:
				hud.refresh_hotbar()
				var msg := String(sinfo.get("name", sel_id))
				if hunger_amt > 0 and heal_amt > 0:
					msg += " (+%d Fome, +%d Vida)" % [hunger_amt, heal_amt]
				elif buff_id != "":
					msg += " (%ds)" % int(buff_dur)
				elif heal_amt > 0:
					msg += " (+%d Vida)" % heal_amt
				hud.show_toast(msg, bcol)
		else:
			if hud != null:
				hud.show_toast("Vida, Fome e Energia ja estao cheias!", Color("#B8D4E8"))
		return

	# 2b. Mount or Dismount nearby 3D Terraria Minecart!
	if minecart_sys != null and minecart_sys.try_interact_nearest_cart(3.5):
		return

	# 3. Place station, Rail, Minecart or voxel block flush on exact DDA hit face!
	var hit := chunk_manager.raycast_voxel(origin, forward, 5.6)
	if not bool(hit.get("hit", false)):
		return
	var place_pos: Vector3i = hit["place_pos"]
	var world_p := Vector3(place_pos) + Vector3(0.5, 0.0, 0.5)
	if sel_id == "rail_item" and minecart_sys != null:
		if minecart_sys.place_voxel_rail(place_pos, forward):
			game_data._consume_item("rail_item", 1)
			if hud != null: hud.refresh_hotbar(); hud.show_toast("Trilho posicionado!", Color("#C4D2E4"))
		return
	elif sel_id == "minecart_item" and minecart_sys != null:
		minecart_sys.spawn_free_cart_at(world_p, forward)
		game_data._consume_item("minecart_item", 1)
		if hud != null: hud.refresh_hotbar(); hud.show_toast("Carrinho colocado! Pressione Usar para subir.", Color("#FFD86A"))
		return
	elif sel_id == "workbench":
		spawn_workbench_prop(world_p)
		game_data._consume_item("workbench", 1)
		game_data.save_profile()
		if hud != null: hud.refresh_hotbar(); hud.show_toast("Bancada posicionada! Use para craftar.", HytaleTheme.COL_GOLD_TEXT)
		return
	elif sel_id == "torch":
		spawn_torch_prop(world_p)
		game_data._consume_item("torch", 1)
		if hud != null: hud.refresh_hotbar(); hud.show_toast("Tocha acesa!", Color("#FFB85A"))
		return
	elif sel_id == "demogu_torch":
		spawn_demogu_torch_prop(world_p)
		game_data._consume_item("demogu_torch", 1)
		if hud != null: hud.refresh_hotbar(); hud.show_toast("Tocha Demogu acesa!", Color("#F044FF"))
		return
	elif sel_id == "campfire":
		spawn_campfire_prop(world_p)
		hero.set_campfire_respawn(world_p)
		game_data._consume_item("campfire", 1)
		game_data.save_profile()
		if hud != null: hud.refresh_hotbar(); hud.show_toast("Fogueira acesa! Ponto de renascimento salvo.", Color("#FF9444"))
		return
	elif sel_id in ["furnace", "anvil", "alchemy_table", "chest"]:
		spawn_station_prop(sel_id, world_p)
		game_data._consume_item(sel_id, 1)
		game_data.save_profile()
		if hud != null: hud.refresh_hotbar(); hud.show_toast("%s posicionada! Use para craftar." % String(sinfo.get("name", sel_id)), HytaleTheme.COL_GOLD_TEXT)
		return
	# Place real voxel blocks (Dirt, Stone, Wood, Oak Planks, Cobble Brick, Demogu Brick/Wall, Magma, Pillars, etc.)!
	var vid_place := VoxelIds.get_place_voxel_id(sel_id)
	if vid_place != VoxelIds.AIR:
		var box_c := Vector3(place_pos) + Vector3(0.5, 0.5, 0.5)
		var player_c := hero.global_position
		if absf(box_c.x - player_c.x) < 0.78 and absf(box_c.z - player_c.z) < 0.78 and box_c.y + 0.5 > player_c.y + 0.05 and box_c.y - 0.5 < player_c.y + 1.72:
			return
		if chunk_manager.set_voxel_world(place_pos.x, place_pos.y, place_pos.z, vid_place):
			game_data._consume_item(sel_id, 1)
			_spawn_debris_burst(box_c, VoxelIds.get_particle_color(vid_place), 6, 2.0)
			if hud != null: hud.refresh_hotbar()

func spawn_pot_prop(kind: String, pos: Vector3) -> Dictionary:
	# Breakable Terraria Clay / Demogu Citadel Amphora Pot mapped onto Gemini hytale_props_atlas.png!
	var root := Node3D.new()
	root.name = "Pot_%s" % kind
	root.position = pos
	add_child(root)

	var is_dm := (kind == "demogu_pot")
	var body_col := 2 if is_dm else 1
	var body_row := 1
	var base_c := Color(1.02, 0.96, 1.06) if is_dm else Color(1.06, 0.96, 0.90)
	var band_c := Color(0.86, 0.80, 0.96) if is_dm else Color(0.84, 0.72, 0.66)
	var rim_c  := Color(1.08, 0.95, 0.72) if is_dm else Color(1.08, 0.98, 0.90)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Tapered plinth foot, wide amphora belly, carved waist band, narrow neck & rolled rim!
	_add_atlas_box(st, Vector3(0.0, 0.06, 0.0), Vector3(0.36, 0.12, 0.36), body_col, body_row, band_c)
	_add_atlas_box(st, Vector3(0.0, 0.27, 0.0), Vector3(0.56, 0.32, 0.56), body_col, body_row, base_c)
	_add_atlas_box(st, Vector3(0.0, 0.30, 0.0), Vector3(0.60, 0.09, 0.60), 1, 1 if is_dm else 0, rim_c if is_dm else band_c)
	_add_atlas_box(st, Vector3(0.0, 0.49, 0.0), Vector3(0.32, 0.16, 0.32), body_col, body_row, base_c)
	_add_atlas_box(st, Vector3(0.0, 0.60, 0.0), Vector3(0.46, 0.08, 0.46), 1, 1, rim_c)
	# Sculpted amphora side handles
	_add_atlas_box(st, Vector3(-0.29, 0.44, 0.0), Vector3(0.08, 0.18, 0.10), 1, 1, band_c)
	_add_atlas_box(st, Vector3( 0.29, 0.44, 0.0), Vector3(0.08, 0.18, 0.10), 1, 1, band_c)

	var mi := MeshInstance3D.new()
	mi.mesh = st.commit(); mi.material_override = _get_prop_mat(); mi.layers = 1
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)

	if is_dm:
		# Subtle faceted magenta Demogu seal jewel inlaid on front & back of Citadel urn!
		var gm := StandardMaterial3D.new()
		gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		gm.albedo_color = Color("#E454FF")
		var gb := BoxMesh.new(); gb.size = Vector3(0.11, 0.14, 0.61)
		var gmi := MeshInstance3D.new(); gmi.mesh = gb; gmi.material_override = gm; gmi.position = Vector3(0.0, 0.30, 0.0)
		gmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(gmi)

	var rec := {"node": root, "kind": kind, "pos": pos, "radius": 0.46, "height": 0.72}
	_placed_props.append(rec)
	return rec

func _shatter_pot(prop_idx: int) -> void:
	if prop_idx < 0 or prop_idx >= _placed_props.size():
		return
	var pr: Dictionary = _placed_props[prop_idx]
	var pnode: Node3D = pr["node"] as Node3D
	var pkind := String(pr.get("kind", "clay_pot"))
	var pos: Vector3 = pr["pos"] as Vector3
	if pnode != null and is_instance_valid(pnode):
		pnode.queue_free()
	_placed_props.remove_at(prop_idx)

	var is_dm := (pkind == "demogu_pot")
	_spawn_debris_burst(pos + Vector3(0.0, 0.36, 0.0), Color("#E848FF") if is_dm else Color("#C86D44"), 16, 4.4)
	if hero != null:
		hero.add_camera_punch(0.08)

	# Terraria-authentic pot loot fountain!
	var r := randf()
	var sc := Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)).normalized()
	if is_dm:
		spawn_ground_drop(pos + Vector3(0.0, 0.35, 0.0), "gold_coin", randi_range(1, 3), Color("#FFD644"), sc)
		if r < 0.32:
			spawn_ground_drop(pos + Vector3(0.0, 0.45, 0.0), "demogu_shard", 1, Color("#F044FF"), -sc)
		elif r < 0.56:
			spawn_ground_drop(pos + Vector3(0.0, 0.45, 0.0), "ammo_shell", randi_range(3, 6), Color("#E8B848"), -sc)
		elif r < 0.78:
			spawn_ground_drop(pos + Vector3(0.0, 0.45, 0.0), "potion_hp" if randf() < 0.5 else "potion_fire_res", 1, Color("#FF465A"), -sc)
		else:
			spawn_ground_drop(pos + Vector3(0.0, 0.45, 0.0), "bomb_demogu", 2, Color("#D83AFF"), -sc)
		spawn_ground_drop(pos + Vector3(0.0, 0.40, 0.0), "demogu_torch", 2, Color("#E456FF"), Vector3(-sc.z, 0.0, sc.x))
	else:
		spawn_ground_drop(pos + Vector3(0.0, 0.35, 0.0), "coin_silver" if r > 0.4 else "coin_copper", randi_range(2, 5), Color("#D8E4F0"), sc)
		if r < 0.40:
			spawn_ground_drop(pos + Vector3(0.0, 0.45, 0.0), "torch", randi_range(2, 4), Color("#FFB85A"), -sc)
		elif r < 0.72:
			spawn_ground_drop(pos + Vector3(0.0, 0.45, 0.0), "potion_hp", 1, Color("#FF465A"), -sc)
		else:
			spawn_ground_drop(pos + Vector3(0.0, 0.45, 0.0), "ammo_shell", 3, Color("#E8B848"), -sc)

func spawn_reward_chest_prop(kind: String, pos: Vector3, rot_y := 0.0) -> Dictionary:
	# Ornate Hytale 3D Reward Chest mapped onto Gemini hytale_props_atlas.png with Hinged LidPivot!
	var root := Node3D.new()
	root.name = "RewardChest_%s" % kind
	root.position = pos
	root.rotation.y = rot_y
	add_child(root)

	var is_cit := (kind == "citadel_chest")
	var body_col := 2 if is_cit else 2
	var body_row := 1 if is_cit else 0 # (2,1)=Carved Demogu Brick | (2,0)=Honey Oak Planks
	var band_col := 1
	var band_row := 1 if is_cit else 0 # (1,1)=Aged Brass | (1,0)=Hammered Iron
	var wood_c := Color(1.02, 0.96, 1.06) if is_cit else Color(1.04, 0.96, 0.88)
	var trim_c := Color(1.12, 0.96, 0.68) if is_cit else Color(0.94, 0.96, 1.0)
	var gem_c  := Color("#F052FF") if is_cit else Color("#40E888")

	# Lower chest base body + forged corner straps & lower molding
	var st_b := SurfaceTool.new()
	st_b.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_atlas_box(st_b, Vector3(0.0, 0.25, 0.0), Vector3(1.06, 0.48, 0.72), body_col, body_row, wood_c)
	for cx in [-0.47, 0.47]:
		_add_atlas_box(st_b, Vector3(cx, 0.25, 0.0), Vector3(0.14, 0.50, 0.76), band_col, band_row, trim_c)
	_add_atlas_box(st_b, Vector3(0.0, 0.05, 0.0), Vector3(1.12, 0.10, 0.78), band_col, band_row, trim_c)
	_add_atlas_box(st_b, Vector3(0.0, 0.42, 0.37), Vector3(0.22, 0.22, 0.07), 1, 1, Color(1.12, 0.96, 0.68))
	var bmi := MeshInstance3D.new()
	bmi.mesh = st_b.commit(); bmi.material_override = _get_prop_mat(); bmi.layers = 1
	bmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(bmi)

	# Glowing lock jewel on front!
	var gem_m := StandardMaterial3D.new()
	gem_m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gem_m.albedo_color = gem_c
	var gmi := MeshInstance3D.new()
	var gb := BoxMesh.new(); gb.size = Vector3(0.09, 0.10, 0.04)
	gmi.mesh = gb; gmi.material_override = gem_m; gmi.position = Vector3(0.0, 0.42, 0.41)
	gmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(gmi)

	# Hinged LidPivot anchored at back rim (y=0.49, z=-0.36) so arched lid swings open cleanly!
	var lid_pivot := Node3D.new()
	lid_pivot.name = "LidPivot"
	lid_pivot.position = Vector3(0.0, 0.49, -0.36)
	root.add_child(lid_pivot)

	var st_l := SurfaceTool.new()
	st_l.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_atlas_box(st_l, Vector3(0.0, 0.10, 0.36), Vector3(1.08, 0.20, 0.74), body_col, body_row, wood_c)
	_add_atlas_box(st_l, Vector3(0.0, 0.23, 0.36), Vector3(0.96, 0.09, 0.56), body_col, body_row, wood_c)
	for cx in [-0.47, 0.47]:
		_add_atlas_box(st_l, Vector3(cx, 0.13, 0.36), Vector3(0.14, 0.26, 0.78), band_col, band_row, trim_c)
	_add_atlas_box(st_l, Vector3(0.0, 0.06, 0.73), Vector3(0.18, 0.14, 0.06), 1, 1, Color(1.12, 0.96, 0.68))
	var lmi := MeshInstance3D.new()
	lmi.mesh = st_l.commit(); lmi.material_override = _get_prop_mat(); lmi.layers = 1
	lmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lid_pivot.add_child(lmi)

	# Inner treasure glow revealed when lid opens!
	var inner_glow := MeshInstance3D.new()
	var igb := BoxMesh.new(); igb.size = Vector3(0.86, 0.09, 0.54)
	var igm := StandardMaterial3D.new(); igm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	igm.albedo_color = Color("#E468FF") if is_cit else Color("#FFE26A")
	inner_glow.mesh = igb; inner_glow.material_override = igm; inner_glow.position = Vector3(0.0, 0.44, 0.0)
	inner_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(inner_glow)

	var rec := {
		"node": root, "kind": kind, "pos": pos, "radius": 0.72, "height": 0.84,
		"lid_pivot": lid_pivot, "opened": false,
	}
	_placed_props.append(rec)
	return rec

func open_reward_chest(pr: Dictionary) -> void:
	if bool(pr.get("opened", false)):
		if hud != null:
			hud.show_toast("Este bau ja foi saqueado!", Color("#B8D4E8"))
		return
	pr["opened"] = true
	var lp: Node3D = pr.get("lid_pivot") as Node3D
	if lp != null:
		_animated_chests.append({"lid_pivot": lp, "u": 0.0})

	var pos: Vector3 = pr["pos"] as Vector3
	var is_cit := (String(pr.get("kind", "")) == "citadel_chest")
	_spawn_debris_burst(pos + Vector3(0.0, 0.72, 0.0), Color("#FF56FF") if is_cit else Color("#FFD84D"), 22, 5.2)
	if hero != null:
		hero.add_camera_punch(0.14)

	# Curated high-reward Terraria x Hytale loot fountain!
	var loot_table: Array = []
	if is_cit:
		loot_table = [
			["demogu_shard", 4, Color("#F044FF")],
			["abyssal_core", 1, Color("#FF46B8")],
			["potion_fire_res", 2, Color("#FF9234")],
			["potion_hp", 2, Color("#FF465A")],
			["ammo_shell", 12, Color("#E8B848")],
			["bomb_demogu", 3, Color("#D83AFF")],
			["gold_coin", 6, Color("#FFD644")],
		]
	else:
		loot_table = [
			["ingot_iron", 3, Color("#C2C7CE")],
			["ingot_gold", 2, Color("#F6CE4B")],
			["potion_hp", 2, Color("#FF465A")],
			["potion_swift", 1, Color("#4AE8FF")],
			["rail_item", 12, Color("#B4C0D0")],
			["coin_silver", 8, Color("#D8E4F0")],
		]
	for li in range(loot_table.size()):
		var entry: Array = loot_table[li]
		var ang := float(li) * (TAU / float(loot_table.size())) + 0.35
		var sdir := Vector3(cos(ang), 0.0, sin(ang))
		spawn_ground_drop(pos + Vector3(0.0, 0.68, 0.0) + sdir * 0.45, String(entry[0]), int(entry[1]), entry[2] as Color, sdir)

	if hud != null:
		hud.show_toast("Bau da Cidadela Demogu aberto! Recompensas raras!" if is_cit else "Bau de Ruina aberto! Tesouro encontrado!", Color("#FF78FF") if is_cit else Color("#FFD858"))

func populate_spawn_citadel() -> Dictionary:
	if _citadel_populated or chunk_manager == null:
		return {}
	_citadel_populated = true
	var bp := LavaCitadelGenerator.get_spawn_citadel_blueprint(chunk_manager.ctx)

	# 1. Build Scenic 3D Minecart Track (Minehead -> Sloping Tunnel -> Lava Viaduct -> West Ore Gallery -> Sanctum!)
	if minecart_sys != null:
		var rpts: Array[Vector3] = bp["rail_points"]
		var track_idx := minecart_sys.build_scenic_track(rpts, true, 42.0)
		bp["track_idx"] = track_idx

	# 2. Spawn Curated Non-Flooded Room-by-Room Citadel Mobs (8 total across 54x54 fortress!)
	if pixel_enemies != null:
		for m in (bp["mobs"] as Array):
			var mt := String(m["type"])
			var mp: Vector3 = m["pos"] as Vector3
			var ph := float(m.get("phase", 0.0))
			if mt == "cave_spider":
				pixel_enemies.spawn_cave_spider_at(mp, true, ph)
			else:
				pixel_enemies.spawn_citadel_mob(mt, mp, ph)

	# 3. Spawn Ornate Interactive Reward Chests & Breakable Terraria Pots!
	for ch in (bp["chests"] as Array):
		spawn_reward_chest_prop(String(ch["kind"]), ch["pos"] as Vector3, float(ch.get("rot_y", 0.0)))
	for pt in (bp["pots"] as Array):
		spawn_pot_prop(String(pt["kind"]), pt["pos"] as Vector3)

	# 4. Spawn Demogu Torch Sconces & Strategic Shadow-Free Warm Amber Lava Glow Lights!
	for tp in (bp["torches"] as Array):
		spawn_demogu_torch_prop(tp as Vector3)
	for lp in (bp["lava_lights"] as Array):
		var l := OmniLight3D.new()
		l.position = lp as Vector3
		l.light_color = Color("#FF7C2E")
		l.light_energy = 1.65
		l.omni_range = 18.0
		l.omni_attenuation = 1.45
		l.shadow_enabled = false
		add_child(l)
		_citadel_lights.append(l)

	# 5. Also sprinkle 3 surface Clay Pots + 1 Ruin Chest near starter meadow landmarks!
	if hero != null:
		var base_s := Vector3(WorldMath.PLAYER_SPAWN_XZ.x, 0.0, WorldMath.PLAYER_SPAWN_XZ.y)
		for off: Vector2 in [Vector2(-7.5, -5.0), Vector2(-6.6, -5.4), Vector2(8.5, 4.5)]:
			var px: float = base_s.x + off.x
			var pz: float = base_s.z + off.y
			spawn_pot_prop("clay_pot", Vector3(px, chunk_manager.sample_height_fast(px, pz), pz))
	return bp

func spawn_damage_number(world_pos: Vector3, text: String, col: Color) -> void:
	var lbl: Label3D
	if not _float_pool.is_empty():
		lbl = _float_pool.pop_back()
	else:
		lbl = Label3D.new()
		lbl.font_size = 42
		lbl.outline_size = 10
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.no_depth_test = true
		add_child(lbl)
	lbl.text = text
	lbl.modulate = col
	lbl.position = world_pos
	lbl.visible = true
	_float_texts.append({"node": lbl, "vel": Vector3(0.0, 1.45, 0.0), "t": 0.85})
