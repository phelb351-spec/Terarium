class_name WorldSeed
extends RefCounted

# =========================================================================
# WORLDGEN V2 — PURE DETERMINISTIC HASHING (ZERO randi() / GLOBAL STATE!)
# SplitMix64-inspired integer mixer guaranteeing identical chunks regardless
# of generation order or worker thread scheduling.
# =========================================================================

const DEFAULT_SEED := 4827193

static func hash_int(world_seed: int, x: int, y: int, z: int, salt: int = 0) -> int:
	var h: int = world_seed ^ (salt * 1000003)
	h = (h ^ (x * 374761393)) * 668265263
	h = (h ^ (y * 2246822519)) * 3266489917
	h = (h ^ (z * 668265263)) * 2246822519
	h = h ^ (h >> 15)
	h = h * 2246822519
	h = h ^ (h >> 13)
	h = h * 3266489917
	h = h ^ (h >> 16)
	return h & 0x7FFFFFFF

static func hash_2d(world_seed: int, x: int, z: int, salt: int = 0) -> int:
	return hash_int(world_seed, x, 0, z, salt)

static func hash_float01(world_seed: int, x: int, y: int, z: int, salt: int = 0) -> float:
	return float(hash_int(world_seed, x, y, z, salt) & 0xFFFFFF) / 16777215.0

static func hash_float_signed(world_seed: int, x: int, y: int, z: int, salt: int = 0) -> float:
	return hash_float01(world_seed, x, y, z, salt) * 2.0 - 1.0

static func hash_range_int(world_seed: int, x: int, y: int, z: int, salt: int, min_v: int, max_v: int) -> int:
	if max_v <= min_v:
		return min_v
	var span: int = max_v - min_v + 1
	return min_v + (hash_int(world_seed, x, y, z, salt) % span)
