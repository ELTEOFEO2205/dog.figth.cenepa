extends Area2D
class_name Missile

signal state_changed(state_name: String)

enum MissileState {
	LAUNCH,
	TRACKING,
	DIVERTED,
	EXPIRED
}

@export var owner_peer_id: int = 1
@export var target_peer_id: int = 0

var _turn_rate: float = 5.2
var _speed: float = 570.0
var _navigation_constant: float = 7.5
var _lifetime: float = 5.0
var _inherited_velocity: Vector2 = Vector2.ZERO
var _elapsed: float = 0.0
var _state: int = MissileState.LAUNCH
var _previous_line_of_sight: float = 0.0
var _has_line_of_sight: bool = false
var _visual: Line2D


func configure_profile(turn_rate: float, speed: float, navigation_constant: float) -> void:
	_turn_rate = turn_rate
	_speed = speed
	_navigation_constant = navigation_constant


func configure_launch(shooter_id: int, target_id: int, start_position: Vector2, heading: float, initial_velocity: Vector2) -> void:
	owner_peer_id = shooter_id
	target_peer_id = target_id
	global_position = start_position - Vector2.UP.rotated(heading) * 13.0
	rotation = heading
	_inherited_velocity = initial_velocity * 0.18


func _ready() -> void:
	z_index = 3
	collision_layer = 0
	collision_mask = 1
	monitoring = true
	body_entered.connect(_on_body_entered)
	_build_shape()
	_build_visual()
	_add_synchronizer()
	_set_state(MissileState.LAUNCH)


func _physics_process(delta: float) -> void:
	if not multiplayer.is_server() or _state == MissileState.EXPIRED:
		return
	_elapsed += delta
	if _elapsed >= _lifetime:
		_set_state(MissileState.EXPIRED)
		queue_free()
		return
	if _state == MissileState.LAUNCH:
		_set_state(MissileState.TRACKING)
	var target: Node2D = _find_target()
	var flare: Flare = _find_attractor()
	if flare != null:
		if _state != MissileState.DIVERTED:
			_set_state(MissileState.DIVERTED)
		target = flare
	elif _state == MissileState.DIVERTED:
		_set_state(MissileState.TRACKING)
	if target == null:
		_set_state(MissileState.EXPIRED)
		queue_free()
		return
	if _state == MissileState.DIVERTED and global_position.distance_to(target.global_position) < 10.0:
		_set_state(MissileState.EXPIRED)
		queue_free()
		return
	_apply_proportional_navigation(target, delta)
	global_position += (Vector2.UP.rotated(rotation) * _speed + _inherited_velocity) * delta
	_inherited_velocity = _inherited_velocity.lerp(Vector2.ZERO, minf(1.0, delta * 1.5))


func _apply_proportional_navigation(target: Node2D, delta: float) -> void:
	var relative_position: Vector2 = target.global_position - global_position
	if relative_position.length_squared() < 0.001:
		return
	var line_of_sight: float = relative_position.angle()
	var line_of_sight_rate: float = 0.0
	if _has_line_of_sight and delta > 0.0:
		line_of_sight_rate = wrapf(line_of_sight - _previous_line_of_sight, -PI, PI) / delta
	_previous_line_of_sight = line_of_sight
	_has_line_of_sight = true
	var commanded_rate: float = clampf(_navigation_constant * line_of_sight_rate, -_turn_rate, _turn_rate)
	rotation = wrapf(rotation + commanded_rate * delta, -PI, PI)


func _find_target() -> Node2D:
	for node: Node in get_tree().get_nodes_in_group("aircraft"):
		var aircraft: AirplaneBase = node as AirplaneBase
		if aircraft != null and aircraft.owner_peer_id == target_peer_id and not aircraft.is_destroyed:
			return aircraft
	return null


func _find_attractor() -> Flare:
	var best_flare: Flare = null
	var best_score: float = INF
	for node: Node in get_tree().get_nodes_in_group("Flares"):
		var flare: Flare = node as Flare
		if flare == null or flare.owner_peer_id == owner_peer_id or flare.heat_strength <= 0.0:
			continue
		var distance_squared: float = global_position.distance_squared_to(flare.global_position)
		if distance_squared <= 180.0 * 180.0 and distance_squared / flare.heat_strength < best_score:
			best_score = distance_squared / flare.heat_strength
			best_flare = flare
	return best_flare


func _on_body_entered(body: Node2D) -> void:
	if not multiplayer.is_server() or _state == MissileState.EXPIRED:
		return
	var aircraft: AirplaneBase = body as AirplaneBase
	if aircraft == null or aircraft.owner_peer_id != target_peer_id:
		return
	_set_state(MissileState.EXPIRED)
	NetworkManager.confirm_kill(aircraft.owner_peer_id)
	queue_free()


func _set_state(next_state: int) -> void:
	if _state == next_state:
		return
	_state = next_state
	state_changed.emit(MissileState.keys()[_state])


func _build_shape() -> void:
	var collision: CollisionShape2D = CollisionShape2D.new()
	var circle: CircleShape2D = CircleShape2D.new()
	circle.radius = 5.0
	collision.shape = circle
	add_child(collision)


func _build_visual() -> void:
	_visual = Line2D.new()
	_visual.name = "MissileTrail"
	_visual.width = 2.0
	_visual.default_color = Color(1.0, 0.55, 0.16, 0.95)
	_visual.add_point(Vector2(0.0, 7.0))
	_visual.add_point(Vector2(0.0, 1.0))
	add_child(_visual)


func _add_synchronizer() -> void:
	var synchronizer: MultiplayerSynchronizer = MultiplayerSynchronizer.new()
	synchronizer.name = "StateSynchronizer"
	synchronizer.root_path = NodePath("..")
	synchronizer.set_multiplayer_authority(1)
	var config: SceneReplicationConfig = SceneReplicationConfig.new()
	config.add_property(NodePath(".:position"))
	config.add_property(NodePath(".:rotation"))
	config.add_property(NodePath(".:owner_peer_id"))
	config.add_property(NodePath(".:target_peer_id"))
	synchronizer.replication_config = config
	add_child(synchronizer)
