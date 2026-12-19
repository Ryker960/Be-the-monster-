extends Node
## Server-authoritative lobby and round flow.
## Movement and player transform replication are intentionally handled separately.

signal lobby_changed(message: String)
signal match_changed(message: String)
signal role_changed(role: String)

const PORT := 2456
const MAX_PLAYERS := 8
const ROUND_SECONDS := 300

var player_names: Dictionary = {}
var player_roles: Dictionary = {}
var current_phase := "menu"
var current_map := "Backrooms"
var monster_peer_id := 1
var time_left := 0
var _round_clock := 0.0

func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	player_names[1] = "Host"

func _process(delta: float) -> void:
	if not multiplayer.is_server() or current_phase != "round":
		return
	_round_clock += delta
	if _round_clock >= 1.0:
		_round_clock = 0.0
		time_left = maxi(0, time_left - 1)
		rpc("client_timer", time_left)
		if time_left <= 0:
			_finish_round("Survivors survived!")

func host_game() -> Error:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(PORT, MAX_PLAYERS)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	player_names.clear()
	player_names[1] = "Host"
	current_phase = "lobby"
	lobby_changed.emit(_lobby_text())
	return OK

func join_game(address: String) -> Error:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(address, PORT)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	current_phase = "connecting"
	lobby_changed.emit("Connecting to " + address + ":" + str(PORT))
	return OK

func start_match() -> void:
	if not multiplayer.is_server():
		lobby_changed.emit("Only the host can start the match.")
		return
	var ids: Array = player_names.keys()
	if ids.is_empty():
		ids = [1]
	ids.shuffle()
	monster_peer_id = int(ids[0])
	player_roles.clear()
	for id in ids:
		player_roles[int(id)] = "Monster" if int(id) == monster_peer_id else "Survivor"
	current_map = "Backrooms"
	time_left = ROUND_SECONDS
	_round_clock = 0.0
	current_phase = "round"
	var roles_copy := player_roles.duplicate()
	rpc("client_begin_round", current_map, monster_peer_id, roles_copy, time_left)
	_apply_role_for_local_peer()

func survivor_escaped(peer_id: int) -> void:
	if not multiplayer.is_server() or current_phase != "round":
		return
	player_roles[peer_id] = "Escaped"
	rpc("client_role_update", peer_id, "Escaped")
	if _active_survivor_count() == 0:
		_finish_round("Monster wins! All survivors were caught or escaped.")

func survivor_caught(peer_id: int) -> void:
	if not multiplayer.is_server() or current_phase != "round":
		return
	player_roles[peer_id] = "Caught"
	rpc("client_role_update", peer_id, "Caught")
	if _active_survivor_count() == 0:
		_finish_round("Monster wins! All survivors were caught or escaped.")

func _active_survivor_count() -> int:
	var count := 0
	for id in player_roles:
		if player_roles[id] == "Survivor":
			count += 1
	return count

func _finish_round(result_text: String) -> void:
	current_phase = "results"
	rpc("client_round_finished", result_text)
	match_changed.emit(result_text)

func return_to_lobby() -> void:
	if not multiplayer.is_server():
		return
	current_phase = "lobby"
	player_roles.clear()
	rpc("client_return_lobby", _lobby_text())
	lobby_changed.emit(_lobby_text())

func leave_game() -> void:
	multiplayer.multiplayer_peer = null
	player_names.clear()
	player_roles.clear()
	current_phase = "menu"
	lobby_changed.emit("Disconnected.")

func get_local_role() -> String:
	return str(player_roles.get(multiplayer.get_unique_id(), "Waiting"))

func _apply_role_for_local_peer() -> void:
	role_changed.emit(get_local_role())
	match_changed.emit("Map: " + current_map + " | Role: " + get_local_role())

func _lobby_text() -> String:
	var lines := ["LOBBY • " + str(player_names.size()) + "/" + str(MAX_PLAYERS) + " players"]
	for id in player_names:
		lines.append(str(player_names[id]) + "  (ID " + str(id) + ")")
	lines.append("Map: " + current_map)
	lines.append("Host starts the round.")
	return "\n".join(lines)

func _on_peer_connected(id: int) -> void:
	if not multiplayer.is_server():
		return
	player_names[id] = "Player " + str(id)
	rpc("client_lobby_update", _lobby_text())
	lobby_changed.emit(_lobby_text())

func _on_peer_disconnected(id: int) -> void:
	player_names.erase(id)
	player_roles.erase(id)
	if multiplayer.is_server():
		rpc("client_lobby_update", _lobby_text())
		lobby_changed.emit(_lobby_text())
		if current_phase == "round" and _active_survivor_count() == 0:
			_finish_round("Monster wins! No survivors remain.")

func _on_connected() -> void:
	lobby_changed.emit("Connected! Waiting for the host lobby.")
	rpc_id(1, "server_register_player", "Player " + str(multiplayer.get_unique_id()))

func _on_connection_failed() -> void:
	current_phase = "menu"
	lobby_changed.emit("Connection failed. Check the host address and network.")

func _on_server_disconnected() -> void:
	current_phase = "menu"
	lobby_changed.emit("The host disconnected.")

@rpc("any_peer", "reliable")
func server_register_player(player_name: String) -> void:
	if not multiplayer.is_server():
		return
	var id := multiplayer.get_remote_sender_id()
	player_names[id] = player_name.left(20)
	rpc("client_lobby_update", _lobby_text())
	lobby_changed.emit(_lobby_text())

@rpc("authority", "call_remote", "reliable")
func client_lobby_update(message: String) -> void:
	lobby_changed.emit(message)

@rpc("authority", "call_remote", "reliable")
func client_begin_round(map_name: String, monster_id: int, roles: Dictionary, seconds: int) -> void:
	current_map = map_name
	monster_peer_id = monster_id
	player_roles = roles
	time_left = seconds
	current_phase = "round"
	_apply_role_for_local_peer()

@rpc("authority", "call_remote", "unreliable")
func client_timer(seconds: int) -> void:
	time_left = seconds
	match_changed.emit("Time left: " + _format_time(seconds))

@rpc("authority", "call_remote", "reliable")
func client_role_update(peer_id: int, new_role: String) -> void:
	player_roles[peer_id] = new_role
	if peer_id == multiplayer.get_unique_id():
		role_changed.emit(new_role)

@rpc("authority", "call_remote", "reliable")
func client_round_finished(result_text: String) -> void:
	current_phase = "results"
	match_changed.emit(result_text)

@rpc("authority", "call_remote", "reliable")
func client_return_lobby(message: String) -> void:
	current_phase = "lobby"
	player_roles.clear()
	lobby_changed.emit(message)

func _format_time(seconds: int) -> String:
	return "%02d:%02d" % [seconds / 60, seconds % 60]
