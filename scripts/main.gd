extends Control

var viewport_container: SubViewportContainer
var sub_viewport: SubViewport
var world_root: Node3D
var terrain: WorldTerrain
var foliage: WorldFoliage
var props: WorldProps
var hero: RockHero
var enemies: PixelEnemies
var hud: MobileHUD
var post_material: ShaderMaterial

var style_mode := 0 # 0=Hibrido, 1=Pixel 3D, 2=Suave
var _style_names := ["HIBRIDO", "PIXEL 3D", "SUAVE"]
var _capture_dir := ""
var _tour_cam: Camera3D
var _status_timer := 0.0

func _ready() -> void:
	_parse_args()
	_setup_viewport()
	_build_game_world()
	_setup_hud()

	if _capture_dir != "":
		call_deferred("_run_screenshot_tour")

func _parse_args() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-views="):
			_capture_dir = arg.substr("--capture-views=".length())

func _setup_viewport() -> void:
	viewport_container = SubViewportContainer.new()
	viewport_container.name = "GameViewportContainer"
	viewport_container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	viewport_container.stretch = true
	viewport_container.stretch_shrink = 2 # Crisp hybrid retro-3D resolution!
	viewport_container.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	viewport_container.mouse_filter = Control.MOUSE_FILTER_IGNORE

	post_material = ShaderMaterial.new()
	post_material.shader = load("res://shaders/hybrid_pixel_post.gdshader")
	post_material.set_shader_parameter("style_mode", style_mode)
	viewport_container.material = post_material
	add_child(viewport_container)

	sub_viewport = SubViewport.new()
	sub_viewport.name = "GameSubViewport"
	sub_viewport.handle_input_locally = false
	sub_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	sub_viewport.msaa_3d = Viewport.MSAA_DISABLED
	viewport_container.add_child(sub_viewport)

	world_root = Node3D.new()
	world_root.name = "WorldRoot"
	sub_viewport.add_child(world_root)

func _build_game_world() -> void:
	terrain = WorldTerrain.new()
	terrain.name = "WorldTerrain"
	world_root.add_child(terrain)
	terrain.build_world()

	foliage = WorldFoliage.new()
	foliage.name = "WorldFoliage"
	world_root.add_child(foliage)
	foliage.build_all()

	props = WorldProps.new()
	props.name = "WorldProps"
	world_root.add_child(props)
	props.build_all()

	hero = RockHero.new()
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
	viewport_container.stretch_shrink = 2 if style_mode != 2 else 1
	_refresh_hud()

func _on_reset_hero() -> void:
	var sx := WorldMath.PLAYER_SPAWN_XZ.x
	var sz := WorldMath.PLAYER_SPAWN_XZ.y
	var sy := WorldMath.get_height(sx, sz)
	hero.fly_mode = false
	hero.velocity = Vector3.ZERO
	hero.position = Vector3(sx, sy + RockHero.RADIUS + 0.35, sz)
	hero.cam_yaw = -0.18
	hero.cam_pitch = -0.24
	_refresh_hud()

func _process(delta: float) -> void:
	_status_timer += delta
	if _status_timer >= 0.25:
		_status_timer = 0.0
		_refresh_hud()

func _refresh_hud() -> void:
	if hud == null or hero == null:
		return
	var biome := WorldMath.get_biome_name(hero.global_position)
	var fps := int(Engine.get_frames_per_second())
	hud.update_status(biome, max(fps, 1), hero.fly_mode, _style_names[style_mode])

func _run_screenshot_tour() -> void:
	DirAccess.make_dir_recursive_absolute(_capture_dir)

	_tour_cam = Camera3D.new()
	_tour_cam.fov = 58.0
	_tour_cam.near = 0.15
	_tour_cam.far = 320.0
	world_root.add_child(_tour_cam)
	_tour_cam.make_current()

	var hp := hero.global_position
	var ru := WorldMath.RUINS_CENTER
	var ruy := WorldMath.get_height(ru.x, ru.y)
	var br := WorldMath.BRIDGE_POS
	var brz := WorldMath.lower_stream_center_z(br.x)

	var views := [
		# 1. Playable Start View WITH HUD (Hero Stone + Meadow + Wildflowers + Lake + Waterfall + Clean Mountains!)
		["01_playable_hud_meadow", hp + Vector3(-2.4, 2.2, 5.2), Vector3(-2.5, 3.0, -16.0), true],
		# 2. Front-3/4 Close-up of 100% 3D Pixel-Art SWAMP GATOR in the reeds (Print 11 check!)
		["02_enemy_swamp_gator", Vector3(26.2, 2.2, 16.5), Vector3(30.2, 0.75, 11.8), false],
		# 3. Clear Front-3/4 Close-up of 100% 3D Pixel-Art BONE WYRM BOSS on altar (Print 26 check!)
		["03_enemy_bone_wyrm", Vector3(ru.x + 6.2, ruy + 3.0, ru.y + 2.4), Vector3(ru.x - 0.3, ruy + 2.5, ru.y + 0.2), false],
		# 4. Close-up of 100% 3D Pixel-Art SCARECROW (Print 25 check!)
		["04_enemy_scarecrow", Vector3(-21.2, WorldMath.get_height(-21.2, 20.5) + 2.6, 20.5), Vector3(-25.5, WorldMath.get_height(-25.5, 16.5) + 2.2, 16.5), false],
		# 5. Front Close-up of 3D Pixel-Art SLIME + Meadow + Waterfall!
		["05_enemy_slime", Vector3(5.6, WorldMath.get_height(5.6, 31.8) + 1.5, 31.8), Vector3(3.5, WorldMath.get_height(3.5, 28.5) + 0.6, 28.5), false],
		# 6. Playable Full Pixel-3D Toggle Mode check!
		["06_pixel3d_mode_vista", hp + Vector3(-2.4, 2.2, 5.2), Vector3(-2.5, 3.0, -16.0), true],
	]

	for _i in range(6):
		await get_tree().process_frame

	for idx in range(views.size()):
		var v: Array = views[idx]
		var fname: String = v[0]
		var cam_pos: Vector3 = v[1]
		var look_target: Vector3 = v[2]
		var show_hud: bool = v[3]
		if idx == 5:
			style_mode = 1
			post_material.set_shader_parameter("style_mode", style_mode)
			_refresh_hud()
		hud.visible = show_hud
		_tour_cam.position = cam_pos
		_tour_cam.look_at(look_target, Vector3.UP)
		for _f in range(4):
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		var out_path := _capture_dir.path_join(fname + ".png")
		img.save_png(out_path)
		print("CAPTURED: ", out_path)

	get_tree().quit(0)
