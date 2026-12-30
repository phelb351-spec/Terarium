class_name TreeMeshes
extends RefCounted

# =========================================================================
# TERARIUM — AUTHENTIC HYTALE SCULPTED TREES, THICK TRUNKS, BRANCHES & FLORA!
# Modeled directly after official Hytale refs (6pj6s1, 8eolob, fum02a, im31c1):
# - Thick flared root buttresses & sturdy sculpted trunks (1.2m - 2.2m base!)
# - Real angled 3D primary & secondary exposed branches (_add_branch) visible
#   underneath AND peeking through gaps inside the canopy!
# - Crisp 32x32 serrated hand-painted leaf-cluster cards (Oak, Elder Autumn,
#   Silver Birch, Alpine Spruce Pine & Magical Azure-Lavender Ash!)
# - Exports exact local branch perch points ("perches") so Birds & Owls fly
#   onto and perch on REAL visible tree branches!
# =========================================================================

const INV_GRID := 1.0 / 8.0

static var _cache: Dictionary = {}

static func _tile_uv(col: int, row: int) -> Rect2:
	var pad := 0.5 / 256.0
	return Rect2(
		Vector2(float(col) * INV_GRID + pad, float(row) * INV_GRID + pad),
		Vector2(INV_GRID - pad * 2.0, INV_GRID - pad * 2.0)
	)

static func _emit_quad(st: SurfaceTool, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, n: Vector3, u0: float, v0: float, u1: float, v1: float, c_bot: Color, c_top: Color) -> void:
	st.set_normal(n)
	if (p1 - p0).cross(p2 - p0).dot(n) <= 0.0:
		st.set_color(c_bot); st.set_uv(Vector2(u0, v1)); st.add_vertex(p0)
		st.set_color(c_bot); st.set_uv(Vector2(u1, v1)); st.add_vertex(p1)
		st.set_color(c_top); st.set_uv(Vector2(u1, v0)); st.add_vertex(p2)
		st.set_color(c_bot); st.set_uv(Vector2(u0, v1)); st.add_vertex(p0)
		st.set_color(c_top); st.set_uv(Vector2(u1, v0)); st.add_vertex(p2)
		st.set_color(c_top); st.set_uv(Vector2(u0, v0)); st.add_vertex(p3)
	else:
		st.set_color(c_bot); st.set_uv(Vector2(u0, v1)); st.add_vertex(p0)
		st.set_color(c_top); st.set_uv(Vector2(u1, v0)); st.add_vertex(p2)
		st.set_color(c_bot); st.set_uv(Vector2(u1, v1)); st.add_vertex(p1)
		st.set_color(c_bot); st.set_uv(Vector2(u0, v1)); st.add_vertex(p0)
		st.set_color(c_top); st.set_uv(Vector2(u0, v0)); st.add_vertex(p3)
		st.set_color(c_top); st.set_uv(Vector2(u1, v0)); st.add_vertex(p2)

static func _add_box(st: SurfaceTool, center: Vector3, size: Vector3, tile_col: int, tile_row: int, tint := Color.WHITE, ao_bot := 0.72, ao_top := 1.0) -> void:
	var r := _tile_uv(tile_col, tile_row)
	var u0 := r.position.x; var v0 := r.position.y
	var u1 := r.end.x;      var v1 := r.end.y
	var hx := size.x * 0.5; var hy := size.y * 0.5; var hz := size.z * 0.5

	var faces := [
		[Vector3.UP,      Vector3(-hx,  hy, -hz), Vector3( hx,  hy, -hz), Vector3( hx,  hy,  hz), Vector3(-hx,  hy,  hz), ao_top, ao_top],
		[Vector3.DOWN,    Vector3(-hx, -hy,  hz), Vector3( hx, -hy,  hz), Vector3( hx, -hy, -hz), Vector3(-hx, -hy, -hz), ao_bot, ao_bot],
		[Vector3.BACK,    Vector3(-hx, -hy,  hz), Vector3( hx, -hy,  hz), Vector3( hx,  hy,  hz), Vector3(-hx,  hy,  hz), ao_bot, ao_top],
		[Vector3.FORWARD, Vector3( hx, -hy, -hz), Vector3(-hx, -hy, -hz), Vector3(-hx,  hy, -hz), Vector3( hx,  hy, -hz), ao_bot, ao_top],
		[Vector3.RIGHT,   Vector3( hx, -hy,  hz), Vector3( hx, -hy, -hz), Vector3( hx,  hy, -hz), Vector3( hx,  hy,  hz), ao_bot, ao_top],
		[Vector3.LEFT,    Vector3(-hx, -hy, -hz), Vector3(-hx, -hy,  hz), Vector3(-hx,  hy,  hz), Vector3(-hx,  hy, -hz), ao_bot, ao_top],
	]
	for f in faces:
		var n: Vector3 = f[0]
		var cb := Color(tint.r, tint.g, tint.b, float(f[5]))
		var ct := Color(tint.r, tint.g, tint.b, float(f[6]))
		_emit_quad(st, center + (f[1] as Vector3), center + (f[2] as Vector3), center + (f[3] as Vector3), center + (f[4] as Vector3), n, u0, v0, u1, v1, cb, ct)

