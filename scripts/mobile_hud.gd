class_name MobileHUD
extends CanvasLayer

signal move_vector_changed(vec: Vector2)
signal camera_dragged(delta: Vector2)
signal jump_pressed()
signal dash_pressed()
signal fly_toggled()
signal style_cycled()
signal reset_pressed()

var root_ctrl: Control
var biome_label: Label
var fps_label: Label
var fly_btn: Button
var style_btn: Button
var hint_label: Label

# Virtual Joystick state (multi-touch safe!)
var _joy_touch_id := -1
var _joy_center := Vector2(148.0, 560.0)
var _joy_knob := Vector2.ZERO
const JOY_RADIUS := 74.0

# Camera orbit drag state (right side of screen)
var _cam_touch_id := -1
var _last_cam_pos := Vector2.ZERO

var _joy_canvas: Control
var _ui_buttons: Array[Control] = []

func _ready() -> void:
	layer = 10
	root_ctrl = Control.new()
	root_ctrl.name = "HUDRoot"
	root_ctrl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root_ctrl)

	_build_joystick_overlay()
	_build_top_bar()
	_build_action_buttons()

func _make_parchment_style(bg: Color, border: Color, radius := 16, border_w := 3) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	sb.shadow_color = Color(0.08, 0.06, 0.04, 0.35)
	sb.shadow_size = 4
	sb.shadow_offset = Vector2(0, 3)
	return sb

func _style_button(btn: Button, bg: Color, pressed_bg: Color, text_col := Color(0.20, 0.14, 0.10), font_sz := 18, radius := 18) -> void:
	var border := Color(0.36, 0.27, 0.18)
	btn.add_theme_stylebox_override("normal", _make_parchment_style(bg, border, radius, 3))
	btn.add_theme_stylebox_override("hover", _make_parchment_style(bg.lightened(0.06), border, radius, 3))
	btn.add_theme_stylebox_override("pressed", _make_parchment_style(pressed_bg, border, radius, 3))
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	btn.add_theme_color_override("font_color", text_col)
	btn.add_theme_color_override("font_hover_color", text_col)
	btn.add_theme_color_override("font_pressed_color", text_col)
	btn.add_theme_font_size_override("font_size", font_sz)
	_ui_buttons.append(btn)

func _build_top_bar() -> void:
	# Top-left stylized parchment banner (inspired by Prints 1, 3, 5!)
	var badge := PanelContainer.new()
	badge.position = Vector2(20, 16)
	badge.add_theme_stylebox_override("panel", _make_parchment_style(Color(0.93, 0.87, 0.72, 0.94), Color(0.36, 0.27, 0.18), 14, 3))
	root_ctrl.add_child(badge)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 14)
	badge.add_child(hbox)

	biome_label = Label.new()
	biome_label.text = "TERARIUM  |  Prado das Flores"
	biome_label.add_theme_color_override("font_color", Color(0.20, 0.14, 0.10))
	biome_label.add_theme_font_size_override("font_size", 18)
	hbox.add_child(biome_label)

	fps_label = Label.new()
	fps_label.text = "60 FPS"
	fps_label.add_theme_color_override("font_color", Color(0.24, 0.48, 0.22))
	fps_label.add_theme_font_size_override("font_size", 16)
	hbox.add_child(fps_label)

	# Top-right compact dev tools (Fly mode, Shader style toggle, Reset)
	var top_right := HBoxContainer.new()
	top_right.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	top_right.offset_left = -450
	top_right.offset_top = 16
	top_right.offset_right = -20
	top_right.offset_bottom = 64
	top_right.alignment = BoxContainer.ALIGNMENT_END
	top_right.add_theme_constant_override("separation", 10)
	root_ctrl.add_child(top_right)

	style_btn = Button.new()
	style_btn.text = "PADRAO"
	_style_button(style_btn, Color(0.92, 0.86, 0.72, 0.94), Color(0.80, 0.72, 0.56, 0.96), Color(0.20, 0.14, 0.10), 15, 12)
	style_btn.pressed.connect(func(): style_cycled.emit())
	top_right.add_child(style_btn)

	fly_btn = Button.new()
	fly_btn.text = "MODO: PEDRA"
	_style_button(fly_btn, Color(0.86, 0.92, 0.78, 0.94), Color(0.72, 0.82, 0.62, 0.96), Color(0.16, 0.24, 0.14), 15, 12)
	fly_btn.pressed.connect(func(): fly_toggled.emit())
	top_right.add_child(fly_btn)

	var reset_btn := Button.new()
	reset_btn.text = "INICIO"
	_style_button(reset_btn, Color(0.93, 0.82, 0.72, 0.94), Color(0.82, 0.68, 0.56, 0.96), Color(0.26, 0.14, 0.10), 15, 12)
	reset_btn.pressed.connect(func(): reset_pressed.emit())
	top_right.add_child(reset_btn)

	# Subtle bottom-center helper banner
	hint_label = Label.new()
	hint_label.text = "Arraste a direita para girar camera  |  Mundo Infinito: explore em qualquer direcao"
	hint_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	hint_label.offset_top = -34
	hint_label.offset_bottom = -8
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_label.add_theme_color_override("font_color", Color(0.98, 0.96, 0.88, 0.88))
	hint_label.add_theme_color_override("font_outline_color", Color(0.12, 0.10, 0.08, 0.85))
	hint_label.add_theme_constant_override("outline_size", 4)
	hint_label.add_theme_font_size_override("font_size", 14)
	root_ctrl.add_child(hint_label)

