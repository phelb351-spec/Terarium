class_name StructureAnchor
extends RefCounted

# =========================================================================
# WORLDGEN V2 — 8x8 CHUNK REGION STRUCTURE ANCHOR DESCRIPTOR
# Pre-planned deterministically per 128x128 region; Stage 4 clips each
# anchor's AABB against the active 16x16x16 chunk so trees & multi-room
# dungeons cross chunk borders seamlessly with ZERO recursive loads!
# =========================================================================

var prefab_id: String = ""
var world_min: Vector3i = Vector3i.ZERO
var world_max: Vector3i = Vector3i.ZERO
var overwrite_solid: bool = false

func _init(pid: String, place_origin: Vector3i, overwrite: bool = false) -> void:
	prefab_id = pid
	overwrite_solid = overwrite
	var p := PrefabData.get_prefab(pid)
	if p != null:
		world_min = place_origin - p.anchor_offset
		world_max = world_min + p.size - Vector3i.ONE
	else:
		world_min = place_origin
		world_max = place_origin

func intersects_chunk(cpos: Vector3i) -> bool:
	var cmin := cpos * 16
	var cmax := cmin + Vector3i(15, 15, 15)
	if world_max.x < cmin.x or world_min.x > cmax.x:
		return false
	if world_max.y < cmin.y or world_min.y > cmax.y:
		return false
	if world_max.z < cmin.z or world_min.z > cmax.z:
		return false
	return true

func intersects_anchor(other: StructureAnchor, pad: int = 0) -> bool:
	if world_max.x + pad < other.world_min.x or world_min.x - pad > other.world_max.x:
		return false
	if world_max.y + pad < other.world_min.y or world_min.y - pad > other.world_max.y:
		return false
	if world_max.z + pad < other.world_min.z or world_min.z - pad > other.world_max.z:
		return false
	return true
