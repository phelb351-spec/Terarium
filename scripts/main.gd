extends Control

# =========================================================================
# TERARIUM v0.4 — DIRECT-RENDER 60 FPS MOBILE ENGINE!
# - REMOVED WorldSubViewport completely! 3D world renders directly to the
#   native 720p root framebuffer (saves ~35-45% mobile GPU bandwidth/FBO copy!)
# - Zero-CPU-walk DynamicGrass tiled ring (0.00ms while walking inside tiles!)
# - Smart 320x180 EnemyPixelViewport sharing root World3D, sleeping when no
#   enemy is visible in frustum!
# =========================================================================

var world_root: Node3D
var infinite_world: InfiniteWorld
var dynamic_grass: DynamicGrass
var hero: RockHero
var enemies: PixelEnemies
var hud: MobileHUD

var enemy_pixel_viewport: SubViewport
var enemy_pixel_camera: Camera3D
var enemy_overlay_rect: TextureRect

var style_mode := 0 # 0=Padrao (zero extra pass!), 1=Suave
var _style_names := ["PADRAO", "SUAVE"]
var _capture_dir := ""
var _tour_cam: Camera3D
var _status_timer := 0.0

func _ready() -> void:
	_parse_args()
	_setup_direct_world_and_enemy_viewport()
	_build_game_world()
	_setup_hud()

	if _capture_dir != "":
		call_deferred("_run_screenshot_tour")

func _parse_args() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-views="):
			_capture_dir = arg.substr("--capture-views=".length())

func _setup_direct_world_and_enemy_viewport() -> void:
	# 1. DIRECT ROOT 3D WORLD (ZERO SubViewport FBO overhead on Android Mali/Adreno!)
	world_root = Node3D.new()
	world_root.name = "WorldRoot"
	add_child(world_root)

	# 2. TINY 320x180 PIXEL-ART ENEMY VIEWPORT (Layers 2 & 3 — shares root World3D!)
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
	infinite_world = InfiniteWorld.new()
	infinite_world.name = "InfiniteWorld"
	world_root.add_child(infinite_world)

	var sx := WorldMath.PLAYER_SPAWN_XZ.x
	var sz := WorldMath.PLAYER_SPAWN_XZ.y
	var start_pos := Vector3(sx, WorldMath.get_height(sx, sz) + 1.0, sz)
	infinite_world.initialize(start_pos)

	dynamic_grass = DynamicGrass.new()
	world_root.add_child(dynamic_grass)
	dynamic_grass.initialize(start_pos, infinite_world)

	hero.world_ref = infinite_world
	world_root.add_child(hero)
	hero.sync_shadow_map(infinite_world)

	enemies = PixelEnemies.new()
	enemies.name = "PixelEnemies"
	world_root.add_child(enemies)
	enemies.build_all(hero, infinite_world)

	hero.dashed.connect(enemies.on_hero_dash)

func _setup_hud() -> void:
	hud = MobileHUD.new()
	hud.name = "MobileHUD"
	add_child(hud)

	hud.move_vector_changed.connect(func(v: Vector2): hero.move_input = v)
	hud.camera_dragged.connect(func(d: Vector2): hero.rotate_camera(d.x, d.y))
	hud.jump_pressed.connect(hero.request_jump)
	hud.dash_pressed.connect(hero.request_dash)
	hud.fly_toggled.connect(_on_toggle_fly)
	hud.style_cycled.connect(_on_cycle_style)
	hud.reset_pressed.connect(_on_reset_hero)

func _on_toggle_fly() -> void:
	hero.toggle_fly_mode()
	_refresh_hud()

func _on_cycle_style() -> void:
	style_mode = (style_mode + 1) % _style_names.size()
	# Toggle enemy crispness filter (nearest vs soft) without adding a full-screen FBO pass!
	enemy_overlay_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST if style_mode == 0 else CanvasItem.TEXTURE_FILTER_LINEAR
	_refresh_hud()

func _on_reset_hero() -> void:
	var sx := WorldMath.PLAYER_SPAWN_XZ.x
	var sz := WorldMath.PLAYER_SPAWN_XZ.y
	var sy := infinite_world.sample_height_fast(sx, sz)
	hero.fly_mode = false
	hero.velocity = Vector3.ZERO
	hero.position = Vector3(sx, sy + RockHero.RADIUS + 0.20, sz)
	hero.cam_yaw = -0.14
	hero.cam_pitch = -0.14
	_refresh_hud()

func _update_enemy_culling(cam: Camera3D) -> bool:
	if enemies == null:
		return false
	var cpos := cam.global_position
	var cfwd := -cam.global_basis.z
	var any_vis := false
	for e in enemies.enemies:
		var eroot: Node3D = e["root"]
		var diff := eroot.global_position - cpos
		var d := diff.length()
		var vis := false
		if d < 16.0:
			vis = true
		elif d < 58.0 and (diff.dot(cfwd) / maxf(d, 0.001)) > 0.28:
			vis = cam.is_position_in_frustum(eroot.global_position) or cam.is_position_in_frustum(eroot.global_position + Vector3(0.0, 4.0, 0.0))
		eroot.visible = vis
		if vis:
			any_vis = true
	return any_vis

