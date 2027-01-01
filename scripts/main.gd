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
var minecart_sys: MinecartSystem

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
var _qa_mode := "full"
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
		if _qa_mode == "phase1":
			call_deferred("_run_phase1_qa")
		elif _qa_mode == "phase2":
			call_deferred("_run_phase2_qa")
		elif _qa_mode == "phase3":
			call_deferred("_run_phase3_qa")
		elif _qa_mode == "v23":
			call_deferred("_run_v23_overhaul_qa")
		elif _qa_mode == "v24":
			call_deferred("_run_v24_hud_and_biome_qa")
		else:
			call_deferred("_run_v20_ui_avatar_qa")

func _parse_args() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-views="):
			_capture_dir = arg.substr("--capture-views=".length())
		elif arg.begins_with("--qa-mode="):
			_qa_mode = arg.substr("--qa-mode=".length())

func _setup_direct_world_and_enemy_viewport() -> void:
	world_root = Node3D.new()
	world_root.name = "WorldRoot"
	add_child(world_root)

	enemy_pixel_viewport = SubViewport.new()
	enemy_pixel_viewport.name = "EnemyPixelViewport"
	enemy_pixel_viewport.size = Vector2i(320, 180)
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
	enemy_pixel_camera.far = 64.0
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
	menu_cam.far = 260.0
	menu_cam.cull_mask = 1
	world_root.add_child(menu_cam)

	avatar_stage_cam = Camera3D.new()
	avatar_stage_cam.name = "AvatarTurntableCamera"
	avatar_stage_cam.fov = 38.0
	avatar_stage_cam.near = 0.10
	avatar_stage_cam.far = 180.0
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
	hud.jump_held_changed.connect(hero.set_jump_held)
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
	hud.respawn_requested.connect(func():
		hero.respawn_at_checkpoint()
		if gameplay_sys != null and chunk_manager != null:
			chunk_manager.flush_all_pending_sync(hero.position, 2)
		_refresh_hud()
	)

	hero.vitals_changed.connect(hud.update_vitals)
	hero.hunger_changed.connect(hud.update_hunger)
	hero.underwater_changed.connect(hud.set_underwater)
	hero.hero_died.connect(func(reason: String): hud.show_death_screen(reason, hero.has_campfire_respawn))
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

	# 4. Unified Mining, 3D Workbench, Terraria Minecarts & Hytale Combat Systems!
	minecart_sys = MinecartSystem.new()
	world_root.add_child(minecart_sys)
	minecart_sys.setup(hero, chunk_manager, hud)
	hero.cart_jump_requested.connect(minecart_sys.request_cart_jump)

	gameplay_sys = GameplaySystems.new()
	gameplay_sys.name = "GameplaySystems"
	world_root.add_child(gameplay_sys)
	gameplay_sys.setup(hero, chunk_manager, enemies, game_data, hud, inventory_ui, dynamic_grass)
	gameplay_sys.minecart_sys = minecart_sys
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
	if in_game and game_data != null:
		game_data.save_profile()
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
	var wid := String(w.get("id", "w_default_1"))
	var zone_str := String(w.get("zone", "Zona 1 - Prado Esmeralda"))
	_active_world_mode = new_mode
	hero.fly_mode = false
	game_data.load_or_init_world_inventory(wid, new_mode)
	if world_map != null:
		world_map.set_creative_mode(new_mode == "Criativo")
	if hud != null:
		hud.refresh_hotbar()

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
		var near: Array[String] = gameplay_sys.get_nearby_stations() if gameplay_sys != null else []
		inventory_ui.open_inventory("", near)

func _on_inventory_closed() -> void:
	if game_data != null:
		game_data.save_profile()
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
	if biome_id == 99:
		var bp := LavaCitadelGenerator.get_spawn_citadel_blueprint(chunk_manager.ctx)
		var mh_pos: Vector3 = bp["minehead_pos"] as Vector3
		var dest_mh := mh_pos + Vector3(0.0, 0.0, 2.2)
		hero.position = dest_mh
		hero.velocity = Vector3.ZERO
		hero.cam_yaw = 0.0
		hero.cam_pitch = -0.10
		chunk_manager.flush_all_pending_sync(dest_mh, 3)
		hero.position.y = maxf(mh_pos.y, chunk_manager.sample_height_fast(dest_mh.x, dest_mh.z))
		if gameplay_sys != null:
			gameplay_sys.populate_spawn_citadel()
		dynamic_grass.update_center(hero.global_position, hero.camera, true)
		world_map.refresh_map(chunk_manager.ctx, Vector2(hero.position.x, hero.position.z))
		if hud != null:
			hud.show_toast("Entrada da Mina da Cidadela! Suba no Carrinho (Usar) para descer!", Color("#F068FF"))
		_refresh_hud()
		return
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
	elif k.keycode == KEY_R:
		var sel := game_data.get_selected_item_id()
		if String((GameData.ITEMS.get(sel, {}) as Dictionary).get("kind", "")) == "shotgun":
			hero.start_shotgun_reload()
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
	# On mobile, render at 156px & half-rate (30fps retro pixel art while 3D world runs 60fps -> -65% GPU cost!)
	var allow_enemies := (not _avatar_stage_active) and (inventory_ui == null or not inventory_ui.visible)
	var show_enemies := allow_enemies and (enemies == null or enemies.has_visible_nearby(active_cam, 34.0))
	if enemy_overlay_rect != null:
		enemy_overlay_rect.visible = show_enemies
	if enemy_pixel_viewport != null:
		if not show_enemies:
			enemy_pixel_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		elif OS.has_feature("mobile") and _capture_dir == "":
			enemy_pixel_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE if (Engine.get_process_frames() % 2) == 0 else SubViewport.UPDATE_DISABLED
		else:
			enemy_pixel_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS

	if show_enemies and enemy_pixel_camera != null and active_cam != null:
		enemy_pixel_camera.global_transform = active_cam.global_transform
		enemy_pixel_camera.fov = active_cam.fov

		var vp_sz := get_viewport().get_visible_rect().size
		if vp_sz.y > 0.0:
			var target_h := 156 if OS.has_feature("mobile") else 184
			var target_w := maxi(220, int(round(float(target_h) * (vp_sz.x / vp_sz.y))))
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

