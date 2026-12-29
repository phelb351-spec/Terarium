class_name InfiniteWorld
extends Node3D

# =========================================================================
# TERARIUM v0.9 — HYTALE / GHIBLI INFINITE WORLD + SUN-ALIGNED SHADOWS
# - Higher-res near terrain (22x22) for crisp terraced cliffs & riverbanks!
# - Unified SUN_DIR lighting across Sky, Sun, Shaders & Elongated Shadows!
# - 4 stylized tree/foliage types: Ghibli Oak, Hytale Birch, Drooping Pine,
#   and Lush Meadow Bushes + procedural mossy stone monolith ruins!
# - Native HeightMapShape3D + primitive prop/ruin colliders + LOD skirts!
# =========================================================================

const NEAR_RADIUS := 1 # 3x3 = 9 high-detail chunks
const FAR_RADIUS := 2  # 5x5 = 25 total chunks (460m x 460m seamless horizon!)
const COLLISION_RADIUS := 1

# Exact ground shadow direction opposite WorldMath.SUN_DIR.xz (0.68, 0.38)
const SHADOW_DIR_XZ := Vector2(-0.873, -0.488)

var _chunks: Dictionary = {}
var _build_queue: Array[Dictionary] = []
var _last_player_chunk := Vector2i(99999, 99999)

var _terrain_mat: ShaderMaterial
var _water_mat: ShaderMaterial
var _rock_mat: ShaderMaterial
var _tree_mat: ShaderMaterial
var _trunk_mat: ShaderMaterial
var _birch_trunk_mat: ShaderMaterial
var _reed_mat: ShaderMaterial
var _occluder_mat: Material
var _shadow_mat: ShaderMaterial
var _trunk_shape: CylinderShape3D
var _boulder_shape: SphereShape3D

var shadow_map: WorldShadowMap
var _static_casters: Array[Vector4] = []

var _cloud_ring: Node3D
var chunks_loaded_count := 0
var chunks_visible_count := 0

func initialize(start_pos: Vector3) -> void:
	WorldMath.ensure_init()
	shadow_map = WorldShadowMap.new()
	_setup_lighting_and_sky()
	_setup_shared_materials()
	_build_ghibli_cloud_ring()
	_build_starting_sanctuary_landmarks()

	var center := world_to_chunk(start_pos)
	_last_player_chunk = center
	for dz in range(-FAR_RADIUS, FAR_RADIUS + 1):
		for dx in range(-FAR_RADIUS, FAR_RADIUS + 1):
			var cc := Vector2i(center.x + dx, center.y + dz)
			var dist := maxi(absi(dx), absi(dz))
			var lod := 0 if dist <= NEAR_RADIUS else 1
			var need_col := dist <= COLLISION_RADIUS
			_build_chunk_now(cc, lod, need_col)

	shadow_map.build_immediate(self, Vector2(start_pos.x, start_pos.z))
	_sync_world_shadow_uniforms()

func _sync_world_shadow_uniforms() -> void:
	if shadow_map == null:
		return
	var tex := shadow_map.texture
	var rect := shadow_map.get_origin_and_inv_size()
	if _terrain_mat != null:
		_terrain_mat.set_shader_parameter("shadow_map", tex)
		_terrain_mat.set_shader_parameter("shadow_rect", rect)
	if _rock_mat != null:
		_rock_mat.set_shader_parameter("shadow_map", tex)
		_rock_mat.set_shader_parameter("shadow_rect", rect)

func collect_shadow_casters_in_rect(orig: Vector2, size: float) -> Array[Vector4]:
	var out: Array[Vector4] = []
	var x0 := orig.x - 18.0
	var z0 := orig.y - 18.0
	var x1 := orig.x + size + 18.0
	var z1 := orig.y + size + 18.0
	for c in _static_casters:
		if c.x >= x0 and c.x <= x1 and c.y >= z0 and c.y <= z1:
			out.append(c)
	for key in _chunks.keys():
		var rec: Dictionary = _chunks[key]
		if rec.has("casters"):
			var clist: Array = rec["casters"]
			for c in clist:
				var cv: Vector4 = c
				if cv.x >= x0 and cv.x <= x1 and cv.y >= z0 and cv.y <= z1:
					out.append(cv)
	return out

static func world_to_chunk(pos: Vector3) -> Vector2i:
	return Vector2i(int(floor(pos.x / WorldMath.CHUNK_SIZE)), int(floor(pos.z / WorldMath.CHUNK_SIZE)))

func sample_height_fast(x: float, z: float) -> float:
	var cs := WorldMath.CHUNK_SIZE
	var cc := Vector2i(int(floor(x / cs)), int(floor(z / cs)))
	if _chunks.has(cc):
		var rec: Dictionary = _chunks[cc]
		var res: int = rec["res"]
		var heights: PackedFloat32Array = rec["heights"]
		var fx := clampf((x - float(rec["ox"])) / cs * float(res), 0.0, float(res) - 0.0001)
		var fz := clampf((z - float(rec["oz"])) / cs * float(res), 0.0, float(res) - 0.0001)
		var ix := int(fx)
		var iz := int(fz)
		var tx := fx - float(ix)
		var tz := fz - float(iz)
		var stride := res + 1
		var i00 := iz * stride + ix
		var h00 := heights[i00]
		var h10 := heights[i00 + 1]
		var h01 := heights[i00 + stride]
		var h11 := heights[i00 + stride + 1]
		return lerpf(lerpf(h00, h10, tx), lerpf(h01, h11, tx), tz)
	return WorldMath.get_height(x, z)

func sample_normal_fast(x: float, z: float, eps := 1.2) -> Vector3:
	var hl := sample_height_fast(x - eps, z)
	var hr := sample_height_fast(x + eps, z)
	var hd := sample_height_fast(x, z - eps)
	var hu := sample_height_fast(x, z + eps)
	return Vector3(hl - hr, 2.0 * eps, hd - hu).normalized()

func update_streaming(player_pos: Vector3, active_cam: Camera3D, delta := 0.016) -> bool:
	if _cloud_ring != null:
		_cloud_ring.position = Vector3(player_pos.x, 0.0, player_pos.z)
		_cloud_ring.rotate_y(delta * 0.0032)

	var pc := world_to_chunk(player_pos)
	if pc != _last_player_chunk:
		_last_player_chunk = pc
		_reconcile_chunks(pc)

	if not _build_queue.is_empty():
		var job: Dictionary = _build_queue.pop_front()
		var cc: Vector2i = job["coord"]
		if maxi(absi(cc.x - pc.x), absi(cc.y - pc.y)) <= FAR_RADIUS:
			_build_chunk_now(cc, int(job["lod"]), bool(job["col"]))

	if active_cam != null:
		_cull_chunks_to_camera(active_cam, pc)

	if shadow_map != null and shadow_map.update_rolling(self, Vector2(player_pos.x, player_pos.z)):
		_sync_world_shadow_uniforms()
		return true
	return false

