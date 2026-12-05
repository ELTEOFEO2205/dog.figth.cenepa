extends Node

signal network_status_changed(message: String)
signal match_phase_changed(phase: int)
signal projectile_spawn_requested(data: Dictionary)
signal match_finished(winner_peer_id: int, defeated_peer_id: int)
signal rooms_updated(rooms: Array[Dictionary])

enum MatchPhase {
	LOBBY,
	BRIEFING,
	COUNTDOWN,
	COMBAT,
	GAMEOVER
}

enum ProjectileKind {
	MISSILE,
	FLARE
}

const PORT: int = 8910
const DISCOVERY_PORT: int = 8911
const MAX_CLIENTS: int = 2
const ANNOUNCEMENT_INTERVAL: float = 1.0
const ROOM_EXPIRY_MS: int = 4000
const DISCOVERY_MAGIC: String = "CENEPA_DOGFIGHT_LAN_V1"
const BRIEFING_SCENE: String = "res://scenes/BriefingScreen.tscn"
const PHASE_LOBBY: int = MatchPhase.LOBBY
const PHASE_BRIEFING: int = MatchPhase.BRIEFING
const PHASE_COUNTDOWN: int = MatchPhase.COUNTDOWN
const PHASE_COMBAT: int = MatchPhase.COMBAT
const PHASE_GAMEOVER: int = MatchPhase.GAMEOVER

var match_phase: int = MatchPhase.LOBBY
var game_port: int = PORT
var _peer: ENetMultiplayerPeer
var _discovery_peer: PacketPeerUDP
var _announcer: PacketPeerUDP
var _discovery_timer: Timer
var _announcement_timer: Timer
var _round_ammunition: Dictionary = {}
var _last_launch_msec: Dictionary = {}
var _room_transition_started: bool = false
var _discovered_rooms: Dictionary = {}


func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	_discovery_timer = Timer.new()
	_discovery_timer.wait_time = 0.2
	_discovery_timer.timeout.connect(_poll_room_announcements)
	add_child(_discovery_timer)
	_discovery_timer.start()
	_announcement_timer = Timer.new()
	_announcement_timer.wait_time = ANNOUNCEMENT_INTERVAL
	_announcement_timer.timeout.connect(_announce_room)
	add_child(_announcement_timer)


func create_room(port: int = PORT) -> Error:
	if not _is_valid_port(port):
		network_status_changed.emit("El puerto debe estar entre 1024 y 65535.")
		return ERR_INVALID_PARAMETER
	if _peer != null:
		disconnect_from_game()
	stop_discovery()
	_peer = ENetMultiplayerPeer.new()
	var result: Error = _peer.create_server(port, MAX_CLIENTS)
	if result != OK:
		_peer = null
		start_discovery()
		network_status_changed.emit("No se pudo abrir el puerto UDP %d (%s)." % [port, error_string(result)])
		return result
	multiplayer.multiplayer_peer = _peer
	game_port = port
	_room_transition_started = false
	_start_announcing()
	network_status_changed.emit("Sala creada. Esperando rival en LAN... Puerto UDP %d." % port)
	return OK


func join_room(address: String, port: int = PORT) -> Error:
	var host: String = address.strip_edges()
	if host.is_empty():
		network_status_changed.emit("Escribe la dirección IP del anfitrión.")
		return ERR_INVALID_PARAMETER
	if not _is_valid_port(port):
		network_status_changed.emit("El puerto debe estar entre 1024 y 65535.")
		return ERR_INVALID_PARAMETER
	if _peer != null:
		disconnect_from_game()
	stop_discovery()
	_peer = ENetMultiplayerPeer.new()
	var result: Error = _peer.create_client(host, port)
	if result != OK:
		_peer = null
		start_discovery()
		network_status_changed.emit("No se pudo iniciar la conexión (%s)." % error_string(result))
		return result
	multiplayer.multiplayer_peer = _peer
	game_port = port
	network_status_changed.emit("Conectando con %s:%d..." % [host, port])
	return OK


func host_game(port: int = PORT) -> Error:
	return create_room(port)


func join_game(address: String, port: int = PORT) -> Error:
	return join_room(address, port)


func start_discovery() -> Error:
	if _discovery_peer != null:
		return OK
	var receiver: PacketPeerUDP = PacketPeerUDP.new()
	var result: Error = receiver.bind(DISCOVERY_PORT, "*")
	if result != OK:
		network_status_changed.emit(
			"No se pudo escuchar descubrimiento UDP en el puerto %d (%s)." %
			[DISCOVERY_PORT, error_string(result)]
		)
		return result
	receiver.set_broadcast_enabled(true)
	_discovery_peer = receiver
	return OK


