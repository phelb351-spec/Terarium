class_name ChunkScheduler
extends RefCounted

# =========================================================================
# WORLDGEN V2 — WORKER THREAD POOL SCHEDULER + CAMERA-PRIORITY QUEUE
# Runs Stages 0..4 + Greedy Meshing 100% off the main thread!
# Prioritizes chunks by (distance - camera_dot_bonus) so terrain directly
# ahead of the camera always streams first with zero main-thread stutter.
# =========================================================================

var ctx: WorldGenContext
var _caves: Stage1Caves
var _layers: Stage2Layers
var _mutex: Mutex = Mutex.new()
var _in_flight: Dictionary = {}
var _task_ids: Array[int] = []
var _shutting_down: bool = false
var _completed: Array[Dictionary] = []
var _chunk_store: Dictionary = {}

func _init(gen_ctx: WorldGenContext) -> void:
	ctx = gen_ctx
	_caves = Stage1Caves.new(gen_ctx.world_seed)
	_layers = Stage2Layers.new(gen_ctx.world_seed)

func shutdown() -> void:
	_mutex.lock()
	_shutting_down = true
	var ids := _task_ids.duplicate()
	_task_ids.clear()
	_mutex.unlock()
	for tid in ids:
		WorkerThreadPool.wait_for_task_completion(tid)

func reset_context(new_ctx: WorldGenContext) -> void:
	shutdown()
	_mutex.lock()
	_shutting_down = false
	ctx = new_ctx
	_caves = Stage1Caves.new(new_ctx.world_seed)
	_layers = Stage2Layers.new(new_ctx.world_seed)
	_in_flight.clear()
	_completed.clear()
	_chunk_store.clear()
	_mutex.unlock()

func is_queued_or_loaded(cpos: Vector3i) -> bool:
	_mutex.lock()
	var res: bool = _in_flight.has(cpos) or _chunk_store.has(cpos)
	_mutex.unlock()
	return res

func get_chunk_data(cpos: Vector3i) -> ChunkData:
	_mutex.lock()
	var cd: Variant = _chunk_store.get(cpos, null)
	_mutex.unlock()
	return cd as ChunkData

func remove_chunk_data(cpos: Vector3i) -> void:
	_mutex.lock()
	_chunk_store.erase(cpos)
	_in_flight.erase(cpos)
	_mutex.unlock()

func generate_chunk_sync(cpos: Vector3i) -> Dictionary:
	var cd := _run_pipeline(cpos)
	_mutex.lock()
	_chunk_store[cpos] = cd
	var neighbors := _collect_neighbors_locked(cpos)
	_mutex.unlock()
	var mesh_data := ChunkMesher.build_mesh_data(cd, neighbors)
	return {"cpos": cpos, "chunk": cd, "mesh_data": mesh_data}

func submit_async(cpos: Vector3i) -> void:
	_mutex.lock()
	if _shutting_down or _in_flight.has(cpos) or _chunk_store.has(cpos):
		_mutex.unlock()
		return
	_in_flight[cpos] = true
	var tid: int = WorkerThreadPool.add_task(func() -> void:
		if _shutting_down:
			return
		var cd := _run_pipeline(cpos)
		if _shutting_down:
			return
		_mutex.lock()
		_chunk_store[cpos] = cd
		var neighbors := _collect_neighbors_locked(cpos)
		_mutex.unlock()
		var mesh_data := ChunkMesher.build_mesh_data(cd, neighbors)
		_mutex.lock()
		_in_flight.erase(cpos)
		if not _shutting_down:
			_completed.append({"cpos": cpos, "chunk": cd, "mesh_data": mesh_data})
		_mutex.unlock()
	)
	_task_ids.append(tid)
	if _task_ids.size() > 64:
		var pruned: Array[int] = []
		for t in _task_ids:
			if not WorkerThreadPool.is_task_completed(t):
				pruned.append(t)
		_task_ids = pruned
	_mutex.unlock()

func pop_completed(max_count: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	_mutex.lock()
	var n: int = mini(max_count, _completed.size())
	for _i in range(n):
		out.append(_completed.pop_front())
	_mutex.unlock()
	return out

func _collect_neighbors_locked(cpos: Vector3i) -> Dictionary:
	var n: Dictionary = {}
	for off in [
		Vector3i(1, 0, 0), Vector3i(-1, 0, 0),
		Vector3i(0, 1, 0), Vector3i(0, -1, 0),
		Vector3i(0, 0, 1), Vector3i(0, 0, -1),
	]:
		var nc: Variant = _chunk_store.get(cpos + off, null)
		if nc != null:
			n[off] = nc
	return n

func _run_pipeline(cpos: Vector3i) -> ChunkData:
	var cd := ChunkData.new(cpos)
	var col: ColumnCache = ctx.get_or_build_column(cpos.x, cpos.z)
	Stage0Terrain.run(ctx, cd, col)
	if cd.mode != ChunkData.MODE_UNIFORM_EMPTY:
		_caves.run(ctx, cd, col)
		_layers.run(ctx, cd, col, _caves)
		Stage3Heuristics.run(ctx, cd, col, _caves)
	Stage4Structures.run(ctx, cd)
	return cd

static func sort_by_camera_priority(list: Array[Vector3i], player_cpos: Vector3i, cam_fwd: Vector3) -> void:
	var fwd_flat := Vector2(cam_fwd.x, cam_fwd.z)
	if fwd_flat.length_squared() > 0.001:
		fwd_flat = fwd_flat.normalized()
	list.sort_custom(func(a: Vector3i, b: Vector3i) -> bool:
		var da: Vector3 = Vector3(a - player_cpos)
		var db: Vector3 = Vector3(b - player_cpos)
		var dist_a: float = da.length()
		var dist_b: float = db.length()
		var dot_a: float = Vector2(da.x, da.z).normalized().dot(fwd_flat) if dist_a > 0.5 else 1.0
		var dot_b: float = Vector2(db.x, db.z).normalized().dot(fwd_flat) if dist_b > 0.5 else 1.0
		return (dist_a - dot_a * 2.2) < (dist_b - dot_b * 2.2)
	)