func _run_phase1_qa() -> void:
	DirAccess.make_dir_recursive_absolute(_capture_dir)
	chunk_manager.flush_all_pending_sync(hero.global_position, ChunkManager.HORIZ_RADIUS)
	dynamic_grass.update_center(hero.global_position, hero.camera, true)
	day_night.paused = true
	day_night.set_hour(11.4)
	enemies.showcase_freeze = true
	_enter_gameplay()
	hero.position.y = chunk_manager.sample_height_fast(hero.position.x, hero.position.z)

	# Automated Phase 1 progression & crafting checks
	var starter_no_free_iron := (game_data.count_item("ingot_iron") == 0 and game_data.count_item("ingot_gold") == 0)
	var demogu_gate_ok := (VoxelIds.get_min_pick_power(VoxelIds.ORE_DEMOGU) == 6 and VoxelIds.get_hardness(VoxelIds.ORE_DEMOGU) >= 12.0)
	var has_furnace_recipe := false
	for r in GameData.RECIPES:
		if String(r["out"]) == "furnace":
			has_furnace_recipe = true
			break
	var drops_before := gameplay_sys._ground_drops.size()
	gameplay_sys._spawn_mob_drops("zelda_cow", hero.global_position + Vector3(3.0, 0.0, 3.0), Vector3.RIGHT)
	var cow_drop_ok := gameplay_sys._ground_drops.size() >= drops_before + 2
	hero.apply_buff("fire_res", 90.0)
	var buff_ok := hero.has_buff("fire_res")

	# Populate hotbar with Phase 1 showcase gear so HUD icons also get visually verified!
	game_data.hotbar[0] = {"id": "shotgun_demogu", "qty": 1}
	game_data.hotbar[1] = {"id": "staff_demogu", "qty": 1}
	game_data.hotbar[2] = {"id": "slingshot_demogu", "qty": 1}
	game_data.hotbar[3] = {"id": "sword_demogu", "qty": 1}
	game_data.hotbar[4] = {"id": "pickaxe_demogu", "qty": 1}
	game_data.hotbar[5] = {"id": "potion_hp", "qty": 5}
	game_data.hotbar[6] = {"id": "splash_fire", "qty": 5}
	game_data.hotbar[7] = {"id": "cooked_steak", "qty": 4}
	game_data.hotbar[8] = {"id": "bomb_demogu", "qty": 5}
	hud.refresh_hotbar()

	# Place a live showcase wall of all 7 NEW painted blocks + Furnace + Anvil + Alchemy Table + Demogu Torch!
	var hp := hero.global_position
	var wall_x := int(floor(hp.x)) - 3
	var wall_z := int(floor(hp.z)) - 6
	var new_blocks := [
		VoxelIds.ORE_DEMOGU, VoxelIds.DEMOGU_BRICK, VoxelIds.DEMOGU_WALL,
		VoxelIds.MAGMA_STONE, VoxelIds.CITADEL_PILLAR, VoxelIds.COBBLESTONE_BRICK, VoxelIds.OAK_PLANKS,
	]
	for bi in range(new_blocks.size()):
		var bx := wall_x + bi
		var by := int(floor(chunk_manager.sample_height_fast(float(bx) + 0.5, float(wall_z) + 0.5)))
		chunk_manager.set_voxel_world(bx, by, wall_z, new_blocks[bi])
		chunk_manager.set_voxel_world(bx, by + 1, wall_z, new_blocks[bi])

	var st_z := hp.z - 4.2
	gameplay_sys.spawn_demogu_torch_prop(Vector3(hp.x - 3.6, chunk_manager.sample_height_fast(hp.x - 3.6, st_z), st_z))
	gameplay_sys.spawn_station_prop("furnace", Vector3(hp.x - 2.3, chunk_manager.sample_height_fast(hp.x - 2.3, st_z), st_z))
	gameplay_sys.spawn_station_prop("anvil", Vector3(hp.x - 0.8, chunk_manager.sample_height_fast(hp.x - 0.8, st_z), st_z))
	gameplay_sys.spawn_station_prop("alchemy_table", Vector3(hp.x + 1.2, chunk_manager.sample_height_fast(hp.x + 1.2, st_z), st_z))

	# Position Slime target in front of player for weapon action shots
	var slime_pos := hp + Vector3(-0.35, 0.0, -4.3)
	slime_pos.y = chunk_manager.sample_height_fast(slime_pos.x, slime_pos.z)
	for e in enemies.enemies:
		if String(e.get("type", "")) == "zelda_slime":
			var sr: Node3D = e["root"]
			e["home"] = Vector2(slime_pos.x, slime_pos.z)
			sr.position = slime_pos
			sr.visible = true
			break

	hero.set_first_person(true)
	hero.cam_yaw = 0.04
	hero.cam_pitch = -0.06
	hero._update_camera_transform()
	chunk_manager.force_cull_now(hero.camera)
	_refresh_hud()

	# 1. DEMOGU BREAK-ACTION SHOTGUN FIRING (spiky golden muzzle flash + 6 glowing buckshot pellets!)
	game_data.selected_hotbar = 0
	hero.set_equipped_mesh("shotgun_demogu")
	hud.refresh_hotbar()
	hero.shotgun_ammo = 2
	hero._attack_cd = 0.0
	hero.request_attack(false)
	hero._fp_muzzle_t = 0.09
	hero._update_fp_viewmodel(0.016, 0.0, "idle")
	gameplay_sys._tick_projectiles_and_shells(0.032)
	hero.set_physics_process(false)
	await _snap_current("p1_01_shotgun_fire")
	hero.set_physics_process(true)

	# 2. DEMOGU BREAK-ACTION SHOTGUN 4-STAGE RELOAD (cracked barrels + 2 flying shells + loading fresh shell!)
	hero.shotgun_ammo = 0
	hero.start_shotgun_reload()
	for _rf in range(25):
		hero._update_fp_viewmodel(0.026, 0.0, "idle")
		gameplay_sys._tick_projectiles_and_shells(0.026)
	var shells_ok := gameplay_sys._shells.size() >= 2
	hero.set_physics_process(false)
	await _snap_current("p1_02_shotgun_reload")
	hero.set_physics_process(true)

	# 3. DEMOGU CRYSTAL STAFF CASTING MAGMA-CRYSTAL ORB (captured mid-flight toward Slime!)
	game_data.selected_hotbar = 1
	hero.set_equipped_mesh("staff_demogu")
	hud.refresh_hotbar()
	hero._attack_cd = 0.0
	hero.stamina = 100.0
	hero.request_attack(false)
	for _sf in range(3):
		hero._update_fp_viewmodel(0.020, 0.0, "idle")
		gameplay_sys._tick_projectiles_and_shells(0.025)
	hero.set_physics_process(false)
	await _snap_current("p1_03_demogu_staff_cast")
	hero.set_physics_process(true)

	# 4. DEMOGU SLINGSHOT ELASTIC PULLBACK + 7 NEW DEMOGU BLOCKS + FURNACE / ANVIL / ALCHEMY TABLE!
	game_data.selected_hotbar = 2
	hero.set_equipped_mesh("slingshot_demogu")
	hud.refresh_hotbar()
	hero.cam_yaw = 0.0
	hero.cam_pitch = -0.10
	hero._update_camera_transform()
	hero.trigger_fp_swing(10, 0.90)
	for _lf in range(12):
		hero._update_fp_viewmodel(0.030, 0.0, "idle")
	hero.set_physics_process(false)
	await _snap_current("p1_04_slingshot_and_blocks")
	hero.set_physics_process(true)

	# 5. DEMOGU GREATSWORD 1P MID-SLASH (notched obsidian + glowing neon-magenta blade!)
	game_data.selected_hotbar = 3
	hero.set_equipped_mesh("sword_demogu")
	hud.refresh_hotbar()
	hero.trigger_fp_swing(1, 0.56, Color(0.95, 0.30, 1.0, 0.94))
	for _gf in range(4):
		hero._update_fp_viewmodel(0.034, 0.0, "idle")
	hero.trigger_hitstop(0.30)
	await _snap_current("p1_05_demogu_greatsword")

	# 6. INVENTORY — ARMAS TAB & ALQUIMIA TAB (with live nearby stations: Workbench + Furnace + Anvil + Alchemy!)
	hero.controls_locked = true
	hud.visible = false
	var near_st := gameplay_sys.get_nearby_stations(8.0)
	inventory_ui.open_inventory("armas", near_st)
	await _snap_current("p1_06_inventory_armas")
	inventory_ui.open_inventory("alquimia", near_st)
	await _snap_current("p1_07_inventory_alquimia")
	inventory_ui.close_inventory()

	print("PHASE1_QA_RESULT: starter_no_free_iron=%s demogu_gate_ok=%s furnace_recipe=%s cow_drop_ok=%s buff_ok=%s shells_ejected=%s nearby_stations=%s" % [
		str(starter_no_free_iron), str(demogu_gate_ok), str(has_furnace_recipe), str(cow_drop_ok), str(buff_ok), str(shells_ok), str(near_st)
	])
	chunk_manager.scheduler.shutdown()
	get_tree().quit(0)

