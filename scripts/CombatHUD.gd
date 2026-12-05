extends Control
class_name CombatHUD

var _pilot_label: Label
var _lock_label: Label
var _ammo_label: Label
var _weapon_label: Label
var _rwr_label: Label
var _clock_label: Label
var _message_label: Label
var _bound_aircraft: AirplaneBase
var _rwr_active: bool = false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 100
	var cockpit_reference: TextureRect = TextureRect.new()
	cockpit_reference.texture = load("res://hud.jpeg") as Texture2D
	cockpit_reference.position = Vector2(518.0, 266.0)
	cockpit_reference.size = Vector2(110.0, 74.0)
	cockpit_reference.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	cockpit_reference.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	cockpit_reference.modulate = Color(0.35, 0.9, 0.65, 0.16)
	add_child(cockpit_reference)
	_pilot_label = _make_label("", Vector2(12.0, 8.0), 11, Color("#bdebd0"))
	_lock_label = _make_label("LOCK: SEARCHING", Vector2(12.0, 29.0), 10, Color("#91d8b6"))
	_ammo_label = _make_label("IR 4  /  FLARE 2", Vector2(12.0, 48.0), 10, Color("#c8dfb5"))
	_weapon_label = _make_label("ARM: IR MISSILE", Vector2(12.0, 66.0), 9, Color("#87c8af"))
	_clock_label = _make_label("03:00", Vector2(552.0, 9.0), 13, Color("#f4df9b"))
	_clock_label.size = Vector2(76.0, 22.0)
	_clock_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_rwr_label = _make_label("", Vector2(470.0, 32.0), 11, Color("#ff655b"))
	_rwr_label.size = Vector2(158.0, 22.0)
	_rwr_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_message_label = _make_label("", Vector2(130.0, 155.0), 24, Color("#ffe39a"))
	_message_label.size = Vector2(380.0, 42.0)
	_message_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	queue_redraw()


func bind_aircraft(aircraft: AirplaneBase) -> void:
	if _bound_aircraft != null:
		if _bound_aircraft.ammunition_changed.is_connected(_on_ammunition_changed):
			_bound_aircraft.ammunition_changed.disconnect(_on_ammunition_changed)
		if _bound_aircraft.weapon_changed.is_connected(_on_weapon_changed):
			_bound_aircraft.weapon_changed.disconnect(_on_weapon_changed)
		if _bound_aircraft.lock_progress_changed.is_connected(_on_lock_progress_changed):
			_bound_aircraft.lock_progress_changed.disconnect(_on_lock_progress_changed)
		if _bound_aircraft.rwr_alert_changed.is_connected(_on_rwr_alert_changed):
			_bound_aircraft.rwr_alert_changed.disconnect(_on_rwr_alert_changed)
	_bound_aircraft = aircraft
	if _bound_aircraft == null:
		return
	_pilot_label.text = "%s  /  %s" % [_bound_aircraft.call_sign, "MIRAGE" if _bound_aircraft.airframe_id == 0 else "SUKHOI"]
	_on_ammunition_changed(_bound_aircraft.missiles_remaining, _bound_aircraft.flares_remaining)
	_bound_aircraft.ammunition_changed.connect(_on_ammunition_changed)
	_bound_aircraft.weapon_changed.connect(_on_weapon_changed)
	_bound_aircraft.lock_progress_changed.connect(_on_lock_progress_changed)
	_bound_aircraft.rwr_alert_changed.connect(_on_rwr_alert_changed)


func set_round_time(seconds_left: int) -> void:
	var minutes: int = seconds_left / 60
	var seconds: int = seconds_left % 60
	_clock_label.text = "%02d:%02d" % [minutes, seconds]


func show_match_result(won: bool, draw: bool) -> void:
	if draw:
		_message_label.text = "TIEMPO AGOTADO  /  EMPATE"
	else:
		_message_label.text = "VICTORIA" if won else "AVION DERRIBADO"
	queue_redraw()


func _make_label(text: String, at: Vector2, font_size: int, color: Color) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.position = at
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.95))
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 1)
	add_child(label)
	return label


func _on_ammunition_changed(missiles: int, flares: int) -> void:
	_ammo_label.text = "IR %d  /  FLARE %d" % [missiles, flares]


func _on_weapon_changed(weapon_name: String) -> void:
	_weapon_label.text = "ARM: %s" % weapon_name


func _on_lock_progress_changed(progress: float, state_name: String) -> void:
	var percent: int = roundi(progress * 100.0)
	_lock_label.text = "LOCK: %s  %02d%%" % [state_name, percent]
	_lock_label.add_theme_color_override("font_color", Color("#ffdc7b") if state_name == "LOCKED" else Color("#91d8b6"))
	queue_redraw()


func _on_rwr_alert_changed(active: bool) -> void:
	_rwr_active = active
	_rwr_label.text = "RWR  /  LOCK" if active else ""
	queue_redraw()


func _draw() -> void:
	var green: Color = Color(0.27, 0.86, 0.62, 0.74)
	var dim_green: Color = Color(0.27, 0.86, 0.62, 0.25)
	draw_rect(Rect2(7.0, 5.0, 174.0, 85.0), Color(0.005, 0.018, 0.02, 0.72), true)
	draw_rect(Rect2(7.0, 5.0, 174.0, 85.0), dim_green, false, 1.0)
	draw_rect(Rect2(538.0, 5.0, 94.0, 52.0), Color(0.005, 0.018, 0.02, 0.72), true)
	draw_rect(Rect2(538.0, 5.0, 94.0, 52.0), dim_green, false, 1.0)
	var radar_center: Vector2 = Vector2(575.0, 105.0)
	draw_arc(radar_center, 29.0, 0.0, TAU, 48, dim_green, 1.0)
	draw_arc(radar_center, 15.0, 0.0, TAU, 32, dim_green, 1.0)
	draw_line(radar_center + Vector2(-32.0, 0.0), radar_center + Vector2(32.0, 0.0), dim_green, 1.0)
	draw_line(radar_center + Vector2(0.0, -32.0), radar_center + Vector2(0.0, 32.0), dim_green, 1.0)
	draw_line(radar_center, radar_center + Vector2(0.0, -25.0), green, 1.0)
	draw_circle(radar_center, 2.0, green)
	if _rwr_active:
		draw_rect(Rect2(458.0, 28.0, 174.0, 29.0), Color(0.82, 0.05, 0.05, 0.22), true)
	draw_line(Vector2(303.0, 166.0), Vector2(337.0, 166.0), green, 1.0)
	draw_line(Vector2(320.0, 149.0), Vector2(320.0, 183.0), green, 1.0)
	draw_arc(Vector2(320.0, 166.0), 18.0, 0.0, TAU, 32, dim_green, 1.0)
