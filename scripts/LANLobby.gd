extends Control
class_name LANLobby

var _status_label: Label
var _host_button: Button
var _join_button: Button
var _leave_button: Button
var _address_input: LineEdit
var _port_input: LineEdit
var _room_list: ItemList
var _empty_list_label: Label
var _host_address_is_manual: bool = false
var _game_port_is_manual: bool = false
var _updating_room_fields: bool = false


func _ready() -> void:
	_build_interface()
	NetworkManager.network_status_changed.connect(_on_network_status_changed)
	NetworkManager.match_phase_changed.connect(_on_match_phase_changed)
	NetworkManager.rooms_updated.connect(_on_rooms_updated)
	NetworkManager.start_discovery()
	_on_rooms_updated(NetworkManager.get_discovered_rooms())
	_sync_controls()


func _build_interface() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	var background: ColorRect = ColorRect.new()
	background.color = Color("#07131a")
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)

	var briefing_art: TextureRect = TextureRect.new()
	briefing_art.texture = load("res://brifing.png") as Texture2D
	briefing_art.position = Vector2(365.0, 30.0)
	briefing_art.size = Vector2(250.0, 250.0)
	briefing_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	briefing_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	briefing_art.modulate = Color(1.0, 1.0, 1.0, 0.18)
	briefing_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(briefing_art)

	var panel: ColorRect = ColorRect.new()
	panel.position = Vector2(18.0, 18.0)
	panel.size = Vector2(604.0, 324.0)
	panel.color = Color(0.012, 0.035, 0.045, 0.9)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(panel)

	add_child(_make_label("CENEPA DOGFIGHT", Vector2(34.0, 28.0), 28, Color("#c8f2d2")))
	add_child(_make_label("BRIEFING TACTICO  /  ARENA LAN 1v1", Vector2(36.0, 62.0), 11, Color("#71c9aa")))

	var mission: Label = _make_label(
		"PILOTO ROJO vs CH-EAGLE\nOBJETIVO: DERRIBAR CAZA\n4x MISILES IR  |  2x BENGALAS\n1 DERRIBO = VICTORIA",
		Vector2(36.0, 103.0),
		11,
		Color("#d0dfc2")
	)
	mission.size = Vector2(290.0, 82.0)
	mission.add_theme_color_override("font_shadow_color", Color.BLACK)
	mission.add_theme_constant_override("shadow_offset_x", 1)
	mission.add_theme_constant_override("shadow_offset_y", 1)
	add_child(mission)

	add_child(_make_label("SALAS EN LA RED LOCAL", Vector2(346.0, 94.0), 10, Color("#71c9aa")))
	_room_list = ItemList.new()
	_room_list.position = Vector2(344.0, 115.0)
	_room_list.size = Vector2(265.0, 112.0)
	_room_list.add_theme_font_size_override("font_size", 10)
	_room_list.item_selected.connect(_on_room_selected)
	_room_list.item_activated.connect(_on_room_activated)
	add_child(_room_list)

	_empty_list_label = _make_label("Buscando salas...", Vector2(353.0, 157.0), 10, Color("#8ab9aa"))
	_empty_list_label.size = Vector2(245.0, 24.0)
	_empty_list_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_empty_list_label)

	add_child(_make_label("PUERTO DE SALA", Vector2(36.0, 198.0), 9, Color("#91b4a4")))
	_port_input = LineEdit.new()
	_port_input.position = Vector2(36.0, 214.0)
	_port_input.size = Vector2(82.0, 27.0)
	_port_input.text = str(NetworkManager.PORT)
	_port_input.placeholder_text = "8910"
	_port_input.add_theme_font_size_override("font_size", 11)
	add_child(_port_input)

	_host_button = _make_button("CREAR SALA", Vector2(128.0, 212.0), Vector2(132.0, 30.0))
	_host_button.pressed.connect(_on_create_room_pressed)
	add_child(_host_button)

	add_child(_make_label("IP DEL HOST / AUTO LAN", Vector2(36.0, 247.0), 9, Color("#91b4a4")))
	_address_input = LineEdit.new()
	_address_input.position = Vector2(36.0, 263.0)
	_address_input.size = Vector2(155.0, 27.0)
	_address_input.placeholder_text = "Buscando host en LAN..."
	_address_input.add_theme_font_size_override("font_size", 11)
	_address_input.text_changed.connect(_on_host_address_changed)
	add_child(_address_input)
	_port_input.text_changed.connect(_on_game_port_changed)

	_join_button = _make_button("UNIRSE A SALA", Vector2(201.0, 261.0), Vector2(132.0, 30.0))
	_join_button.pressed.connect(_on_join_room_pressed)
	add_child(_join_button)

	_leave_button = _make_button("SALIR DE SALA", Vector2(344.0, 261.0), Vector2(132.0, 30.0))
	_leave_button.pressed.connect(NetworkManager.disconnect_from_game)
	add_child(_leave_button)

	_status_label = _make_label(
		"Elige una sala detectada o introduce manualmente IP y puerto.",
		Vector2(36.0, 303.0),
		10,
		Color("#8ab9aa")
	)
	_status_label.size = Vector2(570.0, 27.0)
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_status_label)


