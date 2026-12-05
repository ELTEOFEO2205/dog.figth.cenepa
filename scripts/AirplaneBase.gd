extends CharacterBody2D
class_name AirplaneBase

signal ammunition_changed(missiles: int, flares: int)
signal weapon_changed(weapon_name: String)
signal lock_progress_changed(progress: float, state_name: String)
signal rwr_alert_changed(active: bool)
signal aircraft_destroyed(peer_id: int)

enum LockState {
	IDLE,
	SEARCHING,
	LOCKING,
	LOCKED,
	LOST
}

const MISSILE_SCENE: PackedScene = preload("res://scenes/Missile.tscn")
const FLARE_SCENE: PackedScene = preload("res://scenes/Flare.tscn")
const LOCK_TIME: float = 1.2
const LOCK_CONE_DOT: float = 0.819152
const LOCK_RANGE: float = 520.0

@export var owner_peer_id: int = 1
@export var call_sign: String = "PILOTO"

var turn_speed: float:
	get:
		return _turn_speed
var max_speed: float:
	get:
		return _max_speed
var missiles_remaining: int:
	get:
		return _missiles_remaining
var flares_remaining: int:
	get:
		return _flares_remaining
var locked_target_peer_id: int:
	get:
		return _locked_target_peer_id
var is_destroyed: bool:
	get:
		return _is_destroyed
var airframe_id: int:
	get:
		return _airframe_id

var _turn_speed: float = 3.8
var _max_speed: float = 320.0
var _acceleration: float = 180.0
var _airframe_id: int = 0
var _sprite_path: String = "res://mirage.jpeg"
var _missiles_remaining: int = 4
var _flares_remaining: int = 2
var _health: int = 1
var _is_destroyed: bool = false
var _lock_state: int = LockState.IDLE
var _lock_progress: float = 0.0
var _locked_target_peer_id: int = 0
var _lock_signal_clock: float = 0.0
var _rwr_active: bool = false
var _previous_turn_axis: float = 0.0
var _local_launch_clock: float = 0.0
var _previous_tab_pressed: bool = false
var _sprite: Sprite2D


func configure_airframe(model_id: int, model_turn_speed: float, model_max_speed: float, model_acceleration: float, sprite_path: String) -> void:
	_airframe_id = model_id
	_turn_speed = model_turn_speed
	_max_speed = model_max_speed
	_acceleration = model_acceleration
	_sprite_path = sprite_path


func _ready() -> void:
	add_to_group("aircraft")
	collision_layer = 1
	collision_mask = 0
	_build_collision_shape()
	_build_sprite()
	_add_synchronizer()
	velocity = Vector2.UP.rotated(rotation) * _max_speed * 0.62
	_emit_ammunition()
	weapon_changed.emit("IR MISSILE")
	lock_progress_changed.emit(0.0, "IDLE")
	set_physics_process(true)


func _physics_process(delta: float) -> void:
	if _is_destroyed:
		return
	_local_launch_clock = maxf(0.0, _local_launch_clock - delta)
	if is_multiplayer_authority():
		_update_flight(delta)
		_update_lock_on(delta)
		_update_combat_input()
		_wrap_to_screen()
	_update_bank_visual(delta)
	_update_rwr_state()


func _update_flight(delta: float) -> void:
	var turn_right: bool = Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT)
	var turn_left: bool = Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT)
	var turn_axis: float = (1.0 if turn_right else 0.0) - (1.0 if turn_left else 0.0)
	rotation = wrapf(rotation + turn_axis * _turn_speed * delta, -PI, PI)
	var throttle_up: bool = Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP)
	var throttle_down: bool = Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN)
	var throttle: float = (1.0 if throttle_up else 0.0) - (1.0 if throttle_down else 0.0)
	var current_speed: float = velocity.length()
	current_speed = clampf(current_speed + throttle * _acceleration * delta, _max_speed * 0.35, _max_speed)
	velocity = Vector2.UP.rotated(rotation) * current_speed
	global_position += velocity * delta
	_previous_turn_axis = turn_axis