func _run_phase2_qa() -> void:
	DirAccess.make_dir_recursive_absolute(_capture_dir)
	chunk_manager.flush_all_pending_sync(hero.global_position, ChunkManager.HORIZ_RADIUS)
	dynamic_grass.update_center(hero.global_position, hero.camera, true)
	day_night.paused = true
	day_night.set_hour(11.4)
	_enter_gameplay()
	hero.position.y = chunk_manager.sample_height_fast(hero.position.x, hero.position.z)

	# Verify ecological zoning: ZERO zombies/skeletons/surface spiders in broad daylight!
	enemies.showcase_freeze = false
	for _df in range(6):
		enemies._process(0.05)
	var day_nocturnal := enemies.count_visible_nocturnal()
	enemies.showcase_freeze = true

	# Switch to atmospheric twilight/night & tick once so night_started emerges undead BEFORE staging!
	day_night.set_hour(21.4)
	enemies.showcase_freeze = false
	enemies._process(0.02)
	enemies.showcase_freeze = true

	var hp := hero.global_position
	var stage_base := hp + Vector3(0.0, 0.0, -5.2)
	stage_base.y = chunk_manager.sample_height_fast(stage_base.x, stage_base.z)
	if dynamic_grass != null and dynamic_grass.has_method("add_clearing"):
		dynamic_grass.add_clearing(stage_base, 4.4)
		dynamic_grass.update_center(hero.global_position, hero.camera, true)

	# Build a scenic Demogu Citadel ruin wall & archway right behind the staged mobs!
	var bwx := int(floor(stage_base.x)) - 4
	var bwz := int(floor(stage_base.z)) - 2
	var wall_set_ok := 0
	for bi in range(9):
		var wx := bwx + bi
		var wy := int(floor(chunk_manager.sample_height_fast(float(wx) + 0.5, float(bwz) + 0.5)))
		for dy in range(4):
			var vid := VoxelIds.CITADEL_PILLAR if (bi == 0 or bi == 4 or bi == 8) else (VoxelIds.ORE_DEMOGU if (dy == 1 and (bi == 2 or bi == 6)) else (VoxelIds.MAGMA_STONE if dy == 0 else VoxelIds.DEMOGU_BRICK))
			if chunk_manager.set_voxel_world(wx, wy + dy, bwz, vid):
				wall_set_ok += 1
	gameplay_sys.spawn_demogu_torch_prop(Vector3(stage_base.x - 3.0, chunk_manager.sample_height_fast(stage_base.x - 3.0, stage_base.z - 0.8), stage_base.z - 0.8))
	gameplay_sys.spawn_demogu_torch_prop(Vector3(stage_base.x + 3.0, chunk_manager.sample_height_fast(stage_base.x + 3.0, stage_base.z - 0.8), stage_base.z - 0.8))

	# Spawn all 3 Demogu Citadel mobs cleanly staged for 360-faithful close-up inspection!
	var p_sentry := stage_base + Vector3(-2.1, 0.0, 0.35)
	p_sentry.y = chunk_manager.sample_height_fast(p_sentry.x, p_sentry.z)
	var rec_sentry := enemies.spawn_citadel_mob("demogu_sentry", p_sentry, 0.2)
	(rec_sentry["root"] as Node3D).rotation.y = 0.20

	var p_skulker := stage_base + Vector3(0.0, 0.0, 0.65)
	p_skulker.y = chunk_manager.sample_height_fast(p_skulker.x, p_skulker.z)
	var rec_skulker := enemies.spawn_citadel_mob("demogu_skulker", p_skulker, 1.1)
	(rec_skulker["root"] as Node3D).rotation.y = -0.10

	var p_screecher := stage_base + Vector3(2.2, 0.0, 0.05)
	p_screecher.y = chunk_manager.sample_height_fast(p_screecher.x, p_screecher.z)
	var rec_screecher := enemies.spawn_citadel_mob("demogu_screecher", p_screecher, 2.0)
	(rec_screecher["root"] as Node3D).position.y = p_screecher.y + 1.50
	(rec_screecher["root"] as Node3D).rotation.y = -0.24

	# Connect live signal counters to verify ALL 5 animated enemy attack signals!
	var proj_counts := {"bolt": 0, "plasma": 0, "sonic": 0, "venom": 0, "melee": 0}
	enemies.enemy_projectile_fired.connect(func(k: String, _o: Vector3, _d: Vector3, _dmg: int, _sp: float, _c: Color):
		if k == "enemy_bolt": proj_counts["bolt"] = int(proj_counts["bolt"]) + 1
		elif k == "enemy_plasma": proj_counts["plasma"] = int(proj_counts["plasma"]) + 1
		elif k == "enemy_sonic": proj_counts["sonic"] = int(proj_counts["sonic"]) + 1
		elif k == "enemy_venom": proj_counts["venom"] = int(proj_counts["venom"]) + 1
	)
	enemies.enemy_attack_hit.connect(func(_dmg: int, _r: String, _p: Vector3, _sl: float):
		proj_counts["melee"] = int(proj_counts["melee"]) + 1
	)

	# 1. DEMOGU CITADEL MOBS LINEUP (Sentry w/ corroded spear + Skulker w/ orb & claw + Screecher w/ sonic ring!)
	hero.set_physics_process(false); hero.visible = false; hud.visible = false
	_tour_cam = Camera3D.new()
	_tour_cam.fov = 46.0; _tour_cam.near = 0.12; _tour_cam.far = 260.0; _tour_cam.cull_mask = 1
	world_root.add_child(_tour_cam)
	_tour_cam.make_current()
	_tour_cam.position = stage_base + Vector3(0.0, 1.95, 5.2)
	_tour_cam.look_at(stage_base + Vector3(0.0, 1.35, 0.0), Vector3.UP)
	chunk_manager.force_cull_now(_tour_cam)
	gameplay_sys.spawn_enemy_projectile("enemy_sonic", p_screecher + Vector3(-0.2, 2.0, 0.7), Vector3(-0.25, -0.15, 1.0).normalized(), 19, 12.0, Color("#E456FF"))
	gameplay_sys.spawn_enemy_projectile("enemy_plasma", p_skulker + Vector3(0.0, 0.95, 0.7), Vector3(0.0, 0.05, 1.0).normalized(), 20, 14.0, Color("#FF46FF"))
	gameplay_sys._tick_projectiles_and_shells(0.06)
	await _snap_current("p2_01_demogu_mobs_lineup")

	# 2. CAVE SPIDER + VENOM SPIT + SKELETON CROSSBOW BOLT + ZOMBIE MELEE ATTACK SWING!
	(rec_sentry["root"] as Node3D).visible = false
	(rec_skulker["root"] as Node3D).visible = false
	(rec_screecher["root"] as Node3D).visible = false
	var p_spider := stage_base + Vector3(-2.0, 0.0, 0.75)
	p_spider.y = chunk_manager.sample_height_fast(p_spider.x, p_spider.z)
	var rec_spider := enemies.spawn_cave_spider_at(p_spider, true, 0.4)
	(rec_spider["root"] as Node3D).rotation.y = 0.32

	var z_rec: Dictionary = {}
	var sk_rec: Dictionary = {}
	for e in enemies.enemies:
		var t := String(e.get("type", ""))
		if t == "retro_zombie" and z_rec.is_empty():
			z_rec = e
		elif t == "skeleton_crossbow" and sk_rec.is_empty():
			sk_rec = e
	var p_zom := stage_base + Vector3(0.05, 0.0, 0.55)
	p_zom.y = chunk_manager.sample_height_fast(p_zom.x, p_zom.z)
	if not z_rec.is_empty():
		(z_rec["root"] as Node3D).position = p_zom
		(z_rec["root"] as Node3D).visible = true
		(z_rec["root"] as Node3D).rotation.y = 0.06
		z_rec["home"] = Vector2(p_zom.x, p_zom.z)
		z_rec["react_timer"] = 0.0
	var p_skel := stage_base + Vector3(2.1, 0.0, 0.45)
	p_skel.y = chunk_manager.sample_height_fast(p_skel.x, p_skel.z)
	if not sk_rec.is_empty():
		(sk_rec["root"] as Node3D).position = p_skel
		(sk_rec["root"] as Node3D).visible = true
		(sk_rec["root"] as Node3D).rotation.y = -0.24
		sk_rec["home"] = Vector2(p_skel.x, p_skel.z)
		sk_rec["react_timer"] = 0.0

	# Run live AI ticks with hero positioned right in combat range to verify REAL attack signals!
	hero.position = p_zom + Vector3(0.0, 0.0, 1.85)
	hero.position.y = chunk_manager.sample_height_fast(hero.position.x, hero.position.z)
	enemies.showcase_freeze = false
	if not z_rec.is_empty():
		z_rec["atk_state"] = "swing"; z_rec["atk_u"] = 0.10; z_rec["atk_hit_done"] = false
	if not sk_rec.is_empty():
		sk_rec["atk_u"] = 0.36; sk_rec["atk_hit_done"] = false
	rec_spider["atk_state"] = "spit"; rec_spider["atk_u"] = 0.25; rec_spider["atk_hit_done"] = false
	for _cf in range(18):
		enemies._process(0.035)
		gameplay_sys._tick_projectiles_and_shells(0.025)
	enemies.showcase_freeze = true

	# Re-anchor staged trio cleanly & hold crisp attack action poses + visible projectiles for visual inspection!
	if not z_rec.is_empty():
		(z_rec["root"] as Node3D).position = p_zom
		(z_rec["root"] as Node3D).rotation.y = 0.08
		(z_rec["upper"] as Node3D).rotation.x = 0.28
		(z_rec["arm_l"] as Node3D).rotation.x = -1.35
		(z_rec["arm_r"] as Node3D).rotation.x = -1.25
	if not sk_rec.is_empty():
		(sk_rec["root"] as Node3D).position = p_skel
		(sk_rec["root"] as Node3D).rotation.y = -0.28
		(sk_rec["crossbow"] as Node3D).rotation.x = -0.22
	gameplay_sys.spawn_enemy_projectile("enemy_bolt", p_skel + Vector3(-0.35, 1.18, 0.85), Vector3(-0.28, -0.05, 1.0).normalized(), 15, 18.0, Color("#FFE288"))
	gameplay_sys.spawn_enemy_projectile("enemy_venom", p_spider + Vector3(0.28, 0.58, 0.72), Vector3(0.3, 0.12, 1.0).normalized(), 12, 14.0, Color("#76F05A"))
	gameplay_sys._tick_projectiles_and_shells(0.04)
	_tour_cam.position = stage_base + Vector3(0.05, 1.75, 5.1)
	_tour_cam.look_at(stage_base + Vector3(0.05, 1.05, 0.4), Vector3.UP)
	chunk_manager.force_cull_now(_tour_cam)
	await _snap_current("p2_02_spider_zombie_skeleton_combat")

	# Also test Skulker & Screecher sound-reactive firing via automated tick!
	(rec_skulker["root"] as Node3D).visible = true
	(rec_screecher["root"] as Node3D).visible = true
	enemies.on_sound_event(hero.position, 22.0)
	rec_skulker["atk_state"] = "cast"; rec_skulker["atk_u"] = 0.48; rec_skulker["atk_hit_done"] = false
	rec_screecher["atk_state"] = "screech"; rec_screecher["atk_u"] = 0.36; rec_screecher["atk_hit_done"] = false
	enemies.showcase_freeze = false
	for _df2 in range(14):
		enemies._process(0.03)
	enemies.showcase_freeze = true

	print("PHASE2_QA_RESULT: wall_ok=%d day_nocturnal=%d bolt=%d plasma=%d sonic=%d venom=%d melee=%d" % [
		wall_set_ok, day_nocturnal, int(proj_counts["bolt"]), int(proj_counts["plasma"]), int(proj_counts["sonic"]), int(proj_counts["venom"]), int(proj_counts["melee"])
	])
	chunk_manager.scheduler.shutdown()
	get_tree().quit(0)

