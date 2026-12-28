extends Control
## Draws every HUD icon procedurally, so the project ships with no image assets.

@export_enum("bullet", "scope", "reload", "switch", "flashbang", "smoke", "frag", "medkit", "gyro", "scoreboard", "capture", "crosshair", "chevron")
var icon_kind: String = "bullet":
	set(value):
		icon_kind = value
		queue_redraw()

@export var icon_color: Color = Color(1.0, 0.98, 0.92, 1.0):
	set(value):
		icon_color = value
		queue_redraw()

@export var outline_color: Color = Color(0.0, 0.0, 0.0, 0.55):
	set(value):
		outline_color = value
		queue_redraw()

@export var stroke: float = 3.0:
	set(value):
		stroke = value
		queue_redraw()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	resized.connect(queue_redraw)


func _draw() -> void:
	var s := minf(size.x, size.y)
	if s <= 4.0:
		return
	var c := size * 0.5
	var r := s * 0.36
	var w := maxf(stroke, s * 0.055)
	match icon_kind:
		"bullet":
			_draw_bullet(c, s, w)
		"scope":
			_draw_scope(c, r, w)
		"reload":
			_draw_reload(c, r, w)
		"switch":
			_draw_switch(c, r, w)
		"flashbang":
			_draw_flashbang(c, r, w)
		"smoke":
			_draw_smoke(c, r, w)
		"frag":
			_draw_frag(c, r, w)
		"medkit":
			_draw_medkit(c, r, w)
		"gyro":
			_draw_gyro(c, r, w)
		"scoreboard":
			_draw_scoreboard(c, r, w)
		"capture":
			_draw_capture(c, r, w)
		"crosshair":
			_draw_crosshair(c, r, w)
		"chevron":
			_draw_chevron(c, r, w)


func _draw_bullet(c: Vector2, s: float, w: float) -> void:
	var h := s * 0.34
	var bw := s * 0.13
	var points := PackedVector2Array([
		c + Vector2(0.0, -h),
		c + Vector2(bw, -h * 0.42),
		c + Vector2(bw, h * 0.55),
		c + Vector2(-bw, h * 0.55),
		c + Vector2(-bw, -h * 0.42),
	])
	draw_colored_polygon(points, icon_color)
	draw_polyline(points + PackedVector2Array([points[0]]), outline_color, w * 0.5, true)
	# Casing ring at the base.
	draw_line(c + Vector2(-bw, h * 0.36), c + Vector2(bw, h * 0.36), outline_color, w * 0.7, true)
	# Highlight down the middle.
	draw_line(c + Vector2(0.0, -h * 0.5), c + Vector2(0.0, h * 0.3), Color(1, 1, 1, 0.55), w * 0.5, true)


func _draw_scope(c: Vector2, r: float, w: float) -> void:
	draw_arc(c, r, 0.0, TAU, 48, icon_color, w, true)
	draw_arc(c, r * 0.62, 0.0, TAU, 40, Color(icon_color.r, icon_color.g, icon_color.b, 0.45), w * 0.6, true)
	draw_line(c + Vector2(-r * 1.25, 0.0), c + Vector2(-r * 0.35, 0.0), icon_color, w * 0.8, true)
	draw_line(c + Vector2(r * 0.35, 0.0), c + Vector2(r * 1.25, 0.0), icon_color, w * 0.8, true)
	draw_line(c + Vector2(0.0, -r * 1.25), c + Vector2(0.0, -r * 0.35), icon_color, w * 0.8, true)
	draw_line(c + Vector2(0.0, r * 0.35), c + Vector2(0.0, r * 1.25), icon_color, w * 0.8, true)
	draw_circle(c, w * 0.9, icon_color)


func _draw_reload(c: Vector2, r: float, w: float) -> void:
	draw_arc(c, r, deg_to_rad(35.0), deg_to_rad(300.0), 40, icon_color, w, true)
	var tip := c + Vector2(cos(deg_to_rad(300.0)), sin(deg_to_rad(300.0))) * r
	var head := PackedVector2Array([
		tip + Vector2(-r * 0.26, -r * 0.05),
		tip + Vector2(r * 0.2, r * 0.12),
		tip + Vector2(-r * 0.12, r * 0.32),
	])
	draw_colored_polygon(head, icon_color)
	draw_arc(c, r * 0.55, deg_to_rad(215.0), deg_to_rad(120.0), 30, Color(icon_color.r, icon_color.g, icon_color.b, 0.55), w * 0.7, true)


func _draw_switch(c: Vector2, r: float, w: float) -> void:
	var a := PackedVector2Array([
		c + Vector2(-r * 0.9, -r * 0.35),
		c + Vector2(r * 0.1, -r * 0.35),
		c + Vector2(r * 0.1, -r * 0.75),
		c + Vector2(r * 0.9, -r * 0.05),
		c + Vector2(r * 0.1, r * 0.62),
		c + Vector2(r * 0.1, r * 0.22),
		c + Vector2(-r * 0.9, r * 0.22),
	])
	draw_colored_polygon(a, icon_color)


