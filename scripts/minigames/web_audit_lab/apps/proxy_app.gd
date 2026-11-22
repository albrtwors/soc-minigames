extends LabAppWindow

const FASE_TUTORIAL := 0
const FASE_SQLI := 1
const FASE_WAF := 2
const FASE_PRIVESC := 3

var _host: Node
var _cfg: Dictionary = {}
var _request_edit: TextEdit
var _response: RichTextLabel
var _status: Label
var _history: ItemList
var _history_count: int = 0

func inicializar_app(config: Dictionary, host: Node) -> void:
	_cfg = config
	_host = host
	configurar_ventana("proxy — interceptor HTTP", COLOR_AMBER, Vector2(900, 560))
	_construir_interfaz()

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

	if _fase() == FASE_WAF:
		right.add_child(_construir_reglas_waf())

	right.add_child(ui_label("PETICIÓN CRUDA // editable", 10, COLOR_MUTED, true))
	_request_edit = ui_text_edit(220)
	_request_edit.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_request_edit.text = str(_cfg.get("peticion_inicial", ""))
	right.add_child(_request_edit)

	if _fase() == FASE_WAF:
		right.add_child(_construir_transformaciones())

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

	var dot := ui_label("●", 12, COLOR_GREEN)
	row.add_child(dot)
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

	var target := ui_label("%s%s" % [_cfg.get("host", ""), _ruta_objetivo()], 10, COLOR_MUTED)
	row.add_child(target)
	return panel

func _ruta_objetivo() -> String:
	match _fase():
		FASE_SQLI:
			return str(_cfg.get("endpoint_login", "/login.php"))
		FASE_WAF:
			return "/upload.php"
		_:
			return "/"

func _construir_historial() -> Control:
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 210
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

	vb.add_child(_construir_info_flujo())
	return panel

func _construir_info_flujo() -> Control:
	var p := ui_panel(8)
	var txt := ui_rich(10)
	match _fase():
		FASE_SQLI:
			txt.text = "[color=#6b8199]El proxy captura el POST de login. Modifica username/password en el cuerpo y reenvía.[/color]"
		FASE_WAF:
			txt.text = "[color=#6b8199]Edita el filename del multipart. El WAF no normaliza mayúsculas ni dobles extensiones.[/color]"
		FASE_PRIVESC:
			txt.text = "[color=#6b8199]No hay tráfico HTTP en esta fase. Usa la terminal.[/color]"
		_:
			txt.text = "[color=#6b8199]Intercepta y reenvía peticiones HTTP.[/color]"
	p.add_child(txt)
	return ui_panel_root(p)

func _construir_reglas_waf() -> Control:
	var p := ui_panel(9)
	p.add_child(ui_label("REGLAS DEL WAF", 10, COLOR_AMBER, true))
	var rules := ui_rich(11)
	var txt := ""
	for regla in _cfg.get("reglas_waf", []):
		txt += "[color=#c7d5e0]• %s[/color]\n" % str(regla)
	rules.text = txt
	p.add_child(rules)
	return ui_panel_root(p)

func _construir_transformaciones() -> Control:
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 6)
	flow.add_theme_constant_override("v_separation", 6)
	var acciones := [
		["DOBLE EXTENSIÓN", "doble"],
		["MAYÚSCULAS .pHp", "mayus"],
		["URL ENCODE .p%68p", "encode"],
		["RESTAURAR .php", "restaurar"],
	]
	for accion in acciones:
		var b := ui_button(str(accion[0]), COLOR_AMBER, 28)
		b.pressed.connect(_transformar.bind(str(accion[1])))
		flow.add_child(b)
	return flow

func _on_forward() -> void:
	if not _host or not _host.has_method("solicitar_forward_proxy"):
		return
	if _fase() == FASE_PRIVESC:
		_response.text = "[color=#ffb020]Esta fase no usa HTTP. Abre la TERMINAL.[/color]"
		return
	var raw := _request_edit.text if is_instance_valid(_request_edit) else ""
	var result: Dictionary = _host.solicitar_forward_proxy(raw)
	_agregar_historial(result)
	if is_instance_valid(_response):
		_response.text = str(result.get("respuesta", "[color=#ff4d5e]Sin respuesta.[/color]"))
	if is_instance_valid(_status):
		_status.text = "FORWARDED" if bool(result.get("ok", false)) else "INTERCEPT ON"
		_status.add_theme_color_override("font_color", COLOR_GREEN if bool(result.get("ok", false)) else COLOR_AMBER)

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
			_response.text = "[color=#27e0c8]Petición actual cargada desde el navegador.[/color]"

func _agregar_historial(result: Dictionary) -> void:
	if not is_instance_valid(_history):
		return
	_history_count += 1
	var status: String = str(result.get("status", "HTTP/1.1 000"))
	var idx := _history.add_item("%02d  %s  %s" % [_history_count, "✓" if bool(result.get("ok", false)) else "✕", status])
	_history.set_item_custom_fg_color(idx, COLOR_GREEN if bool(result.get("ok", false)) else COLOR_RED)
	_history.set_item_metadata(idx, _request_edit.text if is_instance_valid(_request_edit) else "")

func _on_history_selected(index: int) -> void:
	if not is_instance_valid(_history):
		return
	var raw: String = str(_history.get_item_metadata(index))
	if not raw.is_empty() and is_instance_valid(_request_edit):
		_request_edit.text = raw

func _transformar(tipo: String) -> void:
	if not is_instance_valid(_request_edit):
		return
	var crudo := _request_edit.text
	var actual := _extraer_filename(crudo)
	if actual.is_empty():
		actual = "shell.php"

	var nuevo := actual
	match tipo:
		"doble":
			nuevo = "shell.php.jpg"
		"mayus":
			nuevo = actual.replace(".php", ".pHp") if actual.ends_with(".php") else "shell.pHp"
		"encode":
			nuevo = "shell.p%68p"
		"restaurar":
			nuevo = "shell.php"

	_request_edit.text = _reemplazar_filename(crudo, nuevo)
	_response.text = "[color=#ffb020]filename modificado -> %s[/color]" % nuevo

func _extraer_filename(crudo: String) -> String:
	var re := RegEx.new()
	re.compile("filename\\s*=\\s*\"([^\"]+)\"")
	var match := re.search(crudo)
	if match:
		return match.get_string(1)
	return ""

func _reemplazar_filename(crudo: String, nuevo: String) -> String:
	var inicio := crudo.find("filename=\"")
	if inicio < 0:
		return crudo
	var fin := crudo.find("\"", inicio + 10)
	if fin < 0:
		return crudo
	return crudo.substr(0, inicio + 10) + nuevo + crudo.substr(fin)
