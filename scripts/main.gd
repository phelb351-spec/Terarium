extends Control

# =========================================================================
# TERARIUM v0.3 — 60 FPS MOBILE OPTIMIZED ENGINE
# - Frustum-culled InfiniteWorld (only draws chunks visible to camera!)
# - DynamicGrass 3D watercolor grass & wildflower ring (2 total draw calls!)
# - Capped 720p mobile render scale (saves 4x fillrate on 1440p/1080p phones!)
# - Zero-overhead default pass (no extra full-screen post-process copy!)
# - Smart EnemyPixelViewport sleep when no enemy is within 180m in front of camera
# =========================================================================

var world_vp_container: SubViewportContainer
var world_viewport: SubViewport
var world_root: Node3D
var infinite_world: InfiniteWorld
var dynamic_grass: DynamicGrass
var hero: RockHero
var enemies: PixelEnemies
var hud: MobileHUD
var post_material: ShaderMaterial

var enemy_pixel_viewport: SubViewport
var enemy_pixel_camera: Camera3D
var enemy_overlay_rect: TextureRect

var style_mode := 0 # 0=Padrao (zero extra pass!), 1=Pixel 3D, 2=Suave
var _style_names := ["PADRAO", "PIXEL 3D", "SUAVE"]
var _capture_dir := ""
var _tour_cam: Camera3D
var _status_timer := 0.0

func _ready() -> void:
	_parse_args()
	_setup_dual_viewports()
	_build_game_world()
	_setup_hud()

	if _capture_dir != "":
		call_deferred("_run_screenshot_tour")

func _parse_args() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-views="):
			_capture_dir = arg.substr("--capture-views=".length())

func _setup_dual_viewports() -> void:
	world_vp_container = SubViewportContainer.new()
	world_vp_container.name = "WorldViewportContainer"
	world_vp_container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	world_vp_container.stretch = true
	world_vp_container.stretch_shrink = 1
	world_vp_container.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	world_vp_container.mouse_filter = Control.MOUSE_FILTER_IGNORE

	post_material = ShaderMaterial.new()
	post_material.shader = load("res://shaders/hybrid_pixel_post.gdshader")
	post_material.set_shader_parameter("style_mode", 1)
	# Default mode = ZERO post-process overhead on mobile GPU!
	world_vp_container.material = null
	add_child(world_vp_container)

	world_viewport = SubViewport.new()
	world_viewport.name = "WorldSubViewport"
	world_viewport.handle_input_locally = false
	world_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	world_viewport.msaa_3d = Viewport.MSAA_DISABLED
	world_vp_container.add_child(world_viewport)

	world_root = Node3D.new()
	world_root.name = "WorldRoot"
	world_viewport.add_child(world_root)

	# 2. TRUE 320x180 PIXEL-ART ENEMY VIEWPORT (Layers 2 & 3 — shares World3D!)
	enemy_pixel_viewport = SubViewport.new()
	enemy_pixel_viewport.name = "EnemyPixelViewport"
	enemy_pixel_viewport.size = Vector2i(320, 180)
	enemy_pixel_viewport.transparent_bg = true
	enemy_pixel_viewport.handle_input_locally = false
	enemy_pixel_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	enemy_pixel_viewport.msaa_3d = Viewport.MSAA_DISABLED
	enemy_pixel_viewport.world_3d = world_viewport.find_world_3d()
	add_child(enemy_pixel_viewport)

	enemy_pixel_camera = Camera3D.new()
	enemy_pixel_camera.name = "EnemyPixelCamera"
	enemy_pixel_camera.cull_mask = 2 | 4
	enemy_pixel_camera.near = 0.15
	enemy_pixel_camera.far = 260.0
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
	dynamic_grass.initialize(start_pos)

	world_root.add_child(hero)

	enemies = PixelEnemies.new()
	enemies.name = "PixelEnemies"
	world_root.add_child(enemies)
	enemies.build_all(hero)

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
	style_mode = (style_mode + 1) % 3
	if style_mode == 1:
		world_vp_container.material = post_material
		post_material.set_shader_parameter("style_mode", 1)
	else:
		world_vp_container.material = null
	_refresh_hud()

func _on_reset_hero() -> void:
	var sx := WorldMath.PLAYER_SPAWN_XZ.x
	var sz := WorldMath.PLAYER_SPAWN_XZ.y
	var sy := WorldMath.get_height(sx, sz)
	hero.fly_mode = false
	hero.velocity = Vector3.ZERO
	hero.position = Vector3(sx, sy + RockHero.RADIUS + 0.25, sz)
	hero.cam_yaw = -0.14
	hero.cam_pitch = -0.14
	_refresh_hud()

func _update_mobile_render_scale() -> void:
	# Cap high-DPI Android phones (1080p/1440p) at crisp ~720p internal height => 2-4x faster GPU!
	var screen_h := get_viewport().get_visible_rect().size.y
	var desired_shrink := 1
	if OS.has_feature("android") or OS.has_feature("mobile"):
		if screen_h > 900.0:
			desired_shrink = 2
	if world_vp_container.stretch_shrink != desired_shrink:
		world_vp_container.stretch_shrink = desired_shrink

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
		elif d < 165.0 and (diff.dot(cfwd) / maxf(d, 0.001)) > 0.25:
			vis = cam.is_position_in_frustum(eroot.global_position) or cam.is_position_in_frustum(eroot.global_position + Vector3(0.0, 4.0, 0.0))
		eroot.visible = vis
		if vis:
			any_vis = true
	return any_vis

