class_name TreeMeshes
extends RefCounted

# =========================================================================
# PROFESSIONAL STYLIZED FOLIAGE & PROP MESH FACTORY (Prints 1-5!)
# - Tall slender alpine pines (18m base height!) with airy radiating drooping fronds
# - Fluffy painterly broadleaf trees (13m base height!) with spherical outward normals
# - Slender curved grass blades that melt seamlessly into the meadow
# - Delicate 4-blossom wildflower sprigs with dark poppy centers
# - Graceful lakeside reed stalks
# =========================================================================

static var _cache := {}

static func get_pine_trunk() -> ArrayMesh:
	if _cache.has("pine_trunk"):
		return _cache["pine_trunk"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := 6
	var segs := 7
	var h := 18.8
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
	# Authentic tall slender Alpine Spruce (Prints 1, 3, 4, 5!):
	# 10 overlapping tiers of radiating, drooping jagged needle fronds with zero floating gaps!
	if _cache.has("pine_canopy"):
		return _cache["pine_canopy"]

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var tier_count := 10
	var y_start := 3.5
	var y_top := 19.6

	for t in range(tier_count):
		var ft := float(t) / float(tier_count - 1) # 0=bottom, 1=spire top
		var y_base := lerpf(y_start, y_top - 2.2, ft)
		var bough_len := lerpf(4.1, 0.95, pow(ft, 0.85))
		var bough_w := lerpf(1.48, 0.45, ft)
		var droop := lerpf(1.50, 0.35, ft)
		var fronds := 7 if t < 6 else 5
		var angle_off := float(t) * 0.72

		for f in range(fronds):
			var ang := angle_off + (float(f) / float(fronds)) * TAU + sin(float(t * 13 + f * 7)) * 0.18
			var dir := Vector3(cos(ang), 0.0, sin(ang))
			var right := Vector3(-sin(ang), 0.0, cos(ang))

			var root_pt := Vector3(0.0, y_base + 0.65, 0.0)
			var mid_pt := dir * (bough_len * 0.55) + Vector3(0.0, y_base - droop * 0.25, 0.0)
			var tip_pt := dir * bough_len + Vector3(0.0, y_base - droop, 0.0)

			var l_mid := mid_pt - right * bough_w + Vector3(0.0, -0.22, 0.0)
			var r_mid := mid_pt + right * bough_w + Vector3(0.0, -0.22, 0.0)
			var l_root := dir * 0.35 - right * (bough_w * 0.55) + Vector3(0.0, y_base + 0.15, 0.0)
			var r_root := dir * 0.35 + right * (bough_w * 0.55) + Vector3(0.0, y_base + 0.15, 0.0)

			var n_top := (dir * 0.45 + Vector3.UP * 0.85).normalized()
			var n_l := (dir * 0.4 - right * 0.45 + Vector3.UP * 0.65).normalized()
			var n_r := (dir * 0.4 + right * 0.45 + Vector3.UP * 0.65).normalized()

			var col_root := Color(0.11, 0.30, 0.17).lerp(Color(0.17, 0.42, 0.21), ft)
			var col_tip := Color(0.18, 0.44, 0.20).lerp(Color(0.30, 0.57, 0.24), ft)

			_tri(st, root_pt, mid_pt, l_root, n_top, n_top, n_l, col_root, col_tip, col_root, ft)
			_tri(st, l_root, mid_pt, l_mid, n_l, n_top, n_l, col_root, col_tip, col_tip, ft)
			_tri(st, l_mid, mid_pt, tip_pt, n_l, n_top, n_top, col_tip, col_tip, col_tip, ft)

			_tri(st, root_pt, r_root, mid_pt, n_top, n_r, n_top, col_root, col_root, col_tip, ft)
			_tri(st, r_root, r_mid, mid_pt, n_r, n_r, n_top, col_root, col_tip, col_tip, ft)
			_tri(st, r_mid, tip_pt, mid_pt, n_r, n_top, n_top, col_tip, col_tip, col_tip, ft)

	# Connected spire tip overlapping the top two tiers!
	var apex := Vector3(0.0, y_top + 0.6, 0.0)
	for i in range(5):
		var a0 := float(i) / 5.0 * TAU
		var a1 := float(i + 1) / 5.0 * TAU
		var p0 := Vector3(cos(a0) * 0.95, y_top - 3.0, sin(a0) * 0.95)
		var p1 := Vector3(cos(a1) * 0.95, y_top - 3.0, sin(a1) * 0.95)
		var n := Vector3(cos((a0 + a1) * 0.5), 0.7, sin((a0 + a1) * 0.5)).normalized()
		var c := Color(0.24, 0.52, 0.23)
		_tri(st, p0, apex, p1, n, Vector3.UP, n, c, c.lightened(0.08), c, 1.0)

	var m := st.commit()
	_cache["pine_canopy"] = m
	return m

static func get_broadleaf_trunk() -> ArrayMesh:
	if _cache.has("broad_trunk"):
		return _cache["broad_trunk"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Main slightly curved trunk + 2 upper branch forks (Prints 1 & 5!)
	_add_tapered_branch(st, Vector3(0, 0, 0), Vector3(0.25, 6.2, -0.15), 0.44, 0.22, Color(0.29, 0.19, 0.13))
	_add_tapered_branch(st, Vector3(0.18, 4.8, -0.10), Vector3(2.1, 7.8, 0.85), 0.20, 0.10, Color(0.29, 0.19, 0.13))
	_add_tapered_branch(st, Vector3(0.15, 5.1, -0.12), Vector3(-1.9, 8.0, -0.75), 0.19, 0.10, Color(0.29, 0.19, 0.13))
	st.generate_normals()
	var m := st.commit()
	_cache["broad_trunk"] = m
	return m

static func get_broadleaf_canopy() -> ArrayMesh:
	# Fluffy multi-lobe Ghibli cloud canopy with OUTWARD SPHERICAL NORMALS!
	# (Gives that exact velvety sunlit-top / cool-shadow-bottom look in Prints 1, 2, 5!)
	if _cache.has("broad_canopy"):
		return _cache["broad_canopy"]

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var crown_center := Vector3(0.0, 9.2, 0.0)
	var puffs := [
		[Vector3(0.0, 9.6, 0.0), 3.35, 2.55],
		[Vector3(2.4, 8.4, 1.0), 2.45, 1.95],
		[Vector3(-2.3, 8.6, -0.8), 2.50, 1.95],
		[Vector3(0.6, 8.2, -2.2), 2.35, 1.85],
		[Vector3(-0.9, 8.1, 2.1), 2.30, 1.80],
		[Vector3(0.2, 11.4, -0.2), 2.25, 1.80],
	]

	for pf in puffs:
		var c: Vector3 = pf[0]
		var rx: float = pf[1]
		var ry: float = pf[2]
		var sph := SphereMesh.new()
		sph.radius = 1.0
		sph.height = 2.0
		sph.radial_segments = 10
		sph.rings = 6
		var arr := ArrayMesh.new()
		arr.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, sph.get_mesh_arrays())
		var mdt := MeshDataTool.new()
		mdt.create_from_surface(arr, 0)
		for f in range(mdt.get_face_count()):
			for k in range(3):
				var vi := mdt.get_face_vertex(f, k)
				var lv := mdt.get_vertex(vi)
				# Gentle organic painterly puffiness
				var lump := 0.90 + 0.16 * sin(lv.x * 4.3 + c.x) * cos(lv.z * 4.1 + c.z)
				var v := c + Vector3(lv.x * rx, lv.y * ry, lv.z * rx) * lump
				# Outward spherical normal from whole crown center = magic Ghibli foliage lighting!
				var n := (v - crown_center).normalized().lerp(lv.normalized(), 0.25).normalized()
				var ht := clampf((v.y - 6.2) / 6.8, 0.0, 1.0)
				var col := Color(0.19, 0.46, 0.19).lerp(Color(0.36, 0.65, 0.22), ht)
				st.set_normal(n)
				st.set_color(col)
				st.set_uv(Vector2(0.5, ht))
				st.add_vertex(v)

	var m := st.commit()
	_cache["broad_canopy"] = m
	return m

static func get_grass_tuft() -> ArrayMesh:
	# Lush fanned 6-blade curved watercolor grass tuft (~0.46m tall, swaying organically!)
	if _cache.has("grass_tuft"):
		return _cache["grass_tuft"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var blades := [
		[Vector2(-0.18, -0.10), 0.44, 0.056, 0.3, 0.14],
		[Vector2(0.16, -0.12), 0.48, 0.054, 1.4, 0.16],
		[Vector2(0.02, 0.16), 0.42, 0.052, 2.6, 0.13],
		[Vector2(-0.12, 0.12), 0.50, 0.054, 3.8, 0.17],
		[Vector2(0.14, 0.08), 0.40, 0.050, 4.9, 0.12],
		[Vector2(-0.02, -0.02), 0.52, 0.055, 5.8, 0.15],
	]
	for b in blades:
		var o: Vector2 = b[0]
		var bh: float = b[1]
		var w: float = b[2]
		var ang: float = b[3]
		var bend: float = b[4]
		var rx := cos(ang) * w
		var rz := sin(ang) * w
		var bx := -sin(ang) * bend
		var bz := cos(ang) * bend

		var p0 := Vector3(o.x - rx, 0.0, o.y - rz)
		var p1 := Vector3(o.x + rx, 0.0, o.y + rz)
		var m0 := Vector3(o.x - rx * 0.55 + bx * 0.35, bh * 0.52, o.y - rz * 0.55 + bz * 0.35)
		var m1 := Vector3(o.x + rx * 0.55 + bx * 0.35, bh * 0.52, o.y + rz * 0.55 + bz * 0.35)
		var tip := Vector3(o.x + bx, bh, o.y + bz)

		_quad_uv(st, p0, p1, m1, m0, 0.0, 0.55)
		st.set_normal(Vector3.UP); st.set_uv(Vector2(0.0, 0.55)); st.add_vertex(m0)
		st.set_normal(Vector3.UP); st.set_uv(Vector2(1.0, 0.55)); st.add_vertex(m1)
		st.set_normal(Vector3.UP); st.set_uv(Vector2(0.5, 1.00)); st.add_vertex(tip)

	var m := st.commit()
	_cache["grass_tuft"] = m
	return m

static func get_wildflower_cluster() -> ArrayMesh:
	# Delicate clustered wildflowers (Prints 1, 3, 4: tiny vivid blossoms ~0.07m wide!)
	if _cache.has("wildflower"):
		return _cache["wildflower"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sprigs := [
		[Vector3(0.0, 0.28, 0.0), 0.075],
		[Vector3(0.16, 0.24, 0.11), 0.062],
		[Vector3(-0.15, 0.26, -0.09), 0.068],
		[Vector3(0.06, 0.22, -0.17), 0.056],
	]
	for sp in sprigs:
		var c: Vector3 = sp[0]
		var r: float = sp[1]
		var segs := 5
		var center_top := c + Vector3(0.0, 0.018, 0.0)
		for i in range(segs):
			var a0 := float(i) / float(segs) * TAU
			var a1 := float(i + 1) / float(segs) * TAU
			# Soft cupped petal geometry
			st.set_normal(Vector3.UP); st.set_uv(Vector2(0.5, 1.0)); st.set_color(Color(1, 1, 1)); st.add_vertex(center_top)
			st.set_normal(Vector3.UP); st.set_uv(Vector2(0.0, 0.85)); st.set_color(Color(1, 1, 1)); st.add_vertex(c + Vector3(cos(a0) * r, 0.0, sin(a0) * r))
			st.set_normal(Vector3.UP); st.set_uv(Vector2(1.0, 0.85)); st.set_color(Color(1, 1, 1)); st.add_vertex(c + Vector3(cos(a1) * r, 0.0, sin(a1) * r))
	var m := st.commit()
	_cache["wildflower"] = m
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
	sph.radial_segments = 9
	sph.rings = 5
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
			v.y *= 0.78 # Flatter mossy tops like Print 1!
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

static func _quad_uv(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, uvy0: float, uvy1: float) -> void:
	st.set_normal(Vector3.UP); st.set_uv(Vector2(0.0, uvy0)); st.add_vertex(a)
	st.set_normal(Vector3.UP); st.set_uv(Vector2(1.0, uvy0)); st.add_vertex(b)
	st.set_normal(Vector3.UP); st.set_uv(Vector2(1.0, uvy1)); st.add_vertex(c)
	st.set_normal(Vector3.UP); st.set_uv(Vector2(0.0, uvy0)); st.add_vertex(a)
	st.set_normal(Vector3.UP); st.set_uv(Vector2(1.0, uvy1)); st.add_vertex(c)
	st.set_normal(Vector3.UP); st.set_uv(Vector2(0.0, uvy1)); st.add_vertex(d)

static func _add_tapered_branch(st: SurfaceTool, p0: Vector3, p1: Vector3, r0: float, r1: float, col: Color) -> void:
	var segs := 6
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
