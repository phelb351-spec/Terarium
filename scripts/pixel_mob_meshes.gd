class_name PixelMobMeshes
extends RefCounted

# =========================================================================
# TERARIUM — CLEAN, UNMISTAKABLE 3D PIXEL-ART ARTICULATED MOB MODELS!
# Built from crisp sculpted 3D cuboids rendered on Layer 2 (EnemyPixelViewport)
# with 4-band quantized Bayer shading + self-colored 1px pixel-art ink outline.
# Every creature is 100% recognizable from ALL 360 degrees (zero confetti)!
# =========================================================================

static func _add_box(st: SurfaceTool, c: Vector3, sz: Vector3, col: Color, emissive := false, rot := Vector3.ZERO) -> void:
	var b := Basis.from_euler(rot)
	var hx := sz.x * 0.5; var hy := sz.y * 0.5; var hz := sz.z * 0.5
	var a := 0.2 if emissive else 1.0
	var faces := [
		[Vector3.UP,      Vector3(-hx, hy,-hz), Vector3( hx, hy,-hz), Vector3( hx, hy, hz), Vector3(-hx, hy, hz), 1.06],
		[Vector3.DOWN,    Vector3(-hx,-hy, hz), Vector3( hx,-hy, hz), Vector3( hx,-hy,-hz), Vector3(-hx,-hy,-hz), 0.72],
		[Vector3.BACK,    Vector3(-hx,-hy, hz), Vector3( hx,-hy, hz), Vector3( hx, hy, hz), Vector3(-hx, hy, hz), 0.96],
		[Vector3.FORWARD, Vector3( hx,-hy,-hz), Vector3(-hx,-hy,-hz), Vector3(-hx, hy,-hz), Vector3( hx, hy,-hz), 0.88],
		[Vector3.RIGHT,   Vector3( hx,-hy, hz), Vector3( hx,-hy,-hz), Vector3( hx, hy,-hz), Vector3( hx, hy, hz), 0.92],
		[Vector3.LEFT,    Vector3(-hx,-hy,-hz), Vector3(-hx,-hy, hz), Vector3(-hx, hy, hz), Vector3(-hx, hy,-hz), 0.86],
	]
	for f in faces:
		var n := (b * (f[0] as Vector3)).normalized()
		var k: float = 1.0 if emissive else float(f[5])
		var vc := Color(clampf(col.r * k, 0.0, 1.0), clampf(col.g * k, 0.0, 1.0), clampf(col.b * k, 0.0, 1.0), a)
		st.set_normal(n); st.set_color(vc)
		var p0 := c + b * (f[1] as Vector3); var p1 := c + b * (f[2] as Vector3)
		var p2 := c + b * (f[3] as Vector3); var p3 := c + b * (f[4] as Vector3)
		if (p1 - p0).cross(p2 - p0).dot(n) <= 0.0:
			st.add_vertex(p0); st.add_vertex(p1); st.add_vertex(p2)
			st.add_vertex(p0); st.add_vertex(p2); st.add_vertex(p3)
		else:
			st.add_vertex(p0); st.add_vertex(p2); st.add_vertex(p1)
			st.add_vertex(p0); st.add_vertex(p3); st.add_vertex(p2)

static func _make_part(parent: Node3D, pname: String, pos: Vector3, boxes: Array, mat: Material) -> Node3D:
	var n := Node3D.new()
	n.name = pname
	n.position = pos
	parent.add_child(n)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for bx in boxes:
		var em: bool = bx[3] if bx.size() > 3 else false
		var rot: Vector3 = bx[4] if bx.size() > 4 else Vector3.ZERO
		_add_box(st, bx[0] as Vector3, bx[1] as Vector3, bx[2] as Color, em, rot)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.layers = 2
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(mi)
	return n

