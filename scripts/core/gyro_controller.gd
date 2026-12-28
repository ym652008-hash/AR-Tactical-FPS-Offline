extends Node
## Rotates the parent camera with the device gyroscope, and falls back to
## touch-drag look automatically when the phone has no usable gyro.

signal gyro_state_changed(available: bool)

@export var yaw_speed: float = 1.0
@export var pitch_limit_deg: float = 82.0
@export var touch_look_speed: float = 0.16
@export var smoothing: float = 14.0

var yaw: float = 0.0
var pitch: float = 0.0
var gyro_available: bool = false
var touch_look_enabled: bool = true
var look_locked: bool = false
var sensitivity_scale: float = 1.0

var _camera: Node3D = null
var _target_yaw: float = 0.0
var _target_pitch: float = 0.0
var _drag_index: int = -1
var _gyro_seen: bool = false


func _ready() -> void:
	_camera = get_parent() as Node3D
	gyro_available = Input.get_gyroscope() != Vector3.ZERO
	gyro_state_changed.emit(gyro_available)


func set_sensitivity(scale: float) -> void:
	sensitivity_scale = maxf(scale, 0.01)


func recenter() -> void:
	_target_yaw = 0.0
	_target_pitch = 0.0


func _process(delta: float) -> void:
	if look_locked:
		return
	var gyro := Input.get_gyroscope()
	if gyro != Vector3.ZERO:
		_gyro_seen = true
		if not gyro_available:
			gyro_available = true
			gyro_state_changed.emit(true)
		var s := GameState.gyro_sensitivity * sensitivity_scale
		_target_yaw -= gyro.y * s * delta
		_target_pitch -= gyro.x * s * delta
	elif not _gyro_seen and gyro_available:
		gyro_available = false
		gyro_state_changed.emit(false)

	var limit := deg_to_rad(pitch_limit_deg)
	_target_pitch = clampf(_target_pitch, -limit, limit)

	var w := clampf(delta * smoothing, 0.0, 1.0)
	yaw = lerp_angle(yaw, _target_yaw, w)
	pitch = lerpf(pitch, _target_pitch, w)
	if _camera != null and is_instance_valid(_camera):
		_camera.rotation = Vector3(pitch, yaw, 0.0)


## Kicks the view up and sideways when a weapon fires, then settles back.
func apply_recoil(pitch_degrees: float, yaw_degrees: float) -> void:
	var limit := deg_to_rad(pitch_limit_deg)
	_target_pitch = clampf(_target_pitch + deg_to_rad(pitch_degrees), -limit, limit)
	_target_yaw += deg_to_rad(yaw_degrees)


func _unhandled_input(event: InputEvent) -> void:
	if not touch_look_enabled or look_locked:
		return
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed and _drag_index == -1:
			_drag_index = touch.index
		elif not touch.pressed and touch.index == _drag_index:
			_drag_index = -1
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if drag.index == _drag_index:
			var s := GameState.touch_sensitivity * touch_look_speed * sensitivity_scale
			_target_yaw -= drag.relative.x * s * 0.01
			_target_pitch -= drag.relative.y * s * 0.01
	elif event is InputEventMouseMotion and OS.has_feature("editor"):
		var motion := event as InputEventMouseMotion
		if motion.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			var s := GameState.touch_sensitivity * touch_look_speed * sensitivity_scale
			_target_yaw -= motion.relative.x * s * 0.01
			_target_pitch -= motion.relative.y * s * 0.01
