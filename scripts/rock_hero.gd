class_name RockHero
extends CharacterBody3D

# =========================================================================
# TERARIUM — FULL HYTALE-STYLE 3D CHARACTER CONTROLLER!
# - Powered by our articulated 64px HytaleAvatar (skin, hair, eyes, clothes,
#   hats, capes, dynamic 3D right-hand equipped sword/pickaxe/axe/bow/torch!)
# - Full Hytale movement suite:
#   * Walk & Auto-Sprint (consumes Stamina gently, regenerates smoothly)
#   * Crouch / Sneak (C / Ctrl / HUD button)
#   * Jump with Coyote Time (0.12s) & Jump Buffering
#   * AUTOMATIC LEDGE MANTLE (smooth 2-hand pull-up onto 1.1..2.35m ledges!)
#   * WALL / CLIFF CLIMBING (hand-over-hand climbing on tall cliffs >2.35m!)
#   * Combat Dodge-Roll (360-deg tuck roll + dust puff + stamina cost)
#   * River Swimming & Weapon/Tool Attack Slash!
# =========================================================================

signal dashed(world_pos: Vector3)
signal vitals_changed(hp: float, max_hp: float, stamina: float, max_stamina: float)
signal hunger_changed(hunger: float, max_hunger: float)
signal hero_died(reason: String)
signal underwater_changed(is_underwater: bool)
signal state_label_changed(state_text: String)
signal melee_attack_executed(origin: Vector3, forward: Vector3, dmg_mult: float, reach: float, combo_step: int, knockback: float)
signal mine_action_requested(origin: Vector3, forward: Vector3)
signal player_damaged(amount: int, reason: String)
signal camera_mode_changed(is_first_person: bool)
signal use_action_requested(origin: Vector3, forward: Vector3)
signal ranged_weapon_fired(weapon_id: String, origin: Vector3, forward: Vector3)
signal shotgun_shells_ejected(origin: Vector3, right_dir: Vector3)
signal cart_jump_requested()

const HALF_SIZE := 0.0 # Feet sit flush at local Y = 0.0!
const RADIUS := 0.36
const WALK_SPEED := 4.9
const SPRINT_SPEED := 7.8
const CROUCH_SPEED := 2.6
const CLIMB_SPEED := 3.8
const ROLL_SPEED := 12.2
const JUMP_VELOCITY := 9.6
const GRAVITY := 25.0
const FLY_SPEED := 36.0

var world_ref: Node
var avatar: HytaleAvatar
var visual_pivot: Node3D
var shadow_disc: MeshInstance3D
var camera_rig: Node3D
var camera: Camera3D
var fp_root: Node3D
var fp_arm: Node3D
var fp_tool_holder: Node3D
var _fp_slash_arc: MeshInstance3D
var _fp_slash_mat: StandardMaterial3D
# Articulated 1P Weapon Rig Sub-Nodes (Break-Action Shotgun, Crystal Staff, Elastic Slingshot!)
var _fp_barrel_hinge: Node3D
var _fp_shell_l: MeshInstance3D
var _fp_shell_r: MeshInstance3D
var _fp_load_shell: Node3D
var _fp_muzzle_flash: Node3D
var _fp_muzzle_light: OmniLight3D
var _fp_muzzle_t := 0.0
var _fp_staff_core: Node3D
var _fp_sling_pouch: Node3D
var _fp_sling_band_l: Node3D
var _fp_sling_band_r: Node3D
var _shotgun_ejected_flag := false
var shotgun_ammo := 2
var shotgun_max_ammo := 2
var fp_swing_t := 0.0
var fp_swing_dur := 0.30
# 0=idle, 1=slash_r, 2=slash_l, 3=slam, 4=tool_chop, 5=place, 6=heavy_lunge,
# 7=shotgun_fire, 8=shotgun_reload(break-open+eject+load2+snap!), 9=staff_cast, 10=slingshot_fire, 11=drink, 12=throw
var fp_swing_kind := 0
var _fp_hitstop_t := 0.0
var qa_freeze_swing := false
var _fp_tool_base_basis := Basis.IDENTITY
var fp_bob_phase := 0.0
var _step_phase := 0.0
var _land_dip := 0.0
var _land_dip_vel := 0.0
var _fp_sway_target := Vector2.ZERO
var _fp_sway_curr := Vector2.ZERO
var _equipped_mesh_id := ""
var _fp_skin_col := Color("#F4C4A0")
var _fp_sleeve_col := Color("#D87A2A")
var _fp_top_style := 0
var _fp_tools_mat: ShaderMaterial
var _fp_arm_mat: ShaderMaterial
var dust_particles: CPUParticles3D
var splash_particles: CPUParticles3D

var move_input := Vector2.ZERO
var sprint_held := false
var crouch_held := false
var jump_held := false
var block_held := false
var is_sitting := false
var riding_cart := false
var first_person := true # Hytale-style First-Person default, toggleable to 3rd-person!
var cam_yaw := -0.14
var cam_pitch := -0.12
var cam_distance := 4.8
var cam_sensitivity := 1.0
var auto_climb_enabled := true
var fly_mode := false
var controls_locked := false # Locked while inside Menu / Avatar Creator / Inventory

# Player Vitals, Survival Hunger, Campfire Respawn & Synced Melee State
var hp := 100.0
var max_hp := 100.0
var stamina := 100.0
var max_stamina := 100.0
var hunger := 100.0
var max_hunger := 100.0
var is_dead := false
var has_campfire_respawn := false
var respawn_pos := Vector3.ZERO
var _starve_tick_t := 0.0
var _was_underwater := false
var _pending_melee: Dictionary = {} # Fires melee hit on EXACT active swing frame (u >= 0.28)!
var active_buffs: Dictionary = {} # buff_id -> remaining_seconds
var _lava_burn_cd := 0.0
var _stamina_regen_delay := 0.0
var _invuln_t := 0.0
var _cam_shake := 0.0
var _combo_step := 0
var _combo_reset_t := 0.0
var _attack_cd := 0.0
var _fall_peak_y := -999.0
var _was_airborne := false
var _knock_vel := Vector3.ZERO

# Movement State Timers
var _coyote_t := 0.0
var _jump_buf_t := 0.0
var _roll_t := 0.0
var _roll_cd := 0.0
var _roll_dir := Vector3.FORWARD

# Ledge Mantle State
var _mantling := false
var _mantle_t := 0.0
var _mantle_dur := 0.32
var _mantle_from := Vector3.ZERO
var _mantle_to := Vector3.ZERO

# Wall / Cliff Climb State (kept inert unless explicitly triggered)
var _climbing := false
var _climb_normal := Vector3.BACK
var _climb_top_y := 0.0

var _facing_yaw := 0.0
var _last_state := "idle"

func _ready() -> void:
	name = "PlayerHero"
	floor_max_angle = deg_to_rad(52.0)
	_build_avatar()
	_build_contact_shadow()
	_build_collider()
	_build_camera_rig()
	_build_particles()

	var sx := WorldMath.PLAYER_SPAWN_XZ.x
	var sz := WorldMath.PLAYER_SPAWN_XZ.y
	var sy := _sample_h(sx, sz)
	position = Vector3(sx, sy, sz)

func _sample_h(x: float, z: float) -> float:
	if world_ref != null and world_ref.has_method("sample_height_fast"):
		return float(world_ref.call("sample_height_fast", x, z))
	return WorldMath.get_height(x, z)

func _build_avatar() -> void:
	visual_pivot = Node3D.new()
	visual_pivot.name = "VisualPivot"
	add_child(visual_pivot)

	avatar = HytaleAvatar.new()
	avatar.name = "HytaleAvatar"
	visual_pivot.add_child(avatar)

func apply_avatar_config(cfg: Dictionary) -> void:
	if avatar != null:
		avatar.rebuild(cfg)
	# Match First-Person arm sleeve & skin colors strictly to the player's customized Hytale avatar!
	if cfg.has("skin_idx"):
		var si := clampi(int(cfg["skin_idx"]), 0, GameData.PALETTE_SKIN.size() - 1)
		_fp_skin_col = GameData.PALETTE_SKIN[si]
	if cfg.has("top_style"):
		_fp_top_style = int(cfg["top_style"])
	if cfg.has("shirt_color") and cfg["shirt_color"] is Color:
		_fp_sleeve_col = cfg["shirt_color"] as Color
	elif cfg.has("top_color"):
		var tc = cfg["top_color"]
		if tc is int:
			_fp_sleeve_col = GameData.PALETTE_COLORS[posmod(int(tc), GameData.PALETTE_COLORS.size())]
		elif tc is Color:
			_fp_sleeve_col = tc
		elif tc is String and not tc.is_empty():
			_fp_sleeve_col = Color(tc)
	_rebuild_fp_arm()

func set_equipped_mesh(mesh_id: String) -> void:
	_equipped_mesh_id = mesh_id
	if avatar != null:
		avatar.set_equipped_mesh(mesh_id)
	_rebuild_fp_tool()

func set_first_person(enabled: bool) -> void:
	first_person = enabled
	_apply_camera_visibility()
	_update_camera_transform()
	camera_mode_changed.emit(first_person)

func toggle_camera_mode() -> void:
	set_first_person(not first_person)

func _apply_camera_visibility() -> void:
	if visual_pivot != null:
		visual_pivot.visible = (not first_person) or controls_locked
	if shadow_disc != null:
		shadow_disc.visible = (not first_person) and not _climbing
	if fp_root != null:
		fp_root.visible = first_person and not controls_locked
	if _fp_slash_arc != null and (not first_person or controls_locked):
		_fp_slash_arc.visible = false
	if camera != null:
		camera.near = 0.08 if first_person else 0.14

func _build_contact_shadow() -> void:
	var quad := PlaneMesh.new()
	quad.size = Vector2(1.05, 1.05)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/ground_shadow.gdshader")
	mat.set_shader_parameter("shadow_color", Color(0.08, 0.20, 0.24, 0.36))
	shadow_disc = MeshInstance3D.new()
	shadow_disc.name = "HeroContactShadow"
	shadow_disc.mesh = quad
	shadow_disc.material_override = mat
	shadow_disc.layers = 1
	shadow_disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(shadow_disc)

func _build_collider() -> void:
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = RADIUS
	cap.height = 1.72
	cs.shape = cap
	cs.position = Vector3(0.0, 0.86, 0.0)
	add_child(cs)

func _build_camera_rig() -> void:
	camera_rig = Node3D.new()
	camera_rig.name = "CameraRig"
	camera_rig.position = Vector3(0.0, 1.56, 0.0)
	add_child(camera_rig)

	camera = Camera3D.new()
	camera.name = "PlayerCamera"
	camera.fov = 66.0
	camera.near = 0.08
	camera.far = 260.0
	camera.cull_mask = 1
	camera_rig.add_child(camera)

	# First-Person Viewmodel Rig (unified cohesive forearm + chunky Hytale fist gripping tool handle above hotbar!)
	fp_root = Node3D.new()
	fp_root.name = "FirstPersonViewmodel"
	fp_root.position = Vector3(0.35, -0.22, -0.52)
	camera.add_child(fp_root)

	fp_arm = Node3D.new()
	fp_arm.name = "FPArm"
	fp_root.add_child(fp_arm)

	fp_tool_holder = Node3D.new()
	fp_tool_holder.name = "FPTool"
	fp_tool_holder.position = Vector3(-0.07, 0.055, -0.145)
	fp_arm.add_child(fp_tool_holder)

	# First-Person 3D Hytale Crescent Slash Arc (visible glowing blade ribbon sweeping across crosshair!)
	_build_fp_slash_arc()

	_fp_tools_mat = ShaderMaterial.new()
	_fp_tools_mat.shader = load("res://shaders/hytale_avatar.gdshader")
	_fp_tools_mat.set_shader_parameter("avatar_tex", load("res://assets/textures/tools_3d_sheet.png"))
	_fp_tools_mat.set_shader_parameter("alpha_cutout", 0.0)
	_fp_tools_mat.set_shader_parameter("preview_lit", 0.16)

	_fp_arm_mat = ShaderMaterial.new()
	_fp_arm_mat.shader = load("res://shaders/hytale_avatar.gdshader")
	_fp_arm_mat.set_shader_parameter("avatar_tex", load("res://assets/textures/avatar_sheet.png"))
	_fp_arm_mat.set_shader_parameter("alpha_cutout", 0.0)
	_fp_arm_mat.set_shader_parameter("preview_lit", 0.16)

	_rebuild_fp_arm()
	_rebuild_fp_tool()
	_apply_camera_visibility()
	_update_camera_transform()

