extends Node
## LAN multiplayer over ENet plus the authoritative match bookkeeping.
##
## Everything here works with no internet connection: the host is a plain ENet
## server on the local network, rooms are announced with a UDP broadcast, and
## the whole match state (health, kills, respawns) is owned by the host.

signal match_started
signal rooms_updated(rooms: Array)
signal roster_updated(players: Dictionary)
signal shot_broadcast(shooter_id: int, origin: Vector3, direction: Vector3, weapon_id: int)
signal damage_received(player_id: int, amount: float, headshot: bool, world_position: Vector3)
signal kill_feed(victim_id: int, killer_id: int, weapon_name: String)
signal grenade_broadcast(kind: String, position: Vector3)
signal respawn_done(player_id: int)
signal connection_changed(state: String)

const DEFAULT_PORT := 7777
const DISCOVERY_PORT := 7778
const MAX_CLIENTS := 7
const SERVER_ID := 1
const RESPAWN_DELAY := 5.0
const BOT_ID_BASE := 100

var is_host: bool = false
var is_connected: bool = false
var room_name: String = "Tactical Room"
var players: Dictionary = {}          # peer id -> player dictionary
var rooms: Array = []                 # discovered LAN rooms

var _broadcast: PacketPeerUDP = null
var _listener: PacketPeerUDP = null
var _broadcast_accum: float = 0.0
var _scan_accum: float = 0.0
var _scanning: bool = false
var _scan_seen: Dictionary = {}


func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)


func _process(delta: float) -> void:
	if is_host and _broadcast != null:
		_broadcast_accum += delta
		if _broadcast_accum >= 1.0:
			_broadcast_accum = 0.0
			_send_broadcast()
	if _scanning:
		_scan_accum += delta
		_poll_discovery_packets()
		if _scan_accum >= 1.4:
			_scanning = false
			rooms = _scan_seen.values()
			rooms.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				return str(a.get("name", "")) < str(b.get("name", "")))
			rooms_updated.emit(rooms)


# ---------------------------------------------------------------- hosting --
func host_game(port: int = DEFAULT_PORT) -> bool:
	leave_game()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port, MAX_CLIENTS)
	if err != OK:
		push_warning("NetworkManager: cannot host on port %d (%s)" % [port, err])
		connection_changed.emit("host_failed")
		return false
	multiplayer.multiplayer_peer = peer
	is_host = true
	is_connected = true
	players.clear()
	_register_local_player()
	_start_discovery_broadcast()
	connection_changed.emit("hosting")
	return true


func join_game(address: String, port: int = DEFAULT_PORT) -> bool:
	leave_game()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(address, port)
	if err != OK:
		push_warning("NetworkManager: cannot reach %s:%d (%s)" % [address, port, err])
		connection_changed.emit("join_failed")
		return false
	multiplayer.multiplayer_peer = peer
	is_host = false
	is_connected = false
	connection_changed.emit("connecting")
	return true


func leave_game() -> void:
	_stop_discovery_broadcast()
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = null
	is_host = false
	is_connected = false
	players.clear()
	roster_updated.emit(players)


func has_peer() -> bool:
	return multiplayer.multiplayer_peer != null


func local_id() -> int:
	if not has_peer():
		return SERVER_ID
	return multiplayer.get_unique_id()


func _register_local_player() -> void:
	var id := local_id()
	players[id] = {
		"name": GameState.player_name,
		"team": GameState.team_id,
		"kills": 0,
		"deaths": 0,
		"score": 0,
		"health": GameState.max_health,
		"weapon_id": GameState.primary_weapon_id,
		"is_bot": false,
	}
	roster_updated.emit(players)


# ------------------------------------------------------------------ rooms --
func refresh_rooms() -> void:
	if _listener == null:
		_listener = PacketPeerUDP.new()
		var err := _listener.bind(DISCOVERY_PORT)
		if err != OK:
			# Another process may own the port; discovery simply reports nothing.
			_listener = null
			rooms = []
			rooms_updated.emit(rooms)
			return
	_scan_seen.clear()
	_scan_accum = 0.0
	_scanning = true