func _cull_chunks_to_camera(cam: Camera3D, player_chunk: Vector2i) -> void:
	var cam_pos := cam.global_position
	var cam_fwd := -cam.global_basis.z
	cam_fwd.y = 0.0
	if cam_fwd.length_squared() > 0.001:
		cam_fwd = cam_fwd.normalized()

	var vis_count := 0
	var chunk_radius := WorldMath.CHUNK_SIZE * 0.85

	for key in _chunks.keys():
		var cc: Vector2i = key
		var rec: Dictionary = _chunks[cc]
		var node: Node3D = rec["node"]

		if cc == player_chunk:
			node.visible = true
			vis_count += 1
			continue

		var cpos: Vector3 = rec["center"]
		var flat_to := Vector3(cpos.x - cam_pos.x, 0.0, cpos.z - cam_pos.z)
		var dist := flat_to.length()

		var in_view := true
		if dist > chunk_radius * 0.72:
			var dot_fwd := flat_to.dot(cam_fwd) / dist
			var cone_min := -0.15 if maxi(absi(cc.x - player_chunk.x), absi(cc.y - player_chunk.y)) <= 1 else 0.20
			if dot_fwd < cone_min:
				in_view = false
			elif cone_min > 0.0:
				in_view = cam.is_position_in_frustum(cpos) \
					or cam.is_position_in_frustum(cpos + Vector3(0.0, 50.0, 0.0)) \
					or cam.is_position_in_frustum(cpos + Vector3(chunk_radius * 0.5, 12.0, 0.0)) \
					or cam.is_position_in_frustum(cpos + Vector3(-chunk_radius * 0.5, 12.0, 0.0)) \
					or cam.is_position_in_frustum(cpos + Vector3(0.0, 12.0, chunk_radius * 0.5)) \
					or cam.is_position_in_frustum(cpos + Vector3(0.0, 12.0, -chunk_radius * 0.5))

		node.visible = in_view
		if in_view:
			vis_count += 1

	chunks_visible_count = vis_count

func _reconcile_chunks(center: Vector2i) -> void:
	var to_remove: Array[Vector2i] = []
	for key in _chunks.keys():
		var cc: Vector2i = key
		if maxi(absi(cc.x - center.x), absi(cc.y - center.y)) > FAR_RADIUS + 1:
			to_remove.append(cc)
	for cc in to_remove:
		var rec: Dictionary = _chunks[cc]
		(rec["node"] as Node3D).queue_free()
		_chunks.erase(cc)
	chunks_loaded_count = _chunks.size()

	_build_queue.clear()
	for ring in range(0, FAR_RADIUS + 1):
		for dz in range(-ring, ring + 1):
			for dx in range(-ring, ring + 1):
				if maxi(absi(dx), absi(dz)) != ring:
					continue
				var cc := Vector2i(center.x + dx, center.y + dz)
				var want_lod := 0 if ring <= NEAR_RADIUS else 1
				var want_col := ring <= COLLISION_RADIUS
				if not _chunks.has(cc):
					_build_queue.append({"coord": cc, "lod": want_lod, "col": want_col})
				else:
					var rec: Dictionary = _chunks[cc]
					if int(rec["lod"]) > want_lod or (want_col and not bool(rec["has_col"])):
						_build_queue.append({"coord": cc, "lod": want_lod, "col": want_col})

func _setup_lighting_and_sky() -> void:
	# Align DirectionalLight3D EXACTLY to WorldMath.SUN_DIR so Sky sun disc + all shaders match 100%!
	var sun := DirectionalLight3D.new()
	sun.name = "SunLight"
	sun.light_color = Color(1.0, 0.96, 0.86)
	sun.light_energy = 1.0
	sun.shadow_enabled = false
	sun.transform = Transform3D.IDENTITY.looking_at(-WorldMath.SUN_DIR.normalized(), Vector3.UP)
	add_child(sun)

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = load("res://shaders/stylized_sky.gdshader")
	sky.sky_material = sky_mat
	env.sky = sky

	env.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	env.fog_enabled = false
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.tonemap_exposure = 1.0

	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = env
	add_child(we)

func _build_ghibli_cloud_ring() -> void:
	_cloud_ring = Node3D.new()
	_cloud_ring.name = "GhibliCloudRing"
	add_child(_cloud_ring)

	var tex1 := load("res://assets/textures/ghibli_cloud.png")
	var tex2 := load("res://assets/textures/ghibli_cloud_2.png")

	var mat1 := StandardMaterial3D.new()
	mat1.albedo_texture = tex1
	mat1.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat1.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat1.disable_fog = true
	mat1.cull_mode = BaseMaterial3D.CULL_DISABLED

	var mat2 := mat1.duplicate() as StandardMaterial3D
	mat2.albedo_texture = tex2

	var cloud_specs := [
		[-112.0, 405.0, 158.0, 260.0, 155.0, 1],
		[-98.0, 425.0, 128.0, 180.0, 90.0, 0],
		[-56.0, 385.0, 172.0, 235.0, 138.0, 1],
		[-44.0, 415.0, 134.0, 150.0, 76.0, 0],
		[-155.0, 395.0, 146.0, 220.0, 118.0, 0],
		[-12.0, 400.0, 150.0, 190.0, 102.0, 0],
		[34.0, 390.0, 162.0, 240.0, 142.0, 1],
		[85.0, 410.0, 144.0, 200.0, 106.0, 0],
		[135.0, 395.0, 166.0, 245.0, 145.0, 1],
		[178.0, 405.0, 138.0, 185.0, 96.0, 0],
	]

	var xforms_0: Array[Transform3D] = []
	var xforms_1: Array[Transform3D] = []
	for cs in cloud_specs:
		var ang := deg_to_rad(float(cs[0]))
		var dist: float = cs[1]
		var cy: float = cs[2]
		var cw: float = cs[3]
		var ch: float = cs[4]
		var variant: int = cs[5]

		var pos := Vector3(cos(ang) * dist, cy, sin(ang) * dist)
		var xf := Transform3D.IDENTITY.looking_at(Vector3(0.0, cy * 0.72, 0.0) - pos, Vector3.UP)
		xf.basis = xf.basis.scaled(Vector3(cw, ch, 1.0))
		xf.origin = pos
		if variant == 1:
			xforms_1.append(xf)
		else:
			xforms_0.append(xf)

	var unit_quad := QuadMesh.new()
	unit_quad.size = Vector2(1.0, 1.0)
	_spawn_mm(_cloud_ring, unit_quad, mat1, xforms_0, [], false, 0.0)
	_spawn_mm(_cloud_ring, unit_quad, mat2, xforms_1, [], false, 0.0)