func _build_fp_slash_arc() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 18
	for i in range(segs):
		var u0 := float(i) / float(segs)
		var u1 := float(i + 1) / float(segs)
		var a0 := lerpf(-1.05, 1.05, u0)
		var a1 := lerpf(-1.05, 1.05, u1)
		var s0 := sin(u0 * PI)
		var s1 := sin(u1 * PI)
		var w0 := s0 * 0.24
		var w1 := s1 * 0.24
		var r_out := 0.68
		var r_in0 := r_out - w0
		var r_in1 := r_out - w1
		# Cupped camera-facing bevel (inner edge dips down, leading outer edge tilts up) -> crisp bold read in 1P!
		var p0 := Vector3(sin(a0) * r_in0, -0.055 * s0, -cos(a0) * r_in0)
		var p1 := Vector3(sin(a0) * r_out,  0.065 * s0, -cos(a0) * r_out)
		var p2 := Vector3(sin(a1) * r_out,  0.065 * s1, -cos(a1) * r_out)
		var p3 := Vector3(sin(a1) * r_in1, -0.055 * s1, -cos(a1) * r_in1)
		var c_in0 := Color(0.85, 0.90, 1.0, s0 * 0.35)
		var c_out0 := Color(1.0, 1.0, 1.0, s0)
		var c_in1 := Color(0.85, 0.90, 1.0, s1 * 0.35)
		var c_out1 := Color(1.0, 1.0, 1.0, s1)
		st.set_normal(Vector3.UP)
		st.set_color(c_in0);  st.add_vertex(p0)
		st.set_color(c_out0); st.add_vertex(p1)
		st.set_color(c_out1); st.add_vertex(p2)
		st.set_color(c_in0);  st.add_vertex(p0)
		st.set_color(c_out1); st.add_vertex(p2)
		st.set_color(c_in1);  st.add_vertex(p3)
	_fp_slash_mat = StandardMaterial3D.new()
	_fp_slash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_fp_slash_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_fp_slash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_fp_slash_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_fp_slash_mat.vertex_color_use_as_albedo = true
	_fp_slash_mat.albedo_color = Color(0.95, 0.96, 1.0, 0.0)
	_fp_slash_arc = MeshInstance3D.new()
	_fp_slash_arc.name = "SlashArc1P"
	_fp_slash_arc.mesh = st.commit()
	_fp_slash_arc.material_override = _fp_slash_mat
	_fp_slash_arc.position = Vector3(0.0, -0.07, -0.22)
	_fp_slash_arc.visible = false
	_fp_slash_arc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	camera.add_child(_fp_slash_arc)

func _add_fp_occluder(parent: Node3D, mesh: ArrayMesh, xform_rot := Vector3.ZERO, sc := Vector3.ONE) -> void:
	var occ := MeshInstance3D.new()
	occ.mesh = mesh
	var om := ShaderMaterial.new()
	om.shader = load("res://shaders/depth_occluder.gdshader")
	occ.material_override = om
	occ.layers = 4
	occ.rotation = xform_rot
	occ.scale = sc
	occ.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(occ)

func _rebuild_fp_arm() -> void:
	if fp_arm == null:
		return
	var old_pivot := fp_arm.get_node_or_null("ArmRig")
	if old_pivot != null:
		old_pivot.queue_free()
	for n in ["ArmMesh", "ArmOcc"]:
		var old_arm := fp_arm.get_node_or_null(n)
		if old_arm != null:
			old_arm.queue_free()

	# Single straight articulated arm rig rotated once toward the grip — ZERO gaps or mismatched Euler angles!
	var arm_rig := Node3D.new()
	arm_rig.name = "ArmRig"
	# Anchor right at the wrist/palm center and extend sleeve cleanly down-right toward bottom corner!
	arm_rig.position = fp_tool_holder.position
	arm_rig.basis = Basis(Vector3.UP, 0.42) * Basis(Vector3.RIGHT, 0.24) * Basis(Vector3.FORWARD, -0.08)
	fp_arm.add_child(arm_rig)

	var top_tc := 1
	var top_tr := 1
	if _fp_top_style == 1:
		top_tc = 2; top_tr = 1
	elif _fp_top_style == 2:
		top_tc = 3; top_tr = 1
	elif _fp_top_style >= 3:
		top_tc = 2; top_tr = 3
	var eff_slv := Color.WHITE if _fp_top_style >= 3 else _fp_sleeve_col

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# All segments share exact local Z axis (0 = fist palm, +Z = back toward shoulder/bottom-right camera edge!)
	# 1. Plaid flannel sleeve & cuff overlapping wrist seamlessly
	HytaleAvatar._add_box(st, Vector3(0.0, 0.0, 0.270), Vector3(0.106, 0.106, 0.235), top_tc, top_tr, eff_slv, 0.80, 1.0)
	HytaleAvatar._add_box(st, Vector3(0.0, 0.0, 0.152), Vector3(0.112, 0.112, 0.034), top_tc, top_tr, eff_slv.lightened(0.08), 0.84, 1.0)
	# 2. Bare forearm seamlessly exiting cuff
	HytaleAvatar._add_box(st, Vector3(0.0, 0.0, 0.090), Vector3(0.088, 0.088, 0.112), 0, 0, _fp_skin_col.darkened(0.04), 0.84, 0.98)
	# 3. Chunky Hytale hand/palm hugging the right/back side of the weapon handle
	HytaleAvatar._add_box(st, Vector3(0.018, -0.004, 0.006), Vector3(0.056, 0.092, 0.096), 0, 0, _fp_skin_col, 0.88, 1.0)
	# 4. Wrapped fingers clasping across the front of the handle cleanly
	HytaleAvatar._add_box(st, Vector3(-0.012, -0.006, -0.026), Vector3(0.054, 0.086, 0.038), 0, 0, _fp_skin_col.darkened(0.04), 0.84, 1.0)
	# 5. Thumb resting across upper-inner side of the grip
	HytaleAvatar._add_box(st, Vector3(-0.010, 0.036, 0.016), Vector3(0.042, 0.030, 0.068), 0, 0, _fp_skin_col.lightened(0.03), 0.90, 1.0)

	var arm_mesh := st.commit()
	var mi := MeshInstance3D.new()
	mi.name = "ArmMesh"
	mi.mesh = arm_mesh
	mi.material_override = _fp_arm_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	arm_rig.add_child(mi)
	_add_fp_occluder(arm_rig, arm_mesh, Vector3.ZERO, Vector3.ONE)

