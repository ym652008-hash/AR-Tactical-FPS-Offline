extends Control
## Battle HUD: fire controls, ammo, health, scan bar, kill feed, damage numbers
## and the tactical bounding boxes over detected players.

const DAMAGE_NUMBER_SCENE := "res://scenes/ui/floating_damage_number.tscn"
const LOW_HEALTH := 25.0

@onready var damage_vignette: ColorRect = $DamageVignette
@onready var flashbang_overlay: ColorRect = $FlashbangOverlay
@onready var smoke_overlay: ColorRect = $SmokeOverlay
@onready var right_fire: Button = $RightFireButton
@onready var left_fire: Button = $LeftFireButton
@onready var scope_button: Button = $ScopeButton
@onready var reload_button: Button = $ReloadButton
@onready var switch_button: Button = $SwitchWeaponButton
@onready var flashbang_button: Button = $FlashbangButton
@onready var smoke_button: Button = $SmokeButton
@onready var frag_button: Button = $FragButton
@onready var medkit_button: Button = $MedkitButton
@onready var health_bar: ProgressBar = $PlayerHealthBar
@onready var health_label: Label = $HealthLabel
@onready var ammo_label: Label = $AmmoLabel
@onready var weapon_label: Label = $WeaponNameLabel
@onready var scope_type_label: Label = $ScopeButton/ScopeTypeLabel
@onready var recenter_button: Button = $RecenterGyroButton
@onready var scoreboard_button: Button = $ScoreboardButton
@onready var kill_feed: VBoxContainer = $KillFeed
@onready var scan_panel: PanelContainer = $ScanPanel
@onready var scan_prompt: Label = $ScanPanel/VBox/ScanPrompt
@onready var scan_progress: ProgressBar = $ScanPanel/VBox/ScanProgress
@onready var capture_button: Button = $ScanPanel/VBox/CaptureButton
@onready var damage_numbers: Control = $DamageNumbers
@onready var hit_marker: Control = $HitMarker

var _mechanics: Node = null
var _grenades: Node = null
var _scopes: Node = null
var _detector: Node = null
var _gyro: Node = null
var _audio: Node = null
var _scoreboard: Node = null

var _hit_marker_time: float = 0.0
var _heartbeat_timer: float = 0.0
var _flash_time: float = 0.0
var _smoke_time: float = 0.0
var _damage_number_scene: PackedScene = null
var _low_health_active: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_damage_number_scene = load(DAMAGE_NUMBER_SCENE) as PackedScene

	right_fire.button_down.connect(_on_fire_down)
	right_fire.button_up.connect(_on_fire_up)
	left_fire.button_down.connect(_on_fire_down)
	left_fire.button_up.connect(_on_fire_up)
	scope_button.pressed.connect(_on_scope_pressed)
	reload_button.pressed.connect(_on_reload_pressed)
	switch_button.pressed.connect(_on_switch_pressed)
	flashbang_button.pressed.connect(func() -> void: _throw("flashbang"))
	smoke_button.pressed.connect(func() -> void: _throw("smoke"))
	frag_button.pressed.connect(func() -> void: _throw("frag"))
	medkit_button.pressed.connect(_on_medkit_pressed)
	recenter_button.pressed.connect(_on_recenter_pressed)
	scoreboard_button.pressed.connect(_on_scoreboard_pressed)
	capture_button.pressed.connect(_on_capture_pressed)

	GameState.stats_changed.connect(_refresh_health)
	NetworkManager.kill_feed.connect(_on_kill_feed)
	NetworkManager.damage_received.connect(_on_damage_received)
	NetworkManager.respawn_done.connect(_on_respawn)
	_refresh_health()
	scan_panel.visible = false
	hit_marker.visible = false
	flashbang_overlay.visible = false
	smoke_overlay.visible = false
	call_deferred("_bind_runtime_nodes")


