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
var game_data: GameData
var hud: GameHUD
var inventory_ui: InventoryUI

var _sel_box: MeshInstance3D
var _mine_target: Vector3i = Vector3i(999999, 999999, 999999)
var _mine_progress := 0.0
var _mob_hp: Dictionary = {} # instance_id -> {hp, max_hp, cd}
var _float_texts: Array[Dictionary] = [] # [{node: Label3D, vel: Vector3, t: float}]
var _workbench_props: Array[Node3D] = []
var _shared_prop_mat: StandardMaterial3D
var _shared_flame_mat: StandardMaterial3D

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

func setup(p_hero: RockHero, p_cm: ChunkManager, p_enemies: PixelEnemies, p_data: GameData, p_hud: GameHUD, p_inv: InventoryUI) -> void:
	hero = p_hero
	chunk_manager = p_cm
	pixel_enemies = p_enemies
	game_data = p_data
	hud = p_hud
	inventory_ui = p_inv

	_build_selection_box()
	# Place a handsome 3D Hytale Workbench right beside the spawn meadow!
	var wb_x := hero.position.x + 2.6
	var wb_z := hero.position.z - 1.8
	var wb_y := chunk_manager.sample_height_fast(wb_x, wb_z)
	spawn_workbench_prop(Vector3(wb_x, wb_y, wb_z))

	hero.melee_attack_executed.connect(_on_melee_attack)
	hero.mine_action_requested.connect(_on_mine_or_place)
	hero.player_damaged.connect(func(amt: int, reason: String):
		if hud != null:
			hud.flash_damage(amt, reason)
		if amt > 0:
			spawn_damage_number(hero.position + Vector3(0.0, 2.05, 0.0), "-%d" % amt, Color("#FF5A5A"))
	)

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

func _process(delta: float) -> void:
	if hero == null or chunk_manager == null:
		return

	# 1. Update 3D Voxel Selection Wireframe when holding a mining tool or placeable item
	var sel_id := game_data.get_selected_item_id()
	var is_tool := sel_id.begins_with("pickaxe_") or sel_id.begins_with("axe_") or sel_id.begins_with("shovel_") or sel_id in ["workbench", "torch", "campfire", "furnace", "anvil", "chest"]
	if is_tool and not hero.controls_locked:
		var aim := hero.get_aim_origin_and_dir()
		var hit := chunk_manager.raycast_voxel(aim[0] as Vector3, aim[1] as Vector3, 5.2)
		if bool(hit.get("hit", false)):
			var cell: Vector3i = hit["pos"]
			_sel_box.position = Vector3(cell) + Vector3(0.5, 0.5, 0.5)
			_sel_box.visible = true
		else:
			_sel_box.visible = false
			_mine_progress = 0.0
			if hud != null: hud.update_mining_progress(0.0)
	else:
		_sel_box.visible = false

	# 2. Update Floating 3D Damage Numbers
	for i in range(_float_texts.size() - 1, -1, -1):
		var ft := _float_texts[i]
		ft["t"] = float(ft["t"]) - delta
		var lbl: Label3D = ft["node"]
		lbl.position += (ft["vel"] as Vector3) * delta
		lbl.modulate.a = clampf(float(ft["t"]) / 0.85, 0.0, 1.0)
		if float(ft["t"]) <= 0.0:
			lbl.queue_free()
			_float_texts.remove_at(i)

	# 3. Warm Campfire passive HP regen when standing near one!
	if not hero.controls_locked and hero.hp < hero.max_hp:
		for cf in get_tree().get_nodes_in_group("campfires"):
			if cf is Node3D and (cf as Node3D).global_position.distance_to(hero.global_position) < 4.5:
				hero.hp = minf(hero.max_hp, hero.hp + delta * 4.0)
				break

	# 4. Hostile Mob Counter-Attacks during active gameplay
	if not hero.controls_locked and pixel_enemies != null and not pixel_enemies.showcase_freeze:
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
				hero.take_damage(int(HOSTILE_TYPES[etype]), etype.capitalize(), push)
			_mob_hp[eid] = st

