extends Node
## Persistent player profile and the runtime match state that every screen reads.

signal settings_changed
signal loadout_changed
signal stats_changed

const PROFILE_PATH := "user://player_profile.cfg"
const PROFILE_SECTION := "player"

# ---------------------------------------------------------------- persisted --
var player_name: String = ""
var primary_weapon_id: int = 12          # M4A1
var secondary_weapon_id: int = 31        # Glock 17
var has_suppressor: bool = false
var has_laser: bool = false
var has_extended_mag: bool = false
var game_mode: String = "FFA"            # "FFA" or "TDM"
var team_id: int = 0                     # 0 free-for-all, 1 red, 2 blue
var gyro_sensitivity: float = 1.0
var scope_2x_gyro_sensitivity: float = 0.75
var scope_4x_gyro_sensitivity: float = 0.55
var scope_8x_gyro_sensitivity: float = 0.30
var touch_sensitivity: float = 1.0
var music_muted: bool = false

# ------------------------------------------------------------------ runtime --
var health: float = 100.0
var max_health: float = 100.0
var kills: int = 0
var deaths: int = 0
var score: int = 0
var active_slot: int = 0                 # 0 = primary, 1 = secondary
var match_running: bool = false
var medkits: int = 2
var flashbangs: int = 2
var smokes: int = 1
var frags: int = 2


func _ready() -> void:
	load_settings()
	if player_name.strip_edges() == "":
		player_name = "Soldier_" + str(randi() % 900 + 100)
	save_settings()


# ---------------------------------------------------------------- settings --
func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value(PROFILE_SECTION, "player_name", player_name)
	cfg.set_value(PROFILE_SECTION, "primary_weapon_id", primary_weapon_id)
	cfg.set_value(PROFILE_SECTION, "secondary_weapon_id", secondary_weapon_id)
	cfg.set_value(PROFILE_SECTION, "has_suppressor", has_suppressor)
	cfg.set_value(PROFILE_SECTION, "has_laser", has_laser)
	cfg.set_value(PROFILE_SECTION, "has_extended_mag", has_extended_mag)
	cfg.set_value(PROFILE_SECTION, "game_mode", game_mode)
	cfg.set_value(PROFILE_SECTION, "team_id", team_id)
	cfg.set_value(PROFILE_SECTION, "gyro_sensitivity", gyro_sensitivity)
	cfg.set_value(PROFILE_SECTION, "scope_2x_gyro_sensitivity", scope_2x_gyro_sensitivity)
	cfg.set_value(PROFILE_SECTION, "scope_4x_gyro_sensitivity", scope_4x_gyro_sensitivity)
	cfg.set_value(PROFILE_SECTION, "scope_8x_gyro_sensitivity", scope_8x_gyro_sensitivity)
	cfg.set_value(PROFILE_SECTION, "touch_sensitivity", touch_sensitivity)
	cfg.set_value(PROFILE_SECTION, "music_muted", music_muted)
	var err := cfg.save(PROFILE_PATH)
	if err != OK:
		push_warning("GameState: could not save profile (%s)" % err)


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PROFILE_PATH) != OK:
		return
	player_name = str(cfg.get_value(PROFILE_SECTION, "player_name", player_name))
	primary_weapon_id = int(cfg.get_value(PROFILE_SECTION, "primary_weapon_id", primary_weapon_id))
	secondary_weapon_id = int(cfg.get_value(PROFILE_SECTION, "secondary_weapon_id", secondary_weapon_id))
	has_suppressor = bool(cfg.get_value(PROFILE_SECTION, "has_suppressor", has_suppressor))
	has_laser = bool(cfg.get_value(PROFILE_SECTION, "has_laser", has_laser))
	has_extended_mag = bool(cfg.get_value(PROFILE_SECTION, "has_extended_mag", has_extended_mag))
	game_mode = str(cfg.get_value(PROFILE_SECTION, "game_mode", game_mode))
	team_id = int(cfg.get_value(PROFILE_SECTION, "team_id", team_id))
	gyro_sensitivity = float(cfg.get_value(PROFILE_SECTION, "gyro_sensitivity", gyro_sensitivity))
	scope_2x_gyro_sensitivity = float(cfg.get_value(PROFILE_SECTION, "scope_2x_gyro_sensitivity", scope_2x_gyro_sensitivity))
	scope_4x_gyro_sensitivity = float(cfg.get_value(PROFILE_SECTION, "scope_4x_gyro_sensitivity", scope_4x_gyro_sensitivity))
	scope_8x_gyro_sensitivity = float(cfg.get_value(PROFILE_SECTION, "scope_8x_gyro_sensitivity", scope_8x_gyro_sensitivity))
	touch_sensitivity = float(cfg.get_value(PROFILE_SECTION, "touch_sensitivity", touch_sensitivity))
	music_muted = bool(cfg.get_value(PROFILE_SECTION, "music_muted", music_muted))


func set_music_muted(muted: bool) -> void:
	music_muted = muted
	save_settings()
	settings_changed.emit()


func apply_sensitivity_from_settings() -> void:
	save_settings()
	settings_changed.emit()


## Gyro multiplier for a scope type, as the four sliders in the lobby define it.
func gyro_sensitivity_for_scope(scope_type: String) -> float:
	match scope_type:
		"8X":
			return gyro_sensitivity * scope_8x_gyro_sensitivity
		"4X":
			return gyro_sensitivity * scope_4x_gyro_sensitivity
		"2X":
			return gyro_sensitivity * scope_2x_gyro_sensitivity
		_:
			return gyro_sensitivity


# ----------------------------------------------------------------- loadout --
func equipped_weapon() -> WeaponResource:
	var id := primary_weapon_id if active_slot == 0 else secondary_weapon_id
	return WeaponDatabase.get_weapon(id)


func equip_weapon(weapon_id: int, as_secondary: bool = false) -> void:
	if as_secondary:
		secondary_weapon_id = weapon_id
	else:
		primary_weapon_id = weapon_id
	save_settings()
	loadout_changed.emit()


func set_tactical_attachment(kind: String, enabled: bool) -> void:
	match kind:
		"suppressor":
			has_suppressor = enabled
		"laser":
			has_laser = enabled
		"extended_mag":
			has_extended_mag = enabled
	save_settings()
	loadout_changed.emit()


func set_game_mode(mode: String, team: int = 0) -> void:
	game_mode = mode
	team_id = team if mode == "TDM" else 0
	save_settings()
	settings_changed.emit()


# ------------------------------------------------------------------- match --
func reset_match_stats() -> void:
	health = max_health
	kills = 0
	deaths = 0
	score = 0
	medkits = 2
	flashbangs = 2
	smokes = 1
	frags = 2
	stats_changed.emit()


func take_damage(amount: float) -> void:
	health = clampf(health - amount, 0.0, max_health)
	stats_changed.emit()


func heal(amount: float) -> void:
	health = clampf(health + amount, 0.0, max_health)
	stats_changed.emit()


func register_kill() -> void:
	kills += 1
	score += 100
	stats_changed.emit()


func register_death() -> void:
	deaths += 1
	stats_changed.emit()