func _setup_shared_materials() -> void:
	var grass_tex := load("res://assets/textures/grass_albedo.jpg")
	var rock_tex := load("res://assets/textures/rock_albedo.jpg")
	var sand_tex := load("res://assets/textures/sand_albedo.jpg")
	var bark_tex := load("res://assets/textures/bark_albedo.jpg")
	var wash_tex := load("res://assets/textures/macro_wash.png")
	var caustics_tex := load("res://assets/textures/caustics_tile.png")

	_terrain_mat = ShaderMaterial.new()
	_terrain_mat.shader = load("res://shaders/stylized_terrain.gdshader")
	_terrain_mat.set_shader_parameter("grass_albedo", grass_tex)
	_terrain_mat.set_shader_parameter("rock_albedo", rock_tex)
	_terrain_mat.set_shader_parameter("sand_albedo", sand_tex)
	_terrain_mat.set_shader_parameter("macro_wash", wash_tex)

	_water_mat = ShaderMaterial.new()
	_water_mat.shader = load("res://shaders/stylized_water.gdshader")
	_water_mat.set_shader_parameter("caustics_tex", caustics_tex)

	_rock_mat = ShaderMaterial.new()
	_rock_mat.shader = load("res://shaders/stylized_rock.gdshader")
	_rock_mat.set_shader_parameter("rock_albedo", rock_tex)
	_rock_mat.set_shader_parameter("grass_albedo", grass_tex)

	_tree_mat = ShaderMaterial.new()
	_tree_mat.shader = load("res://shaders/stylized_foliage.gdshader")

	_trunk_mat = ShaderMaterial.new()
	_trunk_mat.shader = load("res://shaders/stylized_bark.gdshader")
	_trunk_mat.set_shader_parameter("bark_albedo", bark_tex)
	_trunk_mat.set_shader_parameter("bark_tint", Color(0.86, 0.72, 0.58))
	_trunk_mat.set_shader_parameter("is_birch", 0.0)

	_birch_trunk_mat = ShaderMaterial.new()
	_birch_trunk_mat.shader = load("res://shaders/stylized_bark.gdshader")
	_birch_trunk_mat.set_shader_parameter("bark_albedo", bark_tex)
	_birch_trunk_mat.set_shader_parameter("is_birch", 1.0)

	_reed_mat = ShaderMaterial.new()
	_reed_mat.shader = load("res://shaders/stylized_foliage.gdshader")
	_reed_mat.set_shader_parameter("wind_strength", 0.14)
	_reed_mat.set_shader_parameter("darken_bottom", 0.16)

	var occ_sh := ShaderMaterial.new()
	occ_sh.shader = load("res://shaders/depth_occluder.gdshader")
	_occluder_mat = occ_sh

	_shadow_mat = ShaderMaterial.new()
	_shadow_mat.shader = load("res://shaders/ground_shadow.gdshader")

	_trunk_shape = CylinderShape3D.new()
	_trunk_shape.radius = 0.55
	_trunk_shape.height = 5.4

	_boulder_shape = SphereShape3D.new()
	_boulder_shape.radius = 0.82

func _build_indexed_terrain_mesh(ox: float, oz: float, res: int) -> Dictionary:
	var step := WorldMath.CHUNK_SIZE / float(res)
	var stride := res + 1
	var vcount := stride * stride

	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var heights := PackedFloat32Array()
	verts.resize(vcount)
	norms.resize(vcount)
	cols.resize(vcount)
	heights.resize(vcount)

	var min_h := 9999.0
	var max_h := -9999.0

	for iz in range(stride):
		var z := oz + float(iz) * step
		for ix in range(stride):
			var x := ox + float(ix) * step
			var idx := iz * stride + ix
			var y := WorldMath.get_height(x, z)
			heights[idx] = y
			min_h = minf(min_h, y)
			max_h = maxf(max_h, y)
			verts[idx] = Vector3(x, y, z)

	for iz in range(stride):
		for ix in range(stride):
			var idx := iz * stride + ix
			var y := heights[idx]
			var x := verts[idx].x
			var z := verts[idx].z

			var hl := heights[idx - 1] if ix > 0 else WorldMath.get_height(x - step, z)
			var hr := heights[idx + 1] if ix < res else WorldMath.get_height(x + step, z)
			var hd := heights[idx - stride] if iz > 0 else WorldMath.get_height(x, z - step)
			var hu := heights[idx + stride] if iz < res else WorldMath.get_height(x, z + step)
			norms[idx] = Vector3(hl - hr, 2.0 * step, hd - hu).normalized()

			var sand := 0.0
			var wet := 0.0
			var rock_b := 0.0
			if y < WorldMath.WATER_Y + 2.2:
				sand = clampf(1.0 - (y - 0.25) / 1.95, 0.0, 1.0)
				wet = clampf(1.0 - (y + 0.45) / 0.95, 0.0, 1.0)
			if y > 46.0:
				rock_b = clampf((y - 46.0) / 22.0, 0.0, 1.0)
			var wf_d := (Vector2(x, z) - WorldMath.WATERFALL_POS).length()
			if wf_d < 34.0 and y > 0.5 and y < 22.0:
				rock_b = maxf(rock_b, clampf(1.0 - wf_d / 34.0, 0.0, 0.85))
			var trail := WorldMath.get_trail_mask(x, z) if y > 1.4 else 0.0
			cols[idx] = Color(sand, rock_b, wet, trail)

	var indices := PackedInt32Array()
	indices.resize(res * res * 6)
	var ii := 0
	for iz in range(res):
		for ix in range(res):
			var i00 := iz * stride + ix
			var i10 := i00 + 1
			var i01 := i00 + stride
			var i11 := i01 + 1
			indices[ii] = i00
			indices[ii + 1] = i10
			indices[ii + 2] = i11
			indices[ii + 3] = i00
			indices[ii + 4] = i11
			indices[ii + 5] = i01
			ii += 6

	# Deep border skirts along all 4 edges (26m on far mountains -> ZERO sky cracks anywhere!)
	var skirt_drop := 10.0 if res >= 16 else 26.0
	var e_n := PackedInt32Array(); var e_s := PackedInt32Array()
	var e_w := PackedInt32Array(); var e_e := PackedInt32Array()
	for i in range(stride):
		e_n.append(i)
		e_s.append(res * stride + i)
		e_w.append(i * stride)
		e_e.append(i * stride + res)
	for edge in [e_n, e_s, e_w, e_e]:
		var edge_arr: PackedInt32Array = edge
		var start_idx := verts.size()
		for i in range(stride):
			var top_i := edge_arr[i]
			verts.append(verts[top_i] - Vector3(0.0, skirt_drop, 0.0))
			norms.append(norms[top_i])
			cols.append(cols[top_i])
		for i in range(res):
			var t0 := edge_arr[i]
			var t1 := edge_arr[i + 1]
			var b0 := start_idx + i
			var b1 := start_idx + i + 1
			indices.append(t0); indices.append(b0); indices.append(t1)
			indices.append(t1); indices.append(b0); indices.append(b1)
			indices.append(t0); indices.append(t1); indices.append(b0)
			indices.append(t1); indices.append(b1); indices.append(b0)

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = indices

	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	return {
		"mesh": mesh,
		"heights": heights,
		"min_h": min_h,
		"max_h": max_h,
	}