func _rebuild_fp_tool() -> void:
	if fp_tool_holder == null:
		return
	for ch in fp_tool_holder.get_children():
		ch.queue_free()
	_fp_barrel_hinge = null
	_fp_shell_l = null
	_fp_shell_r = null
	_fp_load_shell = null
	_fp_muzzle_flash = null
	_fp_muzzle_light = null
	_fp_staff_core = null
	_fp_sling_pouch = null
	_fp_sling_band_l = null
	_fp_sling_band_r = null

	var mid := _equipped_mesh_id
	if mid.is_empty() or mid == "none":
		return
	var info: Dictionary = GameData.ITEMS.get(mid, {})
	var kind := String(info.get("kind", ""))
	var tier := HytaleAvatar._tier_color_for_item(mid)
	var blade_c: Color = tier[0]
	var edge_c: Color = blade_c.lightened(0.22)
	var dark_c: Color = tier[1]
	var glow_amt: float = float(tier[2])
	var px := HytaleAvatar.PX
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	if mid.begins_with("sword_"):
		HytaleAvatar.build_distinct_sword_mesh(st, mid, blade_c, edge_c, dark_c, px)
		fp_tool_holder.basis = Basis(Vector3.UP, -0.58) * Basis(Vector3.RIGHT, -0.18) * Basis(Vector3.FORWARD, 0.22)
	elif mid.begins_with("pickaxe_"):
		HytaleAvatar.build_distinct_pickaxe_mesh(st, mid, blade_c, edge_c, dark_c, px)
		fp_tool_holder.basis = Basis(Vector3.UP, -0.32) * Basis(Vector3.RIGHT, -0.22) * Basis(Vector3.FORWARD, 0.14)
	elif mid.begins_with("axe_"):
		HytaleAvatar.build_distinct_axe_mesh(st, mid, blade_c, edge_c, dark_c, px)
		fp_tool_holder.basis = Basis(Vector3.UP, -0.28) * Basis(Vector3.RIGHT, -0.20) * Basis(Vector3.FORWARD, 0.12)
	elif mid.begins_with("shovel_"):
		HytaleAvatar._add_tool_box(st, Vector3(0.0, 14.0 * px, 0.0), Vector3(3.6 * px, 46.0 * px, 3.8 * px), Vector3.ZERO, 1, 0, Color.WHITE, 0.86, 1.0)
		HytaleAvatar._add_tool_box(st, Vector3(0.0, 42.0 * px, 0.5 * px), Vector3(13.5 * px, 15.5 * px, 2.4 * px), Vector3.ZERO, 0, 0, blade_c, 0.90, 1.0)
		fp_tool_holder.basis = Basis(Vector3.UP, -0.26) * Basis(Vector3.RIGHT, -0.32)
	elif kind == "shotgun":
		# TERRARIA x HYTALE DEMOGU TWIN-BARREL BREAK-ACTION SHOTGUN (Photos 1, 2, 4!)
		# Receiver + Stock stay anchored in right hand; BarrelHinge pivots open cleanly during reload!
		var sc_g := 0.62
		var obs := Color("#2B2238")
		var wood := Color("#8B5A32")
		var steel := Color("#6E778B")
		var mag := Color("#E838F4")
		# 1) Sculpted oak stock + obsidian-iron receiver + brass top lever + glowing Demogu rail!
		HytaleAvatar._add_tool_box(st, Vector3(0.0, -3.5 * px, 18.0 * px), Vector3(6.0 * px, 9.5 * px, 24.0 * px), Vector3(-0.14, 0.0, 0.0), 1, 0, wood, 0.84, 1.0)
		HytaleAvatar._add_tool_box(st, Vector3(0.0, 0.5 * px, 2.0 * px), Vector3(7.8 * px, 8.6 * px, 14.0 * px), Vector3.ZERO, 1, 1, obs, 0.88, 1.0)
		HytaleAvatar._add_tool_box(st, Vector3(0.0, 5.4 * px, 3.0 * px), Vector3(4.2 * px, 2.0 * px, 8.5 * px), Vector3.ZERO, 0, 0, Color("#D8A642"), 0.94, 1.0) # break-open thumb lever
		HytaleAvatar._add_tool_box(st, Vector3(0.0, -4.8 * px, 2.5 * px), Vector3(2.4 * px, 3.2 * px, 7.0 * px), Vector3.ZERO, 1, 1, steel, 0.84, 1.0) # trigger guard
		# 2) Hinged Twin-Barrel Assembly (pivots around Z = -5.5*px -> opens -0.96 rad revealing twin chambers!)
		_fp_barrel_hinge = Node3D.new()
		_fp_barrel_hinge.name = "BarrelHinge"
		_fp_barrel_hinge.position = Vector3(0.0, -1.5 * px, -5.5 * px) * sc_g
		fp_tool_holder.add_child(_fp_barrel_hinge)
		var bst := SurfaceTool.new(); bst.begin(Mesh.PRIMITIVE_TRIANGLES)
		# Left & Right side-by-side heavy Demogu-forged barrels
		HytaleAvatar._add_tool_box(bst, Vector3(-2.3 * px, 4.2 * px, -18.5 * px), Vector3(3.8 * px, 4.0 * px, 37.0 * px), Vector3.ZERO, 1, 1, steel, 0.90, 1.0)
		HytaleAvatar._add_tool_box(bst, Vector3( 2.3 * px, 4.2 * px, -18.5 * px), Vector3(3.8 * px, 4.0 * px, 37.0 * px), Vector3.ZERO, 1, 1, steel, 0.90, 1.0)
		# Oak forend handguard underneath barrels + iron barrel band
		HytaleAvatar._add_tool_box(bst, Vector3(0.0, 0.4 * px, -11.5 * px), Vector3(7.4 * px, 4.8 * px, 16.5 * px), Vector3.ZERO, 1, 0, wood.lightened(0.06), 0.86, 1.0)
		HytaleAvatar._add_tool_box(bst, Vector3(0.0, 3.2 * px, -27.0 * px), Vector3(8.6 * px, 5.8 * px, 3.6 * px), Vector3.ZERO, 1, 1, obs, 0.90, 1.0)
		# Glowing neon-magenta Demogu crystal top rib + glowing side vents + front iron sight bead!
		HytaleAvatar._add_tool_box(bst, Vector3(0.0, 6.6 * px, -17.5 * px), Vector3(2.2 * px, 1.6 * px, 31.0 * px), Vector3.ZERO, 0, 0, mag, 1.0, 1.0)
		HytaleAvatar._add_tool_box(bst, Vector3(-4.4 * px, 4.4 * px, -22.0 * px), Vector3(1.2 * px, 2.0 * px, 9.0 * px), Vector3.ZERO, 0, 0, Color("#FF88FF"), 1.0, 1.0)
		HytaleAvatar._add_tool_box(bst, Vector3( 4.4 * px, 4.4 * px, -22.0 * px), Vector3(1.2 * px, 2.0 * px, 9.0 * px), Vector3.ZERO, 0, 0, Color("#FF88FF"), 1.0, 1.0)
		HytaleAvatar._add_tool_box(bst, Vector3(0.0, 8.2 * px, -35.5 * px), Vector3(1.8 * px, 2.8 * px, 2.0 * px), Vector3.ZERO, 0, 0, Color("#FFE278"), 0.98, 1.0)
		var bmi := MeshInstance3D.new()
		bmi.mesh = bst.commit(); bmi.material_override = _fp_tools_mat; bmi.scale = Vector3.ONE * sc_g
		bmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_fp_barrel_hinge.add_child(bmi)

		# 3) Twin visible Brass/Crimson Shotgun Shells inside the open breech!
		var sh_mat := StandardMaterial3D.new()
		sh_mat.albedo_color = Color("#F2C242")
		sh_mat.roughness = 0.35
		sh_mat.emission_enabled = true; sh_mat.emission = Color("#FF4688"); sh_mat.emission_energy_multiplier = 0.35
		var sh_cyl := CylinderMesh.new(); sh_cyl.top_radius = 0.014; sh_cyl.bottom_radius = 0.014; sh_cyl.height = 0.072; sh_cyl.radial_segments = 8
		_fp_shell_l = MeshInstance3D.new(); _fp_shell_l.mesh = sh_cyl; _fp_shell_l.material_override = sh_mat
		_fp_shell_l.rotation.x = PI * 0.5; _fp_shell_l.position = Vector3(-2.3 * px, 4.2 * px, -1.6 * px) * sc_g
		_fp_shell_l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_fp_barrel_hinge.add_child(_fp_shell_l)
		_fp_shell_r = MeshInstance3D.new(); _fp_shell_r.mesh = sh_cyl; _fp_shell_r.material_override = sh_mat
		_fp_shell_r.rotation.x = PI * 0.5; _fp_shell_r.position = Vector3( 2.3 * px, 4.2 * px, -1.6 * px) * sc_g
		_fp_shell_r.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_fp_barrel_hinge.add_child(_fp_shell_r)

		# 4) Animated Left-Hand Shell Loader (slides brass+crimson shell directly into L then R chamber!)
		_fp_load_shell = Node3D.new(); _fp_load_shell.name = "LoadShell"; _fp_load_shell.visible = false
		var ls_brass := MeshInstance3D.new(); ls_brass.mesh = sh_cyl; ls_brass.material_override = sh_mat; ls_brass.rotation.x = PI * 0.5
		ls_brass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_fp_load_shell.add_child(ls_brass)
		var ls_hull := MeshInstance3D.new()
		var hc := CylinderMesh.new(); hc.top_radius = 0.0135; hc.bottom_radius = 0.0135; hc.height = 0.052; hc.radial_segments = 8
		var hm := StandardMaterial3D.new(); hm.albedo_color = Color("#D82848"); hm.emission_enabled = true; hm.emission = Color("#FF44AA"); hm.emission_energy_multiplier = 0.45
		ls_hull.mesh = hc; ls_hull.material_override = hm; ls_hull.rotation.x = PI * 0.5; ls_hull.position = Vector3(0.0, 0.0, -0.025)
		ls_hull.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_fp_load_shell.add_child(ls_hull)
		_fp_barrel_hinge.add_child(_fp_load_shell)

		# 5) Stylized Spiky Hytale Muzzle Flash (Photos 2 & 4!)
		_fp_muzzle_flash = Node3D.new(); _fp_muzzle_flash.name = "MuzzleFlash"
		_fp_muzzle_flash.position = Vector3(0.0, 4.4 * px, -38.5 * px) * sc_g
		_fp_muzzle_flash.visible = false
		var mf_mat := StandardMaterial3D.new()
		mf_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mf_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mf_mat.albedo_color = Color(1.0, 0.78, 0.24, 0.96)
		var mf_core := StandardMaterial3D.new()
		mf_core.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mf_core.albedo_color = Color(1.0, 0.96, 0.80, 1.0)
		for fi in range(6):
			var fm_mi := MeshInstance3D.new()
			var fb := BoxMesh.new(); fb.size = Vector3(0.26, 0.042, 0.042) if fi < 4 else Vector3(0.056, 0.056, 0.28)
			fm_mi.mesh = fb; fm_mi.material_override = mf_core if fi == 4 else mf_mat
			fm_mi.rotation.z = float(fi) * (PI * 0.25)
			fm_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_fp_muzzle_flash.add_child(fm_mi)
		_fp_muzzle_light = OmniLight3D.new()
		_fp_muzzle_light.light_color = Color("#FF9438"); _fp_muzzle_light.light_energy = 2.4; _fp_muzzle_light.omni_range = 7.5
		_fp_muzzle_flash.add_child(_fp_muzzle_light)
		_fp_barrel_hinge.add_child(_fp_muzzle_flash)

		fp_tool_holder.basis = Basis(Vector3.UP, 0.08) * Basis(Vector3.RIGHT, 0.04)
	elif kind == "staff":
		# HYTALE x TERRARIA DEMOGU CRYSTAL STAFF (Photos 3 & 5 — dark obsidian/slate prongs + golden collar + radiant violet core!)
		var obs := Color("#231D2E")
		HytaleAvatar._add_tool_box(st, Vector3(0.0, 12.0 * px, 0.0), Vector3(4.2 * px, 48.0 * px, 4.2 * px), Vector3.ZERO, 1, 1, obs, 0.84, 1.0)
		HytaleAvatar._add_tool_box(st, Vector3(0.0, 32.0 * px, 0.0), Vector3(6.8 * px, 4.4 * px, 6.8 * px), Vector3.ZERO, 0, 0, Color("#F6A428"), 0.96, 1.0)
		HytaleAvatar._add_tool_box(st, Vector3(0.0, 37.0 * px, 0.0), Vector3(5.8 * px, 3.0 * px, 5.8 * px), Vector3.ZERO, 0, 0, Color("#E45E22"), 0.96, 1.0)
		# Sculpted dark iron-slate prongs cradling the crystal (exact Photo 5 contrast!)
		HytaleAvatar._add_tool_box(st, Vector3(-6.2 * px, 45.0 * px, 0.0), Vector3(4.4 * px, 15.0 * px, 5.0 * px), Vector3(0.0, 0.0,  0.28), 1, 1, Color("#3B4252"), 0.88, 1.0)
		HytaleAvatar._add_tool_box(st, Vector3( 6.2 * px, 47.0 * px, 0.0), Vector3(4.0 * px, 18.0 * px, 4.8 * px), Vector3(0.0, 0.0, -0.24), 1, 1, Color("#3B4252"), 0.88, 1.0)
		HytaleAvatar._add_tool_box(st, Vector3(0.0, 56.0 * px, 0.0), Vector3(3.2 * px, 9.0 * px, 3.8 * px), Vector3(0.12, 0.0, 0.0), 1, 1, Color("#485064"), 0.90, 1.0)
		# Spinning luminous Demogu Abyssal Crystal Core cradled cleanly between prongs!
		_fp_staff_core = Node3D.new(); _fp_staff_core.name = "StaffCore"
		_fp_staff_core.position = Vector3(0.0, 45.5 * px, 0.0) * 0.54
		var cst := SurfaceTool.new(); cst.begin(Mesh.PRIMITIVE_TRIANGLES)
		HytaleAvatar._add_tool_box(cst, Vector3.ZERO, Vector3(8.0 * px, 11.2 * px, 8.0 * px), Vector3(0.24, PI * 0.25, 0.20), 0, 0, Color("#FF44FF"), 1.0, 1.0)
		var cmat := StandardMaterial3D.new()
		cmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		cmat.albedo_color = Color("#FF64FF")
		var cmi := MeshInstance3D.new(); cmi.mesh = cst.commit(); cmi.material_override = cmat; cmi.scale = Vector3.ONE * 0.54
		cmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_fp_staff_core.add_child(cmi)
		var sl := OmniLight3D.new(); sl.light_color = Color("#D84EFF"); sl.light_energy = 0.65; sl.omni_range = 6.5; sl.position = Vector3(0.0, 0.02, -0.14)
		_fp_staff_core.add_child(sl)
		fp_tool_holder.add_child(_fp_staff_core)
		fp_tool_holder.basis = Basis(Vector3.UP, -0.18) * Basis(Vector3.RIGHT, -0.14)
	elif kind == "slingshot":
		# COMPACT ARTICULATED ELASTIC SLINGSHOT (Wood or Demogu — 100% framed in 1P!)
		var is_dm := mid.ends_with("_demogu")
		var fc := Color("#2B2238") if is_dm else Color("#8C5A32")
		var bc := Color("#F042FF") if is_dm else Color("#D8A866")
		HytaleAvatar._add_tool_box(st, Vector3(0.0, 1.5 * px, 0.0), Vector3(3.8 * px, 12.0 * px, 3.8 * px), Vector3.ZERO, 1, 1 if is_dm else 0, fc, 0.85, 1.0)
		HytaleAvatar._add_tool_box(st, Vector3(-5.8 * px, 11.2 * px, 0.0), Vector3(3.2 * px, 12.5 * px, 3.2 * px), Vector3(0.0, 0.0,  0.48), 1, 1 if is_dm else 0, fc, 0.88, 1.0)
		HytaleAvatar._add_tool_box(st, Vector3( 5.8 * px, 11.2 * px, 0.0), Vector3(3.2 * px, 12.5 * px, 3.2 * px), Vector3(0.0, 0.0, -0.48), 1, 1 if is_dm else 0, fc, 0.88, 1.0)
		if is_dm:
			HytaleAvatar._add_tool_box(st, Vector3(-9.0 * px, 16.5 * px, 0.0), Vector3(3.4 * px, 3.4 * px, 3.4 * px), Vector3(0.0, 0.0, PI * 0.25), 0, 0, bc, 1.0, 1.0)
			HytaleAvatar._add_tool_box(st, Vector3( 9.0 * px, 16.5 * px, 0.0), Vector3(3.4 * px, 3.4 * px, 3.4 * px), Vector3(0.0, 0.0, PI * 0.25), 0, 0, bc, 1.0, 1.0)
		var bmat := StandardMaterial3D.new(); bmat.albedo_color = bc
		if is_dm:
			bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		var bmesh := BoxMesh.new(); bmesh.size = Vector3(0.011, 0.011, 0.14)
		_fp_sling_band_l = Node3D.new(); _fp_sling_band_l.position = Vector3(-8.8 * px, 16.0 * px, 0.0) * 0.54
		var blm := MeshInstance3D.new(); blm.mesh = bmesh; blm.material_override = bmat; blm.position = Vector3(0.0, 0.0, 0.07)
		blm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_fp_sling_band_l.add_child(blm); fp_tool_holder.add_child(_fp_sling_band_l)
		_fp_sling_band_r = Node3D.new(); _fp_sling_band_r.position = Vector3( 8.8 * px, 16.0 * px, 0.0) * 0.54
		var brm := MeshInstance3D.new(); brm.mesh = bmesh; brm.material_override = bmat; brm.position = Vector3(0.0, 0.0, 0.07)
		brm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_fp_sling_band_r.add_child(brm); fp_tool_holder.add_child(_fp_sling_band_r)
		_fp_sling_pouch = Node3D.new(); _fp_sling_pouch.position = Vector3(0.0, 15.8 * px, 1.8 * px) * 0.54
		var pm := MeshInstance3D.new()
		var pb := BoxMesh.new(); pb.size = Vector3(0.042, 0.042, 0.042)
		var pmat := StandardMaterial3D.new(); pmat.albedo_color = Color("#FF72FF") if is_dm else Color("#9AA4B2")
		if is_dm: pmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		pm.mesh = pb; pm.material_override = pmat; pm.rotation = Vector3(0.4, 0.7, 0.3)
		pm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_fp_sling_pouch.add_child(pm); fp_tool_holder.add_child(_fp_sling_pouch)
		fp_tool_holder.basis = Basis(Vector3.UP, 0.24) * Basis(Vector3.RIGHT, 0.08)
	elif mid == "torch" or mid == "demogu_torch":
		var is_dm := (mid == "demogu_torch")
		HytaleAvatar._add_tool_box(st, Vector3(0.0, 8.0 * px, 0.0), Vector3(4.4 * px, 30.0 * px, 4.4 * px), Vector3.ZERO, 1, 1 if is_dm else 0, Color("#3A2A4E") if is_dm else Color(0.92, 0.80, 0.68), 0.82, 1.0)
		HytaleAvatar._add_tool_box(st, Vector3(0.0, 21.0 * px, 0.0), Vector3(5.6 * px, 4.2 * px, 5.6 * px), Vector3.ZERO, 1, 1, Color("#4E4A46"), 0.86, 1.0)
		if is_dm:
			HytaleAvatar._add_tool_box(st, Vector3(0.0, 28.0 * px, 0.0), Vector3(7.0 * px, 9.5 * px, 7.0 * px), Vector3(0.0, PI * 0.25, 0.0), 0, 0, Color("#F046FF"), 1.0, 1.0)
		else:
			var fm := ShaderMaterial.new()
			fm.shader = load("res://shaders/cozy_fire.gdshader")
			fm.set_shader_parameter("pixel_steps", 12.0)
			for ry in [0.0, PI * 0.5]:
				var fq := QuadMesh.new(); fq.size = Vector2(11.0 * px, 15.0 * px)
				var fmi := MeshInstance3D.new(); fmi.mesh = fq; fmi.material_override = fm; fmi.position = Vector3(0.0, 29.0 * px, 0.0); fmi.rotation.y = ry
				fmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				fp_tool_holder.add_child(fmi)
		var tl := OmniLight3D.new()
		tl.position = Vector3(0.0, 30.0 * px, -4.0 * px)
		tl.light_color = Color("#C45CFF") if is_dm else Color(1.0, 0.58, 0.22)
		tl.light_energy = 1.15 if is_dm else 1.65
		tl.omni_range = 10.0
		tl.omni_attenuation = 1.95
		fp_tool_holder.add_child(tl)
		fp_tool_holder.basis = Basis(Vector3.RIGHT, 0.14)
	elif kind == "potion" or kind == "throwable":
		# Colored faceted glass potion / throwable flask with wooden cork!
		HytaleAvatar._add_tool_box(st, Vector3(0.0, 4.5 * px, 0.0), Vector3(11.0 * px, 12.0 * px, 11.0 * px), Vector3.ZERO, 0, 0, blade_c, 0.94, 1.0)
		HytaleAvatar._add_tool_box(st, Vector3(0.0, 12.0 * px, 0.0), Vector3(5.6 * px, 5.2 * px, 5.6 * px), Vector3.ZERO, 1, 0, Color("#D8BA88"), 0.88, 1.0)
		fp_tool_holder.basis = Basis.IDENTITY
	elif kind == "food":
		HytaleAvatar._add_tool_box(st, Vector3(0.0, 5.0 * px, 0.0), Vector3(13.0 * px, 7.2 * px, 10.5 * px), Vector3(0.12, 0.3, 0.0), 0, 0, blade_c, 0.90, 1.0)
		fp_tool_holder.basis = Basis(Vector3.UP, 0.25)
	else:
		HytaleAvatar._add_tool_box(st, Vector3(0.0, 6.0 * px, 0.0), Vector3(14.0 * px, 14.0 * px, 14.0 * px), Vector3.ZERO, 1, 0 if mid in ["wood", "oak_planks", "workbench", "chest", "dirt"] else 1, blade_c, 0.88, 1.0)
		fp_tool_holder.basis = Basis(Vector3.UP, 0.45)

	var tool_mesh := st.commit()
	var mi := MeshInstance3D.new()
	mi.mesh = tool_mesh
	var mat_use := _fp_tools_mat
	if glow_amt > 0.30 and kind != "staff" and kind != "shotgun" and kind != "slingshot" and _fp_tools_mat != null:
		var gm := _fp_tools_mat.duplicate() as ShaderMaterial
		gm.set_shader_parameter("preview_lit", maxf(0.45, glow_amt))
		mat_use = gm
	mi.material_override = mat_use
	mi.scale = Vector3.ONE * (0.62 if kind == "shotgun" else 0.54)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fp_tool_holder.add_child(mi)
	_add_fp_occluder(fp_tool_holder, tool_mesh, Vector3.ZERO, mi.scale)
	_fp_tool_base_basis = fp_tool_holder.basis

