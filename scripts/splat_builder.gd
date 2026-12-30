class_name SplatBuilder
extends RefCounted

# =========================================================================
# TERARIUM v0.11 — PROCEDURAL 3D GAUSSIAN SPLAT CLOUD BUILDER
# - Samples volumetric/surface 3D Gaussian Splats (position, anisotropic
#   scale, surface normal, per-splat color, emissive flag) into a single
#   1-draw-call MultiMeshInstance3D per animated bone/limb!
# - Guarantees organic hand-drawn pixel-art silhouettes from ALL 360 angles!
# =========================================================================

static var _quad_mesh: QuadMesh

var _positions: Array[Vector3] = []
var _scales: Array[Vector2] = []
var _normals: Array[Vector3] = []
var _colors: Array[Color] = []
var _seeds: Array[float] = []
var _rng: RandomNumberGenerator

func _init(seed_val := 1337) -> void:
	_rng = RandomNumberGenerator.new()
	_rng.seed = seed_val

static func get_splat_quad() -> QuadMesh:
	if _quad_mesh == null:
		_quad_mesh = QuadMesh.new()
		_quad_mesh.size = Vector2(1.0, 1.0)
	return _quad_mesh

func add_splat(pos: Vector3, rad_x: float, rad_y: float, normal: Vector3, col: Color, emissive := false, internal_core := false) -> void:
	_positions.append(pos)
	_scales.append(Vector2(rad_x * 2.0, rad_y * 2.0))
	var n := normal.normalized() if normal.length_squared() > 0.0001 else Vector3.UP
	_normals.append(n)
	var a_flag := 0.22 if internal_core else (0.10 if emissive else 1.0)
	var c := Color(col.r, col.g, col.b, a_flag)
	_colors.append(c)
	_seeds.append(_rng.randf())

func add_ellipsoid(center: Vector3, radii: Vector3, count: int, splat_rad: float, col: Color, emissive := false, jitter := 0.06, top_col: Color = Color(-1, 0, 0), top_thresh := 0.45) -> void:
	# Fibonacci-sphere surface distribution + organic splat jitter (zero bald spots, zero grid lines!)
	var golden := PI * (3.0 - sqrt(5.0))
	for i in range(count):
		var t := (float(i) + 0.5) / float(count)
		var y := 1.0 - 2.0 * t
		var r_ring := sqrt(maxf(0.0, 1.0 - y * y))
		var theta := golden * float(i) + _rng.randf_range(-0.18, 0.18)
		var unit := Vector3(cos(theta) * r_ring, y, sin(theta) * r_ring)
		var p := center + Vector3(unit.x * radii.x, unit.y * radii.y, unit.z * radii.z)
		p += Vector3(_rng.randf_range(-jitter, jitter), _rng.randf_range(-jitter, jitter), _rng.randf_range(-jitter, jitter))
		var n := Vector3(unit.x / maxf(radii.x, 0.01), unit.y / maxf(radii.y, 0.01), unit.z / maxf(radii.z, 0.01)).normalized()
		var sr := splat_rad * _rng.randf_range(0.84, 1.18)
		var sc := col
		if top_col.r >= 0.0 and unit.y > top_thresh:
			sc = top_col
		add_splat(p, sr, sr * _rng.randf_range(0.88, 1.12), n, sc, emissive)

func add_cylinder(p0: Vector3, p1: Vector3, r0: float, r1: float, rings: int, per_ring: int, splat_rad: float, col: Color, emissive := false) -> void:
	var diff := p1 - p0
	var length := diff.length()
	if length < 0.001:
		return
	var up := diff / length
	var ref := Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT
	var ax := up.cross(ref).normalized()
	var az := ax.cross(up).normalized()
	for ri in range(rings):
		var t := float(ri) / float(maxi(rings - 1, 1))
		var c := p0.lerp(p1, t)
		var rad := lerpf(r0, r1, t)
		var ang_off := float(ri) * 0.45
		for si in range(per_ring):
			var a := ang_off + (float(si) / float(per_ring)) * TAU
			var dir := ax * cos(a) + az * sin(a)
			var p := c + dir * rad
			var sr := splat_rad * _rng.randf_range(0.88, 1.14)
			add_splat(p, sr, sr, (dir * 0.85 + up * 0.25).normalized(), col, emissive)

