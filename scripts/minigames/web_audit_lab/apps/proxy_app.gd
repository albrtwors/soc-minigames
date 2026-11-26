extends LabAppWindow

const FASE_TUTORIAL := 0
const FASE_SQLI := 1
const FASE_XSS := 2
const FASE_PRIVESC := 3

var _host: Node
var _cfg: Dictionary = {}
var _request_edit: TextEdit
var _response: RichTextLabel
var _status: Label
var _history: ItemList
var _history_count: int = 0
var _chips: HFlowContainer
var _info_flujo: RichTextLabel
var _target: Label
var _editado: bool = false
var _ultimo_raw: String = ""

func inicializar_app(config: Dictionary, host: Node) -> void:
	_cfg = config.duplicate(true)
	_host = host
	_ultimo_raw = str(_cfg.get("peticion_inicial", ""))
	configurar_ventana("proxy — interceptor HTTP", COLOR_AMBER, Vector2(940, 580))
	_construir_interfaz()

func actualizar_estado(config: Dictionary) -> void:
	_cfg = config.duplicate(true)
	var raw_nuevo := str(_cfg.get("peticion_inicial", ""))
	if is_instance_valid(_request_edit) and not _editado and not raw_nuevo.is_empty() and raw_nuevo != _ultimo_raw:
		_request_edit.text = raw_nuevo
	_ultimo_raw = raw_nuevo
	if is_instance_valid(_target):
		_target.text = "%s%s" % [_cfg.get("host", ""), _ruta_objetivo()]
	_actualizar_info_flujo()
	_construir_chips()

func _fase() -> int:
	return int(_cfg.get("fase", 0))

func _construir_interfaz() -> void:
	var content := get_content()
	content.add_child(_construir_barra_herramientas())

	var split := HSplitContainer.new()
	split.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(split)

	split.add_child(_construir_historial())

	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 8)
	split.add_child(right)

	_chips = HFlowContainer.new()
	_chips.add_theme_constant_override("h_separation", 6)
	_chips.add_theme_constant_override("v_separation", 5)
	right.add_child(_chips)
	_construir_chips()

	right.add_child(ui_label("PETICIÓN CRUDA // editable", 10, COLOR_MUTED, true))
	_request_edit = ui_text_edit(220)
	_request_edit.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_request_edit.text = _ultimo_raw
	_request_edit.text_changed.connect(func(): _editado = true)
	right.add_child(_request_edit)

	_response = ui_rich(11, 92)
	_response.text = "[color=#6b8199]> Interceptor listo. Modifica y pulsa FORWARD.[/color]"
	right.add_child(_response)

func _construir_barra_herramientas() -> Control:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", ui_stylebox(COLOR_PANEL, COLOR_BORDER, 1, 6, 0))
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_top", 6)
	margin.add_theme_constant_override("margin_right", 8)
	margin.add_theme_constant_override("margin_bottom", 6)
	panel.add_child(margin)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	margin.add_child(row)

	row.add_child(ui_label("●", 12, COLOR_GREEN))
	_status = ui_label("INTERCEPT ON", 10, COLOR_GREEN, true)
	row.add_child(_status)

	var forward := ui_button("FORWARD", COLOR_GREEN, 30)
	forward.pressed.connect(_on_forward)
	row.add_child(forward)

	var drop := ui_button("DROP", COLOR_RED, 30)
	drop.pressed.connect(_on_drop)
	row.add_child(drop)

	var reload := ui_button("CARGAR ÚLTIMA", COLOR_CYAN, 30)
	reload.pressed.connect(_on_reload_request)
	row.add_child(reload)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)

	_target = ui_label("%s%s" % [_cfg.get("host", ""), _ruta_objetivo()], 10, COLOR_MUTED)
	row.add_child(_target)
	return panel

func _ruta_objetivo() -> String:
	match _fase():
		FASE_SQLI:
			return str(_cfg.get("endpoint_admin", "/admin.php")) if bool(_cfg.get("dump_obtenido", false)) else str(_cfg.get("endpoint_login", "/login.php"))
		FASE_XSS:
			return str(_cfg.get("endpoint_admin", "/admin.php")) if bool(_cfg.get("cookie_robada", false)) else str(_cfg.get("endpoint_perfil", "/profile.php"))
		_:
			return "/"

func _construir_historial() -> Control:
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 236
	panel.add_theme_stylebox_override("panel", ui_stylebox(COLOR_PANEL, COLOR_BORDER, 1, 6, 0))
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_right", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	panel.add_child(margin)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	margin.add_child(vb)
	vb.add_child(ui_label("HISTORIAL", 10, COLOR_MUTED, true))

	_history = ItemList.new()
	_history.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_history.add_theme_font_override("font", FONT_MAIN)
	_history.add_theme_font_size_override("font_size", 11)
	_history.add_theme_color_override("font_color", COLOR_TEXT)
	_history.add_theme_stylebox_override("panel", ui_stylebox(Color("#071017"), COLOR_BORDER, 1, 5, 5))
	_history.item_selected.connect(_on_history_selected)
	vb.add_child(_history)

	var info := ui_panel(8)
	_info_flujo = ui_rich(10)
	info.add_child(_info_flujo)
	vb.add_child(ui_panel_root(info))
	_actualizar_info_flujo()
	return panel

