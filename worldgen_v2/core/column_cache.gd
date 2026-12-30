class_name ColumnCache
extends RefCounted

# =========================================================================
# WORLDGEN V2 — 2D COLUMN PREDICTION CACHE (SurfaceTop + 5D Climate + Biome)
# Cached per 16x16 horizontal chunk column (cx, cz). Lets Stage 0 immediately
# reject empty sky chunks above `max_surface_y + max_island_height` in < 10us!
# =========================================================================

const SIZE := 16
const AREA := 256

var column_pos: Vector2i = Vector2i.ZERO
var surface_y: PackedFloat32Array = PackedFloat32Array()
var biome_id: PackedByteArray = PackedByteArray()
var secondary_biome_id: PackedByteArray = PackedByteArray()
var biome_blend: PackedFloat32Array = PackedFloat32Array()
var continentalness: PackedFloat32Array = PackedFloat32Array()
var erosion: PackedFloat32Array = PackedFloat32Array()
var peaks_valleys: PackedFloat32Array = PackedFloat32Array()
var temperature: PackedFloat32Array = PackedFloat32Array()
var humidity: PackedFloat32Array = PackedFloat32Array()
var weirdness: PackedFloat32Array = PackedFloat32Array()

var min_surface_y: float = 9999.0
var max_surface_y: float = -9999.0
var max_island_height: float = 22.0

func _init(cpos: Vector2i = Vector2i.ZERO) -> void:
	column_pos = cpos
	surface_y.resize(AREA)
	biome_id.resize(AREA)
	secondary_biome_id.resize(AREA)
	biome_blend.resize(AREA)
	continentalness.resize(AREA)
	erosion.resize(AREA)
	peaks_valleys.resize(AREA)
	temperature.resize(AREA)
	humidity.resize(AREA)
	weirdness.resize(AREA)

static func idx2d(lx: int, lz: int) -> int:
	return lx | (lz << 4)

func get_surface_y(lx: int, lz: int) -> float:
	return surface_y[lx | (lz << 4)]

func get_biome(lx: int, lz: int) -> int:
	return biome_id[lx | (lz << 4)]

func is_definitely_air_chunk(cy: int) -> bool:
	var min_y: float = float(cy * 16)
	return min_y > (max_surface_y + max_island_height + 2.0)