func add_box(center: Vector3, half_size: Vector3, step: float, splat_rad: float, col: Color, emissive := false) -> void:
	# Samples splats cleanly over all 6 faces of an oriented box
	var nx := maxi(2, int(ceilf(half_size.x * 2.0 / step)) + 1)
	var ny := maxi(2, int(ceilf(half_size.y * 2.0 / step)) + 1)
	var nz := maxi(2, int(ceilf(half_size.z * 2.0 / step)) + 1)
	for ix in range(nx):
		var fx := lerpf(-half_size.x, half_size.x, float(ix) / float(nx - 1))
		for iy in range(ny):
			var fy := lerpf(-half_size.y, half_size.y, float(iy) / float(ny - 1))
			for iz in range(nz):
				if ix > 0 and ix < nx - 1 and iy > 0 and iy < ny - 1 and iz > 0 and iz < nz - 1:
					continue
				var fz := lerpf(-half_size.z, half_size.z, float(iz) / float(nz - 1))
				var p := center + Vector3(fx, fy, fz)
				var n := Vector3(fx / maxf(half_size.x, 0.01), fy / maxf(half_size.y, 0.01), fz / maxf(half_size.z, 0.01)).normalized()
				add_splat(p, splat_rad, splat_rad, n, col, emissive)

func add_curve_ribbon(pts: Array[Vector3], widths: Array[float], splats_per_seg: int, splat_rad: float, col_start: Color, col_end: Color, emissive := false) -> void:
	# Organic flowing ribbon / tail / hair lock / wing tendril built from overlapping splats!
	var n_pts := pts.size()
	if n_pts < 2:
		return
	for i in range(n_pts - 1):
		var a := pts[i]
		var b := pts[i + 1]
		var wa := widths[i]
		var wb := widths[i + 1]
		var seg_dir := (b - a).normalized()
		var side := seg_dir.cross(Vector3.UP)
		if side.length_squared() < 0.01:
			side = seg_dir.cross(Vector3.RIGHT)
		side = side.normalized()
		var up_n := side.cross(seg_dir).normalized()
		for s in range(splats_per_seg):
			var u := float(s) / float(splats_per_seg)
			var total_t := (float(i) + u) / float(n_pts - 1)
			var pos := a.lerp(b, u)
			var w := lerpf(wa, wb, u)
			var c := col_start.lerp(col_end, total_t)
			var sr := splat_rad * lerpf(1.05, 0.65, total_t)
			add_splat(pos, sr, sr, up_n, c, emissive)
			if w > sr * 0.7:
				add_splat(pos + side * (w * 0.55), sr * 0.85, sr * 0.85, (up_n + side * 0.45).normalized(), c, emissive)
				add_splat(pos - side * (w * 0.55), sr * 0.85, sr * 0.85, (up_n - side * 0.45).normalized(), c, emissive)

func add_ring(center: Vector3, axis: Vector3, radius: float, count: int, splat_rad: float, col: Color, emissive := false) -> void:
	var up := axis.normalized()
	var ref := Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT
	var ax := up.cross(ref).normalized()
	var az := ax.cross(up).normalized()
	for i in range(count):
		var a := (float(i) / float(count)) * TAU
		var dir := ax * cos(a) + az * sin(a)
		add_splat(center + dir * radius, splat_rad, splat_rad, (dir * 0.75 + up * 0.45).normalized(), col, emissive)