static func _add_branch(st: SurfaceTool, p0: Vector3, p1: Vector3, r0: float, r1: float, tile_col: int, tile_row: int, tint := Color.WHITE, ao0 := 0.70, ao1 := 0.94) -> void:
	# Builds a sculpted tapered 4-sided 3D wooden limb from p0 (radius r0) to p1 (radius r1)
	# with proper CW winding, bark UVs, and shaded underside AO!
	var axis := p1 - p0
	var length := axis.length()
	if length < 0.05:
		return
	var dir := axis / length
	var up_ref := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.92 else Vector3.RIGHT
	var side_x := dir.cross(up_ref).normalized()
	var side_y := side_x.cross(dir).normalized()

	var r := _tile_uv(tile_col, tile_row)
	var u0 := r.position.x; var v0 := r.position.y
	var u1 := r.end.x;      var v1 := r.end.y

	var c0 := [
		p0 + (-side_x - side_y) * r0,
		p0 + ( side_x - side_y) * r0,
		p0 + ( side_x + side_y) * r0,
		p0 + (-side_x + side_y) * r0,
	]
	var c1 := [
		p1 + (-side_x - side_y) * r1,
		p1 + ( side_x - side_y) * r1,
		p1 + ( side_x + side_y) * r1,
		p1 + (-side_x + side_y) * r1,
	]
	var face_norms := [-side_y, side_x, side_y, -side_x]
	var cb := Color(tint.r, tint.g, tint.b, ao0)
	var ct := Color(tint.r, tint.g, tint.b, ao1)

	for i in range(4):
		var j := (i + 1) % 4
		var fn: Vector3 = face_norms[i]
		# Darken underside face slightly for rich sculpted branch volume
		var under_mul := 0.84 if fn.y < -0.25 else 1.0
		var cbi := Color(cb.r * under_mul, cb.g * under_mul, cb.b * under_mul, cb.a)
		var cti := Color(ct.r * under_mul, ct.g * under_mul, ct.b * under_mul, ct.a)
		_emit_quad(st, c0[i], c0[j], c1[j], c1[i], fn, u0, v0, u1, v1, cbi, cti)

	# Cap the branch tip so broken/protruding branches are completely solid!
	_emit_quad(st, c1[0], c1[1], c1[2], c1[3], dir, u0, v0, u1, v1, ct, ct)

static func _add_leaf_poof(st: SurfaceTool, center: Vector3, rad: float, tile_col: int, tile_row: int, tint: Color, seed_i: int) -> void:
	# Authentic Hytale fluffy leaf cluster: 3 intersecting angled 32x32 serrated leaf cards
	# + 1 horizontal crown cap card -> lush jagged silhouette from ALL 360 deg & overhead!
	var r := _tile_uv(tile_col, tile_row)
	var u0 := r.position.x; var v0 := r.position.y
	var u1 := r.end.x;      var v1 := r.end.y
	var base_yaw := float((seed_i * 73) % 360) * 0.017453
	var sway_c := Color(tint.r, tint.g, tint.b, 0.72)

	for i in range(3):
		var a := base_yaw + float(i) * (PI / 3.0)
		var tilt := 0.24 * (1.0 if (i % 2 == 0) else -1.0)
		var right := Vector3(cos(a), 0.0, sin(a)) * rad
		var up := Vector3(-sin(a) * tilt, 1.0, cos(a) * tilt).normalized() * (rad * 0.94)
		var n := right.cross(up).normalized()
		if n.y < 0.0:
			n = -n
		var p0 := center - right - up
		var p1 := center + right - up
		var p2 := center + right + up
		var p3 := center - right + up
		st.set_normal(n); st.set_color(sway_c)
		st.set_uv(Vector2(u0, v1)); st.add_vertex(p0)
		st.set_uv(Vector2(u1, v1)); st.add_vertex(p1)
		st.set_uv(Vector2(u1, v0)); st.add_vertex(p2)
		st.set_uv(Vector2(u0, v1)); st.add_vertex(p0)
		st.set_uv(Vector2(u1, v0)); st.add_vertex(p2)
		st.set_uv(Vector2(u0, v0)); st.add_vertex(p3)

	var hr := Vector3(cos(base_yaw), 0.0, sin(base_yaw)) * (rad * 0.95)
	var hf := Vector3(-sin(base_yaw), 0.0, cos(base_yaw)) * (rad * 0.95)
	var top_c := center + Vector3(0.0, rad * 0.22, 0.0)
	st.set_normal(Vector3.UP); st.set_color(Color(tint.r * 1.04, tint.g * 1.04, tint.b * 1.01, 0.82))
	st.set_uv(Vector2(u0, v1)); st.add_vertex(top_c - hr - hf)
	st.set_uv(Vector2(u1, v1)); st.add_vertex(top_c + hr - hf)
	st.set_uv(Vector2(u1, v0)); st.add_vertex(top_c + hr + hf)
	st.set_uv(Vector2(u0, v1)); st.add_vertex(top_c - hr - hf)
	st.set_uv(Vector2(u1, v0)); st.add_vertex(top_c + hr + hf)
	st.set_uv(Vector2(u0, v0)); st.add_vertex(top_c - hr + hf)

