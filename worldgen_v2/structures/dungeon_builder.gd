class_name DungeonBuilder
extends RefCounted

# =========================================================================
# WORLDGEN V2 — MODULAR JIGSAW DUNGEON BUILDER (AABB COLLISION VALIDATED!)
# Expands a deterministic 5..8-room underground dungeon from a Start Room
# via opposing DoorSockets, rejecting any candidate room whose AABB overlaps
# an already-allocated room, and ending with a glowing Obsidian Boss Vault!
# =========================================================================

static func build_jigsaw_dungeon(world_seed: int, start_world_pos: Vector3i, target_rooms: int = 7) -> Array[StructureAnchor]:
	var placed: Array[StructureAnchor] = []
	var open_sockets: Array[Dictionary] = []

	var start_anchor := StructureAnchor.new("dg_start", start_world_pos, true)
	placed.append(start_anchor)
	_push_sockets(start_anchor, open_sockets)

	var candidates := ["dg_corr_x", "dg_corr_z", "dg_hall", "dg_vault"]
	var vault_placed: bool = false
	var step_i: int = 0

	while placed.size() < target_rooms and not open_sockets.is_empty() and step_i < 40:
		step_i += 1
		var pick_s: int = WorldSeed.hash_int(world_seed, start_world_pos.x, step_i, start_world_pos.z, 901) % open_sockets.size()
		var sock_rec: Dictionary = open_sockets[pick_s]
		open_sockets.remove_at(pick_s)

		var door_world: Vector3i = sock_rec["world_pos"]
		var door_dir: Vector3i = sock_rec["dir"]
		var need_dir: Vector3i = -door_dir

		# Prefer Boss Vault as the final room if not yet placed
		var order: Array[String] = []
		if (not vault_placed) and placed.size() >= target_rooms - 2:
			order.append("dg_vault")
		var c_rot: int = WorldSeed.hash_int(world_seed, door_world.x, step_i, door_world.z, 902) % candidates.size()
		for k in range(candidates.size()):
			var pid: String = candidates[(c_rot + k) % candidates.size()]
			if pid == "dg_vault" and vault_placed:
				continue
			if not order.has(pid):
				order.append(pid)

		var accepted: bool = false
		for pid in order:
			var pref := PrefabData.get_prefab(pid)
			if pref == null:
				continue
			for s in pref.sockets:
				if s.dir != need_dir:
					continue
				# Align opposing doorway sockets flush against each other!
				var place_min: Vector3i = (door_world + door_dir) - s.offset
				var cand := StructureAnchor.new(pid, place_min + pref.anchor_offset, true)
				# Strict AABB collision validation against every existing room!
				var collides: bool = false
				for existing in placed:
					if cand.intersects_anchor(existing, 0):
						collides = true
						break
				if not collides:
					placed.append(cand)
					if pid == "dg_vault":
						vault_placed = true
					_push_sockets(cand, open_sockets, s.offset)
					accepted = true
					break
			if accepted:
				break

	return placed

static func _push_sockets(anchor: StructureAnchor, out_list: Array[Dictionary], skip_offset: Vector3i = Vector3i(-999, -999, -999)) -> void:
	var pref := PrefabData.get_prefab(anchor.prefab_id)
	if pref == null:
		return
	for s in pref.sockets:
		if s.offset == skip_offset:
			continue
		out_list.append({
			"world_pos": anchor.world_min + s.offset,
			"dir": s.dir,
		})