func _build_lowpoly_occluder(ox: float, oz: float, src_heights: PackedFloat32Array, src_res: int) -> ArrayMesh:
	var ores := 6
	var ostride := ores + 1
	var step := WorldMath.CHUNK_SIZE / float(ores)
	var verts := PackedVector3Array()
	verts.resize(ostride * ostride)

	for iz in range(ostride):
		var sz := int(round(float(iz) / float(ores) * float(src_res)))
		for ix in range(ostride):
			var sx := int(round(float(ix) / float(ores) * float(src_res)))
			var h := src_heights[sz * (src_res + 1) + sx]
			verts[iz * ostride + ix] = Vector3(ox + float(ix) * step, h, oz + float(iz) * step)

	var indices := PackedInt32Array()
	indices.resize(ores * ores * 6)
	var ii := 0
	for iz in range(ores):
		for ix in range(ores):
			var i00 := iz * ostride + ix
			var i10 := i00 + 1
			var i01 := i00 + ostride
			var i11 := i01 + 1
			indices[ii] = i00; indices[ii + 1] = i10; indices[ii + 2] = i11
			indices[ii + 3] = i00; indices[ii + 4] = i11; indices[ii + 5] = i01
			ii += 6

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

func _build_chunk_now(cc: Vector2i, lod: int, need_col: bool) -> void:
	if _chunks.has(cc):
		var old: Dictionary = _chunks[cc]
		(old["node"] as Node3D).queue_free()
		_chunks.erase(cc)

	var chunk_root := Node3D.new()
	chunk_root.name = "Chunk_%d_%d" % [cc.x, cc.y]
	add_child(chunk_root)

	var ox := float(cc.x) * WorldMath.CHUNK_SIZE
	var oz := float(cc.y) * WorldMath.CHUNK_SIZE
	# Crisper 22x22 near terrain for Hytale cliff ledges & riverbanks (only ~968 tris/chunk!)
	var res := 22 if lod == 0 else 10

	var built := _build_indexed_terrain_mesh(ox, oz, res)
	var t_mesh: ArrayMesh = built["mesh"]
	var heights: PackedFloat32Array = built["heights"]
	var min_h: float = built["min_h"]
	var max_h: float = built["max_h"]

	var t_mi := MeshInstance3D.new()
	t_mi.mesh = t_mesh
	t_mi.material_override = _terrain_mat
	t_mi.layers = 1
	t_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	chunk_root.add_child(t_mi)

	if lod == 0:
		var occ := MeshInstance3D.new()
		occ.mesh = _build_lowpoly_occluder(ox, oz, heights, res)
		occ.material_override = _occluder_mat
		occ.layers = 4
		occ.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		chunk_root.add_child(occ)

	if need_col:
		var body := StaticBody3D.new()
		var hshape := HeightMapShape3D.new()
		hshape.map_width = res + 1
		hshape.map_depth = res + 1
		hshape.map_data = heights
		var cs := CollisionShape3D.new()
		cs.shape = hshape
		var cell_scale := WorldMath.CHUNK_SIZE / float(res)
		cs.scale = Vector3(cell_scale, 1.0, cell_scale)
		cs.position = Vector3(ox + WorldMath.CHUNK_SIZE * 0.5, 0.0, oz + WorldMath.CHUNK_SIZE * 0.5)
		body.add_child(cs)
		chunk_root.add_child(body)

	var mid_h := clampf((min_h + max_h) * 0.5, 0.0, 50.0)
	_chunks[cc] = {
		"node": chunk_root,
		"lod": lod,
		"has_col": need_col,
		"center": Vector3(ox + WorldMath.CHUNK_SIZE * 0.5, mid_h, oz + WorldMath.CHUNK_SIZE * 0.5),
		"res": res,
		"ox": ox,
		"oz": oz,
		"heights": heights,
	}
	chunks_loaded_count = _chunks.size()

	if min_h < WorldMath.WATER_Y + 0.2:
		_add_chunk_water(chunk_root, ox, oz, lod)

	if lod == 0:
		_populate_near_chunk_props(chunk_root, cc, ox, oz, need_col)
	elif max_h > 1.5 and min_h < 44.0:
		_populate_far_horizon_trees(chunk_root, cc, ox, oz)

func _add_chunk_water(parent: Node3D, ox: float, oz: float, lod: int) -> void:
	var wres := 12 if lod == 0 else 5
	var step := WorldMath.CHUNK_SIZE / float(wres)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var stride := wres + 1
	var pts := PackedVector3Array()
	var wcols := PackedColorArray()
	var active := PackedByteArray()
	pts.resize(stride * stride)
	wcols.resize(stride * stride)
	active.resize(stride * stride)

	for iz in range(stride):
		var z := oz + float(iz) * step
		for ix in range(stride):
			var x := ox + float(ix) * step
			var idx := iz * stride + ix
			var th := sample_height_fast(x, z)
			var depth := WorldMath.WATER_Y - th
			pts[idx] = Vector3(x, WorldMath.WATER_Y, z)
			active[idx] = 1 if depth > -1.4 else 0
			var depth_n := clampf(depth / 7.0, 0.0, 1.0)
			var plunge_d := (Vector2(x, z) - Vector2(-6.0, -87.0)).length()
			var splash := clampf(1.0 - plunge_d / 18.0, 0.0, 1.0)
			wcols[idx] = Color(depth_n, splash, 0.0, 1.0)

	var has_tris := false
	for iz in range(wres):
		for ix in range(wres):
			var i00 := iz * stride + ix
			var i10 := i00 + 1
			var i01 := i00 + stride
			var i11 := i01 + 1
			if active[i00] == 0 and active[i10] == 0 and active[i01] == 0 and active[i11] == 0:
				continue
			has_tris = true
			for vi in [i00, i10, i11, i00, i11, i01]:
				st.set_normal(Vector3.UP)
				st.set_color(wcols[vi])
				st.add_vertex(pts[vi])

	if not has_tris:
		return
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = _water_mat
	mi.layers = 1
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)

