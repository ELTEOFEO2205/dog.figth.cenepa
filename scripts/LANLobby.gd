extends Control
class_name LANLobby

var _status_label: Label
var _host_button: Button
var _join_button: Button
var _leave_button: Button
var _address_input: LineEdit


func _ready() -> void:
	_build_interface()
	NetworkManager.network_status_changed.connect(_on_network_status_changed)
	NetworkManager.match_phase_changed.connect(_on_match_phase_changed)
	_sync_controls()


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

	var mission: Label = _make_label(
		"PILOTO ROJO  vs  CH-EAGLE\nOBJETIVO: DERRIBAR CAZA ENEMIGO\nARMAMENTO: 4x MISILES IR  |  2x BENGALAS\nDURACION: 3 MINUTOS  |  1 DERRIBO = VICTORIA",
		Vector2(36.0, 106.0),
		12,
		Color("#d0dfc2")
	)
	mission.add_theme_color_override("font_shadow_color", Color.BLACK)
	mission.add_theme_constant_override("shadow_offset_x", 1)
	mission.add_theme_constant_override("shadow_offset_y", 1)
	add_child(mission)

	_address_input = LineEdit.new()
	_address_input.position = Vector2(36.0, 210.0)
	_address_input.size = Vector2(185.0, 27.0)
	_address_input.text = "127.0.0.1"
	_address_input.placeholder_text = "IP LAN del anfitrion"
	_address_input.add_theme_font_size_override("font_size", 12)
	add_child(_address_input)

	_host_button = _make_button("CREAR SALA", Vector2(36.0, 248.0), Vector2(130.0, 30.0))
	_host_button.pressed.connect(_on_create_room_pressed)
	add_child(_host_button)

	_join_button = _make_button("UNIRSE A SALA", Vector2(177.0, 248.0), Vector2(145.0, 30.0))
	_join_button.pressed.connect(_on_join_room_pressed)
	add_child(_join_button)

	_leave_button = _make_button("SALIR DE SALA", Vector2(333.0, 248.0), Vector2(130.0, 30.0))
	_leave_button.pressed.connect(NetworkManager.disconnect_from_game)
	add_child(_leave_button)

	_status_label = _make_label(
		"LAN: crea una sala o introduce la IP del anfitrion.",
		Vector2(36.0, 292.0),
		10,
		Color("#8ab9aa")
	)
	_status_label.size = Vector2(570.0, 34.0)
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_status_label)

	var controls: Label = _make_label(
		"HOST: CREAR SALA   /   RIVAL: UNIRSE A SALA",
		Vector2(328.0, 302.0),
		9,
		Color("#91b4a4")
	)
	controls.size = Vector2(280.0, 24.0)
	controls.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(controls)


func _make_label(text: String, at: Vector2, font_size: int, color: Color) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.position = at
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


func _make_button(text: String, at: Vector2, button_size: Vector2) -> Button:
	var button: Button = Button.new()
	button.text = text
	button.position = at
	button.size = button_size
	button.add_theme_font_size_override("font_size", 11)
	return button


func _on_create_room_pressed() -> void:
	NetworkManager.create_room()
	_sync_controls()


func _on_join_room_pressed() -> void:
	NetworkManager.join_room(_address_input.text)
	_sync_controls()


func _on_network_status_changed(message: String) -> void:
	_status_label.text = message
	_sync_controls()


func _on_match_phase_changed(phase: int) -> void:
	if phase == NetworkManager.MatchPhase.BRIEFING:
		_status_label.text = "Rival conectado. Cargando briefing..."


func _sync_controls() -> void:
	var peer: MultiplayerPeer = multiplayer.multiplayer_peer
	var status: int = peer.get_connection_status()
	var has_active_session: bool = (
		multiplayer.has_multiplayer_peer()
		and status != MultiplayerPeer.CONNECTION_DISCONNECTED
	)
	_host_button.disabled = has_active_session
	_join_button.disabled = has_active_session
	_leave_button.disabled = not has_active_session
	_address_input.editable = not has_active_session

	if has_active_session and multiplayer.is_server() and multiplayer.get_peers().is_empty():
		_status_label.text = "Esperando rival en LAN... Puerto %d." % NetworkManager.PORT