func _draw_flashbang(c: Vector2, r: float, w: float) -> void:
	draw_circle(c, r * 0.42, icon_color)
	for i in 8:
		var ang := TAU * float(i) / 8.0
		var dir := Vector2(cos(ang), sin(ang))
		draw_line(c + dir * r * 0.62, c + dir * r * 1.05, icon_color, w * 0.8, true)


func _draw_smoke(c: Vector2, r: float, w: float) -> void:
	draw_circle(c + Vector2(-r * 0.42, r * 0.22), r * 0.46, Color(icon_color.r, icon_color.g, icon_color.b, 0.85))
	draw_circle(c + Vector2(r * 0.42, r * 0.28), r * 0.4, Color(icon_color.r, icon_color.g, icon_color.b, 0.7))
	draw_circle(c + Vector2(0.0, -r * 0.24), r * 0.52, icon_color)
	draw_line(c + Vector2(-r * 0.5, r * 0.72), c + Vector2(r * 0.5, r * 0.72), icon_color, w * 0.6, true)


func _draw_frag(c: Vector2, r: float, w: float) -> void:
	draw_circle(c + Vector2(0.0, r * 0.15), r * 0.62, icon_color)
	draw_rect(Rect2(c + Vector2(-r * 0.22, -r * 0.95), Vector2(r * 0.44, r * 0.4)), icon_color)
	draw_arc(c + Vector2(r * 0.5, -r * 0.62), r * 0.26, 0.0, TAU, 20, icon_color, w * 0.7, true)
	for i in 4:
		var ang := TAU * float(i) / 4.0 + 0.4
		draw_line(c + Vector2(cos(ang), sin(ang)) * r * 0.3, c + Vector2(cos(ang), sin(ang)) * r * 0.55, outline_color, w * 0.6, true)


func _draw_medkit(c: Vector2, r: float, w: float) -> void:
	draw_rect(Rect2(c - Vector2(r * 0.72, r * 0.62), Vector2(r * 1.44, r * 1.24)), Color(icon_color.r, icon_color.g, icon_color.b, 0.25), true)
	draw_rect(Rect2(c - Vector2(r * 0.72, r * 0.62), Vector2(r * 1.44, r * 1.24)), icon_color, false, w * 0.7)
	draw_rect(Rect2(c - Vector2(r * 0.14, r * 0.42), Vector2(r * 0.28, r * 0.84)), icon_color)
	draw_rect(Rect2(c - Vector2(r * 0.42, r * 0.14), Vector2(r * 0.84, r * 0.28)), icon_color)


func _draw_gyro(c: Vector2, r: float, w: float) -> void:
	draw_arc(c, r * 0.78, deg_to_rad(-200.0), deg_to_rad(60.0), 40, icon_color, w, true)
	draw_circle(c, r * 0.2, icon_color)
	var tip := c + Vector2(cos(deg_to_rad(60.0)), sin(deg_to_rad(60.0))) * r * 0.78
	draw_colored_polygon(PackedVector2Array([
		tip + Vector2(-r * 0.2, -r * 0.2),
		tip + Vector2(r * 0.26, 0.0),
		tip + Vector2(-r * 0.2, r * 0.2),
	]), icon_color)


func _draw_scoreboard(c: Vector2, r: float, w: float) -> void:
	for i in 3:
		var y := c.y - r * 0.62 + float(i) * r * 0.62
		var width := r * (1.5 if i == 0 else (1.1 if i == 1 else 0.8))
		draw_rect(Rect2(Vector2(c.x - r * 0.75, y), Vector2(width, r * 0.26)), icon_color)


func _draw_capture(c: Vector2, r: float, w: float) -> void:
	var arm := r * 0.42
	var gap := r * 0.78
	for corner in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		var p: Vector2 = c + corner * gap
		draw_line(p, p + Vector2(-corner.x * arm, 0.0), icon_color, w, true)
		draw_line(p, p + Vector2(0.0, -corner.y * arm), icon_color, w, true)
	draw_circle(c, w * 0.9, icon_color)


func _draw_crosshair(c: Vector2, r: float, w: float) -> void:
	draw_arc(c, r * 0.75, 0.0, TAU, 40, Color(icon_color.r, icon_color.g, icon_color.b, 0.5), w * 0.6, true)
	draw_line(c + Vector2(-r * 1.05, 0.0), c + Vector2(-r * 0.35, 0.0), icon_color, w, true)
	draw_line(c + Vector2(r * 0.35, 0.0), c + Vector2(r * 1.05, 0.0), icon_color, w, true)
	draw_line(c + Vector2(0.0, -r * 1.05), c + Vector2(0.0, -r * 0.35), icon_color, w, true)
	draw_line(c + Vector2(0.0, r * 0.35), c + Vector2(0.0, r * 1.05), icon_color, w, true)
	draw_circle(c, w * 0.8, icon_color)


func _draw_chevron(c: Vector2, r: float, w: float) -> void:
	var pts := PackedVector2Array([
		c + Vector2(0.0, r * 0.55),
		c + Vector2(-r * 0.75, -r * 0.45),
		c + Vector2(-r * 0.42, -r * 0.45),
		c + Vector2(0.0, r * 0.16),
		c + Vector2(r * 0.42, -r * 0.45),
		c + Vector2(r * 0.75, -r * 0.45),
	])
	draw_colored_polygon(pts, icon_color)
