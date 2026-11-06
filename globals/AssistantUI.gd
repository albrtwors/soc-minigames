# AssistantUI.gd (Autoload)
# ============================================================
# Interfaz flotante del "Mentor SOC" disponible durante los minijuegos.
#
# Se construye por código para no tocar las escenas existentes. El botón
# solo aparece cuando AssistantContext tiene un nivel registrado.
# Atajos: F2 abre/cierra, Escape cierra, Enter envía.
extends CanvasLayer

const MAX_HISTORY_ITEMS := 10
const COLOR_FONDO := Color(0.027, 0.055, 0.09, 0.98)
const COLOR_BORDE := Color(0.0, 0.85, 0.85, 0.75)
const COLOR_ACENTO := Color(0.35, 0.95, 0.85, 1.0)
const COLOR_USUARIO := Color(0.55, 0.8, 1.0, 1.0)
const COLOR_ERROR := Color(1.0, 0.45, 0.4, 1.0)
const ICONO_MENTOR := "res://assets/icons/mentor_ai.svg"

var _abierto: bool = false
var _pendiente: bool = false
var _pausa_previa: bool = false
var _historial: Array = []
var _ultimo_usuario: String = ""
var _ultimo_contexto: String = ""

var _boton: Button
var _ancla_timer: Control
var _ancla_stats: Control
var _panel: PanelContainer
var _chat: RichTextLabel
var _campo_entrada: LineEdit
var _btn_enviar: Button
var _lbl_estado: Label
var _http: HTTPRequest


func _ready() -> void:
	layer = 128
	process_mode = Node.PROCESS_MODE_ALWAYS

	_construir_ui()

	_http = HTTPRequest.new()
	_http.name = "ChatbotHTTP"
	_http.timeout = 50.0
	_http.process_mode = Node.PROCESS_MODE_ALWAYS
	_http.request_completed.connect(_on_request_completed)
	add_child(_http)

	visible = false
	AssistantContext.contexto_cambiado.connect(_on_contexto_cambiado)
	if AssistantContext.activo:
		_on_contexto_cambiado(true)


func _process(_delta: float) -> void:
	if visible and is_instance_valid(_ancla_timer) and is_instance_valid(_ancla_stats):
		_reubicar_boton()


func _reubicar_boton() -> void:
	if not _boton:
		return
	var minimo := _boton.get_combined_minimum_size()
	var tamano := Vector2(maxf(140.0, minimo.x), maxf(36.0, minimo.y))
	_boton.size = tamano
	if is_instance_valid(_ancla_timer) and is_instance_valid(_ancla_stats):
		var rect_timer := _ancla_timer.get_global_rect()
		var rect_stats := _ancla_stats.get_global_rect()
		var pos := Vector2(
			round(rect_stats.position.x - tamano.x - 8.0),
			round(rect_timer.get_center().y - tamano.y * 0.5)
		)
		_boton.global_position = pos
	else:
		var vista := get_viewport().get_visible_rect().size
		_boton.global_position = Vector2(vista.x - tamano.x - 20.0, vista.y - tamano.y - 18.0)