static func _add_frond_cluster(st: SurfaceTool, center: Vector3, rad: float, tint: Color, seed_i: int, squash_y := 0.92) -> void:
	# Authentic Hytale Foliage Architecture (confirmed from official Hytale docs & q78f81/in4ubb):
	# Combines a shaded INNER CUBIC LEAF CORE (rich volumetric density & self-shadowing!)
	# wrapped with 4 outward-angled serrated botanical leaf-frond cards for lush feathered edges!
	var base_yaw := float((seed_i * 73) % 360) * 0.017453
	var c_core_bot := Color(tint.r * 0.68, tint.g * 0.72, tint.b * 0.74, 0.25)
	var c_core_top := Color(tint.r * 0.96, tint.g * 0.98, tint.b * 0.94, 0.45)
	var c_low := Color(tint.r * 0.80, tint.g * 0.83, tint.b * 0.84, 0.62)
	var c_hi  := Color(minf(tint.r * 1.12, 1.0), minf(tint.g * 1.12, 1.0), minf(tint.b * 1.06, 1.0), 0.86)

	# 1. Inner shaded voxel leaf block core (uses inner solid center of leaf frond texture UV 0.22..0.78!)
	var chx := rad * 0.56
	var chy := rad * 0.52 * squash_y
	var chz := rad * 0.56
	var core_faces := [
		[Vector3.UP,      Vector3(-chx,  chy, -chz), Vector3( chx,  chy, -chz), Vector3( chx,  chy,  chz), Vector3(-chx,  chy,  chz), c_core_top, c_core_top],
		[Vector3.DOWN,    Vector3(-chx, -chy,  chz), Vector3( chx, -chy,  chz), Vector3( chx, -chy, -chz), Vector3(-chx, -chy, -chz), c_core_bot, c_core_bot],
		[Vector3.BACK,    Vector3(-chx, -chy,  chz), Vector3( chx, -chy,  chz), Vector3( chx,  chy,  chz), Vector3(-chx,  chy,  chz), c_core_bot, c_core_top],
		[Vector3.FORWARD, Vector3( chx, -chy, -chz), Vector3(-chx, -chy, -chz), Vector3(-chx,  chy, -chz), Vector3( chx,  chy, -chz), c_core_bot, c_core_top],
		[Vector3.RIGHT,   Vector3( chx, -chy,  chz), Vector3( chx, -chy, -chz), Vector3( chx,  chy, -chz), Vector3( chx,  chy,  chz), c_core_bot, c_core_top],
		[Vector3.LEFT,    Vector3(-chx, -chy, -chz), Vector3(-chx, -chy,  chz), Vector3(-chx,  chy,  chz), Vector3(-chx,  chy, -chz), c_core_bot, c_core_top],
	]
	for f in core_faces:
		_emit_quad(st, center + (f[1] as Vector3), center + (f[2] as Vector3), center + (f[3] as Vector3), center + (f[4] as Vector3), f[0] as Vector3, 0.24, 0.24, 0.76, 0.76, f[5] as Color, f[6] as Color)

	# 2. 4 intersecting outward-angled feathery botanical leaf-spray cards wrapping the core!
	for i in range(4):
		var a := base_yaw + float(i) * (PI * 0.25)
		var tilt := 0.34 * (1.0 if (i % 2 == 0) else -1.0)
		var right := Vector3(cos(a), 0.0, sin(a)) * (rad * 1.04)
		var up := Vector3(-sin(a) * tilt, 1.0, cos(a) * tilt).normalized() * (rad * 1.02 * squash_y)
		var n := right.cross(up).normalized()
		if n.y < 0.0:
			n = -n
		var p0 := center - right - up
		var p1 := center + right - up
		var p2 := center + right + up
		var p3 := center - right + up
		st.set_normal(n)
		st.set_color(c_low); st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(p0)
		st.set_color(c_low); st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(p1)
		st.set_color(c_hi);  st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(p2)
		st.set_color(c_low); st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(p0)
		st.set_color(c_hi);  st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(p2)
		st.set_color(c_hi);  st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(p3)

	# 3. Sunlit horizontal crown frond cap card
	var hr := Vector3(cos(base_yaw), 0.0, sin(base_yaw)) * (rad * 1.02)
	var hf := Vector3(-sin(base_yaw), 0.0, cos(base_yaw)) * (rad * 1.02)
	var top_c := center + Vector3(0.0, rad * 0.24 * squash_y, 0.0)
	st.set_normal(Vector3.UP); st.set_color(c_hi)
	st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(top_c - hr - hf)
	st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(top_c + hr - hf)
	st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(top_c + hr + hf)
	st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(top_c - hr - hf)
	st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(top_c + hr + hf)
	st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(top_c - hr + hf)

