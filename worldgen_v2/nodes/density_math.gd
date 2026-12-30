class_name DensityMath
extends RefCounted

# =========================================================================
# WORLDGEN V2 — MATH, SMOOTHING, SPLINE & CONTROL DENSITY NODES
# Add, Mul, Min, Max, Abs, Clamp, Invert, SmoothMin, SmoothMax, CurveRemap
# =========================================================================

class AddNode extends DensityNode:
	var inputs: Array[DensityNode] = []
	func _init(nodes: Array[DensityNode]) -> void:
		inputs = nodes
	func sample(x: float, y: float, z: float) -> float:
		var s: float = 0.0
		for n in inputs:
			s += n.sample(x, y, z)
		return s

class MulNode extends DensityNode:
	var inputs: Array[DensityNode] = []
	func _init(nodes: Array[DensityNode]) -> void:
		inputs = nodes
	func sample(x: float, y: float, z: float) -> float:
		var p: float = 1.0
		for n in inputs:
			p *= n.sample(x, y, z)
		return p

class MinNode extends DensityNode:
	var a: DensityNode
	var b: DensityNode
	func _init(na: DensityNode, nb: DensityNode) -> void:
		a = na; b = nb
	func sample(x: float, y: float, z: float) -> float:
		return minf(a.sample(x, y, z), b.sample(x, y, z))

class MaxNode extends DensityNode:
	var a: DensityNode
	var b: DensityNode
	func _init(na: DensityNode, nb: DensityNode) -> void:
		a = na; b = nb
	func sample(x: float, y: float, z: float) -> float:
		return maxf(a.sample(x, y, z), b.sample(x, y, z))

class AbsNode extends DensityNode:
	var src: DensityNode
	func _init(n: DensityNode) -> void:
		src = n
	func sample(x: float, y: float, z: float) -> float:
		return absf(src.sample(x, y, z))

class InvertNode extends DensityNode:
	var src: DensityNode
	func _init(n: DensityNode) -> void:
		src = n
	func sample(x: float, y: float, z: float) -> float:
		return -src.sample(x, y, z)

class ClampNode extends DensityNode:
	var src: DensityNode
	var lo: float = -1.0
	var hi: float = 1.0
	func _init(n: DensityNode, min_v: float, max_v: float) -> void:
		src = n; lo = min_v; hi = max_v
	func sample(x: float, y: float, z: float) -> float:
		return clampf(src.sample(x, y, z), lo, hi)

class SmoothMinNode extends DensityNode:
	var a: DensityNode
	var b: DensityNode
	var k: float = 0.25
	func _init(na: DensityNode, nb: DensityNode, smoothness: float = 0.25) -> void:
		a = na; b = nb; k = maxf(smoothness, 0.001)
	func sample(x: float, y: float, z: float) -> float:
		var va: float = a.sample(x, y, z)
		var vb: float = b.sample(x, y, z)
		var h: float = clampf(0.5 + 0.5 * (vb - va) / k, 0.0, 1.0)
		return lerpf(vb, va, h) - k * h * (1.0 - h)

class SmoothMaxNode extends DensityNode:
	var a: DensityNode
	var b: DensityNode
	var k: float = 0.25
	func _init(na: DensityNode, nb: DensityNode, smoothness: float = 0.25) -> void:
		a = na; b = nb; k = maxf(smoothness, 0.001)
	func sample(x: float, y: float, z: float) -> float:
		var va: float = a.sample(x, y, z)
		var vb: float = b.sample(x, y, z)
		var h: float = clampf(0.5 - 0.5 * (vb - va) / k, 0.0, 1.0)
		return lerpf(vb, va, h) + k * h * (1.0 - h)

class CurveRemapNode extends DensityNode:
	var src: DensityNode
	var xs: PackedFloat32Array = PackedFloat32Array()
	var ys: PackedFloat32Array = PackedFloat32Array()
	func _init(n: DensityNode, points: Array) -> void:
		src = n
		for pt in points:
			var arr: Array = pt
			xs.append(float(arr[0]))
			ys.append(float(arr[1]))
	func sample(x: float, y: float, z: float) -> float:
		var v: float = src.sample(x, y, z)
		var count: int = xs.size()
		if count == 0:
			return v
		if v <= xs[0]:
			return ys[0]
		if v >= xs[count - 1]:
			return ys[count - 1]
		for i in range(count - 1):
			if v <= xs[i + 1]:
				var span: float = xs[i + 1] - xs[i]
				var t: float = (v - xs[i]) / maxf(span, 0.0001)
				# Smooth Hermite interpolation for organic plateaus & cliffs
				t = t * t * (3.0 - 2.0 * t)
				return lerpf(ys[i], ys[i + 1], t)
		return ys[count - 1]