func _actualizar_info_flujo() -> void:
	if not is_instance_valid(_info_flujo):
		return
	match _fase():
		FASE_SQLI:
			if bool(_cfg.get("sesion_iniciada", false)):
				_info_flujo.text = "[color=#39ff88]Login evadido.[/color] Ahora modifica la query de %s con UNION SELECT y reenvía." % _cfg.get("endpoint_busqueda", "/search.php")
			else:
				_info_flujo.text = "[color=#ffb020]Paso 1.[/color] Edita username/password del POST de login y reenvía."
		FASE_XSS:
			if bool(_cfg.get("cookie_robada", false)):
				_info_flujo.text = "[color=#39ff88]Cookie capturada.[/color] Prepara GET %s con la cookie sustituida." % _cfg.get("endpoint_admin", "/admin.php")
			else:
				_info_flujo.text = "[color=#ffb020]Paso 1.[/color] Publica el avatar SVG. No hay WAF: el control está en el contenido."
		FASE_PRIVESC:
			_info_flujo.text = "[color=#6b8199]Esta fase no usa HTTP. Abre la terminal.[/color]"
		_:
			_info_flujo.text = "[color=#6b8199]Intercepta y reenvía peticiones HTTP.[/color]"

func _construir_chips() -> void:
	if not is_instance_valid(_chips):
		return
	for child in _chips.get_children():
		_chips.remove_child(child)
		child.queue_free()
	match _fase():
		FASE_TUTORIAL:
			_agregar_chip("GET /", COLOR_CYAN, func(): _set_raw("GET / HTTP/1.1\nHost: %s\nUser-Agent: audit-lab/1.0\n\n" % _cfg.get("host", "")))
			_agregar_chip("ABRIR BROWSER", COLOR_AMBER, func(): _abrir_app("browser"))
		FASE_SQLI:
			if not bool(_cfg.get("sesion_iniciada", false)):
				for payload in _cfg.get("opciones_payload_login", []):
					_agregar_chip("LOGIN: %s" % str(payload), COLOR_AMBER, func(): _set_login_payload(str(payload)))
				_agregar_chip("BUSCADOR", COLOR_CYAN, func(): _set_search_request("política"))
			else:
				for payload in _cfg.get("opciones_payload_dump", []):
					_agregar_chip("DUMP: %s" % str(payload), COLOR_AMBER, func(): _set_search_request(str(payload)))
				_agregar_chip("RESET LOGIN", COLOR_MUTED, func(): _set_login_payload(str(_cfg.get("usuario_objetivo", "admin"))))
		FASE_XSS:
			if not bool(_cfg.get("svg_publicado", false)):
				_agregar_chip("INSERTAR SVG", COLOR_AMBER, func(): _insertar_svg())
				_agregar_chip("NOMBRE avatar.svg", COLOR_CYAN, func(): _set_filename(str(_cfg.get("archivo_svg", "avatar.svg"))))
				_agregar_chip("ABRIR BROWSER", COLOR_AMBER, func(): _abrir_app("browser"))
			elif bool(_cfg.get("cookie_robada", false)):
				_agregar_chip("ADMIN COOKIE", COLOR_GREEN, func(): _set_admin_request())
				_agregar_chip("ABRIR BROWSER", COLOR_AMBER, func(): _abrir_app("browser"))
		FASE_PRIVESC:
			_agregar_chip("ABRIR TERMINAL", COLOR_GREEN, func(): _abrir_app("terminal"))
		_:
			_agregar_chip("ABRIR BROWSER", COLOR_AMBER, func(): _abrir_app("browser"))

func _agregar_chip(texto: String, color: Color, callback: Callable) -> void:
	var btn := ui_button(texto, color, 26)
	btn.pressed.connect(callback)
	_chips.add_child(btn)

func _set_raw(raw: String) -> void:
	if is_instance_valid(_request_edit):
		_request_edit.text = raw
	_editado = true
	if is_instance_valid(_response):
		_response.text = "[color=#ffb020]Petición preparada. Pulsa FORWARD.[/color]"

func _set_login_payload(payload: String) -> void:
	var raw := "POST %s HTTP/1.1\nHost: %s\nContent-Type: application/x-www-form-urlencoded\nUser-Agent: audit-lab/1.0\n\nusername=%s&password=x" % [
		_cfg.get("endpoint_login", "/login.php"), _cfg.get("host", ""), payload.uri_encode()
	]
	_set_raw(raw)