func build(parent: Node3D, mat: ShaderMaterial, node_name := "Splats") -> MultiMeshInstance3D:
	var count := _positions.size()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = get_splat_quad()
	mm.instance_count = count

	for i in range(count):
		var sc := _scales[i]
		var xf := Transform3D(Basis.IDENTITY.scaled(Vector3(sc.x, sc.y, sc.x)), _positions[i])
		mm.set_instance_transform(i, xf)
		mm.set_instance_color(i, _colors[i])
		var n := _normals[i]
		mm.set_instance_custom_data(i, Color(n.x, n.y, n.z, _seeds[i]))

	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.layers = 2 # Rendered exclusively by the crisp EnemyPixelViewport!
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mmi)
	return mmi

# =========================================================================
# FAST CACHED .TSPLAT LOADER (4-VIEW MULTI-PART RIGGED GAUSSIAN SPLATS)
# Parses each creature's .tsplat file ONCE and shares immutable MultiMesh
# resources across instances (zero per-spawn CPU overhead on Android!)
# =========================================================================
static var _tsplat_cache: Dictionary = {}

static func _load_tsplat_data(path: String) -> Array[Dictionary]:
	if _tsplat_cache.has(path):
		return _tsplat_cache[path]

	var parsed: Array[Dictionary] = []
	var raw := FileAccess.get_file_as_bytes(path)
	if raw.size() < 6:
		push_error("SplatBuilder: failed to read .tsplat: " + path)
		return parsed

	var sp := StreamPeerBuffer.new()
	sp.data_array = raw
	sp.big_endian = false

	var magic := sp.get_utf8_string(4)
	if magic != "TSPL":
		push_error("SplatBuilder: invalid magic in " + path)
		return parsed

	var num_parts := sp.get_u16()
	var quad := get_splat_quad()

	for p_i in range(num_parts):
		var name_len := sp.get_u8()
		var pname := sp.get_utf8_string(name_len)
		var px := sp.get_float()
		var py := sp.get_float()
		var pz := sp.get_float()
		var count := sp.get_u32()

		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.use_custom_data = true
		mm.mesh = quad
		mm.instance_count = count

		for i in range(count):
			var lx := float(sp.get_16()) * 0.001
			var ly := float(sp.get_16()) * 0.001
			var lz := float(sp.get_16()) * 0.001
			var rad := float(sp.get_u8()) * 0.002
			var nx := float(sp.get_8()) / 127.0
			var ny := float(sp.get_8()) / 127.0
			var nz := float(sp.get_8()) / 127.0
			var r := float(sp.get_u8()) / 255.0
			var g := float(sp.get_u8()) / 255.0
			var b := float(sp.get_u8()) / 255.0
			var fl := sp.get_u8()

			var diam := rad * 2.0
			var xf := Transform3D(Basis.IDENTITY.scaled(Vector3(diam, diam, diam)), Vector3(lx, ly, lz))
			mm.set_instance_transform(i, xf)

			var a_flag := 1.0
			if fl == 1:
				a_flag = 0.10 # Emissive glow (lanterns, cyan lenses, glowing eyes/runes)
			elif fl == 2:
				a_flag = 0.22 # Internal translucent core (Slime golden orb, Seelie pearl)
			mm.set_instance_color(i, Color(r, g, b, a_flag))

			var seed_v := fmod(float((i * 73 + p_i * 31) % 997) / 997.0, 1.0)
			mm.set_instance_custom_data(i, Color(nx, ny, nz, seed_v))

		parsed.append({
			"name": pname,
			"pivot": Vector3(px, py, pz),
			"multimesh": mm,
		})

	_tsplat_cache[path] = parsed
	return parsed

static func load_tsplat(path: String, parent: Node3D, mat: ShaderMaterial) -> Dictionary:
	var parts_data := _load_tsplat_data(path)
	var nodes: Dictionary = {}
	for pd: Dictionary in parts_data:
		var pname: String = pd["name"]
		var pivot := Node3D.new()
		pivot.name = "Bone_" + pname
		pivot.position = pd["pivot"]
		parent.add_child(pivot)

		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Splat_" + pname
		mmi.multimesh = pd["multimesh"]
		mmi.material_override = mat
		mmi.layers = 2
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pivot.add_child(mmi)

		nodes[pname] = pivot
	return nodes

