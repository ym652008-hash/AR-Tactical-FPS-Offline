extends Node
## Firing, recoil, ammunition and the per-class reload choreography.

signal ammo_changed(current: int, reserve: int)
signal weapon_changed(weapon: WeaponResource)
signal fired(weapon: WeaponResource)
signal reload_started(style: String)
signal reload_finished
signal hit_registered(target_id: int, damage: float, headshot: bool, world_position: Vector3)
signal recoil_applied(pitch_degrees: float, yaw_degrees: float)

const SHELL_SCENE := "res://scenes/gameplay/bullet_shell.tscn"
const RELOAD_TIME := {
	"AR_SMG": 1.9,
	"TOP_MAG": 1.6,
	"PISTOL": 1.4,
	"SNIPER_BOLT": 2.2,
}

@export var rig_path: NodePath
@export var audio_path: NodePath
@export var world_root_path: NodePath

var weapon: WeaponResource = null
var current_ammo: int = 0
var reserve_ammo: int = 0
var is_reloading: bool = false
var is_aiming: bool = false
var bolt_cycling: bool = false

var _rig: Node3D = null
var _audio: Node = null
var _world_root: Node3D = null
var _camera: Camera3D = null
var _cooldown: float = 0.0
var _burst_remaining: int = 0
var _burst_timer: float = 0.0
var _trigger_held: bool = false
var _reload_elapsed: float = 0.0
var _reload_duration: float = 1.9
var _reload_style: String = "AR_SMG"
var _reload_played: Dictionary = {}
var _bolt_timer: float = 0.0
var _shell_scene: PackedScene = null


func _ready() -> void:
	_rig = get_node_or_null(rig_path)
	_audio = get_node_or_null(audio_path)
	_world_root = get_node_or_null(world_root_path)
	_camera = get_viewport().get_camera_3d()
	_shell_scene = load(SHELL_SCENE) as PackedScene
	GameState.loadout_changed.connect(_on_loadout_changed)
	equip(GameState.equipped_weapon())


func _on_loadout_changed() -> void:
	if GameState.equipped_weapon() != null and weapon != null and GameState.equipped_weapon().id != weapon.id:
		equip(GameState.equipped_weapon())


func equip(new_weapon: WeaponResource) -> void:
	if new_weapon == null:
		return
	weapon = new_weapon
	var capacity := magazine_size()
	current_ammo = capacity
	reserve_ammo = capacity * 5
	is_reloading = false
	bolt_cycling = false
	_burst_remaining = 0
	if _rig != null and _rig.has_method("load_weapon"):
		_rig.call("load_weapon", weapon)
	ammo_changed.emit(current_ammo, reserve_ammo)
	weapon_changed.emit(weapon)


func magazine_size() -> int:
	if weapon == null:
		return 30
	if GameState.has_extended_mag:
		return int(round(float(weapon.mag_size) * 1.5))
	return weapon.mag_size


func _process(delta: float) -> void:
	_cooldown = maxf(_cooldown - delta, 0.0)

	if bolt_cycling:
		_bolt_timer -= delta
		if _bolt_timer <= 0.0:
			bolt_cycling = false

	if is_reloading:
		_advance_reload(delta)
		return

	if _burst_remaining > 0:
		_burst_timer -= delta
		if _burst_timer <= 0.0:
			_fire_once()
			_burst_remaining -= 1
			_burst_timer = weapon.shot_interval() if weapon != null else 0.1
		return

	if _trigger_held and weapon != null and weapon.fire_mode == "AUTO":
		if _cooldown <= 0.0 and not bolt_cycling:
			_fire_once()


func set_trigger(held: bool) -> void:
	if held and not _trigger_held:
		_trigger_held = true
		if weapon != null and not is_reloading and not bolt_cycling:
			match weapon.fire_mode:
				"SEMI":
					_fire_once()
				"BURST":
					if _cooldown <= 0.0:
						_burst_remaining = 3
						_burst_timer = 0.0
				"BOLT":
					_fire_once()
	elif not held:
		_trigger_held = false


func request_reload() -> void:
	if is_reloading or weapon == null:
		return
	if current_ammo >= magazine_size() or reserve_ammo <= 0:
		return
	_reload_style = weapon.reload_style
	_reload_duration = float(RELOAD_TIME.get(_reload_style, 1.9))
	_reload_elapsed = 0.0
	_reload_played.clear()
	is_reloading = true
	_burst_remaining = 0
	reload_started.emit(_reload_style)


func _advance_reload(delta: float) -> void:
	_reload_elapsed += delta
	var t := clampf(_reload_elapsed / _reload_duration, 0.0, 1.0)
	if _rig != null and _rig.has_method("apply_reload_pose"):
		_rig.call("apply_reload_pose", _reload_style, t)

	match _reload_style:
		"AR_SMG":
			_play_stage("mag_out", 0.30)
			_play_stage("mag_in", 0.80)
			_play_stage("bolt", 1.42)
		"TOP_MAG":
			_play_stage("top_mag_out", 0.28)
			_play_stage("top_mag_in", 0.78)
			_play_stage("bolt", 1.25)
		"PISTOL":
			_play_stage("pistol_out", 0.25)
			_play_stage("pistol_in", 0.70)
			_play_stage("slide", 1.05)
		"SNIPER_BOLT":
			_play_stage("bolt_heavy", 0.45)

	if t >= 1.0:
		_finish_reload()