func _poll_discovery_packets() -> void:
	if _listener == null:
		return
	while _listener.get_available_packet_count() > 0:
		var packet := _listener.get_packet()
		var text := packet.get_string_from_utf8()
		var parts := text.split("|")
		if parts.size() < 6 or parts[0] != "ARFPS":
			continue
		var ip := _listener.get_packet_ip()
		if ip == "127.0.0.1" and is_host:
			continue
		_scan_seen[ip + ":" + parts[5]] = {
			"name": parts[1],
			"mode": parts[2],
			"players": int(parts[3]),
			"ip": ip,
			"port": int(parts[5]),
		}


func _start_discovery_broadcast() -> void:
	_stop_discovery_broadcast()
	_broadcast = PacketPeerUDP.new()
	_broadcast.set_broadcast_enabled(true)
	_broadcast.set_dest_address("255.255.255.255", DISCOVERY_PORT)
	_broadcast_accum = 0.0


func _send_broadcast() -> void:
	if _broadcast == null:
		return
	var packet := "ARFPS|%s|%s|%d|%d|%d" % [
		room_name.replace("|", " "),
		GameState.game_mode,
		players.size(),
		DEFAULT_PORT,
		DEFAULT_PORT,
	]
	_broadcast.put_packet(packet.to_utf8_buffer())


func _stop_discovery_broadcast() -> void:
	if _broadcast != null:
		_broadcast.close()
		_broadcast = null


# -------------------------------------------------------------- connection --
func _on_peer_connected(id: int) -> void:
	if is_host:
		# The client asks to join right after connecting; nothing to do yet.
		pass
	connection_changed.emit("peer_connected")


func _on_peer_disconnected(id: int) -> void:
	if players.has(id):
		players.erase(id)
		roster_updated.emit(players)
		if is_host:
			sync_roster.rpc(players)


func _on_connected_to_server() -> void:
	is_connected = true
	request_join.rpc_id(SERVER_ID, GameState.player_name, GameState.team_id, GameState.primary_weapon_id)
	connection_changed.emit("connected")


func _on_connection_failed() -> void:
	is_connected = false
	connection_changed.emit("connection_failed")


func _on_server_disconnected() -> void:
	is_connected = false
	players.clear()
	roster_updated.emit(players)
	connection_changed.emit("server_disconnected")


# ------------------------------------------------------------------- match --
func start_match() -> void:
	if not is_host:
		return
	GameState.match_running = true
	for id in players.keys():
		players[id]["health"] = GameState.max_health
	start_match_rpc.rpc()
	start_match_rpc()


@rpc("authority", "call_local", "reliable")
func start_match_rpc() -> void:
	GameState.match_running = true
	match_started.emit()


# --------------------------------------------------------------------- rpc --
@rpc("any_peer", "call_local", "reliable")
func request_join(p_name: String, p_team: int, p_weapon: int) -> void:
	if not is_host:
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender == 0:
		sender = local_id()
	players[sender] = {
		"name": p_name,
		"team": p_team,
		"kills": 0,
		"deaths": 0,
		"score": 0,
		"health": GameState.max_health,
		"weapon_id": p_weapon,
		"is_bot": false,
	}
	sync_roster.rpc(players)


@rpc("authority", "call_local", "reliable")
func sync_roster(p_players: Dictionary) -> void:
	players = p_players
	roster_updated.emit(players)


@rpc("any_peer", "call_local", "reliable")
func request_shot(origin: Vector3, direction: Vector3, weapon_id: int) -> void:
	var shooter := multiplayer.get_remote_sender_id()
	if shooter == 0:
		shooter = local_id()
	shot_broadcast.emit(shooter, origin, direction, weapon_id)
	if is_host and multiplayer.multiplayer_peer != null and multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
		relay_shot.rpc(shooter, origin, direction, weapon_id)


@rpc("authority", "call_local", "reliable")
func relay_shot(shooter: int, origin: Vector3, direction: Vector3, weapon_id: int) -> void:
	if shooter == local_id():
		return
	shot_broadcast.emit(shooter, origin, direction, weapon_id)


