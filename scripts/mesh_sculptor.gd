class_name MeshSculptor
extends RefCounted

# =========================================================================
# ORGANIC 3D MESH SCULPTOR (ZERO Minecraft/Roblox BoxMesh bricks!)
# Sweeps smooth organic cross-sections along 3D curves to sculpt anatomical
# skulls, tapered crocodile bodies, serpentine tails, curved dragon horns,
# muscular limbs, tapered claws, draped cloaks, curved hats & teardrop slimes!
# =========================================================================

static func loft_tube(
	spine: Array[Vector3],
	rx_list: Array[float],
	ry_list: Array[float],
	segs := 12,
	dorsal_ridge := 0.0,
	flatten_bottom := 0.0
) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var count := spine.size()
	if count < 2:
		return ArrayMesh.new()

	var rings: Array = []
	var prev_up := Vector3.UP

	for i in range(count):
		var p: Vector3 = spine[i]
		var tangent: Vector3
		if i == 0:
			tangent = (spine[1] - spine[0]).normalized()
		elif i == count - 1:
			tangent = (spine[i] - spine[i - 1]).normalized()
		else:
			tangent = (spine[i + 1] - spine[i - 1]).normalized()
		if tangent.length() < 0.001:
			tangent = Vector3.FORWARD

		var right := tangent.cross(prev_up)
		if right.length() < 0.001:
			right = tangent.cross(Vector3.RIGHT)
		right = right.normalized()
		var up := right.cross(tangent).normalized()
		prev_up = up

		var rx: float = rx_list[i]
		var ry: float = ry_list[i]
		var ring := PackedVector3Array()
		for s in range(segs):
			var ang := float(s) / float(segs) * TAU
			var ca := cos(ang)
			var sa := sin(ang)
			var lx := ca * rx
			var ly := sa * ry
			if flatten_bottom > 0.0 and sa < 0.0:
				ly *= (1.0 - flatten_bottom * 0.48)
			if dorsal_ridge > 0.0 and sa > 0.55:
				# Sculpted anatomical spine ridge along the top!
				ly += pow((sa - 0.55) / 0.45, 2.0) * dorsal_ridge * ry
			ring.append(p + right * lx + up * ly)
		rings.append(ring)

	# Stitch rings cleanly with UV coordinates
	for i in range(count - 1):
		var r0: PackedVector3Array = rings[i]
		var r1: PackedVector3Array = rings[i + 1]
		var v0 := float(i) / float(count - 1)
		var v1 := float(i + 1) / float(count - 1)
		for s in range(segs):
			var ns := (s + 1) % segs
			var u0 := float(s) / float(segs)
			var u1 := float(s + 1) / float(segs)
			var a := r0[s]
			var b := r0[ns]
			var c := r1[ns]
			var d := r1[s]
			st.set_uv(Vector2(u0, v0)); st.add_vertex(a)
			st.set_uv(Vector2(u1, v0)); st.add_vertex(b)
			st.set_uv(Vector2(u1, v1)); st.add_vertex(c)

			st.set_uv(Vector2(u0, v0)); st.add_vertex(a)
			st.set_uv(Vector2(u1, v1)); st.add_vertex(c)
			st.set_uv(Vector2(u0, v1)); st.add_vertex(d)

	# Closed organic caps at both ends
	var first_r: PackedVector3Array = rings[0]
	var last_r: PackedVector3Array = rings[count - 1]
	for s in range(segs):
		var ns := (s + 1) % segs
		st.set_uv(Vector2(0.5, 0.0)); st.add_vertex(spine[0])
		st.set_uv(Vector2(0.5, 0.0)); st.add_vertex(first_r[ns])
		st.set_uv(Vector2(0.5, 0.0)); st.add_vertex(first_r[s])

		st.set_uv(Vector2(0.5, 1.0)); st.add_vertex(spine[count - 1])
		st.set_uv(Vector2(0.5, 1.0)); st.add_vertex(last_r[s])
		st.set_uv(Vector2(0.5, 1.0)); st.add_vertex(last_r[ns])

	st.generate_normals()
	return st.commit()

static func build_curved_horn(length: float, base_r: float, bend_y: float, bend_x := 0.0, segs := 8) -> ArrayMesh:
	var spine: Array[Vector3] = []
	var rxs: Array[float] = []
	var rys: Array[float] = []
	var steps := 8
	for i in range(steps + 1):
		var t := float(i) / float(steps)
		var p := Vector3(bend_x * t * t, bend_y * pow(t, 1.6), length * t)
		var r := maxf(base_r * pow(1.0 - t, 1.15), 0.012)
		spine.append(p)
		rxs.append(r)
		rys.append(r * 1.08)
	return loft_tube(spine, rxs, rys, segs)

static func build_curved_fang(height: float, radius: float) -> ArrayMesh:
	var spine: Array[Vector3] = []
	var rxs: Array[float] = []
	var rys: Array[float] = []
	for i in range(6):
		var t := float(i) / 5.0
		spine.append(Vector3(0.0, -height * t, -radius * 0.65 * t * t))
		var r := maxf(radius * (1.0 - t * 0.92), 0.008)
		rxs.append(r)
		rys.append(r)
	return loft_tube(spine, rxs, rys, 6)

