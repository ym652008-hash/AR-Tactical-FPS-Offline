extends TextureRect
## Shows the phone's back camera behind the 3D overlay.
##
## If the device has no camera (emulator, desktop) or the permission is denied,
## a generated tactical backdrop is used instead so the game always runs.

signal camera_state_changed(active: bool)

var _camera_texture: CameraTexture = null
var _feed: CameraFeed = null
var _fallback: ImageTexture = null
var _permission_requested: bool = false

@export var force_fallback: bool = false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	if force_fallback:
		_apply_fallback()
	else:
		call_deferred("start_camera")


func start_camera() -> void:
	if DisplayServer.get_name() == "headless":
		_apply_fallback()
		return
	if not _has_camera_permission():
		_permission_requested = true
		OS.request_permissions()
		# The system dialog waits for the player, so poll for the answer
		# instead of assuming it comes back in a fraction of a second.
		for i in 100:
			await get_tree().create_timer(0.25).timeout
			if not is_inside_tree():
				return
			if _has_camera_permission():
				break
		if not _has_camera_permission():
			# Denied or dismissed: the generated backdrop keeps the game running.
			_apply_fallback()
			return
	_attach_feed()


func _has_camera_permission() -> bool:
	if not OS.has_feature("mobile"):
		return true
	var granted := OS.get_granted_permissions()
	return granted.has("android.permission.CAMERA") or granted.has("camera")


func _attach_feed() -> void:
	var feed_count := CameraServer.get_feed_count()
	if feed_count == 0:
		_apply_fallback()
		return
	_feed = null
	for i in feed_count:
		var candidate := CameraServer.get_feed(i)
		if candidate == null:
			continue
		if candidate.get_position() == CameraFeed.FEED_BACK:
			_feed = candidate
			break
	if _feed == null:
		_feed = CameraServer.get_feed(0)
	if _feed == null:
		_apply_fallback()
		return

	_feed.feed_is_active = true
	_camera_texture = CameraTexture.new()
	_camera_texture.camera_feed_id = _feed.get_id()
	_camera_texture.which_feed = CameraServer.FEED_RGBA_IMAGE
	texture = _camera_texture
	camera_state_changed.emit(true)


func _apply_fallback() -> void:
	if _fallback == null:
		_fallback = _build_backdrop()
	texture = _fallback
	camera_state_changed.emit(false)


## A calm, slightly cloudy sky gradient so the AR overlay still has depth.
func _build_backdrop() -> ImageTexture:
	var w := 256
	var h := 144
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		var t := float(y) / float(h - 1)
		var sky := Color(0.42, 0.55, 0.68).lerp(Color(0.72, 0.78, 0.83), 1.0 - t)
		var ground := Color(0.24, 0.26, 0.25).lerp(Color(0.34, 0.36, 0.34), t)
		var blend := smoothstep(0.42, 0.62, t)
		var row := sky.lerp(ground, blend)
		for x in w:
			var noise := 0.012 * sin(float(x) * 0.21 + float(y) * 0.37)
			img.set_pixel(x, y, Color(
				clampf(row.r + noise, 0.0, 1.0),
				clampf(row.g + noise, 0.0, 1.0),
				clampf(row.b + noise, 0.0, 1.0),
				1.0))
	return ImageTexture.create_from_image(img)


func is_camera_live() -> bool:
	return _camera_texture != null


func _exit_tree() -> void:
	if _feed != null:
		_feed.feed_is_active = false
