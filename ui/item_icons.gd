class_name ItemIcons
extends RefCounted

# =========================================================================
# TERARIUM — REAL HAND-PAINTED 64x64 CC0 ITEM ICONS (HOTBAR & WORKBENCH!)
# Loads real hand-painted 64x64 sprites from assets/textures/item_icons/
# and selectively tints ONLY metallic blade/head/ore pixels by tier color
# while keeping wooden shafts & leather grips naturally painted!
# =========================================================================

static var _cache: Dictionary = {}
static var _base_imgs: Dictionary = {}

static func _load_base(name_key: String) -> Image:
	if _base_imgs.has(name_key):
		return _base_imgs[name_key] as Image
	var path := "res://assets/textures/item_icons/" + name_key + "_base.png"
	var raw := FileAccess.get_file_as_bytes(path)
	var img := Image.new()
	if raw.size() > 0:
		img.load_png_from_buffer(raw)
	else:
		var t: Texture2D = load(path)
		if t != null:
			img = t.get_image()
	if img.is_empty():
		img = Image.create(64, 64, false, Image.FORMAT_RGBA8)
	if img.get_format() != Image.FORMAT_RGBA8:
		img.convert(Image.FORMAT_RGBA8)
	_base_imgs[name_key] = img
	return img

static func get_icon(item_id: String) -> Texture2D:
	if _cache.has(item_id):
		return _cache[item_id] as Texture2D
	GameData.ensure_catalog()
	var info: Dictionary = GameData.ITEMS.get(item_id, {})
	var kind: String = String(info.get("icon", "block"))
	var col := Color(String(info.get("col", "#C2C7CE")))

	var out: Image
	if kind == "workbench":
		out = _load_base("wood").duplicate() as Image
		for y in range(14, 48):
			for x in range(14, 48):
				var edge := (x <= 15 or x >= 46 or y <= 15 or y >= 46)
				out.set_pixel(x, y, Color("#E8DAB2") if edge else Color("#346FA8"))
	elif kind == "ore":
		var rock := _load_base("stone").duplicate() as Image
		var ov := _load_base("ore").duplicate() as Image
		_tint_image_preserve_wood(ov, col, false)
		rock.blend_rect(ov, Rect2i(0, 0, 64, 64), Vector2i.ZERO)
		out = rock
	elif kind == "ingot":
		out = _load_base("ingot").duplicate() as Image
		_tint_image_preserve_wood(out, col, false)
	elif kind == "potion":
		out = _load_base("bottle").duplicate() as Image
		var p_hi := col.lightened(0.22)
		var p_lo := col.darkened(0.32)
		for y in range(28, 56):
			for x in range(18, 46):
				var c := out.get_pixel(x, y)
				if c.a > 0.25 and c.r > 0.42 and c.g > 0.42 and c.b > 0.42:
					var h_t := float(56 - y) / 28.0
					out.set_pixel(x, y, p_hi.lerp(p_lo, clampf(h_t * 0.65, 0.0, 1.0)))
	elif kind == "bottle":
		out = _load_base("bottle").duplicate() as Image
	elif kind == "splash":
		out = _draw_custom_icon("splash", col)
	elif kind == "bomb":
		out = _draw_custom_icon("bomb", col)
	elif kind in ["shotgun", "staff", "slingshot", "meat_raw", "steak", "stew", "jam", "golden_apple", "leather", "silk", "venom", "bone", "feather", "shell", "coin", "gem", "minecart", "rail", "demogu_ore", "demogu_ingot", "demogu_shard", "abyssal_core", "demogu_torch", "alchemy_table", "planks", "brick", "demogu_brick", "magma_stone"]:
		out = _draw_custom_icon(kind, col)
	elif kind == "gel":
		out = Image.create(64, 64, false, Image.FORMAT_RGBA8)
		for y in range(14, 54):
			for x in range(14, 50):
				var dx := (float(x) - 32.0) / 16.0
				var dy := (float(y) - 36.0) / 18.0
				var d2 := dx * dx + dy * dy
				if d2 < 1.0:
					var shade := clampf(1.15 - d2 * 0.45 + (0.35 if (dx < -0.25 and dy < -0.25) else 0.0), 0.55, 1.25)
					out.set_pixel(x, y, Color(clampf(0.24 * shade, 0.0, 1.0), clampf(0.76 * shade, 0.0, 1.0), clampf(0.95 * shade, 0.0, 1.0), 0.94))
	elif kind == "campfire":
		out = _load_base("torch").duplicate() as Image
		var logs := _load_base("wood").duplicate() as Image
		logs.resize(44, 18)
		out.blend_rect(logs, Rect2i(0, 0, 44, 18), Vector2i(10, 40))
	elif kind == "anvil":
		out = _load_base("stone").duplicate() as Image
		_tint_image_preserve_wood(out, Color("#566070"), false)
		for y in range(8, 56):
			for x in range(8, 56):
				var inside := (y >= 16 and y <= 28 and x >= 10 and x <= 54) or (y > 28 and y <= 40 and x >= 22 and x <= 42) or (y > 40 and y <= 50 and x >= 14 and x <= 50)
				if not inside:
					out.set_pixel(x, y, Color(0, 0, 0, 0))
	elif kind in ["helmet", "chestplate", "leggings", "boots"]:
		out = _draw_armor_icon(kind, col)
	elif kind in ["wood", "stone", "stick", "coal", "torch", "furnace", "fiber", "mushroom", "apple", "bread", "chest"]:
		out = _load_base(kind).duplicate() as Image
	elif kind == "block":
		var bkey := "wood" if item_id == "wood" else "stone"
		out = _load_base(bkey).duplicate() as Image
		if item_id != "wood" and item_id != "stone":
			_tint_image_preserve_wood(out, col, false)
	else:
		# Sword, Pickaxe, Axe, Shovel -> real CC0 hand-painted 64x64 sprite tinted by tier!
		out = _load_base(kind).duplicate() as Image
		_tint_image_preserve_wood(out, col, true)

	var tex := ImageTexture.create_from_image(out)
	_cache[item_id] = tex
	return tex