func _set_search_request(termino: String) -> void:
	var raw := "GET %s?%s=%s HTTP/1.1\nHost: %s\nCookie: %s\nUser-Agent: audit-lab/1.0\n\n" % [
		_cfg.get("endpoint_busqueda", "/search.php"),
		_cfg.get("parametro_busqueda", "q"),
		termino.uri_encode(),
		_cfg.get("host", ""),
		_cfg.get("cookie_admin", "session=guest"),
	]
	_set_raw(raw)

func _insertar_svg() -> void:
	var raw := str(_cfg.get("peticion_inicial", ""))
	if raw.is_empty():
		raw = "POST %s HTTP/1.1\nHost: %s\nContent-Type: multipart/form-data; boundary=----LabBoundary\n\n" % [
			_cfg.get("endpoint_perfil", "/profile.php"), _cfg.get("host", "")
		]
	var prefijo := raw
	var contenido := str(_cfg.get("contenido_svg", ""))
	var segundo := prefijo.find("\n\n", max(0, prefijo.find("\n\n") + 2))
	if segundo >= 0:
		prefijo = prefijo.substr(0, segundo + 2)
	if not prefijo.contains("------LabBoundary"):
		prefijo += "------LabBoundary\nContent-Disposition: form-data; name=\"avatar\"; filename=\"%s\"\nContent-Type: image/svg+xml\n\n" % _cfg.get("archivo_svg", "avatar.svg")
	_set_raw(prefijo + contenido + "\n------LabBoundary--")

func _set_filename(nombre: String) -> void:
	var re := RegEx.new()
	re.compile("filename\\s*=\\s*\"([^\"]+)\"")
	var raw := _request_edit.text if is_instance_valid(_request_edit) else ""
	var coincidencia := re.search(raw)
	if coincidencia:
		raw = raw.substr(0, coincidencia.get_start(1)) + nombre + raw.substr(coincidencia.get_end(1))
	_set_raw(raw)

func _set_admin_request() -> void:
	var cookie := str(_cfg.get("cookie_capturada", _cfg.get("cookie_admin", "")))
	var raw := "GET %s HTTP/1.1\nHost: %s\nCookie: %s\nUser-Agent: audit-lab/1.0\n\n" % [
		_cfg.get("endpoint_admin", "/admin.php"), _cfg.get("host", ""), cookie
	]
	_set_raw(raw)

func _on_forward() -> void:
	if not _host or not _host.has_method("solicitar_forward_proxy"):
		return
	if _fase() == FASE_PRIVESC:
		_response.text = "[color=#ffb020]Esta fase no usa HTTP. Abre la TERMINAL.[/color]"
		return
	var raw := _request_edit.text if is_instance_valid(_request_edit) else ""
	_editado = true
	var result: Dictionary = _host.solicitar_forward_proxy(raw)
	_agregar_historial(result)
	if is_instance_valid(_response):
		_response.text = str(result.get("respuesta", "[color=#ff4d5e]Sin respuesta.[/color]"))
	if is_instance_valid(_status):
		var ok := bool(result.get("ok", false))
		_status.text = "FORWARDED" if ok else "INTERCEPT ON"
		_status.add_theme_color_override("font_color", COLOR_GREEN if ok else COLOR_AMBER)

func _on_drop() -> void:
	if is_instance_valid(_response):
		_response.text = "[color=#ff4d5e]Petición descartada. No se envió al servidor.[/color]"
	if is_instance_valid(_status):
		_status.text = "DROPPED"
		_status.add_theme_color_override("font_color", COLOR_RED)

func _on_reload_request() -> void:
	if is_instance_valid(_request_edit) and _host and _host.has_method("get_peticion_actual"):
		var raw: String = _host.get_peticion_actual()
		if not raw.is_empty():
			_request_edit.text = raw
			_editado = false
			_response.text = "[color=#27e0c8]Petición actual cargada desde el navegador.[/color]"

func _agregar_historial(result: Dictionary) -> void:
	if not is_instance_valid(_history):
		return
	_history_count += 1
	var status: String = str(result.get("status", "HTTP/1.1 000"))
	var ok := bool(result.get("ok", false))
	var idx := _history.add_item("%02d  %s  %s" % [_history_count, "✓" if ok else "✕", status])
	_history.set_item_custom_fg_color(idx, COLOR_GREEN if ok else COLOR_RED)
	_history.set_item_metadata(idx, _request_edit.text if is_instance_valid(_request_edit) else "")

func _on_history_selected(index: int) -> void:
	if not is_instance_valid(_history):
		return
	var raw: String = str(_history.get_item_metadata(index))
	if not raw.is_empty() and is_instance_valid(_request_edit):
		_request_edit.text = raw
		_editado = true

func _abrir_app(id_app: String) -> void:
	if _host and _host.has_method("abrir_app"):
		_host.abrir_app(id_app)