func _build_particles() -> void:
	var dm := StandardMaterial3D.new()
	dm.albedo_color = Color(0.84, 0.80, 0.66, 0.82)
	dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var b := BoxMesh.new(); b.size = Vector3(0.14, 0.14, 0.14)

	dust_particles = CPUParticles3D.new()
	dust_particles.mesh = b
	dust_particles.material_override = dm
	dust_particles.amount = 14
	dust_particles.lifetime = 0.40
	dust_particles.emitting = false
	dust_particles.direction = Vector3(0.0, 1.0, 0.0)
	dust_particles.spread = 58.0
	dust_particles.initial_velocity_min = 1.2
	dust_particles.initial_velocity_max = 3.0
	dust_particles.gravity = Vector3(0.0, -5.0, 0.0)
	add_child(dust_particles)

	var sm := StandardMaterial3D.new()
	sm.albedo_color = Color(0.62, 0.90, 0.98, 0.86)
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	splash_particles = CPUParticles3D.new()
	splash_particles.mesh = b
	splash_particles.material_override = sm
	splash_particles.amount = 16
	splash_particles.lifetime = 0.45
	splash_particles.emitting = false
	splash_particles.direction = Vector3(0.0, 1.0, 0.0)
	splash_particles.spread = 65.0
	splash_particles.initial_velocity_min = 1.6
	splash_particles.initial_velocity_max = 4.0
	splash_particles.gravity = Vector3(0.0, -8.5, 0.0)
	add_child(splash_particles)

func sync_shadow_map(_world: Node) -> void:
	pass # Uses real DirectionalLight3D shadows now!

func set_joystick_input(vec: Vector2) -> void:
	move_input = vec

func rotate_camera(dx: float, dy: float) -> void:
	if controls_locked:
		return
	var s := 0.0072 * cam_sensitivity
	cam_yaw = wrapf(cam_yaw - dx * s, -PI, PI)
	var pitch_min := deg_to_rad(-88.0) if first_person else deg_to_rad(-74.0)
	var pitch_max := deg_to_rad(88.0) if first_person else deg_to_rad(62.0)
	cam_pitch = clampf(cam_pitch - dy * s, pitch_min, pitch_max)
	# Subtle inertial lag on First-Person weapon viewmodel!
	_fp_sway_target = (_fp_sway_target + Vector2(-dx, -dy) * 0.0012).limit_length(0.065)

func set_sitting(active: bool) -> void:
	is_sitting = active
	if active:
		velocity = Vector3.ZERO

func toggle_sit() -> void:
	set_sitting(not is_sitting)

func set_jump_held(held: bool) -> void:
	jump_held = held
	if held:
		request_jump()

func request_jump() -> void:
	if controls_locked:
		return
	if riding_cart:
		cart_jump_requested.emit()
		return
	if is_sitting:
		is_sitting = false
	if _climbing:
		# Kick off the wall upward & slightly backward!
		_climbing = false
		velocity = _climb_normal * 4.5 + Vector3(0.0, JUMP_VELOCITY * 0.88, 0.0)
		return
	_jump_buf_t = 0.18

func request_dash() -> void:
	# Combat Dodge-Roll (replaces old rock dash!)
	if controls_locked or _mantling or _climbing:
		return
	if _roll_cd > 0.0 or stamina < 18.0:
		return
	stamina = maxf(0.0, stamina - 20.0)
	_stamina_regen_delay = 0.65
	_roll_t = 0.42
	_roll_cd = 0.72
	var fwd := Vector3(sin(_facing_yaw), 0.0, cos(_facing_yaw)).normalized()
	_roll_dir = fwd
	dust_particles.emitting = true
	dashed.emit(global_position)

func apply_buff(buff_id: String, dur: float) -> void:
	if buff_id.is_empty() or dur <= 0.0:
		return
	active_buffs[buff_id] = maxf(float(active_buffs.get(buff_id, 0.0)), dur)

func has_buff(buff_id: String) -> bool:
	return float(active_buffs.get(buff_id, 0.0)) > 0.0

func get_buff_def_bonus() -> int:
	var b := 0
	if has_buff("ironskin"): b += 12
	if has_buff("well_fed"): b += 4
	return b

func get_buff_speed_mult() -> float:
	var m := 1.0
	if has_buff("swiftness"): m *= 1.38
	if has_buff("well_fed"):  m *= 1.12
	return m

func _get_sword_arc_color(kind: int) -> Color:
	if _equipped_mesh_id.contains("demogu"):
		return Color(0.95, 0.30, 1.0, 0.94)
	if kind == 3 or kind == 6:
		return Color(1.0, 0.85, 0.36, 0.90)
	if _equipped_mesh_id.contains("demonite"):
		return Color(0.76, 0.46, 1.0, 0.86)
	if _equipped_mesh_id.contains("crimtane"):
		return Color(1.0, 0.38, 0.42, 0.86)
	if _equipped_mesh_id.contains("gold") or _equipped_mesh_id.contains("copper"):
		return Color(1.0, 0.88, 0.58, 0.84)
	return Color(0.88, 0.96, 1.0, 0.84)

func trigger_fp_swing(kind: int, dur := 0.30, arc_col := Color(-1.0, 0.0, 0.0, 0.0)) -> void:
	fp_swing_kind = kind
	fp_swing_dur = maxf(dur, 0.10)
	fp_swing_t = fp_swing_dur
	if kind == 8:
		_shotgun_ejected_flag = false
	if _fp_slash_mat != null:
		var c := arc_col if arc_col.r >= 0.0 else _get_sword_arc_color(kind)
		_fp_slash_mat.albedo_color = Color(c.r, c.g, c.b, 0.0)

func start_shotgun_reload() -> void:
	if fp_swing_kind == 8 and fp_swing_t > 0.0:
		return
	_shotgun_ejected_flag = false
	trigger_fp_swing(8, 1.48)
	_attack_cd = 1.48

func trigger_hitstop(dur := 0.045) -> void:
	_fp_hitstop_t = maxf(_fp_hitstop_t, dur)

func add_camera_punch(strength: float) -> void:
	_cam_shake = maxf(_cam_shake, clampf(strength, 0.0, 0.65))

func request_attack(continuous_mine := false) -> void:
	if controls_locked or avatar == null or _attack_cd > 0.0:
		return
	var info: Dictionary = GameData.ITEMS.get(_equipped_mesh_id, {})
	var wkind := String(info.get("kind", ""))
	if wkind == "shotgun":
		if fp_swing_kind == 8 and fp_swing_t > 0.0:
			return
		var aim_g := get_aim_origin_and_dir()
		if shotgun_ammo <= 0:
			start_shotgun_reload()
			return
		shotgun_ammo -= 1
		_attack_cd = 0.42
		_fp_muzzle_t = 0.09
		_cam_shake = maxf(_cam_shake, 0.34)
		trigger_fp_swing(7, 0.36)
		avatar.trigger_attack(4, Color("#FF88FF"))
		ranged_weapon_fired.emit(_equipped_mesh_id, aim_g[0] as Vector3, aim_g[1] as Vector3)
		return
	elif wkind == "staff":
		var mcost := float(info.get("mana_cost", 16))
		if stamina < mcost:
			return
		stamina = maxf(0.0, stamina - mcost)
		_stamina_regen_delay = 0.55
		_attack_cd = 0.42
		var aim_s := get_aim_origin_and_dir()
		_cam_shake = maxf(_cam_shake, 0.14)
		trigger_fp_swing(9, 0.40)
		avatar.trigger_attack(4, Color("#F046FF"))
		ranged_weapon_fired.emit(_equipped_mesh_id, aim_s[0] as Vector3, aim_s[1] as Vector3)
		return
	elif wkind == "slingshot":
		_attack_cd = 0.52
		var aim_sl := get_aim_origin_and_dir()
		_cam_shake = maxf(_cam_shake, 0.10)
		trigger_fp_swing(10, 0.48)
		avatar.trigger_attack(1, Color("#E848FF"))
		ranged_weapon_fired.emit(_equipped_mesh_id, aim_sl[0] as Vector3, aim_sl[1] as Vector3)
		return
	elif wkind == "throwable":
		_attack_cd = 0.48
		var aim_th := get_aim_origin_and_dir()
		trigger_fp_swing(12, 0.38)
		avatar.trigger_attack(3, Color("#FF9844"))
		ranged_weapon_fired.emit(_equipped_mesh_id, aim_th[0] as Vector3, aim_th[1] as Vector3)
		return

	var is_sword := _equipped_mesh_id.begins_with("sword_")
	if continuous_mine and not is_sword:
		_attack_cd = 0.25
		var aim_m := get_aim_origin_and_dir()
		trigger_fp_swing(4, 0.26)
		avatar.trigger_mine_swing()
		mine_action_requested.emit(aim_m[0] as Vector3, aim_m[1] as Vector3)
		return
	_combo_step = (_combo_step % 3) + 1
	_combo_reset_t = 0.96
	_attack_cd = 0.38 if _combo_step == 3 else 0.27
	var aim := get_aim_origin_and_dir()
	var orig: Vector3 = aim[0]
	var fwd: Vector3 = aim[1]
	if not first_person:
		_facing_yaw = atan2(fwd.x, fwd.z)
	# Subtle grounded footwork step on Hit 3 only — NEVER shoves player awkwardly past mobs!
	var step_dir := Vector3(fwd.x, 0.0, fwd.z)
	if step_dir.length_squared() > 0.001 and is_sword and _combo_step == 3:
		_knock_vel += step_dir.normalized() * 0.85
	hunger = maxf(0.0, hunger - (0.35 if is_sword else 0.20))
	_cam_shake = maxf(_cam_shake, 0.16 if _combo_step == 3 else 0.07)
	var mult := 1.75 if _combo_step == 3 else 1.0
	var kb := float(info.get("kb", 4.2)) * (1.75 if _combo_step == 3 else 1.0)
	var trail_c := _get_sword_arc_color(_combo_step)
	var sw_dur := 0.42 if _combo_step == 3 else (0.34 if _combo_step == 2 else 0.32)
	trigger_fp_swing(_combo_step if is_sword else 4, sw_dur if is_sword else 0.26, trail_c)
	if is_sword:
		avatar.trigger_attack(_combo_step, trail_c)
	else:
		avatar.trigger_mine_swing()
	# Arm hit detection to fire right when the blade sweeps across the crosshair (u >= 0.28 / 0.34)!
	_pending_melee = {
		"armed": true,
		"trigger_u": 0.34 if _combo_step == 3 else 0.28,
		"fallback_t": sw_dur * (0.34 if _combo_step == 3 else 0.28),
		"mult": mult,
		"reach": 4.2 if _equipped_mesh_id.ends_with("_demogu") else (3.7 if is_sword else 3.0),
		"combo": _combo_step,
		"kb": kb,
		"is_sword": is_sword,
	}
	if not is_sword:
		mine_action_requested.emit(orig, fwd)

