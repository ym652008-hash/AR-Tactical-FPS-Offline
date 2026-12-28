extends Control
## Interactive 3D armory: one weapon resident at a time, dragged with a finger,
## with live stat bars and the three tactical attachments.

const TARGET_LENGTH := {
	"PISTOL": 0.30,
	"SMG": 0.58,
	"AR": 0.82,
	"SNIPER": 1.15,
}
const SUPPRESSOR_MODEL := "res://assets/models/weapons/Accessories/Silencer_1.obj"

@onready var viewport_container: SubViewportContainer = $ViewportContainer
@onready var studio_camera: Camera3D = $ViewportContainer/StudioViewport/StudioRoot/StudioCamera
@onready var weapon_pivot: Node3D = $ViewportContainer/StudioViewport/StudioRoot/WeaponPivot
@onready var weapon_title: Label = $StatsPanel/WeaponTitle
@onready var category_label: Label = $StatsPanel/CategoryLabel
@onready var bar_damage: ProgressBar = $StatsPanel/BarDamageRow/BarDamage
@onready var bar_rpm: ProgressBar = $StatsPanel/BarRPMRow/BarRPM
@onready var bar_stability: ProgressBar = $StatsPanel/BarStabilityRow/BarStability
@onready var bar_range: ProgressBar = $StatsPanel/BarRangeRow/BarRange
@onready var toggle_suppressor: CheckButton = $StatsPanel/ToggleSuppressor
@onready var toggle_laser: CheckButton = $StatsPanel/ToggleLaser
@onready var toggle_ext_mag: CheckButton = $StatsPanel/ToggleExtMag
@onready var equip_button: Button = $StatsPanel/EquipButton
@onready var weapon_strip: HBoxContainer = $BottomBar/WeaponScroll/WeaponStrip
@onready var back_button: Button = $BottomBar/BackButton

@onready var tab_pistols: Button = $TopMargin/TabsBar/TabPistols
@onready var tab_smg: Button = $TopMargin/TabsBar/TabSMG
@onready var tab_ar: Button = $TopMargin/TabsBar/TabAR
@onready var tab_sniper: Button = $TopMargin/TabsBar/TabSniper

var current_category: String = "PISTOL"
var current_weapon: WeaponResource = null
var camera_distance: float = 0.85

var _model_root: Node3D = null
var _suppressor_root: Node3D = null
var _laser_root: Node3D = null
var _drag_active: bool = false
var _drag_index: int = -1
var _bar_tween: Tween = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	$ViewportContainer/StudioViewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_build_environment()

	tab_pistols.pressed.connect(func() -> void: _set_category("PISTOL"))
	tab_smg.pressed.connect(func() -> void: _set_category("SMG"))
	tab_ar.pressed.connect(func() -> void: _set_category("AR"))
	tab_sniper.pressed.connect(func() -> void: _set_category("SNIPER"))
	equip_button.pressed.connect(_on_equip)
	back_button.pressed.connect(_on_back)
	toggle_suppressor.toggled.connect(_on_toggle_suppressor)
	toggle_laser.toggled.connect(_on_toggle_laser)
	toggle_ext_mag.toggled.connect(_on_toggle_ext_mag)

	viewport_container.gui_input.connect(_on_viewport_input)
	toggle_suppressor.button_pressed = GameState.has_suppressor
	toggle_laser.button_pressed = GameState.has_laser
	toggle_ext_mag.button_pressed = GameState.has_extended_mag

	_set_category("PISTOL")


func _build_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.035, 0.045, 0.06)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.78, 0.82, 0.9)
	env.ambient_light_energy = 1.35
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var world := WorldEnvironment.new()
	world.environment = env
	$ViewportContainer/StudioViewport/StudioRoot.add_child(world)


func _set_category(category: String) -> void:
	current_category = category
	_highlight_tab(category)
	for child in weapon_strip.get_children():
		weapon_strip.remove_child(child)
		child.queue_free()
	var list := WeaponDatabase.get_by_category(category)
	for weapon in list:
		var button := Button.new()
		button.text = weapon.display_name
		button.custom_minimum_size = Vector2(168, 62)
		button.clip_text = true
		button.add_theme_font_size_override("font_size", 15)
		button.pressed.connect(func() -> void: _select_weapon(weapon))
		weapon_strip.add_child(button)
	if list.size() > 0:
		_select_weapon(list[0])


