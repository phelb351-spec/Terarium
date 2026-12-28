class_name TreeMeshes
extends RefCounted

# =========================================================================
# TERARIUM v0.5 — AIRY GHIBLI MESH FACTORY (Prints 1-5 + 60 FPS MOBILE!)
# - 100% OPAQUE curved grass ribbon patches (ZERO ALPHA_SCISSOR / Early-Z ON!)
# - 100% OPAQUE 3D wildflower blossom clusters (ZERO texture fetch!)
# - Graceful organic drooping Alpine Pines (NO stiff origami cones!)
# - Lush billowing multi-puff Broadleaf trees w/ warm olive-lime crowns!
# =========================================================================

static var _cache := {}

static func get_pine_trunk() -> ArrayMesh:
	if _cache.has("pine_trunk"):
		return _cache["pine_trunk"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := 4
	var segs := 6
	var h := 19.5
	var r_bot := 0.56
	var r_top := 0.08
	for r in range(rings):
		var t0 := float(r) / float(rings)
		var t1 := float(r + 1) / float(rings)
		var y0 := t0 * h
		var y1 := t1 * h
		# Slight organic S-curve sway so trunks never look like metal poles
		var sway0 := sin(t0 * PI) * 0.22
		var sway1 := sin(t1 * PI) * 0.22
		var rad0 := lerpf(r_bot, r_top, pow(t0, 0.80))
		var rad1 := lerpf(r_bot, r_top, pow(t1, 0.80))
		for i in range(segs):
			var a0 := float(i) / float(segs) * TAU
			var a1 := float(i + 1) / float(segs) * TAU
			var u0 := float(i) / float(segs)
			var u1 := float(i + 1) / float(segs)
			var p00 := Vector3(cos(a0) * rad0 + sway0, y0, sin(a0) * rad0)
			var p10 := Vector3(cos(a1) * rad0 + sway0, y0, sin(a1) * rad0)
			var p01 := Vector3(cos(a0) * rad1 + sway1, y1, sin(a0) * rad1)
			var p11 := Vector3(cos(a1) * rad1 + sway1, y1, sin(a1) * rad1)
			var v0 := y0 * 0.26
			var v1 := y1 * 0.26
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
	# Lush, dense, drooping Studio Ghibli Alpine Spruce (Prints 1, 3, 4!)
	# 8 tightly overlapping feathery branch whorls w/ rich deep forest-teal contrast!
	if _cache.has("pine_canopy"):
		return _cache["pine_canopy"]

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# [base_y, branch_count, length, width, droop, lift_tip, rot_offset]
	var whorls := [
		[3.2, 7, 5.2, 2.20, 1.95, 0.30, 0.00],
		[5.4, 7, 4.7, 2.00, 1.80, 0.32, 0.45],
		[7.6, 6, 4.2, 1.82, 1.62, 0.35, 0.96],
		[9.8, 6, 3.65, 1.60, 1.44, 0.36, 0.28],
		[11.9, 5, 3.05, 1.38, 1.24, 0.34, 0.85],
		[13.9, 5, 2.45, 1.16, 1.00, 0.30, 1.35],
		[15.8, 4, 1.85, 0.92, 0.78, 0.26, 0.55],
		[17.5, 4, 1.25, 0.68, 0.52, 0.20, 1.12],
	]

	var col_deep := Color(0.11, 0.27, 0.21)   # Deep misty pine-teal underside (Print 1 & 3!)
	var col_mid := Color(0.17, 0.40, 0.24)    # Rich forest spruce green
	var col_sun := Color(0.30, 0.55, 0.26)    # Warm sunlit olive-emerald bough tips!

	for wi in range(whorls.size()):
		var w: Array = whorls[wi]
		var ft := float(wi) / float(whorls.size() - 1)
		var base_y: float = w[0]
		var count: int = w[1]
		var b_len: float = w[2]
		var b_wid: float = w[3]
		var droop: float = w[4]
		var lift: float = w[5]
		var rot: float = w[6]

		var sway_x := sin((base_y / 19.5) * PI) * 0.22
		for bi in range(count):
			var hash_v := sin(float(wi * 31 + bi * 17))
			var ang := rot + (float(bi) / float(count)) * TAU + hash_v * 0.22
			var len_s := b_len * (0.86 + 0.26 * cos(float(wi * 13 + bi * 23)))
			var wid_s := b_wid * (0.90 + 0.20 * sin(float(wi * 7 + bi * 19)))
			var y_off := base_y + hash_v * 0.42

			var dir := Vector3(cos(ang), 0.0, sin(ang))
			var side := Vector3(-dir.z, 0.0, dir.x)
			var origin := Vector3(sway_x, y_off, 0.0) + dir * 0.14

			var p_mid := origin + dir * (len_s * 0.52) + Vector3(0.0, -droop * 0.55, 0.0)
			var p_tip := origin + dir * len_s + Vector3(0.0, -droop + lift, 0.0)

			var root_l := origin - side * (wid_s * 0.46) + Vector3(0.0, 0.24, 0.0)
			var root_r := origin + side * (wid_s * 0.46) + Vector3(0.0, 0.24, 0.0)
			var mid_l := p_mid - side * wid_s + Vector3(0.0, -0.38, 0.0)
			var mid_r := p_mid + side * wid_s + Vector3(0.0, -0.38, 0.0)
			var spine_root := origin + Vector3(0.0, 0.62, 0.0)
			var spine_mid := p_mid + Vector3(0.0, 0.36, 0.0)

			var n_up := Vector3(dir.x * 0.32, 0.94, dir.z * 0.32).normalized()
			var n_l := (dir * 0.25 - side * 0.65 + Vector3(0.0, 0.72, 0.0)).normalized()
			var n_r := (dir * 0.25 + side * 0.65 + Vector3(0.0, 0.72, 0.0)).normalized()

			var c_in := col_deep.lerp(col_mid, ft * 0.60)
			var c_out := col_mid.lerp(col_sun, 0.28 + ft * 0.55)
			var c_top := col_mid.lerp(col_sun, 0.42 + ft * 0.48)

			_tri(st, spine_root, root_l, mid_l, n_up, n_l, n_l, c_top, c_in, c_out, ft * 0.7 + 0.1)
			_tri(st, spine_root, mid_l, spine_mid, n_up, n_l, n_up, c_top, c_out, c_top, ft * 0.7 + 0.2)
			_tri(st, spine_mid, mid_l, p_tip, n_up, n_l, n_up, c_top, c_out, c_out, ft * 0.6 + 0.35)
			_tri(st, spine_root, spine_mid, mid_r, n_up, n_up, n_r, c_top, c_top, c_out, ft * 0.7 + 0.2)
			_tri(st, spine_root, mid_r, root_r, n_up, n_r, n_r, c_top, c_out, c_in, ft * 0.7 + 0.1)
			_tri(st, spine_mid, p_tip, mid_r, n_up, n_up, n_r, c_top, c_out, c_out, ft * 0.6 + 0.35)

	# Soft graceful slender crown tuft (no chunky pyramid hat!)
	var top_c := Vector3(0.0, 18.6, 0.0)
	var spire_top := Vector3(0.0, 20.6, 0.0)
	for i in range(4):
		var a0 := float(i) / 4.0 * TAU
		var a1 := float(i + 1) / 4.0 * TAU
		var b0 := top_c + Vector3(cos(a0) * 0.62, -0.55, sin(a0) * 0.62)
		var b1 := top_c + Vector3(cos(a1) * 0.62, -0.55, sin(a1) * 0.62)
		var n0 := Vector3(cos(a0) * 0.55, 0.84, sin(a0) * 0.55).normalized()
		var n1 := Vector3(cos(a1) * 0.55, 0.84, sin(a1) * 0.55).normalized()
		_tri(st, spire_top, b0, b1, Vector3.UP, n0, n1, col_sun, col_mid, col_mid, 1.0)

	var m := st.commit()
	_cache["pine_canopy"] = m
	return m

static func get_broadleaf_trunk() -> ArrayMesh:
	if _cache.has("broad_trunk"):
		return _cache["broad_trunk"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_tapered_branch(st, Vector3(0, 0, 0), Vector3(0.32, 6.8, -0.18), 0.56, 0.28)
	_add_tapered_branch(st, Vector3(0.22, 5.1, -0.12), Vector3(2.8, 8.8, 1.1), 0.26, 0.12)
	_add_tapered_branch(st, Vector3(0.18, 5.5, -0.14), Vector3(-2.6, 9.1, -0.95), 0.25, 0.11)
	_add_tapered_branch(st, Vector3(0.12, 5.8, -0.05), Vector3(0.4, 9.4, -2.2), 0.21, 0.10)
	st.generate_normals()
	var m := st.commit()
	_cache["broad_trunk"] = m
	return m

static func get_broadleaf_canopy() -> ArrayMesh:
	# Big, iconic, fluffy Studio Ghibli cloud canopy (Prints 1, 3, 5!)
	# Balanced warm olive-green crowns & soft cool teal shadow undersides (ZERO neon!)
	if _cache.has("broad_canopy"):
		return _cache["broad_canopy"]

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var crown_center := Vector3(0.0, 9.8, 0.0)
	var puffs := [
		[Vector3(0.0, 11.2, 0.0), 4.25, 3.05],
		[Vector3(2.95, 9.6, 1.15), 3.10, 2.35],
		[Vector3(-2.90, 9.8, -0.95), 3.20, 2.40],
		[Vector3(0.65, 9.3, -2.75), 2.90, 2.25],
		[Vector3(-0.85, 9.2, 2.55), 2.85, 2.20],
		[Vector3(1.85, 11.4, -1.65), 2.45, 1.95],
		[Vector3(-1.70, 11.2, 1.55), 2.40, 1.90],
	]

	var col_shade := Color(0.14, 0.34, 0.24)
	var col_mid := Color(0.24, 0.49, 0.22)
	var col_top := Color(0.42, 0.65, 0.24)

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
				var lump := 0.92 + 0.14 * sin(lv.x * 4.1 + c.x) * cos(lv.z * 3.9 + c.z)
				var v := c + Vector3(lv.x * rx, lv.y * ry, lv.z * rx) * lump
				var n := (v - crown_center).normalized().lerp(Vector3.UP, 0.42).normalized()
				var ht := clampf((v.y - 7.0) / 7.2, 0.0, 1.0)
				var col := col_shade.lerp(col_mid, clampf(ht * 1.4, 0.0, 1.0)).lerp(col_top, clampf((ht - 0.38) * 1.5, 0.0, 1.0))
				st.set_normal(n)
				st.set_color(col)
				st.set_uv(Vector2(0.5, ht))
				st.add_vertex(v)

	var m := st.commit()
	_cache["broad_canopy"] = m
	return m

static func get_grass_patch() -> ArrayMesh:
	# 100% OPAQUE SILKY WATERCOLOR GRASS BED (14 slender arched ribbons, ZERO alpha discard!)
	# Narrow delicate widths prevent chunky shark-tooth look while Early-Z stays 100% ON!
	if _cache.has("grass_patch"):
		return _cache["grass_patch"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# [ox, oz, yaw, height, half_width, arch]
	var blades := [
		[-0.74, -0.32, 0.25, 0.30, 0.044, 0.16],
		[-0.56, 0.24, 1.15, 0.37, 0.048, 0.19],
		[-0.40, -0.52, 2.05, 0.28, 0.042, 0.15],
		[-0.24, 0.08, 2.85, 0.41, 0.050, 0.21],
		[-0.12, 0.56, 0.65, 0.34, 0.046, 0.18],
		[0.02, -0.18, 3.65, 0.44, 0.052, 0.22],
		[0.16, 0.32, 4.45, 0.36, 0.047, 0.19],
		[0.28, -0.54, 5.15, 0.32, 0.044, 0.17],
		[0.42, -0.06, 1.65, 0.39, 0.049, 0.20],
		[0.58, 0.42, 2.45, 0.33, 0.045, 0.17],
		[0.72, -0.28, 3.95, 0.35, 0.046, 0.18],
		[-0.64, -0.04, 4.85, 0.26, 0.040, 0.14],
		[0.12, -0.02, 5.75, 0.31, 0.043, 0.16],
		[0.52, -0.44, 0.95, 0.29, 0.042, 0.15],
	]

	for b in blades:
		var ox: float = b[0]
		var oz: float = b[1]
		var yaw: float = b[2]
		var h: float = b[3]
		var hw: float = b[4]
		var arch: float = b[5]

		var rx := cos(yaw) * hw
		var rz := sin(yaw) * hw
		var fx := -sin(yaw) * arch
		var fz := cos(yaw) * arch

		var b0 := Vector3(ox - rx, -0.03, oz - rz)
		var b1 := Vector3(ox + rx, -0.03, oz + rz)
		var m0 := Vector3(ox - rx * 0.50 + fx * 0.40, h * 0.56, oz - rz * 0.50 + fz * 0.40)
		var m1 := Vector3(ox + rx * 0.50 + fx * 0.40, h * 0.56, oz + rz * 0.50 + fz * 0.40)
		var tip := Vector3(ox + fx, h, oz + fz)

		st.set_normal(Vector3.UP); st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(b0)
		st.set_normal(Vector3.UP); st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(b1)
		st.set_normal(Vector3.UP); st.set_uv(Vector2(1.0, 0.55)); st.add_vertex(m1)
		st.set_normal(Vector3.UP); st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(b0)
		st.set_normal(Vector3.UP); st.set_uv(Vector2(1.0, 0.55)); st.add_vertex(m1)
		st.set_normal(Vector3.UP); st.set_uv(Vector2(0.0, 0.55)); st.add_vertex(m0)
		st.set_normal(Vector3.UP); st.set_uv(Vector2(0.0, 0.55)); st.add_vertex(m0)
		st.set_normal(Vector3.UP); st.set_uv(Vector2(1.0, 0.55)); st.add_vertex(m1)
		st.set_normal(Vector3.UP); st.set_uv(Vector2(0.5, 1.0)); st.add_vertex(tip)

	var m := st.commit()
	_cache["grass_patch"] = m
	return m

static func get_flower_card() -> ArrayMesh:
	# 100% OPAQUE PRINT 1, 3, 4 DOTTED WILDFLOWER BOUQUET (4 delicate tilted blossoms!)
	if _cache.has("flower_card"):
		return _cache["flower_card"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# [cx, cz, stem_h, radius, tilt_x, tilt_z]
	var blooms := [
		[0.0, 0.0, 0.36, 0.16, 0.18, 0.08],
		[0.28, 0.18, 0.30, 0.13, -0.15, 0.22],
		[-0.26, 0.20, 0.32, 0.14, 0.12, -0.20],
		[0.10, -0.26, 0.29, 0.12, -0.10, -0.18],
	]

	for bl in blooms:
		var cx: float = bl[0]
		var cz: float = bl[1]
		var h: float = bl[2]
		var r: float = bl[3]
		var tx: float = bl[4]
		var tz: float = bl[5]

		st.set_normal(Vector3.UP); st.set_uv(Vector2(0.8, 0.0)); st.add_vertex(Vector3(cx - 0.022, -0.02, cz))
		st.set_normal(Vector3.UP); st.set_uv(Vector2(0.8, 0.0)); st.add_vertex(Vector3(cx + 0.022, -0.02, cz))
		st.set_normal(Vector3.UP); st.set_uv(Vector2(0.8, 0.45)); st.add_vertex(Vector3(cx, h, cz))

		var center := Vector3(cx, h + 0.015, cz)
		var segs := 5
		for i in range(segs):
			var a0 := float(i) / float(segs) * TAU
			var a1 := float(i + 1) / float(segs) * TAU
			var p0 := center + Vector3(cos(a0) * r, (cos(a0) * tx + sin(a0) * tz) * r * 1.4, sin(a0) * r)
			var p1 := center + Vector3(cos(a1) * r, (cos(a1) * tx + sin(a1) * tz) * r * 1.4, sin(a1) * r)
			st.set_normal(Vector3.UP); st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(center)
			st.set_normal(Vector3.UP); st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(p0)
			st.set_normal(Vector3.UP); st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(p1)

	var m := st.commit()
	_cache["flower_card"] = m
	return m

static func get_reed_cluster() -> ArrayMesh:
	if _cache.has("reeds"):
		return _cache["reeds"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stalks := [
		[Vector2(-0.22, -0.12), 1.35, 0.055],
		[Vector2(0.18, -0.14), 1.55, 0.06],
		[Vector2(0.02, 0.20), 1.25, 0.05],
		[Vector2(-0.14, 0.14), 1.45, 0.055],
		[Vector2(0.16, 0.08), 1.18, 0.048],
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
		var d := 0.82 + 0.28 * absf(sin(n.x * 4.2 + float(seed_val)) * cos(n.z * 3.9) + sin(n.y * 4.8) * 0.30)
		v *= d
		if v.y > 0.36:
			v.y *= 0.72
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