func _run_phase3_qa() -> void:
	DirAccess.make_dir_recursive_absolute(_capture_dir)
	var c := LavaCitadelGenerator.SPAWN_CITADEL_CENTER
	var citadel_pos := Vector3(float(c.x) + 0.5, float(LavaCitadelGenerator.FLOOR_Y + 1), float(c.z) + 0.5)
	_qa_manual_streaming = true
	chunk_manager.flush_all_pending_sync(citadel_pos, 3)
	day_night.paused = true
	day_night.set_hour(13.0)
	_enter_gameplay()
	enemies.showcase_freeze = true

	# Populate guaranteed Deep Lava Demogu Citadel (Minecart Track + Curated Mobs + Chests + Pots + Lights!)
	var bp := gameplay_sys.populate_spawn_citadel()
	var biome_str := chunk_manager.get_biome_name_at(citadel_pos)

	# Count real ORE_DEMOGU & LAVA voxels stamped inside the Citadel volume!
	var ore_demogu_cnt := 0
	var lava_cnt := 0
	for wy in range(5, 19):
		for wz in range(c.z - 25, c.z + 26, 2):
			for wx in range(c.x - 25, c.x + 26, 2):
				var vid := chunk_manager.get_voxel_world(wx, wy, wz)
				if vid == VoxelIds.ORE_DEMOGU:
					ore_demogu_cnt += 1
				elif vid == VoxelIds.LAVA:
					lava_cnt += 1

	# 1. DEEP LAVA DEMOGU CITADEL — Grand Lava Viaduct, Ruins, Embedded Demogu Ore Veins, Rails & Mobs!
	hero.set_physics_process(false); hero.visible = false; hud.visible = false
	_tour_cam = Camera3D.new()
	_tour_cam.fov = 58.0; _tour_cam.near = 0.12; _tour_cam.far = 180.0; _tour_cam.cull_mask = 1
	world_root.add_child(_tour_cam)
	_tour_cam.make_current()
	_tour_cam.position = citadel_pos + Vector3(3.8, 4.4, 15.8)
	_tour_cam.look_at(citadel_pos + Vector3(-2.0, 1.4, -4.0), Vector3.UP)
	chunk_manager.force_cull_now(_tour_cam)
	await _snap_current("p3_01_lava_citadel_halls_and_veins")

	# 2. 3D TERRARIA MINECART RIDING ACROSS THE LAVA CITADEL VIADUCT (with Demogu Shotgun!)
	_tour_cam.queue_free(); _tour_cam = null
	hero.visible = true; hero.set_physics_process(true); hud.visible = true
	hero.camera.make_current()
	game_data.hotbar[0] = {"id": "shotgun_demogu", "qty": 1}
	game_data.selected_hotbar = 0
	hero.set_equipped_mesh("shotgun_demogu")
	hud.refresh_hotbar()

	# Mount the Citadel Viaduct Minecart (cart idx 1), position right on the bridge & drive forward!
	var cart_idx := 1 if minecart_sys._carts.size() > 1 else 0
	var c_dict: Dictionary = minecart_sys._carts[cart_idx]
	c_dict["dist"] = 43.0
	minecart_sys.mount_cart(cart_idx)
	var start_cp := (c_dict["root"] as Node3D).global_position
	c_dict["speed"] = 7.8
	for _mf in range(26):
		minecart_sys._advance_cart(c_dict, 0.032, 0.8)
		minecart_sys._sync_hero_to_cart(c_dict, 0.032)
		hero._physics_process(0.032)
	var cart_moved := (c_dict["root"] as Node3D).global_position.distance_to(start_cp)
	# Frame an exciting 3/4 3rd-person action angle showing hero seated inside riveted cart + rails + lava moat!
	hero.set_first_person(false)
	hero.cam_yaw = hero._facing_yaw - 0.52
	hero.cam_pitch = -0.22
	hero.cam_distance = 4.6
	hero._update_camera_transform()
	chunk_manager.force_cull_now(hero.camera)
	_refresh_hud()
	await _snap_current("p3_02_minecart_ride_3d")
	minecart_sys.dismount_cart()

	# 3. INNER SANCTUM: ANIMATED HINGED CITADEL REWARD CHEST + LOOT FOUNTAIN + BREAKABLE DEMOGU POTS!
	hero.set_physics_process(false); hero.visible = false; hud.visible = false
	_tour_cam = Camera3D.new()
	_tour_cam.fov = 52.0; _tour_cam.near = 0.12; _tour_cam.far = 160.0; _tour_cam.cull_mask = 1
	world_root.add_child(_tour_cam)
	_tour_cam.make_current()

	var sanctum_c := citadel_pos + Vector3(0.0, 2.0, -20.5)
	# Open the West Inner Sanctum Citadel Chest live so its hinged lid swings open & spills Demogu loot!
	var chest_opened := false
	var target_pot_idx := -1
	for pi in range(gameplay_sys._placed_props.size()):
		var pr: Dictionary = gameplay_sys._placed_props[pi]
		var pk := String(pr.get("kind", ""))
		var pp: Vector3 = pr["pos"] as Vector3
		if pk == "citadel_chest" and pp.distance_to(sanctum_c + Vector3(-3.0, 0.0, -0.5)) < 2.2 and not chest_opened:
			gameplay_sys.open_reward_chest(pr)
			chest_opened = true
		elif pk == "demogu_pot" and pp.distance_to(sanctum_c + Vector3(5.2, 0.0, -0.9)) < 2.2:
			target_pot_idx = pi
	# Shatter the right Sanctum Demogu Pot live while leaving the left Sanctum Demogu Pot intact for contrast!
	var pot_shattered := false
	if target_pot_idx >= 0:
		gameplay_sys._shatter_pot(target_pot_idx)
		pot_shattered = true
	# Tick chest lid spring animation + loot drop landing physics onto the Citadel Sanctum dais!
	for _cf3 in range(28):
		gameplay_sys._process(0.032)

	_tour_cam.position = sanctum_c + Vector3(-0.2, 2.35, 6.2)
	_tour_cam.look_at(sanctum_c + Vector3(0.0, 0.85, -0.6), Vector3.UP)
	chunk_manager.force_cull_now(_tour_cam)
	await _snap_current("p3_03_pots_and_citadel_chest")

	print("PHASE3_QA_RESULT: ore_demogu=%d lava=%d biome=%s cart_moved=%.2f pot_shattered=%s chest_opened=%s" % [
		ore_demogu_cnt, lava_cnt, biome_str, cart_moved, str(pot_shattered), str(chest_opened)
	])
	chunk_manager.scheduler.shutdown()
	get_tree().quit(0)