static func _px_rect(img: Image, x0: int, y0: int, x1: int, y1: int, c: Color) -> void:
	for y in range(maxi(0, y0), mini(64, y1)):
		for x in range(maxi(0, x0), mini(64, x1)):
			img.set_pixel(x, y, c)

static func _px_disc(img: Image, cx: float, cy: float, r: float, c: Color) -> void:
	var r2 := r * r
	for y in range(maxi(0, int(cy - r) - 1), mini(64, int(cy + r) + 2)):
		for x in range(maxi(0, int(cx - r) - 1), mini(64, int(cx + r) + 2)):
			var dx := float(x) - cx; var dy := float(y) - cy
			if dx * dx + dy * dy <= r2:
				img.set_pixel(x, y, c)

static func _px_line(img: Image, x0: int, y0: int, x1: int, y1: int, w: int, c: Color) -> void:
	var steps := maxi(absi(x1 - x0), absi(y1 - y0))
	if steps <= 0:
		_px_rect(img, x0 - w, y0 - w, x0 + w, y0 + w, c)
		return
	for i in range(steps + 1):
		var t := float(i) / float(steps)
		var px := int(round(lerpf(float(x0), float(x1), t)))
		var py := int(round(lerpf(float(y0), float(y1), t)))
		_px_rect(img, px - w, py - w, px + w + 1, py + w + 1, c)

static func _add_pixel_outline(img: Image, ink := Color(0.08, 0.06, 0.12, 1.0)) -> void:
	var copy := img.duplicate() as Image
	for y in range(1, 63):
		for x in range(1, 63):
			if copy.get_pixel(x, y).a > 0.1:
				continue
			if copy.get_pixel(x - 1, y).a > 0.1 or copy.get_pixel(x + 1, y).a > 0.1 or copy.get_pixel(x, y - 1).a > 0.1 or copy.get_pixel(x, y + 1).a > 0.1:
				img.set_pixel(x, y, ink)

