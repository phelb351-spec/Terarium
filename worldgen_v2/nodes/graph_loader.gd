class_name GraphLoader
extends RefCounted

# =========================================================================
# WORLDGEN V2 — JSON DENSITY NODE GRAPH COMPILER
# Loads editable HytaleGenerator-style JSON node trees from disk and compiles
# them into strongly typed DensityNode graphs without code rewrites.
# =========================================================================

static func load_graph(json_path: String, world_seed: int) -> DensityNode:
	var text: String = FileAccess.get_file_as_string(json_path)
	if text.is_empty():
		push_error("GraphLoader: failed to read " + json_path)
		return DensitySources.ConstantNode.new(0.0)
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("GraphLoader: invalid JSON root in " + json_path)
		return DensitySources.ConstantNode.new(0.0)
	return compile_node(parsed as Dictionary, world_seed)

static func compile_node(cfg: Dictionary, world_seed: int) -> DensityNode:
	var t: String = str(cfg.get("type", "Constant"))
	var node: DensityNode

	match t:
		"Constant":
			node = DensitySources.ConstantNode.new(float(cfg.get("value", 0.0)))
		"CoordY":
			node = DensitySources.CoordYNode.new(float(cfg.get("scale", 1.0)), float(cfg.get("offset", 0.0)))
		"CoordGradient":
			node = DensitySources.CoordGradientNode.new(
				float(cfg.get("from_y", 96.0)),
				float(cfg.get("to_y", 24.0)),
				float(cfg.get("from_val", -1.0)),
				float(cfg.get("to_val", 1.0))
			)
		"Noise2D":
			node = DensitySources.Noise2DNode.new(
				world_seed,
				int(cfg.get("seed_salt", 101)),
				float(cfg.get("freq", 0.01)),
				int(cfg.get("octaves", 3)),
				bool(cfg.get("ridged", false)),
				float(cfg.get("scale", 1.0))
			)
		"Noise3D":
			node = DensitySources.Noise3DNode.new(
				world_seed,
				int(cfg.get("seed_salt", 201)),
				float(cfg.get("freq", 0.015)),
				int(cfg.get("octaves", 3)),
				float(cfg.get("y_scale", 1.0)),
				float(cfg.get("scale", 1.0))
			)
		"Cellular2D":
			node = DensitySources.CellularNode.new(
				world_seed,
				int(cfg.get("seed_salt", 301)),
				float(cfg.get("freq", 0.015)),
				false,
				bool(cfg.get("return_distance", true)),
				1.0
			)
		"Cellular3D":
			node = DensitySources.CellularNode.new(
				world_seed,
				int(cfg.get("seed_salt", 302)),
				float(cfg.get("freq", 0.02)),
				true,
				bool(cfg.get("return_distance", true)),
				float(cfg.get("y_scale", 1.0))
			)
		"Add":
			var arr: Array[DensityNode] = []
			for c in (cfg.get("inputs", []) as Array):
				arr.append(compile_node(c as Dictionary, world_seed))
			node = DensityMath.AddNode.new(arr)
		"Mul":
			var arr: Array[DensityNode] = []
			for c in (cfg.get("inputs", []) as Array):
				arr.append(compile_node(c as Dictionary, world_seed))
			node = DensityMath.MulNode.new(arr)
		"Min":
			node = DensityMath.MinNode.new(
				compile_node(cfg["a"] as Dictionary, world_seed),
				compile_node(cfg["b"] as Dictionary, world_seed)
			)
		"Max":
			node = DensityMath.MaxNode.new(
				compile_node(cfg["a"] as Dictionary, world_seed),
				compile_node(cfg["b"] as Dictionary, world_seed)
			)
		"SmoothMin":
			node = DensityMath.SmoothMinNode.new(
				compile_node(cfg["a"] as Dictionary, world_seed),
				compile_node(cfg["b"] as Dictionary, world_seed),
				float(cfg.get("k", 0.25))
			)
		"SmoothMax":
			node = DensityMath.SmoothMaxNode.new(
				compile_node(cfg["a"] as Dictionary, world_seed),
				compile_node(cfg["b"] as Dictionary, world_seed),
				float(cfg.get("k", 0.25))
			)
		"Abs":
			node = DensityMath.AbsNode.new(compile_node(cfg["input"] as Dictionary, world_seed))
		"Invert":
			node = DensityMath.InvertNode.new(compile_node(cfg["input"] as Dictionary, world_seed))
		"Clamp":
			node = DensityMath.ClampNode.new(
				compile_node(cfg["input"] as Dictionary, world_seed),
				float(cfg.get("min", -1.0)),
				float(cfg.get("max", 1.0))
			)
		"CurveRemap":
			node = DensityMath.CurveRemapNode.new(
				compile_node(cfg["input"] as Dictionary, world_seed),
				cfg.get("points", []) as Array
			)
		"DomainWarp":
			node = DensityWarp.new(
				compile_node(cfg["source"] as Dictionary, world_seed),
				world_seed,
				int(cfg.get("seed_salt", 501)),
				float(cfg.get("freq", 0.012)),
				float(cfg.get("strength", 14.0)),
				bool(cfg.get("warp_y", false))
			)
		_:
			push_warning("GraphLoader: unknown node type " + t)
			node = DensitySources.ConstantNode.new(0.0)

	node.node_id = str(cfg.get("id", ""))
	return node
