class_name ChunkMesher
extends RefCounted

# =========================================================================
# WORLDGEN V2 — FAST DIRECT-ARRAY GREEDY MESHER (ZERO SurfaceTool!)
# - Builds OPAQUE, CUTOUT & FLUID surfaces directly via Packed*Arrays
#   passed straight into ArrayMesh.add_surface_from_arrays()!
# - True 2D Greedy Meshing on all 6 axes for OPAQUE faces, NEVER merging
#   quads whose 4 baked AO corners or Texture2DArray layer differ!
# - Computes tangent vectors (PackedFloat32Array) for PBR/normal-map ready
#   geometry + world-space UVs (coord * 0.5) for seamless 2x2 block tiling!
# - 100% thread-safe: runs on WorkerThreadPool with ZERO SceneTree calls!
# =========================================================================

class SurfaceBuf extends RefCounted:
	var verts: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	var tangents: PackedFloat32Array = PackedFloat32Array()
	var uvs: PackedVector2Array = PackedVector2Array()
	var uv2s: PackedVector2Array = PackedVector2Array()
	var colors: PackedColorArray = PackedColorArray()
	var indices: PackedInt32Array = PackedInt32Array()

	func is_empty() -> bool:
		return verts.is_empty()

	func to_arrays() -> Array:
		var arr: Array = []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = verts
		arr[Mesh.ARRAY_NORMAL] = normals
		arr[Mesh.ARRAY_TANGENT] = tangents
		arr[Mesh.ARRAY_TEX_UV] = uvs
		arr[Mesh.ARRAY_TEX_UV2] = uv2s
		arr[Mesh.ARRAY_COLOR] = colors
		arr[Mesh.ARRAY_INDEX] = indices
		return arr

	func add_quad(
		p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3,
		n: Vector3, tan_v: Vector3,
		uv0: Vector2, uv1: Vector2, uv2: Vector2, uv3: Vector2,
		layer_idx: float, emissive: float,
		a0: float, a1: float, a2: float, a3: float
	) -> void:
		var base: int = verts.size()
		verts.append(p0); verts.append(p1); verts.append(p2); verts.append(p3)
		normals.append(n); normals.append(n); normals.append(n); normals.append(n)
		for _i in range(4):
			tangents.append(tan_v.x); tangents.append(tan_v.y); tangents.append(tan_v.z); tangents.append(1.0)
		uvs.append(uv0); uvs.append(uv1); uvs.append(uv2); uvs.append(uv3)
		var lvec := Vector2(layer_idx, emissive)
		uv2s.append(lvec); uv2s.append(lvec); uv2s.append(lvec); uv2s.append(lvec)
		colors.append(Color(1.0, 1.0, 1.0, a0))
		colors.append(Color(1.0, 1.0, 1.0, a1))
		colors.append(Color(1.0, 1.0, 1.0, a2))
		colors.append(Color(1.0, 1.0, 1.0, a3))

		# Godot 4 front-face is CLOCKWISE from +n => (p1-p0).cross(p2-p0).dot(n) <= 0!
		var flip: bool = (p1 - p0).cross(p2 - p0).dot(n) > 0.0
		var diag_alt: bool = (a0 + a2) < (a1 + a3)
		if not diag_alt:
			if not flip:
				indices.append(base); indices.append(base + 1); indices.append(base + 2)
				indices.append(base); indices.append(base + 2); indices.append(base + 3)
			else:
				indices.append(base); indices.append(base + 2); indices.append(base + 1)
				indices.append(base); indices.append(base + 3); indices.append(base + 2)
		else:
			if not flip:
				indices.append(base + 1); indices.append(base + 2); indices.append(base + 3)
				indices.append(base + 1); indices.append(base + 3); indices.append(base)
			else:
				indices.append(base + 1); indices.append(base + 3); indices.append(base + 2)
				indices.append(base + 1); indices.append(base); indices.append(base + 3)

# Direction table: [face_dir_id, axis_d, axis_u, axis_v, step_sign, normal_vec, tangent_vec]
const DIRS := [
	[0, 1, 0, 2,  1, Vector3( 0,  1,  0), Vector3( 1, 0,  0)], # +Y Top
	[1, 1, 0, 2, -1, Vector3( 0, -1,  0), Vector3( 1, 0,  0)], # -Y Bottom
	[2, 2, 0, 1,  1, Vector3( 0,  0,  1), Vector3( 1, 0,  0)], # +Z South
	[3, 2, 0, 1, -1, Vector3( 0,  0, -1), Vector3(-1, 0,  0)], # -Z North
	[4, 0, 2, 1,  1, Vector3( 1,  0,  0), Vector3( 0, 0, -1)], # +X East
	[5, 0, 2, 1, -1, Vector3(-1,  0,  0), Vector3( 0, 0,  1)], # -X West
]

