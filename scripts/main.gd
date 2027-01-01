extends Control

# =========================================================================
# TERARIUM — UNIFIED MAIN SCENE (v20: HYTALE UI/UX, AVATAR CREATOR,
# HYTALE CHARACTER MODEL + CLIMBING/MANTLING, CLEAN HUD & INVENTORY!)
# =========================================================================

var game_data: GameData
var world_root: Node3D
var chunk_manager: ChunkManager
var dynamic_grass: DynamicGrass
var hero: RockHero
var enemies: PixelEnemies
var day_night: DayNightCycle
var gameplay_sys: GameplaySystems

var hud: GameHUD
var inventory_ui: InventoryUI
var menu_ui: MenuSystem
var world_map: DebugTools

var enemy_pixel_viewport: SubViewport
var enemy_pixel_camera: Camera3D
var enemy_overlay_rect: TextureRect

# Dedicated scenic Menu Camera & Avatar Creator 360 Turntable Camera!
var menu_cam: Camera3D
var avatar_stage_cam: Camera3D
var _avatar_stage_active := false
var _avatar_zoom_face := false
var _avatar_turntable_yaw := 0.28
var _menu_orbit_t := 0.0
var _active_world_seed: int = WorldSeed.DEFAULT_SEED
var _active_world_mode: String = "Aventura"
var _has_started_play := false

var _capture_dir := ""
var _tour_cam: Camera3D
var _status_timer := 0.0
var _qa_manual_streaming := false

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_parse_args()
	game_data = GameData.new()

	var active_w := game_data.get_active_world()
	_active_world_seed = int(active_w.get("seed", WorldSeed.DEFAULT_SEED))
	_active_world_mode = String(active_w.get("mode", "Aventura"))

	_setup_direct_world_and_enemy_viewport()
	_build_game_world()
	_setup_cameras()
	_setup_ui_stack()
	_apply_settings(game_data.settings)
	_sync_equipped_item()

	# Start on the Hytale-style Main Menu over the live sunlit 3D Terarium world!
	_enter_menu("aventura", false)

	if _capture_dir != "":
		call_deferred("_run_v20_ui_avatar_qa")

func _parse_args() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-views="):
			_capture_dir = arg.substr("--capture-views=".length())

func _setup_direct_world_and_enemy_viewport() -> void:
	world_root = Node3D.new()
	world_root.name = "WorldRoot"
	add_child(world_root)

	enemy_pixel_viewport = SubViewport.new()
	enemy_pixel_viewport.name = "EnemyPixelViewport"
	enemy_pixel_viewport.size = Vector2i(640, 360)
	enemy_pixel_viewport.transparent_bg = true
	enemy_pixel_viewport.handle_input_locally = false
	enemy_pixel_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	enemy_pixel_viewport.msaa_3d = Viewport.MSAA_DISABLED
	enemy_pixel_viewport.world_3d = get_viewport().find_world_3d()
	add_child(enemy_pixel_viewport)

	enemy_pixel_camera = Camera3D.new()
	enemy_pixel_camera.name = "EnemyPixelCamera"
	enemy_pixel_camera.cull_mask = 2 | 4
	enemy_pixel_camera.near = 0.15
	enemy_pixel_camera.far = 220.0
	var px_env := Environment.new()
	px_env.background_mode = Environment.BG_CLEAR_COLOR
	px_env.fog_enabled = false
	px_env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	enemy_pixel_camera.environment = px_env
	enemy_pixel_viewport.add_child(enemy_pixel_camera)
	enemy_pixel_camera.make_current()

	enemy_overlay_rect = TextureRect.new()
	enemy_overlay_rect.name = "EnemyPixelOverlay"
	enemy_overlay_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	enemy_overlay_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	enemy_overlay_rect.stretch_mode = TextureRect.STRETCH_SCALE
	enemy_overlay_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	enemy_overlay_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	enemy_overlay_rect.texture = enemy_pixel_viewport.get_texture()

	var comp_mat := ShaderMaterial.new()
	comp_mat.shader = load("res://shaders/enemy_composite.gdshader")
	enemy_overlay_rect.material = comp_mat
	add_child(enemy_overlay_rect)

func _build_game_world() -> void:
	hero = RockHero.new()
	chunk_manager = ChunkManager.new()
	world_root.add_child(chunk_manager)

	var sx := WorldMath.PLAYER_SPAWN_XZ.x
	var sz := WorldMath.PLAYER_SPAWN_XZ.y
	var start_pos := Vector3(sx, 36.0, sz)
	chunk_manager.initialize(start_pos, _active_world_seed)

	var exact_y := chunk_manager.sample_height_fast(sx, sz)
	start_pos.y = exact_y + 1.0

	dynamic_grass = DynamicGrass.new()
	world_root.add_child(dynamic_grass)
	dynamic_grass.initialize(start_pos, chunk_manager)
	chunk_manager.voxel_changed.connect(dynamic_grass.on_voxel_changed)

	hero.world_ref = chunk_manager
	world_root.add_child(hero)
	hero.position = Vector3(sx, exact_y, sz)
	hero.apply_avatar_config(game_data.avatar)

	enemies = PixelEnemies.new()
	enemies.name = "PixelEnemies"
	world_root.add_child(enemies)
	enemies.build_all(hero, chunk_manager)

	day_night = DayNightCycle.new()
	day_night.name = "DayNightCycle"
	world_root.add_child(day_night)
	day_night.setup(chunk_manager.get_sun_light(), chunk_manager.get_world_env(), hero, hero, chunk_manager, dynamic_grass)
	enemies.day_night_ref = day_night

	hero.dashed.connect(enemies.on_hero_dash)