func stop_discovery() -> void:
	if _discovery_peer != null:
		_discovery_peer.close()
		_discovery_peer = null


func get_discovered_rooms() -> Array[Dictionary]:
	var room_keys: Array = _discovered_rooms.keys()
	room_keys.sort()
	var rooms: Array[Dictionary] = []
	for key: String in room_keys:
		rooms.append(_discovered_rooms[key])
	return rooms


func _is_valid_port(port: int) -> bool:
	return port >= 1024 and port <= 65535


func _start_announcing() -> void:
	if _peer == null or not multiplayer.is_server() or not multiplayer.get_peers().is_empty():
		return
	if match_phase != MatchPhase.LOBBY:
		return
	_stop_announcing()
	_announcer = PacketPeerUDP.new()
	_announcer.set_broadcast_enabled(true)
	var result: Error = _announcer.set_dest_address("255.255.255.255", DISCOVERY_PORT)
	if result != OK:
		_announcer.close()
		_announcer = null
		network_status_changed.emit("No se pudo configurar la difusión LAN (%s)." % error_string(result))
		return
	_announce_room()
	_announcement_timer.start()


func _stop_announcing() -> void:
	_announcement_timer.stop()
	if _announcer != null:
		_announcer.close()
		_announcer = null


func _announce_room() -> void:
	if _announcer == null or _peer == null or not multiplayer.is_server():
		return
	if match_phase != MatchPhase.LOBBY or not multiplayer.get_peers().is_empty():
		_stop_announcing()
		return
	var host_name: String = OS.get_environment("COMPUTERNAME").strip_edges()
	if host_name.is_empty():
		host_name = "Cenepa Host"
	var announcement: Dictionary = {
		"magic": DISCOVERY_MAGIC,
		"name": host_name,
		"port": game_port,
		"players": 1,
		"max_players": 2
	}
	var result: Error = _announcer.put_packet(JSON.stringify(announcement).to_utf8_buffer())
	if result != OK:
		network_status_changed.emit("No se pudo anunciar la sala por UDP (%s)." % error_string(result))
		_stop_announcing()


func _poll_room_announcements() -> void:
	var rooms_changed: bool = false
	if _discovery_peer != null:
		var packets_read: int = 0
		while _discovery_peer.get_available_packet_count() > 0 and packets_read < 64:
			packets_read += 1
			var packet: PackedByteArray = _discovery_peer.get_packet()
			if _discovery_peer.get_packet_error() != OK:
				continue
			var parsed: Variant = JSON.parse_string(packet.get_string_from_utf8())
			if not parsed is Dictionary:
				continue
			var data: Dictionary = parsed
			if data.get("magic", "") != DISCOVERY_MAGIC:
				continue
			var advertised_port: int = int(data.get("port", 0))
			if not _is_valid_port(advertised_port):
				continue
			var address: String = _discovery_peer.get_packet_ip()
			if address.is_empty():
				continue
			var room_key: String = "%s:%d" % [address, advertised_port]
			var now_msec: int = Time.get_ticks_msec()
			var room: Dictionary = {
				"ip": address,
				"port": advertised_port,
				"name": str(data.get("name", "Cenepa Host")),
				"players": clampi(int(data.get("players", 1)), 1, MAX_CLIENTS),
				"max_players": MAX_CLIENTS,
				"last_seen_msec": now_msec
			}
			if not _discovered_rooms.has(room_key):
				rooms_changed = true
			else:
				var previous: Dictionary = _discovered_rooms[room_key]
				if previous.get("name", "") != room.name or previous.get("players", 0) != room.players:
					rooms_changed = true
			_discovered_rooms[room_key] = room
	var now: int = Time.get_ticks_msec()
	for room_key: String in _discovered_rooms.keys():
		var room: Dictionary = _discovered_rooms[room_key]
		if now - int(room.get("last_seen_msec", 0)) > ROOM_EXPIRY_MS:
			_discovered_rooms.erase(room_key)
			rooms_changed = true
	if rooms_changed:
		rooms_updated.emit(get_discovered_rooms())


func has_active_session() -> bool:
	return _peer != null


func is_waiting_for_opponent() -> bool:
	return (
		_peer != null
		and multiplayer.is_server()
		and multiplayer.get_peers().is_empty()
		and match_phase == MatchPhase.LOBBY
	)


