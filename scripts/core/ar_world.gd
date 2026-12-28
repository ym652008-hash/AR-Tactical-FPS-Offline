extends Node3D
## Battlefield controller: builds the AR world, spawns the opponents, applies
## recoil to the look controller and starts the sequential player scan.

const AVATAR_HEIGHT := 1.8
const PLAYER_COLORS: Array[Color] = [
	Color(0.95, 0.35, 0.25),
	Color(0.25, 0.55, 0.95),
	Color(0.35, 0.85, 0.45),
	Color(0.95, 0.8, 0.25),
	Color(0.75, 0.4, 0.9),
	Color(0.2, 0.85, 0.85),
	Color(0.95, 0.55, 0.15),
	Color(0.85, 0.3, 0.65),
]

@onready var camera: Camera3D = $PlayerCamera
@onready var gyro: Node = $PlayerCamera/GyroController
@onready var rig: Node3D = $PlayerCamera/FPSRig
@onready var mechanics: Node = $WeaponMechanics
@onready var audio: Node = $GunAudio
@onready var grenades: Node = $TacticalGrenades
@onready var detector: Node = $AIHumanDetector
@onready var targets_root: Node3D = $WorldRoot/Targets

var _avatars: Dictionary = {}     # player id -> avatar node
var _prev_rotation: Vector3 = Vector3.ZERO
var _spawn_position: Vector3 = Vector3.ZERO


func _ready() -> void:
	add_to_group("ar_world")
	_spawn_position = camera.global_position
	GameState.reset_match_stats()
	NetworkManager.roster_updated.connect(_on_roster_updated)
	NetworkManager.respawn_done.connect(_on_respawn)
	NetworkManager.damage_received.connect(_on_damage_received)
	mechanics.connect("recoil_applied", _on_recoil_applied)
	grenades.call("bind_audio", audio)
	detector.connect("scan_finished", _on_scan_finished)
	_prev_rotation = camera.rotation

	_ensure_opponents()
	_sync_avatars()
	await get_tree().create_timer(0.35).timeout
	detector.call("begin_scan", NetworkManager.roster_array())


## Offline matches need opponents on the field; the host adds AI players when
## no other phone has joined the room.
func _ensure_opponents() -> void:
	if not NetworkManager.is_host:
		return
	if NetworkManager.players.size() > 1:
		return
	for i in 3:
		NetworkManager.add_bot("TRAINEE-%d" % (i + 1), (i % 2) + 1 if GameState.game_mode == "TDM" else 0)


func _on_roster_updated(_players: Dictionary) -> void:
	_sync_avatars()


func _sync_avatars() -> void:
	for id in NetworkManager.players.keys():
		if int(id) == NetworkManager.local_id():
			continue
		if _avatars.has(id):
			continue
		_avatars[id] = _spawn_avatar(int(id), str(NetworkManager.players[id].get("name", "Player")))
	# Drop avatars whose player left.
	for id in _avatars.keys():
		if not NetworkManager.players.has(id):
			var node: Node3D = _avatars[id]
			if is_instance_valid(node):
				node.queue_free()
			_avatars.erase(id)


func _spawn_avatar(player_id: int, display_name: String) -> Node3D:
	var color: Color = PLAYER_COLORS[player_id % PLAYER_COLORS.size()]
	var root := Node3D.new()
	root.name = "Player_%d" % player_id
	root.add_to_group("player_avatar")
	root.set_meta("player_id", player_id)
	root.position = _random_field_position()
	targets_root.add_child(root)

	var visual := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.32
	capsule.height = AVATAR_HEIGHT
	visual.mesh = capsule
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.6
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = 0.25
	visual.material_override = material
	visual.position = Vector3(0, AVATAR_HEIGHT * 0.5, 0)
	root.add_child(visual)

	var body := StaticBody3D.new()
	body.name = "BodyHitbox"
	body.set_meta("player_id", player_id)
	body.set_meta("hit_zone", "body")
	var body_shape := CollisionShape3D.new()
	var body_capsule := CapsuleShape3D.new()
	body_capsule.radius = 0.34
	body_capsule.height = AVATAR_HEIGHT * 0.8
	body_shape.shape = body_capsule
	body_shape.position = Vector3(0, AVATAR_HEIGHT * 0.4, 0)
	body.add_child(body_shape)
	root.add_child(body)

	var head := StaticBody3D.new()
	head.name = "HeadHitbox"
	head.set_meta("player_id", player_id)
	head.set_meta("hit_zone", "head")
	var head_shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.19
	head_shape.shape = sphere
	head_shape.position = Vector3(0, AVATAR_HEIGHT * 0.93, 0)
	head.add_child(head_shape)
	root.add_child(head)

	detector.call("register_fingerprint", player_id, color)
	_animate_avatar(root)
	return root


func _animate_avatar(root: Node3D) -> void:
	var origin := root.position
	var tween := create_tween().set_loops()
	tween.tween_method(func(t: float) -> void:
		if is_instance_valid(root):
			root.position = origin + Vector3(sin(t) * 1.6, 0.0, cos(t * 0.7) * 1.2)
	, 0.0, TAU, 9.0)
	var face := create_tween().set_loops()
	face.tween_method(func(t: float) -> void:
		if is_instance_valid(root):
			root.rotation.y = t
	, 0.0, TAU, 7.0)


func _random_field_position() -> Vector3:
	var angle := randf() * TAU
	var distance := randf_range(4.5, 9.0)
	return Vector3(cos(angle) * distance, 0.0, sin(angle) * distance)


func _process(_delta: float) -> void:
	# Feed real look motion into the weapon sway.
	var delta_rot := camera.rotation - _prev_rotation
	_prev_rotation = camera.rotation
	if rig != null and rig.has_method("apply_look_sway"):
		rig.call("apply_look_sway", Vector2(rad_to_deg(delta_rot.y), rad_to_deg(delta_rot.x)))


func _on_recoil_applied(pitch_degrees: float, yaw_degrees: float) -> void:
	if gyro != null and gyro.has_method("apply_recoil"):
		gyro.call("apply_recoil", pitch_degrees, yaw_degrees)


func _on_scan_finished() -> void:
	detector.call("set_detection_enabled", true)


func _on_respawn(player_id: int) -> void:
	if player_id != NetworkManager.local_id():
		return
	camera.global_position = _spawn_position
	GameState.health = GameState.max_health


func _on_damage_received(player_id: int, _amount: float, _headshot: bool, _pos: Vector3) -> void:
	if player_id != NetworkManager.local_id():
		return
	if OS.has_feature("mobile"):
		Input.vibrate_handheld(90)