func _bind_runtime_nodes() -> void:
	_mechanics = get_tree().get_first_node_in_group("weapon_mechanics")
	_grenades = get_tree().get_first_node_in_group("grenades")
	_scopes = get_tree().get_first_node_in_group("scopes")
	_detector = get_tree().get_first_node_in_group("human_detector")
	_gyro = get_tree().get_first_node_in_group("gyro")
	_audio = get_tree().get_first_node_in_group("gun_audio")
	_scoreboard = get_tree().get_first_node_in_group("scoreboard")

	if _mechanics != null:
		_mechanics.connect("ammo_changed", _on_ammo_changed)
		_mechanics.connect("weapon_changed", _on_weapon_changed)
		_mechanics.connect("hit_registered", _on_hit_registered)
		_mechanics.connect("reload_started", _on_reload_started)
		_mechanics.connect("reload_finished", _on_reload_finished)
		_on_weapon_changed(_mechanics.get("weapon"))
		_on_ammo_changed(_mechanics.get("current_ammo"), _mechanics.get("reserve_ammo"))
	if _grenades != null:
		_grenades.connect("flash_triggered", _on_flash_triggered)
		_grenades.connect("smoke_triggered", _on_smoke_triggered)
		_grenades.connect("inventory_changed", _on_inventory_changed)
		_grenades.call("refresh_inventory")
	if _detector != null:
		_detector.connect("scan_prompt_changed", _on_scan_prompt)
		_detector.connect("scan_progress_changed", _on_scan_progress)
		_detector.connect("scan_finished", _on_scan_finished)
		_detector.connect("detections_updated", _on_detections_updated)
	if _scopes != null:
		_scopes.connect("scope_opened", _on_scope_opened)
		_scopes.connect("scope_closed", _on_scope_closed)


# ------------------------------------------------------------------ weapons --
func _on_weapon_changed(weapon: WeaponResource) -> void:
	if weapon == null:
		return
	weapon_label.text = weapon.display_name.to_upper()
	if scope_type_label != null:
		scope_type_label.text = weapon.scope_type


func _on_ammo_changed(current: int, reserve: int) -> void:
	ammo_label.text = "%d / %d" % [current, reserve]
	ammo_label.modulate = Color(1.0, 0.85, 0.4) if current <= 5 else Color(1, 1, 1)


func _on_fire_down() -> void:
	if _scopes != null and _scopes.get("is_scoped"):
		return
	if _mechanics != null:
		_mechanics.call("set_trigger", true)


func _on_fire_up() -> void:
	if _mechanics != null:
		_mechanics.call("set_trigger", false)


func _on_reload_pressed() -> void:
	if _mechanics != null:
		_mechanics.call("request_reload")


func _on_switch_pressed() -> void:
	if _mechanics != null:
		_mechanics.call("switch_weapon")


func _on_reload_started(_style: String) -> void:
	reload_button.modulate = Color(1.0, 0.6, 0.2)


func _on_reload_finished() -> void:
	reload_button.modulate = Color(1, 1, 1)


# ------------------------------------------------------------------- scopes --
func _on_scope_pressed() -> void:
	if _scopes != null:
		_scopes.call("toggle_scope")


func _on_scope_opened(scope_type: String) -> void:
	scope_button.modulate = Color(0.6, 1.0, 0.7)
	if _mechanics != null:
		_mechanics.call("set_aiming", true)
	if scope_type_label != null:
		scope_type_label.text = scope_type


func _on_scope_closed() -> void:
	scope_button.modulate = Color(1, 1, 1)
	if _mechanics != null:
		_mechanics.call("set_aiming", false)


# ------------------------------------------------------------------ health --
func _refresh_health() -> void:
	var hp := GameState.health
	health_bar.max_value = GameState.max_health
	health_bar.value = hp
	health_label.text = "%d / %d HP" % [int(round(hp)), int(GameState.max_health)]
	var ratio := hp / maxf(GameState.max_health, 1.0)
	var col := Color(0.25, 0.9, 0.35)
	if ratio < 0.25:
		col = Color(0.95, 0.15, 0.15)
	elif ratio < 0.6:
		col = Color(0.95, 0.78, 0.2)
	health_bar.modulate = col
	health_label.modulate = col
	_low_health_active = hp < LOW_HEALTH


func _on_damage_received(player_id: int, amount: float, headshot: bool, _world_position: Vector3) -> void:
	if player_id != NetworkManager.local_id():
		return
	_set_vignette_intensity(clampf(1.0 - GameState.health / maxf(GameState.max_health, 1.0), 0.15, 1.0))
	_spawn_damage_number(amount, headshot, true)


func _on_respawn(player_id: int) -> void:
	if player_id == NetworkManager.local_id():
		_set_vignette_intensity(0.0)


func _set_vignette_intensity(value: float) -> void:
	if damage_vignette == null or not (damage_vignette.material is ShaderMaterial):
		return
	var mat := damage_vignette.material as ShaderMaterial
	mat.set_shader_parameter("intensity", value)


# --------------------------------------------------------------- grenades --
func _throw(kind: String) -> void:
	if _grenades == null:
		return
	var camera := get_viewport().get_camera_3d()
	var position := Vector3.ZERO
	if camera != null:
		position = camera.global_position - camera.global_transform.basis.z * 4.0
	_grenades.call("throw_grenade", kind, position)