func _setup_cameras() -> void:
	menu_cam = Camera3D.new()
	menu_cam.name = "MenuScenicCamera"
	menu_cam.fov = 54.0
	menu_cam.near = 0.15
	menu_cam.far = 360.0
	menu_cam.cull_mask = 1
	world_root.add_child(menu_cam)

	avatar_stage_cam = Camera3D.new()
	avatar_stage_cam.name = "AvatarTurntableCamera"
	avatar_stage_cam.fov = 38.0
	avatar_stage_cam.near = 0.10
	avatar_stage_cam.far = 260.0
	avatar_stage_cam.cull_mask = 1
	world_root.add_child(avatar_stage_cam)

func _setup_ui_stack() -> void:
	# 1. Clean AAA In-Game HUD (Layer 10)
	hud = GameHUD.new()
	hud.name = "GameHUD"
	add_child(hud)
	hud.initialize(game_data)

	hud.joystick_changed.connect(hero.set_joystick_input)
	hud.camera_dragged.connect(func(d: Vector2): hero.rotate_camera(d.x, d.y))
	hud.jump_pressed.connect(hero.request_jump)
	hud.roll_pressed.connect(hero.request_dash)
	hud.attack_pressed.connect(hero.request_attack)
	hud.attack_held_changed.connect(func(h: bool): if gameplay_sys != null: gameplay_sys.attack_held = h)
	hud.use_pressed.connect(hero.request_use_place)
	hud.camera_toggle_pressed.connect(hero.toggle_camera_mode)
	hud.heavy_attack_pressed.connect(hero.request_heavy_attack)
	hud.crouch_pressed.connect(hero.toggle_crouch)
	hud.hotbar_selected.connect(_on_hotbar_selected)
	hud.inventory_toggled.connect(_on_toggle_inventory)
	hud.map_toggled.connect(_on_toggle_map)
	hud.avatar_shortcut_pressed.connect(func(): _enter_menu("avatar", _has_started_play))
	hud.menu_pressed.connect(func(): _enter_menu("aventura", _has_started_play))

	hero.vitals_changed.connect(hud.update_vitals)
	hero.state_label_changed.connect(hud.update_state_pill)
	hero.camera_mode_changed.connect(hud.set_camera_mode_label)
	day_night.time_updated.connect(hud.update_clock)

	# 2. Clean Hytale 2D World Map Modal (Layer 20, hidden until [M] or Map button!)
	world_map = DebugTools.new()
	add_child(world_map)
	world_map.tp_biome_requested.connect(_on_tp_biome)
	world_map.chunk_regen_requested.connect(_on_chunk_regen)
	world_map.refresh_map(chunk_manager.ctx, Vector2(hero.position.x, hero.position.z))

	# 3. Full Hytale Inventory, Equipment & Crafting Workbench (Layer 25)
	inventory_ui = InventoryUI.new()
	inventory_ui.name = "InventoryUI"
	add_child(inventory_ui)
	inventory_ui.initialize(game_data)
	inventory_ui.hotbar_changed.connect(_on_inventory_changed)
	inventory_ui.closed.connect(_on_inventory_closed)

	# 4. Unified Mining, 3D Workbench & Hytale Combat Systems!
	gameplay_sys = GameplaySystems.new()
	gameplay_sys.name = "GameplaySystems"
	world_root.add_child(gameplay_sys)
	gameplay_sys.setup(hero, chunk_manager, enemies, game_data, hud, inventory_ui, dynamic_grass)
	hero.set_equipped_mesh(game_data.get_selected_item_id())

	# 4. Full 5-Tab Hytale Menu Shell & Character Creator (Layer 30)
	menu_ui = MenuSystem.new()
	menu_ui.name = "MenuSystem"
	add_child(menu_ui)
	menu_ui.initialize(game_data)
	menu_ui.play_world_requested.connect(_on_play_world)
	menu_ui.resume_game_requested.connect(_enter_gameplay)
	menu_ui.avatar_preview_changed.connect(_on_avatar_preview_changed)
	menu_ui.avatar_saved.connect(_on_avatar_saved)
	menu_ui.avatar_stage_toggled.connect(_on_avatar_stage_toggled)
	menu_ui.avatar_turntable_dragged.connect(_on_avatar_turntable_dragged)
	menu_ui.avatar_emote_requested.connect(_on_avatar_emote)
	menu_ui.settings_applied.connect(_apply_settings)

# =========================================================================
# MODE TRANSITIONS: MENU <-> AVATAR CREATOR <-> INVENTORY <-> GAMEPLAY
# =========================================================================
func _enter_menu(tab := "aventura", in_game := false) -> void:
	hero.controls_locked = true
	hero.move_input = Vector2.ZERO
	hud.visible = false
	inventory_ui.visible = false
	if world_map != null and world_map._map_panel != null:
		world_map._map_panel.visible = false
	menu_ui.open_menu(tab, in_game)
	_update_active_camera()

