class_name BiomeBlender
extends RefCounted

# =========================================================================
# WORLDGEN V2 — SMOOTH BIOME BORDER BLENDER & COLUMN CACHE BUILDER
# Interpolates height/amplitude across neighboring biomes over a ~24-block
# transition radius with SmoothStep + high-frequency organic surface jitter
# so borders NEVER look like straight lines or sudden vertical walls!
# =========================================================================

var climate: ClimateSampler
var world_seed: int = WorldSeed.DEFAULT_SEED
var _n_detail: FastNoiseLite
var _n_jitter: FastNoiseLite

func _init(cs: ClimateSampler, seed_val: int) -> void:
	climate = cs
	world_seed = seed_val

	_n_detail = FastNoiseLite.new()
	_n_detail.seed = WorldSeed.hash_int(seed_val, 91, 13, 27, 4)
	_n_detail.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_n_detail.frequency = 0.015
	_n_detail.fractal_octaves = 2

	_n_jitter = FastNoiseLite.new()
	_n_jitter.seed = WorldSeed.hash_int(seed_val, 92, 41, 61, 8)
	_n_jitter.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_n_jitter.frequency = 0.085
	_n_jitter.fractal_octaves = 2

static func _smoothstep(e0: float, e1: float, x: float) -> float:
	var t: float = clampf((x - e0) / (e1 - e0), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)

static func _terrace(h: float, step_h: float, flat_ratio: float) -> float:
	var s: float = h / step_h
	var f: float = floorf(s)
	var frac: float = s - f
	return (f + _smoothstep(flat_ratio, 1.0, frac)) * step_h

