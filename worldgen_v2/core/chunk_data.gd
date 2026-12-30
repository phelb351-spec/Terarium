class_name ChunkData
extends RefCounted

# =========================================================================
# WORLDGEN V2 — 16x16x16 CUBIC CHUNK WITH PALETTE + UNIFORM COMPRESSION
# - Flat bitshift index: idx = x | (z << 4) | (y << 8)
# - 3 memory modes:
#     MODE_UNIFORM_EMPTY: 0 bytes allocated (air-only chunk!)
#     MODE_UNIFORM_SOLID: 0 bytes allocated (single uniform block ID!)
#     MODE_PALETTED:      4096-byte PackedByteArray + compact PackedInt32Array palette
# - Thread-safe data container (zero SceneTree references).
# =========================================================================

const SIZE := 16
const MASK := 15
const VOLUME := 4096

const MODE_UNIFORM_EMPTY := 0
const MODE_UNIFORM_SOLID := 1
const MODE_PALETTED := 2

var chunk_pos: Vector3i = Vector3i.ZERO
var mode: int = MODE_UNIFORM_EMPTY
var uniform_id: int = VoxelIds.AIR
var palette: PackedInt32Array = PackedInt32Array()
var indices: PackedByteArray = PackedByteArray()

func _init(cpos: Vector3i = Vector3i.ZERO) -> void:
	chunk_pos = cpos
	mode = MODE_UNIFORM_EMPTY
	uniform_id = VoxelIds.AIR

static func flat_index(x: int, y: int, z: int) -> int:
	return x | (z << 4) | (y << 8)

func get_allocated_bytes() -> int:
	return indices.size() + palette.size() * 4

func fill_uniform(voxel_id: int) -> void:
	indices.clear()
	palette.clear()
	uniform_id = voxel_id
	mode = MODE_UNIFORM_EMPTY if voxel_id == VoxelIds.AIR else MODE_UNIFORM_SOLID

func get_voxel(x: int, y: int, z: int) -> int:
	if mode != MODE_PALETTED:
		return uniform_id
	return palette[indices[x | (z << 4) | (y << 8)]]

func get_voxel_idx(idx: int) -> int:
	if mode != MODE_PALETTED:
		return uniform_id
	return palette[indices[idx]]

func set_voxel(x: int, y: int, z: int, voxel_id: int) -> void:
	var idx: int = x | (z << 4) | (y << 8)
	if mode != MODE_PALETTED:
		if voxel_id == uniform_id:
			return
		_expand_to_paletted()
	var p_idx: int = _get_or_add_palette(voxel_id)
	indices[idx] = p_idx

func set_voxel_idx(idx: int, voxel_id: int) -> void:
	if mode != MODE_PALETTED:
		if voxel_id == uniform_id:
			return
		_expand_to_paletted()
	var p_idx: int = _get_or_add_palette(voxel_id)
	indices[idx] = p_idx

func _expand_to_paletted() -> void:
	palette = PackedInt32Array([uniform_id])
	indices = PackedByteArray()
	indices.resize(VOLUME)
	indices.fill(0)
	mode = MODE_PALETTED

func _get_or_add_palette(voxel_id: int) -> int:
	var n: int = palette.size()
	for i in range(n):
		if palette[i] == voxel_id:
			return i
	if n >= 255:
		return 0
	palette.append(voxel_id)
	return n

func compact() -> void:
	# Collapses chunk back to 0-byte UNIFORM mode if all 4096 voxels share one ID!
	if mode != MODE_PALETTED or indices.is_empty():
		return
	var first_pi: int = indices[0]
	for i in range(1, VOLUME):
		if indices[i] != first_pi:
			return
	fill_uniform(palette[first_pi])