func _run_v23_overhaul_qa() -> void:
	DirAccess.make_dir_recursive_absolute(_capture_dir)
	_qa_manual_streaming = true
	menu_ui.visible = false
	inventory_ui.visible = false
	hud.visible = false
	hero.controls_locked = false
	day_night.paused = true
	day_night.set_hour(10.8)

	var sx := WorldMath.PLAYER_SPAWN_XZ.x
	var sz := WorldMath.PLAYER_SPAWN_XZ.y
	hero.position = Vector3(sx, 36.0, sz)
	chunk_manager.flush_all_pending_sync(hero.position, ChunkManager.HORIZ_RADIUS)
	var sy0 := chunk_manager.sample_height_fast(sx, sz)
	hero.position = Vector3(sx, sy0, sz)
	dynamic_grass.update_center(hero.global_position, hero.camera, true)
	enemies.showcase_freeze = true

	# Measure real mobile (shadows OFF) vs desktop (shadows ON) draw calls right at spawn!
	hero.set_first_person(true)
	hero.cam_yaw = 0.0
	hero.cam_pitch = -0.10
	hero._update_camera_transform()
	chunk_manager.force_cull_now(hero.camera)
	chunk_manager.set_shadows_enabled(true)
	for _df in range(6):
		await get_tree().process_frame
	var dc_desktop := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var tris_desktop := int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	chunk_manager.set_shadows_enabled(false)
	for _mf in range(6):
		await get_tree().process_frame
	var dc_mobile := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var tris_mobile := int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	chunk_manager.set_shadows_enabled(true)

	# =========================================================================
	# SHOT 1: PRO HYTALE 3D STATIONS + ALL 7 GEMINI-TEXTURED BLOCKS CLOSE-UP!
	# =========================================================================
	var base_p := Vector3(sx, sy0, sz - 4.0)
	# Clear tall grass cleanly in our showcase area
	if dynamic_grass != null:
		dynamic_grass.add_clearing(base_p, 6.0)
	# Flatten a neat 9x5 stone-free meadow display strip
	var bx0 := floori(base_p.x)
	var bz0 := floori(base_p.z)
	var by0 := floori(sy0)
	# Build a clean architectural display wall of ALL 7 Gemini-textured blocks behind the stations!
	var blocks_7 := [
		VoxelIds.ORE_DEMOGU, VoxelIds.DEMOGU_BRICK, VoxelIds.DEMOGU_WALL,
		VoxelIds.MAGMA_STONE, VoxelIds.CITADEL_PILLAR, VoxelIds.COBBLESTONE_BRICK, VoxelIds.OAK_PLANKS
	]
	for bi in range(blocks_7.size()):
		var wx := bx0 - 3 + bi
		var wz := bz0 - 3
		for dy in range(3):
			chunk_manager.set_voxel_world(wx, by0 + dy, wz, blocks_7[bi])
		chunk_manager.set_voxel_world(wx, by0 - 1, wz, VoxelIds.COBBLESTONE_BRICK)

	# Spawn our newly rebuilt Hytale 3D Stations cleanly in front of the Gemini block wall!
	var furn_p := Vector3(float(bx0) - 2.3, float(by0), float(bz0) - 0.6)
	var anv_p  := Vector3(float(bx0) - 0.1, float(by0), float(bz0) - 0.6)
	var alch_p := Vector3(float(bx0) + 2.2, float(by0), float(bz0) - 0.6)
	gameplay_sys.spawn_station_prop("furnace", furn_p)
	gameplay_sys.spawn_station_prop("anvil", anv_p)
	gameplay_sys.spawn_station_prop("alchemy_table", alch_p)
	gameplay_sys.spawn_demogu_torch_prop(Vector3(float(bx0) - 3.6, float(by0), float(bz0) - 0.4))
	gameplay_sys.spawn_pot_prop("clay_pot", Vector3(float(bx0) + 3.5, float(by0), float(bz0) - 0.1))
	gameplay_sys.spawn_pot_prop("demogu_pot", Vector3(float(bx0) + 3.6, float(by0), float(bz0) - 1.1))
	# Tick furnace flames & smoke so they are roaring in the capture!
	for _ft in range(20):
		gameplay_sys._process(0.032)

	# Move ambient Seelie & mobs away from the station showcase & hide crosshair wireframe!
	hero.controls_locked = true
	if gameplay_sys._sel_box != null:
		gameplay_sys._sel_box.visible = false
	if enemies != null:
		for e in enemies.enemies:
			var r: Node3D = e.get("root") as Node3D
			if r != null and r.position.distance_to(base_p) < 12.0:
				r.position += Vector3(24.0, 0.0, 24.0)

	hero.visible = false
	_tour_cam = Camera3D.new()
	_tour_cam.fov = 50.0; _tour_cam.near = 0.12; _tour_cam.far = 160.0; _tour_cam.cull_mask = 1
	world_root.add_child(_tour_cam)
	_tour_cam.make_current()
	_tour_cam.position = Vector3(float(bx0) + 0.55, float(by0) + 2.45, float(bz0) + 5.15)
	_tour_cam.look_at(Vector3(float(bx0) + 0.30, float(by0) + 0.98, float(bz0) - 1.0), Vector3.UP)
	chunk_manager.force_cull_now(_tour_cam)
	await _snap_current("v23_01_hytale_stations_and_pro_blocks")

	# =========================================================================
	# SHOT 2: HYTALE V2 VALLEY VISTA (CRYSTAL TURQUOISE RIVER + CLIFFS + 3D ITEM DROPS!)
	# =========================================================================
	var bank_x := sx + 1.0
	var bank_z := 44.5
	var bank_y := chunk_manager.sample_height_fast(bank_x, bank_z)
	if dynamic_grass != null:
		dynamic_grass.add_clearing(Vector3(bank_x, bank_y, bank_z - 1.5), 5.0)
	# Spawn 6 varied 3D textured drops right along the golden riverbank overlooking the river!
	var drop_showcase := ["cooked_steak", "potion_hp", "demogu_shard", "gold_coin", "apple", "sword_iron"]
	for di in range(drop_showcase.size()):
		var dx := bank_x - 2.0 + float(di) * 0.80
		var dz := bank_z - 2.6 - (0.35 if (di % 2) == 1 else 0.0)
		var dy := chunk_manager.sample_height_fast(dx, dz)
		gameplay_sys.spawn_ground_drop(Vector3(dx, dy + 0.05, dz), drop_showcase[di], 1)
		var gd_last: Dictionary = gameplay_sys._ground_drops[gameplay_sys._ground_drops.size() - 1]
		gd_last["vel"] = Vector3.ZERO
		gd_last["grounded"] = true
		gd_last["ground_y"] = dy
		(gd_last["node"] as Node3D).position = Vector3(dx, dy + 0.34, dz)
	for _dt in range(8):
		gameplay_sys._process(0.032)

	# Place vista camera cleanly above the southern meadow bank framing foreground drops -> river -> limestone cliffs!
	var cam2_y := maxf(bank_y, chunk_manager.sample_height_fast(bank_x + 0.4, bank_z + 2.2)) + 2.85
	_tour_cam.position = Vector3(bank_x + 0.4, cam2_y, bank_z + 2.2)
	_tour_cam.look_at(Vector3(bank_x - 0.6, 33.4, 33.0), Vector3.UP)
	chunk_manager.force_cull_now(_tour_cam)
	dynamic_grass.update_center(_tour_cam.position, _tour_cam, true)
	await _snap_current("v23_02_hytale_v2_river_and_drops")

	# Programmatic Crystal Water Swimming & Shore-Vault Check right inside unobstructed valley river!
	hero.controls_locked = false
	hero.visible = true
	_tour_cam.queue_free()
	_tour_cam = null
	var river_x := sx
	var river_z := 36.5
	hero.position = Vector3(river_x, 31.1, river_z)
	hero.velocity = Vector3.ZERO
	hero.set_first_person(true)
	hero.camera.make_current()
	var saw_swim := false
	for _sw in range(15):
		hero._physics_process(0.032)
		if hero._last_state == "swim":
			saw_swim = true
	hero.request_jump()
	hero._physics_process(0.032)
	var shore_vault_vy := hero.velocity.y

	# =========================================================================
	# SHOT 3: TRUE HORIZONTAL HYTALE SWORD SWING + SYNCED HIT + SURVIVAL HUD!
	# =========================================================================
	hud.visible = true
	hero.position = Vector3(sx - 1.5, sy0, sz + 1.5)
	hero.velocity = Vector3.ZERO
	hero.cam_yaw = 0.0
	hero.cam_pitch = -0.06
	hero.hunger = 68.0
	game_data.hotbar[0] = {"id": "sword_demogu", "qty": 1}
	game_data.hotbar[5] = {"id": "cooked_steak", "qty": 4}
	game_data.selected_hotbar = 0
	hero.set_equipped_mesh("sword_demogu")
	hud.refresh_hotbar()
	# Place a target mob cleanly in front of hero to verify synced mid-swing melee hit!
	var mob_hit_ok := false
	if enemies != null and not enemies.enemies.is_empty():
		var target_e: Dictionary = enemies.enemies[0]
		var tr: Node3D = target_e.get("root") as Node3D
		if tr != null:
			tr.visible = true
			tr.position = hero.position + Vector3(0.0, 0.0, -2.35)
			var eid := tr.get_instance_id()
			hero.request_attack(false)
			# Verify hit has NOT fired yet on frame 0!
			var early_hp_set := gameplay_sys._mob_hp.has(eid)
			# Advance swing straight into mid-cleave impact (u ~= 0.36)!
			for _sf in range(7):
				hero._physics_process(0.018)
				gameplay_sys._process(0.018)
			mob_hit_ok = (not early_hp_set) and gameplay_sys._mob_hp.has(eid)
	# Hold the horizontal mid-cleave swing frame cleanly during llvmpipe frame capture!
	hero.qa_freeze_swing = true
	hero.fp_swing_kind = 1
	hero.fp_swing_dur = 0.34
	hero.fp_swing_t = 0.34 * (1.0 - 0.36)
	hero._update_fp_viewmodel(0.016, 0.0, "idle")
	_refresh_hud()
	hero.vitals_changed.emit(hero.hp, hero.max_hp, hero.stamina, hero.max_stamina)
	hero.hunger_changed.emit(hero.hunger, hero.max_hunger)
	chunk_manager.force_cull_now(hero.camera)
	await _snap_current("v23_03_sword_swing_and_survival")
	# Measure mobile HUD-ON draw calls (shadows OFF) right in this heavy combat+stations scene!
	chunk_manager.set_shadows_enabled(false)
	for _mh in range(4):
		await get_tree().process_frame
	var dc_mobile_combat := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var tris_mobile_combat := int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	chunk_manager.set_shadows_enabled(true)
	hero.qa_freeze_swing = false

	# Programmatic Survival Eat + Campfire Death/Respawn Check!
	var h_before := hero.hunger
	game_data.selected_hotbar = 5
	hero.set_equipped_mesh("cooked_steak")
	gameplay_sys._on_use_or_place(hero.position + Vector3(0, 1.5, 0), Vector3.FORWARD)
	var hunger_eat_ok := hero.hunger > h_before + 15.0
	var cf_pos := Vector3(sx + 4.0, sy0, sz + 2.0)
	hero.set_campfire_respawn(cf_pos)
	hero.hp = 5.0
	hero._invuln_t = 0.0
	hero.take_damage(20, "Zumbi")
	var death_ok := hero.is_dead
	hero.respawn_at_checkpoint()
	var respawn_ok := (not hero.is_dead) and hero.hp >= hero.max_hp and hero.position.distance_to(cf_pos) < 2.2

	# =========================================================================
	# SHOTS 4 & 5: RE-TEXTURED DEEP LAVA CITADEL, SELECTIVE DEMOGU GLOW, MINECART & LOOT DROPS!
	# =========================================================================
	var c := LavaCitadelGenerator.SPAWN_CITADEL_CENTER
	var citadel_pos := Vector3(float(c.x), float(LavaCitadelGenerator.FLOOR_Y + 1), float(c.z))
	hero.position = citadel_pos + Vector3(0.0, 0.0, 18.0)
	chunk_manager.flush_all_pending_sync(citadel_pos, 3)
	gameplay_sys.populate_spawn_citadel()

	# Shot 4: Textured Minecart on Lava Viaduct surrounded by Gemini Demogu Ore & Bricks!
	hud.visible = false
	var cart_idx := 1 if minecart_sys._carts.size() > 1 else 0
	var c_dict: Dictionary = minecart_sys._carts[cart_idx]
	c_dict["dist"] = 46.0
	minecart_sys.mount_cart(cart_idx)
	c_dict["speed"] = 7.2
	for _mf2 in range(12):
		minecart_sys._advance_cart(c_dict, 0.032, 0.8)
		minecart_sys._sync_hero_to_cart(c_dict, 0.032)
		hero._physics_process(0.032)
	hero.set_first_person(false)
	hero.cam_yaw = hero._facing_yaw - 0.56
	hero.cam_pitch = -0.20
	hero.cam_distance = 4.8
	hero._update_camera_transform()
	chunk_manager.force_cull_now(hero.camera)
	await _snap_current("v23_04_pro_citadel_and_minecart")
	minecart_sys.dismount_cart()

	# Shot 5: Inner Sanctum with Pro Demogu Chest open spilling 3D ItemIcon drops + Terracotta/Demogu Pots!
	hero.visible = false
	_tour_cam = Camera3D.new()
	_tour_cam.fov = 52.0; _tour_cam.near = 0.12; _tour_cam.far = 160.0; _tour_cam.cull_mask = 1
	world_root.add_child(_tour_cam)
	_tour_cam.make_current()
	var sanctum_c := citadel_pos + Vector3(0.0, 2.0, -20.5)
	for pi in range(gameplay_sys._placed_props.size()):
		var pr: Dictionary = gameplay_sys._placed_props[pi]
		var pk := String(pr.get("kind", ""))
		var pp: Vector3 = pr["pos"] as Vector3
		if pk == "citadel_chest" and pp.distance_to(sanctum_c + Vector3(-3.0, 0.0, -0.5)) < 2.2:
			gameplay_sys.open_reward_chest(pr)
			break
	for _cf4 in range(32):
		gameplay_sys._process(0.032)
	_tour_cam.position = sanctum_c + Vector3(-0.4, 2.35, 5.8)
	_tour_cam.look_at(sanctum_c + Vector3(-0.6, 0.85, -0.6), Vector3.UP)
	chunk_manager.force_cull_now(_tour_cam)
	await _snap_current("v23_05_pro_sanctum_chests_drops")

	print("V23_OVERHAUL_QA_RESULT: dc_desktop=%d tris_desktop=%d dc_mobile=%d tris_mobile=%d dc_mobile_combat=%d tris_mobile_combat=%d swim=%s vault_vy=%.2f synced_sword_hit=%s hunger_eat=%s death_respawn=%s" % [
		dc_desktop, tris_desktop, dc_mobile, tris_mobile, dc_mobile_combat, tris_mobile_combat, str(saw_swim), shore_vault_vy, str(mob_hit_ok), str(hunger_eat_ok), str(death_ok and respawn_ok)
	])
	chunk_manager.scheduler.shutdown()
	get_tree().quit(0)

