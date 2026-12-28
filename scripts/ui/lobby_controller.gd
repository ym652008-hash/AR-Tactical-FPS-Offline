extends Control
## Tactical lobby: identity, loadout summary, LAN rooms, settings and the
## cinematic entrance.

const ARMORY_SCENE := "res://scenes/lobby/armory_3d.tscn"

@onready var camera_background: TextureRect = $CameraBackground
@onready var logo_label: Label = $Margin/MainLayout/TopBar/LogoLabel
@onready var name_input: LineEdit = $Margin/MainLayout/TopBar/NameInput
@onready var mute_button: Button = $Margin/MainLayout/TopBar/MuteButton
@onready var settings_button: Button = $Margin/MainLayout/TopBar/SettingsButton

@onready var equipped_weapon_label: Label = $Margin/MainLayout/CenterArea/ModeAndArmoryPanel/EquippedCard/EquippedVBox/EquippedWeaponLabel
@onready var button_ffa: Button = $Margin/MainLayout/CenterArea/ModeAndArmoryPanel/ModeButtons/ButtonFFA
@onready var button_tdm: Button = $Margin/MainLayout/CenterArea/ModeAndArmoryPanel/ModeButtons/ButtonTDM
@onready var team_row: HBoxContainer = $Margin/MainLayout/CenterArea/ModeAndArmoryPanel/TeamButtons
@onready var team_red_button: Button = $Margin/MainLayout/CenterArea/ModeAndArmoryPanel/TeamButtons/TeamRedBtn
@onready var team_blue_button: Button = $Margin/MainLayout/CenterArea/ModeAndArmoryPanel/TeamButtons/TeamBlueBtn
@onready var open_armory_button: Button = $Margin/MainLayout/CenterArea/ModeAndArmoryPanel/OpenArmoryButton

@onready var host_button: Button = $Margin/MainLayout/CenterArea/MultiplayerPanel/HostButton
@onready var refresh_button: Button = $Margin/MainLayout/CenterArea/MultiplayerPanel/RefreshRoomsButton
@onready var room_list: VBoxContainer = $Margin/MainLayout/CenterArea/MultiplayerPanel/RoomScroll/RoomList
@onready var manual_ip_input: LineEdit = $Margin/MainLayout/CenterArea/MultiplayerPanel/ManualRow/ManualIPInput
@onready var direct_connect_button: Button = $Margin/MainLayout/CenterArea/MultiplayerPanel/ManualRow/DirectConnectButton
@onready var players_list: VBoxContainer = $Margin/MainLayout/CenterArea/MultiplayerPanel/ConnectedPlayersList
@onready var start_match_button: Button = $Margin/MainLayout/CenterArea/MultiplayerPanel/StartMatchButton

@onready var settings_popup: PanelContainer = $SettingsPopup
@onready var gyro_slider: HSlider = $SettingsPopup/SettingsVBox/GyroRow/GyroSlider
@onready var scope_2x_slider: HSlider = $SettingsPopup/SettingsVBox/Scope2xRow/Scope2xSlider
@onready var scope_4x_slider: HSlider = $SettingsPopup/SettingsVBox/Scope4xRow/Scope4xSlider
@onready var scope_8x_slider: HSlider = $SettingsPopup/SettingsVBox/Scope8xRow/Scope8xSlider
@onready var touch_slider: HSlider = $SettingsPopup/SettingsVBox/TouchRow/TouchSlider
@onready var close_settings_button: Button = $SettingsPopup/SettingsVBox/CloseSettingsButton

var _music: Node = null
var _armory_instance: Control = null


