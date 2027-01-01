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
		# Fill lower glass chamber with vivid ruby healing potion liquid!
		for y in range(28, 56):
			for x in range(18, 46):
				var c := out.get_pixel(x, y)
				if c.a > 0.25 and c.r > 0.45 and c.g > 0.45 and c.b > 0.45:
					var h_t := float(56 - y) / 28.0
					var pot_c := Color("#FF5A70").lerp(Color("#B81834"), clampf(h_t * 0.65, 0.0, 1.0))
					out.set_pixel(x, y, pot_c)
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
		# Sword, Pickaxe, Axe, Shovel -> real CC0 hand-painted 64x64 sprite!
		out = _load_base(kind).duplicate() as Image
		_tint_image_preserve_wood(out, col, true)

	var tex := ImageTexture.create_from_image(out)
	_cache[item_id] = tex
	return tex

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
