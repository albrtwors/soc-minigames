extends LabAppWindow

const FASE_TUTORIAL := 0
const FASE_SQLI := 1
const FASE_WAF := 2
const FASE_PRIVESC := 3

var _host: Node
var _cfg: Dictionary = {}
var _output: RichTextLabel
var _input_line: LineEdit
var _prompt_label: Label
var _prompt: String = "www-data@target:~$"
var _bloqueada: bool = false
var _procesando: bool = false
var _historial: Array[String] = []
var _historial_idx: int = -1

func inicializar_app(config: Dictionary, host: Node) -> void:
	_cfg = config
	_host = host
	_bloqueada = bool(_cfg.get("bloqueada", false))
	_prompt = "%s@%s:~$" % [str(_cfg.get("usuario_inicial", "www-data")), str(_cfg.get("host", "target")).get_slice(".", 0)]
	var color := COLOR_GREEN
	configurar_ventana("terminal — sesión ssh", color, Vector2(860, 540))
	_construir_interfaz()
	call_deferred("_enfocar_terminal")

func _fase() -> int:
	return int(_cfg.get("fase", 0))

func _construir_interfaz() -> void:
	var content := get_content()
	content.add_child(_construir_banner())

	var terminal_panel := PanelContainer.new()
	terminal_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	terminal_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	terminal_panel.add_theme_stylebox_override("panel", ui_stylebox(Color("#050b0f"), COLOR_BORDER, 1, 6, 0))
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 10)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_right", 10)
	margin.add_theme_constant_override("margin_bottom", 8)
	terminal_panel.add_child(margin)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 7)
	margin.add_child(vb)

	_output = RichTextLabel.new()
	_output.bbcode_enabled = true
	_output.scroll_active = true
	_output.scroll_following = true
	_output.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_output.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_output.add_theme_font_override("normal_font", FONT_TERM)
	_output.add_theme_font_size_override("normal_font_size", 18)
	_output.add_theme_color_override("default_color", COLOR_TEXT)
	_output.add_theme_stylebox_override("normal", ui_stylebox(Color("#04080b"), Color("#15222c"), 1, 4, 8))
	vb.add_child(_output)

	var input_row := HBoxContainer.new()
	input_row.add_theme_constant_override("separation", 7)
	_prompt_label = ui_label(_prompt, 18, COLOR_GREEN)
	_prompt_label.add_theme_font_override("font", FONT_TERM)
	input_row.add_child(_prompt_label)

	_input_line = ui_line_edit("")
	_input_line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_input_line.add_theme_font_override("font", FONT_TERM)
	_input_line.add_theme_font_size_override("font_size", 18)
	_input_line.text_submitted.connect(_on_comando)
	_input_line.gui_input.connect(_on_input_gui)
	input_row.add_child(_input_line)
	vb.add_child(input_row)
	content.add_child(terminal_panel)

	content.add_child(_construir_chips())
	_construir_bienvenida()

func _construir_banner() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.add_child(ui_label("●", 12, COLOR_GREEN))
	row.add_child(ui_label("SHELL REMOTA // %s" % str(_cfg.get("host", "target")), 10, COLOR_GREEN, true))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)
	row.add_child(ui_label("usuario: %s" % str(_cfg.get("usuario_inicial", "www-data")), 10, COLOR_MUTED))
	return row

func _construir_chips() -> Control:
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 6)
	flow.add_theme_constant_override("v_separation", 6)

	if _fase() == FASE_PRIVESC:
		var scan := ui_button("./linpeas.sh --fast", COLOR_CYAN, 27)
		scan.pressed.connect(func(): _enviar_comando("./linpeas.sh --fast"))
		flow.add_child(scan)
		for token in _cfg.get("tokens_comando", []):
			var chip := ui_button(str(token), COLOR_AMBER, 27)
			chip.pressed.connect(_insertar_token.bind(str(token)))
			flow.add_child(chip)
	else:
		for cmd in ["whoami", "id", "ls", "pwd", "help"]:
			var chip := ui_button(cmd, COLOR_ACCENT, 27)
			chip.pressed.connect(func(): _enviar_comando(cmd))
			flow.add_child(chip)
	return flow