func _add_directional_shadow(st: SurfaceTool, ox: float, oz: float, radius_side: float, length_sun: float, offset_along: float) -> void:
	# 2x2 subdivided terrain-conforming directional shadow stretched opposite SUN_DIR.xz!
	var fwd := SHADOW_DIR_XZ
	var right := Vector2(fwd.y, -fwd.x)
	var cx := ox + fwd.x * offset_along
	var cz := oz + fwd.y * offset_along

	var pts: Array[Vector3] = []
	for iz in range(3):
		var v := float(iz) * 0.5
		var d_fwd := (v - 0.5) * 2.0 * length_sun
		for ix in range(3):
			var u := float(ix) * 0.5
			var d_side := (u - 0.5) * 2.0 * radius_side
			var wx := cx + right.x * d_side + fwd.x * d_fwd
			var wz := cz + right.y * d_side + fwd.y * d_fwd
			var wy := sample_height_fast(wx, wz) + 0.10
			pts.append(Vector3(wx, wy, wz))

	for iz in range(2):
		for ix in range(2):
			var u0 := float(ix) * 0.5; var u1 := u0 + 0.5
			var v0 := float(iz) * 0.5; var v1 := v0 + 0.5
			var p00 := pts[iz * 3 + ix]; var p10 := pts[iz * 3 + ix + 1]
			var p01 := pts[(iz + 1) * 3 + ix]; var p11 := pts[(iz + 1) * 3 + ix + 1]
			st.set_uv(Vector2(u0, v0)); st.add_vertex(p00)
			st.set_uv(Vector2(u1, v0)); st.add_vertex(p10)
			st.set_uv(Vector2(u1, v1)); st.add_vertex(p11)
			st.set_uv(Vector2(u0, v0)); st.add_vertex(p00)
			st.set_uv(Vector2(u1, v1)); st.add_vertex(p11)
			st.set_uv(Vector2(u0, v1)); st.add_vertex(p01)

func _populate_near_chunk_props(parent: Node3D, cc: Vector2i, ox: float, oz: float, add_col := false) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(cc) ^ 0x51A7F3

	var pine_xforms: Array[Transform3D] = []
	var broad_xforms: Array[Transform3D] = []
	var birch_xforms: Array[Transform3D] = []
	var bush_xforms: Array[Transform3D] = []
	var reed_xforms: Array[Transform3D] = []
	var reed_cols: Array[Color] = []
	var rock_xforms: Array[Transform3D] = []

	var casters: Array[Vector4] = []

	var prop_body: StaticBody3D = null
	if add_col:
		prop_body = StaticBody3D.new()
		prop_body.name = "PropColliders"
		parent.add_child(prop_body)

	var bv := WorldMath.get_biome_value(ox + 46.0, oz + 46.0)
	var tree_target := 22 if bv > 0.0 else 17

	for _i in range(tree_target * 4):
		if pine_xforms.size() + broad_xforms.size() + birch_xforms.size() >= tree_target:
			break
		var x := ox + rng.randf() * WorldMath.CHUNK_SIZE
		var z := oz + rng.randf() * WorldMath.CHUNK_SIZE
		var grove := WorldMath.get_forest_density(x, z)
		if rng.randf() > clampf((grove - 0.26) * 1.95, 0.05, 1.0):
			continue
		if not _can_place_tree_fast(x, z):
			continue
		if WorldMath.get_trail_mask(x, z) > 0.25:
			continue
		var h := sample_height_fast(x, z)
		var gn := sample_normal_fast(x, z)
		if gn.y < 0.80:
			continue

		var yaw := rng.randf() * TAU
		var gtype := WorldMath.get_grove_type(x, z)
		var roll := rng.randf()

		var kind := 0 # 0=pine, 1=oak, 2=birch
		if gtype == 2:
			kind = 0 if roll < 0.72 else (1 if roll < 0.90 else 2)
		elif gtype == 1:
			kind = 2 if roll < 0.62 else (1 if roll < 0.88 else 0)
		else:
			kind = 1 if roll < 0.50 else (0 if roll < 0.80 else 2)

		if kind == 0:
			var sc := rng.randf_range(0.84, 1.26)
			var b := Basis(Vector3.UP, yaw).scaled(Vector3(sc, sc * rng.randf_range(0.92, 1.18), sc))
			pine_xforms.append(Transform3D(b, Vector3(x, h - 0.55, z)))
			casters.append(Vector4(x, z, 5.2 * sc, 15.0 * sc))
			if prop_body != null:
				var col := CollisionShape3D.new()
				col.shape = _trunk_shape
				col.position = Vector3(x, h + 2.2, z)
				col.scale = Vector3(sc, 1.0, sc)
				prop_body.add_child(col)
		elif kind == 1:
			var sc := rng.randf_range(0.88, 1.32)
			var b := Basis(Vector3.UP, yaw).scaled(Vector3(sc, sc * rng.randf_range(0.90, 1.14), sc))
			broad_xforms.append(Transform3D(b, Vector3(x, h - 0.40, z)))
			casters.append(Vector4(x, z, 6.6 * sc, 15.5 * sc))
			if prop_body != null:
				var col := CollisionShape3D.new()
				col.shape = _trunk_shape
				col.position = Vector3(x, h + 2.2, z)
				col.scale = Vector3(sc * 1.15, 1.0, sc * 1.15)
				prop_body.add_child(col)
		else:
			var sc := rng.randf_range(0.86, 1.24)
			var b := Basis(Vector3.UP, yaw).scaled(Vector3(sc, sc * rng.randf_range(0.94, 1.16), sc))
			birch_xforms.append(Transform3D(b, Vector3(x, h - 0.40, z)))
			casters.append(Vector4(x, z, 4.8 * sc, 13.5 * sc))
			if prop_body != null:
				var col := CollisionShape3D.new()
				col.shape = _trunk_shape
				col.position = Vector3(x, h + 2.2, z)
				col.scale = Vector3(sc * 0.85, 1.0, sc * 0.85)
				prop_body.add_child(col)

	for _i in range(14):
		var x := ox + rng.randf() * WorldMath.CHUNK_SIZE
		var z := oz + rng.randf() * WorldMath.CHUNK_SIZE
		var h := sample_height_fast(x, z)
		if h < 1.35 or h > 34.0:
			continue
		if (Vector2(x, z) - WorldMath.PLAYER_SPAWN_XZ).length() < 10.0:
			continue
		if WorldMath.get_trail_mask(x, z) > 0.20:
			continue
		if sample_normal_fast(x, z).y < 0.82:
			continue
		var sc := rng.randf_range(0.75, 1.30)
		var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(sc, sc * rng.randf_range(0.82, 1.12), sc))
		bush_xforms.append(Transform3D(b, Vector3(x, h - 0.12, z)))
		casters.append(Vector4(x, z, 2.0 * sc, 3.8 * sc))

	for _i in range(55):
		var x := ox + rng.randf() * WorldMath.CHUNK_SIZE
		var z := oz + rng.randf() * WorldMath.CHUNK_SIZE
		var h := sample_height_fast(x, z)
		if h < -0.55 or h > 0.75:
			continue
		var sc := rng.randf_range(0.85, 1.45)
		var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(sc, sc, sc))
		reed_xforms.append(Transform3D(b, Vector3(x, h - 0.06, z)))
		reed_cols.append(Color(0.62, 0.64, 0.28) if rng.randf() < 0.42 else Color(0.36, 0.68, 0.28))

	for _i in range(6):
		var x := ox + rng.randf() * WorldMath.CHUNK_SIZE
		var z := oz + rng.randf() * WorldMath.CHUNK_SIZE
		var h := sample_height_fast(x, z)
		if h < -0.2 or h > 38.0:
			continue
		if (Vector2(x, z) - WorldMath.PLAYER_SPAWN_XZ).length() < 13.0:
			continue
		if WorldMath.get_trail_mask(x, z) > 0.25:
			continue
		var sc := rng.randf_range(1.25, 3.1)
		var sy_s := rng.randf_range(0.55, 0.88)
		var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(sc, sc * sy_s, sc * rng.randf_range(0.85, 1.25)))
		rock_xforms.append(Transform3D(b, Vector3(x, h + sc * 0.12, z)))
		casters.append(Vector4(x, z, 1.8 * sc, 3.6 * sc))
		if prop_body != null:
			var col := CollisionShape3D.new()
			col.shape = _boulder_shape
			col.position = Vector3(x, h + sc * 0.18, z)
			col.scale = Vector3(sc, sc * sy_s, sc)
			prop_body.add_child(col)

	if cc != Vector2i(0, 0) and cc != Vector2i(-1, 0) and rng.randf() < 0.22:
		var rx := ox + rng.randf_range(24.0, WorldMath.CHUNK_SIZE - 24.0)
		var rz := oz + rng.randf_range(24.0, WorldMath.CHUNK_SIZE - 24.0)
		var rh := sample_height_fast(rx, rz)
		if rh > 4.0 and rh < 34.0 and sample_normal_fast(rx, rz).y > 0.86:
			_add_procedural_stone_arch(parent, prop_body, Vector3(rx, rh, rz), rng.randf() * TAU)
			casters.append(Vector4(rx, rz, 4.4, 9.5))

	if _chunks.has(cc):
		_chunks[cc]["casters"] = casters

	_spawn_mm(parent, TreeMeshes.get_pine_trunk(), _trunk_mat, pine_xforms, [], false, 175.0)
	_spawn_mm(parent, TreeMeshes.get_pine_canopy(), _tree_mat, pine_xforms, [], false, 300.0)
	_spawn_mm(parent, TreeMeshes.get_broadleaf_trunk(), _trunk_mat, broad_xforms, [], false, 165.0)
	_spawn_mm(parent, TreeMeshes.get_broadleaf_canopy(), _tree_mat, broad_xforms, [], false, 300.0)
	_spawn_mm(parent, TreeMeshes.get_birch_trunk(), _birch_trunk_mat, birch_xforms, [], false, 165.0)
	_spawn_mm(parent, TreeMeshes.get_birch_canopy(), _tree_mat, birch_xforms, [], false, 300.0)
	_spawn_mm(parent, TreeMeshes.get_meadow_bush(), _tree_mat, bush_xforms, [], false, 130.0)
	_spawn_mm(parent, TreeMeshes.get_reed_cluster(), _reed_mat, reed_xforms, reed_cols, false, 88.0)
	_spawn_mm(parent, TreeMeshes.get_faceted_boulder(101), _rock_mat, rock_xforms, [], false, 155.0)