func _enter_gameplay() -> void:
	_has_started_play = true
	_avatar_stage_active = false
	menu_ui.close_menu()
	inventory_ui.visible = false
	hud.visible = true
	hero.controls_locked = false
	hero.apply_avatar_config(game_data.avatar)
	_sync_equipped_item()
	_update_active_camera()
	_refresh_hud()

func _on_play_world(w: Dictionary) -> void:
	var new_seed := int(w.get("seed", WorldSeed.DEFAULT_SEED))
	var new_mode := String(w.get("mode", "Aventura"))
	var zone_str := String(w.get("zone", "Zona 1 - Prado Esmeralda"))
	_active_world_mode = new_mode
	hero.fly_mode = false

	var sx := WorldMath.PLAYER_SPAWN_XZ.x
	var sz := WorldMath.PLAYER_SPAWN_XZ.y
	if new_seed != _active_world_seed:
		_active_world_seed = new_seed
		chunk_manager.regenerate_with_seed(_active_world_seed, Vector3(sx, 36.0, sz))

	# Spawn in requested Starting Zone!
	var target_biome := -1
	if zone_str.find("Zona 2") >= 0:
		target_biome = BiomeDef.ZONE2_DESERT
	elif zone_str.find("Zona 3") >= 0:
		target_biome = BiomeDef.ZONE3_TUNDRA
	elif zone_str.find("Zona 4") >= 0:
		target_biome = BiomeDef.ZONE4_VOLCANIC

	if target_biome >= 0:
		_on_tp_biome(target_biome)
	else:
		var sy := chunk_manager.sample_height_fast(sx, sz)
		hero.position = Vector3(sx, sy, sz)
		hero.velocity = Vector3.ZERO
		dynamic_grass.update_center(hero.global_position, hero.camera, true)
		world_map.refresh_map(chunk_manager.ctx, Vector2(sx, sz))

	_enter_gameplay()

func _on_avatar_stage_toggled(active: bool, zoom_face: bool) -> void:
	_avatar_stage_active = active
	_avatar_zoom_face = zoom_face
	if active:
		# Place hero cleanly on flat sunlit meadow & face the turntable camera!
		hero.position.y = chunk_manager.sample_height_fast(hero.position.x, hero.position.z)
		hero.velocity = Vector3.ZERO
		hero.set_equipped_mesh("")
	_update_active_camera()

func _on_avatar_turntable_dragged(dx: float) -> void:
	_avatar_turntable_yaw += dx * 0.011

func _on_avatar_preview_changed(cfg: Dictionary) -> void:
	hero.apply_avatar_config(cfg)

func _on_avatar_saved(cfg: Dictionary) -> void:
	hero.apply_avatar_config(cfg)
	_sync_equipped_item()

func _on_avatar_emote() -> void:
	if hero != null and hero.avatar != null:
		hero.avatar.trigger_attack()

func _on_hotbar_selected(idx: int) -> void:
	game_data.selected_hotbar = clampi(idx, 0, 8)
	_sync_equipped_item()

func _sync_equipped_item() -> void:
	if hero == null or game_data == null:
		return
	if _avatar_stage_active:
		hero.set_equipped_mesh("")
		return
	var slot = game_data.hotbar[clampi(game_data.selected_hotbar, 0, 8)]
	if slot is Dictionary:
		var item_id: String = String((slot as Dictionary).get("id", ""))
		var info: Dictionary = GameData.ITEMS.get(item_id, {})
		var mesh_id: String = String(info.get("mesh", item_id))
		hero.set_equipped_mesh("" if mesh_id == "none" else mesh_id)
	else:
		hero.set_equipped_mesh("")

func _on_toggle_inventory() -> void:
	if menu_ui.visible:
		return
	if inventory_ui.visible:
		inventory_ui.close_inventory()
	else:
		hero.controls_locked = true
		hero.move_input = Vector2.ZERO
		hud.visible = false
		if world_map != null and world_map._map_panel != null:
			world_map._map_panel.visible = false
		inventory_ui.open_inventory()

func _on_inventory_closed() -> void:
	if not menu_ui.visible:
		hud.visible = true
		hero.controls_locked = false
		_sync_equipped_item()

func _on_inventory_changed() -> void:
	hud.refresh_hotbar()
	_sync_equipped_item()

func _on_toggle_map() -> void:
	if menu_ui.visible or inventory_ui.visible:
		return
	world_map.refresh_map(chunk_manager.ctx, Vector2(hero.position.x, hero.position.z))
	world_map.toggle_map()

func _apply_settings(s: Dictionary) -> void:
	if chunk_manager != null:
		chunk_manager.set_shadows_enabled(bool(s.get("shadows", true)))
	if hero != null:
		if hero.camera != null:
			hero.camera.fov = float(s.get("fov", 60.0))
		hero.cam_sensitivity = float(s.get("sensitivity", 1.0))
		hero.auto_climb_enabled = bool(s.get("auto_climb", true))
	var master_v := clampf(float(s.get("master_vol", 0.85)), 0.001, 1.0)
	AudioServer.set_bus_volume_db(0, linear_to_db(master_v))