static func _draw_custom_icon(kind: String, col: Color) -> Image:
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var hi := col.lightened(0.30)
	var sh := col.darkened(0.35)
	var obs := Color("#2B2238")
	var steel := Color("#7C8698")
	var wood := Color("#8B5A32")

	match kind:
		"shotgun":
			# Twin-barrel Demogu break-action shotgun angled diagonally!
			_px_line(img, 10, 48, 28, 36, 4, wood)
			_px_line(img, 24, 38, 38, 28, 5, obs)
			_px_line(img, 34, 30, 54, 14, 3, steel)
			_px_line(img, 37, 34, 56, 19, 3, Color("#4C5264"))
			_px_line(img, 29, 34, 46, 22, 2, col) # glowing Demogu rail!
			_px_rect(img, 48, 12, 54, 16, hi)
		"staff":
			# Hytale/Terraria Demogu Crystal Staff (ringed shaft + prongs + glowing magenta core!)
			_px_line(img, 12, 54, 42, 24, 3, obs)
			_px_line(img, 32, 34, 40, 26, 4, Color("#F2A028")) # golden collar
			_px_line(img, 38, 22, 48, 10, 2, steel)
			_px_line(img, 42, 26, 54, 16, 2, steel)
			_px_disc(img, 48.0, 16.0, 8.5, col)
			_px_disc(img, 47.0, 15.0, 4.5, Color("#FFE2FF"))
		"slingshot":
			# Y-shaped slingshot fork + elastic bands + pouch!
			var fork_c := obs if col.b > 0.6 else wood
			_px_line(img, 32, 54, 32, 34, 3, fork_c)
			_px_line(img, 32, 34, 18, 16, 3, fork_c)
			_px_line(img, 32, 34, 46, 16, 3, fork_c)
			_px_line(img, 18, 16, 32, 28, 2, hi)
			_px_line(img, 46, 16, 32, 28, 2, hi)
			_px_disc(img, 32.0, 28.0, 5.0, col)
		"splash":
			# Round alchemical throwable flask with glowing rim & cork fuse!
			_px_disc(img, 32.0, 38.0, 16.0, col)
			_px_disc(img, 27.0, 33.0, 6.0, hi)
			_px_rect(img, 27, 16, 37, 25, Color("#C8E4F8"))
			_px_rect(img, 28, 12, 36, 18, wood)
			_px_line(img, 34, 12, 44, 8, 2, Color("#FFE066"))
		"bomb":
			_px_disc(img, 30.0, 38.0, 16.0, Color("#2E2C3E"))
			_px_disc(img, 24.0, 32.0, 5.0, Color("#686484"))
			_px_rect(img, 26, 18, 34, 24, steel)
			_px_line(img, 32, 18, 44, 10, 2, Color("#D8B87A"))
			_px_disc(img, 46.0, 10.0, 4.5, Color("#FF7824"))
			_px_disc(img, 46.0, 10.0, 2.2, Color("#FFF099"))
		"meat_raw", "steak":
			_px_disc(img, 32.0, 34.0, 17.0, col)
			_px_disc(img, 26.0, 28.0, 10.0, hi)
			_px_disc(img, 39.0, 38.0, 6.0, Color("#F2E8D8")) # bone cross-section
			_px_disc(img, 39.0, 38.0, 3.0, sh)
		"stew":
			_px_disc(img, 32.0, 36.0, 18.0, wood)
			_px_rect(img, 14, 18, 50, 34, Color(0, 0, 0, 0))
			_px_disc(img, 32.0, 33.0, 15.0, col)
			_px_disc(img, 26.0, 31.0, 4.0, Color("#D84238"))
			_px_disc(img, 38.0, 32.0, 4.0, Color("#76B846"))
			_px_disc(img, 31.0, 28.0, 3.5, Color("#F2D278"))
		"jam":
			_px_rect(img, 18, 22, 46, 52, Color("#C6E4F4"))
			_px_rect(img, 20, 28, 44, 50, col)
			_px_rect(img, 22, 30, 30, 46, hi)
			_px_rect(img, 16, 16, 48, 23, Color("#E4C886"))
		"golden_apple":
			_px_disc(img, 27.0, 36.0, 13.0, col)
			_px_disc(img, 37.0, 36.0, 13.0, sh)
			_px_disc(img, 25.0, 30.0, 5.5, Color("#FFF6B4"))
			_px_line(img, 32, 23, 35, 13, 2, wood)
			_px_disc(img, 40.0, 16.0, 4.5, Color("#66C846"))
		"leather":
			_px_rect(img, 16, 16, 48, 48, col)
			_px_rect(img, 20, 20, 44, 44, hi)
			_px_rect(img, 24, 24, 40, 40, col)
		"silk":
			for a in range(6):
				var rad := float(a) * PI / 3.0
				_px_line(img, 32, 32, 32 + int(cos(rad) * 20.0), 32 + int(sin(rad) * 20.0), 1, col)
			_px_disc(img, 32.0, 32.0, 6.0, Color.WHITE)
		"venom":
			_px_disc(img, 32.0, 36.0, 14.0, col)
			_px_disc(img, 27.0, 30.0, 5.0, Color("#D2FF98"))
			_px_line(img, 32, 22, 32, 12, 3, sh)
		"bone":
			_px_line(img, 16, 48, 48, 16, 4, col)
			_px_disc(img, 14.0, 44.0, 5.0, col); _px_disc(img, 20.0, 50.0, 5.0, col)
			_px_disc(img, 44.0, 14.0, 5.0, col); _px_disc(img, 50.0, 20.0, 5.0, col)
		"feather":
			_px_line(img, 14, 52, 50, 14, 2, Color.WHITE)
			_px_line(img, 24, 42, 48, 18, 7, col)
			_px_line(img, 28, 38, 48, 18, 3, hi)
		"shell":
			_px_rect(img, 22, 14, 42, 40, Color("#C42A3C"))
			_px_rect(img, 26, 16, 33, 38, Color("#F25264"))
			_px_rect(img, 21, 38, 43, 52, Color("#E6B842"))
			_px_rect(img, 25, 40, 32, 50, Color("#FFF099"))
		"coin":
			_px_disc(img, 32.0, 32.0, 17.0, sh)
			_px_disc(img, 32.0, 32.0, 14.0, col)
			_px_rect(img, 29, 22, 35, 42, hi)
		"gem":
			_px_line(img, 32, 10, 48, 32, 4, col)
			_px_line(img, 48, 32, 32, 54, 4, sh)
			_px_line(img, 32, 54, 16, 32, 4, sh)
			_px_line(img, 16, 32, 32, 10, 4, hi)
			_px_disc(img, 32.0, 32.0, 11.0, col)
			_px_disc(img, 28.0, 26.0, 5.0, hi)
		"rail":
			_px_rect(img, 10, 18, 54, 24, wood)
			_px_rect(img, 10, 30, 54, 36, wood)
			_px_rect(img, 10, 42, 54, 48, wood)
			_px_rect(img, 16, 10, 23, 54, steel)
			_px_rect(img, 41, 10, 48, 54, steel)
		"minecart":
			_px_rect(img, 10, 22, 54, 44, steel)
			_px_rect(img, 14, 26, 50, 36, Color("#3E4654"))
			_px_disc(img, 20.0, 48.0, 6.5, Color("#2C323E"))
			_px_disc(img, 44.0, 48.0, 6.5, Color("#2C323E"))
			_px_disc(img, 20.0, 48.0, 2.5, Color("#C8D4E4"))
			_px_disc(img, 44.0, 48.0, 2.5, Color("#C8D4E4"))
		"demogu_ore":
			# Exact match to user's Demogu Ore nodule: dark obsidian rock + glowing magenta spikes & core!
			_px_disc(img, 32.0, 32.0, 17.0, obs)
			_px_line(img, 12, 14, 24, 26, 3, col)
			_px_line(img, 52, 14, 40, 26, 3, col)
			_px_line(img, 12, 50, 24, 38, 3, col)
			_px_line(img, 52, 50, 40, 38, 3, col)
			_px_disc(img, 32.0, 32.0, 7.5, col)
			_px_disc(img, 32.0, 32.0, 3.8, Color("#FFE6FF"))
		"demogu_ingot":
			# Exact match to user's Demogu Bar: dark beveled obsidian ingot etched with glowing magenta runes!
			_px_line(img, 14, 42, 42, 22, 9, obs)
			_px_line(img, 18, 38, 42, 21, 5, Color("#4E3C66"))
			_px_line(img, 22, 36, 38, 25, 2, col)
			_px_rect(img, 28, 30, 32, 33, Color("#FFE4FF"))
		"demogu_shard":
			_px_line(img, 22, 52, 42, 12, 5, col)
			_px_line(img, 26, 48, 40, 16, 2, Color("#FFE6FF"))
		"abyssal_core":
			_px_disc(img, 32.0, 32.0, 17.0, obs)
			_px_disc(img, 32.0, 32.0, 12.0, col)
			_px_disc(img, 32.0, 32.0, 6.0, Color("#FFF0FF"))
		"demogu_torch":
			_px_line(img, 32, 54, 32, 26, 3, obs)
			_px_disc(img, 32.0, 19.0, 8.5, col)
			_px_disc(img, 32.0, 18.0, 4.5, Color("#FFF0FF"))
		"alchemy_table":
			_px_rect(img, 10, 32, 54, 40, wood)
			_px_rect(img, 14, 40, 20, 54, wood)
			_px_rect(img, 44, 40, 50, 54, wood)
			_px_disc(img, 24.0, 25.0, 6.5, Color("#E838F4"))
			_px_disc(img, 40.0, 25.0, 6.5, Color("#38D4F8"))
		"planks":
			_px_rect(img, 10, 10, 54, 54, col)
			for y in [21, 32, 43]:
				_px_rect(img, 10, y, 54, y + 2, sh)
		"brick", "demogu_brick":
			_px_rect(img, 10, 10, 54, 54, col)
			var mortar := Color("#A838D8") if kind == "demogu_brick" else sh
			for y in [21, 32, 43]:
				_px_rect(img, 10, y, 54, y + 2, mortar)
			_px_rect(img, 31, 10, 33, 22, mortar)
			_px_rect(img, 21, 22, 23, 33, mortar)
			_px_rect(img, 42, 22, 44, 33, mortar)
			_px_rect(img, 31, 33, 33, 44, mortar)
		"magma_stone":
			_px_rect(img, 10, 10, 54, 54, Color("#2A2226"))
			_px_line(img, 12, 22, 52, 42, 3, Color("#FF7420"))
			_px_line(img, 20, 50, 44, 14, 2, Color("#FFE26A"))
		_:
			_px_rect(img, 14, 14, 50, 50, col)
	_add_pixel_outline(img)
	return img