static func get_hytale_oak() -> Dictionary:
	if _cache.has("hytale_oak"):
		return _cache["hytale_oak"]
	var sw := SurfaceTool.new(); sw.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sl := SurfaceTool.new(); sl.begin(Mesh.PRIMITIVE_TRIANGLES)

	# AUTHENTIC HYTALE BEECH / OAK (exact match to q78f81.jpg & in4ubb.jpg!):
	var bark := Color(0.84, 0.78, 0.72)
	_add_branch(sw, Vector3(0.0, -0.40, 0.0), Vector3(0.06, 3.6, 0.02), 0.56, 0.46, 3, 1, bark, 0.58, 0.88)
	_add_branch(sw, Vector3(0.06, 3.4, 0.02), Vector3(0.14, 7.2, -0.04), 0.46, 0.34, 3, 1, bark, 0.80, 0.94)
	_add_branch(sw, Vector3(0.14, 7.0, -0.04), Vector3(0.04, 9.8, 0.02), 0.34, 0.20, 3, 1, bark, 0.84, 0.96)
	_add_box(sw, Vector3( 0.58, 0.18,  0.15), Vector3(0.65, 0.72, 0.48), 3, 1, bark, 0.56, 0.82)
	_add_box(sw, Vector3(-0.56, 0.18, -0.14), Vector3(0.62, 0.68, 0.46), 3, 1, bark, 0.56, 0.82)
	_add_box(sw, Vector3(-0.12, 0.14,  0.56), Vector3(0.46, 0.62, 0.62), 3, 1, bark, 0.56, 0.82)
	_add_box(sw, Vector3( 0.14, 0.14, -0.54), Vector3(0.46, 0.60, 0.60), 3, 1, bark, 0.56, 0.82)

	# Stepped horizontal & ascending dark-brown Hytale limbs peeking through foliage gaps (ref q78f81.jpg!)
	_add_box(sw, Vector3(-1.15, 3.65,  0.10), Vector3(1.85, 0.62, 0.62), 3, 1, bark, 0.72, 0.92)
	_add_box(sw, Vector3(-1.65, 4.95,  0.10), Vector3(0.58, 1.95, 0.58), 3, 1, bark, 0.76, 0.94)
	_add_box(sw, Vector3( 1.12, 4.25, -0.12), Vector3(1.75, 0.58, 0.58), 3, 1, bark, 0.72, 0.92)
	_add_box(sw, Vector3( 1.55, 5.45, -0.12), Vector3(0.54, 1.75, 0.54), 3, 1, bark, 0.76, 0.94)
	_add_box(sw, Vector3( 0.12, 4.65,  1.08), Vector3(0.56, 0.56, 1.65), 3, 1, bark, 0.74, 0.92)
	_add_box(sw, Vector3(-0.10, 5.05, -1.05), Vector3(0.54, 0.54, 1.60), 3, 1, bark, 0.74, 0.92)

	var perches: Array[Vector3] = [
		Vector3(-1.55, 3.98, 0.10),
		Vector3( 1.48, 4.56, -0.12),
		Vector3( 0.12, 4.95, 1.45),
		Vector3(-0.10, 5.34, -1.40),
	]

	# Asymmetric hanging lower skirt lobes + lush tiered dome canopy (breaks flat bottom edge!)
	var poofs := [
		[Vector3(-2.55, 4.15,  0.30), 1.75, Color(0.30, 0.53, 0.14)],
		[Vector3(-1.60, 4.85,  1.65), 1.75, Color(0.35, 0.59, 0.16)],
		[Vector3( 2.40, 4.75, -0.25), 1.80, Color(0.33, 0.57, 0.15)],
		[Vector3( 1.55, 5.15,  1.70), 1.75, Color(0.37, 0.61, 0.17)],
		[Vector3(-1.55, 5.05, -1.60), 1.75, Color(0.29, 0.51, 0.14)],
		[Vector3( 1.45, 5.35, -1.70), 1.70, Color(0.31, 0.54, 0.15)],
		[Vector3( 0.10, 5.25,  2.25), 1.70, Color(0.38, 0.62, 0.17)],
		[Vector3(-0.10, 5.55, -2.10), 1.70, Color(0.30, 0.53, 0.15)],
		[Vector3(-2.05, 6.75,  0.20), 1.85, Color(0.40, 0.66, 0.18)],
		[Vector3( 1.95, 6.95, -0.15), 1.85, Color(0.42, 0.68, 0.19)],
		[Vector3( 0.12, 7.05,  1.70), 1.80, Color(0.42, 0.68, 0.19)],
		[Vector3(-0.12, 7.15, -1.60), 1.80, Color(0.38, 0.63, 0.18)],
		[Vector3( 0.05, 6.85,  0.05), 2.05, Color(0.36, 0.60, 0.17)],
		[Vector3(-1.20, 8.70,  0.45), 1.70, Color(0.46, 0.72, 0.21)],
		[Vector3( 1.20, 8.80, -0.45), 1.70, Color(0.46, 0.73, 0.21)],
		[Vector3( 0.00, 9.10,  1.00), 1.60, Color(0.48, 0.74, 0.22)],
		[Vector3( 0.00, 9.20, -0.95), 1.60, Color(0.44, 0.70, 0.20)],
		[Vector3( 0.05, 10.60, 0.00), 1.70, Color(0.50, 0.76, 0.23)],
	]
	for i in range(poofs.size()):
		_add_frond_cluster(sl, poofs[i][0], float(poofs[i][1]), poofs[i][2], i + 11)

	var res := {"wood": sw.commit(), "leaves": sl.commit(), "perches": perches}
	_cache["hytale_oak"] = res
	return res