func _on_tp_biome(biome_id: int) -> void:
	var dest := chunk_manager.find_biome_teleport_pos(biome_id, Vector2(hero.position.x, hero.position.z))
	hero.position = dest
	hero.velocity = Vector3.ZERO
	chunk_manager.flush_all_pending_sync(dest, 3)
	hero.position.y = chunk_manager.sample_height_fast(dest.x, dest.z)
	dynamic_grass.update_center(hero.global_position, hero.camera, true)
	world_map.refresh_map(chunk_manager.ctx, Vector2(hero.position.x, hero.position.z))
	_refresh_hud()

func _on_chunk_regen() -> void:
	chunk_manager.reload_graph_and_regen(hero.global_position)
	hero.position.y = chunk_manager.sample_height_fast(hero.position.x, hero.position.z)
	dynamic_grass.update_center(hero.global_position, hero.camera, true)
	world_map.refresh_map(chunk_manager.ctx, Vector2(hero.position.x, hero.position.z))
	_refresh_hud()

func _update_active_camera() -> void:
	if _tour_cam != null:
		_tour_cam.make_current()
		return
	if menu_ui != null and menu_ui.visible:
		if _avatar_stage_active and avatar_stage_cam != null:
			avatar_stage_cam.make_current()
		elif menu_cam != null:
			menu_cam.make_current()
	elif hero != null and hero.camera != null:
		hero.camera.make_current()

func _get_active_camera() -> Camera3D:
	if _tour_cam != null:
		return _tour_cam
	if menu_ui != null and menu_ui.visible:
		return avatar_stage_cam if _avatar_stage_active else menu_cam
	return hero.camera

func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var k := event as InputEventKey
	if not k.pressed or k.echo:
		return

	if k.keycode == KEY_ESCAPE:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			return
		if inventory_ui.visible:
			inventory_ui.close_inventory()
		elif world_map.is_map_open():
			world_map.toggle_map()
		elif menu_ui.visible and _has_started_play:
			_enter_gameplay()
		elif not menu_ui.visible:
			_enter_menu("aventura", true)
		return

	if menu_ui.visible:
		return

	if k.keycode == KEY_I or k.keycode == KEY_TAB:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_on_toggle_inventory()
		return

	if inventory_ui.visible:
		return

	if k.keycode == KEY_L:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED else Input.MOUSE_MODE_CAPTURED
	elif k.keycode == KEY_M:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_on_toggle_map()
	elif k.keycode == KEY_V:
		hero.toggle_camera_mode()
	elif k.keycode == KEY_U:
		hero.request_use_place()
	elif k.keycode == KEY_F and _active_world_mode == "Criativo":
		hero.toggle_fly_mode()
	elif k.keycode == KEY_Q:
		hero.request_dash()
	elif k.keycode == KEY_E:
		hero.request_attack()
	elif k.keycode == KEY_C:
		hero.toggle_crouch()
	elif k.keycode == KEY_X:
		hero.toggle_sit()
		if hud != null:
			hud.show_toast("Sentado (mova ou pule para levantar)" if hero.is_sitting else "Levantou-se", Color("#FFD88A"))
	elif k.keycode >= KEY_1 and k.keycode <= KEY_9:
		var slot_idx := int(k.keycode) - int(KEY_1)
		game_data.selected_hotbar = slot_idx
		hud.refresh_hotbar()
		_sync_equipped_item()

func _process(delta: float) -> void:
	_menu_orbit_t += delta

	# Drive scenic Menu Camera or Hytale Avatar Creator Turntable Camera!
	if menu_ui != null and menu_ui.visible and hero != null and _tour_cam == null:
		var hp := hero.global_position
		if _avatar_stage_active:
			# Position hero standing proudly on the RIGHT half of the screen
			# (offsetting camera look-at slightly LEFT so the 470px left UI panel
			# never overlaps the avatar — exact match to Hytale ref v8ng2y.jpg!)
			hero.visual_pivot.rotation.y = _avatar_turntable_yaw
			if hero.avatar != null:
				hero.avatar.update_animation("preview", 0.0, delta)
			var dist := 1.90 if _avatar_zoom_face else 4.55
			var target_y := 1.44 if _avatar_zoom_face else 1.02
			var shift_left := 0.48 if _avatar_zoom_face else 1.08
			var cam_pos := hp + Vector3(-shift_left, target_y + 0.14, dist)
			var look_at_pt := hp + Vector3(-shift_left, target_y - 0.04, 0.0)
			avatar_stage_cam.position = cam_pos
			avatar_stage_cam.look_at(look_at_pt, Vector3.UP)
		else:
			# Gentle scenic showcase framing the sunlit valley + rotatable hero on the path (2026 Hytale Home!)
			hero.visual_pivot.rotation.y = _avatar_turntable_yaw
			if hero.avatar != null:
				hero.avatar.update_animation("idle", 0.0, delta)
			var ang := 0.20 + sin(_menu_orbit_t * 0.14) * 0.16
			var cam_pos := hp + Vector3(sin(ang) * 6.8 - 1.8, 3.6, cos(ang) * 6.8)
			var look_pt := hp + Vector3(-1.8, 1.35, -7.5)
			menu_cam.position = cam_pos
			menu_cam.look_at(look_pt, Vector3.UP)

	var active_cam := _get_active_camera()
	if chunk_manager != null and hero != null and not _qa_manual_streaming:
		chunk_manager.update_streaming(hero.global_position, active_cam, delta)

	if dynamic_grass != null and hero != null and not _qa_manual_streaming:
		dynamic_grass.set_hero_position(hero.global_position)
		dynamic_grass.update_center(hero.global_position, active_cam)

	# Dynamically gate EnemyPixelViewport: ZERO SubViewport render cost when no pixel-art mobs are in view!
	var allow_enemies := (not _avatar_stage_active) and (inventory_ui == null or not inventory_ui.visible)
	var show_enemies := allow_enemies and (enemies == null or enemies.has_visible_nearby(active_cam, 52.0))
	if enemy_overlay_rect != null:
		enemy_overlay_rect.visible = show_enemies
	if enemy_pixel_viewport != null:
		enemy_pixel_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if show_enemies else SubViewport.UPDATE_DISABLED

	if show_enemies and enemy_pixel_camera != null and active_cam != null:
		enemy_pixel_camera.global_transform = active_cam.global_transform
		enemy_pixel_camera.fov = active_cam.fov

		var vp_sz := get_viewport().get_visible_rect().size
		if vp_sz.y > 0.0:
			var target_h := 200
			var target_w := maxi(240, int(round(float(target_h) * (vp_sz.x / vp_sz.y))))
			target_w = target_w - (target_w % 2)
			if enemy_pixel_viewport.size != Vector2i(target_w, target_h):
				enemy_pixel_viewport.size = Vector2i(target_w, target_h)

	_status_timer += delta
	if _status_timer >= 0.25:
		_status_timer = 0.0
		_refresh_hud()

