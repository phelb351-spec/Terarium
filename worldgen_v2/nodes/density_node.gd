class_name DensityNode
extends RefCounted

# =========================================================================
# WORLDGEN V2 — BASE 3D SCALAR DENSITY NODE (HytaleGenerator-inspired)
# Evaluates (x, y, z) -> float (> 0.0 = solid terrain, <= 0.0 = air).
# Supports batch `sample_grid()` for 5x5x5 -> 16x16x16 trilinear upsampling!
# =========================================================================

var node_id: String = ""

func sample(_x: float, _y: float, _z: float) -> float:
	return 0.0

func sample_grid(ox: float, oy: float, oz: float, nx: int, ny: int, nz: int, stride: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(nx * ny * nz)
	var idx: int = 0
	for iy in range(ny):
		var wy: float = oy + float(iy) * stride
		for iz in range(nz):
			var wz: float = oz + float(iz) * stride
			for ix in range(nx):
				var wx: float = ox + float(ix) * stride
				out[idx] = sample(wx, wy, wz)
				idx += 1
	return out