static func build_mob(cid: String, parent: Node3D, mat: Material) -> Dictionary:
	var p: Dictionary = {}
	match cid:
		"zelda_cow":
			# UNMISTAKABLE CUTE SPOTTED PASTORAL COW!
			var cream := Color("#F4EFE6")
			var spot  := Color("#523424")
			var snout := Color("#F0B0B4")
			var horn  := Color("#E6DCC2")
			var hoof  := Color("#362822")
			var red   := Color("#C83636")
			var gold  := Color("#F2C648")
			var eye   := Color("#1C1A22")
			p["body"] = _make_part(parent, "body", Vector3(0.0, 0.96, 0.0), [
				[Vector3(0.0, 0.0, 0.0), Vector3(0.92, 0.78, 1.50), cream],
				# Big unmistakable brown cow spots!
				[Vector3( 0.46,  0.14,  0.22), Vector3(0.06, 0.36, 0.48), spot],
				[Vector3(-0.46,  0.04, -0.24), Vector3(0.06, 0.42, 0.56), spot],
				[Vector3( 0.14,  0.40, -0.18), Vector3(0.44, 0.06, 0.46), spot],
				[Vector3(-0.46,  0.20,  0.38), Vector3(0.06, 0.24, 0.28), spot],
				# Pink udder underneath + red collar
				[Vector3(0.0, -0.42, -0.28), Vector3(0.42, 0.16, 0.36), snout],
				[Vector3(0.0,  0.02,  0.72), Vector3(0.76, 0.18, 0.14), red],
			], mat)
			p["head"] = _make_part(parent, "head", Vector3(0.0, 1.24, 0.88), [
				[Vector3(0.0, 0.0, 0.14), Vector3(0.62, 0.58, 0.62), cream],
				[Vector3(-0.18, 0.14, 0.18), Vector3(0.28, 0.28, 0.34), spot],
				# Cute wide pink muzzle & nostrils
				[Vector3(0.0, -0.12, 0.48), Vector3(0.56, 0.32, 0.26), snout],
				[Vector3(-0.13, -0.08, 0.62), Vector3(0.08, 0.08, 0.04), spot],
				[Vector3( 0.13, -0.08, 0.62), Vector3(0.08, 0.08, 0.04), spot],
				# Crisp dark eyes with bright highlight
				[Vector3(-0.32, 0.08, 0.28), Vector3(0.05, 0.14, 0.14), eye],
				[Vector3( 0.32, 0.08, 0.28), Vector3(0.05, 0.14, 0.14), eye],
				[Vector3(-0.33, 0.12, 0.32), Vector3(0.05, 0.05, 0.05), Color.WHITE, true],
				[Vector3( 0.33, 0.12, 0.32), Vector3(0.05, 0.05, 0.05), Color.WHITE, true],
				# Floppy ears & curved pale horns
				[Vector3(-0.42, 0.16, 0.04), Vector3(0.26, 0.14, 0.16), spot, false, Vector3(0.0, 0.0, 0.28)],
				[Vector3( 0.42, 0.16, 0.04), Vector3(0.26, 0.14, 0.16), cream, false, Vector3(0.0, 0.0, -0.28)],
				[Vector3(-0.24, 0.36, 0.06), Vector3(0.12, 0.26, 0.12), horn, false, Vector3(0.2, 0.0, 0.32)],
				[Vector3( 0.24, 0.36, 0.06), Vector3(0.12, 0.26, 0.12), horn, false, Vector3(0.2, 0.0, -0.32)],
			], mat)
			p["bell"] = _make_part(parent, "bell", Vector3(0.0, 0.86, 0.78), [
				[Vector3(0.0, -0.10, 0.0), Vector3(0.18, 0.22, 0.18), gold],
			], mat)
			p["tail"] = _make_part(parent, "tail", Vector3(0.0, 1.12, -0.76), [
				[Vector3(0.0, -0.24, -0.06), Vector3(0.10, 0.52, 0.10), cream, false, Vector3(0.22, 0.0, 0.0)],
				[Vector3(0.0, -0.52, -0.12), Vector3(0.18, 0.18, 0.18), spot],
			], mat)
			for lp in [["leg_fl", Vector3(-0.28, 0.58, 0.48)], ["leg_fr", Vector3(0.28, 0.58, 0.48)], ["leg_bl", Vector3(-0.28, 0.58, -0.48)], ["leg_br", Vector3(0.28, 0.58, -0.48)]]:
				p[lp[0]] = _make_part(parent, lp[0], lp[1] as Vector3, [
					[Vector3(0.0, -0.24, 0.0), Vector3(0.24, 0.48, 0.24), cream],
					[Vector3(0.0, -0.52, 0.0), Vector3(0.26, 0.14, 0.26), hoof],
				], mat)

		"seelie_spirit":
			# SERENE FLOATING CYAN SEELIE SPIRIT (Graceful teardrop wisp, gentle glow!)
			var cyan := Color("#6EE4FF")
			var sky  := Color("#A8F4FF")
			var deep := Color("#36A8E0")
			p["core"] = _make_part(parent, "core", Vector3.ZERO, [
				[Vector3(0.0, 0.0, 0.0), Vector3(0.56, 0.62, 0.54), cyan, true],
				[Vector3(0.0, 0.04, 0.16), Vector3(0.38, 0.40, 0.34), sky, true],
				[Vector3(-0.12, 0.06, 0.30), Vector3(0.08, 0.12, 0.06), Color("#183A5C"), true],
				[Vector3( 0.12, 0.06, 0.30), Vector3(0.08, 0.12, 0.06), Color("#183A5C"), true],
			], mat)
			p["horn_l"] = _make_part(parent, "horn_l", Vector3(-0.20, 0.30, -0.02), [
				[Vector3(-0.08, 0.16, -0.06), Vector3(0.12, 0.34, 0.12), sky, true, Vector3(-0.25, 0.0, 0.30)],
			], mat)
			p["horn_r"] = _make_part(parent, "horn_r", Vector3( 0.20, 0.30, -0.02), [
				[Vector3( 0.08, 0.16, -0.06), Vector3(0.12, 0.34, 0.12), sky, true, Vector3(-0.25, 0.0, -0.30)],
			], mat)
			p["fin_l"] = _make_part(parent, "fin_l", Vector3(-0.30, 0.02, -0.04), [
				[Vector3(-0.18, -0.04, -0.06), Vector3(0.36, 0.22, 0.10), deep, true, Vector3(0.0, 0.25, 0.25)],
			], mat)
			p["fin_r"] = _make_part(parent, "fin_r", Vector3( 0.30, 0.02, -0.04), [
				[Vector3( 0.18, -0.04, -0.06), Vector3(0.36, 0.22, 0.10), deep, true, Vector3(0.0, -0.25, -0.25)],
			], mat)
			p["tail"] = _make_part(parent, "tail", Vector3(0.0, -0.30, -0.06), [
				[Vector3(0.0, -0.18, -0.08), Vector3(0.24, 0.38, 0.22), deep, true, Vector3(0.22, 0.0, 0.0)],
				[Vector3(0.0, -0.44, -0.18), Vector3(0.14, 0.22, 0.14), sky, true],
			], mat)

		"zelda_slime":
			var body_c := Color("#46C8F0")
			var hi_c   := Color("#8CE6FF")
			var orb_c  := Color("#FFD648")
			p["shell"] = _make_part(parent, "shell", Vector3(0.0, 0.44, 0.0), [
				[Vector3(0.0, -0.04, 0.0), Vector3(1.04, 0.78, 1.04), body_c],
				[Vector3(0.0,  0.34, 0.0), Vector3(0.76, 0.26, 0.76), hi_c],
				[Vector3(-0.22, 0.06, 0.52), Vector3(0.14, 0.20, 0.06), Color("#182230")],
				[Vector3( 0.22, 0.06, 0.52), Vector3(0.14, 0.20, 0.06), Color("#182230")],
				[Vector3(-0.24, 0.12, 0.54), Vector3(0.06, 0.06, 0.05), Color.WHITE, true],
				[Vector3( 0.20, 0.12, 0.54), Vector3(0.06, 0.06, 0.05), Color.WHITE, true],
			], mat)
			p["core"] = _make_part(parent, "core", Vector3(0.0, 0.46, 0.0), [
				[Vector3(0.0, 0.0, 0.12), Vector3(0.32, 0.32, 0.32), orb_c, true],
			], mat)

		"cute_bird":
			var blue  := Color("#4E9CE8")
			var belly := Color("#EBF6FF")
			var beak  := Color("#F4B23E")
			p["body"] = _make_part(parent, "body", Vector3(0.0, 0.38, 0.0), [
				[Vector3(0.0, 0.0, 0.0), Vector3(0.54, 0.48, 0.68), blue],
				[Vector3(0.0, -0.08, 0.12), Vector3(0.42, 0.30, 0.48), belly],
			], mat)
			p["head"] = _make_part(parent, "head", Vector3(0.0, 0.66, 0.24), [
				[Vector3(0.0, 0.0, 0.0), Vector3(0.44, 0.40, 0.44), blue],
				[Vector3(0.0, -0.02, 0.28), Vector3(0.16, 0.12, 0.22), beak],
				[Vector3(-0.22, 0.06, 0.10), Vector3(0.05, 0.10, 0.10), Color("#141820")],
				[Vector3( 0.22, 0.06, 0.10), Vector3(0.05, 0.10, 0.10), Color("#141820")],
			], mat)
			p["wing_l"] = _make_part(parent, "wing_l", Vector3(-0.28, 0.44, 0.0), [
				[Vector3(-0.18, 0.0, 0.0), Vector3(0.36, 0.10, 0.46), blue.darkened(0.15)],
			], mat)
			p["wing_r"] = _make_part(parent, "wing_r", Vector3( 0.28, 0.44, 0.0), [
				[Vector3( 0.18, 0.0, 0.0), Vector3(0.36, 0.10, 0.46), blue.darkened(0.15)],
			], mat)
			p["tail"] = _make_part(parent, "tail", Vector3(0.0, 0.42, -0.36), [
				[Vector3(0.0, 0.04, -0.18), Vector3(0.28, 0.10, 0.36), blue.darkened(0.2), false, Vector3(0.24, 0.0, 0.0)],
			], mat)
			p["foot_l"] = _make_part(parent, "foot_l", Vector3(-0.12, 0.14, 0.02), [[Vector3(0.0, -0.06, 0.04), Vector3(0.08, 0.16, 0.16), beak]], mat)
			p["foot_r"] = _make_part(parent, "foot_r", Vector3( 0.12, 0.14, 0.02), [[Vector3(0.0, -0.06, 0.04), Vector3(0.08, 0.16, 0.16), beak]], mat)

		"retro_owl":
			var brn := Color("#7C5638")
			var crm := Color("#E2D0B4")
			var eye := Color("#FFD24C")
			p["body"] = _make_part(parent, "body", Vector3(0.0, 0.46, 0.0), [
				[Vector3(0.0, 0.0, 0.0), Vector3(0.60, 0.64, 0.56), brn],
				[Vector3(0.0, -0.04, 0.24), Vector3(0.42, 0.46, 0.14), crm],
			], mat)
			p["head"] = _make_part(parent, "head", Vector3(0.0, 0.88, 0.04), [
				[Vector3(0.0, 0.0, 0.0), Vector3(0.56, 0.44, 0.50), brn],
				[Vector3(-0.24, 0.24, 0.02), Vector3(0.14, 0.18, 0.14), brn.darkened(0.2)],
				[Vector3( 0.24, 0.24, 0.02), Vector3(0.14, 0.18, 0.14), brn.darkened(0.2)],
				[Vector3(-0.14, 0.04, 0.25), Vector3(0.16, 0.16, 0.06), eye, true],
				[Vector3( 0.14, 0.04, 0.25), Vector3(0.16, 0.16, 0.06), eye, true],
				[Vector3(0.0, -0.06, 0.28), Vector3(0.12, 0.12, 0.14), Color("#E6982E")],
			], mat)
			p["wing_l"] = _make_part(parent, "wing_l", Vector3(-0.32, 0.52, 0.0), [[Vector3(-0.14, -0.06, 0.0), Vector3(0.28, 0.46, 0.42), brn.darkened(0.18)]], mat)
			p["wing_r"] = _make_part(parent, "wing_r", Vector3( 0.32, 0.52, 0.0), [[Vector3( 0.14, -0.06, 0.0), Vector3(0.28, 0.46, 0.42), brn.darkened(0.18)]], mat)
			p["tail"] = _make_part(parent, "tail", Vector3(0.0, 0.26, -0.28), [[Vector3(0.0, -0.06, -0.14), Vector3(0.32, 0.12, 0.28), brn.darkened(0.22)]], mat)

		"retro_fox":
			var org := Color("#E26828")
			var wht := Color("#F6EFE4")
			var blk := Color("#241E1C")
			p["body"] = _make_part(parent, "body", Vector3(0.0, 0.58, 0.0), [
				[Vector3(0.0, 0.0, 0.0), Vector3(0.56, 0.48, 1.06), org],
				[Vector3(0.0, -0.14, 0.08), Vector3(0.42, 0.22, 0.88), wht],
			], mat)
			p["head"] = _make_part(parent, "head", Vector3(0.0, 0.84, 0.60), [
				[Vector3(0.0, 0.0, 0.08), Vector3(0.50, 0.42, 0.48), org],
				[Vector3(0.0, -0.08, 0.36), Vector3(0.26, 0.20, 0.28), wht],
				[Vector3(0.0, -0.04, 0.50), Vector3(0.12, 0.10, 0.08), blk],
				[Vector3(-0.18, 0.28, 0.02), Vector3(0.14, 0.24, 0.12), org],
				[Vector3( 0.18, 0.28, 0.02), Vector3(0.14, 0.24, 0.12), org],
				[Vector3(-0.25, 0.04, 0.20), Vector3(0.05, 0.10, 0.10), blk],
				[Vector3( 0.25, 0.04, 0.20), Vector3(0.05, 0.10, 0.10), blk],
			], mat)
			p["tail"] = _make_part(parent, "tail", Vector3(0.0, 0.64, -0.56), [
				[Vector3(0.0, 0.04, -0.30), Vector3(0.26, 0.26, 0.58), org, false, Vector3(0.16, 0.0, 0.0)],
				[Vector3(0.0, 0.08, -0.62), Vector3(0.22, 0.22, 0.26), wht],
			], mat)
			for lp in [["leg_fl", Vector3(-0.18, 0.36, 0.36)], ["leg_fr", Vector3(0.18, 0.36, 0.36)], ["leg_bl", Vector3(-0.18, 0.36, -0.36)], ["leg_br", Vector3(0.18, 0.36, -0.36)]]:
				p[lp[0]] = _make_part(parent, lp[0], lp[1] as Vector3, [
					[Vector3(0.0, -0.14, 0.0), Vector3(0.16, 0.28, 0.16), org],
					[Vector3(0.0, -0.30, 0.0), Vector3(0.17, 0.12, 0.17), blk],
				], mat)

		"mushroom_sprite":
			var cap := Color("#D83434")
			var wht := Color("#F6EFE2")
			var stm := Color("#EFE2C8")
			p["body"] = _make_part(parent, "body", Vector3(0.0, 0.44, 0.0), [
				[Vector3(0.0, 0.0, 0.0), Vector3(0.46, 0.56, 0.44), stm],
				[Vector3(-0.12, 0.08, 0.23), Vector3(0.08, 0.12, 0.05), Color("#181820")],
				[Vector3( 0.12, 0.08, 0.23), Vector3(0.08, 0.12, 0.05), Color("#181820")],
			], mat)
			p["cap"] = _make_part(parent, "cap", Vector3(0.0, 0.78, 0.0), [
				[Vector3(0.0, 0.04, 0.0), Vector3(1.06, 0.36, 1.06), cap],
				[Vector3(0.0, 0.26, 0.0), Vector3(0.74, 0.22, 0.74), cap],
				[Vector3(-0.34, 0.12,  0.34), Vector3(0.20, 0.14, 0.20), wht],
				[Vector3( 0.30, 0.14, -0.26), Vector3(0.22, 0.14, 0.22), wht],
				[Vector3( 0.04, 0.36,  0.14), Vector3(0.22, 0.08, 0.22), wht],
			], mat)
			p["arm_l"] = _make_part(parent, "arm_l", Vector3(-0.28, 0.48, 0.0), [[Vector3(-0.08, -0.10, 0.0), Vector3(0.14, 0.26, 0.14), stm]], mat)
			p["arm_r"] = _make_part(parent, "arm_r", Vector3( 0.28, 0.48, 0.0), [[Vector3( 0.08, -0.10, 0.0), Vector3(0.14, 0.26, 0.14), stm]], mat)
			p["leg_l"] = _make_part(parent, "leg_l", Vector3(-0.14, 0.18, 0.0), [[Vector3(0.0, -0.09, 0.0), Vector3(0.16, 0.18, 0.18), stm.darkened(0.12)]], mat)
			p["leg_r"] = _make_part(parent, "leg_r", Vector3( 0.14, 0.18, 0.0), [[Vector3(0.0, -0.09, 0.0), Vector3(0.16, 0.18, 0.18), stm.darkened(0.12)]], mat)

		"crystal_crab":
			var shl := Color("#D84A38")
			var cry := Color("#5EE8FF")
			p["body"] = _make_part(parent, "body", Vector3(0.0, 0.42, 0.0), [
				[Vector3(0.0, 0.0, 0.0), Vector3(0.96, 0.42, 0.72), shl],
				[Vector3(-0.22, 0.28, 0.30), Vector3(0.10, 0.20, 0.10), Color("#181822")],
				[Vector3( 0.22, 0.28, 0.30), Vector3(0.10, 0.20, 0.10), Color("#181822")],
			], mat)
			p["crystals"] = _make_part(parent, "crystals", Vector3(0.0, 0.66, -0.04), [
				[Vector3(0.0, 0.20, 0.0), Vector3(0.24, 0.48, 0.24), cry, true, Vector3(0.08, 0.2, 0.12)],
				[Vector3(-0.22, 0.12, -0.06), Vector3(0.18, 0.34, 0.18), cry.lightened(0.15), true, Vector3(-0.14, 0.0, 0.34)],
				[Vector3( 0.22, 0.10,  0.04), Vector3(0.16, 0.30, 0.16), cry.darkened(0.12), true, Vector3(0.16, 0.0, -0.32)],
			], mat)
			p["claw_l"] = _make_part(parent, "claw_l", Vector3(-0.56, 0.46, 0.34), [[Vector3(-0.14, 0.04, 0.20), Vector3(0.32, 0.24, 0.36), shl.lightened(0.12)]], mat)
			p["claw_r"] = _make_part(parent, "claw_r", Vector3( 0.56, 0.46, 0.34), [[Vector3( 0.14, 0.04, 0.20), Vector3(0.32, 0.24, 0.36), shl.lightened(0.12)]], mat)
			p["legs_l"] = _make_part(parent, "legs_l", Vector3(-0.48, 0.26, 0.0), [
				[Vector3(-0.18, -0.10,  0.18), Vector3(0.34, 0.12, 0.12), shl.darkened(0.2)],
				[Vector3(-0.20, -0.10,  0.00), Vector3(0.36, 0.12, 0.12), shl.darkened(0.2)],
				[Vector3(-0.18, -0.10, -0.18), Vector3(0.34, 0.12, 0.12), shl.darkened(0.2)],
			], mat)
			p["legs_r"] = _make_part(parent, "legs_r", Vector3( 0.48, 0.26, 0.0), [
				[Vector3( 0.18, -0.10,  0.18), Vector3(0.34, 0.12, 0.12), shl.darkened(0.2)],
				[Vector3( 0.20, -0.10,  0.00), Vector3(0.36, 0.12, 0.12), shl.darkened(0.2)],
				[Vector3( 0.18, -0.10, -0.18), Vector3(0.34, 0.12, 0.12), shl.darkened(0.2)],
			], mat)

		"mech_golem":
			var stn := Color("#6E7478")
			var mss := Color("#4A7E44")
			var brz := Color("#9A7442")
			var glw := Color("#FFB838")
			p["torso"] = _make_part(parent, "torso", Vector3(0.0, 1.56, 0.0), [
				[Vector3(0.0, 0.0, 0.0), Vector3(1.48, 1.32, 1.02), stn],
				[Vector3(-0.36, 0.48, 0.06), Vector3(0.68, 0.42, 0.96), mss],
				[Vector3(0.0, 0.08, 0.52), Vector3(0.36, 0.36, 0.10), glw, true],
			], mat)
			p["head"] = _make_part(parent, "head", Vector3(0.0, 2.40, 0.14), [
				[Vector3(0.0, 0.0, 0.0), Vector3(0.66, 0.54, 0.62), stn.darkened(0.08)],
				[Vector3(0.0, 0.02, 0.32), Vector3(0.38, 0.14, 0.06), glw, true],
			], mat)
			p["gear_f"] = _make_part(parent, "gear_f", Vector3(0.0, 1.72, -0.58), [[Vector3.ZERO, Vector3(0.76, 0.76, 0.14), brz, false, Vector3(0.0, 0.0, 0.78)]], mat)
			p["gear_b"] = _make_part(parent, "gear_b", Vector3(0.42, 2.02, -0.56), [[Vector3.ZERO, Vector3(0.48, 0.48, 0.12), brz]], mat)
			p["bell"] = _make_part(parent, "bell", Vector3(0.0, 0.94, 0.46), [[Vector3.ZERO, Vector3(0.24, 0.28, 0.24), brz]], mat)
			p["arm_heavy"] = _make_part(parent, "arm_heavy", Vector3(-0.96, 1.98, 0.0), [
				[Vector3(-0.14, -0.62, 0.0), Vector3(0.50, 1.38, 0.52), stn],
				[Vector3(-0.16, -1.24, 0.06), Vector3(0.58, 0.42, 0.60), brz],
			], mat)
			p["arm_lantern"] = _make_part(parent, "arm_lantern", Vector3(0.96, 1.98, 0.0), [
				[Vector3(0.12, -0.56, 0.0), Vector3(0.44, 1.24, 0.46), stn],
			], mat)
			p["lantern"] = _make_part(parent, "lantern", Vector3(1.12, 0.76, 0.26), [
				[Vector3(0.0, -0.14, 0.0), Vector3(0.30, 0.38, 0.30), glw, true],
				[Vector3(0.0,  0.08, 0.0), Vector3(0.34, 0.10, 0.34), brz],
			], mat)
			p["leg_l"] = _make_part(parent, "leg_l", Vector3(-0.42, 0.92, 0.0), [[Vector3(0.0, -0.46, 0.0), Vector3(0.52, 0.92, 0.58), stn.darkened(0.12)]], mat)
			p["leg_r"] = _make_part(parent, "leg_r", Vector3( 0.42, 0.92, 0.0), [[Vector3(0.0, -0.46, 0.0), Vector3(0.52, 0.92, 0.58), stn.darkened(0.12)]], mat)

		"floating_scarecrow":
			var coat := Color("#5A4234")
			var hat  := Color("#3C2E28")
			var strw := Color("#E2BC58")
			var eye  := Color("#FF9E2C")
			p["body"] = _make_part(parent, "body", Vector3(0.0, 1.15, 0.0), [
				[Vector3(0.0, 0.0, 0.0), Vector3(0.76, 0.92, 0.46), coat],
				[Vector3(0.0, -0.52, 0.0), Vector3(0.54, 0.32, 0.34), strw],
			], mat)
			p["head"] = _make_part(parent, "head", Vector3(0.0, 1.84, 0.0), [
				[Vector3(0.0, 0.0, 0.0), Vector3(0.54, 0.54, 0.52), Color("#C8A26A")],
				[Vector3(-0.14, 0.06, 0.27), Vector3(0.12, 0.10, 0.05), eye, true],
				[Vector3( 0.14, 0.06, 0.27), Vector3(0.12, 0.10, 0.05), eye, true],
				[Vector3(0.0, 0.30, 0.0), Vector3(1.16, 0.10, 1.12), hat],
				[Vector3(0.0, 0.58, -0.04), Vector3(0.58, 0.52, 0.58), hat, false, Vector3(-0.14, 0.0, 0.16)],
			], mat)
			p["arm_l"] = _make_part(parent, "arm_l", Vector3(-0.46, 1.48, 0.0), [[Vector3(-0.36, -0.04, 0.0), Vector3(0.72, 0.22, 0.22), coat]], mat)
			p["arm_r"] = _make_part(parent, "arm_r", Vector3( 0.46, 1.48, 0.0), [[Vector3( 0.36, -0.04, 0.0), Vector3(0.72, 0.22, 0.22), coat]], mat)
			p["wisps"] = _make_part(parent, "wisps", Vector3(0.0, 1.25, 0.0), [
				[Vector3( 0.85, 0.12,  0.0), Vector3(0.18, 0.18, 0.18), eye, true],
				[Vector3(-0.85, -0.10, 0.0), Vector3(0.18, 0.18, 0.18), eye, true],
			], mat)

		"retro_zombie":
			var zskn := Color("#6E9E58")
			var shrt := Color("#3E6E78")
			var pant := Color("#3C3852")
			p["body"] = _make_part(parent, "body", Vector3(0.0, 1.12, 0.0), [[Vector3.ZERO, Vector3(0.62, 0.78, 0.38), shrt]], mat)
			p["head"] = _make_part(parent, "head", Vector3(0.0, 1.72, 0.04), [
				[Vector3.ZERO, Vector3(0.54, 0.54, 0.52), zskn],
				[Vector3(-0.14, 0.04, 0.27), Vector3(0.12, 0.10, 0.05), Color("#1E241C")],
				[Vector3( 0.14, 0.04, 0.27), Vector3(0.12, 0.10, 0.05), Color("#1E241C")],
			], mat)
			p["arm_l"] = _make_part(parent, "arm_l", Vector3(-0.42, 1.40, 0.0), [[Vector3(0.0, -0.32, 0.20), Vector3(0.22, 0.68, 0.22), zskn, false, Vector3(-1.2, 0.0, 0.0)]], mat)
			p["arm_r"] = _make_part(parent, "arm_r", Vector3( 0.42, 1.40, 0.0), [[Vector3(0.0, -0.32, 0.20), Vector3(0.22, 0.68, 0.22), zskn, false, Vector3(-1.2, 0.0, 0.0)]], mat)
			p["leg_l"] = _make_part(parent, "leg_l", Vector3(-0.18, 0.72, 0.0), [[Vector3(0.0, -0.36, 0.0), Vector3(0.24, 0.72, 0.26), pant]], mat)
			p["leg_r"] = _make_part(parent, "leg_r", Vector3( 0.18, 0.72, 0.0), [[Vector3(0.0, -0.36, 0.0), Vector3(0.24, 0.72, 0.26), pant]], mat)

		"skeleton_crossbow":
			var bone := Color("#E4DEC8")
			var wood := Color("#6E4A2C")
			p["body"] = _make_part(parent, "body", Vector3(0.0, 1.12, 0.0), [
				[Vector3(0.0, 0.08, 0.0), Vector3(0.54, 0.64, 0.30), bone],
				[Vector3(0.0, 0.06, 0.16), Vector3(0.42, 0.08, 0.06), Color("#36343A")],
				[Vector3(0.0, -0.10, 0.16), Vector3(0.42, 0.08, 0.06), Color("#36343A")],
			], mat)
			p["head"] = _make_part(parent, "head", Vector3(0.0, 1.70, 0.0), [
				[Vector3.ZERO, Vector3(0.52, 0.52, 0.50), bone],
				[Vector3(-0.14, 0.04, 0.26), Vector3(0.12, 0.12, 0.06), Color("#1C1A22")],
				[Vector3( 0.14, 0.04, 0.26), Vector3(0.12, 0.12, 0.06), Color("#1C1A22")],
			], mat)
			p["arm_l"] = _make_part(parent, "arm_l", Vector3(-0.38, 1.38, 0.0), [[Vector3(0.0, -0.30, 0.0), Vector3(0.16, 0.64, 0.16), bone]], mat)
			p["arm_r"] = _make_part(parent, "arm_r", Vector3( 0.38, 1.38, 0.0), [[Vector3(0.0, -0.30, 0.0), Vector3(0.16, 0.64, 0.16), bone]], mat)
			p["crossbow"] = _make_part(parent, "crossbow", Vector3(0.38, 1.18, 0.36), [
				[Vector3(0.0, 0.0, 0.14), Vector3(0.12, 0.12, 0.62), wood],
				[Vector3(0.0, 0.0, 0.36), Vector3(0.74, 0.10, 0.12), Color("#5A626C")],
			], mat)
			p["leg_l"] = _make_part(parent, "leg_l", Vector3(-0.16, 0.72, 0.0), [[Vector3(0.0, -0.36, 0.0), Vector3(0.16, 0.72, 0.18), bone]], mat)
			p["leg_r"] = _make_part(parent, "leg_r", Vector3( 0.16, 0.72, 0.0), [[Vector3(0.0, -0.36, 0.0), Vector3(0.16, 0.72, 0.18), bone]], mat)

	return p
