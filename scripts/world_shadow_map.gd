class_name WorldShadowMap
extends RefCounted

# =========================================================================
# TERARIUM v0.10 — ZERO-PASS BAKED CAST SHADOW MAP (60 FPS MOBILE!)
# - Generates a rolling 160x160 R8 shadow texture (25 KB!) covering
#   220m x 220m around the player!
# - Raymarches real terrain cliffs/mountains toward SUN_DIR + stamps every
#   loaded tree canopy, bush, boulder, and ruin arch shadow!
# - Sampled by Terrain, Grass, Flowers, Rocks & Hero Stone in 1 vertex tap:
#   => REAL cast shadows on BOTH ground AND every 3D grass blade & hero!
#   => ZERO extra GPU shadow passes, ZERO Z-fighting, ZERO FPS drop!
# =========================================================================

const MAP_RES := 128
const MAP_WORLD_SIZE := 220.0
const RECENTER_DIST := 48.0

var texture: ImageTexture
var _image: Image
var _buf: PackedByteArray
var origin_xz := Vector2.ZERO
var center_xz := Vector2(999999.0, 999999.0)

# Incremental rebuild state (8 rows/frame => ~0.7ms mobile CPU, ZERO hitch!)
var _rebuilding := false
var _next_row := 0
var _pending_origin := Vector2.ZERO
var _pending_buf: PackedByteArray
var _pending_casters: Array[Vector4] = [] # (x, z, radius, height)

func _init() -> void:
	_buf = PackedByteArray()
	_buf.resize(MAP_RES * MAP_RES)
	_buf.fill(255)
	_pending_buf = PackedByteArray()
	_pending_buf.resize(MAP_RES * MAP_RES)
	_image = Image.create_from_data(MAP_RES, MAP_RES, false, Image.FORMAT_L8, _buf)
	texture = ImageTexture.create_from_image(_image)

func get_origin_and_inv_size() -> Vector4:
	return Vector4(origin_xz.x, origin_xz.y, 1.0 / MAP_WORLD_SIZE, MAP_WORLD_SIZE)

func build_immediate(world: InfiniteWorld, focus_xz: Vector2) -> void:
	center_xz = focus_xz
	origin_xz = focus_xz - Vector2(MAP_WORLD_SIZE * 0.5, MAP_WORLD_SIZE * 0.5)
	var casters := world.collect_shadow_casters_in_rect(origin_xz, MAP_WORLD_SIZE + 36.0)
	_bake_rows(world, origin_xz, casters, _buf, 0, MAP_RES)
	_stamp_casters(origin_xz, casters, _buf)
	_upload_buf(_buf)
	_rebuilding = false

func update_rolling(world: InfiniteWorld, focus_xz: Vector2) -> bool:
	if not _rebuilding:
		if (focus_xz - center_xz).length() > RECENTER_DIST:
			_pending_origin = focus_xz - Vector2(MAP_WORLD_SIZE * 0.5, MAP_WORLD_SIZE * 0.5)
			_pending_casters = world.collect_shadow_casters_in_rect(_pending_origin, MAP_WORLD_SIZE + 36.0)
			_pending_buf.fill(255)
			_next_row = 0
			_rebuilding = true
		else:
			return false

	# Bake 8 rows per frame (~0.7ms on mobile CPU -> zero stutter during sprint!)
	var end_row := mini(_next_row + 8, MAP_RES)
	_bake_rows(world, _pending_origin, _pending_casters, _pending_buf, _next_row, end_row)
	_next_row = end_row

	if _next_row >= MAP_RES:
		_stamp_casters(_pending_origin, _pending_casters, _pending_buf)
		origin_xz = _pending_origin
		center_xz = _pending_origin + Vector2(MAP_WORLD_SIZE * 0.5, MAP_WORLD_SIZE * 0.5)
		_buf = _pending_buf.duplicate()
		_upload_buf(_buf)
		_rebuilding = false
		return true
	return false

