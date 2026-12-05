extends Control
class_name BriefingScreen

const WORLD_SCENE: String = "res://scenes/World.tscn"
const LOBBY_SCENE: String = "res://scenes/LANLobby.tscn"

var _role_label: Label
var _countdown_label: Label
var _countdown_timer: Timer
var _countdown_value: int = 3
var _fox_two_shown: bool = false


func _ready() -> void:
	_build_interface()
	NetworkManager.match_phase_changed.connect(_on_match_phase_changed)
	_countdown_timer = Timer.new()
	_countdown_timer.one_shot = true
	_countdown_timer.wait_time = 1.0
	_countdown_timer.timeout.connect(_on_countdown_timeout)
	add_child(_countdown_timer)
	_on_match_phase_changed(NetworkManager.match_phase)


func _build_interface() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	var background: ColorRect = ColorRect.new()
	background.color = Color("#07131a")
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)

	var briefing_art: TextureRect = TextureRect.new()
	briefing_art.texture = load("res://brifing.png") as Texture2D
	briefing_art.position = Vector2(365.0, 30.0)
	briefing_art.size = Vector2(250.0, 250.0)
	briefing_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	briefing_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	briefing_art.modulate = Color(1.0, 1.0, 1.0, 0.28)
	add_child(briefing_art)

	var panel: ColorRect = ColorRect.new()
	panel.position = Vector2(18.0, 18.0)
	panel.size = Vector2(604.0, 324.0)
	panel.color = Color(0.012, 0.035, 0.045, 0.88)
	add_child(panel)

	var title: Label = _make_label("CENEPA DOGFIGHT", Vector2(34.0, 28.0), 28, Color("#c8f2d2"))
	add_child(title)
	var subtitle: Label = _make_label("BRIEFING TACTICO  /  ARENA LAN 1v1", Vector2(36.0, 62.0), 11, Color("#71c9aa"))
	add_child(subtitle)

	_role_label = _make_label("", Vector2(36.0, 102.0), 16, Color("#f6d77c"))
	add_child(_role_label)

	var mission: Label = _make_label(
		"OBJETIVO: DERRIBAR CAZA ENEMIGO\nARMAMENTO: 4x MISILES IR  |  2x BENGALAS\nDURACION: 3 MINUTOS  |  1 DERRIBO = VICTORIA",
		Vector2(36.0, 145.0),
		12,
		Color("#d0dfc2")
	)
	mission.add_theme_color_override("font_shadow_color", Color.BLACK)
	mission.add_theme_constant_override("shadow_offset_x", 1)
	mission.add_theme_constant_override("shadow_offset_y", 1)
	add_child(mission)

	_countdown_label = _make_label("", Vector2(365.0, 265.0), 30, Color("#f6d77c"))
	_countdown_label.size = Vector2(240.0, 54.0)
	_countdown_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_countdown_label)

	var status: Label = _make_label(
		"ESPERA LA AUTORIZACION DE DESPEGUE",
		Vector2(36.0, 302.0),
		10,
		Color("#8ab9aa")
	)
	status.size = Vector2(570.0, 24.0)
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(status)


func _make_label(text: String, at: Vector2, font_size: int, color: Color) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.position = at
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


func _on_match_phase_changed(phase: int) -> void:
	if phase == NetworkManager.MatchPhase.BRIEFING:
		_role_label.text = "ROL: PILOTO ROJO" if multiplayer.is_server() else "ROL: CH-EAGLE"
	elif phase == NetworkManager.MatchPhase.COUNTDOWN:
		_role_label.text = "ROL: PILOTO ROJO" if multiplayer.is_server() else "ROL: CH-EAGLE"
		_countdown_value = 3
		_fox_two_shown = false
		_countdown_label.text = "3"
		_countdown_timer.start()
	elif phase == NetworkManager.MatchPhase.COMBAT:
		_countdown_timer.stop()
		var result: Error = get_tree().change_scene_to_file(WORLD_SCENE)
		if result != OK:
			push_error("No se pudo cargar World.tscn: %s" % error_string(result))
	elif phase == NetworkManager.MatchPhase.LOBBY:
		_countdown_timer.stop()
		var result: Error = get_tree().change_scene_to_file(LOBBY_SCENE)
		if result != OK:
			push_error("No se pudo cargar LANLobby.tscn: %s" % error_string(result))


func _on_countdown_timeout() -> void:
	if _fox_two_shown:
		_countdown_timer.stop()
		NetworkManager.mark_combat_started()
		return

	_countdown_value -= 1
	if _countdown_value > 0:
		_countdown_label.text = str(_countdown_value)
		_countdown_timer.start()
		return

	_fox_two_shown = true
	_countdown_label.text = "FOX TWO!"
	_countdown_timer.start()