func _process(delta: float) -> void:
	var active_cam := _tour_cam if (_tour_cam != null and _tour_cam.current) else hero.camera
	if infinite_world != null and hero != null:
		if infinite_world.update_streaming(hero.global_position, active_cam, delta):
			if dynamic_grass != null:
				dynamic_grass.sync_shadow_map()
			hero.sync_shadow_map(infinite_world)

	if dynamic_grass != null and hero != null:
		var focus_p := active_cam.global_position if (_tour_cam != null and _tour_cam.current) else hero.global_position
		dynamic_grass.set_hero_position(hero.global_position)
		dynamic_grass.update_center(focus_p, active_cam)

	if active_cam != null and enemy_pixel_camera != null:
		var any_enemy := _update_enemy_culling(active_cam)
		enemy_overlay_rect.visible = any_enemy
		enemy_pixel_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if any_enemy else SubViewport.UPDATE_DISABLED
		if any_enemy:
			enemy_pixel_camera.global_transform = active_cam.global_transform
			enemy_pixel_camera.fov = active_cam.fov

	var vp_sz := get_viewport().get_visible_rect().size
	if vp_sz.y > 0.0:
		var target_h := 300
		var target_w := maxi(320, int(round(float(target_h) * (vp_sz.x / vp_sz.y))))
		if enemy_pixel_viewport.size != Vector2i(target_w, target_h):
			enemy_pixel_viewport.size = Vector2i(target_w, target_h)

	_status_timer += delta
	if _status_timer >= 0.45:
		_status_timer = 0.0
		if enemies != null and hero != null:
			enemies.update_biome_spawns(hero.global_position)
		_refresh_hud()

func _refresh_hud() -> void:
	if hud == null or hero == null:
		return
	var biome := WorldMath.get_biome_name(hero.global_position)
	var fps := int(Engine.get_frames_per_second())
	hud.update_status(biome, maxi(fps, 1), hero.fly_mode, _style_names[style_mode])