func _make_label(text: String, at: Vector2, font_size: int, color: Color) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.position = at
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


func _make_button(text: String, at: Vector2, button_size: Vector2) -> Button:
	var button: Button = Button.new()
	button.text = text
	button.position = at
	button.size = button_size
	button.add_theme_font_size_override("font_size", 10)
	return button


func _on_create_room_pressed() -> void:
	NetworkManager.create_room(_read_port())
	_sync_controls()


func _on_join_room_pressed() -> void:
	NetworkManager.join_room(_address_input.text, _read_port())
	_sync_controls()


func _on_room_selected(index: int) -> void:
	var metadata: Variant = _room_list.get_item_metadata(index)
	if not metadata is Dictionary:
		return
	var room: Dictionary = metadata
	_set_room_fields(
		str(room.get("ip", "")),
		int(room.get("port", NetworkManager.PORT))
	)
	_host_address_is_manual = true
	_game_port_is_manual = true


func _on_room_activated(index: int) -> void:
	_on_room_selected(index)
	_on_join_room_pressed()


func _on_rooms_updated(rooms: Array[Dictionary]) -> void:
	_room_list.clear()
	for room: Dictionary in rooms:
		var room_name: String = str(room.get("name", "Cenepa Host"))
		var address: String = str(room.get("ip", ""))
		var port: int = int(room.get("port", NetworkManager.PORT))
		var player_count: int = int(room.get("players", 1))
		var index: int = _room_list.add_item(
			"%s  |  %s:%d  (%d/2)" % [room_name, address, port, player_count]
		)
		_room_list.set_item_metadata(index, room)
	_empty_list_label.visible = rooms.is_empty()
	if rooms.is_empty():
		_empty_list_label.text = "Buscando salas..."
		if not _host_address_is_manual or not _game_port_is_manual:
			_set_room_fields(
				"" if not _host_address_is_manual else _address_input.text,
				NetworkManager.PORT if not _game_port_is_manual else _read_port()
			)
	elif not _host_address_is_manual or not _game_port_is_manual:
		var detected_room: Dictionary = rooms[0]
		_set_room_fields(
			str(detected_room.get("ip", "")) if not _host_address_is_manual else _address_input.text,
			int(detected_room.get("port", NetworkManager.PORT)) if not _game_port_is_manual else _read_port()
		)


func _set_room_fields(address: String, port: int) -> void:
	_updating_room_fields = true
	_address_input.text = address
	_port_input.text = str(port)
	_updating_room_fields = false


func _on_host_address_changed(address: String) -> void:
	if _updating_room_fields:
		return
	_host_address_is_manual = not address.strip_edges().is_empty()
	_game_port_is_manual = _host_address_is_manual


func _on_game_port_changed(port: String) -> void:
	if _updating_room_fields:
		return
	_game_port_is_manual = port.strip_edges() != str(NetworkManager.PORT)


func _on_network_status_changed(message: String) -> void:
	_status_label.text = message
	_sync_controls()


func _on_match_phase_changed(phase: int) -> void:
	if phase == NetworkManager.MatchPhase.BRIEFING:
		_status_label.text = "Rival conectado. Cargando briefing..."


func _sync_controls() -> void:
	var has_active_session: bool = NetworkManager.has_active_session()
	_host_button.disabled = has_active_session
	_join_button.disabled = has_active_session
	_leave_button.disabled = not has_active_session
	_address_input.editable = not has_active_session
	_port_input.editable = not has_active_session
	_room_list.mouse_filter = (
		Control.MOUSE_FILTER_IGNORE if has_active_session else Control.MOUSE_FILTER_STOP
	)
	if NetworkManager.is_waiting_for_opponent():
		_status_label.text = "Esperando rival en LAN... Puerto UDP %d." % NetworkManager.game_port


func _read_port() -> int:
	return int(_port_input.text.strip_edges())