func _build_action_buttons() -> void:
	# Bottom-right thumb action buttons (Jump & Roll Boost/Smash)
	var jump_btn := Button.new()
	jump_btn.text = "PULAR"
	jump_btn.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	jump_btn.offset_left = -152
	jump_btn.offset_top = -146
	jump_btn.offset_right = -26
	jump_btn.offset_bottom = -52
	_style_button(jump_btn, Color(0.46, 0.80, 0.42, 0.92), Color(0.32, 0.66, 0.30, 0.96), Color(0.10, 0.20, 0.10), 20, 44)
	jump_btn.button_down.connect(func(): jump_pressed.emit())
	root_ctrl.add_child(jump_btn)

	var dash_btn := Button.new()
	dash_btn.text = "IMPULSO"
	dash_btn.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	dash_btn.offset_left = -286
	dash_btn.offset_top = -126
	dash_btn.offset_right = -166
	dash_btn.offset_bottom = -46
	_style_button(dash_btn, Color(0.95, 0.78, 0.36, 0.92), Color(0.84, 0.64, 0.22, 0.96), Color(0.24, 0.15, 0.06), 17, 38)
	dash_btn.button_down.connect(func(): dash_pressed.emit())
	root_ctrl.add_child(dash_btn)

func _build_joystick_overlay() -> void:
	_joy_canvas = Control.new()
	_joy_canvas.name = "JoystickOverlay"
	_joy_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_joy_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_joy_canvas.draw.connect(_draw_joystick)
	root_ctrl.add_child(_joy_canvas)

func _draw_joystick() -> void:
	var vp_size := get_viewport().get_visible_rect().size
	if _joy_touch_id == -1:
		_joy_center = Vector2(138.0, vp_size.y - 134.0)

	# Stylized translucent parchment joystick ring + stone knob
	_joy_canvas.draw_circle(_joy_center, JOY_RADIUS, Color(0.93, 0.87, 0.72, 0.28))
	_joy_canvas.draw_arc(_joy_center, JOY_RADIUS, 0.0, TAU, 32, Color(0.36, 0.27, 0.18, 0.72), 4.0)
	_joy_canvas.draw_arc(_joy_center, JOY_RADIUS * 0.45, 0.0, TAU, 24, Color(0.95, 0.91, 0.80, 0.35), 2.0)

	var knob_pos := _joy_center + _joy_knob
	_joy_canvas.draw_circle(knob_pos + Vector2(0, 3), 30.0, Color(0.10, 0.08, 0.06, 0.32))
	_joy_canvas.draw_circle(knob_pos, 30.0, Color(0.84, 0.79, 0.68, 0.92))
	_joy_canvas.draw_arc(knob_pos, 30.0, 0.0, TAU, 24, Color(0.36, 0.27, 0.18, 0.90), 3.0)

func _is_over_button(pos: Vector2) -> bool:
	for b in _ui_buttons:
		if b.get_global_rect().grow(8.0).has_point(pos):
			return true
	return false

func _input(event: InputEvent) -> void:
	var vp_size := get_viewport().get_visible_rect().size
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			if _is_over_button(st.position):
				return
			if st.position.x < vp_size.x * 0.46 and _joy_touch_id == -1:
				_joy_touch_id = st.index
				_joy_center = Vector2(clampf(st.position.x, 96.0, vp_size.x * 0.38), clampf(st.position.y, 120.0, vp_size.y - 96.0))
				_joy_knob = Vector2.ZERO
				_joy_canvas.queue_redraw()
			elif st.position.x >= vp_size.x * 0.46 and _cam_touch_id == -1:
				_cam_touch_id = st.index
				_last_cam_pos = st.position
		else:
			if st.index == _joy_touch_id:
				_joy_touch_id = -1
				_joy_knob = Vector2.ZERO
				move_vector_changed.emit(Vector2.ZERO)
				_joy_canvas.queue_redraw()
			elif st.index == _cam_touch_id:
				_cam_touch_id = -1

	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if sd.index == _joy_touch_id:
			var diff := sd.position - _joy_center
			if diff.length() > JOY_RADIUS:
				diff = diff.normalized() * JOY_RADIUS
			_joy_knob = diff
			move_vector_changed.emit(diff / JOY_RADIUS)
			_joy_canvas.queue_redraw()
		elif sd.index == _cam_touch_id:
			var delta_pos := sd.position - _last_cam_pos
			_last_cam_pos = sd.position
			camera_dragged.emit(delta_pos)

func update_status(biome: String, fps: int, is_fly: bool, style_name: String) -> void:
	biome_label.text = "TERARIUM  |  " + biome
	fps_label.text = str(fps) + " FPS"
	fly_btn.text = "MODO: VOAR" if is_fly else "MODO: PEDRA"
	style_btn.text = style_name