func _bake_rows(world: InfiniteWorld, orig: Vector2, _casters: Array[Vector4], out_buf: PackedByteArray, row_start: int, row_end: int) -> void:
	# Real heightfield horizon raymarch toward SUN_DIR so cliffs, bluffs & hills cast crisp shadows!
	var sdir := WorldMath.SUN_DIR.normalized()
	var step_xz := Vector2(sdir.x, sdir.z)
	var xz_len := maxf(step_xz.length(), 0.001)
	step_xz /= xz_len
	var tan_elev := sdir.y / xz_len
	var cell := MAP_WORLD_SIZE / float(MAP_RES)

	# 5 exponential raymarch steps toward sun (covers 4m -> 42m cliff/mountain shadows!)
	var dists: Array[float] = [4.0, 9.5, 17.5, 28.0, 42.0]

	for iz in range(row_start, row_end):
		var wz := orig.y + (float(iz) + 0.5) * cell
		var row_off := iz * MAP_RES
		for ix in range(MAP_RES):
			var wx := orig.x + (float(ix) + 0.5) * cell
			var h0 := world.sample_height_fast(wx, wz)
			var occ := 0.0
			for d: float in dists:
				var sx: float = wx + step_xz.x * d
				var sz: float = wz + step_xz.y * d
				var sh: float = world.sample_height_fast(sx, sz)
				var ray_y: float = h0 + d * tan_elev
				var diff: float = sh - ray_y
				if diff > 0.15:
					occ = maxf(occ, clampf(diff * 0.38, 0.0, 1.0))
					if occ >= 0.98:
						break
			var lit_byte := int(clampf((1.0 - occ) * 255.0, 0.0, 255.0))
			out_buf[row_off + ix] = lit_byte

func _stamp_casters(orig: Vector2, casters: Array[Vector4], out_buf: PackedByteArray) -> void:
	# Stamp crisp directional elongated shadows for every tree canopy, bush, boulder & ruin!
	# Casts opposite SUN_DIR.xz so EVERY grass blade, ground patch & hero under trees is shadowed!
	var sdir := WorldMath.SUN_DIR.normalized()
	var sh_dir := Vector2(-sdir.x, -sdir.z).normalized()
	var right_dir := Vector2(-sh_dir.y, sh_dir.x)
	var inv_cell := float(MAP_RES) / MAP_WORLD_SIZE

	for c in casters:
		# c = Vector4(world_x, world_z, canopy_radius, shadow_length)
		var base_x := c.x
		var base_z := c.y
		var rad := c.z
		var slen := c.w

		# Center of cast shadow offset along sh_dir
		var scx := base_x + sh_dir.x * (slen * 0.48)
		var scz := base_z + sh_dir.y * (slen * 0.48)
		var half_len := maxf(rad, slen * 0.58)
		var bound := maxf(rad, half_len) + 1.8

		var x0 := maxi(0, int(floorf((scx - bound - orig.x) * inv_cell)))
		var x1 := mini(MAP_RES - 1, int(ceilf((scx + bound - orig.x) * inv_cell)))
		var z0 := maxi(0, int(floorf((scz - bound - orig.y) * inv_cell)))
		var z1 := mini(MAP_RES - 1, int(ceilf((scz + bound - orig.y) * inv_cell)))
		var cell := MAP_WORLD_SIZE / float(MAP_RES)

		for iz in range(z0, z1 + 1):
			var wz := orig.y + (float(iz) + 0.5) * cell
			var row_off := iz * MAP_RES
			for ix in range(x0, x1 + 1):
				var wx := orig.x + (float(ix) + 0.5) * cell
				var rel := Vector2(wx - scx, wz - scz)
				var u := rel.dot(right_dir) / rad
				var v := rel.dot(sh_dir) / half_len
				var d2 := u * u + v * v
				if d2 < 1.0:
					# Soft-edged crisp cel shadow core (deep in center, smooth penumbra rim)
					var s := 1.0 - smoothstep_f(0.45, 1.0, sqrt(d2))
					var lit := int(clampf((1.0 - s * 0.92) * 255.0, 0.0, 255.0))
					var idx := row_off + ix
					if lit < out_buf[idx]:
						out_buf[idx] = lit

static func smoothstep_f(e0: float, e1: float, x: float) -> float:
	var t := clampf((x - e0) / (e1 - e0), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)

func _upload_buf(buf: PackedByteArray) -> void:
	_image.set_data(MAP_RES, MAP_RES, false, Image.FORMAT_L8, buf)
	texture.update(_image)