func _on_medkit_pressed() -> void:
	if _grenades != null:
		_grenades.call("use_medkit")


func _on_inventory_changed(flashbangs: int, smokes: int, frags: int, medkits: int) -> void:
	flashbang_button.text = str(flashbangs)
	smoke_button.text = str(smokes)
	frag_button.text = str(frags)
	medkit_button.text = str(medkits)


func _on_flash_triggered(duration: float) -> void:
	_flash_time = duration
	flashbang_overlay.visible = true
	if flashbang_overlay.material is ShaderMaterial:
		var mat := flashbang_overlay.material as ShaderMaterial
		var tween := create_tween()
		tween.tween_method(func(v: float) -> void: mat.set_shader_parameter("flash_alpha", v), 1.0, 0.0, duration)


func _on_smoke_triggered(duration: float, _position: Vector3) -> void:
	_smoke_time = duration
	smoke_overlay.visible = true
	smoke_overlay.modulate.a = 0.0
	var tween := create_tween()
	tween.tween_property(smoke_overlay, "modulate:a", 0.92, 0.35)


# -------------------------------------------------------------- kill feed --
func _on_kill_feed(victim_id: int, killer_id: int, weapon_name: String) -> void:
	var label := Label.new()
	label.text = "%s  >  %s   [%s]" % [
		NetworkManager.player_name_of(killer_id),
		NetworkManager.player_name_of(victim_id),
		weapon_name]
	label.add_theme_font_size_override("font_size", 16)
	label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.75))
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	label.add_theme_constant_override("outline_size", 4)
	kill_feed.add_child(label)
	while kill_feed.get_child_count() > 5:
		var oldest := kill_feed.get_child(0)
		kill_feed.remove_child(oldest)
		oldest.queue_free()
	await get_tree().create_timer(4.0).timeout
	if is_instance_valid(label):
		label.queue_free()


func _on_hit_registered(_target_id: int, damage: float, headshot: bool, _position: Vector3) -> void:
	_spawn_damage_number(damage, headshot, false)
	_hit_marker_time = 0.16
	hit_marker.visible = true


func _spawn_damage_number(amount: float, headshot: bool, incoming: bool) -> void:
	if _damage_number_scene == null:
		return
	var label := _damage_number_scene.instantiate() as Label
	if label == null:
		return
	var text := str(int(round(amount)))
	if headshot:
		text += "!"
	label.text = text
	label.add_theme_font_size_override("font_size", 26 if headshot else 22)
	var color := Color(1.0, 0.92, 0.35)
	if headshot:
		color = Color(1.0, 0.2, 0.18)
	if incoming:
		color = Color(1.0, 0.45, 0.35)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.95))
	label.add_theme_constant_override("outline_size", 3)
	damage_numbers.add_child(label)
	var view := size
	var base := view * Vector2(0.5, 0.46)
	var spread := Vector2(randf_range(-90.0, 90.0), randf_range(-40.0, 30.0))
	label.position = base + spread
	label.size = Vector2(140, 32)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(label, "position:y", label.position.y - 52.0, 0.65)
	tween.tween_property(label, "modulate:a", 0.0, 0.65)
	tween.chain().tween_callback(func() -> void:
		if is_instance_valid(label):
			label.queue_free())


# -------------------------------------------------------------------- scan --
func _on_scan_prompt(text: String) -> void:
	scan_prompt.text = text


func _on_scan_progress(current: int, total: int) -> void:
	scan_progress.max_value = maxf(float(total), 1.0)
	scan_progress.value = float(current)
	scan_panel.visible = total > 0


func _on_scan_finished() -> void:
	await get_tree().create_timer(1.2).timeout
	if is_instance_valid(scan_panel):
		scan_panel.visible = false


func _on_capture_pressed() -> void:
	if _detector != null:
		_detector.call("capture_current_target")


func _on_detections_updated(_detections: Array) -> void:
	queue_redraw()


func _on_recenter_pressed() -> void:
	if _gyro != null and _gyro.has_method("recenter"):
		_gyro.call("recenter")


func _on_scoreboard_pressed() -> void:
	if _scoreboard != null:
		_scoreboard.call("toggle")


