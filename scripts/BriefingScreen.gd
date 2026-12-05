extends Control
class_name BriefingScreen

const WORLD_SCENE: String = "res://scenes/World.tscn"

var _status_label: Label
var _countdown_label: Label
var _start_button: Button
var _host_button: Button
var _join_button: Button
var _address_input: LineEdit
var _countdown_timer: Timer
var _countdown_value: int = 3
var _fox_timer: Timer


func _ready() -> void:
	_build_interface()
	NetworkManager.network_status_changed.connect(_on_network_status_changed)
	NetworkManager.match_phase_changed.connect(_on_match_phase_changed)
	NetworkManager.match_finished.connect(_on_match_finished)
	_countdown_timer = Timer.new()
	_countdown_timer.one_shot = true
	_countdown_timer.wait_time = 1.0
	_countdown_timer.timeout.connect(_on_countdown_timeout)
	add_child(_countdown_timer)
	_fox_timer = Timer.new()
	_fox_timer.one_shot = true
	_fox_timer.wait_time = 0.9
	_fox_timer.timeout.connect(_on_fox_timeout)
	add_child(_fox_timer)
	_sync_controls()


func _build_interface() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var background: ColorRect = ColorRect.new()
	background.color = Color("#07131a")
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	var background_art: TextureRect = TextureRect.new()
	background_art.texture = load("res://brifing.png") as Texture2D
	background_art.position = Vector2(365.0, 30.0)
	background_art.size = Vector2(250.0, 250.0)
	background_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	background_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	background_art.modulate = Color(1.0, 1.0, 1.0, 0.28)
	add_child(background_art)
	var panel: ColorRect = ColorRect.new()
	panel.position = Vector2(18.0, 18.0)
	panel.size = Vector2(604.0, 324.0)
	panel.color = Color(0.012, 0.035, 0.045, 0.88)
	add_child(panel)
	var title: Label = _label("CENEPA DOGFIGHT", Vector2(34.0, 28.0), 28, Color("#c8f2d2"))
	add_child(title)
	var subtitle: Label = _label("BRIEFING TACTICO  /  ARENA LAN 1v1", Vector2(36.0, 62.0), 11, Color("#71c9aa"))
	add_child(subtitle)
	var mission: Label = _label("PILOTO ROJO  vs  CH-EAGLE\nOBJETIVO: DERRIBAR CAZA ENEMIGO\nARMAMENTO: 4x MISILES IR  |  2x BENGALAS\nDURACION: 3 MINUTOS  |  1 DERRIBO = VICTORIA", Vector2(36.0, 106.0), 12, Color("#d0dfc2"))
	mission.add_theme_color_override("font_shadow_color", Color.BLACK)
	mission.add_theme_constant_override("shadow_offset_x", 1)
	mission.add_theme_constant_override("shadow_offset_y", 1)
	add_child(mission)
	_address_input = LineEdit.new()
	_address_input.position = Vector2(36.0, 210.0)
	_address_input.size = Vector2(185.0, 27.0)
	_address_input.text = "127.0.0.1"
	_address_input.placeholder_text = "IP del anfitrion"
	_address_input.add_theme_font_size_override("font_size", 12)
	add_child(_address_input)
	_host_button = _button("CREAR SALA", Vector2(36.0, 248.0), Vector2(130.0, 30.0))
	_host_button.pressed.connect(_on_host_pressed)
	add_child(_host_button)
	_join_button = _button("UNIRSE", Vector2(177.0, 248.0), Vector2(110.0, 30.0))
	_join_button.pressed.connect(_on_join_pressed)
	add_child(_join_button)
	_start_button = _button("INICIAR MISION", Vector2(36.0, 287.0), Vector2(251.0, 32.0))
	_start_button.pressed.connect(NetworkManager.start_match)
	add_child(_start_button)
	_status_label = _label("LAN: crea una sala o introduce la IP del anfitrion.", Vector2(36.0, 326.0), 10, Color("#8ab9aa"))
	add_child(_status_label)
	_countdown_label = _label("", Vector2(365.0, 270.0), 34, Color("#f6d77c"))
	_countdown_label.size = Vector2(240.0, 54.0)
	_countdown_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_countdown_label)
	var controls: Label = _label("W/S: ACELERAR/FRENAR   A/D: VIRAR\nESPACIO: MISIL CON FIJADO   F: BENGALA", Vector2(328.0, 295.0), 9, Color("#91b4a4"))
	controls.size = Vector2(280.0, 38.0)
	controls.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(controls)


func _label(text: String, at: Vector2, font_size: int, color: Color) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.position = at
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


func _button(text: String, at: Vector2, button_size: Vector2) -> Button:
	var button: Button = Button.new()
	button.text = text
	button.position = at
	button.size = button_size
	button.add_theme_font_size_override("font_size", 11)
	return button


func _on_host_pressed() -> void:
	NetworkManager.host_game()
	_sync_controls()


func _on_join_pressed() -> void:
	NetworkManager.join_game(_address_input.text)
	_sync_controls()


func _on_network_status_changed(message: String) -> void:
	_status_label.text = message
	_sync_controls()


func _sync_controls() -> void:
	var connection_status: int = multiplayer.multiplayer_peer.get_connection_status()
	var has_session: bool = multiplayer.has_multiplayer_peer() and connection_status != MultiplayerPeer.CONNECTION_DISCONNECTED
	var connected: bool = has_session and connection_status == MultiplayerPeer.CONNECTION_CONNECTED
	_host_button.disabled = has_session
	_join_button.disabled = has_session
	_address_input.editable = not has_session
	_start_button.visible = multiplayer.is_server()
	_start_button.disabled = not connected or multiplayer.get_peers().size() != 1


func _on_match_phase_changed(phase: int) -> void:
	if phase == NetworkManager.MatchPhase.BRIEFING:
		_countdown_label.text = "VUELO AUTORIZADO"
	elif phase == NetworkManager.MatchPhase.COUNTDOWN:
		_countdown_value = 3
		_countdown_label.text = "3"
		_countdown_timer.start()
		_start_button.disabled = true
	elif phase == NetworkManager.MatchPhase.COMBAT:
		get_tree().change_scene_to_file(WORLD_SCENE)
	elif phase == NetworkManager.MatchPhase.LOBBY:
		_countdown_timer.stop()
		_fox_timer.stop()
		_countdown_label.text = ""
		_sync_controls()
	elif phase == NetworkManager.MatchPhase.GAMEOVER:
		_countdown_timer.stop()
		_fox_timer.stop()
		_countdown_label.text = ""
		_sync_controls()


func _on_countdown_timeout() -> void:
	_countdown_value -= 1
	if _countdown_value > 0:
		_countdown_label.text = str(_countdown_value)
		_countdown_timer.start()
	else:
		_countdown_label.text = "FOX TWO!"
		_fox_timer.start()


func _on_fox_timeout() -> void:
	NetworkManager.mark_combat_started()


func _on_match_finished(winner_peer_id: int, _defeated_peer_id: int) -> void:
	_countdown_label.text = "MISION TERMINADA"