func _update_lock_on(delta: float) -> void:
	var target: AirplaneBase = _find_opponent()
	if target == null or target.is_destroyed:
		_set_lock_state(LockState.IDLE)
		_locked_target_peer_id = 0
		_lock_progress = 0.0
		_emit_lock_progress(delta)
		return
	var offset: Vector2 = target.global_position - global_position
	var in_range: bool = offset.length_squared() <= LOCK_RANGE * LOCK_RANGE
	var forward: Vector2 = Vector2.UP.rotated(rotation)
	var in_cone: bool = in_range and offset.length_squared() > 0.001 and forward.dot(offset.normalized()) >= LOCK_CONE_DOT
	if not in_range:
		_set_lock_state(LockState.LOST if _lock_state == LockState.LOCKED or _lock_state == LockState.LOCKING else LockState.SEARCHING)
		_locked_target_peer_id = 0
		_lock_progress = 0.0
	elif in_cone:
		_locked_target_peer_id = target.owner_peer_id
		if _lock_state != LockState.LOCKING and _lock_state != LockState.LOCKED:
			_lock_progress = 0.0
			_set_lock_state(LockState.LOCKING)
		if _lock_state == LockState.LOCKING:
			_lock_progress = minf(1.0, _lock_progress + delta / LOCK_TIME)
			if _lock_progress >= 1.0:
				_set_lock_state(LockState.LOCKED)
	else:
		_locked_target_peer_id = 0
		_lock_progress = 0.0
		_set_lock_state(LockState.LOST if _lock_state == LockState.LOCKED or _lock_state == LockState.LOCKING else LockState.SEARCHING)
	_emit_lock_progress(delta)


func _set_lock_state(next_state: int) -> void:
	if _lock_state == next_state:
		return
	_lock_state = next_state
	_lock_signal_clock = 0.0
	lock_progress_changed.emit(_lock_progress, LockState.keys()[_lock_state])


func _emit_lock_progress(delta: float) -> void:
	_lock_signal_clock += delta
	if _lock_signal_clock >= 0.1:
		_lock_signal_clock = 0.0
		lock_progress_changed.emit(_lock_progress, LockState.keys()[_lock_state])


func _update_rwr_state() -> void:
	var active: bool = false
	for node: Node in get_tree().get_nodes_in_group("aircraft"):
		var enemy: AirplaneBase = node as AirplaneBase
		if enemy != null and enemy != self and enemy._locked_target_peer_id == owner_peer_id and enemy._lock_state >= LockState.LOCKING:
			active = true
			break
	if active != _rwr_active:
		_rwr_active = active
		rwr_alert_changed.emit(active)


func _update_combat_input() -> void:
	if not Input.is_key_pressed(KEY_SPACE) or _local_launch_clock > 0.0:
		if Input.is_key_pressed(KEY_F) and _local_launch_clock <= 0.0:
			_launch_flare()
		return
	if _lock_state == LockState.LOCKED and _missiles_remaining > 0:
		_local_launch_clock = 0.7
		NetworkManager.request_projectile(NetworkManager.ProjectileKind.MISSILE, owner_peer_id, _locked_target_peer_id)


func _launch_flare() -> void:
	if _flares_remaining <= 0:
		return
	_local_launch_clock = 0.4
	NetworkManager.request_projectile(NetworkManager.ProjectileKind.FLARE, owner_peer_id, 0)


func create_missile() -> Missile:
	var missile: Missile = MISSILE_SCENE.instantiate() as Missile
	missile.configure_profile(5.2, 570.0, 7.5)
	return missile


func create_flare() -> Flare:
	var flare: Flare = FLARE_SCENE.instantiate() as Flare
	flare.configure_profile(1.8, 1.0)
	return flare


