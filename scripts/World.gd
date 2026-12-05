extends Node2D
class_name DogfightWorld

const CHEETAH_SCENE: PackedScene = preload("res://scenes/Cheetah.tscn")
const SUKHOI_SCENE: PackedScene = preload("res://scenes/Sukhoi.tscn")
const ROUND_DURATION: int = 180
const ARENA_SIZE: Vector2 = Vector2(200000.0, 200000.0)
const GRID_SPACING: float = 80.0
const STAR_BLOCK_SIZE: Vector2 = Vector2(640.0, 360.0)
const CAMERA_ROTATION_RESPONSE: float = 8.0
const CAMERA_FORWARD_OFFSET: Vector2 = Vector2(0.0, -100.0)

@onready var _projectiles: Node2D = $Projectiles
@onready var _spawner: MultiplayerSpawner = $ProjectileSpawner
@onready var _camera: Camera2D = $PlayerCamera
@onready var _hud: CombatHUD = $HUD/HUDRoot
@onready var _round_timer: Timer = $RoundTimer
@onready var _tick_timer: Timer = $TickTimer

var _local_aircraft: AirplaneBase
var _remaining_seconds: int = ROUND_DURATION
var _game_over: bool = false
var _last_camera_position: Vector2 = Vector2.ZERO


func _ready() -> void:
	_spawner.spawn_path = NodePath("../Projectiles")
	_spawner.spawn_function = Callable(self, "_spawn_networked_object")
	_spawner.add_spawnable_scene("res://scenes/Missile.tscn")
	_spawner.add_spawnable_scene("res://scenes/Flare.tscn")
	NetworkManager.projectile_spawn_requested.connect(_on_projectile_spawn_requested)
	NetworkManager.match_phase_changed.connect(_on_match_phase_changed)
	NetworkManager.match_finished.connect(_on_match_finished)
	_round_timer.one_shot = true
	_round_timer.timeout.connect(_on_round_timeout)
	_tick_timer.wait_time = 1.0
	_tick_timer.timeout.connect(_on_round_tick)
	_projectiles.z_index = 2
	_camera.position_smoothing_enabled = true
	_camera.position_smoothing_speed = 8.0
	_camera.offset = CAMERA_FORWARD_OFFSET
	_camera.limit_left = 0
	_camera.limit_top = 0
	_camera.limit_right = ceili(ARENA_SIZE.x)
	_camera.limit_bottom = ceili(ARENA_SIZE.y)
	_spawn_aircraft()
	if is_instance_valid(_local_aircraft):
		_camera.global_position = _local_aircraft.global_position
		_camera.global_rotation = _local_aircraft.global_rotation
	_camera.make_current()
	_round_timer.start(ROUND_DURATION)
	_tick_timer.start()
	_hud.set_round_time(ROUND_DURATION)
	_last_camera_position = _get_camera_position()
	queue_redraw()


func _process(delta: float) -> void:
	if is_instance_valid(_local_aircraft):
		_camera.global_position = _local_aircraft.global_position
		_camera.global_rotation = lerp_angle(
			_camera.global_rotation,
			_local_aircraft.global_rotation,
			1.0 - exp(-CAMERA_ROTATION_RESPONSE * delta)
		)
	var camera_position: Vector2 = _get_camera_position()
	if camera_position.distance_squared_to(_last_camera_position) > 1.0:
		_last_camera_position = camera_position
		queue_redraw()


func _draw() -> void:
	var background: Color = Color("#07131a")
	var viewport_size: Vector2 = get_viewport_rect().size
	var view_rect: Rect2 = Rect2(_get_camera_position() - viewport_size * 0.5, viewport_size)
	var background_rect: Rect2 = view_rect.grow(GRID_SPACING)
	draw_rect(background_rect, background, true)
	var grid: Color = Color(0.16, 0.35, 0.34, 0.15)
	var first_grid_x: int = floori(background_rect.position.x / GRID_SPACING)
	var last_grid_x: int = ceili(background_rect.end.x / GRID_SPACING)
	for grid_x: int in range(first_grid_x, last_grid_x + 1):
		var x: float = grid_x * GRID_SPACING
		draw_line(Vector2(x, background_rect.position.y), Vector2(x, background_rect.end.y), grid, 1.0)
	var first_grid_y: int = floori(background_rect.position.y / GRID_SPACING)
	var last_grid_y: int = ceili(background_rect.end.y / GRID_SPACING)
	for grid_y: int in range(first_grid_y, last_grid_y + 1):
		var y: float = grid_y * GRID_SPACING
		draw_line(Vector2(background_rect.position.x, y), Vector2(background_rect.end.x, y), grid, 1.0)
	_draw_stars(background_rect)


func _draw_stars(area: Rect2) -> void:
	var first_block_x: int = floori(area.position.x / STAR_BLOCK_SIZE.x)
	var last_block_x: int = ceili(area.end.x / STAR_BLOCK_SIZE.x)
	var first_block_y: int = floori(area.position.y / STAR_BLOCK_SIZE.y)
	var last_block_y: int = ceili(area.end.y / STAR_BLOCK_SIZE.y)
	for block_x: int in range(first_block_x, last_block_x + 1):
		for block_y: int in range(first_block_y, last_block_y + 1):
			var generator: RandomNumberGenerator = RandomNumberGenerator.new()
			generator.seed = hash(Vector2i(block_x, block_y))
			for star_index: int in range(6):
				var star_position: Vector2 = Vector2(
					block_x * STAR_BLOCK_SIZE.x + generator.randf() * STAR_BLOCK_SIZE.x,
					block_y * STAR_BLOCK_SIZE.y + generator.randf() * STAR_BLOCK_SIZE.y
				)
				draw_circle(star_position, 1.0, Color(0.62, 0.79, 0.72, 0.38))