func _construir_ui() -> void:
	_boton = Button.new()
	_boton.name = "BtnMentorSOC"
	_boton.text = "Mentor IA"
	_boton.tooltip_text = "Mentor SOC: pista del paso actual (F2)"
	_boton.focus_mode = Control.FOCUS_NONE
	_boton.icon = load(ICONO_MENTOR) as Texture2D
	_boton.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_boton.add_theme_constant_override("icon_max_width", 24)
	_boton.add_theme_constant_override("h_separation", 7)
	_boton.add_theme_font_size_override("font_size", 14)
	_boton.add_theme_color_override("font_color", COLOR_ACENTO)
	_boton.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_boton.size = Vector2(140.0, 36.0)
	_aplicar_estilo_mentor(_boton)
	_boton.pressed.connect(_toggle)
	add_child(_boton)

	_panel = PanelContainer.new()
	_panel.name = "PanelMentorSOC"
	_panel.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_panel.offset_left = -430.0
	_panel.offset_top = -590.0
	_panel.offset_right = -16.0
	_panel.offset_bottom = -16.0
	_panel.visible = false
	_panel.add_theme_stylebox_override("panel", _estilo_panel())
	add_child(_panel)

	var margen := MarginContainer.new()
	margen.add_theme_constant_override("margin_left", 14)
	margen.add_theme_constant_override("margin_right", 14)
	margen.add_theme_constant_override("margin_top", 12)
	margen.add_theme_constant_override("margin_bottom", 12)
	_panel.add_child(margen)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	margen.add_child(vbox)

	var cabecera := HBoxContainer.new()
	vbox.add_child(cabecera)

	var titulo := Label.new()
	titulo.text = "MENTOR SOC // ASISTENCIA"
	titulo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	titulo.add_theme_color_override("font_color", COLOR_ACENTO)
	titulo.add_theme_font_size_override("font_size", 15)
	cabecera.add_child(titulo)

	var btn_cerrar := Button.new()
	btn_cerrar.text = "X"
	btn_cerrar.focus_mode = Control.FOCUS_NONE
	btn_cerrar.custom_minimum_size = Vector2(30, 26)
	btn_cerrar.add_theme_color_override("font_color", Color(0.9, 0.5, 0.5))
	btn_cerrar.pressed.connect(_cerrar)
	cabecera.add_child(btn_cerrar)

	var separador := HSeparator.new()
	vbox.add_child(separador)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vbox.add_child(scroll)

	_chat = RichTextLabel.new()
	_chat.name = "ChatLog"
	_chat.bbcode_enabled = true
	_chat.fit_content = false
	_chat.scroll_following = true
	_chat.selection_enabled = true
	_chat.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_chat.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_chat.custom_minimum_size = Vector2(360, 260)
	_chat.add_theme_font_size_override("normal_font_size", 14)
	scroll.add_child(_chat)

	var rapidos := HBoxContainer.new()
	rapidos.add_theme_constant_override("separation", 6)
	vbox.add_child(rapidos)

	_crear_boton_rapido(rapidos, "¿Qué hago ahora?", "¿Qué hago ahora?")
	_crear_boton_rapido(rapidos, "Pista", "Dame una pista para el paso actual.")
	_crear_boton_rapido(rapidos, "¿Por qué?", "Explícame el porqué de seguridad de la solución.")

	var entrada := HBoxContainer.new()
	entrada.add_theme_constant_override("separation", 6)
	vbox.add_child(entrada)

	_campo_entrada = LineEdit.new()
	_campo_entrada.placeholder_text = "Pregunta al mentor..."
	_campo_entrada.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_campo_entrada.max_length = 2000
	_campo_entrada.text_submitted.connect(func(texto: String): _enviar_mensaje(texto))
	entrada.add_child(_campo_entrada)

	_btn_enviar = Button.new()
	_btn_enviar.text = "Enviar"
	_btn_enviar.focus_mode = Control.FOCUS_NONE
	_btn_enviar.custom_minimum_size = Vector2(76, 30)
	_btn_enviar.pressed.connect(func(): _enviar_mensaje(_campo_entrada.text))
	_aplicar_estilo_boton(_btn_enviar, Color(0.02, 0.16, 0.18, 0.95), COLOR_BORDE)
	entrada.add_child(_btn_enviar)

	_lbl_estado = Label.new()
	_lbl_estado.text = "Contexto del nivel cargado. F2 para cerrar."
	_lbl_estado.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lbl_estado.add_theme_font_size_override("font_size", 11)
	_lbl_estado.add_theme_color_override("font_color", Color(0.55, 0.65, 0.7))
	vbox.add_child(_lbl_estado)

	_chat.clear()
	_chat.add_text("Mentor SOC en línea. Puedo ver el nivel y tu paso actual: pregúntame qué hacer, pídeme una pista o el porqué de una decisión.")


func _crear_boton_rapido(contenedor: HBoxContainer, etiqueta: String, consulta: String) -> void:
	var btn := Button.new()
	btn.text = etiqueta
	btn.focus_mode = Control.FOCUS_NONE
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.add_theme_font_size_override("font_size", 11)
	btn.pressed.connect(func(): _enviar_mensaje(consulta))
	contenedor.add_child(btn)