func apply_projectile_consumption(kind: int) -> void:
	if kind == NetworkManager.ProjectileKind.MISSILE:
		_missiles_remaining = maxi(0, _missiles_remaining - 1)
		weapon_changed.emit("IR MISSILE")
	else:
		_flares_remaining = maxi(0, _flares_remaining - 1)
		weapon_changed.emit("FLARE")
	_emit_ammunition()


func destroy_aircraft() -> void:
	if _is_destroyed:
		return
	_is_destroyed = true
	_health = 0
	velocity = Vector2.ZERO
	aircraft_destroyed.emit(owner_peer_id)
	queue_free()


func _find_opponent() -> AirplaneBase:
	for node: Node in get_tree().get_nodes_in_group("aircraft"):
		var aircraft: AirplaneBase = node as AirplaneBase
		if aircraft != null and aircraft != self and not aircraft.is_destroyed:
			return aircraft
	return null


func _wrap_to_screen() -> void:
	var viewport_size: Vector2 = get_viewport_rect().size
	if global_position.x < -24.0:
		global_position.x = viewport_size.x + 24.0
	elif global_position.x > viewport_size.x + 24.0:
		global_position.x = -24.0
	if global_position.y < -24.0:
		global_position.y = viewport_size.y + 24.0
	elif global_position.y > viewport_size.y + 24.0:
		global_position.y = -24.0


func _update_bank_visual(delta: float) -> void:
	if _sprite == null:
		return
	var target_scale_x: float = 1.0 - absf(_previous_turn_axis) * 0.2
	_sprite.scale.x = lerpf(_sprite.scale.x, target_scale_x, minf(1.0, delta * 8.0))
	var atlas: AtlasTexture = _sprite.texture as AtlasTexture
	if atlas == null:
		return
	var column: int = 0
	if absf(_previous_turn_axis) > 0.0:
		column = 2 if _previous_turn_axis > 0.0 else 3
	atlas.region = Rect2(column * 270.0 + 5.0, 365.0, 260.0, 350.0)


func _build_sprite() -> void:
	_sprite = Sprite2D.new()
	_sprite.name = "AircraftSprite"
	_sprite.centered = true
	_sprite.scale = Vector2(0.12, 0.12)
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var atlas: AtlasTexture = AtlasTexture.new()
	atlas.atlas = load(_sprite_path) as Texture2D
	atlas.region = Rect2(5.0, 365.0, 260.0, 350.0)
	_sprite.texture = atlas
	var transparency_shader: Shader = Shader.new()
	transparency_shader.code = "shader_type canvas_item;\nvoid fragment() {\n\tvec4 texel = texture(TEXTURE, UV);\n\tif (texel.r < 0.035 && texel.g < 0.035 && texel.b < 0.035) {\n\t\tdiscard;\n\t}\n\tCOLOR = texel;\n}\n"
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = transparency_shader
	_sprite.material = material
	add_child(_sprite)


func _build_collision_shape() -> void:
	if get_node_or_null("CollisionShape2D") != null:
		return
	var collision: CollisionShape2D = CollisionShape2D.new()
	var circle: CircleShape2D = CircleShape2D.new()
	circle.radius = 11.0
	collision.shape = circle
	add_child(collision)


func _add_synchronizer() -> void:
	var synchronizer: MultiplayerSynchronizer = MultiplayerSynchronizer.new()
	synchronizer.name = "StateSynchronizer"
	synchronizer.root_path = NodePath("..")
	synchronizer.set_multiplayer_authority(owner_peer_id)
	var config: SceneReplicationConfig = SceneReplicationConfig.new()
	for property_path: String in [
		".:position",
		".:rotation",
		".:velocity",
		".:_missiles_remaining",
		".:_flares_remaining",
		".:_lock_progress",
		".:_lock_state",
		".:_locked_target_peer_id",
		".:_previous_turn_axis",
		".:_is_destroyed"
	]:
		config.add_property(NodePath(property_path))
	synchronizer.replication_config = config
	add_child(synchronizer)


func _emit_ammunition() -> void:
	ammunition_changed.emit(_missiles_remaining, _flares_remaining)
