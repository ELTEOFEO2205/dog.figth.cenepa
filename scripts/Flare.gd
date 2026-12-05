extends Area2D
class_name Flare

@export var owner_peer_id: int = 1
var heat_strength: float = 1.0
var _lifetime: float = 1.8
var _velocity: Vector2 = Vector2.ZERO
var _life_timer: Timer


func configure_profile(lifetime: float, heat: float) -> void:
	_lifetime = lifetime
	heat_strength = heat


func configure_launch(shooter_id: int, start_position: Vector2, heading: float, aircraft_velocity: Vector2) -> void:
	owner_peer_id = shooter_id
	global_position = start_position - Vector2.UP.rotated(heading) * 18.0
	_velocity = aircraft_velocity - Vector2.UP.rotated(heading) * 55.0


func _ready() -> void:
	z_index = 3
	add_to_group("Flares")
	monitoring = false
	monitorable = false
	_build_visual()
	_add_synchronizer()
	_life_timer = Timer.new()
	_life_timer.one_shot = true
	_life_timer.wait_time = _lifetime
	_life_timer.timeout.connect(queue_free)
	add_child(_life_timer)
	_life_timer.start()


func _physics_process(delta: float) -> void:
	if not multiplayer.is_server():
		return
	global_position += _velocity * delta
	_velocity = _velocity.lerp(Vector2.ZERO, minf(1.0, delta * 1.8))


func _build_visual() -> void:
	var glow: Polygon2D = Polygon2D.new()
	glow.name = "HeatGlow"
	glow.color = Color(1.0, 0.42, 0.1, 0.9)
	glow.polygon = PackedVector2Array([
		Vector2(0.0, -4.0),
		Vector2(3.0, -1.0),
		Vector2(2.0, 3.0),
		Vector2(-2.0, 3.0),
		Vector2(-3.0, -1.0)
	])
	add_child(glow)


func _add_synchronizer() -> void:
	var synchronizer: MultiplayerSynchronizer = MultiplayerSynchronizer.new()
	synchronizer.name = "StateSynchronizer"
	synchronizer.root_path = NodePath("..")
	synchronizer.set_multiplayer_authority(1)
	var config: SceneReplicationConfig = SceneReplicationConfig.new()
	config.add_property(NodePath(".:position"))
	config.add_property(NodePath(".:owner_peer_id"))
	config.add_property(NodePath(".:heat_strength"))
	synchronizer.replication_config = config
	add_child(synchronizer)
