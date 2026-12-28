extends Control
## Root scene: owns the fade overlay and swaps between the lobby and the AR world.

const LOBBY_SCENE := "res://scenes/lobby/main_menu.tscn"
const WORLD_SCENE := "res://scenes/gameplay/ar_world.tscn"
const FADE_TIME := 0.25

@onready var current_scene_container: Control = $CurrentSceneContainer
@onready var fade_overlay: ColorRect = $FadeOverlay

var _current_scene: Node = null
var _transitioning: bool = false
var _pending_path: String = ""


func _ready() -> void:
	fade_overlay.color = Color(0.0, 0.0, 0.0, 0.0)
	fade_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fade_overlay.visible = true
	NetworkManager.match_started.connect(_on_match_started)
	call_deferred("change_scene_to", LOBBY_SCENE)


func change_scene_to(scene_path: String) -> void:
	if _transitioning:
		_pending_path = scene_path
		return
	if scene_path == "":
		return
	_transitioning = true
	await _fade(1.0, FADE_TIME)

	if is_instance_valid(_current_scene):
		_current_scene.queue_free()
		_current_scene = null
		# Let the old scene leave the tree before the new one is added.
		await get_tree().process_frame

	var packed: PackedScene = load(scene_path)
	if packed == null:
		push_error("MainSceneManager: cannot load %s" % scene_path)
	else:
		_current_scene = packed.instantiate()
		current_scene_container.add_child(_current_scene)

	await _fade(0.0, FADE_TIME)
	_transitioning = false
	if _pending_path != "":
		var next := _pending_path
		_pending_path = ""
		change_scene_to(next)


func _fade(target_alpha: float, duration: float) -> void:
	var tween := create_tween()
	tween.tween_property(fade_overlay, "color:a", target_alpha, duration)
	await tween.finished


func current_scene() -> Node:
	return _current_scene


func _on_match_started() -> void:
	change_scene_to(WORLD_SCENE)


func _unhandled_input(event: InputEvent) -> void:
	# Android back button returns to the lobby from the battlefield.
	if event.is_action_pressed("ui_cancel") and is_instance_valid(_current_scene):
		if _current_scene.scene_file_path == WORLD_SCENE:
			NetworkManager.leave_game()
			change_scene_to(LOBBY_SCENE)
