extends Node
## Tactical equipment: flashbang, smoke, frag and the medkit, with the
## screen-space effects pushed to every player through NetworkManager.

signal inventory_changed(flashbangs: int, smokes: int, frags: int, medkits: int)
signal flash_triggered(duration: float)
signal smoke_triggered(duration: float, position: Vector3)
signal frag_triggered(position: Vector3, damage: float)

const FRAG_DAMAGE := 85.0
const FRAG_RADIUS := 6.5
const FLASH_DURATION := 4.0
const SMOKE_DURATION := 8.0

var _audio: Node = null


func _ready() -> void:
	_audio = get_node_or_null("../GunAudio")
	NetworkManager.grenade_broadcast.connect(_on_grenade_broadcast)


func bind_audio(audio: Node) -> void:
	_audio = audio


func throw_grenade(kind: String, position: Vector3) -> bool:
	match kind:
		"flashbang":
			if GameState.flashbangs <= 0:
				return false
			GameState.flashbangs -= 1
		"smoke":
			if GameState.smokes <= 0:
				return false
			GameState.smokes -= 1
		"frag":
			if GameState.frags <= 0:
				return false
			GameState.frags -= 1
		_:
			return false
	NetworkManager.request_grenade(kind, position)
	_emit_inventory()
	return true


func use_medkit() -> bool:
	if GameState.medkits <= 0:
		return false
	if GameState.health >= GameState.max_health:
		return false
	GameState.medkits -= 1
	GameState.heal(50.0)
	_emit_inventory()
	return true


func _on_grenade_broadcast(kind: String, position: Vector3) -> void:
	match kind:
		"flashbang":
			flash_triggered.emit(FLASH_DURATION)
			if _audio != null and _audio.has_method("play_flash_ring"):
				_audio.call("play_flash_ring")
		"smoke":
			smoke_triggered.emit(SMOKE_DURATION, position)
		"frag":
			frag_triggered.emit(position, FRAG_DAMAGE)
			if _audio != null and _audio.has_method("play_explosion"):
				_audio.call("play_explosion")
			_apply_frag_damage(position)


func _apply_frag_damage(position: Vector3) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var distance := camera.global_position.distance_to(position)
	if distance > FRAG_RADIUS:
		return
	var falloff := 1.0 - clampf(distance / FRAG_RADIUS, 0.0, 1.0)
	var damage := FRAG_DAMAGE * (0.35 + 0.65 * falloff)
	GameState.take_damage(damage)


func _emit_inventory() -> void:
	inventory_changed.emit(GameState.flashbangs, GameState.smokes, GameState.frags, GameState.medkits)


func refresh_inventory() -> void:
	_emit_inventory()