static func _draw_armor_icon(kind: String, base_col: Color) -> Image:
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var hi := base_col.lightened(0.28)
	var sh := base_col.darkened(0.32)
	var ink := Color(0.08, 0.07, 0.12, 1.0)
	var inside := func(x: int, y: int) -> bool:
		if kind == "helmet":
			var dome := (y >= 12 and y <= 46 and x >= 14 and x <= 50 and (float((x - 32) * (x - 32)) / 324.0 + float((y - 30) * (y - 30)) / 324.0) <= 1.05)
			var visor := (y >= 28 and y <= 36 and x >= 20 and x <= 44)
			var notch := (y >= 36 and y <= 46 and x >= 26 and x <= 38)
			return dome and not visor and not notch
		elif kind == "chestplate":
			var body := (y >= 16 and y <= 50 and x >= 18 and x <= 46)
			var shoulders := (y >= 12 and y <= 30 and ((x >= 8 and x <= 20) or (x >= 44 and x <= 56)))
			var neck := (y >= 12 and y <= 20 and x >= 26 and x <= 38)
			return (body or shoulders) and not neck
		elif kind == "leggings":
			var belt := (y >= 12 and y <= 22 and x >= 16 and x <= 48)
			var leg_l := (y > 22 and y <= 52 and x >= 16 and x <= 29)
			var leg_r := (y > 22 and y <= 52 and x >= 35 and x <= 48)
			return belt or leg_l or leg_r
		else: # boots
			var boot_l := (y >= 18 and y <= 48 and x >= 14 and x <= 26) or (y >= 38 and y <= 50 and x >= 10 and x <= 27)
			var boot_r := (y >= 18 and y <= 48 and x >= 38 and x <= 50) or (y >= 38 and y <= 50 and x >= 37 and x <= 54)
			return boot_l or boot_r
	# Pixelated 32x32 grid upscaled 2x for crisp retro icon silhouette!
	for gy in range(0, 64, 2):
		for gx in range(0, 64, 2):
			if not bool(inside.call(gx, gy)):
				continue
			var edge: bool = (not bool(inside.call(gx - 2, gy))) or (not bool(inside.call(gx + 2, gy))) or (not bool(inside.call(gx, gy - 2))) or (not bool(inside.call(gx, gy + 2)))
			var col_out: Color = ink if edge else (hi if (gx + gy < 62 and (gx % 4 == 0 or gy < 28)) else (sh if (gy > 38 or gx > 40) else base_col))
			for dy in range(2):
				for dx in range(2):
					img.set_pixel(gx + dx, gy + dy, col_out)
	return img

static func _tint_image_preserve_wood(img: Image, target: Color, preserve_wood: bool) -> void:
	var th := target.h
	var ts := target.s
	var tv := target.v
	for y in range(img.get_height()):
		for x in range(img.get_width()):
			var c := img.get_pixel(x, y)
			if c.a < 0.05:
				continue
			# Keep warm brown wooden handles/grips untouched on tools!
			if preserve_wood and c.r > c.b + 0.08 and c.r > c.g * 1.04 and c.s > 0.22:
				continue
			var lum := clampf(0.299 * c.r + 0.587 * c.g + 0.114 * c.b, 0.0, 1.0)
			var out_v := clampf(pow(lum, 0.85) * (0.68 + 0.45 * tv), 0.08, 1.0)
			var out_s := clampf(ts * (1.15 - 0.52 * maxf(0.0, lum - 0.65)), 0.0, 1.0)
			var nc := Color.from_hsv(th, out_s, out_v, c.a)
			img.set_pixel(x, y, nc)
