class_name DynamicGrass
extends Node3D

# =========================================================================
# AAA MOBILE DYNAMIC 3D GRASS & WILDFLOWER CARPET (Genshin / BotW pattern!)
# - Renders ~2,200 lush swaying watercolor 3D grass clumps + ~900 rich
#   wildflower clusters right around the player/camera in ONLY 2 DRAW CALLS!
# - World-grid snapped so individual tufts NEVER slide or swim as you roll!
# - Smooth vertex distance shrink so there is ZERO pop-in!
# =========================================================================

const GRASS_GRID_HALF := 24 # 49 x 49 grid = 2,401 slots (~70m x 70m dense carpet!)
const GRASS_SPACING := 1.48

const FLOWER_GRID_HALF := 18 # 37 x 37 grid = 1,369 dense colorful wildflower clusters!
const FLOWER_SPACING := 1.75

var grass_mmi: MultiMeshInstance3D
var flower_mmi: MultiMeshInstance3D

var _last_grass_cell := Vector2i(999999, 999999)
var _last_flower_cell := Vector2i(999999, 999999)

var _flower_palette := [
	Color(0.93, 0.20, 0.14), # Red poppy (Print 4!)
	Color(0.98, 0.83, 0.15), # Golden buttercup (Print 3!)
	Color(0.98, 0.98, 0.96), # White daisy (Print 1 & 3!)
	Color(0.24, 0.52, 0.96), # Blue forget-me-not (Print 1 & 3!)
]

func initialize(start_pos: Vector3) -> void:
	name = "DynamicGrassCarpet"

	var grass_mat := ShaderMaterial.new()
	grass_mat.shader = load("res://shaders/stylized_grass.gdshader")
	grass_mat.set_shader_parameter("macro_wash", load("res://assets/textures/macro_wash.png"))
	grass_mat.set_shader_parameter("fade_start", 26.0)
	grass_mat.set_shader_parameter("fade_end", 36.0)

	var grass_mm := MultiMesh.new()
	grass_mm.transform_format = MultiMesh.TRANSFORM_3D
	grass_mm.mesh = TreeMeshes.get_grass_tuft()
	grass_mm.instance_count = (GRASS_GRID_HALF * 2 + 1) * (GRASS_GRID_HALF * 2 + 1)

	grass_mmi = MultiMeshInstance3D.new()
	grass_mmi.name = "DynamicGrassMMI"
	grass_mmi.multimesh = grass_mm
	grass_mmi.material_override = grass_mat
	grass_mmi.layers = 1
	grass_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	grass_mmi.extra_cull_margin = 45.0
	add_child(grass_mmi)

	var flower_mat := ShaderMaterial.new()
	flower_mat.shader = load("res://shaders/stylized_foliage.gdshader")
	flower_mat.set_shader_parameter("wind_strength", 0.10)
	flower_mat.set_shader_parameter("darken_bottom", 0.04)

	var flower_mm := MultiMesh.new()
	flower_mm.transform_format = MultiMesh.TRANSFORM_3D
	flower_mm.use_colors = true
	flower_mm.mesh = TreeMeshes.get_wildflower_cluster()
	flower_mm.instance_count = (FLOWER_GRID_HALF * 2 + 1) * (FLOWER_GRID_HALF * 2 + 1)

	flower_mmi = MultiMeshInstance3D.new()
	flower_mmi.name = "DynamicFlowerMMI"
	flower_mmi.multimesh = flower_mm
	flower_mmi.material_override = flower_mat
	flower_mmi.layers = 1
	flower_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flower_mmi.extra_cull_margin = 45.0
	add_child(flower_mmi)

	update_center(start_pos, true)

static func _hash_cell(cx: int, cz: int, salt: int) -> float:
	var n := (cx * 374761393 + cz * 668265263 + salt * 1442695041) & 0x7FFFFFFF
	n = ((n ^ (n >> 13)) * 1274126177) & 0x7FFFFFFF
	return float(n & 0xFFFF) / 65535.0

func update_center(focus_pos: Vector3, force := false) -> void:
	var g_cell := Vector2i(int(floor(focus_pos.x / GRASS_SPACING)), int(floor(focus_pos.z / GRASS_SPACING)))
	if force or g_cell != _last_grass_cell:
		_last_grass_cell = g_cell
		_rebuild_grass_ring(g_cell)

	var f_cell := Vector2i(int(floor(focus_pos.x / FLOWER_SPACING)), int(floor(focus_pos.z / FLOWER_SPACING)))
	if force or f_cell != _last_flower_cell:
		_last_flower_cell = f_cell
		_rebuild_flower_ring(f_cell)