static func get_hytale_autumn_oak() -> Dictionary:
	if _cache.has("hytale_autumn"):
		return _cache["hytale_autumn"]
	var sw := SurfaceTool.new(); sw.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sl := SurfaceTool.new(); sl.begin(Mesh.PRIMITIVE_TRIANGLES)

	# GOLDEN AUTUMN TREE (exact golden-amber canopy on the left of q78f81.jpg!)
	var bt := Color(0.78, 0.72, 0.66)
	_add_branch(sw, Vector3(0.0, -0.40, 0.0), Vector3(-0.08, 3.8, 0.05), 0.62, 0.50, 3, 1, bt, 0.56, 0.86)
	_add_branch(sw, Vector3(-0.08, 3.6, 0.05), Vector3(0.06, 7.6, -0.04), 0.50, 0.36, 3, 1, bt, 0.78, 0.94)
	_add_branch(sw, Vector3(0.06, 7.4, -0.04), Vector3(0.0, 10.2, 0.02), 0.36, 0.20, 3, 1, bt, 0.82, 0.96)
	_add_box(sw, Vector3( 0.62, 0.20,  0.18), Vector3(0.70, 0.76, 0.52), 3, 1, bt, 0.54, 0.80)
	_add_box(sw, Vector3(-0.60, 0.20, -0.16), Vector3(0.68, 0.74, 0.50), 3, 1, bt, 0.54, 0.80)
	_add_box(sw, Vector3(-1.25, 4.15,  0.08), Vector3(1.95, 0.62, 0.62), 3, 1, bt, 0.72, 0.90)
	_add_box(sw, Vector3( 1.25, 4.55, -0.10), Vector3(1.90, 0.60, 0.60), 3, 1, bt, 0.72, 0.90)
	_add_box(sw, Vector3( 0.08, 4.95,  1.15), Vector3(0.56, 0.56, 1.75), 3, 1, bt, 0.72, 0.92)
	_add_box(sw, Vector3(-0.08, 5.25, -1.10), Vector3(0.56, 0.56, 1.70), 3, 1, bt, 0.72, 0.92)

	var perches: Array[Vector3] = [
		Vector3(-1.62, 4.48, 0.08),
		Vector3( 1.58, 4.86, -0.10),
		Vector3( 0.08, 5.25, 1.52),
	]

	var poofs := [
		[Vector3(-2.35, 5.10,  0.20), 1.90, Color(0.80, 0.48, 0.10)],
		[Vector3( 2.30, 5.35, -0.20), 1.90, Color(0.84, 0.52, 0.11)],
		[Vector3( 0.15, 5.65,  2.20), 1.85, Color(0.86, 0.56, 0.12)],
		[Vector3(-0.15, 5.85, -2.15), 1.80, Color(0.76, 0.44, 0.09)],
		[Vector3(-1.60, 5.95,  1.50), 1.75, Color(0.88, 0.58, 0.12)],
		[Vector3( 1.60, 6.05,  1.50), 1.75, Color(0.90, 0.62, 0.13)],
		[Vector3(-1.55, 6.05, -1.50), 1.75, Color(0.78, 0.46, 0.10)],
		[Vector3( 1.55, 6.15, -1.50), 1.75, Color(0.82, 0.50, 0.11)],
		[Vector3(-1.85, 7.45,  0.10), 1.85, Color(0.92, 0.66, 0.14)],
		[Vector3( 1.85, 7.55, -0.10), 1.85, Color(0.94, 0.68, 0.15)],
		[Vector3( 0.00, 7.45,  0.00), 2.10, Color(0.88, 0.60, 0.13)],
		[Vector3( 0.05, 7.85,  1.55), 1.75, Color(0.94, 0.70, 0.15)],
		[Vector3(-0.05, 7.95, -1.50), 1.75, Color(0.88, 0.62, 0.14)],
		[Vector3(-1.05, 9.35,  0.40), 1.65, Color(0.96, 0.74, 0.18)],
		[Vector3( 1.05, 9.45, -0.40), 1.65, Color(0.96, 0.74, 0.18)],
		[Vector3( 0.00, 10.95, 0.00), 1.65, Color(0.98, 0.78, 0.22)],
	]
	for i in range(poofs.size()):
		_add_frond_cluster(sl, poofs[i][0], float(poofs[i][1]), poofs[i][2], i + 41)

	var res := {"wood": sw.commit(), "leaves": sl.commit(), "perches": perches}
	_cache["hytale_autumn"] = res
	return res

