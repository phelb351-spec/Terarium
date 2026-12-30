class_name WorldGenContext
extends RefCounted

# =========================================================================
# WORLDGEN V2 — THREAD-SAFE READ-ONLY GENERATION CONTEXT
# Shared across WorkerThreadPool jobs (ZERO SceneTree / Node references!).
# Holds compiled density graph, climate sampler, biome blender & region cache.
# =========================================================================

const SEA_LEVEL := 32

var world_seed: int = WorldSeed.DEFAULT_SEED
var terrain_graph: DensityNode
var climate: ClimateSampler
var biome_blender: BiomeBlender
var _column_mutex: Mutex = Mutex.new()
var _column_cache: Dictionary = {}
var _region_mutex: Mutex = Mutex.new()
var _region_anchors: Dictionary = {}

func _init(seed_val: int = WorldSeed.DEFAULT_SEED, graph_path: String = "res://worldgen_v2/data/graphs/surface_base.json") -> void:
	VoxelIds.ensure_init()
	world_seed = seed_val
	climate = ClimateSampler.new(seed_val)
	biome_blender = BiomeBlender.new(climate, seed_val)
	terrain_graph = GraphLoader.load_graph(graph_path, seed_val)

func get_or_build_column(cx: int, cz: int) -> ColumnCache:
	var key := Vector2i(cx, cz)
	_column_mutex.lock()
	if _column_cache.has(key):
		var cached: ColumnCache = _column_cache[key]
		_column_mutex.unlock()
		return cached
	_column_mutex.unlock()

	var col := biome_blender.build_column_cache(cx, cz)

	_column_mutex.lock()
	if _column_cache.size() > 1024:
		_column_cache.clear()
	_column_cache[key] = col
	_column_mutex.unlock()
	return col

func get_or_build_region_anchors(rx: int, rz: int) -> Array[StructureAnchor]:
	var key := Vector2i(rx, rz)
	_region_mutex.lock()
	if _region_anchors.has(key):
		var cached: Array[StructureAnchor] = _region_anchors[key]
		_region_mutex.unlock()
		return cached
	_region_mutex.unlock()

	var anchors := Stage4Structures.plan_region_anchors(self, rx, rz)

	_region_mutex.lock()
	if _region_anchors.size() > 128:
		_region_anchors.clear()
	_region_anchors[key] = anchors
	_region_mutex.unlock()
	return anchors

func clear_caches() -> void:
	_column_mutex.lock()
	_column_cache.clear()
	_column_mutex.unlock()
	_region_mutex.lock()
	_region_anchors.clear()
	_region_mutex.unlock()