static func _sample_padded(chunk: ChunkData, neighbors: Dictionary, x: int, y: int, z: int) -> int:
	if x >= 0 and x < 16 and y >= 0 and y < 16 and z >= 0 and z < 16:
		return chunk.get_voxel(x, y, z)
	var ox: int = 0
	var oy: int = 0
	var oz: int = 0
	var lx: int = x
	var ly: int = y
	var lz: int = z
	if lx < 0: ox = -1; lx += 16
	elif lx >= 16: ox = 1; lx -= 16
	if ly < 0: oy = -1; ly += 16
	elif ly >= 16: oy = 1; ly -= 16
	if lz < 0: oz = -1; lz += 16
	elif lz >= 16: oz = 1; lz -= 16
	var nchunk: Variant = neighbors.get(Vector3i(ox, oy, oz), null)
	if nchunk != null:
		return (nchunk as ChunkData).get_voxel(lx, ly, lz)
	return VoxelIds.AIR

static func _vertex_ao_level(s1: bool, s2: bool, corner: bool) -> int:
	if s1 and s2:
		return 0
	return 3 - (int(s1) + int(s2) + int(corner))

static func _ao_to_float(lvl: int) -> float:
	if lvl == 0: return 0.40
	if lvl == 1: return 0.62
	if lvl == 2: return 0.82
	return 1.0