static func get_hytale_birch() -> Dictionary:
	if _cache.has("hytale_birch"):
		return _cache["hytale_birch"]
	var sw := SurfaceTool.new(); sw.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sl := SurfaceTool.new(); sl.begin(Mesh.PRIMITIVE_TRIANGLES)

	# AUTHENTIC HYTALE SILVER BIRCH (exact match to "Birch sapling" in stj0lt.png & 2026 Hytale Birch!)
	# Tall slender smooth gray-taupe striated trunk + tall narrow bright yellow-lime oval canopy!
	var b_bark := Color(0.76, 0.74, 0.70)
	_add_branch(sw, Vector3(0.0, -0.35, 0.0), Vector3(0.04, 3.8, 0.0), 0.36, 0.28, 4, 1, b_bark, 0.66, 0.94)
	_add_branch(sw, Vector3(0.04, 3.6, 0.0), Vector3(-0.04, 7.6, 0.04), 0.28, 0.20, 4, 1, b_bark, 0.84, 0.98)
	_add_branch(sw, Vector3(-0.04, 7.4, 0.04), Vector3(0.02, 10.2, -0.02), 0.20, 0.12, 4, 1, b_bark, 0.88, 1.0)
	_add_branch(sw, Vector3(0.02, 4.4, 0.0), Vector3(1.15, 5.2, 0.20), 0.15, 0.09, 4, 1, b_bark, 0.80, 0.96)
	_add_branch(sw, Vector3(-0.02, 5.0, 0.0), Vector3(-1.10, 5.8, -0.20), 0.15, 0.09, 4, 1, b_bark, 0.80, 0.96)

	var perches: Array[Vector3] = [
		Vector3(0.88, 5.05, 0.16),
		Vector3(-0.85, 5.65, -0.16),
	]

	# Tall narrow oval bright yellow-green birch foliage (exact stj0lt.png Birch!)
	var poofs := [
		[Vector3( 1.05, 5.25,  0.30), 1.35, Color(0.56, 0.72, 0.18)],
		[Vector3(-1.05, 5.45, -0.25), 1.35, Color(0.54, 0.70, 0.17)],
		[Vector3( 0.20, 5.85,  1.05), 1.30, Color(0.58, 0.74, 0.18)],
		[Vector3(-0.20, 6.05, -1.00), 1.30, Color(0.54, 0.70, 0.17)],
		[Vector3( 1.10, 7.10, -0.25), 1.40, Color(0.64, 0.78, 0.20)],
		[Vector3(-1.10, 7.25,  0.25), 1.40, Color(0.64, 0.78, 0.20)],
		[Vector3( 0.00, 7.35,  0.00), 1.55, Color(0.62, 0.76, 0.19)],
		[Vector3( 0.75, 8.75,  0.45), 1.35, Color(0.68, 0.82, 0.22)],
		[Vector3(-0.75, 8.85, -0.45), 1.35, Color(0.68, 0.82, 0.22)],
		[Vector3( 0.00, 10.25, 0.00), 1.30, Color(0.72, 0.85, 0.24)],
	]
	for i in range(poofs.size()):
		_add_frond_cluster(sl, poofs[i][0], float(poofs[i][1]), poofs[i][2], i + 71)

	var res := {"wood": sw.commit(), "leaves": sl.commit(), "perches": perches}
	_cache["hytale_birch"] = res
	return res