# ------------------------------------------------------------------ update --
func _process(delta: float) -> void:
	if _hit_marker_time > 0.0:
		_hit_marker_time -= delta
		if _hit_marker_time <= 0.0:
			hit_marker.visible = false

	if _flash_time > 0.0:
		_flash_time -= delta
		if _flash_time <= 0.0:
			flashbang_overlay.visible = false

	if _smoke_time > 0.0:
		_smoke_time -= delta
		if _smoke_time <= 0.0:
			smoke_overlay.visible = false
			smoke_overlay.modulate.a = 0.0

	if _low_health_active:
		var pulse := 0.35 + 0.25 * sin(Time.get_ticks_msec() * 0.006)
		_set_vignette_intensity(pulse)
		_heartbeat_timer -= delta
		if _heartbeat_timer <= 0.0:
			_heartbeat_timer = 0.9
			if _audio != null and _audio.has_method("play_heartbeat"):
				_audio.call("play_heartbeat")
	else:
		if GameState.health > LOW_HEALTH:
			_set_vignette_intensity(maxf(0.0, 1.0 - GameState.health / GameState.max_health) * 0.5)

	if _detector != null and _detector.get("detections") != null:
		queue_redraw()


func _draw() -> void:
	_draw_detection_boxes()
	_draw_hit_marker()


func _draw_detection_boxes() -> void:
	if _detector == null:
		return
	var detections: Array = _detector.get("detections")
	if detections == null or detections.is_empty():
		return
	var view := size
	var font := ThemeDB.fallback_font
	var camera := get_viewport().get_camera_3d()
	for entry in detections:
		var rect: Rect2 = entry.get("rect", Rect2())
		var screen := _avatar_screen_rect(int(entry.get("id", -1)), camera)
		if screen.size == Vector2.ZERO:
			# Fall back to the colour blob when the avatar node is not around.
			screen = Rect2(rect.position * view, rect.size * view)
		var head := Rect2(
			(screen.position),
			Vector2(screen.size.x, screen.size.y * 0.2))
		var body := Rect2(
			Vector2(screen.position.x, screen.position.y + screen.size.y * 0.2),
			Vector2(screen.size.x, screen.size.y * 0.8))
		var col := Color(0.35, 1.0, 0.45, 0.9)
		draw_rect(screen, col, false, 2.0)
		draw_rect(head, Color(1.0, 0.3, 0.25, 0.95), false, 2.0)
		draw_rect(body, col, false, 1.0)
		var label_text := str(entry.get("name", "PLAYER"))
		var label_pos := Vector2(screen.position.x, screen.position.y - 6.0)
		draw_string(font, label_pos, label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0, 0, 0, 0.8))
		draw_string(font, label_pos - Vector2(1, 1), label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, col)


func _draw_hit_marker() -> void:
	if _hit_marker_time <= 0.0:
		return
	var c := size * 0.5
	var arm := 12.0
	var col := Color(1.0, 0.95, 0.9, clampf(_hit_marker_time / 0.16, 0.0, 1.0))
	draw_line(c + Vector2(-arm, -arm), c + Vector2(-4, -4), col, 2.4, true)
	draw_line(c + Vector2(arm, -arm), c + Vector2(4, -4), col, 2.4, true)
	draw_line(c + Vector2(-arm, arm), c + Vector2(-4, 4), col, 2.4, true)
	draw_line(c + Vector2(arm, arm), c + Vector2(4, 4), col, 2.4, true)

## Exact screen rect for a player avatar: the mesh's world AABB projected corner
## by corner, so the box hugs the body instead of trailing a colour blob.
func _avatar_screen_rect(player_id: int, camera: Camera3D) -> Rect2:
	if camera == null or player_id < 0:
		return Rect2()
	var avatar: Node3D = null
	for node in get_tree().get_nodes_in_group("player_avatar"):
		if node is Node3D and int(node.get_meta("player_id", -1)) == player_id:
			avatar = node as Node3D
			break
	if avatar == null:
		return Rect2()
	var box := _avatar_world_aabb(avatar)
	if box.size == Vector3.ZERO:
		return Rect2()
	var min_p := Vector2(INF, INF)
	var max_p := Vector2(-INF, -INF)
	for i in 8:
		var corner := box.get_endpoint(i)
		if camera.is_position_behind(corner):
			continue
		var sp := camera.unproject_position(corner)
		min_p = Vector2(minf(min_p.x, sp.x), minf(min_p.y, sp.y))
		max_p = Vector2(maxf(max_p.x, sp.x), maxf(max_p.y, sp.y))
	if min_p.x > max_p.x or min_p.y > max_p.y:
		return Rect2()
	return Rect2(min_p, max_p - min_p)


func _avatar_world_aabb(avatar: Node3D) -> AABB:
	var result := AABB()
	var first := true
	for child in avatar.find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		if mi == null or mi.mesh == null or not mi.is_visible_in_tree():
			continue
		var box: AABB = mi.global_transform * mi.mesh.get_aabb()
		if first:
			result = box
			first = false
		else:
			result = result.merge(box)
	return result