func _process(delta: float) -> void:
	_update_mobile_render_scale()

	var active_cam := _tour_cam if (_tour_cam != null and _tour_cam.current) else hero.camera
	if infinite_world != null and hero != null:
		infinite_world.update_streaming(hero.global_position, active_cam)

	if dynamic_grass != null and hero != null:
		var focus_p := active_cam.global_position if (_tour_cam != null and _tour_cam.current) else hero.global_position
		dynamic_grass.update_center(focus_p)

	if active_cam != null and enemy_pixel_camera != null:
		var any_enemy := _update_enemy_culling(active_cam)
		enemy_overlay_rect.visible = any_enemy
		enemy_pixel_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if any_enemy else SubViewport.UPDATE_DISABLED
		if any_enemy:
			enemy_pixel_camera.global_transform = active_cam.global_transform
			enemy_pixel_camera.fov = active_cam.fov

	var vp_sz := get_viewport().get_visible_rect().size
	if vp_sz.y > 0.0:
		var target_h := 180
		var target_w := maxi(160, int(round(float(target_h) * (vp_sz.x / vp_sz.y))))
		if enemy_pixel_viewport.size != Vector2i(target_w, target_h):
			enemy_pixel_viewport.size = Vector2i(target_w, target_h)

	_status_timer += delta
	if _status_timer >= 0.25:
		_status_timer = 0.0
		_refresh_hud()

func _refresh_hud() -> void:
	if hud == null or hero == null:
		return
	var biome := WorldMath.get_biome_name(hero.global_position)
	var fps := int(Engine.get_frames_per_second())
	hud.update_status(biome, maxi(fps, 1), hero.fly_mode, _style_names[style_mode])

func _run_screenshot_tour() -> void:
	DirAccess.make_dir_recursive_absolute(_capture_dir)

	_tour_cam = Camera3D.new()
	_tour_cam.fov = 54.0
	_tour_cam.near = 0.15
	_tour_cam.far = 420.0
	_tour_cam.cull_mask = 1
	world_root.add_child(_tour_cam)
	_tour_cam.make_current()

	var hp := hero.global_position
	var ru := WorldMath.RUINS_CENTER
	var ruy := WorldMath.get_height(ru.x, ru.y)

	var views := [
		# 1. Playable Start View WITH HUD: Rigid Round Stone + Lush Watercolor 3D Grass + Flowers + Hand-Painted Terrain!
		["01_playable_v03_meadow", hp + Vector3(-1.4, 1.35, 3.8), Vector3(8.0, 2.5, -45.0), true],
		# 2. Close-up of Triplanar Hand-Painted Waterfall Rocks + Fast Pre-Baked Caustics Water + Bark Trunks!
		["02_waterfall_v03_textures", Vector3(-14.0, 14.0, -34.0), Vector3(-6.0, 12.0, -108.0), false],
		# 3. Close-up of Hand-Painted Bark + Lush Meadow + Scarecrow 3D Pixel Art!
		["03_bark_grass_scarecrow", Vector3(-41.2, WorldMath.get_height(-41.2, 38.8) + 2.5, 38.8), Vector3(-46.0, WorldMath.get_height(-46.0, 34.0) + 2.4, 34.0), false],
		# 4. Swamp Gator in Fast Pre-Baked Caustic Lake!
		["04_gator_v03_water", Vector3(-3.8, 2.4, 7.6), Vector3(1.8, 0.45, 2.2), false],
		# 5. Sweeping Aerial Flight showing anti-tiling hand-painted hills, sand beaches & triplanar mountains!
		["05_aerial_v03_antitiling", Vector3(-35.0, 48.0, 92.0), Vector3(0.0, 10.0, -90.0), false],
	]

	for _i in range(6):
		await get_tree().process_frame

	for v in views:
		var fname: String = v[0]
		var cam_pos: Vector3 = v[1]
		var look_target: Vector3 = v[2]
		var show_hud: bool = v[3]
		hud.visible = show_hud
		_tour_cam.position = cam_pos
		_tour_cam.look_at(look_target, Vector3.UP)
		infinite_world.update_streaming(hero.global_position, _tour_cam)
		dynamic_grass.update_center(cam_pos, true)
		enemy_pixel_camera.global_transform = _tour_cam.global_transform
		enemy_pixel_camera.fov = _tour_cam.fov
		for _f in range(4):
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		var out_path := _capture_dir.path_join(fname + ".png")
		img.save_png(out_path)
		var dc := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		var prims := int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
		print("CAPTURED: ", out_path, " | chunks=", infinite_world.chunks_visible_count, "/", infinite_world.chunks_loaded_count, " | draw_calls=", dc, " | tris=", prims)

	get_tree().quit(0)