func _play_stage(stage: String, at_time: float) -> void:
	if _reload_played.has(stage):
		return
	if _reload_elapsed < at_time:
		return
	_reload_played[stage] = true
	if _audio != null and _audio.has_method("play_reload_stage"):
		_audio.call("play_reload_stage", _reload_style, stage)
	if stage == "mag_in" or stage == "top_mag_in" or stage == "pistol_in":
		_vibrate(45)
	elif stage == "bolt_heavy" or stage == "bolt":
		_vibrate(60)


func _finish_reload() -> void:
	var capacity := magazine_size()
	var needed := capacity - current_ammo
	var taken := mini(needed, reserve_ammo)
	current_ammo += taken
	reserve_ammo -= taken
	is_reloading = false
	if _rig != null and _rig.has_method("clear_reload_pose"):
		_rig.call("clear_reload_pose")
	ammo_changed.emit(current_ammo, reserve_ammo)
	reload_finished.emit()


func _fire_once() -> void:
	if weapon == null or is_reloading or bolt_cycling:
		return
	if current_ammo <= 0:
		if _audio != null and _audio.has_method("play_dry_fire"):
			_audio.call("play_dry_fire")
		_cooldown = 0.25
		request_reload()
		return

	current_ammo -= 1
	_cooldown = weapon.shot_interval()
	ammo_changed.emit(current_ammo, reserve_ammo)

	# 1. weapon kick and muzzle flash
	if _rig != null:
		if _rig.has_method("kick"):
			_rig.call("kick", weapon.recoil_v, weapon.recoil_h)
		if _rig.has_method("flash_muzzle"):
			_rig.call("flash_muzzle")

	# 2. camera climb with a little horizontal wander
	var pitch_kick: float = weapon.recoil_v * (0.55 if is_aiming else 1.0)
	var yaw_kick: float = randf_range(-weapon.recoil_h, weapon.recoil_h) * 0.35
	recoil_applied.emit(pitch_kick, yaw_kick)

	# 3. brass
	_eject_shell()

	# 4. report
	var suppressed: bool = GameState.has_suppressor or weapon.built_in_suppressor
	if _audio != null and _audio.has_method("play_shot"):
		_audio.call("play_shot", weapon.category, suppressed)
	_vibrate(weapon.vibration_ms())

	# 5. trace
	_trace_shot()
	fired.emit(weapon)

	# 6. bolt actions cycle after every round
	if weapon.fire_mode == "BOLT":
		bolt_cycling = true
		_bolt_timer = 0.45
	if current_ammo == 0 and reserve_ammo > 0:
		request_reload()


func _trace_shot() -> void:
	if _camera == null:
		_camera = get_viewport().get_camera_3d()
	if _camera == null or weapon == null:
		return
	var origin := _camera.global_position
	var dir := -_camera.global_transform.basis.z
	var spread := deg_to_rad(0.6) * (0.4 if is_aiming else 1.0) * (weapon.recoil_h * 0.25)
	dir = dir.rotated(_camera.global_transform.basis.x, randf_range(-spread, spread))
	dir = dir.rotated(_camera.global_transform.basis.y, randf_range(-spread, spread))

	var space := get_viewport().world_3d.direct_space_state
	var query := PhysicsRayQueryParameters3D.create(origin, origin + dir * 220.0)
	query.collide_with_areas = false
	query.collide_with_bodies = true
	query.exclude = [_camera.get_parent() as CollisionObject3D] if _camera.get_parent() is CollisionObject3D else []
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		return
	var collider = hit.get("collider")
	if collider == null:
		return
	if not collider.has_meta("player_id"):
		return
	var target_id := int(collider.get_meta("player_id"))
	if target_id == NetworkManager.local_id():
		return
	var zone := str(collider.get_meta("hit_zone", "body"))
	var damage := weapon.damage
	if zone == "head":
		damage *= 2.5
	NetworkManager.request_hit(target_id, damage, zone == "head", hit.get("position", Vector3.ZERO))
	hit_registered.emit(target_id, damage, zone == "head", hit.get("position", Vector3.ZERO))


func _eject_shell() -> void:
	if _shell_scene == null or _world_root == null:
		return
	var shell := _shell_scene.instantiate() as RigidBody3D
	if shell == null:
		return
	var spawn := Vector3(0.28, -0.18, -0.35)
	if _rig != null:
		spawn = _rig.global_transform * Vector3(0.12, -0.02, -0.3)
	_world_root.add_child(shell)
	shell.global_position = spawn
	shell.linear_velocity = (_rig.global_transform.basis.x * randf_range(1.4, 2.6)
		+ Vector3.UP * randf_range(1.2, 2.0)) if _rig != null else Vector3(1.5, 1.6, 0.0)
	shell.angular_velocity = Vector3(randf_range(-8, 8), randf_range(-8, 8), randf_range(-8, 8))
	get_tree().create_timer(1.5).timeout.connect(func() -> void:
		if is_instance_valid(shell):
			shell.queue_free())


func _vibrate(ms: int) -> void:
	if OS.has_feature("mobile"):
		Input.vibrate_handheld(ms)


func set_aiming(aiming: bool) -> void:
	is_aiming = aiming


func switch_weapon() -> void:
	GameState.active_slot = 1 - GameState.active_slot
	equip(GameState.equipped_weapon())


func reserve_for_display() -> int:
	return reserve_ammo