static func get_hytale_pine() -> Dictionary:
	if _cache.has("hytale_pine"):
		return _cache["hytale_pine"]
	var sw := SurfaceTool.new(); sw.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sl := SurfaceTool.new(); sl.begin(Mesh.PRIMITIVE_TRIANGLES)

	# AUTHENTIC HYTALE SPRUCE PINE (exact match to "Spruce sapling" in stj0lt.png!)
	# Tall slender dark trunk + sharp, tiered, conical evergreen pine-teal frond skirts tapering to a needle tip!
	_add_branch(sw, Vector3(0.0, -0.40, 0.0), Vector3(0.0, 4.2, 0.0), 0.44, 0.34, 5, 1, Color.WHITE, 0.58, 0.88)
	_add_branch(sw, Vector3(0.0, 4.0, 0.0), Vector3(0.0, 8.8, 0.0), 0.34, 0.20, 5, 1, Color.WHITE, 0.78, 0.94)
	_add_branch(sw, Vector3(0.0, 8.6, 0.0), Vector3(0.0, 12.6, 0.0), 0.20, 0.08, 5, 1, Color.WHITE, 0.84, 0.98)

	var perches: Array[Vector3] = []
	var tiers := [
		[2.8, 1.95, 1.45, 6, Color(0.18, 0.42, 0.28)],
		[4.7, 1.60, 1.32, 6, Color(0.20, 0.46, 0.31)],
		[6.6, 1.25, 1.18, 5, Color(0.23, 0.50, 0.34)],
		[8.5, 0.88, 1.02, 5, Color(0.26, 0.54, 0.36)],
		[10.3, 0.50, 0.86, 4, Color(0.30, 0.58, 0.38)],
	]
	var sid := 111
	for ti in range(tiers.size()):
		var tr: Array = tiers[ti]
		var ty := float(tr[0])
		var ring_r := float(tr[1])
		var p_rad := float(tr[2])
		var cnt := int(tr[3])
		var tc: Color = tr[4]
		for k in range(cnt):
			var a := (float(k) / float(cnt)) * TAU + ty * 0.45
			if ti <= 1 and k % 2 == 0:
				perches.append(Vector3(cos(a) * (ring_r * 0.85), ty - 0.10, sin(a) * (ring_r * 0.85)))
			_add_frond_cluster(sl, Vector3(cos(a) * ring_r, ty, sin(a) * ring_r), p_rad, tc, sid, 0.72)
			sid += 1
		# Inner core frond cluster
		_add_frond_cluster(sl, Vector3(0.0, ty + 0.35, 0.0), p_rad * 0.92, tc, sid + 9, 0.80)
	# Sharp spire crown tip (exact stj0lt.png Spruce!)
	_add_frond_cluster(sl, Vector3(0.0, 12.1, 0.0), 0.78, Color(0.34, 0.62, 0.40), sid + 21, 1.15)
	_add_frond_cluster(sl, Vector3(0.0, 13.1, 0.0), 0.52, Color(0.38, 0.66, 0.44), sid + 29, 1.25)

	var res := {"wood": sw.commit(), "leaves": sl.commit(), "perches": perches}
	_cache["hytale_pine"] = res
	return res

static func get_hytale_ash_cave_tree() -> Dictionary:
	if _cache.has("hytale_ash_cave"):
		return _cache["hytale_ash_cave"]
	var sw := SurfaceTool.new(); sw.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sl := SurfaceTool.new(); sl.begin(Mesh.PRIMITIVE_TRIANGLES)

	# MAGICAL CAVE-INDICATOR ASH TREE (pale bark + billowy azure-lavender fronds!)
	var bt := Color(0.92, 0.94, 1.0)
	_add_branch(sw, Vector3(0.0, -0.35, 0.0), Vector3(0.10, 2.8, 0.0), 0.54, 0.40, 4, 1, bt, 0.62, 0.92)
	_add_branch(sw, Vector3(0.10, 2.6, 0.0), Vector3(-0.06, 5.6, 0.06), 0.40, 0.26, 4, 1, bt, 0.80, 0.96)
	_add_box(sw, Vector3( 1.05, 3.85,  0.15), Vector3(1.65, 0.48, 0.48), 4, 1, bt, 0.78, 0.96)
	_add_box(sw, Vector3(-1.05, 4.15, -0.15), Vector3(1.65, 0.48, 0.48), 4, 1, bt, 0.78, 0.96)

	var perches: Array[Vector3] = [Vector3(1.25, 4.12, 0.15), Vector3(-1.25, 4.42, -0.15)]
	var poofs := [
		[Vector3( 1.75, 4.95,  0.30), 1.60, Color(0.54, 0.68, 0.98)],
		[Vector3(-1.75, 5.20, -0.30), 1.60, Color(0.56, 0.66, 0.98)],
		[Vector3( 0.25, 5.65,  1.60), 1.55, Color(0.62, 0.72, 1.00)],
		[Vector3(-0.25, 5.75, -1.60), 1.55, Color(0.54, 0.64, 0.96)],
		[Vector3( 0.00, 6.35,  0.00), 1.85, Color(0.64, 0.74, 1.00)],
		[Vector3( 0.85, 7.25, -0.50), 1.45, Color(0.72, 0.80, 1.00)],
		[Vector3(-0.85, 7.35,  0.50), 1.45, Color(0.72, 0.80, 1.00)],
		[Vector3( 0.00, 8.20,  0.00), 1.35, Color(0.78, 0.86, 1.00)],
	]
	for i in range(poofs.size()):
		_add_frond_cluster(sl, poofs[i][0], float(poofs[i][1]), poofs[i][2], i + 181)

	var res := {"wood": sw.commit(), "leaves": sl.commit(), "perches": perches}
	_cache["hytale_ash_cave"] = res
	return res

