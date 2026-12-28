extends Control
## The three tactical scopes (8x sniper, 4x ACOG, 2x SMG) and their reticles.
##
## The reticles are drawn here in code: mil-dot for the 8x, the PUBG-style red
## chevron ladder for the 4x and the glowing ring for the 2x.

signal scope_opened(scope_type: String)
signal scope_closed
signal zoom_changed(zoom: float)

const RETICLE_8X := Color(0.02, 0.02, 0.02, 0.92)
const RETICLE_4X := Color(1.0, 0.16, 0.12, 0.95)
const RETICLE_2X_GREEN := Color(0.25, 1.0, 0.35, 0.95)
const RETICLE_2X_RED := Color(1.0, 0.22, 0.2, 0.95)

const FOV_8X_MIN := 10.0
const FOV_8X_MAX := 20.0
const FOV_4X := 22.0
const FOV_2X := 38.0
const FOV_HIP := 70.0

@onready var scope_layer: Control = get_parent() as Control
@onready var scope_8x: Control = get_node_or_null("../Scope8X") as Control
@onready var scope_4x: Control = get_node_or_null("../Scope4X") as Control
@onready var scope_2x: Control = get_node_or_null("../Scope2X") as Control
@onready var zoom_slider: VSlider = get_node_or_null("../Scope8X/ZoomSlider") as VSlider
@onready var zoom_label: Label = get_node_or_null("../Scope8X/ZoomLabel") as Label
@onready var color_toggle: Button = get_node_or_null("../Scope2X/ColorToggleButton") as Button

var active_type: String = ""
var is_scoped: bool = false
var zoom: float = 8.0
var ring_is_green: bool = true

var _camera: Camera3D = null
var _rig: Node3D = null
var _gyro: Node = null
var _weapon: WeaponResource = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_apply_lens_settings()
	if scope_layer != null:
		scope_layer.visible = false
	_hide_all()
	if zoom_slider != null:
		zoom_slider.min_value = 4.0
		zoom_slider.max_value = 8.0
		zoom_slider.step = 0.1
		zoom_slider.value = 8.0
		zoom_slider.value_changed.connect(_on_zoom_changed)
	if color_toggle != null:
		color_toggle.pressed.connect(_on_color_toggle)
	GameState.loadout_changed.connect(_refresh_weapon)
	_refresh_weapon()


func _refresh_weapon() -> void:
	_weapon = GameState.equipped_weapon()
	if is_scoped and _weapon != null:
		open_scope()


func _apply_lens_settings() -> void:
	_set_darkness(scope_8x, 0.88)
	_set_darkness(scope_4x, 0.50)
	_set_darkness(scope_2x, 0.30)


func _set_darkness(scope: Control, value: float) -> void:
	if scope == null:
		return
	for child in scope.get_children():
		if child is ColorRect:
			var rect := child as ColorRect
			if rect.material is ShaderMaterial:
				(rect.material as ShaderMaterial).set_shader_parameter("outside_darkness", value)


func _hide_all() -> void:
	for scope in [scope_8x, scope_4x, scope_2x]:
		if scope != null:
			scope.visible = false


func _resolve_nodes() -> void:
	if _camera == null:
		_camera = get_viewport().get_camera_3d()
	if _camera != null and _gyro == null:
		_gyro = _camera.get_node_or_null("GyroController")
	if _rig == null:
		_rig = get_tree().get_first_node_in_group("fps_rig") as Node3D


func toggle_scope() -> void:
	if is_scoped:
		close_scope()
	else:
		open_scope()


func open_scope() -> void:
	_resolve_nodes()
	_weapon = GameState.equipped_weapon()
	if _weapon == null:
		return
	active_type = _weapon.scope_type
	_hide_all()
	match active_type:
		"8X":
			if scope_8x != null:
				scope_8x.visible = true
			_apply_zoom_fov()
		"4X":
			if scope_4x != null:
				scope_4x.visible = true
			_set_fov(FOV_4X)
			_set_gyro_scale(GameState.scope_4x_gyro_sensitivity)
		_:
			active_type = "2X"
			if scope_2x != null:
				scope_2x.visible = true
			_set_fov(FOV_2X)
			_set_gyro_scale(GameState.scope_2x_gyro_sensitivity)
	if scope_layer != null:
		scope_layer.visible = true
	if _rig != null:
		_rig.visible = false
	is_scoped = true
	queue_redraw()
	scope_opened.emit(active_type)


func close_scope() -> void:
	is_scoped = false
	_hide_all()
	if scope_layer != null:
		scope_layer.visible = false
	if _rig != null:
		_rig.visible = true
	_set_fov(FOV_HIP)
	_set_gyro_scale(1.0)
	queue_redraw()
	scope_closed.emit()


func _set_fov(value: float) -> void:
	_resolve_nodes()
	if _camera != null:
		_camera.fov = value


func _set_gyro_scale(scale: float) -> void:
	_resolve_nodes()
	if _gyro != null and _gyro.has_method("set_sensitivity"):
		_gyro.call("set_sensitivity", scale)


func _apply_zoom_fov() -> void:
	var t := clampf((zoom - 4.0) / 4.0, 0.0, 1.0)
	_set_fov(lerpf(FOV_8X_MAX, FOV_8X_MIN, t))
	var gyro_scale := lerpf(GameState.scope_8x_gyro_sensitivity * 1.6, GameState.scope_8x_gyro_sensitivity, t)
	_set_gyro_scale(gyro_scale)
	if zoom_label != null:
		zoom_label.text = "%.1fX" % zoom