func _ready() -> void:
	settings_popup.visible = false
	name_input.text = GameState.player_name
	name_input.max_length = 18

	name_input.text_changed.connect(_on_name_changed)
	mute_button.pressed.connect(_on_mute_pressed)
	settings_button.pressed.connect(_on_settings_pressed)
	button_ffa.pressed.connect(func() -> void: _set_mode("FFA", 0))
	button_tdm.pressed.connect(func() -> void: _set_mode("TDM", 1))
	team_red_button.pressed.connect(func() -> void: _set_team(1))
	team_blue_button.pressed.connect(func() -> void: _set_team(2))
	open_armory_button.pressed.connect(_open_armory)
	host_button.pressed.connect(_on_host_pressed)
	refresh_button.pressed.connect(_on_refresh_pressed)
	direct_connect_button.pressed.connect(_on_direct_connect_pressed)
	start_match_button.pressed.connect(_on_start_match_pressed)
	close_settings_button.pressed.connect(_on_close_settings)

	NetworkManager.rooms_updated.connect(_on_rooms_updated)
	NetworkManager.roster_updated.connect(_on_roster_updated)
	NetworkManager.connection_changed.connect(_on_connection_changed)
	GameState.loadout_changed.connect(_refresh_loadout)

	gyro_slider.min_value = 0.1
	gyro_slider.max_value = 3.0
	gyro_slider.step = 0.05
	scope_2x_slider.min_value = 0.1
	scope_2x_slider.max_value = 2.0
	scope_2x_slider.step = 0.05
	scope_4x_slider.min_value = 0.1
	scope_4x_slider.max_value = 2.0
	scope_4x_slider.step = 0.05
	scope_8x_slider.min_value = 0.05
	scope_8x_slider.max_value = 1.5
	scope_8x_slider.step = 0.05
	touch_slider.min_value = 0.2
	touch_slider.max_value = 3.0
	touch_slider.step = 0.05
	_sync_settings_sliders()

	_refresh_loadout()
	_set_mode_buttons()
	start_match_button.visible = false
	_play_entrance()
	_start_music()
	_on_refresh_pressed()


func _play_entrance() -> void:
	var targets: Array[Control] = [logo_label, open_armory_button, host_button]
	for target in targets:
		if target != null:
			target.modulate.a = 0.0
	# Let the containers place their children before reading their rest pose,
	# otherwise the tween pins them at (0, 0) and they overlap the card.
	await get_tree().process_frame
	await get_tree().process_frame
	for target in targets:
		if target == null or not is_instance_valid(target):
			continue
		var rest := target.position
		target.position = rest + Vector2(0.0, 40.0)
		var tween := create_tween().set_parallel(true)
		tween.tween_property(target, "modulate:a", 1.0, 0.55) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tween.tween_property(target, "position", rest, 0.55) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _start_music() -> void:
	_music = get_tree().get_first_node_in_group("gun_audio")
	if _music == null:
		return
	if GameState.music_muted:
		if _music.has_method("stop_lobby_music"):
			_music.call("stop_lobby_music")
	else:
		if _music.has_method("start_lobby_music"):
			_music.call("start_lobby_music")
	_update_mute_label()


func _update_mute_label() -> void:
	if mute_button != null:
		mute_button.text = "MUSIC: OFF" if GameState.music_muted else "MUSIC: ON"


func _on_name_changed(text: String) -> void:
	var trimmed := text.strip_edges()
	if trimmed == "":
		return
	GameState.player_name = trimmed
	GameState.save_settings()


func _on_mute_pressed() -> void:
	GameState.set_music_muted(not GameState.music_muted)
	if _music != null:
		if GameState.music_muted and _music.has_method("stop_lobby_music"):
			_music.call("stop_lobby_music")
		elif _music.has_method("start_lobby_music"):
			_music.call("start_lobby_music")
	_update_mute_label()


func _on_settings_pressed() -> void:
	settings_popup.visible = not settings_popup.visible
	_sync_settings_sliders()


func _sync_settings_sliders() -> void:
	gyro_slider.value = GameState.gyro_sensitivity
	scope_2x_slider.value = GameState.scope_2x_gyro_sensitivity
	scope_4x_slider.value = GameState.scope_4x_gyro_sensitivity
	scope_8x_slider.value = GameState.scope_8x_gyro_sensitivity
	touch_slider.value = GameState.touch_sensitivity


func _on_close_settings() -> void:
	GameState.gyro_sensitivity = gyro_slider.value
	GameState.scope_2x_gyro_sensitivity = scope_2x_slider.value
	GameState.scope_4x_gyro_sensitivity = scope_4x_slider.value
	GameState.scope_8x_gyro_sensitivity = scope_8x_slider.value
	GameState.touch_sensitivity = touch_slider.value
	GameState.apply_sensitivity_from_settings()
	settings_popup.visible = false