# =========================================================================
# FAST CACHED .TMESH LOADER (ARTICULATED 3D PIXEL-ART MESH + EMBEDDED PNG)
# Parses each creature's .tmesh file ONCE, decodes the crisp pixel-art atlas
# directly from embedded PNG bytes (works identically in Editor & Android APK!)
# and shares immutable ArrayMesh + ImageTexture resources across instances.
# =========================================================================
static var _tmesh_cache: Dictionary = {}

static func _load_tmesh_data(path: String) -> Dictionary:
	if _tmesh_cache.has(path):
		return _tmesh_cache[path]

	var empty := {"texture": null, "parts": []}
	var raw := FileAccess.get_file_as_bytes(path)
	if raw.size() < 12:
		push_error("SplatBuilder: failed to read .tmesh: " + path)
		return empty

	var sp := StreamPeerBuffer.new()
	sp.data_array = raw
	sp.big_endian = false

	var magic := sp.get_utf8_string(4)
	if magic != "TMSH":
		push_error("SplatBuilder: invalid magic in " + path)
		return empty

	var png_len := sp.get_u32()
	var png_bytes: PackedByteArray = sp.get_data(png_len)[1]
	var img := Image.new()
	var err := img.load_png_from_buffer(png_bytes)
	if err != OK:
		push_error("SplatBuilder: failed to decode embedded PNG in " + path)
		return empty
	var tex := ImageTexture.create_from_image(img)

	var num_parts := sp.get_u16()
	var parsed_parts: Array[Dictionary] = []

	for _pi in range(num_parts):
		var name_len := sp.get_u8()
		var pname := sp.get_utf8_string(name_len)
		var px := sp.get_float()
		var py := sp.get_float()
		var pz := sp.get_float()
		var v_count := sp.get_u32()
		var i_count := sp.get_u32()

		var verts := PackedVector3Array()
		var norms := PackedVector3Array()
		var uvs := PackedVector2Array()
		var cols := PackedColorArray()
		verts.resize(v_count)
		norms.resize(v_count)
		uvs.resize(v_count)
		cols.resize(v_count)

		for vi in range(v_count):
			var vx := sp.get_float()
			var vy := sp.get_float()
			var vz := sp.get_float()
			var nx := sp.get_float()
			var ny := sp.get_float()
			var nz := sp.get_float()
			var uu := sp.get_float()
			var vv := sp.get_float()
			var em := float(sp.get_u8())
			verts[vi] = Vector3(vx, vy, vz)
			norms[vi] = Vector3(nx, ny, nz).normalized()
			uvs[vi] = Vector2(uu, vv)
			cols[vi] = Color(em, 0.0, 0.0, 1.0)

		var indices := PackedInt32Array()
		indices.resize(i_count)
		for ii in range(i_count):
			indices[ii] = sp.get_u16()

		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = norms
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_COLOR] = cols
		arrays[Mesh.ARRAY_INDEX] = indices

		var am := ArrayMesh.new()
		if v_count > 0 and i_count > 0:
			am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

		parsed_parts.append({
			"name": pname,
			"pivot": Vector3(px, py, pz),
			"mesh": am,
		})

	var result := {"texture": tex, "parts": parsed_parts}
	_tmesh_cache[path] = result
	return result

static func load_tmesh(path: String, parent: Node3D, mat: ShaderMaterial) -> Dictionary:
	var data := _load_tmesh_data(path)
	if data["texture"] != null:
		mat.set_shader_parameter("albedo_tex", data["texture"])
	var nodes: Dictionary = {}
	for pd: Dictionary in data["parts"]:
		var pname: String = pd["name"]
		var pivot := Node3D.new()
		pivot.name = "Bone_" + pname
		pivot.position = pd["pivot"]
		parent.add_child(pivot)

		var mi := MeshInstance3D.new()
		mi.name = "Mesh_" + pname
		mi.mesh = pd["mesh"]
		mi.material_override = mat
		mi.layers = 2
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pivot.add_child(mi)

		nodes[pname] = pivot
	return nodes