func evaluate_column_point(x: float, z: float) -> Dictionary:
	var c0: Dictionary = climate.sample_climate(x, z)
	# Organic high-frequency jitter for surface biome transition (eliminates crisp border lines!)
	var jx: float = x + _n_jitter.get_noise_2d(x, z) * 7.5
	var jz: float = z + _n_jitter.get_noise_2d(x + 73.0, z - 41.0) * 7.5
	var cj: Dictionary = climate.sample_climate(jx, jz)
	var primary_id: int = climate.classify_biome(cj)

	# 5-tap 24-block radius filter blending ONLY height & amplitude smoothly across biome edges!
	var sum_base: float = 0.0
	var sum_amp: float = 0.0
	var sum_over: float = 0.0
	var w_total: float = 0.0
	var secondary_id: int = primary_id
	var sec_count: int = 0

	var offsets := [
		Vector2(0.0, 0.0), Vector2(24.0, 0.0), Vector2(-24.0, 0.0),
		Vector2(0.0, 24.0), Vector2(0.0, -24.0),
	]
	for i in range(5):
		var off: Vector2 = offsets[i]
		var w: float = 2.0 if i == 0 else 1.0
		var cs_tap: Dictionary = c0 if i == 0 else climate.sample_climate(x + off.x, z + off.y)
		var bid: int = climate.classify_biome(cs_tap)
		if bid != primary_id:
			secondary_id = bid
			sec_count += 1
		var bdef: BiomeDef = BiomeDef.get_def(bid)
		sum_base += bdef.base_height * w
		sum_amp += bdef.height_amp * w
		sum_over += bdef.overhang_strength * w
		w_total += w

	var base_h: float = sum_base / w_total
	var amp: float = sum_amp / w_total
	var over_s: float = sum_over / w_total

	var cont: float = float(c0["cont"])
	var eros: float = float(c0["erosion"])
	var pv: float = float(c0["pv"])
	var river: float = float(c0["river"])
	var det: float = _n_detail.get_noise_2d(x, z)

	# Hytale V2 terraced plateau shaping: dramatic stepped limestone bluffs + sweeping lush valleys!
	var hill: float = (cont * 0.55 + det * 0.45) * amp * (1.0 - clampf(eros, -0.4, 0.7) * 0.36)
	var ridge: float = pow(pv, 1.38) * amp * 1.28 * _smoothstep(-0.14, 0.42, cont - eros * 0.30)
	var raw_h: float = base_h + hill + ridge

	# Quantize strongly into iconic Hytale Zone-1 stepped cliffs & emerald terraces!
	var terraced: float = _terrace(raw_h, 4.2, 0.48)
	var h: float = lerpf(raw_h, terraced, 0.64)

	# Carve clean navigable rivers below SEA_LEVEL (32)
	if river > 0.01:
		var allow: float = 1.0 - _smoothstep(50.0, 66.0, h)
		h = lerpf(h, float(WorldGenContext.SEA_LEVEL) - 3.8, clampf(river * 1.25, 0.0, 1.0) * allow)

	# =========================================================================
	# ICONIC HYTALE WORLDGEN V2 SPAWN VALLEY VISTA (Spawn at -18, 56 looking -Z!)
	# - Small 11m playable starter clearing (NOT a 116m flat pancake!)
	# - Winding Crystal Turquoise River & Sandy Beach 16-24m north of spawn!
	# - Dramatic Stepped Emerald & Limestone Cliffs (y=46..56) framing the valley!
	# - Leaves Citadel Surface Minehead at (-48, 96) high & dry!
	# =========================================================================
	var d_spawn: float = Vector2(x + 18.0, z - 56.0).length()
	if d_spawn < 76.0:
		# 1. Dramatic Stepped Hytale Zone-1 Limestone Cliffs & Overhang Bluffs framing the north valley!
		var d_cliff_nw: float = Vector2((x + 34.0) * 0.85, (z - 10.0) * 1.15).length()
		if d_cliff_nw < 24.0:
			var ct: float = 1.0 - _smoothstep(5.5, 24.0, d_cliff_nw)
			var bluff_raw: float = 35.0 + ct * 22.0 + det * 3.2
			h = maxf(h, _terrace(bluff_raw, 4.0, 0.42))

		var d_cliff_ne: float = Vector2((x - 10.0) * 0.90, (z - 16.0) * 1.10).length()
		if d_cliff_ne < 22.0:
			var ct2: float = 1.0 - _smoothstep(5.0, 22.0, d_cliff_ne)
			var bluff_raw2: float = 35.0 + ct2 * 19.0 + det * 2.8
			h = maxf(h, _terrace(bluff_raw2, 4.0, 0.44))

		# 2. Rolling terraced hillside east of the meadow so spawn feels nestled in a real valley!
		var d_hill_e: float = Vector2((x - 15.0) * 0.9, (z - 58.0) * 0.85).length()
		if d_hill_e < 22.0:
			var ht: float = 1.0 - _smoothstep(5.0, 22.0, d_hill_e)
			h = maxf(h, _terrace(35.0 + ht * 13.0 + det * 2.2, 3.8, 0.46))

		# 3. Scenic Turquoise Valley River carved LAST so cliffs NEVER pave over the channel (z ~= 36.5, width ~13m)!
		if x > -64.0 and x < 36.0:
			var r_center_z: float = 36.5 + sin((x + 18.0) * 0.080) * 4.2 + det * 1.8
			var d_river: float = absf(z - r_center_z)
			var river_fade: float = 1.0 - _smoothstep(34.0, 48.0, absf(x + 16.0))
			if d_river < 12.5:
				var r_t: float = (1.0 - _smoothstep(4.2, 12.5, d_river)) * river_fade
				var bed_y: float = 27.4 + det * 0.7 + _smoothstep(2.6, 8.2, d_river) * 5.0
				h = lerpf(h, bed_y, r_t)

		# 4. Crisp, cozy 11m Spawn Meadow Glade ONLY right around the Workbench & Spawn!
		if d_spawn < 13.5:
			var calm: float = 1.0 - _smoothstep(5.5, 13.5, d_spawn)
			h = lerpf(h, 35.2 + det * 0.65, calm * 0.92)

	return {
		"surface_y": h,
		"biome_id": primary_id,
		"secondary_biome_id": secondary_id,
		"blend": float(sec_count) / 4.0,
		"overhang": over_s,
		"climate": c0,
	}

func build_column_cache(cx: int, cz: int) -> ColumnCache:
	var cache := ColumnCache.new(Vector2i(cx, cz))
	var ox: int = cx * 16
	var oz: int = cz * 16
	var min_y: float = 9999.0
	var max_y: float = -9999.0

	for lz in range(16):
		var wz: float = float(oz + lz) + 0.5
		for lx in range(16):
			var wx: float = float(ox + lx) + 0.5
			var res: Dictionary = evaluate_column_point(wx, wz)
			var idx: int = lx | (lz << 4)
			var sy: float = float(res["surface_y"])
			var c: Dictionary = res["climate"]
			cache.surface_y[idx] = sy
			cache.biome_id[idx] = int(res["biome_id"])
			cache.secondary_biome_id[idx] = int(res["secondary_biome_id"])
			cache.biome_blend[idx] = float(res["blend"])
			cache.continentalness[idx] = float(c["cont"])
			cache.erosion[idx] = float(c["erosion"])
			cache.peaks_valleys[idx] = float(c["pv"])
			cache.temperature[idx] = float(c["temp"])
			cache.humidity[idx] = float(c["humid"])
			cache.weirdness[idx] = float(c["weird"])
			if sy < min_y:
				min_y = sy
			if sy > max_y:
				max_y = sy

	cache.min_surface_y = min_y
	cache.max_surface_y = max_y
	return cache