func disconnect_from_game() -> void:
	_stop_announcing()
	if _peer != null:
		_peer.close()
		_peer = null
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	_round_ammunition.clear()
	_last_launch_msec.clear()
	_room_transition_started = false
	_set_phase_local(MatchPhase.LOBBY)
	start_discovery()
	network_status_changed.emit("Desconectado.")


func start_match() -> void:
	if not multiplayer.is_server():
		network_status_changed.emit("Solo el anfitrión puede iniciar la misión.")
		return
	if match_phase != MatchPhase.LOBBY:
		network_status_changed.emit("La misión ya está en curso.")
		return
	if multiplayer.get_peers().size() != 1:
		network_status_changed.emit("Se necesita exactamente un piloto conectado.")
		return
	_round_ammunition.clear()
	_last_launch_msec.clear()
	_set_phase.rpc(MatchPhase.BRIEFING)
	_advance_to_countdown()


func _advance_to_countdown() -> void:
	await get_tree().create_timer(0.5).timeout
	if multiplayer.is_server() and match_phase == MatchPhase.BRIEFING:
		_set_phase.rpc(MatchPhase.COUNTDOWN)


func mark_combat_started() -> void:
	if multiplayer.is_server() and match_phase == MatchPhase.COUNTDOWN:
		_set_phase.rpc(MatchPhase.COMBAT)


func finish_draw() -> void:
	if multiplayer.is_server() and match_phase == MatchPhase.COMBAT:
		_finish_match.rpc(0, 0)


func request_return_to_lobby() -> void:
	if match_phase != MatchPhase.GAMEOVER:
		return
	if multiplayer.is_server():
		_set_phase.rpc(MatchPhase.LOBBY)
	else:
		_request_return_to_lobby.rpc_id(1)


@rpc("any_peer", "call_remote", "reliable")
func _request_return_to_lobby() -> void:
	if multiplayer.is_server() and match_phase == MatchPhase.GAMEOVER and multiplayer.get_remote_sender_id() != 0:
		_set_phase.rpc(MatchPhase.LOBBY)


func request_projectile(kind: int, owner_peer_id: int, target_peer_id: int) -> void:
	if kind < ProjectileKind.MISSILE or kind > ProjectileKind.FLARE:
		return
	if multiplayer.is_server():
		_try_spawn_projectile(kind, owner_peer_id, target_peer_id, 1)
	else:
		_request_projectile.rpc_id(1, kind, owner_peer_id, target_peer_id)


@rpc("any_peer", "call_remote", "reliable")
func _request_projectile(kind: int, owner_peer_id: int, target_peer_id: int) -> void:
	if not multiplayer.is_server():
		return
	_try_spawn_projectile(kind, owner_peer_id, target_peer_id, multiplayer.get_remote_sender_id())


func _try_spawn_projectile(kind: int, owner_peer_id: int, target_peer_id: int, sender_id: int) -> void:
	if match_phase != MatchPhase.COMBAT or owner_peer_id != sender_id:
		return
	if target_peer_id == owner_peer_id:
		return
	var aircraft: AirplaneBase = _find_aircraft(owner_peer_id)
	if aircraft == null or aircraft.is_destroyed:
		return
	if kind == ProjectileKind.MISSILE:
		if aircraft.missiles_remaining <= 0 or aircraft.locked_target_peer_id != target_peer_id:
			return
	else:
		if aircraft.flares_remaining <= 0:
			return
	var now_msec: int = Time.get_ticks_msec()
	var last_key: String = "%d:%d" % [owner_peer_id, kind]
	var cooldown_msec: int = 700 if kind == ProjectileKind.MISSILE else 400
	if _last_launch_msec.has(last_key) and now_msec - int(_last_launch_msec[last_key]) < cooldown_msec:
		return
	_last_launch_msec[last_key] = now_msec
	_round_ammunition[owner_peer_id] = _round_ammunition.get(owner_peer_id, {"missiles": 4, "flares": 2})
	var ammunition: Dictionary = _round_ammunition[owner_peer_id]
	if kind == ProjectileKind.MISSILE:
		if int(ammunition.missiles) <= 0:
			return
		ammunition.missiles = int(ammunition.missiles) - 1
	else:
		if int(ammunition.flares) <= 0:
			return
		ammunition.flares = int(ammunition.flares) - 1
	_round_ammunition[owner_peer_id] = ammunition
	projectile_spawn_requested.emit({
		"kind": kind,
		"owner_peer_id": owner_peer_id,
		"target_peer_id": target_peer_id,
		"airframe_id": aircraft.airframe_id,
		"spawn_position": aircraft.global_position,
		"heading": aircraft.rotation,
		"initial_velocity": aircraft.velocity
	})