func _construir_bienvenida() -> void:
	_append_raw("[color=#27e0c8]Web Audit Lab · shell remota iniciada[/color]")
	_append_raw("[color=#6b8199]Host: %s   ·   Usuario: %s[/color]" % [_cfg.get("host", "target"), _cfg.get("usuario_inicial", "www-data")])
	match _fase():
		FASE_TUTORIAL:
			_append_raw("[color=#c7d5e0]Escribe [b]whoami[/b] para confirmar la identidad de la sesión.[/color]")
		FASE_SQLI:
			_append_raw("[color=#6b8199]Sesión de sólo lectura. El acceso inicial se obtiene desde el navegador.[/color]")
		FASE_WAF:
			if _bloqueada:
				_append_raw("[color=#ffb020]Shell no desplegada. Sube una web shell para habilitar la terminal.[/color]")
				_input_line.editable = false
				_input_line.placeholder_text = "Sube una web shell para habilitar la terminal"
			else:
				_append_raw("[color=#39ff88]Conexión establecida con la web shell.[/color]")
		FASE_PRIVESC:
			_append_raw("[color=#c7d5e0]Ejecuta [b]linpeas[/b] o pulsa la ficha [b]./linpeas.sh --fast[/b] para enumerar el sistema.[/color]")
			_append_raw("[color=#6b8199]Busca binarios SUID y escala privilegios con las fichas de comando.[/color]")

func _enfocar_terminal() -> void:
	if is_instance_valid(_input_line) and _input_line.editable:
		_input_line.grab_focus()

func _on_input_gui(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed:
		if event.keycode == KEY_UP:
			_navegar_historial(-1)
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_DOWN:
			_navegar_historial(1)
			get_viewport().set_input_as_handled()

func _navegar_historial(dir: int) -> void:
	if _historial.is_empty():
		return
	_historial_idx = clamp(_historial_idx + dir, 0, _historial.size() - 1)
	_input_line.text = _historial[_historial_idx]
	_input_line.caret_column = _input_line.text.length()

func _insertar_token(token: String) -> void:
	if not is_instance_valid(_input_line) or not _input_line.editable:
		return
	var actual := _input_line.text.strip_edges()
	_input_line.text = (actual + " " + token).strip_edges()
	_input_line.caret_column = _input_line.text.length()
	_input_line.grab_focus()

func _enviar_comando(comando: String) -> void:
	if not is_instance_valid(_input_line):
		return
	_input_line.text = ""
	_on_comando(comando)

func _on_comando(texto: String) -> void:
	if _procesando or not is_instance_valid(_output):
		return
	var comando := texto.strip_edges()
	if comando.is_empty():
		return
	if _bloqueada:
		_append_raw("[color=#ffb020]Terminal bloqueada: sube una web shell primero.[/color]")
		return
	if comando == "clear":
		_output.clear()
		return
	_historial.append(comando)
	_historial_idx = _historial.size()
	_append("%s %s" % [_prompt, comando], COLOR_TEXT)

	_procesando = true
	var result: Dictionary = {}
	if _host and _host.has_method("ejecutar_comando"):
		result = _host.ejecutar_comando(comando)
	else:
		result = {"lineas": [{"texto": "host no disponible", "color": COLOR_RED}]}
	await _imprimir_resultado(result)
	_procesando = false
	_input_line.grab_focus()

func _imprimir_resultado(result: Dictionary) -> void:
	if bool(result.get("limpiar", false)) and is_instance_valid(_output):
		_output.clear()
	for linea_variant in result.get("lineas", []):
		var linea: Dictionary = linea_variant
		var delay: float = float(linea.get("delay", 0.03))
		if delay > 0.0:
			await get_tree().create_timer(delay).timeout
		if not is_instance_valid(_output):
			return
		if bool(linea.get("raw", false)):
			_append_raw(str(linea.get("texto", "")))
		else:
			_append(str(linea.get("texto", "")), linea.get("color", COLOR_TEXT))
	var nuevo_prompt := str(result.get("prompt", _prompt))
	if nuevo_prompt != _prompt:
		_prompt = nuevo_prompt
		if is_instance_valid(_prompt_label):
			_prompt_label.text = _prompt

func _append(texto: String, color: Color) -> void:
	_append_raw("[color=#%s]%s[/color]" % [color.to_html(false), escapar_bbcode(texto)])

func _append_raw(bbcode: String) -> void:
	if is_instance_valid(_output):
		_output.append_text(bbcode + "\n")

func desbloquear(nuevo_prompt: String = "") -> void:
	_bloqueada = false
	if not nuevo_prompt.is_empty():
		_prompt = nuevo_prompt
		if is_instance_valid(_prompt_label):
			_prompt_label.text = _prompt
	if is_instance_valid(_input_line):
		_input_line.editable = true
		_input_line.placeholder_text = ""
		_input_line.grab_focus()
	_append_raw("[color=#39ff88]Web shell conectada. Comandos habilitados.[/color]")