func _fire_pending_melee() -> void:
	if not bool(_pending_melee.get("armed", false)):
		return
	_pending_melee["armed"] = false
	var aim := get_aim_origin_and_dir()
	melee_attack_executed.emit(
		aim[0] as Vector3,
		aim[1] as Vector3,
		float(_pending_melee.get("mult", 1.0)),
		float(_pending_melee.get("reach", 3.6)),
		int(_pending_melee.get("combo", 1)),
		float(_pending_melee.get("kb", 4.0))
	)

func request_use_place() -> void:
	if controls_locked:
		return
	var info: Dictionary = GameData.ITEMS.get(_equipped_mesh_id, {})
	var wkind := String(info.get("kind", ""))
	if wkind == "shotgun" and shotgun_ammo < shotgun_max_ammo:
		start_shotgun_reload()
		return
	var aim := get_aim_origin_and_dir()
	if wkind == "potion" or wkind == "food":
		trigger_fp_swing(11, 0.44)
	elif wkind == "throwable":
		trigger_fp_swing(12, 0.38)
		ranged_weapon_fired.emit(_equipped_mesh_id, aim[0] as Vector3, aim[1] as Vector3)
		return
	else:
		trigger_fp_swing(5, 0.20)
	use_action_requested.emit(aim[0] as Vector3, aim[1] as Vector3)

func toggle_crouch() -> void:
	crouch_held = not crouch_held

func toggle_fly_mode() -> void:
	fly_mode = not fly_mode
	_climbing = false
	_mantling = false
	velocity = Vector3.ZERO

func _read_keyboard_input() -> Vector2:
	if controls_locked:
		return Vector2.ZERO
	var v := Vector2.ZERO
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP): v.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN): v.y += 1.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT): v.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT): v.x += 1.0
	return v.normalized() if v.length() > 1.0 else v

func _is_voxel_solid_at(wx: int, wy: int, wz: int) -> bool:
	if world_ref != null and world_ref.has_method("get_voxel_world"):
		var vid: int = int(world_ref.call("get_voxel_world", wx, wy, wz))
		return VoxelIds.is_solid(vid)
	return wy < floori(_sample_h(float(wx) + 0.5, float(wz) + 0.5))

func _is_voxel_fluid_at(wx: int, wy: int, wz: int) -> bool:
	if world_ref != null and world_ref.has_method("get_voxel_world"):
		return VoxelIds.is_fluid(int(world_ref.call("get_voxel_world", wx, wy, wz)))
	return false

func _is_voxel_water_at(wx: int, wy: int, wz: int) -> bool:
	if world_ref != null and world_ref.has_method("get_voxel_world"):
		return int(world_ref.call("get_voxel_world", wx, wy, wz)) == VoxelIds.WATER
	return false

func _is_in_lava_at(pos: Vector3) -> bool:
	if world_ref != null and world_ref.has_method("get_voxel_world"):
		var v0 := int(world_ref.call("get_voxel_world", floori(pos.x), floori(pos.y + 0.25), floori(pos.z)))
		var v1 := int(world_ref.call("get_voxel_world", floori(pos.x), floori(pos.y - 0.15), floori(pos.z)))
		return v0 == VoxelIds.LAVA or v1 == VoxelIds.LAVA
	return false

func _collides_voxel_aabb(pos: Vector3, r := 0.32, h := 1.72) -> bool:
	var x0: int = floori(pos.x - r)
	var x1: int = floori(pos.x + r)
	var y0: int = floori(pos.y + 0.02)
	var y1: int = floori(pos.y + h)
	var z0: int = floori(pos.z - r)
	var z1: int = floori(pos.z + r)
	for y in range(y0, y1 + 1):
		for z in range(z0, z1 + 1):
			for x in range(x0, x1 + 1):
				if _is_voxel_solid_at(x, y, z):
					return true
	return false

func _physics_process(delta: float) -> void:
	_roll_cd = maxf(0.0, _roll_cd - delta)
	_jump_buf_t = maxf(0.0, _jump_buf_t - delta)
	_stamina_regen_delay = maxf(0.0, _stamina_regen_delay - delta)
	_lava_burn_cd = maxf(0.0, _lava_burn_cd - delta)

	# Tick active potion & food buffs + passive Regen!
	for bk in active_buffs.keys():
		var rem := float(active_buffs[bk]) - delta
		if rem <= 0.0:
			active_buffs.erase(bk)
		else:
			active_buffs[bk] = rem
	if has_buff("regen") and hp < max_hp:
		hp = minf(max_hp, hp + delta * 5.2)
	elif has_buff("well_fed") and hp < max_hp:
		hp = minf(max_hp, hp + delta * 1.8)

	# Damped landing dip spring (gives grounded physical touchdown without motion sickness!)
	var spring_f := -180.0 * _land_dip - 22.0 * _land_dip_vel
	_land_dip_vel += spring_f * delta
	_land_dip = clampf(_land_dip + _land_dip_vel * delta, -0.22, 0.06)

	if controls_locked or is_dead:
		velocity = Vector3.ZERO
		if avatar != null and not is_dead:
			avatar.update_animation("preview", 0.0, delta)
		return

	# Fire synced melee hit in 3rd-person (or fallback if 1P swing ended)
	if bool(_pending_melee.get("armed", false)):
		_pending_melee["fallback_t"] = float(_pending_melee.get("fallback_t", 0.0)) - delta
		if (not first_person or fp_swing_t <= 0.0) and float(_pending_melee["fallback_t"]) <= 0.0:
			_fire_pending_melee()

	# Survival Hunger tick (only during active survival gameplay, gentle fair drain!)
	if not fly_mode:
		var h_spd_cur := Vector2(velocity.x, velocity.z).length()
		var h_drain := 0.035
		if h_spd_cur > 5.8:
			h_drain = 0.28
		elif h_spd_cur > 0.35:
			h_drain = 0.11
		hunger = maxf(0.0, hunger - h_drain * delta)
		if hunger >= 80.0 and hp < max_hp and not has_buff("regen"):
			hp = minf(max_hp, hp + delta * 1.15)
		elif hunger <= 0.0:
			_starve_tick_t += delta
			if _starve_tick_t >= 2.2:
				_starve_tick_t = 0.0
				take_damage(3, "Fome")
		else:
			_starve_tick_t = 0.0

	# Lava hazard check (mitigated completely by Potion Anti-Lava!)
	if not fly_mode and not riding_cart and _is_in_lava_at(position) and _lava_burn_cd <= 0.0:
		_lava_burn_cd = 0.65
		if not has_buff("fire_res"):
			take_damage(12, "Lava Abissal", Vector3(0.0, 1.0, 0.0))

	if riding_cart:
		_invuln_t = maxf(0.0, _invuln_t - delta)
		_attack_cd = maxf(0.0, _attack_cd - delta)
		_cam_shake = maxf(0.0, _cam_shake - delta * 2.8)
		if _combo_reset_t > 0.0:
			_combo_reset_t -= delta
			if _combo_reset_t <= 0.0:
				_combo_step = 0
		if _stamina_regen_delay <= 0.0 and stamina < max_stamina:
			stamina = minf(max_stamina, stamina + 24.0 * delta)
		if shadow_disc != null:
			shadow_disc.visible = false
		_apply_camera_visibility()
		_update_fp_viewmodel(delta, velocity.length(), "sit")
		_update_camera_transform()
		if avatar != null:
			avatar.set_blocking(block_held)
			avatar.update_animation("sit", 0.0, delta)
		vitals_changed.emit(hp, max_hp, stamina, max_stamina)
		hunger_changed.emit(hunger, max_hunger)
		return

	var kb := _read_keyboard_input()
	var inp := move_input if move_input.length() > 0.05 else kb
	var want_sprint := (sprint_held or Input.is_key_pressed(KEY_SHIFT) or move_input.length() > 0.86) and not crouch_held and stamina > 4.0 and hunger > 12.0
	var want_crouch := crouch_held or Input.is_key_pressed(KEY_C) or Input.is_key_pressed(KEY_CTRL)
	var sea := float(WorldGenContext.SEA_LEVEL)

	var cam_fwd := Vector3(-sin(cam_yaw), 0.0, -cos(cam_yaw)).normalized()
	var cam_right := Vector3(cos(cam_yaw), 0.0, -sin(cam_yaw)).normalized()
	var wish_dir := cam_right * inp.x - cam_fwd * inp.y
	if wish_dir.length() > 1.0:
		wish_dir = wish_dir.normalized()

	var anim_state := "idle"
	var climb_vec := Vector2.ZERO
	var roll_u := 0.0
	var mantle_u := 0.0

	# --- 1. ACTIVE LEDGE MANTLE (only triggered intentionally by Jump + Forward!) ---
	if _mantling:
		_mantle_t += delta / _mantle_dur
		mantle_u = clampf(_mantle_t, 0.0, 1.0)
		var horiz_u := smoothstep(0.32, 1.0, mantle_u)
		var vert_u := smoothstep(0.0, 0.72, mantle_u)
		position = Vector3(
			lerpf(_mantle_from.x, _mantle_to.x, horiz_u),
			lerpf(_mantle_from.y, _mantle_to.y, vert_u),
			lerpf(_mantle_from.z, _mantle_to.z, horiz_u)
		)
		velocity = Vector3.ZERO
		anim_state = "mantle"
		if mantle_u >= 1.0:
			_mantling = false
			position = _mantle_to
	# --- 2. FLY MODE (Creative / Explorer flight) ---
	elif fly_mode:
		var v_up := 0.0
		if jump_held or Input.is_key_pressed(KEY_SPACE): v_up += 1.0
		if want_crouch or Input.is_key_pressed(KEY_SHIFT): v_up -= 1.0
		velocity = velocity.lerp(wish_dir * FLY_SPEED + Vector3(0.0, v_up * 24.0, 0.0), 1.0 - exp(-7.0 * delta))
		position += velocity * delta
		if wish_dir.length() > 0.1:
			_facing_yaw = lerp_angle(_facing_yaw, atan2(wish_dir.x, wish_dir.z), 1.0 - exp(-8.0 * delta))
		anim_state = "fall"
	# --- 3. TRUE 3D VOXEL GROUND / AIR / CAVE / SWIM / ROLL MOVEMENT ---
	else:
		_climbing = false
		var feet_water := _is_voxel_water_at(floori(position.x), floori(position.y + 0.18), floori(position.z))
		var waist_water := _is_voxel_water_at(floori(position.x), floori(position.y + 0.65), floori(position.z))
		var head_water := _is_voxel_water_at(floori(position.x), floori(position.y + 1.52), floori(position.z))
		var in_water := waist_water or (feet_water and head_water)
		if head_water != _was_underwater:
			_was_underwater = head_water
			underwater_changed.emit(head_water)
		var on_ground := (not in_water) and is_on_floor_voxel()

		if on_ground:
			_coyote_t = 0.14
		else:
			_coyote_t = maxf(0.0, _coyote_t - delta)

		if _roll_t > 0.0:
			_roll_t = maxf(0.0, _roll_t - delta)
			roll_u = 1.0 - (_roll_t / 0.42)
			velocity.x = _roll_dir.x * ROLL_SPEED
			velocity.z = _roll_dir.z * ROLL_SPEED
			anim_state = "roll"
		else:
			var tgt_spd := (CROUCH_SPEED if want_crouch else (SPRINT_SPEED if want_sprint else WALK_SPEED)) * get_buff_speed_mult()
			if in_water:
				tgt_spd = (WALK_SPEED * 0.92 if want_sprint else WALK_SPEED * 0.72) * get_buff_speed_mult()
			elif feet_water:
				tgt_spd *= 0.86
			var has_wish := wish_dir.length() > 0.08
			var accel := (24.0 if has_wish else 38.0) if on_ground else (9.5 if in_water else 6.5)
			var ak := 1.0 - exp(-accel * delta)
			velocity.x = lerpf(velocity.x, wish_dir.x * tgt_spd, ak)
			velocity.z = lerpf(velocity.z, wish_dir.z * tgt_spd, ak)
			if on_ground and not has_wish and Vector2(velocity.x, velocity.z).length() < 0.16:
				velocity.x = 0.0
				velocity.z = 0.0

			if has_wish:
				_facing_yaw = lerp_angle(_facing_yaw, atan2(wish_dir.x, wish_dir.z), 1.0 - exp(-14.0 * delta))
				if want_sprint and on_ground:
					stamina = maxf(0.0, stamina - 11.0 * delta)
					_stamina_regen_delay = 0.55

		# Apply horizontal movement with separate-axis 3D Voxel AABB collision!
		var dx := (velocity.x + _knock_vel.x) * delta
		var dz := (velocity.z + _knock_vel.z) * delta
		var blocked_xz := false

		if absf(dx) > 0.0001:
			var try_x := Vector3(position.x + dx, position.y, position.z)
			if not _collides_voxel_aabb(try_x):
				position.x = try_x.x
			else:
				blocked_xz = true
				velocity.x = 0.0

		if absf(dz) > 0.0001:
			var try_z := Vector3(position.x, position.y, position.z + dz)
			if not _collides_voxel_aabb(try_z):
				position.z = try_z.z
			else:
				blocked_xz = true
				velocity.z = 0.0

		# Solid Tree Trunk collision (push smoothly around bark!)
		if world_ref != null and world_ref.has_method("push_out_of_tree_trunks"):
			var pushed: Vector3 = world_ref.call("push_out_of_tree_trunks", position, 0.34)
			position.x = pushed.x
			position.z = pushed.z

		# Intentional Jump-Mantle ONLY: requires Jump pressed/held + forward push + NOT looking steeply down!
		var want_mantle := (_jump_buf_t > 0.0 or jump_held or Input.is_key_pressed(KEY_SPACE)) and cam_pitch > -0.58
		if blocked_xz and not in_water and auto_climb_enabled and want_mantle and wish_dir.length() > 0.35 and _roll_t <= 0.0:
			var probe_n := wish_dir.normalized()
			var px_i := floori(position.x + probe_n.x * 0.68)
			var pz_i := floori(position.z + probe_n.z * 0.68)
			var cur_y := floori(position.y)
			var ledge_y := -1
			for dy_l in range(1, 3):
				var ty := cur_y + dy_l
				if not _is_voxel_solid_at(px_i, ty, pz_i) and not _is_voxel_solid_at(px_i, ty + 1, pz_i):
					if _is_voxel_solid_at(px_i, ty - 1, pz_i):
						ledge_y = ty
						break
			if ledge_y > 0:
				var rise := float(ledge_y) - position.y
				if rise > 0.45 and rise <= 2.15:
					_jump_buf_t = 0.0
					_start_mantle(Vector3(float(px_i) + 0.5, float(ledge_y), float(pz_i) + 0.5))

		# Vertical physics with true voxel floor & ceiling collision (WORKS IN AIR AND CRYSTAL WATER!)
		if not _mantling:
			if in_water:
				_was_airborne = false
				var jump_pressed_w := jump_held or Input.is_key_pressed(KEY_SPACE) or _jump_buf_t > 0.0
				var near_surface := (not head_water) and (position.y >= sea - 1.35)
				if jump_pressed_w:
					_jump_buf_t = 0.0
					if near_surface and (blocked_xz or not _is_voxel_water_at(floori(position.x), floori(position.y + 1.25), floori(position.z))):
						# Effortless shore-vault hop cleanly onto 1-block riverbanks!
						velocity.y = 8.4
					else:
						velocity.y = lerpf(velocity.y, 4.8, 1.0 - exp(-10.0 * delta))
				elif want_crouch or (wish_dir.length() > 0.25 and cam_pitch < -0.42):
					# Free 3D underwater diving!
					velocity.y = lerpf(velocity.y, -4.0, 1.0 - exp(-9.0 * delta))
				else:
					# Gentle natural buoyancy keeping head above ripples when relaxing at surface
					var target_vy := -0.45 if head_water else (0.55 if position.y < sea - 0.92 else -0.35)
					velocity.y = lerpf(velocity.y, target_vy, 1.0 - exp(-6.0 * delta))
				var dy_w := velocity.y * delta
				var try_yw := Vector3(position.x, position.y + dy_w, position.z)
				if not _collides_voxel_aabb(try_yw):
					position.y = try_yw.y
				else:
					velocity.y = 0.0
				anim_state = "swim"
			else:
				if (_jump_buf_t > 0.0 or jump_held) and _coyote_t > 0.0:
					_jump_buf_t = 0.0
					_coyote_t = 0.0
					velocity.y = JUMP_VELOCITY
					dust_particles.emitting = true
				velocity.y = maxf(velocity.y - GRAVITY * delta, -42.0)
				var dy := velocity.y * delta
				var try_y := Vector3(position.x, position.y + dy, position.z)
				if dy > 0.0:
					# Ceiling collision!
					if _collides_voxel_aabb(try_y):
						velocity.y = 0.0
						position.y = float(floori(position.y + 1.72 + dy)) - 1.74
					else:
						position.y = try_y.y
						if not _was_airborne:
							_was_airborne = true
							_fall_peak_y = position.y
						else:
							_fall_peak_y = maxf(_fall_peak_y, position.y)
				else:
					# Floor collision!
					if _collides_voxel_aabb(try_y):
						var landed_y := float(floori(position.y + 0.02 + dy) + 1)
						if _was_airborne:
							var drop := _fall_peak_y - landed_y
							if drop > 0.45:
								_land_dip_vel = minf(_land_dip_vel, -clampf(drop * 0.95, 0.9, 2.4))
							if avatar != null and drop > 0.55:
								avatar.trigger_land_squash(clampf(drop / 4.2, 0.35, 1.0))
							if drop > 1.3 and dust_particles != null:
								dust_particles.emitting = true
							if drop > 5.0 and not feet_water:
								var fall_dmg := int(round((drop - 4.4) * 8.0))
								if _roll_t > 0.0:
									fall_dmg = int(round(fall_dmg * 0.45))
								if fall_dmg > 0:
									take_damage(fall_dmg, "Queda")
							_was_airborne = false
							_fall_peak_y = landed_y
						position.y = landed_y
						velocity.y = 0.0
					else:
						position.y = try_y.y
						if not _was_airborne and position.y < _fall_peak_y - 0.15:
							_was_airborne = true
							_fall_peak_y = position.y
						elif not _was_airborne:
							_fall_peak_y = position.y
						else:
							_fall_peak_y = maxf(_fall_peak_y, position.y)

				# Safety rescue if player somehow falls below bedrock
				if position.y < -6.0:
					var sy := _sample_h(position.x, position.z)
					position.y = sy + 1.0
					velocity.y = 0.0

				var hspd := Vector2(velocity.x, velocity.z).length()
				if on_ground and hspd > 0.35:
					_step_phase += hspd * delta * 1.65
				if is_sitting and inp.length() > 0.25:
					is_sitting = false
				if is_sitting and on_ground:
					anim_state = "sit"
				elif _roll_t > 0.0:
					anim_state = "roll"
				elif not on_ground and not _collides_voxel_aabb(Vector3(position.x, position.y - 0.18, position.z)):
					anim_state = "jump" if velocity.y > 0.0 else "fall"
				elif want_crouch:
					anim_state = "crouch"
				elif hspd > 5.8:
					anim_state = "sprint"
				elif hspd > 0.30:
					anim_state = "walk"
				else:
					anim_state = "idle"

		# Decay knockback smoothly
		if _knock_vel.length_squared() > 0.04:
			_knock_vel = _knock_vel.lerp(Vector3.ZERO, 1.0 - exp(-9.0 * delta))
		else:
			_knock_vel = Vector3.ZERO

		var hspd_now := Vector2(velocity.x, velocity.z).length()
		dust_particles.emitting = (anim_state == "sprint" or anim_state == "roll") and not in_water
		splash_particles.emitting = (in_water or feet_water) and hspd_now > 0.85

	# Combat timers & stamina regeneration (halved when starving!)
	_invuln_t = maxf(0.0, _invuln_t - delta)
	_attack_cd = maxf(0.0, _attack_cd - delta)
	_cam_shake = maxf(0.0, _cam_shake - delta * 2.8)
	if _combo_reset_t > 0.0:
		_combo_reset_t -= delta
		if _combo_reset_t <= 0.0:
			_combo_step = 0
	if _stamina_regen_delay <= 0.0 and not block_held and stamina < max_stamina:
		var st_rate := 11.0 if hunger <= 15.0 else 24.0
		stamina = minf(max_stamina, stamina + st_rate * delta)

	# Update visual pivot, HytaleAvatar animations, shadow disc & camera!
	visual_pivot.rotation.y = _facing_yaw
	if avatar != null:
		avatar.set_blocking(block_held)
		avatar.update_animation(anim_state, Vector2(velocity.x, velocity.z).length(), delta, climb_vec, roll_u, mantle_u)

	var gy_sh := _sample_h(position.x, position.z)
	var height_above := maxf(0.0, position.y - gy_sh)
	shadow_disc.position = Vector3(0.0, -minf(height_above, 3.0) + 0.05, 0.0)
	shadow_disc.visible = (not first_person) and height_above < 4.0 and not _climbing
	var sc_sh := clampf(1.0 - height_above * 0.18, 0.4, 1.0)
	shadow_disc.scale = Vector3(sc_sh, 1.0, sc_sh)

	_apply_camera_visibility()
	_update_fp_viewmodel(delta, Vector2(velocity.x, velocity.z).length(), anim_state)
	_update_camera_transform()
	vitals_changed.emit(hp, max_hp, stamina, max_stamina)
	hunger_changed.emit(hunger, max_hunger)
	if anim_state != _last_state:
		_last_state = anim_state
		state_label_changed.emit(anim_state)