func confirm_kill(defeated_peer_id: int) -> void:
	if not multiplayer.is_server() or match_phase != MatchPhase.COMBAT:
		return
	var players: Array[int] = get_match_peer_ids()
	var winner_peer_id: int = 0
	for peer_id: int in players:
		if peer_id != defeated_peer_id:
			winner_peer_id = peer_id
			break
	if winner_peer_id != 0:
		_finish_match.rpc(winner_peer_id, defeated_peer_id)


func get_match_peer_ids() -> Array[int]:
	var peers: Array[int] = [1]
	if multiplayer.has_multiplayer_peer():
		for peer_id: int in multiplayer.get_peers():
			if not peers.has(peer_id):
				peers.append(peer_id)
		var local_peer_id: int = multiplayer.get_unique_id()
		if local_peer_id > 0 and not peers.has(local_peer_id):
			peers.append(local_peer_id)
	peers.sort()
	return peers


func _find_aircraft(peer_id: int) -> AirplaneBase:
	for node: Node in get_tree().get_nodes_in_group("aircraft"):
		var aircraft: AirplaneBase = node as AirplaneBase
		if aircraft != null and aircraft.owner_peer_id == peer_id:
			return aircraft
	return null


func _on_peer_connected(peer_id: int) -> void:
	if not multiplayer.is_server():
		return
	if multiplayer.get_peers().size() > 1:
		multiplayer.multiplayer_peer.disconnect_peer(peer_id, true)
		network_status_changed.emit("Sala llena: solo se permite una partida 1v1.")
		return
	_stop_announcing()
	network_status_changed.emit("Piloto %d conectado. Preparando briefing..." % peer_id)
	if match_phase == MatchPhase.LOBBY and multiplayer.get_peers().size() == 1 and not _room_transition_started:
		call_deferred("_begin_room_transition")


func _begin_room_transition() -> void:
	if not multiplayer.is_server() or match_phase != MatchPhase.LOBBY:
		return
	if multiplayer.get_peers().size() != 1 or _room_transition_started:
		return
	_room_transition_started = true
	_load_briefing.rpc()


@rpc("authority", "call_local", "reliable")
func _load_briefing() -> void:
	if match_phase != MatchPhase.LOBBY:
		return
	_set_phase_local(MatchPhase.BRIEFING)
	var result: Error = get_tree().change_scene_to_file(BRIEFING_SCENE)
	if result != OK:
		_room_transition_started = false
		network_status_changed.emit("No se pudo cargar el briefing (%s)." % error_string(result))
		push_error("No se pudo cambiar a BriefingScreen.tscn: %s" % error_string(result))
		return
	if multiplayer.is_server():
		_advance_to_countdown()


func _on_peer_disconnected(peer_id: int) -> void:
	network_status_changed.emit("Piloto %d se desconectó." % peer_id)
	if multiplayer.is_server() and match_phase == MatchPhase.COMBAT:
		var peers: Array[int] = get_match_peer_ids()
		var winner: int = peers[0] if not peers.is_empty() else 0
		_finish_match.rpc(winner, peer_id)
	elif multiplayer.is_server():
		_room_transition_started = false
		if match_phase == MatchPhase.LOBBY:
			_start_announcing()
		else:
			_set_phase_local(MatchPhase.LOBBY)


func _on_connected_to_server() -> void:
	stop_discovery()
	network_status_changed.emit("Conectado al anfitrión. Esperando el inicio de misión.")


func _on_connection_failed() -> void:
	if _peer != null:
		_peer.close()
		_peer = null
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	start_discovery()
	network_status_changed.emit("Conexión fallida. Comprueba la IP y el firewall LAN.")


func _on_server_disconnected() -> void:
	if _peer != null:
		_peer.close()
		_peer = null
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	network_status_changed.emit("El anfitrión cerró la partida.")
	_set_phase_local(MatchPhase.LOBBY)
	start_discovery()


func _set_phase_local(phase: int) -> void:
	if match_phase == phase:
		return
	match_phase = phase
	if phase == MatchPhase.LOBBY:
		_room_transition_started = false
		_start_announcing()
	match_phase_changed.emit(phase)


@rpc("authority", "call_local", "reliable")
func _set_phase(phase: int) -> void:
	_set_phase_local(phase)


@rpc("authority", "call_local", "reliable")
func _finish_match(winner_peer_id: int, defeated_peer_id: int) -> void:
	if match_phase == MatchPhase.GAMEOVER:
		return
	_set_phase_local(MatchPhase.GAMEOVER)
	match_finished.emit(winner_peer_id, defeated_peer_id)


	