func _on_melee_attack(origin: Vector3, forward: Vector3, dmg_mult: float, reach: float, combo_step: int, knockback: float) -> void:
	if pixel_enemies == null:
		return
	var base_atk := game_data.get_total_attack()
	var dmg := maxi(4, int(round(float(base_atk) * dmg_mult)))
	var flat_fwd := Vector3(forward.x, 0.0, forward.z).normalized()
	if flat_fwd.length_squared() < 0.01:
		flat_fwd = Vector3.FORWARD

	for e in pixel_enemies.enemies:
		var root: Node3D = e.get("root") as Node3D
		if root == null or not is_instance_valid(root) or not root.visible:
			continue
		var to_mob := root.global_position - hero.global_position
		var dist := Vector2(to_mob.x, to_mob.z).length()
		if dist > reach or absf(to_mob.y) > 2.4:
			continue
		var dir_xz := Vector3(to_mob.x, 0.0, to_mob.z).normalized()
		if dist > 0.65 and dir_xz.dot(flat_fwd) < 0.15:
			continue

		# HIT! Apply HP damage, knockback impulse, floating damage number & survival loot on defeat!
		var eid := root.get_instance_id()
		var st: Dictionary = _mob_hp.get(eid, {"hp": 60, "max_hp": 60, "cd": 0.4})
		st["hp"] = int(st["hp"]) - dmg
		st["cd"] = 0.65
		_mob_hp[eid] = st

		root.position += dir_xz * (knockback * 0.16)
		root.position.y = chunk_manager.sample_height_fast(root.position.x, root.position.z)
		var num_col := Color("#FFD858") if combo_step >= 3 else Color.WHITE
		spawn_damage_number(root.global_position + Vector3(0.0, 1.5, 0.0), "%d%s" % [dmg, "!" if combo_step >= 3 else ""], num_col)

		if int(st["hp"]) <= 0:
			root.visible = false
			var etype: String = String(e.get("type", ""))
			var drop_pool: Array[String] = ["coal", "fiber", "ore_copper", "ore_tin", "ore_iron", "mushroom"]
			var drop_id: String = "gel" if etype == "zelda_slime" else drop_pool[eid % drop_pool.size()]
			var drop_qty: int = 3 if drop_id == "gel" else 2
			game_data.add_item(drop_id, drop_qty)
			if hud != null:
				hud.refresh_hotbar()
				var dname := String((GameData.ITEMS.get(drop_id, {}) as Dictionary).get("name", drop_id))
				hud.show_toast("+%d %s" % [drop_qty, dname], Color("#7CE896"))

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

	var fl := MeshInstance3D.new()
	var fb := BoxMesh.new(); fb.size = Vector3(0.18, 0.24, 0.18)
	fl.mesh = fb; fl.material_override = _get_flame_mat(); fl.position = Vector3(0.0, 0.82, 0.0)
	fl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(fl)

	var omni := OmniLight3D.new()
	omni.position = Vector3(0.0, 1.05, 0.0)
	omni.light_color = Color(1.0, 0.62, 0.22)
	omni.light_energy = 2.4
	omni.omni_range = 12.0
	omni.omni_attenuation = 1.4
	root.add_child(omni)
	return root

