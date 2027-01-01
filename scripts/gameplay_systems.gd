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
var _ground_drops: Array[Dictionary] = [] # real physical 3D items resting on voxel ground!
var _drop_pool: Array[Node3D] = []
var _loot_mesh: BoxMesh
var _drop_shadow_mesh: PlaneMesh
var _drop_shadow_mat: StandardMaterial3D
var _ambient_motes: CPUParticles3D
var _ambient_mat: StandardMaterial3D
var _workbench_props: Array[Node3D] = []
var _placed_props: Array[Dictionary] = [] # [{node, kind, pos, radius, height}]
var _shared_prop_mat: StandardMaterial3D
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
		_shared_prop_mat.albedo_texture = load("res://assets/textures/tools_3d_sheet.png")
		_shared_prop_mat.vertex_color_use_as_albedo = true
		_shared_prop_mat.roughness = 0.84
	return _shared_prop_mat

func _get_flame_mat() -> StandardMaterial3D:
	if _shared_flame_mat == null:
		_shared_flame_mat = StandardMaterial3D.new()
		_shared_flame_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_shared_flame_mat.albedo_color = Color(1.0, 0.80, 0.28)
	return _shared_flame_mat

const HOSTILE_TYPES := {
	"zelda_slime": 8,
	"crystal_crab": 10,
	"retro_zombie": 14,
	"skeleton_crossbow": 15,
	"floating_scarecrow": 16,
	"mech_golem": 22,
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
	hero.mine_action_requested.connect(_on_mine_block)
	hero.use_action_requested.connect(_on_use_or_place)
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
	var cube := MeshInstance3D.new()
	cube.name = "Cube"
	var lmat := StandardMaterial3D.new()
	lmat.roughness = 0.55
	lmat.emission_enabled = true
	lmat.emission_energy_multiplier = 0.32
	cube.mesh = _loot_mesh
	cube.material_override = lmat
	cube.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(cube)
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
	_loot_mesh = BoxMesh.new()
	_loot_mesh.size = Vector3(0.26, 0.26, 0.26)
	_drop_shadow_mesh = PlaneMesh.new()
	_drop_shadow_mesh.size = Vector2(0.38, 0.38)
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
	if item_id.is_empty() or qty <= 0:
		return
	var info: Dictionary = GameData.ITEMS.get(item_id, {})
	var drop_col := col if col.r >= 0.0 else Color(String(info.get("col", "#C8C8C8")))
	# Cap simultaneous physical drops gracefully (auto-collect oldest so items are never lost)
	if _ground_drops.size() >= 36:
		var oldest: Dictionary = _ground_drops[0]
		_collect_ground_drop(0, oldest)
	var node: Node3D = _drop_pool.pop_back() if not _drop_pool.is_empty() else _create_drop_node()
	var cube := node.get_node_or_null("Cube") as MeshInstance3D
	if cube != null:
		var lmat := cube.material_override as StandardMaterial3D
		if lmat != null:
			lmat.albedo_color = drop_col
			lmat.emission = drop_col
		cube.position = Vector3.ZERO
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
	# Textured 3D Hytale Carpentry Workbench using real CC0 hand-painted oak woodgrain & forged iron + glowing Lantern!
	var root := Node3D.new()
	root.name = "Workbench3D"
	root.position = pos
	add_child(root)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# 2x2 tools_3d_sheet.png: (1,0)=CC0 oak woodgrain, (1,1)=forged iron, (0,1)=leather, (0,0)=painted metal/parchment!
	_add_uv_box(st, Vector3(0.0, 0.86, 0.0), Vector3(1.46, 0.16, 0.94), 1, 0, Color(1.02, 0.96, 0.88)) # Oak tabletop
	for lx in [-0.58, 0.58]:
		for lz in [-0.34, 0.34]:
			_add_uv_box(st, Vector3(lx, 0.40, lz), Vector3(0.17, 0.80, 0.17), 1, 0, Color(0.76, 0.68, 0.60)) # Oak legs
			_add_uv_box(st, Vector3(lx, 0.86, lz), Vector3(0.20, 0.18, 0.20), 1, 1, Color(0.68, 0.72, 0.78)) # Iron corner brackets
	_add_uv_box(st, Vector3(0.0, 0.24, 0.0), Vector3(1.16, 0.09, 0.70), 1, 0, Color(0.82, 0.74, 0.66)) # Lower shelf
	_add_uv_box(st, Vector3(-0.34, 0.955, 0.02), Vector3(0.48, 0.03, 0.42), 0, 0, Color("#3B7AC4")) # Blueprint
	_add_uv_box(st, Vector3(0.34, 1.00, -0.06), Vector3(0.34, 0.14, 0.24), 1, 1, Color(0.74, 0.78, 0.84)) # Mini iron anvil
	_add_uv_box(st, Vector3(0.14, 0.96, 0.22), Vector3(0.28, 0.05, 0.06), 1, 0, Color(0.85, 0.76, 0.68)) # Hammer handle
	_add_uv_box(st, Vector3(0.28, 0.98, 0.22), Vector3(0.10, 0.10, 0.15), 1, 1, Color(0.84, 0.88, 0.94)) # Hammer head
	# Brass lantern post on back-left corner
	_add_uv_box(st, Vector3(-0.58, 1.12, -0.32), Vector3(0.12, 0.32, 0.12), 1, 1, Color("#56483E"))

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

	# Glowing amber lantern glass + warm OmniLight3D (casts cozy Hytale campfire glow at night!)
	var lan_box := BoxMesh.new()
	lan_box.size = Vector3(0.16, 0.18, 0.16)
	var lan_mi := MeshInstance3D.new()
	lan_mi.mesh = lan_box
	lan_mi.material_override = _get_flame_mat()
	lan_mi.position = Vector3(-0.58, 1.14, -0.32)
	root.add_child(lan_mi)

	var omni := OmniLight3D.new()
	omni.name = "WorkbenchLanternLight"
	omni.position = Vector3(-0.58, 1.38, -0.32)
	omni.light_color = Color(1.0, 0.64, 0.26)
	omni.light_energy = 0.06
	omni.omni_range = 7.8
	omni.omni_attenuation = 1.65
	omni.add_to_group("night_lanterns")
	root.add_child(omni)

	_workbench_props.append(root)
	_placed_props.append({"node": root, "kind": "workbench", "pos": pos, "radius": 0.78, "height": 1.15})
	return root

static func _add_uv_box(st: SurfaceTool, c: Vector3, sz: Vector3, tcol: int, trow: int, col: Color) -> void:
	var pad := 1.0 / 256.0
	var u0 := float(tcol) * 0.5 + pad; var v0 := float(trow) * 0.5 + pad
	var u1 := u0 + 0.5 - pad * 2.0;    var v1 := v0 + 0.5 - pad * 2.0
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
		var n: Vector3 = f[0]
		var fc := Color(col.r * float(f[5]), col.g * float(f[5]), col.b * float(f[5]), 1.0)
		st.set_normal(n); st.set_color(fc)
		var p0 := c + (f[1] as Vector3); var p1 := c + (f[2] as Vector3)
		var p2 := c + (f[3] as Vector3); var p3 := c + (f[4] as Vector3)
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
		var holding_sword := sel_id.begins_with("sword_")
		if attack_held and closest_kind == "flora" and target_state != "mob":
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
			var gy := chunk_manager.sample_height_fast(node.position.x, node.position.z)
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
		if cube != null:
			cube.rotate_y(delta * 2.8)

	# 2d. Ambient Hytale meadow pollen (day) / glowing golden fireflies (night)
	if _ambient_motes != null:
		_ambient_motes.position = hero.global_position + Vector3(0.0, 2.2, 0.0)
		var dn_node := get_parent().get_node_or_null("DayNightCycle") if get_parent() != null else null
		if dn_node != null and dn_node.has_method("is_night") and _ambient_mat != null:
			var is_nt := bool(dn_node.call("is_night"))
			var target_col := Color(0.68, 1.0, 0.52, 0.90) if is_nt else Color(1.0, 0.96, 0.72, 0.52)
			_ambient_mat.albedo_color = _ambient_mat.albedo_color.lerp(target_col, clampf(delta * 2.0, 0.0, 1.0))

	# 3. Animated crackling Campfires & Torches + Warm HP/Stamina regen when resting nearby!
	var now_t := float(Time.get_ticks_msec()) * 0.001
	for pr in _placed_props:
		var pkind := String(pr["kind"])
		if pkind != "campfire" and pkind != "torch":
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

	# 4. Hostile Mob Counter-Attacks during active gameplay (mitigated by equipped Armor DEF!)
	if not hero.controls_locked and pixel_enemies != null and not pixel_enemies.showcase_freeze:
		var total_def := game_data.get_total_defense() if game_data != null else 0
		for e in pixel_enemies.enemies:
			var etype: String = String(e.get("type", ""))
			if not HOSTILE_TYPES.has(etype):
				continue
			var root: Node3D = e.get("root") as Node3D
			if root == null or not is_instance_valid(root) or not root.visible:
				continue
			var eid := root.get_instance_id()
			var st: Dictionary = _mob_hp.get(eid, {"hp": 45, "max_hp": 45, "cd": 0.0})
			st["cd"] = maxf(0.0, float(st["cd"]) - delta)
			var dist := root.global_position.distance_to(hero.global_position)
			if dist < 1.85 and float(st["cd"]) <= 0.0:
				st["cd"] = 1.45
				var push := (hero.global_position - root.global_position).normalized()
				var raw_dmg := int(HOSTILE_TYPES[etype])
				var mitigated := maxi(1, raw_dmg - int(floor(float(total_def) * 0.35)))
				hero.take_damage(mitigated, etype.capitalize(), push)
			_mob_hp[eid] = st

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
		if "slime" in nm_l or "crab" in nm_l or "bird" in nm_l or "mushroom" in nm_l:
			bar_y = 1.05
		elif "cow" in nm_l or "fox" in nm_l or "owl" in nm_l:
			bar_y = 1.32
		elif "golem" in nm_l:
			bar_y = 2.65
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

func _on_melee_attack(origin: Vector3, forward: Vector3, dmg_mult: float, reach: float, combo_step: int, knockback: float) -> void:
	var flat_fwd := Vector3(forward.x, 0.0, forward.z).normalized()
	if flat_fwd.length_squared() < 0.01:
		flat_fwd = Vector3.FORWARD

	# Sword swings slice tall grass/flowers/bushes right in front of the player (Zelda / Hytale feel!)
	var dg := _get_dynamic_grass()
	if dg != null and game_data != null and game_data.get_selected_item_id().begins_with("sword_"):
		var cut_list := dg.break_flora_in_arc(hero.global_position, Vector2(flat_fwd.x, flat_fwd.z), 2.75)
		for cf in cut_list:
			_spawn_flora_drop(String(cf["kind"]), cf["pos"] as Vector3)

	if pixel_enemies == null:
		return
	var base_atk := game_data.get_total_attack()
	var dmg := maxi(4, int(round(float(base_atk) * dmg_mult)))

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

		# HIT! White flash reaction, hitstop bite, knockback impulse, spark burst, HP bar & physical drops!
		var eid := root.get_instance_id()
		var st: Dictionary = _mob_hp.get(eid, {"hp": 60, "max_hp": 60, "cd": 0.4})
		st["hp"] = maxi(0, int(st["hp"]) - dmg)
		st["cd"] = 0.65
		_mob_hp[eid] = st

		pixel_enemies.trigger_hit_react(root)
		root.position += dir_xz * (knockback * 0.20)
		root.position.y = chunk_manager.sample_height_fast(root.position.x, root.position.z)
		_update_mob_hp_bar(root, int(st["hp"]), int(st["max_hp"]))
		_hitstop_t = 0.045
		hero.trigger_hitstop(0.055 if combo_step >= 3 else 0.042)
		hero.add_camera_punch(0.28 if combo_step >= 3 else 0.16)
		_spawn_debris_burst(root.global_position + Vector3(0.0, 1.0, 0.0), Color("#FFE27A") if combo_step >= 3 else Color.WHITE, 10, 4.4)
		var num_col := Color("#FFD858") if combo_step >= 3 else Color.WHITE
		spawn_damage_number(root.global_position + Vector3(0.0, 1.65, 0.0), "%d%s" % [dmg, "!" if combo_step >= 3 else ""], num_col)

		if int(st["hp"]) <= 0:
			var drop_pos := root.global_position
			_spawn_debris_burst(drop_pos + Vector3(0.0, 0.9, 0.0), Color("#A8F0FF"), 18, 5.2)
			pixel_enemies.mark_defeated(root)
			var etype: String = String(e.get("type", ""))
			var drop_pool: Array[String] = ["coal", "fiber", "ore_copper", "ore_tin", "ore_iron", "mushroom"]
			var drop_id: String = "gel" if etype == "zelda_slime" else drop_pool[eid % drop_pool.size()]
			var drop_qty: int = 3 if drop_id == "gel" else 2
			spawn_ground_drop(drop_pos, drop_id, drop_qty, Color(-1.0, 0.0, 0.0, 0.0), dir_xz)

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
	var b := Basis.from_euler(rot_euler)
	var pad := 1.0 / 256.0
	var u0 := float(tcol) * 0.5 + pad; var v0 := float(trow) * 0.5 + pad
	var u1 := u0 + 0.5 - pad * 2.0;    var v1 := v0 + 0.5 - pad * 2.0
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
	_add_uv_rot_box(st, Vector3(0.0, 0.25, 0.0), Vector3(1.42, 0.26, 0.34), Vector3.ZERO, 1, 0, Color(0.56, 0.38, 0.24))
	_add_uv_rot_box(st, Vector3(0.0, 0.37, 0.0), Vector3(1.40, 0.06, 0.30), Vector3.ZERO, 1, 0, Color(0.84, 0.65, 0.44))
	_add_uv_rot_box(st, Vector3(-0.48, 0.11, 0.0), Vector3(0.22, 0.22, 0.36), Vector3(0.0, 0.14, 0.0), 1, 0, Color(0.46, 0.31, 0.20))
	_add_uv_rot_box(st, Vector3( 0.48, 0.11, 0.0), Vector3(0.22, 0.22, 0.36), Vector3(0.0, -0.10, 0.0), 1, 0, Color(0.46, 0.31, 0.20))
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

	# 1a. Continuous irregular ring of 10 overlapping MATTE river stones (dedicated rough stone material — NO metallic shine!)
	var st_stone := SurfaceTool.new()
	st_stone.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stone_cols := [Color("#6E727A"), Color("#5C6068"), Color("#7E7A74"), Color("#65686F")]
	for i in range(10):
		var a := float(i) * (TAU / 10.0) + sin(float(i) * 2.3) * 0.08
		var sr := 0.50 + sin(float(i) * 3.1) * 0.032
		var sw := 0.31 + cos(float(i) * 2.7) * 0.035
		var sh := 0.16 + absf(sin(float(i) * 1.9)) * 0.06
		var sd := 0.24 + sin(float(i) * 4.1) * 0.025
		var tilt := Vector3(sin(float(i) * 2.1) * 0.09, -a + PI * 0.5, cos(float(i) * 1.7) * 0.08)
		_add_uv_rot_box(st_stone, Vector3(cos(a) * sr, sh * 0.40, sin(a) * sr), Vector3(sw, sh, sd), tilt, 0, 0, stone_cols[i % stone_cols.size()])
	# Recessed charcoal ash & gravel bed inside stone ring
	_add_uv_rot_box(st_stone, Vector3(0.0, 0.025, 0.0), Vector3(0.86, 0.07, 0.86), Vector3.ZERO, 0, 0, Color("#2E2725"))
	_add_uv_rot_box(st_stone, Vector3(0.0, 0.035, 0.0), Vector3(0.84, 0.06, 0.84), Vector3(0.0, PI * 0.25, 0.0), 0, 0, Color("#282220"))
	var stone_mat := StandardMaterial3D.new()
	stone_mat.vertex_color_use_as_albedo = true
	stone_mat.roughness = 0.96
	stone_mat.metallic = 0.0
	var stone_mi := MeshInstance3D.new()
	stone_mi.mesh = st_stone.commit(); stone_mi.material_override = stone_mat; stone_mi.layers = 1
	stone_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	root.add_child(stone_mi)

	# 1b. 5 tilted split-oak firewood logs meeting in a genuine 3D teepee cone!
	var st_wood := SurfaceTool.new()
	st_wood.begin(Mesh.PRIMITIVE_TRIANGLES)
	for li in range(5):
		var la := float(li) * (TAU / 5.0) + 0.28
		var log_len := 0.56 + (0.06 if (li % 2) == 0 else 0.0)
		var r_mid := 0.17
		var lpos := Vector3(cos(la) * r_mid, 0.20, sin(la) * r_mid)
		var lrot := Vector3(0.0, -la, -0.64)
		var lcol := Color(0.58, 0.39, 0.24) if (li % 2) == 0 else Color(0.46, 0.30, 0.19)
		_add_uv_rot_box(st_wood, lpos, Vector3(log_len, 0.11, 0.11), lrot, 1, 0, lcol)
	_add_uv_rot_box(st_wood, Vector3(-0.04, 0.09, 0.05), Vector3(0.54, 0.09, 0.10), Vector3(0.0, 0.62, 0.06), 1, 0, Color("#36261E"))
	var wood_mi := MeshInstance3D.new()
	wood_mi.mesh = st_wood.commit(); wood_mi.material_override = _get_prop_mat(); wood_mi.layers = 1
	wood_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	root.add_child(wood_mi)

	# 2. Glowing warm ember coals tucked beneath the teepee logs
	var ember_m := StandardMaterial3D.new()
	ember_m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ember_m.albedo_color = Color(1.0, 0.42, 0.08)
	var est := SurfaceTool.new(); est.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ei in range(6):
		var ea := float(ei) * (TAU / 6.0) + 0.4
		var er := 0.10 + (0.09 if (ei % 2) == 0 else 0.02)
		_add_uv_rot_box(est, Vector3(cos(ea) * er, 0.085, sin(ea) * er), Vector3(0.11, 0.06, 0.10), Vector3(0.15, ea, -0.12), 1, 1, Color(1.0, 0.56 if (ei % 2) == 0 else 0.32, 0.12))
	var emb_mi := MeshInstance3D.new()
	emb_mi.mesh = est.commit(); emb_mi.material_override = ember_m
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

func spawn_station_prop(kind: String, pos: Vector3) -> Node3D:
	var root := Node3D.new()
	root.name = kind.capitalize() + "3D"
	root.position = pos
	add_child(root)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	if kind == "furnace":
		_add_uv_box(st, Vector3(0.0, 0.52, 0.0), Vector3(0.96, 1.04, 0.92), 1, 1, Color("#767C86"))
		_add_uv_box(st, Vector3(0.0, 1.12, -0.18), Vector3(0.36, 0.36, 0.36), 1, 1, Color("#565C66"))
		var fl := MeshInstance3D.new()
		var fb := BoxMesh.new(); fb.size = Vector3(0.42, 0.32, 0.10)
		fl.mesh = fb; fl.material_override = _get_flame_mat(); fl.position = Vector3(0.0, 0.34, 0.45)
		root.add_child(fl)
	elif kind == "anvil":
		_add_uv_box(st, Vector3(0.0, 0.16, 0.0), Vector3(0.68, 0.22, 0.44), 1, 1, Color("#505864"))
		_add_uv_box(st, Vector3(0.0, 0.40, 0.0), Vector3(0.36, 0.32, 0.30), 1, 1, Color("#586270"))
		_add_uv_box(st, Vector3(0.0, 0.62, 0.0), Vector3(0.92, 0.22, 0.38), 1, 1, Color("#6C7684"))
	else: # chest
		_add_uv_box(st, Vector3(0.0, 0.34, 0.0), Vector3(0.90, 0.68, 0.68), 1, 0, Color(0.92, 0.78, 0.64))
		_add_uv_box(st, Vector3(0.0, 0.42, 0.35), Vector3(0.18, 0.20, 0.08), 1, 1, Color("#E6C25A"))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit(); mi.material_override = _get_prop_mat(); mi.layers = 1
	root.add_child(mi)
	_placed_props.append({"node": root, "kind": kind, "pos": pos, "radius": 0.60, "height": 1.05})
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
	# 1. Interact with Workbench / Furnace / Anvil / Chest OR sit cozily by a Campfire!
	var hp := _raycast_placed_prop(origin, forward, 4.6)
	if bool(hp.get("hit", false)):
		var pk := String((hp["prop"] as Dictionary)["kind"])
		if pk == "campfire":
			hero.toggle_sit()
			if hud != null:
				hud.show_toast("Aquecendo-se na fogueira! (Regen+)" if hero.is_sitting else "Levantou-se da fogueira.", Color("#FFB85A"))
			return
		if pk == "workbench" or pk == "furnace" or pk == "anvil" or pk == "chest":
			if inventory_ui != null:
				hero.controls_locked = true
				hero.move_input = Vector2.ZERO
				if hud != null: hud.visible = false
				var tab := "barras" if pk == "furnace" else ("espada" if pk == "anvil" else "bancada")
				inventory_ui.open_inventory(tab)
				return

	# 2. Consume healing item if held
	var sel_id := game_data.get_selected_item_id()
	var sinfo: Dictionary = GameData.ITEMS.get(sel_id, {})
	if int(sinfo.get("heal", 0)) > 0:
		var heal_amt := int(sinfo["heal"])
		if hero.hp < hero.max_hp:
			hero.hp = minf(hero.max_hp, hero.hp + float(heal_amt))
			game_data._consume_item(sel_id, 1)
			spawn_damage_number(hero.position + Vector3(0.0, 2.0, 0.0), "+%d" % heal_amt, Color("#6CFF88"))
			if hud != null:
				hud.refresh_hotbar()
				hud.show_toast("Recuperou +%d Vida!" % heal_amt, Color("#6CFF88"))
		return

	# 3. Place station or voxel block flush on exact DDA hit face!
	var hit := chunk_manager.raycast_voxel(origin, forward, 5.6)
	if not bool(hit.get("hit", false)):
		return
	var place_pos: Vector3i = hit["place_pos"]
	var world_p := Vector3(place_pos) + Vector3(0.5, 0.0, 0.5)
	if sel_id == "workbench":
		spawn_workbench_prop(world_p)
		game_data._consume_item("workbench", 1)
		if hud != null: hud.refresh_hotbar(); hud.show_toast("Bancada posicionada! Use para craftar.", HytaleTheme.COL_GOLD_TEXT)
		return
	elif sel_id == "torch":
		spawn_torch_prop(world_p)
		game_data._consume_item("torch", 1)
		if hud != null: hud.refresh_hotbar(); hud.show_toast("Tocha acesa!", Color("#FFB85A"))
		return
	elif sel_id == "campfire":
		spawn_campfire_prop(world_p)
		game_data._consume_item("campfire", 1)
		if hud != null: hud.refresh_hotbar(); hud.show_toast("Fogueira acesa! Cura perto.", Color("#FF9444"))
		return
	elif sel_id in ["furnace", "anvil", "chest"]:
		spawn_station_prop(sel_id, world_p)
		game_data._consume_item(sel_id, 1)
		if hud != null: hud.refresh_hotbar(); hud.show_toast("%s posicionado!" % String(sinfo.get("name", sel_id)), HytaleTheme.COL_GOLD_TEXT)
		return
	# Place real voxel blocks (Dirt, Stone, Wood, Sand, Leaves)!
	var vid_place := VoxelIds.get_place_voxel_id(sel_id)
	if vid_place != VoxelIds.AIR:
		var box_c := Vector3(place_pos) + Vector3(0.5, 0.5, 0.5)
		var player_c := hero.global_position
		# Proper AABB overlap check so player is never trapped inside a newly placed block!
		if absf(box_c.x - player_c.x) < 0.78 and absf(box_c.z - player_c.z) < 0.78 and box_c.y + 0.5 > player_c.y + 0.05 and box_c.y - 0.5 < player_c.y + 1.72:
			return
		if chunk_manager.set_voxel_world(place_pos.x, place_pos.y, place_pos.z, vid_place):
			game_data._consume_item(sel_id, 1)
			_spawn_debris_burst(box_c, VoxelIds.get_particle_color(vid_place), 6, 2.0)
			if hud != null: hud.refresh_hotbar()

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