func is_on_floor_voxel() -> bool:
	return _collides_voxel_aabb(Vector3(position.x, position.y - 0.10, position.z), 0.30, 0.15)

static func _ease_out_expo(t: float) -> float:
	var c := clampf(t, 0.0, 1.0)
	return 1.0 if c >= 1.0 else (1.0 - pow(2.0, -10.0 * c))

static func _ease_out_cubic(t: float) -> float:
	var u := 1.0 - clampf(t, 0.0, 1.0)
	return 1.0 - u * u * u

func _update_fp_viewmodel(delta: float, hspd: float, anim_state: String) -> void:
	if fp_root == null or fp_arm == null or not first_person:
		return

	# Smooth camera-turn inertial sway on 1P arm & weapon
	_fp_sway_curr = _fp_sway_curr.lerp(_fp_sway_target, 1.0 - exp(-14.0 * delta))
	_fp_sway_target = _fp_sway_target.lerp(Vector2.ZERO, 1.0 - exp(-10.0 * delta))

	var moving := hspd > 0.30 and (anim_state == "walk" or anim_state == "sprint")
	if moving:
		fp_bob_phase += delta * clampf(hspd * 1.65, 5.2, 12.8)
	else:
		fp_bob_phase += delta * 1.7
	var bob_amp := 0.022 if anim_state == "sprint" else (0.013 if moving else 0.005)
	var bob_x := cos(fp_bob_phase * 0.5) * bob_amp
	var bob_y := absf(sin(fp_bob_phase * 0.5)) * bob_amp * (1.15 if moving else 0.45)

	var sw_pos := Vector3.ZERO
	var sw_rot := Vector3.ZERO
	var wrist_rot := Vector3.ZERO
	var show_arc := false

	if fp_swing_t > 0.0:
		if not qa_freeze_swing:
			if _fp_hitstop_t > 0.0:
				_fp_hitstop_t = maxf(0.0, _fp_hitstop_t - delta)
			else:
				fp_swing_t = maxf(0.0, fp_swing_t - delta)
		var u := clampf(1.0 - (fp_swing_t / maxf(fp_swing_dur, 0.01)), 0.0, 1.0)

		# Fire synced melee hit EXACTLY as the blade cuts through the crosshair!
		if bool(_pending_melee.get("armed", false)) and u >= float(_pending_melee.get("trigger_u", 0.28)):
			_fire_pending_melee()

		match fp_swing_kind:
			1: # TRUE HYTALE HIT 1: Forearm stays grounded down-right, Wrist lays blade flat horizontal & sweeps R->L across crosshair!
				var wp := Vector3(0.22, 0.04, 0.06);    var wr := Vector3(0.06, -0.44, 0.16);   var ww := Vector3(-0.78, -0.30, 0.96)
				var mp := Vector3(-0.18, 0.04, -0.22);  var mr := Vector3(-0.10, 0.18, 0.24);   var mw := Vector3(-0.92, 0.28, 1.12)
				var sp := Vector3(-0.62, -0.04, -0.08); var sr := Vector3(-0.12, 0.78, 0.30);   var sw := Vector3(-0.96, 0.84, 1.18)
				if u < 0.22:
					var k := _ease_out_cubic(u / 0.22)
					sw_pos = Vector3.ZERO.lerp(wp, k); sw_rot = Vector3.ZERO.lerp(wr, k); wrist_rot = Vector3.ZERO.lerp(ww, k)
				elif u < 0.36:
					var k := _ease_out_cubic((u - 0.22) / 0.14)
					sw_pos = wp.lerp(mp, k); sw_rot = wr.lerp(mr, k); wrist_rot = ww.lerp(mw, k)
				elif u < 0.56:
					var k := _ease_out_expo((u - 0.36) / 0.20)
					sw_pos = mp.lerp(sp, k); sw_rot = mr.lerp(sr, k); wrist_rot = mw.lerp(sw, k)
				else:
					var k := _ease_out_cubic((u - 0.56) / 0.44)
					sw_pos = sp.lerp(Vector3.ZERO, k); sw_rot = sr.lerp(Vector3.ZERO, k); wrist_rot = sw.lerp(Vector3.ZERO, k)
				if _fp_slash_arc != null and _fp_slash_mat != null and u >= 0.20 and u <= 0.72:
					show_arc = true
					var su := clampf((u - 0.20) / 0.52, 0.0, 1.0)
					_fp_slash_arc.position = Vector3(-0.02, -0.14, -0.44)
					_fp_slash_arc.scale = Vector3(1.16, 1.0, 0.92)
					_fp_slash_arc.rotation = Vector3(0.18, lerpf(-0.62, 0.62, _ease_out_expo(su)), -0.08)
					_fp_slash_mat.albedo_color.a = sin(su * PI) * 0.92
			2: # TRUE HYTALE HIT 2: Low-Left Backhand Coil -> Rising Diagonal L->R Slash Across Crosshair!
				var wp := Vector3(-0.54, -0.12, 0.02);  var wr := Vector3(-0.08, 0.72, 0.32);   var ww := Vector3(-0.84, 0.78, 1.12)
				var mp := Vector3(-0.10, 0.05, -0.22);  var mr := Vector3(-0.06, 0.06, 0.08);   var mw := Vector3(-0.86, 0.02, 0.28)
				var sp := Vector3(0.24, 0.16, -0.08);   var sr := Vector3(0.08, -0.58, -0.26);  var sw := Vector3(-0.74, -0.78, -0.72)
				if u < 0.22:
					var k := _ease_out_cubic(u / 0.22)
					sw_pos = Vector3.ZERO.lerp(wp, k); sw_rot = Vector3.ZERO.lerp(wr, k); wrist_rot = Vector3.ZERO.lerp(ww, k)
				elif u < 0.36:
					var k := _ease_out_cubic((u - 0.22) / 0.14)
					sw_pos = wp.lerp(mp, k); sw_rot = wr.lerp(mr, k); wrist_rot = ww.lerp(mw, k)
				elif u < 0.56:
					var k := _ease_out_expo((u - 0.36) / 0.20)
					sw_pos = mp.lerp(sp, k); sw_rot = mr.lerp(sr, k); wrist_rot = mw.lerp(sw, k)
				else:
					var k := _ease_out_cubic((u - 0.56) / 0.44)
					sw_pos = sp.lerp(Vector3.ZERO, k); sw_rot = sr.lerp(Vector3.ZERO, k); wrist_rot = sw.lerp(Vector3.ZERO, k)
				if _fp_slash_arc != null and _fp_slash_mat != null and u >= 0.20 and u <= 0.72:
					show_arc = true
					var su := clampf((u - 0.20) / 0.52, 0.0, 1.0)
					_fp_slash_arc.position = Vector3(-0.02, -0.10, -0.44)
					_fp_slash_arc.scale = Vector3(1.16, 1.0, 0.92)
					_fp_slash_arc.rotation = Vector3(0.18, lerpf(0.62, -0.62, _ease_out_expo(su)), 0.26)
					_fp_slash_mat.albedo_color.a = sin(su * PI) * 0.92
			3: # TRUE HYTALE HIT 3: High Overhead Hoist -> Heavy Vertical Cleave Finisher Through Center!
				var wp := Vector3(-0.14, 0.34, 0.08);   var wr := Vector3(0.72, 0.14, 0.12)
				var sp := Vector3(-0.22, -0.34, -0.30); var sr := Vector3(-1.74, 0.24, 0.18)
				if u < 0.28:
					var k := _ease_out_cubic(u / 0.28)
					sw_pos = Vector3.ZERO.lerp(wp, k); sw_rot = Vector3.ZERO.lerp(wr, k)
				elif u < 0.58:
					var k := _ease_out_expo((u - 0.28) / 0.30)
					sw_pos = wp.lerp(sp, k); sw_rot = wr.lerp(sr, k)
				else:
					var k := _ease_out_cubic((u - 0.58) / 0.42)
					sw_pos = sp.lerp(Vector3.ZERO, k); sw_rot = sr.lerp(Vector3.ZERO, k)
				if _fp_slash_arc != null and _fp_slash_mat != null and u >= 0.26 and u <= 0.78:
					show_arc = true
					var su := clampf((u - 0.26) / 0.52, 0.0, 1.0)
					_fp_slash_arc.position = Vector3(-0.02, -0.02, -0.30)
					_fp_slash_arc.scale = Vector3(1.30, 1.0, 1.22)
					_fp_slash_arc.rotation = Vector3(lerpf(-0.52, 0.58, _ease_out_expo(su)), 0.0, PI * 0.5)
					_fp_slash_mat.albedo_color.a = sin(su * PI) * 0.96
			6: # Hytale Heavy Charged Dash-Lunge Pierce!
				var wp := Vector3(0.10, -0.04, 0.18);   var wr := Vector3(0.24, -0.35, -0.28)
				var sp := Vector3(-0.24, 0.02, -0.46);  var sr := Vector3(-1.02, 0.34, -0.18)
				if u < 0.24:
					var k := _ease_out_cubic(u / 0.24)
					sw_pos = Vector3.ZERO.lerp(wp, k); sw_rot = Vector3.ZERO.lerp(wr, k)
				elif u < 0.58:
					var k := _ease_out_expo((u - 0.24) / 0.34)
					sw_pos = wp.lerp(sp, k); sw_rot = wr.lerp(sr, k)
				else:
					var k := _ease_out_cubic((u - 0.58) / 0.42)
					sw_pos = sp.lerp(Vector3.ZERO, k); sw_rot = sr.lerp(Vector3.ZERO, k)
				if _fp_slash_arc != null and _fp_slash_mat != null and u >= 0.22 and u <= 0.80:
					show_arc = true
					var su := clampf((u - 0.22) / 0.58, 0.0, 1.0)
					_fp_slash_arc.position = Vector3(0.0, -0.04, lerpf(-0.18, -0.42, _ease_out_expo(su)))
					_fp_slash_arc.scale = Vector3(1.28, 1.0, 1.25)
					_fp_slash_arc.rotation = Vector3(0.44, 0.0, -0.10)
					_fp_slash_mat.albedo_color.a = sin(su * PI) * 0.95
			4: # Crisp Diagonal Over-Shoulder Tool Chop w/ Tactile Impact Rebound (Pickaxe/Axe/Shovel)
				var wp := Vector3(0.12, 0.16, 0.06);    var wr := Vector3(0.52, -0.26, -0.34)
				var sp := Vector3(-0.18, -0.18, -0.24); var sr := Vector3(-1.22, 0.34, 0.32)
				var bp := Vector3(-0.11, -0.08, -0.14); var br := Vector3(-0.82, 0.20, 0.18)
				if u < 0.22:
					var k := _ease_out_cubic(u / 0.22)
					sw_pos = Vector3.ZERO.lerp(wp, k); sw_rot = Vector3.ZERO.lerp(wr, k)
				elif u < 0.54:
					var k := _ease_out_expo((u - 0.22) / 0.32)
					sw_pos = wp.lerp(sp, k); sw_rot = wr.lerp(sr, k)
				elif u < 0.72:
					var k := _ease_out_cubic((u - 0.54) / 0.18)
					sw_pos = sp.lerp(bp, k); sw_rot = sr.lerp(br, k)
				else:
					var k := _ease_out_cubic((u - 0.72) / 0.28)
					sw_pos = bp.lerp(Vector3.ZERO, k); sw_rot = br.lerp(Vector3.ZERO, k)
			5: # Crisp Block-Place / Item Use Recoil!
				var p := sin(u * PI)
				sw_pos = Vector3(-0.06 * p, 0.08 * p, -0.14 * p)
				sw_rot = Vector3(0.36 * p, 0.12 * p, 0.0)
			7: # DEMOGU TWIN-BARREL SHOTGUN BLAST RECOIL (Photos 2 & 4!)
				var kick := _ease_out_expo(minf(u / 0.16, 1.0)) if u < 0.16 else (1.0 - _ease_out_cubic((u - 0.16) / 0.84))
				sw_pos = Vector3(0.01 * kick, 0.03 * kick, 0.11 * kick)
				sw_rot = Vector3(0.26 * kick, -0.04 * kick, -0.06 * kick)
				if fp_swing_t <= 0.001 and shotgun_ammo <= 0:
					call_deferred("start_shotgun_reload")
			8: # FLUID 4-STAGE BREAK-ACTION SHOTGUN RELOAD (Crack Open -> Eject 2 Shells -> Load L & R -> Snap Shut!)
				var px := 1.0 / 32.0
				var sc_g := 0.62
				var ch_l := Vector3(-2.3 * px, 4.2 * px, -1.6 * px) * sc_g
				var ch_r := Vector3( 2.3 * px, 4.2 * px, -1.6 * px) * sc_g
				var hinge_ang := 0.0
				var rel_pos := Vector3(-0.14, 0.03, -0.10)
				var rel_rot := Vector3(0.18, 0.42, 0.22)
				if u < 0.20:
					# Stage 1: Tilt gun into clear view & crack barrels open!
					var k := _ease_out_cubic(u / 0.20)
					sw_pos = Vector3.ZERO.lerp(rel_pos, k)
					sw_rot = Vector3.ZERO.lerp(rel_rot, k)
					hinge_ang = lerpf(0.0, -0.74, k)
					if _fp_load_shell != null: _fp_load_shell.visible = false
				elif u < 0.36:
					# Stage 2: Crisp wrist flick upward -> eject 2 spinning physical brass shells!
					var k := (u - 0.20) / 0.16
					var flick := sin(k * PI)
					sw_pos = rel_pos + Vector3(0.0, flick * 0.06, flick * 0.02)
					sw_rot = rel_rot + Vector3(flick * 0.18, 0.0, flick * 0.12)
					hinge_ang = -0.74 - flick * 0.10
					if not _shotgun_ejected_flag and k >= 0.22:
						_shotgun_ejected_flag = true
						if _fp_shell_l != null: _fp_shell_l.visible = false
						if _fp_shell_r != null: _fp_shell_r.visible = false
						if _fp_barrel_hinge != null and is_inside_tree():
							var ej_orig := _fp_barrel_hinge.global_position - camera.global_basis.z * 0.22 + camera.global_basis.y * 0.08
							shotgun_shells_ejected.emit(ej_orig, camera.global_basis.x, camera.global_basis.y)
				elif u < 0.58:
					# Stage 3a: Slide Shell #1 straight into Left breech chamber!
					var k := _ease_out_cubic((u - 0.36) / 0.22)
					sw_pos = rel_pos + Vector3(0.0, -sin(k * PI) * 0.014, 0.0)
					sw_rot = rel_rot
					hinge_ang = -0.76
					if _fp_load_shell != null:
						_fp_load_shell.visible = k < 0.90
						_fp_load_shell.position = Vector3(-0.08, 0.08, 0.19).lerp(ch_l, k)
						_fp_load_shell.rotation = Vector3(lerpf(-0.28, 0.0, k), lerpf(-0.18, 0.0, k), 0.0)
					if _fp_shell_l != null and k >= 0.88:
						_fp_shell_l.visible = true
				elif u < 0.78:
					# Stage 3b: Slide Shell #2 straight into Right breech chamber!
					var k := _ease_out_cubic((u - 0.58) / 0.20)
					sw_pos = rel_pos + Vector3(0.0, -sin(k * PI) * 0.014, 0.0)
					sw_rot = rel_rot + Vector3(0.0, -0.04, -0.04)
					hinge_ang = -0.76
					if _fp_shell_l != null: _fp_shell_l.visible = true
					if _fp_load_shell != null:
						_fp_load_shell.visible = k < 0.90
						_fp_load_shell.position = Vector3(0.08, 0.08, 0.19).lerp(ch_r, k)
						_fp_load_shell.rotation = Vector3(lerpf(-0.28, 0.0, k), lerpf(0.18, 0.0, k), 0.0)
					if _fp_shell_r != null and k >= 0.88:
						_fp_shell_r.visible = true
				else:
					# Stage 4: Snap barrels forcefully shut with tactile wrist lock & refill ammo!
					var k := _ease_out_expo((u - 0.78) / 0.22)
					var snap_up := sin(k * PI) * 0.045
					sw_pos = rel_pos.lerp(Vector3.ZERO, k) + Vector3(0.0, snap_up, 0.0)
					sw_rot = rel_rot.lerp(Vector3.ZERO, k) + Vector3(snap_up * 3.8, 0.0, 0.0)
					hinge_ang = lerpf(-0.76, 0.0, _ease_out_expo(minf(k * 1.35, 1.0)))
					if _fp_load_shell != null: _fp_load_shell.visible = false
					if _fp_shell_l != null: _fp_shell_l.visible = true
					if _fp_shell_r != null: _fp_shell_r.visible = true
					if u >= 0.95:
						shotgun_ammo = shotgun_max_ammo
				if _fp_barrel_hinge != null:
					_fp_barrel_hinge.rotation.x = hinge_ang
			9: # DEMOGU CRYSTAL STAFF SPELL CAST (Photo 5!)
				var wp := Vector3(0.04, -0.05, 0.14);  var wr := Vector3(0.22, 0.14, -0.08)
				var sp := Vector3(-0.08, 0.12, -0.22); var sr := Vector3(-0.48, -0.10, 0.06)
				if u < 0.26:
					var k := _ease_out_cubic(u / 0.26)
					sw_pos = Vector3.ZERO.lerp(wp, k); sw_rot = Vector3.ZERO.lerp(wr, k)
				elif u < 0.56:
					var k := _ease_out_expo((u - 0.26) / 0.30)
					sw_pos = wp.lerp(sp, k); sw_rot = wr.lerp(sr, k)
				else:
					var k := _ease_out_cubic((u - 0.56) / 0.44)
					sw_pos = sp.lerp(Vector3.ZERO, k); sw_rot = sr.lerp(Vector3.ZERO, k)
				if _fp_staff_core != null:
					var pulse := 1.0 + sin(u * PI) * 0.52
					_fp_staff_core.scale = Vector3.ONE * pulse
					_fp_staff_core.rotate_y(delta * 14.0)
			10: # ELASTIC SLINGSHOT PULLBACK & SNAP (stays 100% framed in 1P!)
				var pull := 0.0
				if u < 0.48:
					pull = _ease_out_cubic(u / 0.48)
					sw_pos = Vector3(-0.04 * pull, -0.01 * pull, -0.02 * pull)
					sw_rot = Vector3(0.04 * pull, 0.14 * pull, 0.02 * pull)
				elif u < 0.66:
					var snap := (u - 0.48) / 0.18
					pull = lerpf(1.0, -0.12, _ease_out_expo(snap))
					sw_pos = Vector3(-0.04, -0.01, -0.05 * sin(snap * PI))
					sw_rot = Vector3(-0.12 * sin(snap * PI), 0.0, 0.0)
				else:
					var rec := (u - 0.66) / 0.34
					pull = lerpf(-0.12, 0.0, _ease_out_cubic(rec))
				if _fp_sling_pouch != null:
					var px := 1.0 / 32.0
					_fp_sling_pouch.position = Vector3(-0.02 * pull, (15.8 * px - pull * 0.05) * 0.54, (1.8 * px + pull * 0.19) * 0.54)
			11: # DRINK POTION / EAT FOOD TILT-TO-MOUTH!
				var p := sin(u * PI)
				sw_pos = Vector3(-0.22 * p, 0.14 * p, 0.14 * p)
				sw_rot = Vector3(-0.55 * p, 0.45 * p, 0.72 * p)
			12: # OVERHAND THROWABLE FLASK / BOMB TOSS!
				if u < 0.32:
					var k := _ease_out_cubic(u / 0.32)
					sw_pos = Vector3(0.06 * k, 0.18 * k, 0.16 * k)
					sw_rot = Vector3(0.75 * k, -0.15 * k, -0.15 * k)
				elif u < 0.65:
					var k := _ease_out_expo((u - 0.32) / 0.33)
					sw_pos = Vector3(0.06, 0.18, 0.16).lerp(Vector3(-0.14, -0.12, -0.34), k)
					sw_rot = Vector3(0.75, -0.15, -0.15).lerp(Vector3(-1.05, 0.15, 0.12), k)
				else:
					var k := _ease_out_cubic((u - 0.65) / 0.35)
					sw_pos = Vector3(-0.14, -0.12, -0.34).lerp(Vector3.ZERO, k)
					sw_rot = Vector3(-1.05, 0.15, 0.12).lerp(Vector3.ZERO, k)
	else:
		# Reset articulated pieces cleanly in idle!
		if _fp_barrel_hinge != null:
			_fp_barrel_hinge.rotation.x = lerpf(_fp_barrel_hinge.rotation.x, 0.0, 1.0 - exp(-14.0 * delta))
		if _fp_load_shell != null:
			_fp_load_shell.visible = false
		if _fp_shell_l != null: _fp_shell_l.visible = shotgun_ammo >= 1
		if _fp_shell_r != null: _fp_shell_r.visible = shotgun_ammo >= 2
		if _fp_staff_core != null:
			_fp_staff_core.scale = _fp_staff_core.scale.lerp(Vector3.ONE, 1.0 - exp(-8.0 * delta))
		if _fp_sling_pouch != null:
			var px := 1.0 / 32.0
			_fp_sling_pouch.position = _fp_sling_pouch.position.lerp(Vector3(0.0, 15.8 * px * 0.54, 1.8 * px * 0.54), 1.0 - exp(-14.0 * delta))

	# Continuous idle/active secondary animations on Staff Core, Shotgun Muzzle Flash & Slingshot Elastic Bands!
	if _fp_staff_core != null:
		_fp_staff_core.rotate_y(delta * 2.4)
		_fp_staff_core.rotate_x(delta * 1.1)
	if _fp_muzzle_flash != null:
		if _fp_muzzle_t > 0.0:
			_fp_muzzle_t = maxf(0.0, _fp_muzzle_t - delta)
			_fp_muzzle_flash.visible = true
			_fp_muzzle_flash.rotation.z += delta * 28.0
			var ms := 0.85 + (_fp_muzzle_t / 0.09) * 0.45
			_fp_muzzle_flash.scale = Vector3.ONE * ms
		else:
			_fp_muzzle_flash.visible = false
	if _fp_sling_pouch != null and _fp_sling_band_l != null and _fp_sling_band_r != null:
		for band in [_fp_sling_band_l, _fp_sling_band_r]:
			var to_p: Vector3 = _fp_sling_pouch.position - band.position
			var blen := to_p.length()
			if blen > 0.005:
				band.basis = Basis.looking_at(-to_p / blen, Vector3.UP)
				band.scale = Vector3(1.0, 1.0, maxf(blen / 0.14, 0.08))

	if _fp_slash_arc != null:
		_fp_slash_arc.visible = show_arc and first_person and not controls_locked

	var eq_kind := String((GameData.ITEMS.get(_equipped_mesh_id, {}) as Dictionary).get("kind", ""))
	var base_pos := Vector3(0.35, -0.22, -0.52)
	if _equipped_mesh_id == "torch" or _equipped_mesh_id == "demogu_torch":
		base_pos = Vector3(0.32, -0.22, -0.52)
	elif eq_kind == "shotgun":
		base_pos = Vector3(0.24, -0.24, -0.46)
	elif eq_kind == "staff":
		base_pos = Vector3(0.33, -0.28, -0.54)
	elif eq_kind == "slingshot":
		base_pos = Vector3(0.24, -0.32, -0.58)
	elif eq_kind == "potion" or eq_kind == "throwable" or eq_kind == "food":
		base_pos = Vector3(0.30, -0.24, -0.48)
	if anim_state == "sit":
		base_pos.y -= 0.05
		sw_rot += Vector3(-0.08, 0.06, 0.0)
	if block_held:
		base_pos = Vector3(0.18, -0.18, -0.48)
		sw_rot = Vector3(0.25, 0.65, -0.82)
	var sway_off := Vector3(_fp_sway_curr.x * 0.45, _fp_sway_curr.y * 0.38, 0.0)
	fp_root.position = base_pos + Vector3(bob_x, bob_y + _land_dip * 0.35, 0.0) + sway_off + sw_pos
	fp_arm.rotation = sw_rot
	if fp_tool_holder != null:
		fp_tool_holder.basis = Basis.from_euler(wrist_rot) * _fp_tool_base_basis