func _estilo_panel() -> StyleBoxFlat:
	var estilo := StyleBoxFlat.new()
	estilo.bg_color = COLOR_FONDO
	estilo.border_width_left = 1
	estilo.border_width_top = 1
	estilo.border_width_right = 1
	estilo.border_width_bottom = 1
	estilo.border_color = COLOR_BORDE
	estilo.corner_radius_top_left = 10
	estilo.corner_radius_top_right = 10
	estilo.corner_radius_bottom_left = 10
	estilo.corner_radius_bottom_right = 10
	estilo.shadow_color = Color(0, 0, 0, 0.5)
	estilo.shadow_size = 12
	return estilo


func _aplicar_estilo_mentor(btn: Button) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.012, 0.07, 0.10, 0.97)
	normal.border_width_left = 1
	normal.border_width_top = 1
	normal.border_width_right = 1
	normal.border_width_bottom = 1
	normal.border_color = Color(0.37, 0.95, 0.89, 0.9)
	normal.corner_radius_top_left = 22
	normal.corner_radius_top_right = 22
	normal.corner_radius_bottom_left = 22
	normal.corner_radius_bottom_right = 22
	normal.content_margin_left = 16
	normal.content_margin_right = 16
	normal.content_margin_top = 9
	normal.content_margin_bottom = 9
	normal.shadow_color = Color(0.10, 0.95, 0.86, 0.22)
	normal.shadow_size = 8
	normal.shadow_offset = Vector2(0, 2)

	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.025, 0.19, 0.21, 0.99)
	hover.border_color = Color(0.62, 1.0, 0.95, 1.0)
	hover.shadow_color = Color(0.18, 1.0, 0.92, 0.35)
	hover.shadow_size = 12

	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(0.02, 0.28, 0.30, 1.0)
	pressed.border_color = Color(0.85, 1.0, 0.98, 1.0)
	pressed.shadow_size = 4

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	btn.add_theme_color_override("font_hover_color", Color(0.9, 1.0, 0.98, 1.0))
	btn.add_theme_color_override("font_pressed_color", Color(1, 1, 1, 1))
	btn.add_theme_color_override("icon_normal_color", Color(1, 1, 1, 1))
	btn.add_theme_color_override("icon_hover_color", Color(1, 1, 1, 1))
	btn.add_theme_color_override("icon_pressed_color", Color(1, 1, 1, 1))


func _aplicar_estilo_boton(btn: Button, fondo: Color, borde: Color) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = fondo
	normal.border_width_left = 1
	normal.border_width_top = 1
	normal.border_width_right = 1
	normal.border_width_bottom = 1
	normal.border_color = borde
	normal.corner_radius_top_left = 8
	normal.corner_radius_top_right = 8
	normal.corner_radius_bottom_left = 8
	normal.corner_radius_bottom_right = 8
	normal.content_margin_left = 8
	normal.content_margin_right = 8
	normal.content_margin_top = 4
	normal.content_margin_bottom = 4

	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.03, 0.24, 0.25, 0.98)
	hover.border_color = Color(0.45, 1.0, 0.9, 1.0)

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", hover)


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	if event.keycode == KEY_F2:
		_toggle()
		get_viewport().set_input_as_handled()
	elif event.keycode == KEY_ESCAPE and _abierto:
		_cerrar()
		get_viewport().set_input_as_handled()


func _toggle() -> void:
	if _abierto:
		_cerrar()
	else:
		_abrir()


func _abrir() -> void:
	if not AssistantContext.activo:
		return
	_abierto = true
	_panel.show()
	_pausa_previa = get_tree().paused
	get_tree().paused = true
	_campo_entrada.grab_focus.call_deferred()


func _cerrar() -> void:
	_abierto = false
	_panel.hide()
	get_tree().paused = _pausa_previa