func _on_zoom_changed(value: float) -> void:
	zoom = value
	if is_scoped and active_type == "8X":
		_apply_zoom_fov()
	zoom_changed.emit(value)
	queue_redraw()


func _on_color_toggle() -> void:
	ring_is_green = not ring_is_green
	queue_redraw()


func _draw() -> void:
	if not is_scoped:
		return
	var view := size
	var center := view * 0.5
	var radius := minf(view.x, view.y) * 0.38
	match active_type:
		"8X":
			_draw_mil_dot(center, radius)
		"4X":
			_draw_chevron_reticle(center, radius)
		"2X":
			_draw_ring_reticle(center, radius)


# ------------------------------------------------------------------ reticles --
func _draw_mil_dot(center: Vector2, radius: float) -> void:
	var line := Color(0.02, 0.02, 0.02, 0.9)
	var glow := Color(1.0, 1.0, 1.0, 0.25)
	draw_line(Vector2(center.x - radius, center.y), Vector2(center.x + radius, center.y), glow, 3.0, true)
	draw_line(Vector2(center.x, center.y - radius), Vector2(center.x, center.y + radius), glow, 3.0, true)
	draw_line(Vector2(center.x - radius, center.y), Vector2(center.x + radius, center.y), line, 1.4, true)
	draw_line(Vector2(center.x, center.y - radius), Vector2(center.x, center.y + radius), line, 1.4, true)
	var step := radius * 0.11
	for i in range(1, 6):
		var y := center.y + step * float(i)
		if y > center.y + radius * 0.92:
			break
		draw_circle(Vector2(center.x, y), 2.4, line)
		var x_off := step * float(i) * 0.8
		if center.x - x_off > center.x - radius * 0.9:
			draw_circle(Vector2(center.x - x_off, center.y), 2.0, line)
			draw_circle(Vector2(center.x + x_off, center.y), 2.0, line)
	draw_line(Vector2(center.x - radius, center.y), Vector2(center.x - radius * 0.62, center.y), line, 4.0, true)
	draw_line(Vector2(center.x + radius * 0.62, center.y), Vector2(center.x + radius, center.y), line, 4.0, true)
	draw_circle(center, 1.8, line)
	_draw_caption(center, radius, "ZEROING DISTANCE\n100m")


func _draw_chevron_reticle(center: Vector2, radius: float) -> void:
	var col := RETICLE_4X
	var glow := Color(1.0, 0.35, 0.2, 0.35)
	var tip := center + Vector2(0.0, radius * 0.045)
	# Red chevron: two thick strokes meeting at the aiming point.
	var left := tip + Vector2(-radius * 0.062, -radius * 0.085)
	var right := tip + Vector2(radius * 0.062, -radius * 0.085)
	draw_line(left, tip, glow, 7.0, true)
	draw_line(tip, right, glow, 7.0, true)
	draw_line(left, tip, col, 3.2, true)
	draw_line(tip, right, col, 3.2, true)

	var ladder_x := center.x
	var y := center.y + radius * 0.06
	for i in range(4):
		y += radius * 0.105
		var half := radius * (0.115 - float(i) * 0.022)
		draw_line(Vector2(ladder_x - half, y), Vector2(ladder_x + half, y), col, 2.0, true)
		draw_string(ThemeDB.fallback_font, Vector2(ladder_x + half + 6.0, y + 5.0),
			"%dm" % (100 * (i + 1)), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1, 1, 1, 0.7))
	draw_line(Vector2(ladder_x, center.y + radius * 0.06), Vector2(ladder_x, y), col, 1.6, true)
	draw_line(Vector2(center.x - radius * 0.42, center.y), Vector2(center.x - radius * 0.12, center.y), col, 2.0, true)
	draw_line(Vector2(center.x + radius * 0.12, center.y), Vector2(center.x + radius * 0.42, center.y), col, 2.0, true)
	for i in range(1, 4):
		var x := center.x - radius * 0.42 + radius * 0.1 * float(i)
		draw_line(Vector2(x, center.y - 5.0), Vector2(x, center.y + 5.0), col, 1.6, true)
		var xr := center.x + radius * 0.12 + radius * 0.1 * float(i)
		draw_line(Vector2(xr, center.y - 5.0), Vector2(xr, center.y + 5.0), col, 1.6, true)
	_draw_caption(center, radius, "ZEROING DISTANCE\n100m")


func _draw_ring_reticle(center: Vector2, radius: float) -> void:
	var col := RETICLE_2X_GREEN if ring_is_green else RETICLE_2X_RED
	var glow := Color(col.r, col.g, col.b, 0.28)
	draw_arc(center, radius * 0.19, 0.0, TAU, 64, glow, 7.0, true)
	draw_arc(center, radius * 0.19, 0.0, TAU, 64, col, 2.6, true)
	draw_circle(center, radius * 0.016, col)
	for i in 4:
		var ang := TAU * float(i) / 4.0
		var dir := Vector2(cos(ang), sin(ang))
		draw_line(center + dir * radius * 0.19, center + dir * radius * 0.26, col, 2.2, true)
	_draw_caption(center, radius, "2X TACTICAL")


func _draw_caption(center: Vector2, radius: float, text: String) -> void:
	var font := ThemeDB.fallback_font
	var lines := text.split("\n")
	var y := center.y + radius * 1.12
	for i in lines.size():
		draw_string(font, Vector2(center.x - 70.0, y + float(i) * 16.0), lines[i],
			HORIZONTAL_ALIGNMENT_CENTER, 140.0, 13, Color(1, 1, 1, 0.65))