func set_day_night_lighting(sun_t: Color, amb_t: Color) -> void:
	if avatar != null:
		avatar.set_day_night_lighting(sun_t, amb_t)
	if _fp_tools_mat != null:
		_fp_tools_mat.set_shader_parameter("sun_tint", sun_t)
		_fp_tools_mat.set_shader_parameter("ambient_tint", amb_t)
	if _fp_arm_mat != null:
		_fp_arm_mat.set_shader_parameter("sun_tint", sun_t)
		_fp_arm_mat.set_shader_parameter("ambient_tint", amb_t)

func get_aim_origin_and_dir() -> Array:
	if camera != null and is_inside_tree():
		var cf := (-camera.global_basis.z).normalized()
		if first_person:
			return [camera.global_position, cf]
		# In 3rd person, start raycast past the camera->hero offset so blocks behind back are never picked!
		var orig_3p := camera.global_position + cf * maxf(cam_distance - 0.4, 0.0)
		return [orig_3p, cf]
	var orig := position + Vector3(0.0, 1.56, 0.0)
	var fwd := Vector3(-sin(cam_yaw), 0.0, -cos(cam_yaw)).normalized()
	return [orig, fwd]

func request_heavy_attack() -> void:
	if controls_locked or _attack_cd > 0.0 or stamina < 20.0:
		return
	stamina = maxf(0.0, stamina - 20.0)
	_stamina_regen_delay = 0.85
	_attack_cd = 0.48
	_combo_step = 0
	var aim := get_aim_origin_and_dir()
	var fwd: Vector3 = aim[1]
	if not first_person:
		_facing_yaw = atan2(fwd.x, fwd.z)
	_knock_vel += Vector3(fwd.x, 0.0, fwd.z).normalized() * 6.2 # Forward lunge!
	trigger_fp_swing(6, 0.44, Color(1.0, 0.85, 0.36, 0.90))
	if avatar != null:
		avatar.trigger_attack(4, Color(1.0, 0.84, 0.36, 0.86))
	melee_attack_executed.emit(aim[0] as Vector3, fwd, 2.2, 3.8, 4, 10.5)