@rpc("any_peer", "call_local", "reliable")
func request_hit(target_id: int, amount: float, headshot: bool, world_position: Vector3) -> void:
	if not is_host:
		return
	var shooter := multiplayer.get_remote_sender_id()
	if shooter == 0:
		shooter = local_id()
	if not players.has(target_id):
		return
	var target: Dictionary = players[target_id]
	target["health"] = float(target.get("health", 100.0)) - amount
	players[target_id] = target
	apply_hit.rpc(target_id, amount, headshot, world_position)
	if float(target["health"]) <= 0.0:
		_finish_kill(shooter, target_id)


@rpc("authority", "call_local", "reliable")
func apply_hit(target_id: int, amount: float, headshot: bool, world_position: Vector3) -> void:
	if target_id == local_id():
		GameState.take_damage(amount)
	damage_received.emit(target_id, amount, headshot, world_position)


func _finish_kill(killer_id: int, victim_id: int) -> void:
	var victim: Dictionary = players.get(victim_id, {})
	victim["health"] = 0.0
	victim["deaths"] = int(victim.get("deaths", 0)) + 1
	players[victim_id] = victim
	if players.has(killer_id):
		var killer: Dictionary = players[killer_id]
		killer["kills"] = int(killer.get("kills", 0)) + 1
		killer["score"] = int(killer.get("score", 0)) + 100
		players[killer_id] = killer
	var weapon_name := "WEAPON"
	if players.has(killer_id):
		var w := WeaponDatabase.get_weapon(int(players[killer_id].get("weapon_id", 12)))
		if w != null:
			weapon_name = w.display_name
	notify_kill.rpc(victim_id, killer_id, weapon_name)
	notify_kill(victim_id, killer_id, weapon_name)
	sync_roster.rpc(players)
	_schedule_respawn(victim_id)


func _schedule_respawn(player_id: int) -> void:
	if not is_host:
		return
	await get_tree().create_timer(RESPAWN_DELAY).timeout
	if not players.has(player_id):
		return
	var p: Dictionary = players[player_id]
	p["health"] = GameState.max_health
	players[player_id] = p
	do_respawn.rpc(player_id)
	do_respawn(player_id)
	sync_roster.rpc(players)


@rpc("authority", "call_local", "reliable")
func notify_kill(victim_id: int, killer_id: int, weapon_name: String) -> void:
	if victim_id == local_id():
		GameState.register_death()
	if killer_id == local_id():
		GameState.register_kill()
	kill_feed.emit(victim_id, killer_id, weapon_name)


@rpc("authority", "call_local", "reliable")
func do_respawn(player_id: int) -> void:
	if player_id == local_id():
		GameState.health = GameState.max_health
	respawn_done.emit(player_id)


@rpc("any_peer", "call_local", "reliable")
func request_grenade(kind: String, position: Vector3) -> void:
	if not is_host:
		return
	broadcast_grenade.rpc(kind, position)


@rpc("authority", "call_local", "reliable")
func broadcast_grenade(kind: String, position: Vector3) -> void:
	grenade_broadcast.emit(kind, position)


func player_name_of(id: int) -> String:
	if players.has(id):
		return str(players[id].get("name", "Player"))
	return "Player"


func roster_array() -> Array:
	var out: Array = []
	for id in players.keys():
		var entry: Dictionary = players[id].duplicate()
		entry["id"] = id
		out.append(entry)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("score", 0)) > int(b.get("score", 0)))
	return out


func add_bot(bot_name: String, team: int) -> int:
	if not is_host:
		return -1
	var id := BOT_ID_BASE + players.size()
	while players.has(id):
		id += 1
	players[id] = {
		"name": bot_name,
		"team": team,
		"kills": 0,
		"deaths": 0,
		"score": 0,
		"health": GameState.max_health,
		"weapon_id": 12,
		"is_bot": true,
	}
	roster_updated.emit(players)
	return id


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_PREDELETE:
		_stop_discovery_broadcast()
		if _listener != null:
			_listener.close()
			_listener = null