func _highlight_tab(category: String) -> void:
	var mapping := {
		"PISTOL": tab_pistols,
		"SMG": tab_smg,
		"AR": tab_ar,
		"SNIPER": tab_sniper,
	}
	for key in mapping.keys():
		var button: Button = mapping[key]
		if button == null:
			continue
		button.modulate = Color(1.0, 0.85, 0.35) if key == category else Color(0.72, 0.75, 0.8)


func _select_weapon(weapon: WeaponResource) -> void:
	if weapon == null:
		return
	current_weapon = weapon
	_load_model(weapon)
	weapon_title.text = weapon.display_name.to_upper()
	category_label.text = "%s   |   %s   |   %d RPM" % [
		WeaponDatabase.category_label(weapon.category),
		weapon.scope_type,
		int(weapon.rpm)]
	_animate_bar(bar_damage, weapon.damage, 150.0)
	_animate_bar(bar_rpm, weapon.rpm, 1250.0)
	_animate_bar(bar_stability, weapon.stability, 100.0)
	_animate_bar(bar_range, weapon.range_stat, 100.0)


func _animate_bar(bar: ProgressBar, value: float, maximum: float) -> void:
	if bar == null:
		return
	bar.max_value = maximum
	if _bar_tween != null and _bar_tween.is_valid():
		_bar_tween.kill()
	_bar_tween = create_tween()
	_bar_tween.set_parallel(true)
	_bar_tween.tween_property(bar, "value", clampf(value, 0.0, maximum), 0.45) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _load_model(weapon: WeaponResource) -> void:
	if _model_root != null and is_instance_valid(_model_root):
		weapon_pivot.remove_child(_model_root)
		_model_root.queue_free()
	_model_root = null
	_suppressor_root = null
	_laser_root = null

	var mesh: Mesh = ResourceLoader.load(WeaponDatabase.model_path(weapon), "Mesh", ResourceLoader.CACHE_MODE_REUSE) as Mesh
	if mesh == null:
		return
	_model_root = Node3D.new()
	_model_root.name = "Model"
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	_model_root.add_child(instance)
	weapon_pivot.add_child(_model_root)

	var aabb := mesh.get_aabb()
	var size := aabb.size
	var longest := 0
	if size.y > size[longest]:
		longest = 1
	if size.z > size[longest]:
		longest = 2
	# In the showcase the weapon lies across the screen, so the long axis goes
	# to X, never towards the camera.
	var basis_rot := Basis.IDENTITY
	match longest:
		0:
			basis_rot = Basis.IDENTITY
		1:
			basis_rot = Basis(Vector3.BACK, deg_to_rad(90.0))
		_:
			basis_rot = Basis(Vector3.UP, deg_to_rad(90.0))
	var target: float = float(TARGET_LENGTH.get(weapon.category, 0.7))
	var scale_factor := target / maxf(size[longest], 0.001)
	var rotated_center: Vector3 = basis_rot * aabb.get_center()
	_model_root.transform = Transform3D(basis_rot.scaled(Vector3.ONE * scale_factor), rotated_center * -scale_factor)

	_brighten_model(instance, mesh)
	_frame_camera(target)
	_build_attachments(target)


## The scanned materials are almost black; lift them so the shape reads on a phone.
func _brighten_model(instance: MeshInstance3D, mesh: Mesh) -> void:
	for i in mesh.get_surface_count():
		var source := mesh.surface_get_material(i)
		if source is StandardMaterial3D:
			var mat := (source as StandardMaterial3D).duplicate() as StandardMaterial3D
			var c := mat.albedo_color
			mat.albedo_color = Color(minf(c.r * 3.4 + 0.03, 1.0), minf(c.g * 3.4 + 0.03, 1.0), minf(c.b * 3.4 + 0.03, 1.0), c.a)
			mat.metallic = 0.35
			mat.roughness = 0.55
			instance.set_surface_override_material(i, mat)


func _frame_camera(length: float) -> void:
	camera_distance = clampf(length * 1.55 + 0.16, 0.45, 1.6)
	studio_camera.position = Vector3(0, 0.05, camera_distance)
	studio_camera.fov = 38.0


