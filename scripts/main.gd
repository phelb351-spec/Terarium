extends Control

# =========================================================================
# TERARIUM v0.2 — DUAL-PASS GRAPHICS PIPELINE + INFINITE WORLD
# - Pass 1 (Full Native Res): Lush Ghibli 3D Infinite World + Smooth Rock Hero (Layer 1)
# - Pass 2 (True 320x180 Pixel-Art Viewport): Organic Sculpted 3D Enemies (Layer 2)
#   occluded cleanly behind terrain/hills (Layer 3 chroma-key depth occluders)
#   with automatic razor-sharp 1px pixel-art silhouette outlines!
# =========================================================================

var world_vp_container: SubViewportContainer
var world_viewport: SubViewport
var world_root: Node3D
var infinite_world: InfiniteWorld
var hero: RockHero
var enemies: PixelEnemies
var hud: MobileHUD
var post_material: ShaderMaterial

# Dedicated True 320x180 3D Pixel-Art Enemy Viewport sharing World3D!
var enemy_pixel_viewport: SubViewport
var enemy_pixel_camera: Camera3D
var enemy_overlay_rect: TextureRect

var style_mode := 0 # 0=Padrao (87% Prints 1-5 + 13% toque), 1=Pixel 3D, 2=Puro 3D
var _style_names := ["PADRAO", "PIXEL 3D", "PURO 3D"]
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
	# 1. FULL NATIVE RESOLUTION WORLD VIEWPORT (Layer 1)
	world_vp_container = SubViewportContainer.new()
	world_vp_container.name = "WorldViewportContainer"
	world_vp_container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	world_vp_container.stretch = true
	world_vp_container.stretch_shrink = 1
	world_vp_container.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	world_vp_container.mouse_filter = Control.MOUSE_FILTER_IGNORE

	post_material = ShaderMaterial.new()
	post_material.shader = load("res://shaders/hybrid_pixel_post.gdshader")
	post_material.set_shader_parameter("style_mode", style_mode)
	world_vp_container.material = post_material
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
	enemy_pixel_camera.cull_mask = 2 | 4 # Layer 2 (Enemies) + Layer 3 (Magenta Terrain Occluders!)
	enemy_pixel_camera.near = 0.15
	enemy_pixel_camera.far = 500.0
	# Dedicated clean linear Environment with NO fog & NO filmic tonemap so chroma-key #FF00FF is 100% exact!
	var px_env := Environment.new()
	px_env.background_mode = Environment.BG_CLEAR_COLOR
	px_env.fog_enabled = false
	px_env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	enemy_pixel_camera.environment = px_env
	enemy_pixel_viewport.add_child(enemy_pixel_camera)
	enemy_pixel_camera.make_current()

	# 3. CRISP NEAREST-NEIGHBOR PIXEL-ART COMPOSITE OVERLAY WITH 1PX OUTLINE!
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
	post_material.set_shader_parameter("style_mode", style_mode)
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

func _process(delta: float) -> void:
	# Sync infinite chunk streaming around player
	if infinite_world != null and hero != null:
		infinite_world.update_streaming(hero.global_position)

	# Keep EnemyPixelCamera locked 100% to whichever main camera is active!
	var active_cam := _tour_cam if (_tour_cam != null and _tour_cam.current) else hero.camera
	if active_cam != null and enemy_pixel_camera != null:
		enemy_pixel_camera.global_transform = active_cam.global_transform
		enemy_pixel_camera.fov = active_cam.fov

	# Match EnemyPixelViewport aspect ratio dynamically for any phone screen!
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
	_tour_cam.far = 700.0
	_tour_cam.cull_mask = 1
	world_root.add_child(_tour_cam)
	_tour_cam.make_current()

	var hp := hero.global_position
	var ru := WorldMath.RUINS_CENTER
	var ruy := WorldMath.get_height(ru.x, ru.y)

	var views := [
		# 1. Playable Start View WITH HUD (Polished Matte Rock Hero + Dense Flowers + Pines + Lake + Waterfall!)
		["01_playable_hud_meadow", hp + Vector3(-1.4, 1.35, 3.8), Vector3(8.0, 2.5, -45.0), true],
		# 2. Chiseled Waterfall Rocks + Clean Water + Crisp Clouds (Print 1 check!)
		["02_waterfall_chiseled", Vector3(-14.0, 14.0, -34.0), Vector3(-6.0, 12.0, -108.0), false],
		# 3. Close-up of ORGANIC SCULPTED 320x180 3D PIXEL-ART SWAMP GATOR in crystal water (Print 11 check!)
		["03_enemy_gator_pixel3d", Vector3(-3.8, 2.4, 7.6), Vector3(1.8, 0.45, 2.2), false],
		# 4. Close-up of ORGANIC SCULPTED 320x180 3D PIXEL-ART BONE WYRM BOSS with sweeping horns (Print 26 check!)
		["04_enemy_wyrm_pixel3d", Vector3(ru.x + 13.5, ruy + 5.2, ru.y + 4.8), Vector3(ru.x - 0.5, ruy + 4.4, ru.y + 0.5), false],
		# 5. Close-up of ORGANIC SCULPTED 320x180 3D PIXEL-ART SCARECROW (Print 25 check!)
		["05_enemy_scarecrow_pixel3d", Vector3(-41.2, WorldMath.get_height(-41.2, 38.8) + 2.6, 38.8), Vector3(-46.0, WorldMath.get_height(-46.0, 34.0) + 2.4, 34.0), false],
		# 6. Close-up of ORGANIC SCULPTED 320x180 3D PIXEL-ART SLIME + Meadow!
		["06_enemy_slime_pixel3d", Vector3(-2.6, WorldMath.get_height(-2.6, 49.4) + 1.3, 49.4), Vector3(-4.0, WorldMath.get_height(-4.0, 46.0) + 0.65, 46.0), false],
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
		enemy_pixel_camera.global_transform = _tour_cam.global_transform
		enemy_pixel_camera.fov = _tour_cam.fov
		for _f in range(4):
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		var out_path := _capture_dir.path_join(fname + ".png")
		img.save_png(out_path)
		print("CAPTURED: ", out_path)

	get_tree().quit(0)