static func get_hytale_ruin_pillar() -> ArrayMesh:
	if _cache.has("hytale_ruin_pillar"):
		return _cache["hytale_ruin_pillar"]
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_box(st, Vector3(0.0, 0.50, 0.0), Vector3(3.2, 1.0, 3.2), 0, 1, Color(0.96, 0.98, 1.0), 0.60, 0.92)
	_add_box(st, Vector3(0.0, 1.40, 0.0), Vector3(2.6, 0.85, 2.6), 2, 1, Color.WHITE, 0.72, 0.96)
	_add_box(st, Vector3(0.0, 3.80, 0.0), Vector3(1.85, 4.1, 1.85), 2, 1, Color(0.94, 0.96, 0.98), 0.78, 0.98)
	for sx in [-0.92, 0.92]:
		for sz in [-0.92, 0.92]:
			_add_box(st, Vector3(sx, 3.80, sz), Vector3(0.56, 4.1, 0.56), 2, 1, Color.WHITE, 0.82, 1.0)
	_add_box(st, Vector3(0.0, 6.15, 0.0), Vector3(2.75, 0.65, 2.75), 2, 1, Color.WHITE, 0.80, 1.0)
	_add_box(st, Vector3(-0.70, 6.75,  0.65), Vector3(0.95, 0.65, 0.95), 0, 1, Color(0.96, 0.98, 1.0), 0.82, 1.0)
	_add_box(st, Vector3( 0.72, 6.65, -0.55), Vector3(0.85, 0.50, 0.90), 2, 1, Color.WHITE, 0.82, 1.0)
	var m := st.commit()
	_cache["hytale_ruin_pillar"] = m
	return m

static func get_hytale_boulder() -> ArrayMesh:
	if _cache.has("hytale_boulder"):
		return _cache["hytale_boulder"]
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_box(st, Vector3( 0.0,  0.50,  0.0),  Vector3(1.6, 1.0, 1.4), 1, 1, Color.WHITE, 0.58, 0.92)
	_add_box(st, Vector3(-0.65, 0.35,  0.55), Vector3(0.95, 0.72, 0.90), 0, 1, Color.WHITE, 0.55, 0.88)
	_add_box(st, Vector3( 0.55, 0.95, -0.15), Vector3(0.95, 0.85, 0.95), 0, 1, Color.WHITE, 0.72, 0.98)
	var m := st.commit()
	_cache["hytale_boulder"] = m
	return m

static func _build_star_card(tile_col: int, tile_row: int, width: float, height: float, planes := 3, tilt := 0.14) -> ArrayMesh:
	var key := "star_%d_%d_%.2f_%.2f_%d" % [tile_col, tile_row, width, height, planes]
	if _cache.has(key):
		return _cache[key]
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r := _tile_uv(tile_col, tile_row)
	var u0 := r.position.x; var v0 := r.position.y
	var u1 := r.end.x;      var v1 := r.end.y
	var hw := width * 0.5
	var c_bot := Color(1.0, 1.0, 1.0, 0.0)
	var c_top := Color(1.0, 1.0, 1.0, 1.0)

	for i in range(planes):
		var a := (float(i) / float(planes)) * PI
		var rx := Vector3(cos(a) * hw, 0.0, sin(a) * hw)
		var out_v := Vector3(-sin(a), 0.0, cos(a)) * (height * tilt)
		var n := Vector3(-sin(a) * 0.25, 0.96, cos(a) * 0.25).normalized()
		var p0 := -rx
		var p1 :=  rx
		var p2 :=  rx + Vector3(0.0, height, 0.0) + out_v
		var p3 := -rx + Vector3(0.0, height, 0.0) + out_v
		st.set_normal(n)
		st.set_color(c_bot); st.set_uv(Vector2(u0, v1)); st.add_vertex(p0)
		st.set_color(c_bot); st.set_uv(Vector2(u1, v1)); st.add_vertex(p1)
		st.set_color(c_top); st.set_uv(Vector2(u1, v0)); st.add_vertex(p2)
		st.set_color(c_bot); st.set_uv(Vector2(u0, v1)); st.add_vertex(p0)
		st.set_color(c_top); st.set_uv(Vector2(u1, v0)); st.add_vertex(p2)
		st.set_color(c_top); st.set_uv(Vector2(u0, v0)); st.add_vertex(p3)

	var m := st.commit()
	_cache[key] = m
	return m

static func get_hytale_grass_card() -> ArrayMesh:
	return _build_star_card(4, 2, 0.92, 0.68, 3, 0.10)

static func get_hytale_bush_card() -> ArrayMesh:
	if _cache.has("hytale_bush"):
		return _cache["hytale_bush"]
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_leaf_poof(st, Vector3(0.0, 0.58, 0.0), 0.72, 5, 2, Color.WHITE, 201)
	_add_leaf_poof(st, Vector3(0.32, 0.42, 0.20), 0.54, 0, 2, Color(0.95, 1.0, 0.92), 205)
	_add_leaf_poof(st, Vector3(-0.30, 0.42, -0.18), 0.54, 5, 2, Color(0.92, 0.98, 0.90), 209)
	var m := st.commit()
	_cache["hytale_bush"] = m
	return m

static func get_hytale_daisy_card() -> ArrayMesh:
	return _build_star_card(6, 2, 0.82, 0.76, 2, 0.08)

static func get_hytale_lavender_card() -> ArrayMesh:
	return _build_star_card(7, 2, 0.82, 0.88, 2, 0.08)