func _get_camera_position() -> Vector2:
	if is_instance_valid(_camera):
		return _camera.get_screen_center_position()
	if is_instance_valid(_local_aircraft):
		return _local_aircraft.global_position
	return ARENA_SIZE * 0.5


func _spawn_aircraft() -> void:
	var peer_ids: Array[int] = NetworkManager.get_match_peer_ids()
	if peer_ids.size() != 2:
		NetworkManager.network_status_changed.emit("La misión requiere dos pilotos; vuelve al briefing.")
		return
	peer_ids.sort()
	for index: int in range(peer_ids.size()):
		var peer_id: int = peer_ids[index]
		var scene: PackedScene = CHEETAH_SCENE if index == 0 else SUKHOI_SCENE
		var aircraft: AirplaneBase = scene.instantiate() as AirplaneBase
		aircraft.owner_peer_id = peer_id
		aircraft.set_multiplayer_authority(peer_id)
		aircraft.arena_size = ARENA_SIZE
		var arena_center: Vector2 = ARENA_SIZE * 0.5
		aircraft.position = arena_center + (Vector2(-110.0, 0.0) if index == 0 else Vector2(110.0, 0.0))
		aircraft.rotation = PI * 0.5 if index == 0 else -PI * 0.5
		add_child(aircraft)
		if peer_id == multiplayer.get_unique_id():
			_local_aircraft = aircraft
			_hud.bind_aircraft(aircraft)
		aircraft.aircraft_destroyed.connect(_on_aircraft_destroyed)


func _on_projectile_spawn_requested(data: Dictionary) -> void:
	if not multiplayer.is_server() or _game_over:
		return
	_spawner.spawn(data)


func _spawn_networked_object(data: Variant) -> Node:
	if not data is Dictionary:
		push_error("Projectile spawner received invalid spawn data.")
		return Node2D.new()
	var spawn_data: Dictionary = data
	var kind: int = int(spawn_data.get("kind", -1))
	var owner_id: int = int(spawn_data.get("owner_peer_id", 0))
	var aircraft: AirplaneBase = _find_aircraft(owner_id)
	if aircraft == null:
		push_error("Cannot spawn a projectile without its aircraft.")
		return Node2D.new()
	if kind == NetworkManager.ProjectileKind.MISSILE:
		var missile: Missile = aircraft.create_missile()
		missile.configure_launch(
			owner_id,
			int(spawn_data.get("target_peer_id", 0)),
			spawn_data.get("spawn_position", aircraft.global_position),
			float(spawn_data.get("heading", aircraft.rotation)),
			spawn_data.get("initial_velocity", aircraft.velocity)
		)
		missile.set_multiplayer_authority(1)
		aircraft.apply_projectile_consumption(kind)
		return missile
	if kind == NetworkManager.ProjectileKind.FLARE:
		var flare: Flare = aircraft.create_flare()
		flare.configure_launch(
			owner_id,
			spawn_data.get("spawn_position", aircraft.global_position),
			float(spawn_data.get("heading", aircraft.rotation)),
			spawn_data.get("initial_velocity", aircraft.velocity)
		)
		flare.set_multiplayer_authority(1)
		aircraft.apply_projectile_consumption(kind)
		return flare
	push_error("Unknown projectile kind %d." % kind)
	return Node2D.new()


func _find_aircraft(peer_id: int) -> AirplaneBase:
	for node: Node in get_tree().get_nodes_in_group("aircraft"):
		var aircraft: AirplaneBase = node as AirplaneBase
		if aircraft != null and aircraft.owner_peer_id == peer_id:
			return aircraft
	return null


func _on_match_phase_changed(phase: int) -> void:
	if phase == NetworkManager.MatchPhase.GAMEOVER:
		_round_timer.stop()
		_tick_timer.stop()
	elif phase == NetworkManager.MatchPhase.LOBBY and get_tree().current_scene == self:
		get_tree().change_scene_to_file("res://scenes/LANLobby.tscn")


func _on_round_timeout() -> void:
	if not _game_over and multiplayer.is_server():
		NetworkManager.finish_draw()


func _on_round_tick() -> void:
	if _game_over:
		return
	_remaining_seconds = maxi(0, _remaining_seconds - 1)
	_hud.set_round_time(_remaining_seconds)


func _on_match_finished(winner_peer_id: int, defeated_peer_id: int) -> void:
	if _game_over:
		return
	_game_over = true
	_round_timer.stop()
	_tick_timer.stop()
	var defeated_aircraft: AirplaneBase = _find_aircraft(defeated_peer_id)
	if defeated_aircraft != null:
		defeated_aircraft.destroy_aircraft()
	_hud.show_match_result(winner_peer_id == multiplayer.get_unique_id(), winner_peer_id == 0)
	_show_return_button()


func _on_aircraft_destroyed(_peer_id: int) -> void:
	_game_over = true


func _show_return_button() -> void:
	var button: Button = Button.new()
	button.text = "VOLVER AL MENU LAN"
	button.position = Vector2(226.0, 212.0)
	button.size = Vector2(188.0, 32.0)
	button.add_theme_font_size_override("font_size", 11)
	button.pressed.connect(NetworkManager.request_return_to_lobby)
	_hud.add_child(button)