func _rebuild_grass_ring(center: Vector2i) -> void:
	var mm := grass_mmi.multimesh
	var zero_xform := Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3(0.0, -500.0, 0.0))
	var idx := 0

	for dz in range(-GRASS_GRID_HALF, GRASS_GRID_HALF + 1):
		var cz := center.y + dz
		for dx in range(-GRASS_GRID_HALF, GRASS_GRID_HALF + 1):
			var cx := center.x + dx
			var jx := (_hash_cell(cx, cz, 1) - 0.5) * GRASS_SPACING * 0.88
			var jz := (_hash_cell(cx, cz, 2) - 0.5) * GRASS_SPACING * 0.88
			var wx := float(cx) * GRASS_SPACING + jx
			var wz := float(cz) * GRASS_SPACING + jz

			var h := WorldMath.get_height(wx, wz)
			if h < 1.9 or h > 36.0 or WorldMath.is_in_water(wx, wz):
				mm.set_instance_transform(idx, zero_xform)
			else:
				var n := WorldMath.get_normal(wx, wz, 1.5)
				if n.y < 0.84:
					mm.set_instance_transform(idx, zero_xform)
				else:
					var yaw := _hash_cell(cx, cz, 3) * TAU
					var sc := 0.85 + _hash_cell(cx, cz, 4) * 0.65
					var b := Basis(Vector3.UP, yaw).scaled(Vector3(sc, sc * (0.85 + _hash_cell(cx, cz, 5) * 0.45), sc))
					mm.set_instance_transform(idx, Transform3D(b, Vector3(wx, h - 0.03, wz)))
			idx += 1

func _rebuild_flower_ring(center: Vector2i) -> void:
	var mm := flower_mmi.multimesh
	var zero_xform := Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3(0.0, -500.0, 0.0))
	var idx := 0

	for dz in range(-FLOWER_GRID_HALF, FLOWER_GRID_HALF + 1):
		var cz := center.y + dz
		for dx in range(-FLOWER_GRID_HALF, FLOWER_GRID_HALF + 1):
			var cx := center.x + dx
			# Natural organic wildflower clustering (rich Prints 1, 3, 4 flower beds!)
			var patch_val := sin(float(cx) * 0.28 + cos(float(cz) * 0.25) * 1.4) * cos(float(cz) * 0.26)
			var keep_roll := _hash_cell(cx, cz, 11)
			if patch_val < -0.35 or keep_roll < 0.26:
				mm.set_instance_transform(idx, zero_xform)
				idx += 1
				continue

			var jx := (_hash_cell(cx, cz, 12) - 0.5) * FLOWER_SPACING * 0.85
			var jz := (_hash_cell(cx, cz, 13) - 0.5) * FLOWER_SPACING * 0.85
			var wx := float(cx) * FLOWER_SPACING + jx
			var wz := float(cz) * FLOWER_SPACING + jz

			var h := WorldMath.get_height(wx, wz)
			if h < 2.0 or h > 34.0 or WorldMath.is_in_water(wx, wz):
				mm.set_instance_transform(idx, zero_xform)
			else:
				var n := WorldMath.get_normal(wx, wz, 1.5)
				if n.y < 0.85:
					mm.set_instance_transform(idx, zero_xform)
				else:
					var yaw := _hash_cell(cx, cz, 14) * TAU
					var sc := 1.05 + _hash_cell(cx, cz, 15) * 0.55
					var b := Basis(Vector3.UP, yaw).scaled(Vector3(sc, sc * 1.25, sc))
					mm.set_instance_transform(idx, Transform3D(b, Vector3(wx, h + 0.14, wz)))
					# Cluster nearby flowers into harmonious color beds (red poppy beds, yellow beds, white/blue beds!)
					var bed_id := absi(int(floor(float(cx) * 0.28)) * 7 + int(floor(float(cz) * 0.28)) * 13)
					var col: Color = _flower_palette[bed_id % _flower_palette.size()]
					mm.set_instance_color(idx, col)
			idx += 1