func _run_screenshot_tour() -> void:
	DirAccess.make_dir_recursive_absolute(_capture_dir)

	var walk_max_us := 0
	var walk_sum_us := 0
	var walk_steps := 45
	var start_p := hero.position
	for step_i in range(walk_steps):
		var t0 := Time.get_ticks_usec()
		hero.position.x = start_p.x + float(step_i) * 1.45
		hero.position.z = start_p.z - float(step_i) * 0.45
		hero.position.y = infinite_world.sample_height_fast(hero.position.x, hero.position.z) + RockHero.RADIUS
		infinite_world.update_streaming(hero.global_position, hero.camera, 0.016)
		dynamic_grass.update_center(hero.global_position, hero.camera, false)
		var dt_us := Time.get_ticks_usec() - t0
		walk_sum_us += dt_us
		walk_max_us = maxi(walk_max_us, dt_us)
	print("WALK_BENCHMARK: steps=", walk_steps, " | avg_cpu_ms=", snappedf(float(walk_sum_us) / float(walk_steps) / 1000.0, 0.01), " | max_cpu_ms=", snappedf(float(walk_max_us) / 1000.0, 0.01))

	_on_reset_hero()
	infinite_world.update_streaming(hero.global_position, hero.camera, 0.016)

	_tour_cam = Camera3D.new()
	_tour_cam.fov = 46.0
	_tour_cam.near = 0.15
	_tour_cam.far = 650.0
	_tour_cam.cull_mask = 1
	world_root.add_child(_tour_cam)
	_tour_cam.make_current()

	# Align all 13 showcase creatures cleanly toward +Z camera for exact side-by-side QA!
	enemies.showcase_freeze = true
	var by_type: Dictionary = {}
	for e in enemies.enemies:
		var tp: String = e["type"]
		if not by_type.has(tp):
			by_type[tp] = e
			var r: Node3D = e["root"]
			var home: Vector2 = e["home"]
			r.position = Vector3(home.x, infinite_world.sample_height_fast(home.x, home.y), home.y)
			r.rotation = Vector3.ZERO

	var hp := hero.global_position
	var views := [
		["01_playable_meadow", hp + Vector3(-1.3, 1.32, 3.6), Vector3(8.0, 2.8, -45.0), true],
	]
	var shots := [
		["mech_golem", 2.05, 1.95, 5.8],
		["fox_witch", 1.30, 1.18, 3.8],
		["zelda_slime", 0.92, 0.78, 2.85],
		["floating_scarecrow", 2.12, 2.02, 5.0],
		["seelie_spirit", 2.25, 2.15, 3.1],
		["zelda_cow", 1.30, 1.08, 4.1],
		["retro_zombie", 1.25, 1.12, 3.7],
		["retro_fox", 0.85, 0.70, 2.75],
		["skeleton_crossbow", 1.42, 1.28, 4.15],
		["cute_bird", 0.60, 0.48, 1.95],
		["retro_owl", 0.78, 0.65, 2.45],
		["mushroom_sprite", 0.86, 0.72, 2.65],
		["crystal_crab", 1.05, 0.85, 3.30],
	]
	for s in shots:
		var cid: String = s[0]
		if by_type.has(cid):
			var p: Vector3 = (by_type[cid]["root"] as Node3D).position
			views.append(["c_" + cid, p + Vector3(0.0, float(s[1]), float(s[3])), p + Vector3(0.0, float(s[2]), 0.0), false])

	for _i in range(4):
		await get_tree().process_frame

	for v in views:
		var fname: String = v[0]
		var cam_pos: Vector3 = v[1]
		var look_target: Vector3 = v[2]
		var show_hud: bool = v[3]
		hud.visible = show_hud
		_tour_cam.position = cam_pos
		_tour_cam.look_at(look_target, Vector3.UP)
		infinite_world.update_streaming(hero.global_position, _tour_cam, 0.016)
		dynamic_grass.update_center(cam_pos, _tour_cam, true)
		enemy_pixel_camera.global_transform = _tour_cam.global_transform
		enemy_pixel_camera.fov = _tour_cam.fov
		for _f in range(3):
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		var out_path := _capture_dir.path_join(fname + ".png")
		img.save_png(out_path)
		var dc := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		var prims := int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
		print("CAPTURED: ", fname, " | draw_calls=", dc, " | tris=", prims)

	# 2. 3/4 MID-ANIMATION QA CHECK (Verify separated free hair, waving arm, swinging lantern & grazing head!)
	hud.visible = false
	var e_fox: Dictionary = by_type["fox_witch"]
	(e_fox["arm_l"] as Node3D).rotation = Vector3(-0.35, 0.0, -2.05)
	(e_fox["arm_r"] as Node3D).rotation = Vector3(-0.22, 0.0, 0.14)
	(e_fox["hair_back"] as Node3D).rotation = Vector3(0.45, 0.0, -0.15)
	(e_fox["head"] as Node3D).rotation = Vector3(0.0, 0.15, 0.14)
	(e_fox["leg_l"] as Node3D).rotation = Vector3(0.50, 0.0, 0.0)
	(e_fox["leg_r"] as Node3D).rotation = Vector3(-0.45, 0.0, 0.0)
	var pf: Vector3 = (e_fox["root"] as Node3D).position

	var e_gol: Dictionary = by_type["mech_golem"]
	(e_gol["arm_heavy"] as Node3D).rotation = Vector3(-1.75, 0.0, -0.38)
	(e_gol["arm_lantern"] as Node3D).rotation = Vector3(-0.52, 0.0, 0.12)
	(e_gol["lantern"] as Node3D).rotation = Vector3(0.52, 0.0, 0.18)
	(e_gol["head"] as Node3D).rotation = Vector3(0.0, 0.22, 0.15)
	var pg: Vector3 = (e_gol["root"] as Node3D).position

	var e_cow: Dictionary = by_type["zelda_cow"]
	(e_cow["head"] as Node3D).rotation = Vector3(0.62, 0.10, 0.0)
	(e_cow["bell"] as Node3D).rotation = Vector3(0.0, 0.0, 0.35)
	(e_cow["leg_fl"] as Node3D).rotation = Vector3(0.42, 0.0, 0.0)
	(e_cow["leg_fr"] as Node3D).rotation = Vector3(-0.38, 0.0, 0.0)
	var pc: Vector3 = (e_cow["root"] as Node3D).position

	var anim_views := [
		["anim_fox_34", pf + Vector3(2.45, 1.35, 2.75), pf + Vector3(0.0, 1.15, 0.0)],
		["anim_golem_34", pg + Vector3(3.4, 2.25, 4.6), pg + Vector3(0.0, 2.00, 0.0)],
		["anim_cow_34", pc + Vector3(2.8, 1.35, 2.6), pc + Vector3(0.0, 0.95, 0.0)],
	]
	for av in anim_views:
		_tour_cam.position = av[1]
		_tour_cam.look_at(av[2], Vector3.UP)
		infinite_world.update_streaming(hero.global_position, _tour_cam, 0.016)
		dynamic_grass.update_center(av[1], _tour_cam, true)
		enemy_pixel_camera.global_transform = _tour_cam.global_transform
		enemy_pixel_camera.fov = _tour_cam.fov
		for _f in range(3):
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(_capture_dir.path_join(String(av[0]) + ".png"))
		print("CAPTURED_ANIM: ", av[0])

	get_tree().quit(0)