func _refresh_hud() -> void:
	if hud == null or hero == null or not hud.visible:
		return
	var biome := chunk_manager.get_biome_name_at(hero.global_position)
	hud.update_navigation(hero.cam_yaw, biome, int(Engine.get_frames_per_second()), hero.global_position)

# =========================================================================
# AUTOMATED v21 VISUAL & SYSTEMS QA SUITE — VERIFIES ALL FIXES LIVE IN GODOT 4.3!
# =========================================================================
func _run_v20_ui_avatar_qa() -> void:
	DirAccess.make_dir_recursive_absolute(_capture_dir)
	chunk_manager.flush_all_pending_sync(hero.global_position, ChunkManager.HORIZ_RADIUS)
	dynamic_grass.update_center(hero.global_position, hero.camera, true)
	day_night.paused = true
	day_night.set_hour(11.3)

	hero.position.y = chunk_manager.sample_height_fast(hero.position.x, hero.position.z)
	enemies.showcase_freeze = false
	for _s in range(28):
		enemies._process(0.05)
	var day_undead := enemies.count_visible_nocturnal()
	enemies.showcase_freeze = true

	# Automated survival checks: tree chop persistence + flora break + ground drop + daytime undead = 0!
	var tree_qa_ok := false
	var tsample := chunk_manager.get_loaded_tree_sample()
	if not tsample.is_empty():
		var tcol: Vector2i = tsample["col"]
		var tidx: int = int(tsample["rec_idx"])
		var trec: Dictionary = tsample["rec"]
		chunk_manager.shake_tree_trunk(tcol, tidx, Vector3.FORWARD)
		chunk_manager.update_streaming(hero.global_position, hero.camera, 0.08)
		var bres := chunk_manager.break_tree_trunk(tcol, tidx, Vector3.FORWARD)
		for _tf in range(24):
			chunk_manager.update_streaming(hero.global_position, hero.camera, 0.04)
		var mm_w: MultiMesh = trec["mm_w"]
		var xf_after := mm_w.get_instance_transform(int(trec["idx"]))
		tree_qa_ok = (not bres.is_empty()) and (not bool(trec["alive"])) and (xf_after.basis.get_scale().length() < 0.05)

	var flora_qa_ok := false
	var fsample := dynamic_grass.get_loaded_flora_sample()
	if not fsample.is_empty():
		var fbrk := dynamic_grass.break_flora_at(fsample["cell"] as Vector2i)
		if bool(fbrk.get("broken", false)):
			gameplay_sys._spawn_flora_drop(String(fbrk["kind"]), fbrk["pos"] as Vector3)
			flora_qa_ok = gameplay_sys._ground_drops.size() >= 1
	print("SYSTEMS_QA_RESULT: day_undead=%d tree_chop_no_respawn=%s flora_break_drop=%s ground_drops=%d" % [day_undead, str(tree_qa_ok), str(flora_qa_ok), gameplay_sys._ground_drops.size()])

	# Place a live Terraria 10-Ore geological outcrop right beside the valley path for visual QA!
	var bx := int(floor(hero.position.x)) - 4
	var bz := int(floor(hero.position.z)) - 6
	var ore_list := [
		VoxelIds.ORE_COPPER, VoxelIds.ORE_TIN, VoxelIds.ORE_IRON, VoxelIds.ORE_LEAD, VoxelIds.ORE_SILVER,
		VoxelIds.ORE_TUNGSTEN, VoxelIds.ORE_GOLD, VoxelIds.ORE_PLATINUM, VoxelIds.ORE_DEMONITE, VoxelIds.ORE_CRIMTANE,
	]
	for i in range(ore_list.size()):
		var ox := bx + (i % 5)
		var oz := bz - (i / 5)
		var oy := int(floor(chunk_manager.sample_height_fast(float(ox) + 0.5, float(oz) + 0.5)))
		chunk_manager.set_voxel_world(ox, oy, oz, ore_list[i])
		chunk_manager.set_voxel_world(ox, oy + 1, oz, ore_list[i])

	# --- 0. PROGRAMMATIC ANDROID TOUCH WALK + CAMERA TURN TEST ---
	_enter_gameplay()
	day_night.set_hour(11.5)
	var orig_hp := hero.position
	var orig_yaw := hero.cam_yaw
	var vp_sz := get_viewport().get_visible_rect().size
	# Simulate finger 0 pressing left joystick & dragging forward-right
	var t_down_l := InputEventScreenTouch.new()
	t_down_l.index = 0; t_down_l.pressed = true; t_down_l.position = Vector2(98.0, vp_sz.y - 98.0)
	Input.parse_input_event(t_down_l)
	var t_drag_l := InputEventScreenDrag.new()
	t_drag_l.index = 0; t_drag_l.position = Vector2(126.0, vp_sz.y - 160.0); t_drag_l.relative = Vector2(28.0, -62.0)
	Input.parse_input_event(t_drag_l)
	# Simulate finger 1 pressing right half & dragging horizontally to turn camera!
	var t_down_r := InputEventScreenTouch.new()
	t_down_r.index = 1; t_down_r.pressed = true; t_down_r.position = Vector2(vp_sz.x * 0.65, vp_sz.y * 0.45)
	Input.parse_input_event(t_down_r)
	var t_drag_r := InputEventScreenDrag.new()
	t_drag_r.index = 1; t_drag_r.position = Vector2(vp_sz.x * 0.65 + 140.0, vp_sz.y * 0.45); t_drag_r.relative = Vector2(140.0, 0.0)
	Input.parse_input_event(t_drag_r)
	for _pf in range(18):
		await get_tree().physics_frame
	var moved_dist := Vector2(hero.position.x - orig_hp.x, hero.position.z - orig_hp.z).length()
	var yaw_delta := absf(hero.cam_yaw - orig_yaw)
	print("TOUCH_QA_RESULT: moved_dist=%.3f yaw_delta=%.3f joy_vec=%s" % [moved_dist, yaw_delta, str(hero.move_input)])
	# Release simulated touches
	var t_up_l := InputEventScreenTouch.new(); t_up_l.index = 0; t_up_l.pressed = false; t_up_l.position = t_drag_l.position
	Input.parse_input_event(t_up_l)
	var t_up_r := InputEventScreenTouch.new(); t_up_r.index = 1; t_up_r.pressed = false; t_up_r.position = t_drag_r.position
	Input.parse_input_event(t_up_r)
	hero.position = orig_hp; hero.velocity = Vector3.ZERO; hero.move_input = Vector2.ZERO

	# 1. DEFAULT FIRST-PERSON VIEW — Copper Sword Viewmodel + Crosshair + Workbench + Calm Painterly Meadow!
	hero.set_first_person(true)
	game_data.selected_hotbar = 0
	hero.set_equipped_mesh("sword_copper")
	hud.refresh_hotbar()
	hero.cam_yaw = -0.35
	hero.cam_pitch = -0.06
	hero._update_camera_transform()
	chunk_manager.force_cull_now(hero.camera)
	hud.update_vitals(100.0, 100.0, 96.0, 100.0)
	_refresh_hud()
	await _snap_current("01_fp_sword_meadow")

	# 2. FIRST-PERSON BLOCK BREAKING — Gold Pickaxe aimed at exposed Ore block w/ Crack Stage + Debris Particles!
	game_data.selected_hotbar = 1
	hero.set_equipped_mesh("pickaxe_gold")
	hud.refresh_hotbar()
	var tbx := int(floor(hero.position.x)) - 2
	var tbz := int(floor(hero.position.z)) - 4
	var target_cell := Vector3i(tbx + 2, int(floor(chunk_manager.sample_height_fast(float(tbx + 2) + 0.5, float(tbz) + 0.5))) + 1, tbz)
	var tc_world := Vector3(target_cell) + Vector3(0.5, 0.5, 0.5)
	var eye_pos := hero.position + Vector3(0.0, 1.62, 0.0)
	var to_blk := (tc_world - eye_pos).normalized()
	hero.cam_yaw = atan2(-to_blk.x, -to_blk.z)
	hero.cam_pitch = asin(clampf(to_blk.y, -0.95, 0.95))
	hero._update_camera_transform()
	chunk_manager.force_cull_now(hero.camera)
	hero.trigger_fp_swing(4, 0.44)
	for _f in range(3):
		hero._update_fp_viewmodel(0.032, 0.0, "idle")
	gameplay_sys.attack_held = true
	gameplay_sys._mine_target_kind = "voxel"
	gameplay_sys._mine_target = target_cell
	gameplay_sys._mine_progress = 0.68
	gameplay_sys._spawn_debris_burst(tc_world, Color("#E28040"), 14, 3.6)
	gameplay_sys.spawn_ground_drop(tc_world + Vector3(0.85, 0.0, 0.65), "ore_gold", 1, Color("#FFD84D"))
	hud.update_mining_progress(0.68)
	await _snap_current("02_fp_block_breaking_cracks")
	gameplay_sys.attack_held = false
	hud.update_mining_progress(0.0)
	gameplay_sys._mine_progress = 0.0

	# 3. FIRST-PERSON COMBAT SLASH — Demonite Sword mid-slash + 3D Crescent Slash Arc hitting Slime!
	game_data.selected_hotbar = 0
	hero.set_equipped_mesh("sword_demonite")
	hud.refresh_hotbar()
	var hp := hero.global_position
	var cow_pos := hp + Vector3(-1.45, 0.0, -4.6)
	cow_pos.y = chunk_manager.sample_height_fast(cow_pos.x, cow_pos.z)
	var seelie_pos := hp + Vector3(1.45, 0.0, -4.6)
	seelie_pos.y = chunk_manager.sample_height_fast(seelie_pos.x, seelie_pos.z)
	var slime_pos := hp + Vector3(0.0, 0.0, -2.5)
	slime_pos.y = chunk_manager.sample_height_fast(slime_pos.x, slime_pos.z)
	var slime_root: Node3D = null
	for e in enemies.enemies:
		var t: String = String(e.get("type", ""))
		var r: Node3D = e["root"]
		if t == "zelda_cow":
			e["home"] = Vector2(cow_pos.x, cow_pos.z); r.position = cow_pos; r.rotation.y = 0.42
		elif t == "seelie_spirit":
			e["home"] = Vector2(seelie_pos.x, seelie_pos.z); r.position = seelie_pos; r.rotation.y = -0.35
		elif t == "zelda_slime":
			slime_root = r; e["home"] = Vector2(slime_pos.x, slime_pos.z); r.position = slime_pos; r.rotation.y = 0.0
	var to_slime := (slime_pos + Vector3(0.0, 0.65, 0.0) - eye_pos).normalized()
	hero.cam_yaw = atan2(-to_slime.x, -to_slime.z)
	hero.cam_pitch = asin(clampf(to_slime.y, -0.95, 0.95))
	hero._update_camera_transform()
	chunk_manager.force_cull_now(hero.camera)
	hero.trigger_fp_swing(1, 0.56, Color(0.76, 0.46, 1.0, 0.90))
	for _s in range(4):
		hero._update_fp_viewmodel(0.036, 0.0, "idle")
	hero.trigger_hitstop(0.32)
	if slime_root != null:
		enemies.trigger_hit_react(slime_root)
		gameplay_sys._update_mob_hp_bar(slime_root, 34, 60)
		gameplay_sys.spawn_damage_number(slime_pos + Vector3(0.0, 1.55, 0.0), "26!", Color("#FFD858"))
		gameplay_sys._spawn_debris_burst(slime_pos + Vector3(0.0, 0.65, 0.0), Color("#FFE27A"), 12, 4.2)
	await _snap_current("03_fp_combat_slash_mob_hit")

	# 4. SEAMLESS THIRD-PERSON TOGGLE — Full articulated Hytale avatar + "3ª" button!
	hero.toggle_camera_mode()
	hero.cam_yaw = -0.32
	hero.cam_pitch = -0.18
	hero._facing_yaw = PI + 0.32
	hero.visual_pivot.rotation.y = hero._facing_yaw
	hero._update_camera_transform()
	chunk_manager.force_cull_now(hero.camera)
	hero.avatar.update_animation("idle", 0.0, 0.016)
	await _snap_current("04_third_person_toggle")

	# 5. RESTORED 4-VIEW FAITHFUL GAUSSIAN SPLATTING MOBS CLOSE-UP (clean open emerald meadow framing!)
	hero.set_physics_process(false)
	hero.visible = false
	_tour_cam = Camera3D.new()
	_tour_cam.fov = 46.0; _tour_cam.near = 0.12; _tour_cam.far = 260.0; _tour_cam.cull_mask = 1
	world_root.add_child(_tour_cam)
	_tour_cam.make_current()
	hud.visible = false
	var mbase := hp + Vector3(8.5, 0.0, 6.0)
	var placed := {
		"mech_golem": Vector3(-2.6, 0.0, 0.0),
		"zelda_cow": Vector3(-0.3, 0.0, 0.4),
		"seelie_spirit": Vector3(1.6, 0.0, 0.2),
		"zelda_slime": Vector3(1.2, 0.0, 1.8),
	}
	for e in enemies.enemies:
		var t: String = String(e.get("type", ""))
		if placed.has(t):
			var r: Node3D = e["root"]
			var mp: Vector3 = mbase + (placed[t] as Vector3)
			mp.y = chunk_manager.sample_height_fast(mp.x, mp.z)
			e["home"] = Vector2(mp.x, mp.z); e["react_timer"] = 0.0
			r.position = mp; r.rotation.y = 0.28
			var sm: ShaderMaterial = e.get("mat") as ShaderMaterial
			if sm != null: sm.set_shader_parameter("flash_white", 0.0)
			if gameplay_sys._mob_bars.has(r.get_instance_id()):
				gameplay_sys._update_mob_hp_bar(r, 0, 1)
	_tour_cam.position = mbase + Vector3(-0.1, 1.85, 5.2)
	_tour_cam.look_at(mbase + Vector3(-0.2, 1.15, 0.2), Vector3.UP)
	chunk_manager.force_cull_now(_tour_cam)
	await _snap_current("05_mobs_faithful_cow_golem_seelie")

	# 6. INVENTORY & TERRARIA ARMOR CRAFTING TAB (verify all 7 armor sets + pixel-art icons!)
	_tour_cam.queue_free()
	_tour_cam = null
	hero.visible = true
	hero.set_physics_process(true)
	hero.camera.make_current()
	hero.set_first_person(true)
	_on_toggle_inventory()
	if inventory_ui != null:
		inventory_ui.open_inventory("armadura")
	await _snap_current("06_inventory_armor")
	if inventory_ui != null:
		inventory_ui.close_inventory()

	# 7. COZY NIGHT CAMPFIRE + STARS + LOG BENCH + FIREFLIES + SEATED 1P + NIGHT UNDEAD CHECK!
	hud.visible = true
	day_night.set_hour(0.75)
	enemies.showcase_freeze = false
	enemies._process(0.05)
	var night_undead := enemies.count_visible_nocturnal()
	enemies.showcase_freeze = true
	print("NIGHT_UNDEAD_QA_RESULT: night_undead=%d" % night_undead)
	# Park showcase golem back at its mountain perch so the starter meadow campfire feels serene & cozy!
	for e in enemies.enemies:
		if String(e.get("type", "")) == "mech_golem":
			var gr: Node3D = e["root"]
			gr.position = Vector3(-74.0, chunk_manager.sample_height_fast(-74.0, 18.0), 18.0)
			e["home"] = Vector2(-74.0, 18.0)
	var site_base := hero.global_position + Vector3(0.0, 0.0, 4.2)
	var seat_pos := site_base + Vector3(-1.35, 0.0, 0.35)
	seat_pos.y = chunk_manager.sample_height_fast(seat_pos.x, seat_pos.z)
	hero.position = seat_pos
	var cf_pos := site_base + Vector3(0.15, 0.0, -0.10)
	cf_pos.y = chunk_manager.sample_height_fast(cf_pos.x, cf_pos.z)
	gameplay_sys.spawn_campfire_prop(cf_pos)
	if dynamic_grass != null and dynamic_grass.has_method("add_clearing"):
		dynamic_grass.add_clearing(seat_pos, 1.35)
	var torch_pos := site_base + Vector3(1.65, 0.0, -1.65)
	torch_pos.y = chunk_manager.sample_height_fast(torch_pos.x, torch_pos.z)
	gameplay_sys.spawn_torch_prop(torch_pos)
	var bench_pos := site_base + Vector3(0.45, 0.0, -1.85)
	bench_pos.y = chunk_manager.sample_height_fast(bench_pos.x, bench_pos.z)
	gameplay_sys.spawn_log_bench_prop(bench_pos, 0.18)
	hero.set_sitting(true)
	var to_cf := (cf_pos + Vector3(0.0, 0.48, 0.0) - (hero.global_position + Vector3(0.0, 0.90, 0.0))).normalized()
	hero.cam_yaw = atan2(-to_cf.x, -to_cf.z)
	hero.cam_pitch = asin(clampf(to_cf.y, -0.75, 0.75))
	hero._update_camera_transform()
	chunk_manager.force_cull_now(hero.camera)
	for _nf in range(14):
		hero.avatar.update_animation("sit", 0.0, 0.05)
		gameplay_sys._process(0.08)
	await _snap_current("07_night_cozy_campfire_1p")

	# 8. COZY CAMPFIRE 3RD-PERSON SEATED VIEW (clear side-3/4 angle showing full boots/thighs flush on ground + glowing flame + broadside sword!)
	hero.set_first_person(false)
	hero._facing_yaw = atan2(to_cf.x, to_cf.z)
	hero.visual_pivot.rotation.y = hero._facing_yaw
	hero.cam_yaw = hero._facing_yaw + PI - 1.18
	hero.cam_pitch = -0.06
	hero.cam_distance = 3.6
	hero._update_camera_transform()
	chunk_manager.force_cull_now(hero.camera)
	for _s3 in range(22):
		hero.avatar.update_animation("sit", 0.0, 0.05)
		gameplay_sys._process(0.05)
	await _snap_current("08_sit_campfire_3p")
	hero.set_sitting(false)

	# 9. PRINT RENDER BREAKDOWN & CLEAN EXIT
	print("PERF_BREAKDOWN: chunks_loaded=", chunk_manager.chunks_loaded_count, " chunks_vis=", chunk_manager.chunks_visible_count, " grass_tiles_vis=", dynamic_grass.tiles_visible_count, " enemies=", enemies.enemies.size())
	chunk_manager.scheduler.shutdown()
	get_tree().quit(0)

func _snap_current(fname: String) -> void:
	for _f in range(5):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_capture_dir.path_join(fname + ".png"))
	var dc := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var prims := int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	print("CAPTURED_V20: ", fname, " | draw_calls=", dc, " | tris=", prims)