static func build_mesh_data(chunk: ChunkData, neighbors: Dictionary = {}) -> Dictionary:
	# Returns thread-safe dict of surface arrays (convert to ArrayMesh on main thread or worker!)
	var opaque := SurfaceBuf.new()
	var cutout := SurfaceBuf.new()
	var fluid := SurfaceBuf.new()

	if chunk.mode == ChunkData.MODE_UNIFORM_EMPTY:
		return {"opaque": opaque, "cutout": cutout, "fluid": fluid, "quad_count": 0}

	# Build fast 18x18x18 padded voxel grid once for O(1) culling & 4-corner AO!
	var pad := PackedByteArray()
	pad.resize(18 * 18 * 18)
	for py in range(18):
		var y: int = py - 1
		var y_off: int = py * 324
		for pz in range(18):
			var z: int = pz - 1
			var z_off: int = y_off + pz * 18
			for px in range(18):
				pad[z_off + px] = _sample_padded(chunk, neighbors, px - 1, y, z)

	var ox: float = float(chunk.chunk_pos.x * 16)
	var oy: float = float(chunk.chunk_pos.y * 16)
	var oz: float = float(chunk.chunk_pos.z * 16)
	var quad_count: int = 0

	# Mask arrays for 2D Greedy Meshing per 16x16 slice (value = packed key, 0 = empty)
	var mask := PackedInt32Array()
	mask.resize(256)
	var fluid_mask := PackedInt32Array()
	fluid_mask.resize(256)

	for dir_cfg in DIRS:
		var face_id: int = int(dir_cfg[0])
		var ad: int = int(dir_cfg[1])
		var au: int = int(dir_cfg[2])
		var av: int = int(dir_cfg[3])
		var sgn: int = int(dir_cfg[4])
		var nvec: Vector3 = dir_cfg[5]
		var tvec: Vector3 = dir_cfg[6]

		var pos_i := [0, 0, 0]
		var npos_i := [0, 0, 0]

		for d in range(16):
			mask.fill(0)
			fluid_mask.fill(0)
			var has_fluid_slice := false
			# 1) Populate 16x16 slice masks for OPAQUE & FLUID greedy merging; emit CUTOUT immediately
			for v in range(16):
				for u in range(16):
					pos_i[ad] = d; pos_i[au] = u; pos_i[av] = v
					var px: int = pos_i[0] + 1
					var py: int = pos_i[1] + 1
					var pz: int = pos_i[2] + 1
					var vid: int = pad[py * 324 + pz * 18 + px]
					if vid == VoxelIds.AIR:
						continue
					var rpass: int = VoxelIds.get_pass(vid)

					npos_i[ad] = d + sgn; npos_i[au] = u; npos_i[av] = v
					var nvid: int = pad[(npos_i[1] + 1) * 324 + (npos_i[2] + 1) * 18 + (npos_i[0] + 1)]
					var npass: int = VoxelIds.get_pass(nvid)

					# Face culling rules per render pass
					if rpass == VoxelIds.PASS_OPAQUE:
						if npass == VoxelIds.PASS_OPAQUE:
							continue
					elif rpass == VoxelIds.PASS_CUTOUT:
						if nvid == vid or npass == VoxelIds.PASS_OPAQUE:
							continue
					elif rpass == VoxelIds.PASS_FLUID:
						# Skip internal fluid faces, opaque contacts, and wasteful -Y bottom fluid faces!
						if face_id == 1 or nvid == vid or npass == VoxelIds.PASS_OPAQUE:
							continue
					else:
						continue

					# Compute 4-corner smooth per-vertex voxel AO on the neighbor plane!
					var ao0: int = 3; var ao1: int = 3; var ao2: int = 3; var ao3: int = 3
					if rpass != VoxelIds.PASS_FLUID:
						ao0 = _sample_corner_ao(pad, npos_i, au, av, -1, -1)
						ao1 = _sample_corner_ao(pad, npos_i, au, av,  1, -1)
						ao2 = _sample_corner_ao(pad, npos_i, au, av,  1,  1)
						ao3 = _sample_corner_ao(pad, npos_i, au, av, -1,  1)

					var layer: int = VoxelIds.get_face_layer(vid, face_id)
					var em: int = 1 if VoxelIds.is_emissive(vid) else 0

					if rpass == VoxelIds.PASS_OPAQUE:
						# Pack (1 + layer, em, ao0..ao3) -> Greedy Meshing NEVER merges mismatched AO or material!
						var key: int = ((layer + 1) << 9) | (em << 8) | (ao0 << 6) | (ao1 << 4) | (ao2 << 2) | ao3
						mask[v * 16 + u] = key
					elif rpass == VoxelIds.PASS_CUTOUT:
						_emit_slice_quad(cutout, ad, au, av, d, sgn, u, v, 1, 1, ox, oy, oz, nvec, tvec, float(layer), float(em), _ao_to_float(ao0), _ao_to_float(ao1), _ao_to_float(ao2), _ao_to_float(ao3), 0.0)
						quad_count += 1
					else:
						fluid_mask[v * 16 + u] = ((layer + 1) << 1) | em
						has_fluid_slice = true

			# 2) TRUE 2D GREEDY MESHING OVER OPAQUE SLICE MASK!
			for v in range(16):
				var u: int = 0
				while u < 16:
					var key: int = mask[v * 16 + u]
					if key == 0:
						u += 1
						continue
					# Expand width w along +u while identical key
					var w: int = 1
					while (u + w) < 16 and mask[v * 16 + (u + w)] == key:
						w += 1
					# Expand height h along +v while entire row of width w matches key
					var h: int = 1
					var done: bool = false
					while (v + h) < 16 and not done:
						var row_off: int = (v + h) * 16
						for k in range(w):
							if mask[row_off + u + k] != key:
								done = true
								break
						if not done:
							h += 1
					# Clear consumed cells from mask
					for hv in range(h):
						var row_off: int = (v + hv) * 16
						for ku in range(w):
							mask[row_off + u + ku] = 0

					var layer: float = float((key >> 9) - 1)
					var em: float = float((key >> 8) & 1)
					var a0: float = _ao_to_float((key >> 6) & 3)
					var a1: float = _ao_to_float((key >> 4) & 3)
					var a2: float = _ao_to_float((key >> 2) & 3)
					var a3: float = _ao_to_float(key & 3)
					_emit_slice_quad(opaque, ad, au, av, d, sgn, u, v, w, h, ox, oy, oz, nvec, tvec, layer, em, a0, a1, a2, a3, 0.0)
					quad_count += 1
					u += w

			# 3) TRUE 2D GREEDY MESHING OVER FLUID SLICE MASK (256 water/lava quads -> 1 quad!)
			if has_fluid_slice:
				var drop_y: float = 0.14 if face_id == 0 else 0.0
				for v in range(16):
					var u: int = 0
					while u < 16:
						var fkey: int = fluid_mask[v * 16 + u]
						if fkey == 0:
							u += 1
							continue
						var w: int = 1
						while (u + w) < 16 and fluid_mask[v * 16 + (u + w)] == fkey:
							w += 1
						var h: int = 1
						var done_f: bool = false
						while (v + h) < 16 and not done_f:
							var row_off: int = (v + h) * 16
							for k in range(w):
								if fluid_mask[row_off + u + k] != fkey:
									done_f = true
									break
							if not done_f:
								h += 1
						for hv in range(h):
							var row_off: int = (v + hv) * 16
							for ku in range(w):
								fluid_mask[row_off + u + ku] = 0
						var flayer: float = float((fkey >> 1) - 1)
						var fem: float = float(fkey & 1)
						_emit_slice_quad(fluid, ad, au, av, d, sgn, u, v, w, h, ox, oy, oz, nvec, tvec, flayer, fem, 1.0, 1.0, 1.0, 1.0, drop_y)
						quad_count += 1
						u += w

	return {"opaque": opaque, "cutout": cutout, "fluid": fluid, "quad_count": quad_count}

