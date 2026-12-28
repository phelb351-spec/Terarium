class_name TreeMeshes
extends RefCounted

# =========================================================================
# TERARIUM v0.4 — MOBILE-OPTIMIZED STYLIZED MESH FACTORY (Prints 1-5!)
# - Continuous 3-crossed wide curved grass patch (72 lush painted blades in 12 tris!)
# - Painted 4-species wildflower card (5 blossoms in 4 tris!)
# - Dense deeply-overlapping Alpine Pines (~140 tris vs 420, ZERO horizontal gaps!)
# - Fluffy painterly Broadleaf Crowns (~200 tris vs 720, outward spherical normals!)
# =========================================================================

static var _cache := {}

static func get_pine_trunk() -> ArrayMesh:
	if _cache.has("pine_trunk"):
		return _cache["pine_trunk"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := 4
	var segs := 6
	var h := 18.6
	var r_bot := 0.44
	var r_top := 0.06
	for r in range(rings):
		var t0 := float(r) / float(rings)
		var t1 := float(r + 1) / float(rings)
		var y0 := t0 * h
		var y1 := t1 * h
		var rad0 := lerpf(r_bot, r_top, pow(t0, 0.85))
		var rad1 := lerpf(r_bot, r_top, pow(t1, 0.85))
		for i in range(segs):
			var a0 := float(i) / float(segs) * TAU
			var a1 := float(i + 1) / float(segs) * TAU
			var u0 := float(i) / float(segs)
			var u1 := float(i + 1) / float(segs)
			var p00 := Vector3(cos(a0) * rad0, y0, sin(a0) * rad0)
			var p10 := Vector3(cos(a1) * rad0, y0, sin(a1) * rad0)
			var p01 := Vector3(cos(a0) * rad1, y1, sin(a0) * rad1)
			var p11 := Vector3(cos(a1) * rad1, y1, sin(a1) * rad1)
			var v0 := y0 * 0.28
			var v1 := y1 * 0.28
			st.set_color(Color.WHITE); st.set_uv(Vector2(u0, v0)); st.add_vertex(p00)
			st.set_color(Color.WHITE); st.set_uv(Vector2(u1, v0)); st.add_vertex(p10)
			st.set_color(Color.WHITE); st.set_uv(Vector2(u1, v1)); st.add_vertex(p11)
			st.set_color(Color.WHITE); st.set_uv(Vector2(u0, v0)); st.add_vertex(p00)
			st.set_color(Color.WHITE); st.set_uv(Vector2(u1, v1)); st.add_vertex(p11)
			st.set_color(Color.WHITE); st.set_uv(Vector2(u0, v1)); st.add_vertex(p01)
	st.generate_normals()
	var m := st.commit()
	_cache["pine_trunk"] = m
	return m

static func get_pine_canopy() -> ArrayMesh:
	# Dense, lush, deeply-overlapping Prints 1, 3, 4, 5 Alpine Spruce (~140 tris total!)
	# Uses 7 organic irregular jagged star skirts overlapping generously so ZERO gaps show!
	if _cache.has("pine_canopy"):
		return _cache["pine_canopy"]

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var tier_count := 7
	var y_start := 3.2
	var y_top := 19.8

	for t in range(tier_count):
		var ft := float(t) / float(tier_count - 1)
		var y_apex := lerpf(y_start + 4.4, y_top + 0.5, ft)
		var y_skirt := lerpf(y_start, y_top - 2.6, ft)
		var outer_r := lerpf(4.2, 1.05, pow(ft, 0.88))
		var inner_r := outer_r * 0.62
		var points := 7 if t < 5 else 5
		var rot_off := float(t) * 0.68

		var apex := Vector3(0.0, y_apex, 0.0)
		var col_inner := Color(0.11, 0.27, 0.16).lerp(Color(0.16, 0.37, 0.19), ft)
		var col_tip := Color(0.17, 0.39, 0.19).lerp(Color(0.28, 0.52, 0.22), ft)

		for i in range(points):
			var a0 := rot_off + (float(i) / float(points)) * TAU
			var a_mid := rot_off + ((float(i) + 0.5) / float(points)) * TAU
			var a1 := rot_off + (float(i + 1) / float(points)) * TAU

			var wob0 := 0.88 + 0.24 * sin(float(t * 17 + i * 11))
			var wob1 := 0.88 + 0.24 * sin(float(t * 17 + ((i + 1) % points) * 11))
			var drop0 := 0.55 + 0.35 * cos(float(t * 9 + i * 7))
			var drop1 := 0.55 + 0.35 * cos(float(t * 9 + ((i + 1) % points) * 7))

			var p_tip0 := Vector3(cos(a0) * outer_r * wob0, y_skirt - drop0, sin(a0) * outer_r * wob0)
			var p_in := Vector3(cos(a_mid) * inner_r, y_skirt + 0.45, sin(a_mid) * inner_r)
			var p_tip1 := Vector3(cos(a1) * outer_r * wob1, y_skirt - drop1, sin(a1) * outer_r * wob1)

			var n0 := Vector3(cos(a0) * 0.72, 0.68, sin(a0) * 0.72).normalized()
			var nm := Vector3(cos(a_mid) * 0.65, 0.76, sin(a_mid) * 0.65).normalized()
			var n1 := Vector3(cos(a1) * 0.72, 0.68, sin(a1) * 0.72).normalized()

			_tri(st, apex, p_tip0, p_in, Vector3.UP, n0, nm, col_inner, col_tip, col_inner, ft)
			_tri(st, apex, p_in, p_tip1, Vector3.UP, nm, n1, col_inner, col_inner, col_tip, ft)

	var m := st.commit()
	_cache["pine_canopy"] = m
	return m

static func get_broadleaf_trunk() -> ArrayMesh:
	if _cache.has("broad_trunk"):
		return _cache["broad_trunk"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_tapered_branch(st, Vector3(0, 0, 0), Vector3(0.25, 6.2, -0.15), 0.44, 0.22)
	_add_tapered_branch(st, Vector3(0.18, 4.8, -0.10), Vector3(2.1, 7.8, 0.85), 0.20, 0.10)
	_add_tapered_branch(st, Vector3(0.15, 5.1, -0.12), Vector3(-1.9, 8.0, -0.75), 0.19, 0.10)
	st.generate_normals()
	var m := st.commit()
	_cache["broad_trunk"] = m
	return m

static func get_broadleaf_canopy() -> ArrayMesh:
	# Fluffy multi-lobe Ghibli cloud canopy with OUTWARD SPHERICAL NORMALS (~200 tris vs 720!)
	if _cache.has("broad_canopy"):
		return _cache["broad_canopy"]

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var crown_center := Vector3(0.0, 9.2, 0.0)
	var puffs := [
		[Vector3(0.0, 9.7, 0.0), 3.45, 2.60],
		[Vector3(2.35, 8.5, 0.95), 2.45, 1.95],
		[Vector3(-2.30, 8.6, -0.80), 2.50, 1.95],
		[Vector3(0.45, 8.2, -2.15), 2.30, 1.85],
		[Vector3(-0.75, 8.2, 2.05), 2.25, 1.80],
	]

	for pf in puffs:
		var c: Vector3 = pf[0]
		var rx: float = pf[1]
		var ry: float = pf[2]
		var sph := SphereMesh.new()
		sph.radius = 1.0
		sph.height = 2.0
		sph.radial_segments = 7
		sph.rings = 4
		var arr := ArrayMesh.new()
		arr.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, sph.get_mesh_arrays())
		var mdt := MeshDataTool.new()
		mdt.create_from_surface(arr, 0)
		for f in range(mdt.get_face_count()):
			for k in range(3):
				var vi := mdt.get_face_vertex(f, k)
				var lv := mdt.get_vertex(vi)
				var lump := 0.92 + 0.14 * sin(lv.x * 4.3 + c.x) * cos(lv.z * 4.1 + c.z)
				var v := c + Vector3(lv.x * rx, lv.y * ry, lv.z * rx) * lump
				var n := (v - crown_center).normalized().lerp(lv.normalized(), 0.22).normalized()
				var ht := clampf((v.y - 6.2) / 6.6, 0.0, 1.0)
				var col := Color(0.17, 0.41, 0.18).lerp(Color(0.35, 0.60, 0.21), ht)
				st.set_normal(n)
				st.set_color(col)
				st.set_uv(Vector2(0.5, ht))
				st.add_vertex(v)

	var m := st.commit()
	_cache["broad_canopy"] = m
	return m

static func get_grass_patch() -> ArrayMesh:
	# CONTINUOUS LUSH WATERCOLOR MEADOW PATCH (3 crossed wide painted cards = 72 blades in ONLY 12 tris!)
	# Wide 1.82m footprint overlaps neighbors by 45% => ZERO isolated 4-blade tufts!
	if _cache.has("grass_patch"):
		return _cache["grass_patch"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var half_w := 0.92
	var height := 0.38
	var planes := [
		[0.0, 0.0, 0.0],
		[PI / 3.0, 0.05, -0.04],
		[2.0 * PI / 3.0, -0.05, 0.04],
	]

	for pl in planes:
		var ang: float = pl[0]
		var ox: float = pl[1]
		var oz: float = pl[2]
		var dx := cos(ang) * half_w
		var dz := sin(ang) * half_w
		# Slight organic forward bow at mid & top so grass catches light from every camera angle!
		var nx := -sin(ang) * 0.10
		var nz := cos(ang) * 0.10

		var b0 := Vector3(ox - dx, -0.04, oz - dz)
		var b1 := Vector3(ox + dx, -0.04, oz + dz)
		var m0 := Vector3(ox - dx + nx * 0.45, height * 0.50, oz - dz + nz * 0.45)
		var m1 := Vector3(ox + dx + nx * 0.45, height * 0.50, oz + dz + nz * 0.45)
		var t0 := Vector3(ox - dx + nx, height, oz - dz + nz)
		var t1 := Vector3(ox + dx + nx, height, oz + dz + nz)

		# UV.y = 1.0 at bottom of PNG, 0.0 at top of PNG!
		_quad_uv_full(st, b0, b1, m1, m0, 1.0, 0.5)
		_quad_uv_full(st, m0, m1, t1, t0, 0.5, 0.0)

	var m := st.commit()
	_cache["grass_patch"] = m
	return m

static func get_flower_card() -> ArrayMesh:
	# 2-crossed painted wildflower bouquet card (Prints 1, 3, 4: delicate dotted blossoms!)
	if _cache.has("flower_card"):
		return _cache["flower_card"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var hw := 0.27
	var hh := 0.39
	for ang in [0.0, PI * 0.5]:
		var dx := cos(ang) * hw
		var dz := sin(ang) * hw
		var b0 := Vector3(-dx, -0.02, -dz)
		var b1 := Vector3(dx, -0.02, dz)
		var t0 := Vector3(-dx, hh, -dz)
		var t1 := Vector3(dx, hh, dz)
		_quad_uv_full(st, b0, b1, t1, t0, 1.0, 0.0)

	var m := st.commit()
	_cache["flower_card"] = m
	return m

static func get_reed_cluster() -> ArrayMesh:
	if _cache.has("reeds"):
		return _cache["reeds"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stalks := [
		[Vector2(-0.22, -0.12), 1.35, 0.05],
		[Vector2(0.18, -0.14), 1.55, 0.055],
		[Vector2(0.02, 0.20), 1.25, 0.048],
		[Vector2(-0.14, 0.14), 1.45, 0.052],
		[Vector2(0.16, 0.08), 1.18, 0.045],
	]
	for idx in range(stalks.size()):
		var o: Vector2 = stalks[idx][0]
		var h: float = stalks[idx][1]
		var w: float = stalks[idx][2]
		var ang := float(idx) * 1.25
		var rx := cos(ang) * w
		var rz := sin(ang) * w
		var tip := Vector3(o.x + cos(ang) * 0.18, h, o.y + sin(ang) * 0.18)
		st.set_normal(Vector3.UP); st.set_uv(Vector2(0.0, 0.0)); st.set_color(Color(1, 1, 1)); st.add_vertex(Vector3(o.x - rx, 0.0, o.y - rz))
		st.set_normal(Vector3.UP); st.set_uv(Vector2(1.0, 0.0)); st.set_color(Color(1, 1, 1)); st.add_vertex(Vector3(o.x + rx, 0.0, o.y + rz))
		st.set_normal(Vector3.UP); st.set_uv(Vector2(0.5, 1.0)); st.set_color(Color(1, 1, 1)); st.add_vertex(tip)
	var m := st.commit()
	_cache["reeds"] = m
	return m

static func get_faceted_boulder(seed_val := 101) -> ArrayMesh:
	var key := "boulder_" + str(seed_val)
	if _cache.has(key):
		return _cache[key]
	var sph := SphereMesh.new()
	sph.radius = 1.0
	sph.height = 1.65
	sph.radial_segments = 8
	sph.rings = 4
	var base_arr := ArrayMesh.new()
	base_arr.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, sph.get_mesh_arrays())
	var mdt := MeshDataTool.new()
	mdt.create_from_surface(base_arr, 0)
	for i in range(mdt.get_vertex_count()):
		var v := mdt.get_vertex(i)
		var n := v.normalized()
		var d := 0.80 + 0.30 * absf(sin(n.x * 4.5 + float(seed_val)) * cos(n.z * 4.2) + sin(n.y * 5.2) * 0.35)
		v *= d
		if v.y > 0.38:
			v.y *= 0.78
		mdt.set_vertex(i, v)
	var arr := ArrayMesh.new()
	mdt.commit_to_surface(arr)
	var st := SurfaceTool.new()
	st.create_from(arr, 0)
	st.deindex()
	st.generate_normals()
	var m := st.commit()
	_cache[key] = m
	return m

static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3, ca: Color, cb: Color, cc: Color, uvy: float) -> void:
	st.set_normal(na); st.set_color(ca); st.set_uv(Vector2(0.0, uvy)); st.add_vertex(a)
	st.set_normal(nb); st.set_color(cb); st.set_uv(Vector2(0.5, uvy)); st.add_vertex(b)
	st.set_normal(nc); st.set_color(cc); st.set_uv(Vector2(1.0, uvy)); st.add_vertex(c)

static func _quad_uv_full(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, uvy0: float, uvy1: float) -> void:
	st.set_normal(Vector3.UP); st.set_uv(Vector2(0.0, uvy0)); st.add_vertex(a)
	st.set_normal(Vector3.UP); st.set_uv(Vector2(1.0, uvy0)); st.add_vertex(b)
	st.set_normal(Vector3.UP); st.set_uv(Vector2(1.0, uvy1)); st.add_vertex(c)
	st.set_normal(Vector3.UP); st.set_uv(Vector2(0.0, uvy0)); st.add_vertex(a)
	st.set_normal(Vector3.UP); st.set_uv(Vector2(1.0, uvy1)); st.add_vertex(c)
	st.set_normal(Vector3.UP); st.set_uv(Vector2(0.0, uvy1)); st.add_vertex(d)

static func _add_tapered_branch(st: SurfaceTool, p0: Vector3, p1: Vector3, r0: float, r1: float) -> void:
	var segs := 5
	var diff := p1 - p0
	var up := diff.normalized()
	var side := Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT
	var ax := up.cross(side).normalized()
	var az := ax.cross(up).normalized()
	for i in range(segs):
		var a0 := float(i) / float(segs) * TAU
		var a1 := float(i + 1) / float(segs) * TAU
		var u0 := float(i) / float(segs)
		var u1 := float(i + 1) / float(segs)
		var d0 := ax * cos(a0) + az * sin(a0)
		var d1 := ax * cos(a1) + az * sin(a1)
		var b0 := p0 + d0 * r0
		var b1 := p0 + d1 * r0
		var t0 := p1 + d0 * r1
		var t1 := p1 + d1 * r1
		var v1 := diff.length() * 0.35
		st.set_color(Color.WHITE); st.set_uv(Vector2(u0, 0.0)); st.add_vertex(b0)
		st.set_color(Color.WHITE); st.set_uv(Vector2(u1, 0.0)); st.add_vertex(b1)
		st.set_color(Color.WHITE); st.set_uv(Vector2(u1, v1)); st.add_vertex(t1)
		st.set_color(Color.WHITE); st.set_uv(Vector2(u0, 0.0)); st.add_vertex(b0)
		st.set_color(Color.WHITE); st.set_uv(Vector2(u1, v1)); st.add_vertex(t1)
		st.set_color(Color.WHITE); st.set_uv(Vector2(u0, v1)); st.add_vertex(t0)