func _add_procedural_stone_arch(parent: Node3D, prop_body: StaticBody3D, pos: Vector3, yaw: float) -> void:
	var arch := Node3D.new()
	arch.position = pos
	arch.rotation.y = yaw
	parent.add_child(arch)

	for sx in [-2.6, 2.6]:
		var p := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(1.15, 5.2, 1.15)
		p.mesh = pm; p.material_override = _rock_mat; p.layers = 1
		p.position = Vector3(sx, 2.4, 0.0)
		arch.add_child(p)
		if prop_body != null:
			var col := CollisionShape3D.new()
			var csh := BoxShape3D.new(); csh.size = Vector3(1.2, 5.2, 1.2)
			col.shape = csh
			col.position = pos + Vector3(cos(yaw) * sx, 2.4, -sin(yaw) * sx)
			prop_body.add_child(col)

	var lintel := MeshInstance3D.new()
	var lm := BoxMesh.new()
	lm.size = Vector3(7.4, 1.05, 1.45)
	lintel.mesh = lm; lintel.material_override = _rock_mat; lintel.layers = 1
	lintel.position = Vector3(0.0, 5.3, 0.0)
	lintel.rotation_degrees.z = 2.5
	arch.add_child(lintel)

func _populate_far_horizon_trees(parent: Node3D, cc: Vector2i, ox: float, oz: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(cc) ^ 0x123456
	var p_xforms: Array[Transform3D] = []
	var b_xforms: Array[Transform3D] = []
	var br_xforms: Array[Transform3D] = []
	for _i in range(44):
		var x := ox + rng.randf() * WorldMath.CHUNK_SIZE
		var z := oz + rng.randf() * WorldMath.CHUNK_SIZE
		var grove := WorldMath.get_forest_density(x, z)
		if rng.randf() > clampf((grove - 0.18) * 1.85, 0.14, 1.0):
			continue
		if not _can_place_tree_fast(x, z):
			continue
		var h := sample_height_fast(x, z)
		if sample_normal_fast(x, z, 2.5).y < 0.78:
			continue
		var gtype := WorldMath.get_grove_type(x, z)
		var roll := rng.randf()
		if gtype == 2 or roll < 0.42:
			var sc := rng.randf_range(0.95, 1.40)
			var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(sc, sc, sc))
			p_xforms.append(Transform3D(b, Vector3(x, h - 1.2, z)))
		elif gtype == 1 and roll < 0.75:
			var sc := rng.randf_range(0.95, 1.38)
			var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(sc, sc, sc))
			br_xforms.append(Transform3D(b, Vector3(x, h - 1.2, z)))
		else:
			var sc := rng.randf_range(1.05, 1.50)
			var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(sc, sc, sc))
			b_xforms.append(Transform3D(b, Vector3(x, h - 1.4, z)))

	_spawn_mm(parent, TreeMeshes.get_pine_canopy(), _tree_mat, p_xforms, [], false, 410.0)
	_spawn_mm(parent, TreeMeshes.get_broadleaf_trunk(), _trunk_mat, b_xforms, [], false, 410.0)
	_spawn_mm(parent, TreeMeshes.get_broadleaf_canopy(), _tree_mat, b_xforms, [], false, 410.0)
	_spawn_mm(parent, TreeMeshes.get_birch_trunk(), _birch_trunk_mat, br_xforms, [], false, 410.0)
	_spawn_mm(parent, TreeMeshes.get_birch_canopy(), _tree_mat, br_xforms, [], false, 410.0)