func spawn_campfire_prop(pos: Vector3) -> Node3D:
	var root := Node3D.new()
	root.name = "Campfire3D"
	root.position = pos
	root.add_to_group("campfires")
	add_child(root)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(6):
		var a := float(i) * (TAU / 6.0)
		_add_uv_box(st, Vector3(cos(a) * 0.44, 0.10, sin(a) * 0.44), Vector3(0.24, 0.18, 0.24), 1, 1, Color("#7A8088"))
	_add_uv_box(st, Vector3(0.0, 0.16, 0.0), Vector3(0.62, 0.12, 0.16), 1, 0, Color(0.70, 0.56, 0.44))
	_add_uv_box(st, Vector3(0.0, 0.16, 0.0), Vector3(0.16, 0.12, 0.62), 1, 0, Color(0.64, 0.50, 0.40))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit(); mi.material_override = _get_prop_mat(); mi.layers = 1
	root.add_child(mi)

	var fl := MeshInstance3D.new()
	var fb := BoxMesh.new(); fb.size = Vector3(0.28, 0.42, 0.28)
	fl.mesh = fb; fl.material_override = _get_flame_mat(); fl.position = Vector3(0.0, 0.36, 0.0)
	fl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(fl)

	var omni := OmniLight3D.new()
	omni.position = Vector3(0.0, 0.95, 0.0)
	omni.light_color = Color(1.0, 0.58, 0.20)
	omni.light_energy = 2.85
	omni.omni_range = 14.0
	omni.omni_attenuation = 1.35
	root.add_child(omni)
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
	return root

func _on_mine_or_place(origin: Vector3, forward: Vector3) -> void:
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
	if sel_id.begins_with("sword_"):
		return
	var hit := chunk_manager.raycast_voxel(origin, forward, 5.2)
	if not bool(hit.get("hit", false)):
		return

	var place_pos: Vector3i = hit["place_pos"]
	var world_p := Vector3(place_pos) + Vector3(0.5, 0.0, 0.5)
	if sel_id == "workbench":
		spawn_workbench_prop(world_p)
		game_data._consume_item("workbench", 1)
		if hud != null: hud.refresh_hotbar(); hud.show_toast("Bancada posicionada!", HytaleTheme.COL_GOLD_TEXT)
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

	var cell: Vector3i = hit["pos"]
	var vid: int = int(hit["id"])
	if vid == VoxelIds.AIR:
		return

	# Check Pickaxe power vs Ore tier!
	var info: Dictionary = GameData.ITEMS.get(sel_id, {})
	var tool_kind := String(info.get("kind", ""))
	var tool_pow := int(info.get("power", 0))
	var tool_spd := float(info.get("speed", 0.65))
	var min_pow := VoxelIds.get_min_pick_power(vid)
	if min_pow > 0 and (tool_kind != "pickaxe" or tool_pow < min_pow):
		if hud != null:
			hud.show_toast("Precisa de Picareta mais forte (Poder %d)!" % min_pow, Color("#FF9A5A"))
		return

	var pref := VoxelIds.get_preferred_tool(vid)
	var eff := tool_spd * (1.85 if tool_kind == pref else 0.7)
	var hardness := VoxelIds.get_hardness(vid)
	if cell != _mine_target:
		_mine_target = cell
		_mine_progress = 0.0
	_mine_progress += eff / maxf(hardness, 0.4)
	if hero.avatar != null:
		hero.avatar.trigger_mine_swing()
	if hud != null:
		hud.update_mining_progress(_mine_progress)

	if _mine_progress >= 1.0:
		_mine_progress = 0.0
		if hud != null:
			hud.update_mining_progress(0.0)
		chunk_manager.set_voxel_world(cell.x, cell.y, cell.z, VoxelIds.AIR)
		var drop_id := VoxelIds.get_drop_item_id(vid)
		if drop_id != "":
			game_data.add_item(drop_id, 1)
			if hud != null:
				hud.refresh_hotbar()
				var dname := String((GameData.ITEMS.get(drop_id, {}) as Dictionary).get("name", drop_id))
				hud.show_toast("+1 %s" % dname, Color("#9EE8A4"))

func spawn_damage_number(world_pos: Vector3, text: String, col: Color) -> void:
	var lbl := Label3D.new()
	lbl.text = text
	lbl.font_size = 42
	lbl.outline_size = 10
	lbl.modulate = col
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.no_depth_test = true
	lbl.position = world_pos
	add_child(lbl)
	_float_texts.append({"node": lbl, "vel": Vector3(0.0, 1.45, 0.0), "t": 0.85})