func _set_mode(mode: String, team: int) -> void:
	GameState.set_game_mode(mode, team)
	_set_mode_buttons()


func _set_team(team: int) -> void:
	GameState.set_game_mode("TDM", team)
	_set_mode_buttons()


func _set_mode_buttons() -> void:
	var tdm := GameState.game_mode == "TDM"
	team_row.visible = tdm
	button_ffa.modulate = Color(1, 1, 1) if not tdm else Color(0.7, 0.72, 0.75)
	button_tdm.modulate = Color(1, 1, 1) if tdm else Color(0.7, 0.72, 0.75)
	team_red_button.modulate = Color(1.0, 0.55, 0.5) if GameState.team_id == 1 else Color(0.7, 0.72, 0.75)
	team_blue_button.modulate = Color(0.55, 0.75, 1.0) if GameState.team_id == 2 else Color(0.7, 0.72, 0.75)


func _refresh_loadout() -> void:
	var weapon := WeaponDatabase.get_weapon(GameState.primary_weapon_id)
	if weapon != null:
		equipped_weapon_label.text = "%s  (%s)" % [weapon.display_name, weapon.scope_type]


func _open_armory() -> void:
	if _armory_instance != null and is_instance_valid(_armory_instance):
		_armory_instance.visible = true
		return
	var packed := load(ARMORY_SCENE) as PackedScene
	if packed == null:
		return
	_armory_instance = packed.instantiate() as Control
	add_child(_armory_instance)
	_armory_instance.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _on_host_pressed() -> void:
	if NetworkManager.host_game():
		start_match_button.visible = true
		host_button.text = "HOSTING..."
		_on_roster_updated(NetworkManager.players)


func _on_refresh_pressed() -> void:
	NetworkManager.refresh_rooms()
	if room_list != null:
		for child in room_list.get_children():
			room_list.remove_child(child)
			child.queue_free()


func _on_rooms_updated(rooms: Array) -> void:
	for child in room_list.get_children():
		room_list.remove_child(child)
		child.queue_free()
	if rooms.is_empty():
		var label := Label.new()
		label.text = "No rooms found - host one"
		label.add_theme_font_size_override("font_size", 15)
		label.add_theme_color_override("font_color", Color(0.65, 0.68, 0.72))
		room_list.add_child(label)
		return
	for room in rooms:
		var button := Button.new()
		button.text = "%s  (%d)  %s" % [str(room.get("name", "Room")), int(room.get("players", 1)), str(room.get("ip", ""))]
		button.custom_minimum_size = Vector2(0, 56)
		button.pressed.connect(func() -> void:
			NetworkManager.join_game(str(room.get("ip", "127.0.0.1")), int(room.get("port", NetworkManager.DEFAULT_PORT))))
		room_list.add_child(button)


func _on_direct_connect_pressed() -> void:
	var address := manual_ip_input.text.strip_edges()
	if address == "":
		address = "127.0.0.1"
	NetworkManager.join_game(address, NetworkManager.DEFAULT_PORT)


func _on_roster_updated(players: Dictionary) -> void:
	if players_list == null:
		return
	for child in players_list.get_children():
		players_list.remove_child(child)
		child.queue_free()
	for id in players.keys():
		var entry: Dictionary = players[id]
		var label := Label.new()
		label.text = "%s%s" % [str(entry.get("name", "Player")), "  (you)" if int(id) == NetworkManager.local_id() else ""]
		label.add_theme_font_size_override("font_size", 16)
		players_list.add_child(label)
	start_match_button.visible = NetworkManager.is_host


func _on_connection_changed(state: String) -> void:
	match state:
		"connected":
			host_button.text = "CONNECTED"
		"hosting":
			host_button.text = "HOSTING..."
		"connection_failed", "server_disconnected":
			host_button.text = "HOST ROOM"
			start_match_button.visible = false


func _on_start_match_pressed() -> void:
	if not NetworkManager.is_host:
		return
	NetworkManager.start_match()