func _can_place_tree_fast(x: float, z: float) -> bool:
	var h := sample_height_fast(x, z)
	if h < 2.3 or h > 40.0:
		return false
	if z < -92.0 and z > -290.0 and absf(x - WorldMath.upper_river_center_x(z)) < 16.0:
		return false
	if (Vector2(x, z) - WorldMath.PLAYER_SPAWN_XZ).length() < 26.0:
		return false
	if x > -42.0 and x < 34.0 and z > -98.0 and z < 72.0:
		return false
	if (Vector2(x, z) - WorldMath.RUINS_CENTER).length() < 22.0:
		return false
	return true

func _spawn_mm(parent: Node3D, mesh: Mesh, mat: Material, xforms: Array[Transform3D], cols: Array[Color], cast_shadow: bool, vis_end := 0.0) -> void:
	if xforms.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = not cols.is_empty()
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in range(xforms.size()):
		mm.set_instance_transform(i, xforms[i])
		if not cols.is_empty():
			mm.set_instance_color(i, cols[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.layers = 1
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if vis_end > 0.0:
		mmi.visibility_range_end = vis_end
	parent.add_child(mmi)

func _build_starting_sanctuary_landmarks() -> void:
	# 1. Upper Highland River ribbon flowing down into the iconic 18m Waterfall!
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps_z := 36
	var steps_x := 6
	var z0 := -265.0
	var z1 := -98.2
	var hw := 12.2
	var pts := PackedVector3Array()
	var cols := PackedColorArray()
	pts.resize((steps_z + 1) * (steps_x + 1))
	cols.resize((steps_z + 1) * (steps_x + 1))
	for iz in range(steps_z + 1):
		var tz := float(iz) / float(steps_z)
		var z := lerpf(z0, z1, tz)
		var cx := WorldMath.upper_river_center_x(z)
		for ix in range(steps_x + 1):
			var tx := float(ix) / float(steps_x)
			var x := cx + lerpf(-hw, hw, tx)
			var idx := iz * (steps_x + 1) + ix
			var depth := WorldMath.UPPER_WATER_Y - WorldMath.get_height(x, z)
			if z > -106.0:
				depth = maxf(depth, 1.35)
			var lip := clampf((z - (-110.0)) / 14.0, 0.0, 0.45)
			pts[idx] = Vector3(x, WorldMath.UPPER_WATER_Y, z)
			cols[idx] = Color(clampf(depth / 3.0, 0.0, 1.0), lip, 0.0, 1.0)
	for iz in range(steps_z):
		for ix in range(steps_x):
			var i00 := iz * (steps_x + 1) + ix
			var i10 := i00 + 1
			var i01 := i00 + (steps_x + 1)
			var i11 := i01 + 1
			for vi in [i00, i10, i11, i00, i11, i01]:
				st.set_normal(Vector3.UP); st.set_color(cols[vi]); st.add_vertex(pts[vi])
	var r_mat := _water_mat.duplicate() as ShaderMaterial
	r_mat.set_shader_parameter("flow_speed", 0.09)
	r_mat.set_shader_parameter("flow_dir", Vector2(0.0, -1.0))
	var r_mi := MeshInstance3D.new()
	r_mi.name = "UpperRiverWater"
	r_mi.mesh = st.commit()
	r_mi.material_override = r_mat
	r_mi.layers = 1
	r_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(r_mi)

	# 2. Silky Curved 18m Waterfall Cascade (Print 1!)
	var wst := SurfaceTool.new()
	wst.begin(Mesh.PRIMITIVE_TRIANGLES)
	var su := 14
	var sv := 18
	var w_width := 16.5
	var wcx := -6.0
	var wpts := PackedVector3Array()
	var wuvs := PackedVector2Array()
	wpts.resize((sv + 1) * (su + 1))
	wuvs.resize((sv + 1) * (su + 1))
	for iv in range(sv + 1):
		var v := float(iv) / float(sv)
		var y := lerpf(WorldMath.UPPER_WATER_Y + 0.04, -0.55, pow(v, 1.72))
		var z := lerpf(-99.4, -87.0, pow(v, 0.72))
		for iu in range(su + 1):
			var u := float(iu) / float(su)
			var x_off := lerpf(-w_width * 0.5, w_width * 0.5, u)
			var bow := sin(u * PI) * 1.45 * sin(v * PI)
			var idx := iv * (su + 1) + iu
			wpts[idx] = Vector3(wcx + x_off, y, z + bow)
			wuvs[idx] = Vector2(u, v)
	for iv in range(sv):
		for iu in range(su):
			var i00 := iv * (su + 1) + iu
			var i10 := i00 + 1
			var i01 := i00 + (su + 1)
			var i11 := i01 + 1
			for vi in [i00, i10, i11, i00, i11, i01]:
				wst.set_uv(wuvs[vi]); wst.add_vertex(wpts[vi])
	wst.generate_normals()
	var wf_mat := ShaderMaterial.new()
	wf_mat.shader = load("res://shaders/waterfall.gdshader")
	var wf_mi := MeshInstance3D.new()
	wf_mi.name = "WaterfallCascade"
	wf_mi.mesh = wst.commit()
	wf_mi.material_override = wf_mat
	wf_mi.layers = 1
	add_child(wf_mi)

	# 3. Sculpted Waterfall Cliff Boulders + solid colliders
	var b_specs := [
		[Vector3(-19.5, 6.4, -95.2), Vector3(11.6, 10.8, 11.4), 0.3],
		[Vector3(-29.5, 5.2, -93.0), Vector3(10.8, 9.2, 10.4), 1.4],
		[Vector3(-16.2, 1.4, -89.4), Vector3(6.2, 4.6, 5.8), 2.6],
		[Vector3(7.8, 6.6, -95.2), Vector3(11.8, 10.8, 11.2), 3.7],
		[Vector3(18.2, 5.0, -92.4), Vector3(11.0, 9.0, 10.2), 4.9],
		[Vector3(4.2, 1.3, -88.8), Vector3(5.8, 4.4, 5.4), 5.5],
		[Vector3(-23.0, -0.85, -81.0), Vector3(4.6, 2.2, 4.0), 0.9],
		[Vector3(12.2, -0.95, -81.5), Vector3(4.2, 2.0, 3.8), 2.1],
	]
	var wf_boulders: Array[Transform3D] = []
	for bs in b_specs:
		var b := Basis(Vector3.UP, float(bs[2])).scaled(bs[1] as Vector3)
		wf_boulders.append(Transform3D(b, bs[0] as Vector3))
	_spawn_mm(self, TreeMeshes.get_faceted_boulder(11), _rock_mat, wf_boulders, [], false, 320.0)
	var wf_body := StaticBody3D.new()
	wf_body.name = "WaterfallRockColliders"
	for bs in b_specs:
		var wc := CollisionShape3D.new()
		var ws := SphereShape3D.new()
		var scv: Vector3 = bs[1]
		ws.radius = maxf(scv.x, scv.z) * 0.72
		wc.shape = ws
		wc.position = bs[0] as Vector3
		wf_body.add_child(wc)
	add_child(wf_body)

	# 4. Scenic Print 3 / Card #4 framing meadow bushes + sunward Ghibli Oak casting dappled shadow!
	var shore_bushes: Array[Transform3D] = []
	for bp in [Vector2(-12.5, 42.0), Vector2(-24.0, 44.5), Vector2(-3.0, 39.5), Vector2(-9.5, 53.5)]:
		var by := WorldMath.get_height(bp.x, bp.y)
		if by > 1.2:
			var sc := 1.12
			var bb := Basis(Vector3.UP, bp.x * 0.7).scaled(Vector3(sc, sc * 0.92, sc))
			shore_bushes.append(Transform3D(bb, Vector3(bp.x, by - 0.10, bp.y)))
			_static_casters.append(Vector4(bp.x, bp.y, 2.4, 4.8))
	_spawn_mm(self, TreeMeshes.get_meadow_bush(), _tree_mat, shore_bushes, [], false, 140.0)

	# Framing Ghibli Oak on the sunward right-flank of spawn: casts lush cool shadow across the grass!
	var hero_oaks: Array[Transform3D] = []
	var oak_body := StaticBody3D.new()
	oak_body.name = "SanctuaryOakColliders"
	add_child(oak_body)
	for op in [[Vector2(-0.5, 56.5), 1.18], [Vector2(6.5, 44.0), 1.12]]:
		var p2: Vector2 = op[0]
		var sc: float = op[1]
		var oy := WorldMath.get_height(p2.x, p2.y)
		if oy > 1.6:
			var ob := Basis(Vector3.UP, p2.x * 0.4).scaled(Vector3(sc, sc, sc))
			hero_oaks.append(Transform3D(ob, Vector3(p2.x, oy - 0.40, p2.y)))
			_static_casters.append(Vector4(p2.x, p2.y, 6.8 * sc, 16.5 * sc))
			var oc := CollisionShape3D.new()
			oc.shape = _trunk_shape
			oc.position = Vector3(p2.x, oy + 2.2, p2.y)
			oc.scale = Vector3(sc * 1.15, 1.0, sc * 1.15)
			oak_body.add_child(oc)
	_spawn_mm(self, TreeMeshes.get_broadleaf_trunk(), _trunk_mat, hero_oaks, [], false, 200.0)
	_spawn_mm(self, TreeMeshes.get_broadleaf_canopy(), _tree_mat, hero_oaks, [], false, 300.0)

	# 5. Ancient Stone Ruins & Red Torii Gate on Western Plateau
	_build_ancient_ruins()

func _build_ancient_ruins() -> void:
	var ruins := Node3D.new()
	ruins.name = "AncientRuins"
	var rc := WorldMath.RUINS_CENTER
	var ry := WorldMath.get_height(rc.x, rc.y)
	ruins.position = Vector3(rc.x, ry, rc.y)
	add_child(ruins)

	var red_mat := StandardMaterial3D.new()
	red_mat.albedo_color = Color(0.72, 0.20, 0.15)
	red_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	red_mat.disable_fog = true
	var dark_mat := StandardMaterial3D.new()
	dark_mat.albedo_color = Color(0.18, 0.20, 0.26)
	dark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dark_mat.disable_fog = true
	var ruins_body := StaticBody3D.new()
	ruins_body.name = "RuinsPropColliders"
	ruins.add_child(ruins_body)

	var altar := StaticBody3D.new()
	var ami := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 10.5; cyl.bottom_radius = 11.8; cyl.height = 1.2; cyl.radial_segments = 16
	ami.mesh = cyl; ami.material_override = _rock_mat; ami.layers = 1
	altar.add_child(ami)
	var acol := CollisionShape3D.new()
	var csh := CylinderShape3D.new(); csh.radius = 11.2; csh.height = 1.2
	acol.shape = csh
	altar.add_child(acol)
	altar.position = Vector3(0.0, 0.3, 0.0)
	ruins.add_child(altar)

	var torii := Node3D.new()
	torii.position = Vector3(13.0, 0.0, 1.5)
	torii.rotation_degrees = Vector3(0.0, 84.0, 0.0)
	ruins.add_child(torii)

	for sx in [-3.4, 3.4]:
		var p := MeshInstance3D.new()
		var pm := CylinderMesh.new()
		pm.top_radius = 0.36; pm.bottom_radius = 0.44; pm.height = 9.0; pm.radial_segments = 8
		p.mesh = pm; p.material_override = red_mat; p.position = Vector3(sx, 4.5, 0.0); p.layers = 1
		torii.add_child(p)
		var b := MeshInstance3D.new()
		var bm := CylinderMesh.new()
		bm.top_radius = 0.56; bm.bottom_radius = 0.66; bm.height = 1.1; bm.radial_segments = 8
		b.mesh = bm; b.material_override = dark_mat; b.position = Vector3(sx, 0.55, 0.0); b.layers = 1
		torii.add_child(b)
		var tcol := CollisionShape3D.new()
		var tcsh := CylinderShape3D.new()
		tcsh.radius = 0.56; tcsh.height = 9.0
		tcol.shape = tcsh
		tcol.position = torii.position + Vector3(0.0, 4.5, sx)
		ruins_body.add_child(tcol)

	var nuki := MeshInstance3D.new()
	var nm := BoxMesh.new(); nm.size = Vector3(9.0, 0.55, 0.45)
	nuki.mesh = nm; nuki.material_override = red_mat; nuki.position = Vector3(0.0, 7.2, 0.0); nuki.layers = 1
	torii.add_child(nuki)

	var kasagi := MeshInstance3D.new()
	var km := BoxMesh.new(); km.size = Vector3(10.6, 0.72, 0.85)
	kasagi.mesh = km; kasagi.material_override = dark_mat; kasagi.position = Vector3(0.0, 9.0, 0.0); kasagi.layers = 1
	torii.add_child(kasagi)

	for idx in range(7):
		var ang := float(idx) / 7.0 * TAU + 0.45
		var ph := 3.2 + float((idx * 3) % 5) * 1.1
		var p := MeshInstance3D.new()
		var pm := CylinderMesh.new()
		pm.top_radius = 0.62; pm.bottom_radius = 0.74; pm.height = ph; pm.radial_segments = 8
		p.mesh = pm; p.material_override = _rock_mat; p.layers = 1
		p.position = Vector3(cos(ang) * 10.6, ph * 0.5 + 0.3, sin(ang) * 10.6)
		p.rotation_degrees = Vector3(sin(ang) * 4.0, ang * 40.0, cos(ang) * 4.0)
		ruins.add_child(p)
		var pcol := CollisionShape3D.new()
		var pcsh := CylinderShape3D.new()
		pcsh.radius = 0.72; pcsh.height = ph
		pcol.shape = pcsh
		pcol.position = p.position
		ruins_body.add_child(pcol)