func set_blocking(active: bool) -> void:
	block_held = active and stamina > 4.0

func set_campfire_respawn(pos: Vector3) -> void:
	has_campfire_respawn = true
	respawn_pos = pos + Vector3(1.15, 0.25, 0.0)

func respawn_at_checkpoint() -> void:
	is_dead = false
	controls_locked = false
	hp = max_hp
	stamina = max_stamina
	hunger = maxf(80.0, hunger)
	_invuln_t = 2.0
	_knock_vel = Vector3.ZERO
	velocity = Vector3.ZERO
	_was_airborne = false
	if has_campfire_respawn:
		position = respawn_pos
	else:
		var sx := WorldMath.PLAYER_SPAWN_XZ.x
		var sz := WorldMath.PLAYER_SPAWN_XZ.y
		position = Vector3(sx, _sample_h(sx, sz) + 0.5, sz)
	vitals_changed.emit(hp, max_hp, stamina, max_stamina)
	hunger_changed.emit(hunger, max_hunger)
	player_damaged.emit(0, "Renascido na Fogueira!" if has_campfire_respawn else "Renascido no Vale!")

func take_damage(amount: int, reason := "Ataque", knock_dir := Vector3.ZERO) -> void:
	if amount <= 0 or _invuln_t > 0.0 or _roll_t > 0.0 or is_dead:
		return
	var eff := amount
	if block_held and reason != "Queda" and reason != "Fome" and stamina >= 8.0:
		eff = maxi(1, int(round(amount * 0.25)))
		stamina = maxf(0.0, stamina - 12.0)
		_stamina_regen_delay = 0.9
		reason = "Bloqueado"
	hp = maxf(0.0, hp - float(eff))
	_invuln_t = 0.45
	_cam_shake = clampf(float(eff) * 0.02, 0.14, 0.45)
	if knock_dir.length_squared() > 0.01:
		_knock_vel += Vector3(knock_dir.x, 0.0, knock_dir.z).normalized() * 7.5
	if avatar != null:
		avatar.trigger_hit_flash()
	player_damaged.emit(eff, reason)
	if hp <= 0.0:
		is_dead = true
		controls_locked = true
		velocity = Vector3.ZERO
		hero_died.emit(reason)

func _start_mantle(target_pos: Vector3) -> void:
	_mantling = true
	_mantle_t = 0.0
	_mantle_from = position
	_mantle_to = target_pos
	stamina = maxf(0.0, stamina - 6.0)
	_stamina_regen_delay = 0.45

func _update_camera_transform() -> void:
	if camera_rig == null or camera == null or not is_inside_tree():
		return
	var eye_h := (0.96 if is_sitting else (1.22 if crouch_held else 1.62)) if first_person else (0.92 if is_sitting else (1.18 if crouch_held else 1.48))
	var step_y := 0.0
	if first_person and (_last_state == "walk" or _last_state == "sprint"):
		var step_amp := 0.032 if _last_state == "sprint" else 0.020
		step_y = sin(_step_phase) * step_amp
	camera_rig.position.y = lerpf(camera_rig.position.y, eye_h + step_y + (_land_dip if first_person else 0.0), 0.28)
	var shake_off := Vector3(sin(Time.get_ticks_msec() * 0.09), cos(Time.get_ticks_msec() * 0.11), 0.0) * (_cam_shake * 0.08 if first_person else _cam_shake * 0.16)
	var pitch_min := deg_to_rad(-88.0) if first_person else deg_to_rad(-74.0)
	var pitch_max := deg_to_rad(88.0) if first_person else deg_to_rad(62.0)
	cam_pitch = clampf(cam_pitch, pitch_min, pitch_max)
	camera_rig.rotation = Vector3(cam_pitch, cam_yaw, 0.0)
	if first_person:
		camera.position = shake_off
		camera.rotation = Vector3.ZERO
	else:
		var target_dist := cam_distance + (0.65 if _last_state == "sprint" else 0.0)
		var back_dir := camera_rig.global_basis.z.normalized()
		if world_ref != null and world_ref.has_method("raycast_voxel"):
			var hit: Dictionary = world_ref.call("raycast_voxel", camera_rig.global_position, back_dir, target_dist + 0.35)
			if bool(hit.get("hit", false)):
				target_dist = maxf(0.85, float(hit["dist"]) - 0.38)
		var desired_local := Vector3(0.0, 0.22, target_dist) + shake_off
		camera.position = desired_local
		camera.look_at(camera_rig.global_position + Vector3(0.0, 0.14, 0.0), Vector3.UP)