static func _sample_corner_ao(pad: PackedByteArray, npos: Array, au: int, av: int, su: int, sv: int) -> int:
	var c1 := [npos[0], npos[1], npos[2]]; c1[au] += su
	var c2 := [npos[0], npos[1], npos[2]]; c2[av] += sv
	var cc := [npos[0], npos[1], npos[2]]; cc[au] += su; cc[av] += sv
	var b1: bool = VoxelIds.is_opaque(pad[(c1[1] + 1) * 324 + (c1[2] + 1) * 18 + (c1[0] + 1)])
	var b2: bool = VoxelIds.is_opaque(pad[(c2[1] + 1) * 324 + (c2[2] + 1) * 18 + (c2[0] + 1)])
	var bc: bool = VoxelIds.is_opaque(pad[(cc[1] + 1) * 324 + (cc[2] + 1) * 18 + (cc[0] + 1)])
	return _vertex_ao_level(b1, b2, bc)

static func _emit_slice_quad(
	buf: SurfaceBuf,
	ad: int, au: int, av: int,
	d: int, sgn: int, u: int, v: int, w: int, h: int,
	ox: float, oy: float, oz: float,
	nvec: Vector3, tvec: Vector3,
	layer: float, em: float,
	a0: float, a1: float, a2: float, a3: float,
	fluid_drop_y: float
) -> void:
	var d_plane: float = float(d + (1 if sgn > 0 else 0)) - fluid_drop_y
	var p0_a := [0.0, 0.0, 0.0]; p0_a[ad] = d_plane; p0_a[au] = float(u);     p0_a[av] = float(v)
	var p1_a := [0.0, 0.0, 0.0]; p1_a[ad] = d_plane; p1_a[au] = float(u + w); p1_a[av] = float(v)
	var p2_a := [0.0, 0.0, 0.0]; p2_a[ad] = d_plane; p2_a[au] = float(u + w); p2_a[av] = float(v + h)
	var p3_a := [0.0, 0.0, 0.0]; p3_a[ad] = d_plane; p3_a[au] = float(u);     p3_a[av] = float(v + h)

	var p0 := Vector3(p0_a[0], p0_a[1], p0_a[2])
	var p1 := Vector3(p1_a[0], p1_a[1], p1_a[2])
	var p2 := Vector3(p2_a[0], p2_a[1], p2_a[2])
	var p3 := Vector3(p3_a[0], p3_a[1], p3_a[2])

	# Seamless world-space UV * 0.5 (2x2 blocks = 64x64 illustrated Hytale layer!)
	# For vertical side faces (av == 1 = Y axis), flip V so top of block maps to top of texture!
	var w_off := [ox, oy, oz]
	var wu0: float = (w_off[au] + float(u)) * 0.5
	var wu1: float = (w_off[au] + float(u + w)) * 0.5
	var wv0: float = (w_off[av] + float(v)) * 0.5
	var wv1: float = (w_off[av] + float(v + h)) * 0.5
	if av == 1:
		# Invert V on vertical walls so hanging grass top edge stays at top of each block!
		wv0 = -wv0
		wv1 = -wv1

	buf.add_quad(
		p0, p1, p2, p3, nvec, tvec,
		Vector2(wu0, wv0), Vector2(wu1, wv0), Vector2(wu1, wv1), Vector2(wu0, wv1),
		layer, em, a0, a1, a2, a3
	)

static func commit_array_mesh(mesh_data: Dictionary, mat_opaque: Material, mat_cutout: Material, mat_fluid: Material) -> ArrayMesh:
	var am := ArrayMesh.new()
	var op: SurfaceBuf = mesh_data["opaque"]
	var cu: SurfaceBuf = mesh_data["cutout"]
	var fl: SurfaceBuf = mesh_data["fluid"]
	if not op.is_empty():
		var idx: int = am.get_surface_count()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, op.to_arrays())
		am.surface_set_material(idx, mat_opaque)
	if not cu.is_empty():
		var idx: int = am.get_surface_count()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, cu.to_arrays())
		am.surface_set_material(idx, mat_cutout)
	if not fl.is_empty():
		var idx: int = am.get_surface_count()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, fl.to_arrays())
		am.surface_set_material(idx, mat_fluid)
	return am