func _run_v24_hud_and_biome_qa() -> void:
	DirAccess.make_dir_recursive_absolute(_capture_dir)
	_qa_manual_streaming = true
	day_night.paused = true
	day_night.set_hour(10.6)

	# 1) Start fresh Survival ("Aventura") world & verify 0 starter items + 0 free spawn workbench!
	_on_play_world({"id": "w_qa_surv_v24", "name": "QA Survival", "seed": WorldSeed.DEFAULT_SEED, "mode": "Aventura", "zone": "Zona 1 - Prado Esmeralda"})
	var starter_items := 0
	for s in game_data.hotbar:
		if s != null: starter_items += 1
	for s in game_data.backpack:
		if s != null: starter_items += 1
	var free_workbenches := gameplay_sys._workbench_props.size()

	chunk_manager.flush_all_pending_sync(hero.position, ChunkManager.HORIZ_RADIUS)
	hero.position.y = chunk_manager.sample_height_fast(hero.position.x, hero.position.z)
	hero.velocity = Vector3.ZERO
	hero.cam_yaw = -0.10
	hero.cam_pitch = -0.06
	hero.set_first_person(true)
	hero._update_camera_transform()
	dynamic_grass.update_center(hero.global_position, hero.camera, true)
	enemies.showcase_freeze = true
	chunk_manager.force_cull_now(hero.camera)
	_refresh_hud()
	for _w in range(5):
		await get_tree().process_frame

	# Shot 1: Brand-new Mobile-First HUD + Empty-Handed Survival Start (Zero Citadel Banner!)
	await _snap_current("v24_01_empty_survival_hud")

	# 2) TRUE SIMULTANEOUS 3-FINGER MULTI-TOUCH TEST (scaled to real OS window pixels!):
	#    Finger 0 holds Joystick at 100% full SPRINT -> Finger 1 taps Jump -> Finger 2 drags Camera!
	var orig_p := hero.position
	var orig_yaw := hero.cam_yaw
	var vp_sz := get_viewport().get_visible_rect().size
	var win_sz := Vector2(DisplayServer.window_get_size())
	var to_win := Vector2(win_sz.x / maxf(vp_sz.x, 1.0), win_sz.y / maxf(vp_sz.y, 1.0))
	var joy_start := Vector2(98.0, vp_sz.y - 98.0) * to_win
	var joy_sprint := Vector2(98.0, vp_sz.y - 178.0) * to_win # pushed straight up -> 100% sprint!
	var t0_dn := InputEventScreenTouch.new(); t0_dn.index = 0; t0_dn.pressed = true; t0_dn.position = joy_start
	Input.parse_input_event(t0_dn)
	var t0_dr := InputEventScreenDrag.new(); t0_dr.index = 0; t0_dr.position = joy_sprint; t0_dr.relative = joy_sprint - joy_start
	Input.parse_input_event(t0_dr)
	for _f1 in range(8):
		await get_tree().physics_frame
	var joy_len_sprint := hero.move_input.length()
	var sprinting_before_jump := hero._last_state == "sprint" or Vector2(hero.velocity.x, hero.velocity.z).length() > 5.2

	# WHILE FINGER 0 IS STILL HELD DOWN SPRINTING, FINGER 1 PRESSES JUMP & FINGER 2 TURNS CAMERA!
	var jump_pt := hud.get_action_pad_center("jump") * to_win
	var t1_dn := InputEventScreenTouch.new(); t1_dn.index = 1; t1_dn.pressed = true; t1_dn.position = jump_pt
	Input.parse_input_event(t1_dn)
	var cam_p0 := Vector2(vp_sz.x * 0.56, vp_sz.y * 0.42) * to_win
	var cam_p1 := (Vector2(vp_sz.x * 0.56 + 110.0, vp_sz.y * 0.42)) * to_win
	var t2_dn := InputEventScreenTouch.new(); t2_dn.index = 2; t2_dn.pressed = true; t2_dn.position = cam_p0
	Input.parse_input_event(t2_dn)
	var t2_dr := InputEventScreenDrag.new(); t2_dr.index = 2; t2_dr.position = cam_p1; t2_dr.relative = cam_p1 - cam_p0
	Input.parse_input_event(t2_dr)

	var peak_vy := 0.0
	var peak_dy := 0.0
	for _f2 in range(14):
		await get_tree().physics_frame
		peak_vy = maxf(peak_vy, hero.velocity.y)
		peak_dy = maxf(peak_dy, hero.position.y - orig_p.y)

	var moved_dist := Vector2(hero.position.x - orig_p.x, hero.position.z - orig_p.z).length()
	var yaw_delta := absf(hero.cam_yaw - orig_yaw)
	var jump_while_sprint := sprinting_before_jump and peak_vy > 6.5 and peak_dy > 0.45

	# Release all 3 simultaneous fingers cleanly
	for rel in [[0, joy_sprint], [1, jump_pt], [2, t2_dr.position]]:
		var tu := InputEventScreenTouch.new(); tu.index = int(rel[0]); tu.pressed = false; tu.position = rel[1] as Vector2
		Input.parse_input_event(tu)
	hero.position = orig_p; hero.velocity = Vector3.ZERO; hero.move_input = Vector2.ZERO

	# Shot 2: Clean Survival 2D World Map Modal (Zero Citadel spoiler, new Whittaker continents!)
	world_map.refresh_map(chunk_manager.ctx, Vector2(hero.position.x, hero.position.z))
	world_map.toggle_map()
	await _snap_current("v24_02_survival_world_map")
	world_map.toggle_map()

	# Shot 3: Live 3D Zona 2 Desert Canyon with new HUD!
	var dest_des := chunk_manager.find_biome_teleport_pos(BiomeDef.ZONE2_DESERT, Vector2(hero.position.x, hero.position.z))
	hero.position = dest_des
	chunk_manager.flush_all_pending_sync(dest_des, 3)
	hero.position.y = chunk_manager.sample_height_fast(dest_des.x, dest_des.z)
	hero.cam_yaw = 0.25; hero.cam_pitch = -0.08
	hero._update_camera_transform()
	dynamic_grass.update_center(hero.global_position, hero.camera, true)
	chunk_manager.force_cull_now(hero.camera)
	_refresh_hud()
	await _snap_current("v24_03_desert_canyon_hud")

	# Shot 4: Live 3D Zona 3 Frozen Tundra Peaks with new HUD!
	var dest_tun := chunk_manager.find_biome_teleport_pos(BiomeDef.ZONE3_TUNDRA, Vector2(orig_p.x, orig_p.z))
	hero.position = dest_tun
	chunk_manager.flush_all_pending_sync(dest_tun, 3)
	hero.position.y = chunk_manager.sample_height_fast(dest_tun.x, dest_tun.z)
	hero.cam_yaw = -0.30; hero.cam_pitch = -0.08
	hero._update_camera_transform()
	dynamic_grass.update_center(hero.global_position, hero.camera, true)
	chunk_manager.force_cull_now(hero.camera)
	_refresh_hud()
	await _snap_current("v24_04_tundra_peaks_hud")

	print("V24_QA_RESULT: starter_items=%d free_wb=%d joy_sprint=%.2f sprinting=%s peak_vy=%.2f peak_dy=%.2f moved_dist=%.2f yaw_delta=%.2f jump_while_sprint=%s" % [
		starter_items, free_workbenches, joy_len_sprint, str(sprinting_before_jump), peak_vy, peak_dy, moved_dist, yaw_delta, str(jump_while_sprint)
	])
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
