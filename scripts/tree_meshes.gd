class_name TreeMeshes
extends RefCounted

# =========================================================================
# TERARIUM v0.9 — GHIBLI / HYTALE STYLIZED FOLIAGE & ULTRA-DENSE GRASS
# - 10-blade 2D criss-cross velvety grass carpet (ZERO bald gaps from any angle!)
# - 5-blade wide LOD grass carpet for mid-distance tiles (60 FPS mobile!)
# - Redesigned Ghibli Meadow Oak (flared roots, 5 organic boughs, 10 layered puffs)
# - NEW Hytale Birch Tree (slender white birch trunk + airy pastel mint-lime tiers)
# - Redesigned Graceful Drooping Alpine Pine (8 jagged organic drooping whorls)
# - NEW Lush Meadow Bush (exact Print 3 bush beside the stone hero!)
# =========================================================================

static var _cache := {}

static func get_pine_trunk() -> ArrayMesh:
	if _cache.has("pine_trunk"):
		return _cache["pine_trunk"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := 5
	var segs := 6
	var h := 21.0
	var r_bot := 0.62
	var r_top := 0.08
	for r in range(rings):
		var t0 := float(r) / float(rings)
		var t1 := float(r + 1) / float(rings)
		var y0 := t0 * h
		var y1 := t1 * h
		var sway0 := sin(t0 * PI) * 0.28
		var sway1 := sin(t1 * PI) * 0.28
		var flare0 := 1.42 if r == 0 else 1.0
		var flare1 := 1.0
		var rad0 := lerpf(r_bot, r_top, pow(t0, 0.78)) * flare0
		var rad1 := lerpf(r_bot, r_top, pow(t1, 0.78)) * flare1
		for i in range(segs):
			var a0 := float(i) / float(segs) * TAU
			var a1 := float(i + 1) / float(segs) * TAU
			var u0 := float(i) / float(segs)
			var u1 := float(i + 1) / float(segs)
			var p00 := Vector3(cos(a0) * rad0 + sway0, y0, sin(a0) * rad0)
			var p10 := Vector3(cos(a1) * rad0 + sway0, y0, sin(a1) * rad0)
			var p01 := Vector3(cos(a0) * rad1 + sway1, y1, sin(a0) * rad1)
			var p11 := Vector3(cos(a1) * rad1 + sway1, y1, sin(a1) * rad1)
			var v0 := y0 * 0.25
			var v1 := y1 * 0.25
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
	# Tall, slender, graceful drooping Studio Ghibli / Print 2 & 3 Alpine Spruce!
	# Asymmetric layered feathery boughs with rich teal-spruce depth + sunlit olive-pastel tips!
	if _cache.has("pine_canopy"):
		return _cache["pine_canopy"]

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# [base_y, branch_count, length, width, droop, lift_tip, rot_offset]
	var whorls := [
		[3.2, 7, 5.5, 2.55, 2.35, 0.34, 0.00],
		[5.2, 7, 5.1, 2.35, 2.15, 0.36, 0.48],
		[7.3, 6, 4.6, 2.15, 1.96, 0.36, 0.96],
		[9.4, 6, 4.1, 1.94, 1.75, 0.36, 0.32],
		[11.5, 6, 3.6, 1.72, 1.54, 0.34, 0.84],
		[13.6, 5, 3.0, 1.48, 1.32, 0.30, 1.36],
		[15.6, 5, 2.4, 1.22, 1.06, 0.26, 0.62],
		[17.6, 4, 1.8, 0.94, 0.78, 0.22, 1.18],
	]

	var col_deep := Color(0.14, 0.36, 0.26)   # Cool spruce-teal interior shadow
	var col_mid := Color(0.24, 0.54, 0.28)    # Vibrant alpine pine green
	var col_sun := Color(0.46, 0.74, 0.32)    # Warm sunlit pastel olive-lime tips (Print 2 foreground pine!)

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

		var sway_x := sin((base_y / 21.0) * PI) * 0.28
		for bi in range(count):
			var hash_v := sin(float(wi * 37 + bi * 19))
			var ang := rot + (float(bi) / float(count)) * TAU + hash_v * 0.28
			var len_s := b_len * (0.82 + 0.32 * cos(float(wi * 13 + bi * 23)))
			var wid_s := b_wid * (0.85 + 0.26 * sin(float(wi * 7 + bi * 29)))
			var y_off := base_y + hash_v * 0.55

			var dir := Vector3(cos(ang), 0.0, sin(ang))
			var side := Vector3(-dir.z, 0.0, dir.x)
			var origin := Vector3(sway_x, y_off, 0.0) + dir * 0.14

			var p_mid := origin + dir * (len_s * 0.50) + Vector3(0.0, -droop * 0.56, 0.0)
			var p_tip := origin + dir * len_s + Vector3(0.0, -droop + lift, 0.0)

			var root_l := origin - side * (wid_s * 0.44) + Vector3(0.0, 0.22, 0.0)
			var root_r := origin + side * (wid_s * 0.44) + Vector3(0.0, 0.22, 0.0)
			var mid_l := p_mid - side * wid_s + Vector3(0.0, -0.42, 0.0)
			var mid_r := p_mid + side * wid_s + Vector3(0.0, -0.42, 0.0)
			var spine_root := origin + Vector3(0.0, 0.66, 0.0)
			var spine_mid := p_mid + Vector3(0.0, 0.36, 0.0)

			# Outward-tilted canopy normals so sun lights ONE side warmly and shades the other!
			var n_up := (dir * 0.58 + Vector3(0.0, 0.82, 0.0)).normalized()
			var n_l := (dir * 0.44 - side * 0.55 + Vector3(0.0, 0.70, 0.0)).normalized()
			var n_r := (dir * 0.44 + side * 0.55 + Vector3(0.0, 0.70, 0.0)).normalized()

			var c_in := col_deep.lerp(col_mid, ft * 0.55)
			var c_out := col_mid.lerp(col_sun, 0.30 + ft * 0.52)
			var c_top := col_mid.lerp(col_sun, 0.46 + ft * 0.48)

			_tri(st, spine_root, root_l, mid_l, n_up, n_l, n_l, c_top, c_in, c_out, ft * 0.7 + 0.1)
			_tri(st, spine_root, mid_l, spine_mid, n_up, n_l, n_up, c_top, c_out, c_top, ft * 0.7 + 0.2)
			_tri(st, spine_mid, mid_l, p_tip, n_up, n_l, n_up, c_top, c_out, c_out, ft * 0.6 + 0.35)
			_tri(st, spine_root, spine_mid, mid_r, n_up, n_up, n_r, c_top, c_top, c_out, ft * 0.7 + 0.2)
			_tri(st, spine_root, mid_r, root_r, n_up, n_r, n_r, c_top, c_out, c_in, ft * 0.7 + 0.1)
			_tri(st, spine_mid, p_tip, mid_r, n_up, n_up, n_r, c_top, c_out, c_out, ft * 0.6 + 0.35)

	# Graceful tapered pine spire crown
	var top_c := Vector3(0.0, 19.6, 0.0)
	var spire_top := Vector3(0.0, 22.2, 0.0)
	for i in range(4):
		var a0 := float(i) / 4.0 * TAU
		var a1 := float(i + 1) / 4.0 * TAU
		var b0 := top_c + Vector3(cos(a0) * 0.68, -0.65, sin(a0) * 0.68)
		var b1 := top_c + Vector3(cos(a1) * 0.68, -0.65, sin(a1) * 0.68)
		var n0 := Vector3(cos(a0) * 0.62, 0.78, sin(a0) * 0.62).normalized()
		var n1 := Vector3(cos(a1) * 0.62, 0.78, sin(a1) * 0.62).normalized()
		_tri(st, spire_top, b0, b1, Vector3.UP, n0, n1, col_sun, col_mid, col_mid, 1.0)

	var m := st.commit()
	_cache["pine_canopy"] = m
	return m

static func get_broadleaf_trunk() -> ArrayMesh:
	# Graceful curved Ghibli/Hytale Oak trunk with flared roots + 5 spreading sculptural boughs!
	if _cache.has("broad_trunk"):
		return _cache["broad_trunk"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Flared grounded root base
	_add_tapered_branch(st, Vector3(0.0, -0.4, 0.0), Vector3(0.18, 2.8, -0.10), 0.92, 0.56)
	_add_tapered_branch(st, Vector3(0.18, 2.6, -0.10), Vector3(0.42, 6.2, -0.22), 0.56, 0.34)
	# Visible splayed roots gripping the meadow
	_add_tapered_branch(st, Vector3(0.08, 1.0, -0.05), Vector3(1.15, -0.25, 0.48), 0.34, 0.14)
	_add_tapered_branch(st, Vector3(0.05, 1.0, -0.05), Vector3(-1.05, -0.25, -0.58), 0.32, 0.13)
	_add_tapered_branch(st, Vector3(0.04, 0.9, 0.04), Vector3(-0.32, -0.25, 1.10), 0.30, 0.12)
	# 5 wide-reaching sculpted crown limbs (creates airy tiered Ghibli silhouette!)
	_add_tapered_branch(st, Vector3(0.32, 5.2, -0.16), Vector3(3.4, 8.6, 1.35), 0.28, 0.12)
	_add_tapered_branch(st, Vector3(0.36, 5.5, -0.18), Vector3(-3.2, 9.0, -1.05), 0.27, 0.11)
	_add_tapered_branch(st, Vector3(0.28, 5.8, -0.14), Vector3(0.85, 9.4, -3.10), 0.24, 0.10)
	_add_tapered_branch(st, Vector3(0.30, 5.6, -0.12), Vector3(-1.35, 8.8, 2.75), 0.24, 0.10)
	_add_tapered_branch(st, Vector3(0.40, 6.0, -0.20), Vector3(0.20, 10.6, 0.15), 0.26, 0.11)

	st.generate_normals()
	var m := st.commit()
	_cache["broad_trunk"] = m
	return m

static func get_broadleaf_canopy() -> ArrayMesh:
	# Layered, airy, scalloped Studio Ghibli / Hytale Oak cloud-crown (9 irregular tiered puffs!)
	# Uses smooth canopy-transferred normals + bright pastel spring greens!
	if _cache.has("broad_canopy"):
		return _cache["broad_canopy"]

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var crown_center := Vector3(0.2, 9.4, 0.0)
	# [center, radius_x, radius_y, radius_z] — asymmetric tiered billowing clouds!
	var puffs := [
		# Upper sunlit crown tier
		[Vector3(0.25, 12.2, 0.15), 3.65, 2.35, 3.45],
		[Vector3(-1.55, 11.4, 0.85), 2.75, 2.05, 2.60],
		[Vector3(1.85, 11.2, -0.95), 2.85, 2.00, 2.70],
		# Wide spreading mid-bough clouds (distinct lobes, NOT a single ball!)
		[Vector3(3.65, 9.2, 1.45), 3.10, 2.05, 2.85],
		[Vector3(-3.45, 9.5, -1.15), 3.15, 2.15, 2.95],
		[Vector3(0.95, 9.8, -3.25), 2.90, 1.95, 2.75],
		[Vector3(-1.45, 9.1, 2.95), 2.85, 1.90, 2.70],
		# Lower overhanging accent puffs for painterly silhouette
		[Vector3(2.40, 8.1, -2.10), 2.25, 1.55, 2.15],
		[Vector3(-2.65, 8.2, 1.55), 2.30, 1.55, 2.20],
	]

	var col_shade := Color(0.20, 0.48, 0.30)  # Soft cool emerald-teal under-canopy
	var col_mid := Color(0.36, 0.70, 0.29)    # Fresh pastel meadow green
	var col_top := Color(0.60, 0.86, 0.37)    # Warm sunlit light-pastel lime crown!

	_add_cloud_puffs(st, puffs, crown_center, 6.8, 7.6, col_shade, col_mid, col_top, 6, 3)

	var m := st.commit()
	_cache["broad_canopy"] = m
	return m

static func get_birch_trunk() -> ArrayMesh:
	# Hytale Emerald Grove Slender White Birch Trunk with graceful high fork!
	if _cache.has("birch_trunk"):
		return _cache["birch_trunk"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	_add_tapered_branch(st, Vector3(0.0, -0.35, 0.0), Vector3(-0.22, 4.4, 0.14), 0.48, 0.30)
	_add_tapered_branch(st, Vector3(-0.22, 4.2, 0.14), Vector3(0.28, 9.6, -0.18), 0.30, 0.16)
	_add_tapered_branch(st, Vector3(-0.08, 6.2, 0.05), Vector3(-2.15, 9.8, 0.95), 0.18, 0.08)
	_add_tapered_branch(st, Vector3(0.12, 7.4, -0.08), Vector3(2.25, 11.2, -0.85), 0.17, 0.08)
	_add_tapered_branch(st, Vector3(0.22, 8.6, -0.14), Vector3(-0.45, 13.0, -1.25), 0.15, 0.07)

	st.generate_normals()
	var m := st.commit()
	_cache["birch_trunk"] = m
	return m

static func get_birch_canopy() -> ArrayMesh:
	# Airy, vertical tiered Hytale Birch canopy in luminous light pastel mint-lime!
	if _cache.has("birch_canopy"):
		return _cache["birch_canopy"]

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var crown_center := Vector3(0.0, 11.2, 0.0)
	var puffs := [
		[Vector3(-0.15, 14.5, -0.45), 2.45, 2.05, 2.35],
		[Vector3(1.85, 12.6, -0.75), 2.35, 1.85, 2.25],
		[Vector3(-1.95, 11.4, 0.85), 2.40, 1.80, 2.25],
		[Vector3(0.55, 11.8, 1.55), 2.15, 1.70, 2.05],
		[Vector3(-0.85, 12.4, -1.75), 2.20, 1.75, 2.10],
		[Vector3(2.35, 10.6, 0.65), 1.95, 1.50, 1.85],
		[Vector3(-2.25, 9.6, -0.55), 1.95, 1.50, 1.90],
	]

	var col_shade := Color(0.28, 0.58, 0.34)
	var col_mid := Color(0.48, 0.80, 0.34)
	var col_top := Color(0.70, 0.92, 0.44) # Luminous pastel light-green birch crown!

	_add_cloud_puffs(st, puffs, crown_center, 8.2, 8.0, col_shade, col_mid, col_top, 6, 3)

	var m := st.commit()
	_cache["birch_canopy"] = m
	return m

static func get_meadow_bush() -> ArrayMesh:
	# Cute lush billowing pastel meadow bush (Print 3 bush right beside the rock hero!)
	if _cache.has("meadow_bush"):
		return _cache["meadow_bush"]

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var center := Vector3(0.0, 0.55, 0.0)
	var puffs := [
		[Vector3(0.0, 0.78, 0.0), 1.15, 0.86, 1.10],
		[Vector3(0.78, 0.52, 0.25), 0.84, 0.65, 0.80],
		[Vector3(-0.76, 0.55, -0.22), 0.86, 0.66, 0.82],
		[Vector3(0.12, 0.48, -0.72), 0.78, 0.58, 0.74],
	]

	var col_shade := Color(0.22, 0.52, 0.28)
	var col_mid := Color(0.38, 0.74, 0.30)
	var col_top := Color(0.60, 0.88, 0.38)

	_add_cloud_puffs(st, puffs, center, 0.0, 1.65, col_shade, col_mid, col_top, 7, 4)

	var m := st.commit()
	_cache["meadow_bush"] = m
	return m

static func _add_cloud_puffs(st: SurfaceTool, puffs: Array, crown_center: Vector3, y_min: float, y_span: float, col_shade: Color, col_mid: Color, col_top: Color, rad_segs: int, rings: int) -> void:
	for pi in range(puffs.size()):
		var pf: Array = puffs[pi]
		var c: Vector3 = pf[0]
		var rx: float = pf[1]
		var ry: float = pf[2]
		var rz: float = pf[3]
		var sph := SphereMesh.new()
		sph.radius = 1.0
		sph.height = 2.0
		sph.radial_segments = rad_segs
		sph.rings = rings
		var arr := ArrayMesh.new()
		arr.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, sph.get_mesh_arrays())
		var mdt := MeshDataTool.new()
		mdt.create_from_surface(arr, 0)
		for f in range(mdt.get_face_count()):
			for k in range(3):
				var vi := mdt.get_face_vertex(f, k)
				var lv := mdt.get_vertex(vi)
				var lump := 0.88 + 0.18 * sin(lv.x * 4.5 + c.x * 1.3 + float(pi)) * cos(lv.z * 4.2 + c.z * 1.1) + 0.08 * sin(lv.y * 5.0)
				var ly := lv.y * (0.82 if lv.y < 0.0 else 1.04)
				var v := c + Vector3(lv.x * rx, ly * ry, lv.z * rz) * lump
				var n_out := (v - crown_center).normalized()
				var n_puff := (v - c).normalized()
				var n := n_out.lerp(n_puff, 0.25).lerp(Vector3.UP, 0.34).normalized()
				var ht := clampf((v.y - y_min) / y_span, 0.0, 1.0)
				var col := col_shade.lerp(col_mid, clampf(ht * 1.45, 0.0, 1.0)).lerp(col_top, clampf((ht - 0.36) * 1.65, 0.0, 1.0))
				st.set_normal(n)
				st.set_color(col)
				st.set_uv(Vector2(0.5, ht))
				st.add_vertex(v)

static func get_grass_patch() -> ArrayMesh:
	# ZELDA BOTW / GENSHIN CEL-SHADED CURVED GRASS TUFTS (9 sleek upright-arching blades = 27 tris!)
	# 3 staggered mini-clumps across 1.75m x 1.65m => 100% lush meadow sea with ZERO bald gaps!
	if _cache.has("grass_patch"):
		return _cache["grass_patch"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# [clump_x, clump_z, angle_deg, base_hw, height, arch_out, droop_tip, shade]
	var blades := [
		# Mini-clump A (front-left) — upright stem curving gracefully at the tip!
		[-0.50, -0.36,   20.0, 0.115, 0.62, 0.28, 0.04, 0.94],
		[-0.44, -0.32,  140.0, 0.120, 0.70, 0.32, 0.05, 0.22],
		[-0.54, -0.28,  265.0, 0.110, 0.56, 0.24, 0.03, 0.90],
		# Mini-clump B (center-right)
		[ 0.44, -0.22,   55.0, 0.120, 0.66, 0.30, 0.05, 0.20],
		[ 0.50, -0.16,  185.0, 0.115, 0.58, 0.26, 0.04, 0.92],
		[ 0.38, -0.14,  310.0, 0.120, 0.64, 0.29, 0.04, 0.26],
		# Mini-clump C (back-center)
		[-0.04,  0.46,   10.0, 0.115, 0.60, 0.27, 0.04, 0.95],
		[ 0.04,  0.52,  128.0, 0.125, 0.72, 0.34, 0.06, 0.18],
		[-0.10,  0.50,  248.0, 0.115, 0.58, 0.25, 0.04, 0.88],
	]

	for bl in blades:
		_add_curved_grass_blade(st, bl[0], bl[1], deg_to_rad(float(bl[2])), bl[3], bl[4], bl[5], bl[6], bl[7])

	var m := st.commit()
	_cache["grass_patch"] = m
	return m

static func get_grass_patch_far() -> ArrayMesh:
	# Lean mid-distance curved cel-shaded tuft (4 sleek wide arching blades = 12 tris!)
	if _cache.has("grass_patch_far"):
		return _cache["grass_patch_far"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var blades := [
		[-0.44, -0.34,   28.0, 0.20, 0.62, 0.28, 0.04, 0.94],
		[ 0.44, -0.24,  135.0, 0.20, 0.66, 0.30, 0.05, 0.22],
		[-0.30,  0.42,  228.0, 0.20, 0.58, 0.26, 0.04, 0.90],
		[ 0.40,  0.38,  325.0, 0.20, 0.64, 0.28, 0.05, 0.24],
	]

	for bl in blades:
		_add_curved_grass_blade(st, bl[0], bl[1], deg_to_rad(float(bl[2])), bl[3], bl[4], bl[5], bl[6], bl[7])

	var m := st.commit()
	_cache["grass_patch_far"] = m
	return m

static func _add_curved_grass_blade(st: SurfaceTool, cx: float, cz: float, ang: float, hw: float, h: float, arch: float, droop: float, shade: float) -> void:
	# Graceful upright-then-arching Zelda BOTW / Genshin blade (3 tris)
	var out_dir := Vector3(cos(ang), 0.0, sin(ang))
	var side_dir := Vector3(-out_dir.z, 0.0, out_dir.x)

	var base_c := Vector3(cx, -0.06, cz)
	# Upright lower 58%, graceful arching upper 42% (EXACT Card #4 silhouette!)
	var mid_c := Vector3(cx, h * 0.58, cz) + out_dir * (arch * 0.28)
	var tip_p := Vector3(cx, h - droop, cz) + out_dir * arch

	var b0 := base_c - side_dir * hw
	var b1 := base_c + side_dir * hw
	var m0 := mid_c - side_dir * (hw * 0.56)
	var m1 := mid_c + side_dir * (hw * 0.56)

	var n_base := (out_dir * 0.26 + Vector3.UP * 0.96).normalized()
	var n_mid := (out_dir * 0.44 + Vector3.UP * 0.90).normalized()
	var n_tip := (out_dir * 0.54 + Vector3.UP * 0.84).normalized()

	st.set_normal(n_base); st.set_uv(Vector2(shade, 0.0)); st.add_vertex(b0)
	st.set_normal(n_base); st.set_uv(Vector2(shade, 0.0)); st.add_vertex(b1)
	st.set_normal(n_mid);  st.set_uv(Vector2(shade, 0.58)); st.add_vertex(m1)

	st.set_normal(n_base); st.set_uv(Vector2(shade, 0.0)); st.add_vertex(b0)
	st.set_normal(n_mid);  st.set_uv(Vector2(shade, 0.58)); st.add_vertex(m1)
	st.set_normal(n_mid);  st.set_uv(Vector2(shade, 0.58)); st.add_vertex(m0)

	st.set_normal(n_mid);  st.set_uv(Vector2(shade, 0.58)); st.add_vertex(m0)
	st.set_normal(n_mid);  st.set_uv(Vector2(shade, 0.58)); st.add_vertex(m1)
	st.set_normal(n_tip);  st.set_uv(Vector2(shade, 1.0));  st.add_vertex(tip_p)

static func get_flower_card() -> ArrayMesh:
	# Delicate rounded 6-petal wildflower specks peeking cleanly above the dense grass!
	if _cache.has("flower_card"):
		return _cache["flower_card"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# [cx, cz, stem_h, radius, tilt_x, tilt_z]
	var blooms := [
		[0.00, 0.00, 0.44, 0.105, 0.16, 0.08],
		[0.28, 0.18, 0.38, 0.082, -0.14, 0.18],
		[-0.26, 0.20, 0.40, 0.088, 0.10, -0.16],
		[0.14, -0.26, 0.37, 0.076, -0.12, -0.14],
		[-0.20, -0.16, 0.42, 0.074, 0.14, 0.12],
	]

	for bl in blooms:
		var cx: float = bl[0]
		var cz: float = bl[1]
		var h: float = bl[2]
		var r: float = bl[3]
		var tx: float = bl[4]
		var tz: float = bl[5]

		var center := Vector3(cx, h + 0.014, cz)
		var segs := 6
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
		[Vector2(-0.22, -0.12), 1.45, 0.06],
		[Vector2(0.18, -0.14), 1.65, 0.065],
		[Vector2(0.02, 0.20), 1.32, 0.055],
		[Vector2(-0.14, 0.14), 1.52, 0.06],
		[Vector2(0.16, 0.08), 1.24, 0.052],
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