func _on_contexto_cambiado(hay_contexto: bool) -> void:
	visible = hay_contexto
	if hay_contexto:
		_ancla_timer = get_tree().get_first_node_in_group("mentor_timer_anchor") as Control
		_ancla_stats = get_tree().get_first_node_in_group("mentor_stats_anchor") as Control
		_reubicar_boton()
	else:
		_ancla_timer = null
		_ancla_stats = null
	var clave := "%s|%d|%s" % [AssistantContext.minigame_id, AssistantContext.nivel_indice, AssistantContext.nivel_path]
	if hay_contexto and clave != _ultimo_contexto:
		_ultimo_contexto = clave
		_historial.clear()
		_chat.clear()
		_chat.add_text("Nivel cargado. Puedo ver el recurso, la solución de referencia y tu paso actual: pregúntame qué hacer, pídeme una pista o el porqué de una decisión.")
		_lbl_estado.text = "Contexto del nivel cargado. F2 para cerrar."
	elif not hay_contexto:
		if _abierto:
			_cerrar()
		_ultimo_contexto = ""
		_historial.clear()
		_chat.clear()
		_chat.add_text("Mentor SOC en línea. Puedo ver el nivel y tu paso actual: pregúntame qué hacer, pídeme una pista o el porqué de una decisión.")
		_lbl_estado.text = "Sin nivel activo. F2 para abrir/cerrar."


func _enviar_mensaje(texto: String) -> void:
	var mensaje := texto.strip_edges()
	if mensaje.is_empty() or _pendiente:
		return
	if not AssistantContext.activo:
		_lbl_estado.text = "No hay un nivel activo para consultar."
		return

	_pendiente = true
	_btn_enviar.disabled = true
	_campo_entrada.clear()
	_lbl_estado.text = "Consultando al mentor..."
	_lbl_estado.add_theme_color_override("font_color", Color(0.6, 0.7, 0.75))

	_agregar_al_chat("Tú", mensaje, COLOR_USUARIO)

	var payload := AssistantContext.construir_payload(mensaje, _historial.duplicate())
	var cuerpo := JSON.stringify(payload)
	var error := _http.request(
		AssistantContext.api_url(),
		["Content-Type: application/json"],
		HTTPClient.METHOD_POST,
		cuerpo
	)
	if error != OK:
		_pendiente = false
		_btn_enviar.disabled = false
		_lbl_estado.text = "No se pudo abrir la conexión con el backend (código %d)." % error
		_lbl_estado.add_theme_color_override("font_color", COLOR_ERROR)


func _on_request_completed(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	_pendiente = false
	_btn_enviar.disabled = false

	if result != HTTPRequest.RESULT_SUCCESS:
		_lbl_estado.text = "Backend inaccesible. ¿Está corriendo Flask en %s?" % AssistantContext.api_url()
		_lbl_estado.add_theme_color_override("font_color", COLOR_ERROR)
		return

	var texto := body.get_string_from_utf8()
	var parsed = JSON.parse_string(texto)
	if response_code != 200 or not (parsed is Dictionary):
		var detalle := texto.strip_edges()
		if parsed is Dictionary:
			detalle = str(parsed.get("message", parsed.get("error", detalle)))
		if detalle.length() > 240:
			detalle = detalle.substr(0, 240) + "…"
		_lbl_estado.text = "Error %d: %s" % [response_code, detalle]
		_lbl_estado.add_theme_color_override("font_color", COLOR_ERROR)
		return

	var respuesta := str(parsed.get("reply", "")).strip_edges()
	if respuesta.is_empty():
		_lbl_estado.text = "El backend no devolvió respuesta."
		_lbl_estado.add_theme_color_override("font_color", COLOR_ERROR)
		return

	_agregar_al_chat("Mentor", respuesta, COLOR_ACENTO)

	_historial.append({"role": "user", "content": _ultimo_mensaje_usuario()})
	_historial.append({"role": "assistant", "content": respuesta})
	while _historial.size() > MAX_HISTORY_ITEMS:
		_historial.pop_front()

	_lbl_estado.text = "Respuesta recibida. F2 para cerrar."
	_lbl_estado.add_theme_color_override("font_color", Color(0.55, 0.65, 0.7))


func _ultimo_mensaje_usuario() -> String:
	return _ultimo_usuario


func _agregar_al_chat(autor: String, texto: String, color: Color) -> void:
	if autor == "Tú":
		_ultimo_usuario = texto
	_chat.append_text("\n")
	_chat.push_color(color)
	_chat.add_text("%s: " % autor)
	_chat.pop()
	_chat.add_text(texto)