static func build_draped_cloak(top_r: float, bot_r: float, height: float, segs := 18) -> ArrayMesh:
	# Organic pleated wizard/scarecrow cloak with flowing wavy hem folds (Print 25!)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := 7
	var v_rings: Array = []
	for r in range(rings + 1):
		var t := float(r) / float(rings) # 0=bottom hem, 1=collar
		var y := t * height
		var base_rad := lerpf(bot_r, top_r, pow(t, 0.85))
		var pts := PackedVector3Array()
		for s in range(segs):
			var ang := float(s) / float(segs) * TAU
			var fold := (1.0 - t) * (0.14 * sin(ang * 5.0) + 0.08 * cos(ang * 3.0 + 1.0))
			var hem_wave := (1.0 - t) * 0.10 * sin(ang * 4.0)
			var rr := base_rad + fold
			pts.append(Vector3(cos(ang) * rr, y + hem_wave, sin(ang) * rr))
		v_rings.append(pts)

	for r in range(rings):
		var b: PackedVector3Array = v_rings[r]
		var top: PackedVector3Array = v_rings[r + 1]
		var v0 := float(r) / float(rings)
		var v1 := float(r + 1) / float(rings)
		for s in range(segs):
			var ns := (s + 1) % segs
			var u0 := float(s) / float(segs)
			var u1 := float(s + 1) / float(segs)
			st.set_uv(Vector2(u0, v0)); st.add_vertex(b[s])
			st.set_uv(Vector2(u1, v0)); st.add_vertex(b[ns])
			st.set_uv(Vector2(u1, v1)); st.add_vertex(top[ns])
			st.set_uv(Vector2(u0, v0)); st.add_vertex(b[s])
			st.set_uv(Vector2(u1, v1)); st.add_vertex(top[ns])
			st.set_uv(Vector2(u0, v1)); st.add_vertex(top[s])

	st.generate_normals()
	return st.commit()

static func build_witch_hat(brim_r: float, crown_h: float, segs := 16) -> ArrayMesh:
	# Organic sculpted wide-brimmed drooping straw hat (Print 25!)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Wavy drooping brim
	var inner_r := brim_r * 0.48
	for s in range(segs):
		var a0 := float(s) / float(segs) * TAU
		var a1 := float(s + 1) / float(segs) * TAU
		var w0 := -0.14 + 0.11 * sin(a0 * 2.0 + 0.6) + 0.05 * cos(a0 * 3.0)
		var w1 := -0.14 + 0.11 * sin(a1 * 2.0 + 0.6) + 0.05 * cos(a1 * 3.0)
		var i0 := Vector3(cos(a0) * inner_r, 0.02, sin(a0) * inner_r)
		var i1 := Vector3(cos(a1) * inner_r, 0.02, sin(a1) * inner_r)
		var o0 := Vector3(cos(a0) * brim_r, w0, sin(a0) * brim_r)
		var o1 := Vector3(cos(a1) * brim_r, w1, sin(a1) * brim_r)
		# Top & bottom of brim
		for v in [i0, o0, o1, i0, o1, i1, i0, o1, o0, i0, i1, o1]:
			st.set_uv(Vector2(0.5, 0.2)); st.add_vertex(v)

	# Curved drooping pointed cone crown
	var spine: Array[Vector3] = [
		Vector3(0.0, 0.0, 0.0),
		Vector3(0.04, crown_h * 0.30, -0.02),
		Vector3(0.14, crown_h * 0.62, -0.08),
		Vector3(0.32, crown_h * 0.88, -0.18),
		Vector3(0.52, crown_h * 0.96, -0.26),
	]
	var rxs: Array[float] = [inner_r * 1.02, inner_r * 0.78, inner_r * 0.48, inner_r * 0.22, 0.03]
	var rys: Array[float] = [inner_r * 1.02, inner_r * 0.78, inner_r * 0.48, inner_r * 0.22, 0.03]
	var crown_mesh := loft_tube(spine, rxs, rys, 12)
	st.append_from(crown_mesh, 0, Transform3D.IDENTITY)
	st.generate_normals()
	return st.commit()

static func build_organic_slime(radius: float) -> ArrayMesh:
	# Smooth high-subdivision Terraria gelatinous teardrop dome with squishy flared skirt!
	var sph := SphereMesh.new()
	sph.radius = 1.0
	sph.height = 2.0
	sph.radial_segments = 20
	sph.rings = 14
	var base_arr := ArrayMesh.new()
	base_arr.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, sph.get_mesh_arrays())
	var mdt := MeshDataTool.new()
	mdt.create_from_surface(base_arr, 0)
	for i in range(mdt.get_vertex_count()):
		var v := mdt.get_vertex(i)
		var y_norm := (v.y + 1.0) * 0.5 # 0=bottom, 1=top
		# Classic droplet silhouette: wide flat bottom skirt -> plump middle -> softly tapered crown
		var skirt := 1.18 - 0.38 * pow(y_norm, 1.3)
		var out_y := pow(y_norm, 0.88) * 1.38 * radius
		if y_norm < 0.12:
			out_y *= 0.45 # Flat resting base
		var ripple := 1.0 + 0.035 * sin(atan2(v.z, v.x) * 4.0) * (1.0 - y_norm)
		mdt.set_vertex(i, Vector3(v.x * radius * skirt * ripple, out_y, v.z * radius * skirt * ripple))
	var arr := ArrayMesh.new()
	mdt.commit_to_surface(arr)
	var st := SurfaceTool.new()
	st.create_from(arr, 0)
	st.generate_normals()
	return st.commit()