func _build_attachments(length: float) -> void:
	if _model_root == null:
		return
	if toggle_suppressor.button_pressed or (current_weapon != null and current_weapon.built_in_suppressor):
		var silencer: Mesh = ResourceLoader.load(SUPPRESSOR_MODEL, "Mesh", ResourceLoader.CACHE_MODE_REUSE) as Mesh
		if silencer != null:
			_suppressor_root = Node3D.new()
			var mi := MeshInstance3D.new()
			mi.mesh = silencer
			_suppressor_root.add_child(mi)
			_model_root.add_child(_suppressor_root)
			var saabb := silencer.get_aabb()
			var slen := maxf(saabb.size.x, maxf(saabb.size.y, saabb.size.z))
			var s := length * 0.24 / maxf(slen, 0.001)
			var sbasis := Basis(Vector3.UP, deg_to_rad(90.0)) if saabb.size.x >= saabb.size.y and saabb.size.x >= saabb.size.z else Basis.IDENTITY
			var suppressor_offset: Vector3 = sbasis * saabb.get_center() * -s + Vector3(0, 0, -length * 0.52)
			_suppressor_root.transform = Transform3D(sbasis.scaled(Vector3.ONE * s), suppressor_offset)

	if toggle_laser.button_pressed:
		_laser_root = Node3D.new()
		var body := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(length * 0.09, length * 0.06, length * 0.12)
		body.mesh = box
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.1, 0.1, 0.11)
		mat.metallic = 0.85
		mat.roughness = 0.25
		body.material_override = mat
		_laser_root.add_child(body)
		var beam := MeshInstance3D.new()
		var beam_mesh := BoxMesh.new()
		beam_mesh.size = Vector3(0.004, 0.004, length * 1.6)
		beam.mesh = beam_mesh
		var beam_mat := StandardMaterial3D.new()
		beam_mat.albedo_color = Color(1.0, 0.08, 0.08)
		beam_mat.emission_enabled = true
		beam_mat.emission = Color(1.0, 0.1, 0.1)
		beam_mat.emission_energy_multiplier = 3.0
		beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		beam.material_override = beam_mat
		beam.position = Vector3(0, 0, -length * 0.9)
		_laser_root.add_child(beam)
		_laser_root.position = Vector3(0, -length * 0.1, -length * 0.16)
		_model_root.add_child(_laser_root)


func _on_viewport_input(event: InputEvent) -> void:
	if event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if _drag_index == -1 or drag.index == _drag_index:
			_drag_index = drag.index
			weapon_pivot.rotation.y += drag.relative.x * 0.012
			weapon_pivot.rotation.x = clampf(weapon_pivot.rotation.x + drag.relative.y * 0.008, -0.8, 0.8)
	elif event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if not touch.pressed and touch.index == _drag_index:
			_drag_index = -1
	elif event is InputEventMagnifyGesture:
		var magnify := event as InputEventMagnifyGesture
		camera_distance = clampf(camera_distance / magnify.factor, 0.45, 1.4)
		studio_camera.position = Vector3(0, 0.1, camera_distance)
	elif event is InputEventMouseMotion and (event as InputEventMouseMotion).button_mask & MOUSE_BUTTON_MASK_LEFT:
		var motion := event as InputEventMouseMotion
		weapon_pivot.rotation.y += motion.relative.x * 0.012
		weapon_pivot.rotation.x = clampf(weapon_pivot.rotation.x + motion.relative.y * 0.008, -0.8, 0.8)
	elif event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		var wheel := event as InputEventMouseButton
		if wheel.button_index == MOUSE_BUTTON_WHEEL_UP:
			camera_distance = clampf(camera_distance - 0.05, 0.45, 1.4)
			studio_camera.position = Vector3(0, 0.1, camera_distance)
		elif wheel.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			camera_distance = clampf(camera_distance + 0.05, 0.45, 1.4)
			studio_camera.position = Vector3(0, 0.1, camera_distance)


func _on_toggle_suppressor(pressed: bool) -> void:
	GameState.set_tactical_attachment("suppressor", pressed)
	_build_attachments(float(TARGET_LENGTH.get(current_category, 0.7)))


func _on_toggle_laser(pressed: bool) -> void:
	GameState.set_tactical_attachment("laser", pressed)
	_build_attachments(float(TARGET_LENGTH.get(current_category, 0.7)))


func _on_toggle_ext_mag(pressed: bool) -> void:
	GameState.set_tactical_attachment("extended_mag", pressed)


func _on_equip() -> void:
	if current_weapon == null:
		return
	GameState.equip_weapon(current_weapon.id, false)
	GameState.active_slot = 0
	_on_back()


func _on_back() -> void:
	visible = false
	queue_free()
