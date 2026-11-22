# res://scripts/minigames/web_audit_lab/web_audit_lab.gd
# ============================================================
# WEB AUDIT LAB - laboratorio de intrusión web estilo Hack The Box
# ============================================================
# Escena reutilizable para las 4 fases definidas en NivelWebAuditData:
#   0. Tutorial de herramientas (WEB / PROXY / TERMINAL)
#   1. Reconocimiento + SQL Injection (acceso inicial)
#   2. Evasión de WAF + subida de web shell (persistencia)
#   3. Auditoría LinPEAS + escalada SUID (flag root)
#
# Contrato con el marco (minigame_frame_updated.gd):
#   - signal minijuego_completado(puntos)
#   - inicializar_minijuego(data: NivelArcadeData)
#   - detener_partida()
extends Control

signal minijuego_completado(puntos: int)

enum Tab { WEB = 0, PROXY = 1, TERMINAL = 2, GUIDE = 3 }

const RUTA_NIVEL_FALLBACK := "res://scripts/data/web_audit_levels/nivel_1_recon_sqli.tres"

const FONT_MAIN := preload("res://assets/fonts/RobotoMono-Regular.ttf")
const FONT_BOLD := preload("res://assets/fonts/RobotoMono-Bold.ttf")
const FONT_TERM := preload("res://assets/fonts/VT323-Regular.ttf")

const COLOR_BG := Color("#0a0f14")
const COLOR_PANEL := Color("#0d151d")
const COLOR_PANEL_ALT := Color("#111c26")
const COLOR_BORDER := Color("#1f3b4d")
const COLOR_ACCENT := Color("#27e0c8")
const COLOR_CYAN := Color("#38b6ff")
const COLOR_GREEN := Color("#39ff88")
const COLOR_RED := Color("#ff4d5e")
const COLOR_AMBER := Color("#ffb020")
const COLOR_TEXT := Color("#c7d5e0")
const COLOR_MUTED := Color("#6b8199")

var _data: NivelWebAuditData
var _controlado_por_frame: bool = false
var _partida_activa: bool = false
var _completado_emitido: bool = false
var _resultado_pendiente: bool = false
var _puntos: int = 0
var _penalizacion: int = 0
var _fase: int = NivelWebAuditData.Fase.TUTORIAL

var _tiempo_standalone: float = 0.0
var _feedback_token: int = 0

var _pages: Dictionary = {}
var _tab_buttons: Dictionary = {}
var _active_tab: int = Tab.GUIDE

var _tutorial_pasos_ok: Array[bool] = [false, false, false]

# Widgets de la fase de reconocimiento / SQLi
var _username_input: LineEdit
var _password_input: LineEdit
var _respuesta_sqli: RichTextLabel

# Widgets de la fase WAF / proxy
var _proxy_text: TextEdit
var _waf_file_input: LineEdit
var _waf_content: TextEdit
var _waf_files: RichTextLabel
var _shell_deployed: bool = false
var _nombre_shell_actual: String = ""

# Widgets de la terminal
var _term_log: RichTextLabel
var _term_input: LineEdit
var _term_prompt_label: Label
var _term_prompt: String = "www-data@target:~$"
var _es_root: bool = false

# Guía dinámica
var _guide_rich: RichTextLabel

@onready var _lbl_fase: Label = $RootMargin/RootVBox/Body/Sidebar/SideMargin/SideVBox/LblFase
@onready var _lbl_fase_nombre: Label = $RootMargin/RootVBox/Body/Sidebar/SideMargin/SideVBox/LblFaseNombre
@onready var _lbl_briefing: RichTextLabel = $RootMargin/RootVBox/Body/Sidebar/SideMargin/SideVBox/LblBriefing
@onready var _lbl_objetivo: RichTextLabel = $RootMargin/RootVBox/Body/Sidebar/SideMargin/SideVBox/LblObjetivo
@onready var _lbl_flag: Label = $RootMargin/RootVBox/Body/Sidebar/SideMargin/SideVBox/LblFlag
@onready var _lbl_pista: RichTextLabel = $RootMargin/RootVBox/Body/Sidebar/SideMargin/SideVBox/LblPista
@onready var _lbl_host: Label = $RootMargin/RootVBox/TitleBar/TitleHBox/LblHost
@onready var _lbl_user: Label = $RootMargin/RootVBox/TitleBar/TitleHBox/LblUser

@onready var _btn_tab_web: Button = $RootMargin/RootVBox/Body/MainArea/MainMargin/MainVBox/TabBar/BtnTabWeb
@onready var _btn_tab_proxy: Button = $RootMargin/RootVBox/Body/MainArea/MainMargin/MainVBox/TabBar/BtnTabProxy
@onready var _btn_tab_term: Button = $RootMargin/RootVBox/Body/MainArea/MainMargin/MainVBox/TabBar/BtnTabTerm
@onready var _btn_tab_guide: Button = $RootMargin/RootVBox/Body/MainArea/MainMargin/MainVBox/TabBar/BtnTabGuide
@onready var _lbl_tab_info: Label = $RootMargin/RootVBox/Body/MainArea/MainMargin/MainVBox/TabBar/LblTabInfo
@onready var _phase_container: Control = $RootMargin/RootVBox/Body/MainArea/MainMargin/MainVBox/PhaseContainer

@onready var _log_text: RichTextLabel = $RootMargin/RootVBox/ConsolePanel/ConsoleMargin/ConsoleVBox/LogText
@onready var _lbl_status: Label = $RootMargin/RootVBox/StatusBar/LblStatus
@onready var _lbl_points: Label = $RootMargin/RootVBox/StatusBar/LblPoints

@onready var _feedback_overlay: Control = $FeedbackOverlay
@onready var _lbl_feedback: Label = $FeedbackOverlay/Panel/LblFeedback

@onready var _result_overlay: Control = $ResultOverlay
@onready var _lbl_result_title: Label = $ResultOverlay/Panel/ResultVBox/LblResultTitle
@onready var _lbl_result_body: RichTextLabel = $ResultOverlay/Panel/ResultVBox/LblResultBody
@onready var _btn_completar_fase: Button = $ResultOverlay/Panel/ResultVBox/BtnCompletarFase


func _ready() -> void:
	_tab_buttons = {
		Tab.WEB: _btn_tab_web,
		Tab.PROXY: _btn_tab_proxy,
		Tab.TERMINAL: _btn_tab_term,
		Tab.GUIDE: _btn_tab_guide,
	}
	for tab in _tab_buttons.keys():
		var btn: Button = _tab_buttons[tab]
		btn.pressed.connect(_set_active_tab.bind(tab))

	_btn_completar_fase.pressed.connect(_on_btn_completar_pressed)
	_lbl_tab_info.text = ""
	_feedback_overlay.hide()
	_result_overlay.hide()
	_log_text.scroll_following = true
	_limpiar_terminal_refs()

	# Fallback para probar la escena con F6 sin pasar por el marco.
	get_tree().create_timer(0.15).timeout.connect(_comprobar_standalone)


func _process(delta: float) -> void:
	if _partida_activa and not _controlado_por_frame:
		_tiempo_standalone -= delta
		if _tiempo_standalone <= 0.0:
			_finalizar_standalone()


# ============================================================
# CONTRATO DEL MARCO
# ============================================================
func inicializar_minijuego(data_nivel: NivelArcadeData) -> void:
	_controlado_por_frame = true
	var datos := data_nivel as NivelWebAuditData
	if datos == null:
		datos = _cargar_fallback()
	_iniciar_con_data(datos)


func detener_partida() -> void:
	_partida_activa = false
	if is_instance_valid(_term_input):
		_term_input.editable = false


func get_assistant_state() -> Dictionary:
	return {
		"minijuego": "web_audit_lab",
		"fase": _fase,
		"nombre_fase": _data.nombre_fase if _data else "",
		"puntos": _puntos,
		"penalizacion": _penalizacion,
		"objetivo": _data.objetivo if _data else "",
		"estado": "completada" if _resultado_pendiente else ("en_curso" if _partida_activa else "detenida"),
		"flag": _data.flag_root if _data and _es_root else "",
	}


func _comprobar_standalone() -> void:
	if _controlado_por_frame or _partida_activa:
		return
	_iniciar_con_data(_cargar_fallback())


func _cargar_fallback() -> NivelWebAuditData:
	var recurso = load(RUTA_NIVEL_FALLBACK)
	if recurso is NivelWebAuditData:
		return recurso
	return NivelWebAuditData.new()


func _iniciar_con_data(datos: NivelWebAuditData) -> void:
	_data = datos
	_fase = _data.fase
	_partida_activa = true
	_completado_emitido = false
	_resultado_pendiente = false
	_puntos = 0
	_penalizacion = 0
	_tutorial_pasos_ok = [false, false, false]
	_shell_deployed = false
	_nombre_shell_actual = ""
	_es_root = false
	_tiempo_standalone = _data.tiempo_limite if _data.tiempo_limite > 0.0 else 120.0
	_term_prompt = "%s@target:~$" % _data.usuario_inicial

	_result_overlay.hide()
	_feedback_overlay.hide()
	_lbl_tab_info.text = ""
	_limpiar_terminal_refs()

	_actualizar_sidebar()
	_construir_paginas()
	_configurar_tabs()
	_actualizar_status()

	_log_text.clear()
	_log("[SYSTEM] Web Audit Lab v1.0 inicializado", COLOR_ACCENT)
	_log("[INFO] Host objetivo: %s" % _data.host_objetivo, COLOR_MUTED)
	_log("[INFO] Fase: %s" % _data.nombre_fase, COLOR_CYAN)

	match _fase:
		NivelWebAuditData.Fase.TUTORIAL:
			_log("[GUIDE] Abre WEB, PROXY y TERMINAL para completar la orientación.", COLOR_AMBER)
			_set_active_tab(Tab.GUIDE)
		NivelWebAuditData.Fase.RECON_SQLI:
			_log("[HTTP] GET http://%s%s - formulario de login detectado" % [_data.host_objetivo, _data.endpoint_login], COLOR_MUTED)
			_set_active_tab(Tab.WEB)
		NivelWebAuditData.Fase.BYPASS_WAF:
			_log("[WAF] Filtro activo: %d reglas cargadas" % _data.reglas_waf.size(), COLOR_AMBER)
			_set_active_tab(Tab.WEB)
		NivelWebAuditData.Fase.PRIVESC_SUID:
			_set_active_tab(Tab.TERMINAL)
			call_deferred("_emitir_linpeas")


func _finalizar_standalone() -> void:
	detener_partida()
	if _completado_emitido:
		return
	_completado_emitido = true
	minijuego_completado.emit(_puntos)


func _on_btn_completar_pressed() -> void:
	if _completado_emitido:
		return
	_completado_emitido = true
	_result_overlay.hide()
	detener_partida()
	minijuego_completado.emit(_puntos)


# ============================================================
# CONSTRUCCIÓN DE UI DINÁMICA
# ============================================================
func _construir_paginas() -> void:
	for child in _phase_container.get_children():
		child.queue_free()
	_pages.clear()
	_limpiar_terminal_refs()

	_construir_pagina_web()
	_construir_pagina_proxy()
	_construir_pagina_terminal()
	_construir_pagina_guia()


func _nueva_pagina(tab: int) -> VBoxContainer:
	var page := MarginContainer.new()
	page.name = "Pagina_%d" % tab
	_phase_container.add_child(page)
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	page.add_theme_constant_override("margin_left", 10)
	page.add_theme_constant_override("margin_top", 8)
	page.add_theme_constant_override("margin_right", 10)
	page.add_theme_constant_override("margin_bottom", 8)

	var scroll := ScrollContainer.new()
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	page.add_child(scroll)

	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 8)
	scroll.add_child(vb)

	_pages[tab] = page
	page.hide()
	return vb


# ------------------------------------------------------------
# PESTAÑA WEB
# ------------------------------------------------------------
func _construir_pagina_web() -> void:
	var vb := _nueva_pagina(Tab.WEB)
	match _fase:
		NivelWebAuditData.Fase.TUTORIAL:
			_construir_web_tutorial(vb)
		NivelWebAuditData.Fase.RECON_SQLI:
			_construir_web_sqli(vb)
		NivelWebAuditData.Fase.BYPASS_WAF:
			_construir_web_waf(vb)
		NivelWebAuditData.Fase.PRIVESC_SUID:
			_construir_web_suid(vb)


func _construir_web_tutorial(vb: VBoxContainer) -> void:
	var p := _add_panel(vb)
	p.add_child(_label("SITIO OBJETIVO // RECONOCIMIENTO PASIVO", FONT_BOLD, 14, COLOR_ACCENT))
	p.add_child(_label("http://%s/" % _data.host_objetivo, FONT_TERM, 20, COLOR_GREEN))

	var mirilla := RichTextLabel.new()
	mirilla.bbcode_enabled = true
	mirilla.fit_content = true
	mirilla.text = (
		"[color=#6b8199]HTTP/1.1 200 OK[/color]\n" +
		"[color=#c7d5e0]Server: Apache/2.4.52 (Ubuntu)[/color]\n" +
		"[color=#c7d5e0]X-Powered-By: PHP/8.1.2[/color]\n\n" +
		"[color=#27e0c8]index.php[/color]  [color=#27e0c8]login.php[/color]  [color=#6b8199]robots.txt[/color]\n" +
		"[color=#6b8199]Pista: el formulario de login no escapa las entradas.[/color]"
	)
	p.add_child(mirilla)

	var form := _add_panel(vb)
	form.add_child(_label("FORMULARIO DE LOGIN (DEMO)", FONT_BOLD, 12, COLOR_MUTED))
	var user_row := HBoxContainer.new()
	user_row.add_theme_constant_override("separation", 8)
	user_row.add_child(_label("usuario", FONT_MAIN, 13, COLOR_MUTED))
	var demo_user := _line_edit("admin")
	demo_user.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	user_row.add_child(demo_user)
	form.add_child(user_row)

	var btn := _button("PROBAR RESPUESTA DEL SERVIDOR", COLOR_ACCENT)
	btn.pressed.connect(_on_tutorial_web_probe)
	form.add_child(btn)

	var info := _label("Este panel simula la aplicación web que auditarás. En la fase 1 construirás un payload de SQL Injection contra este mismo login.", FONT_MAIN, 12, COLOR_MUTED)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	form.add_child(info)


func _construir_web_sqli(vb: VBoxContainer) -> void:
	var p := _add_panel(vb)
	p.add_child(_label("PANEL DE AUTENTICACIÓN VULNERABLE", FONT_BOLD, 14, COLOR_ACCENT))
	p.add_child(_label("POST http://%s%s" % [_data.host_objetivo, _data.endpoint_login], FONT_TERM, 18, COLOR_MUTED))
	p.add_child(_separador())

	var user_row := HBoxContainer.new()
	user_row.add_theme_constant_override("separation", 8)
	var lbl_user := _label("usuario", FONT_MAIN, 13, COLOR_MUTED)
	lbl_user.custom_minimum_size.x = 90
	user_row.add_child(lbl_user)
	_username_input = _line_edit("admin")
	_username_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_username_input.text_changed.connect(func(_t): _actualizar_proxy_sqli())
	user_row.add_child(_username_input)
	p.add_child(user_row)

	var pass_row := HBoxContainer.new()
	pass_row.add_theme_constant_override("separation", 8)
	var lbl_pass := _label("password", FONT_MAIN, 13, COLOR_MUTED)
	lbl_pass.custom_minimum_size.x = 90
	pass_row.add_child(lbl_pass)
	_password_input = _line_edit("contraseña")
	_password_input.secret = true
	_password_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_password_input.text_changed.connect(func(_t): _actualizar_proxy_sqli())
	pass_row.add_child(_password_input)
	p.add_child(pass_row)

	p.add_child(_label("PAYLOADS DISPONIBLES (click para insertar en el usuario):", FONT_BOLD, 11, COLOR_AMBER))
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 6)
	flow.add_theme_constant_override("v_separation", 6)
	for payload in _data.opciones_payload:
		var b := _button(payload, COLOR_AMBER)
		b.pressed.connect(_on_payload_option.bind(payload))
		flow.add_child(b)
	p.add_child(flow)

	var btn := _button("ENVIAR PETICIÓN HTTP", COLOR_GREEN)
	btn.pressed.connect(_on_sqli_enviar)
	p.add_child(btn)

	_respuesta_sqli = _rich(12)
	_respuesta_sqli.custom_minimum_size.y = 86
	_respuesta_sqli.text = "[color=#6b8199]> Esperando petición...[/color]"
	p.add_child(_respuesta_sqli)


func _construir_web_waf(vb: VBoxContainer) -> void:
	var p := _add_panel(vb)
	p.add_child(_label("GESTOR DE ARCHIVOS // /var/www/html", FONT_BOLD, 14, COLOR_ACCENT))
	_waf_files = _rich(12)
	_waf_files.custom_minimum_size.y = 92
	p.add_child(_waf_files)
	_refrescar_archivos_waf()

	var subir := _add_panel(vb)
	subir.add_child(_label("SUBIR ARCHIVO", FONT_BOLD, 12, COLOR_MUTED))

	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 8)
	var lbl_name := _label("filename", FONT_MAIN, 13, COLOR_MUTED)
	lbl_name.custom_minimum_size.x = 90
	name_row.add_child(lbl_name)
	_waf_file_input = _line_edit("shell.php")
	_waf_file_input.text = "shell.php"
	_waf_file_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_row.add_child(_waf_file_input)
	subir.add_child(name_row)

	subir.add_child(_label("contenido", FONT_MAIN, 12, COLOR_MUTED))
	_waf_content = _text_edit(76)
	_waf_content.text = _data.contenido_shell
	subir.add_child(_waf_content)

	var btn := _button("SUBIR ARCHIVO AL SERVIDOR", COLOR_GREEN)
	btn.pressed.connect(_on_waf_upload_web)
	subir.add_child(btn)

	var aviso := _label("El WAF inspecciona la extensión del archivo. Si el nombre es rechazado, intercepta la petición en la pestaña PROXY y ofusca el filename.", FONT_MAIN, 12, COLOR_AMBER)
	aviso.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	p.add_child(aviso)


func _construir_web_suid(vb: VBoxContainer) -> void:
	var p := _add_panel(vb)
	p.add_child(_label("AUDITORÍA EN CURSO", FONT_BOLD, 14, COLOR_ACCENT))
	var txt := _label("La aplicación web ya está comprometida. Usa la pestaña TERMINAL para auditar el sistema y escalar privilegios.", FONT_MAIN, 13, COLOR_MUTED)
	txt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	p.add_child(txt)


# ------------------------------------------------------------
# PESTAÑA PROXY
# ------------------------------------------------------------
func _construir_pagina_proxy() -> void:
	var vb := _nueva_pagina(Tab.PROXY)

	if _fase == NivelWebAuditData.Fase.TUTORIAL:
		var p := _add_panel(vb)
		p.add_child(_label("INTERCEPTOR HTTP // DEMO", FONT_BOLD, 14, COLOR_ACCENT))
		var demo := _rich(12)
		demo.text = (
			"[color=#6b8199]GET / HTTP/1.1[/color]\n" +
			"[color=#c7d5e0]Host: %s[/color]\n" +
			"[color=#c7d5e0]User-Agent: audit-lab/1.0[/color]\n\n" +
			"[color=#6b8199]El proxy te permite ver y modificar la petición antes de enviarla.[/color]"
		) % _data.host_objetivo
		p.add_child(demo)
		var btn := _button("INTERCEPTAR Y REENVIAR", COLOR_ACCENT)
		btn.pressed.connect(_on_tutorial_proxy_probe)
		p.add_child(btn)
		return

	if _fase == NivelWebAuditData.Fase.RECON_SQLI:
		var p := _add_panel(vb)
		p.add_child(_label("PROXY // PETICIÓN CONSTRUIDA", FONT_BOLD, 14, COLOR_ACCENT))
		_proxy_text = _text_edit(190)
		_proxy_text.editable = false
		p.add_child(_proxy_text)
		var btn := _button("REENVIAR PETICIÓN AL SERVIDOR", COLOR_GREEN)
		btn.pressed.connect(_on_sqli_enviar)
		p.add_child(btn)
		_actualizar_proxy_sqli()
		return

	if _fase == NivelWebAuditData.Fase.BYPASS_WAF:
		var p := _add_panel(vb)
		p.add_child(_label("INTERCEPTOR DE SUBIDA // EVADE EL WAF", FONT_BOLD, 14, COLOR_ACCENT))
		var reglas := "[color=#ffb020]REGLAS DEL WAF[/color]\n"
		for regla in _data.reglas_waf:
			reglas += "[color=#c7d5e0]• %s[/color]\n" % regla
		var info := _rich(12)
		info.text = reglas
		p.add_child(info)
		p.add_child(_separador())

		_proxy_text = _text_edit(190)
		_proxy_text.text = _crear_raw_request_waf()
		p.add_child(_proxy_text)

		var quick := HFlowContainer.new()
		quick.add_theme_constant_override("h_separation", 6)
		quick.add_theme_constant_override("v_separation", 6)
		var acciones := [
			["DOBLE EXTENSIÓN", "doble"],
			["MAYÚSCULAS .pHp", "mayus"],
			["URL ENCODE .p%68p", "encode"],
			["RESTAURAR", "restaurar"],
		]
		for accion in acciones:
			var b := _button(accion[0], COLOR_AMBER)
			b.pressed.connect(_on_waf_transformar.bind(accion[1]))
			quick.add_child(b)
		p.add_child(quick)

		var btn := _button("FORWARD / REENVIAR AL SERVIDOR", COLOR_GREEN)
		btn.pressed.connect(_on_waf_proxy_forward)
		p.add_child(btn)
		return


# ------------------------------------------------------------
# PESTAÑA TERMINAL
# ------------------------------------------------------------
func _construir_pagina_terminal() -> void:
	var vb := _nueva_pagina(Tab.TERMINAL)

	if _fase == NivelWebAuditData.Fase.RECON_SQLI:
		var p := _add_panel(vb)
		p.add_child(_label("CONSOLA DEL SERVIDOR // ACCESS LOG", FONT_BOLD, 13, COLOR_ACCENT))
		_term_log = _rich_term(220)
		p.add_child(_term_log)
		_term_append_raw("[color=#6b8199]# tail -f /var/log/apache2/access.log[/color]")
		_term_append_raw("[color=#c7d5e0]127.0.0.1 - - [lab] \"GET /login.php HTTP/1.1\" 200[/color]")
		_term_append_raw("[color=#6b8199]La terminal interactiva se habilita en fases posteriores.[/color]")
		return

	if _fase == NivelWebAuditData.Fase.PRIVESC_SUID:
		var p := _add_panel(vb)
		p.add_child(_label("TERMINAL // SESIÓN %s" % _data.usuario_inicial.to_upper(), FONT_BOLD, 13, COLOR_ACCENT))
		_term_log = _rich_term(210)
		p.add_child(_term_log)

		if not _data.tokens_comando.is_empty():
			p.add_child(_label("FICHAS DE COMANDO:", FONT_BOLD, 10, COLOR_AMBER))
			var flow := HFlowContainer.new()
			flow.add_theme_constant_override("h_separation", 5)
			flow.add_theme_constant_override("v_separation", 5)
			for token in _data.tokens_comando:
				var b := _button(token, COLOR_AMBER)
				b.pressed.connect(_insertar_token.bind(token))
				flow.add_child(b)
			p.add_child(flow)

		_construir_fila_input_terminal(p)
		return

	# Tutorial y WAF comparten la terminal interactiva.
	var panel := _add_panel(vb)
	panel.add_child(_label("TERMINAL // SESIÓN REMOTA", FONT_BOLD, 13, COLOR_ACCENT))
	_term_log = _rich_term(210)
	panel.add_child(_term_log)
	_construir_fila_input_terminal(panel)

	if _fase == NivelWebAuditData.Fase.BYPASS_WAF and not _shell_deployed:
		if _term_input:
			_term_input.editable = false
			_term_input.placeholder_text = "Sube una web shell para habilitar la terminal"
		_term_append_raw("[color=#6b8199]Esperando una web shell en /var/www/html/uploads/...[/color]")
	elif _fase == NivelWebAuditData.Fase.TUTORIAL:
		_term_append_raw("[color=#27e0c8]Escribe whoami para completar el tutorial.[/color]")
		_term_append_raw("[color=#6b8199]Comandos disponibles: whoami, id, ls, help[/color]")


func _construir_fila_input_terminal(parent: VBoxContainer) -> void:
	parent.add_child(_separador())
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_term_prompt_label = _label(_term_prompt, FONT_TERM, 18, COLOR_GREEN)
	row.add_child(_term_prompt_label)

	_term_input = _line_edit("")
	_term_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_term_input.add_theme_font_override("font", FONT_TERM)
	_term_input.add_theme_font_size_override("font_size", 18)
	_term_input.text_submitted.connect(_on_terminal_submit)
	row.add_child(_term_input)
	parent.add_child(row)


# ------------------------------------------------------------
# PESTAÑA GUÍA
# ------------------------------------------------------------
func _construir_pagina_guia() -> void:
	var vb := _nueva_pagina(Tab.GUIDE)
	var p := _add_panel(vb)
	_guide_rich = _rich(13)
	_guide_rich.custom_minimum_size.y = 230
	_guide_rich.size_flags_vertical = Control.SIZE_EXPAND_FILL
	p.add_child(_guide_rich)
	_actualizar_guia()


func _actualizar_guia() -> void:
	if not is_instance_valid(_guide_rich) or _data == null:
		return

	var txt := "[b][color=#27e0c8]%s[/color][/b]\n\n" % _data.nombre_fase
	txt += _data.briefing + "\n\n"
	txt += "[b][color=#ffb020]OBJETIVO[/color][/b]\n%s\n\n" % _data.objetivo

	if _fase == NivelWebAuditData.Fase.TUTORIAL:
		txt += "[b]PASOS DE ORIENTACIÓN[/b]\n"
		var completados := 0
		for i in range(_data.pasos_tutorial.size()):
			var paso: Dictionary = _data.pasos_tutorial[i]
			var ok: bool = _tutorial_pasos_ok[i] if i < _tutorial_pasos_ok.size() else false
			if ok:
				completados += 1
			var marca := "[color=#39ff88][x][/color]" if ok else "[color=#6b8199][ ][/color]"
			txt += "%s [b]%s[/b]\n    %s\n" % [marca, paso.get("titulo", ""), paso.get("texto", "")]
		txt += "\n[color=#27e0c8]Progreso: %d / %d[/color]\n" % [completados, _data.pasos_tutorial.size()]
	else:
		txt += "[b]CÓMO RESOLVERLO[/b]\n%s\n" % _texto_guia_fase()

	if not _data.pistas.is_empty():
		txt += "\n[b][color=#ffb020]PISTAS[/color][/b]\n"
		for pista in _data.pistas:
			txt += "• %s\n" % pista

	_guide_rich.text = txt


func _texto_guia_fase() -> String:
	match _fase:
		NivelWebAuditData.Fase.RECON_SQLI:
			return (
				"1. Abre la pestaña WEB y localiza el formulario de login.\n" +
				"2. Pulsa un payload de la lista o escríbelo en el campo usuario.\n" +
				"3. Envía la petición. Si el bypass es válido obtendrás una sesión de admin.\n" +
				"4. Revisa la pestaña PROXY para entender cómo viaja la petición."
			)
		NivelWebAuditData.Fase.BYPASS_WAF:
			return (
				"1. En WEB intenta subir shell.php: el WAF lo bloqueará.\n" +
				"2. Abre PROXY y edita el filename dentro de la petición cruda.\n" +
				"3. Usa doble extensión, mayúsculas o codificación URL para evadir el filtro.\n" +
				"4. Pulsa FORWARD. Si la shell se despliega, la terminal se habilita."
			)
		NivelWebAuditData.Fase.PRIVESC_SUID:
			return (
				"1. Lee el reporte LinPEAS de la terminal y localiza el binario SUID.\n" +
				"2. Ensambla el comando con las fichas o escríbelo manualmente.\n" +
				"3. Explota el SUID para lanzar una shell como root.\n" +
				"4. Captura la flag definitiva en /root."
			)
		_:
			return "Explora las pestañas disponibles y sigue las instrucciones."


# ============================================================
# CONFIGURACIÓN DE PESTAÑAS
# ============================================================
func _configurar_tabs() -> void:
	var disponibles: Array = []
	match _fase:
		NivelWebAuditData.Fase.PRIVESC_SUID:
			disponibles = [Tab.TERMINAL, Tab.GUIDE]
		_:
			disponibles = [Tab.WEB, Tab.PROXY, Tab.TERMINAL, Tab.GUIDE]

	for tab in _tab_buttons.keys():
		var btn: Button = _tab_buttons[tab]
		btn.visible = disponibles.has(tab)
		btn.disabled = false
		btn.modulate = Color(0.7, 0.8, 0.85, 1.0)

	if _fase == NivelWebAuditData.Fase.BYPASS_WAF and not _shell_deployed:
		if _tab_buttons.has(Tab.TERMINAL):
			_tab_buttons[Tab.TERMINAL].disabled = true
			_tab_buttons[Tab.TERMINAL].modulate = Color(0.45, 0.5, 0.55, 0.7)

	_actualizar_info_tab()


func _set_active_tab(tab: int) -> void:
	if not _pages.has(tab):
		return
	if _tab_buttons.has(tab) and _tab_buttons[tab].disabled:
		_flash("TERMINAL BLOQUEADA: despliega primero la web shell", COLOR_AMBER)
		return

	for t in _pages.keys():
		_pages[t].visible = (t == tab)
	_active_tab = tab

	for t in _tab_buttons.keys():
		var btn: Button = _tab_buttons[t]
		if t == tab:
			btn.modulate = Color(1, 1, 1, 1)
			btn.add_theme_color_override("font_color", COLOR_ACCENT)
		elif not btn.disabled:
			btn.modulate = Color(0.7, 0.8, 0.85, 1.0)
			btn.add_theme_color_override("font_color", COLOR_TEXT)

	if _fase == NivelWebAuditData.Fase.TUTORIAL:
		if tab == Tab.WEB:
			_marcar_tutorial_paso(0)
		elif tab == Tab.PROXY:
			_marcar_tutorial_paso(1)

	_actualizar_info_tab()


func _actualizar_info_tab() -> void:
	if not is_instance_valid(_lbl_tab_info):
		return
	match _active_tab:
		Tab.WEB:
			_lbl_tab_info.text = "aplicación web objetivo"
		Tab.PROXY:
			_lbl_tab_info.text = "interceptor de peticiones"
		Tab.TERMINAL:
			_lbl_tab_info.text = "shell remota"
		Tab.GUIDE:
			_lbl_tab_info.text = "briefing y pistas"


# ============================================================
# LÓGICA FASE 0 - TUTORIAL
# ============================================================
func _marcar_tutorial_paso(indice: int) -> void:
	if _fase != NivelWebAuditData.Fase.TUTORIAL:
		return
	if indice < 0 or indice >= _tutorial_pasos_ok.size():
		return
	if _tutorial_pasos_ok[indice]:
		return
	_tutorial_pasos_ok[indice] = true
	_actualizar_guia()
	_log("[TUTORIAL] Paso %d completado" % (indice + 1), COLOR_GREEN)
	_flash("PASO %d / %d COMPLETADO" % [indice + 1, _tutorial_pasos_ok.size()], COLOR_GREEN)

	if _tutorial_pasos_ok.all(func(v): return v):
		_otorgar_puntos()
		_completar_fase(
			"[color=#39ff88]ORIENTACIÓN COMPLETADA[/color]\n\n" +
			"Ya conoces las tres herramientas del laboratorio:\n" +
			"• WEB: superficie de ataque\n" +
			"• PROXY: manipulación de peticiones\n" +
			"• TERMINAL: ejecución remota\n\n" +
			"La siguiente fase comienza con un login vulnerable."
		)


func _on_tutorial_web_probe() -> void:
	if not _partida_activa:
		return
	_log("[HTTP] GET http://%s/ -> 200 OK" % _data.host_objetivo, COLOR_GREEN)
	_flash("HTTP/1.1 200 OK", COLOR_GREEN)


func _on_tutorial_proxy_probe() -> void:
	if not _partida_activa:
		return
	_log("[PROXY] Petición interceptada y reenviada sin modificaciones", COLOR_ACCENT)
	_flash("PETICIÓN REENVIADA", COLOR_ACCENT)


# ============================================================
# LÓGICA FASE 1 - SQL INJECTION
# ============================================================
func _on_payload_option(payload: String) -> void:
	if not _partida_activa:
		return
	if is_instance_valid(_username_input):
		_username_input.text = payload
		_username_input.caret_column = _username_input.text.length()
	if is_instance_valid(_password_input) and _password_input.text.is_empty():
		_password_input.text = "x"
	_actualizar_proxy_sqli()


func _actualizar_proxy_sqli() -> void:
	if not is_instance_valid(_proxy_text):
		return
	var usuario := _username_input.text if is_instance_valid(_username_input) else ""
	var clave := _password_input.text if is_instance_valid(_password_input) else ""
	_proxy_text.text = (
		"POST %s HTTP/1.1\nHost: %s\nContent-Type: application/x-www-form-urlencoded\nUser-Agent: audit-lab/1.0\n\nusername=%s&password=%s"
		% [_data.endpoint_login, _data.host_objetivo, usuario, clave]
	)


func _on_sqli_enviar() -> void:
	if not _partida_activa or _resultado_pendiente:
		return

	var usuario := _username_input.text if is_instance_valid(_username_input) else ""
	var clave := _password_input.text if is_instance_valid(_password_input) else ""
	_actualizar_proxy_sqli()

	if usuario.strip_edges().is_empty():
		_flash("El campo usuario está vacío", COLOR_AMBER)
		return

	_log("[HTTP] POST %s" % _data.endpoint_login, COLOR_CYAN)
	_log("[REQ] username=%s password=%s" % [usuario, clave], COLOR_MUTED)

	if _es_payload_sqli_valido(usuario, clave):
		if is_instance_valid(_respuesta_sqli):
			_respuesta_sqli.text = (
				"[color=#39ff88]HTTP/1.1 302 Found[/color]\n" +
				"[color=#c7d5e0]Location: /dashboard.php[/color]\n\n" +
				"[color=#39ff88]%s[/color]" % _data.respuesta_exito
			)
		_log("[HTTP] 302 Found - acceso inicial conseguido", COLOR_GREEN)
		_otorgar_puntos()
		_completar_fase(
			("[color=#39ff88]ACCESO INICIAL CONSEGUIDO[/color]\n\n" +
			"El bypass de autenticación funcionó. Has iniciado sesión como [b]%s[/b].\n\n" +
			"[color=#6b8199]Siguiente fase: evasión de WAF y persistencia.[/color]") % _data.usuario_objetivo
		)
	else:
		if is_instance_valid(_respuesta_sqli):
			_respuesta_sqli.text = (
				"[color=#ff4d5e]HTTP/1.1 401 Unauthorized[/color]\n" +
				"[color=#c7d5e0]Credenciales inválidas.[/color]\n\n" +
				"[color=#6b8199]El servidor espera un bypass clásico de autenticación.[/color]"
			)
		_log("[HTTP] 401 Unauthorized - payload rechazado", COLOR_RED)
		_penalizar()
		_flash("PAYLOAD RECHAZADO -%d PTS" % _data.penalizacion_error, COLOR_RED)


func _es_payload_sqli_valido(usuario: String, clave: String) -> bool:
	var entradas := [_normalizar(usuario), _normalizar(clave)]
	for payload in _data.payloads_validos:
		var p := _normalizar(payload)
		if p.is_empty():
			continue
		for entrada in entradas:
			if entrada == p or entrada.contains(p):
				return true
	return false


# ============================================================
# LÓGICA FASE 2 - WAF / WEB SHELL
# ============================================================
func _on_waf_upload_web() -> void:
	if not _partida_activa or _resultado_pendiente:
		return
	var nombre := _waf_file_input.text if is_instance_valid(_waf_file_input) else "shell.php"
	var contenido := _waf_content.text if is_instance_valid(_waf_content) else _data.contenido_shell
	_procesar_subida(nombre, contenido, false)


func _on_waf_proxy_forward() -> void:
	if not _partida_activa or _resultado_pendiente:
		return
	if not is_instance_valid(_proxy_text):
		return
	var crudo := _proxy_text.text
	var nombre := _extraer_filename(crudo)
	if nombre.is_empty():
		_log("[PROXY] Petición inválida: falta Content-Disposition filename", COLOR_RED)
		_flash("NO SE ENCONTRÓ filename= EN LA PETICIÓN", COLOR_RED)
		return
	_procesar_subida(nombre, crudo, true)


func _procesar_subida(nombre: String, contenido: String, desde_proxy: bool) -> void:
	var nombre_limpio := nombre.strip_edges()
	_log("[UPLOAD] filename=%s (%s)" % [nombre_limpio, "proxy" if desde_proxy else "formulario"], COLOR_CYAN)

	if nombre_limpio.is_empty():
		_flash("El nombre de archivo está vacío", COLOR_AMBER)
		return

	var evasion := _nombre_evade_waf(nombre_limpio)
	if not evasion:
		var ext := nombre_limpio.get_extension().to_lower()
		if _data.extensiones_bloqueadas.has(ext):
			_log("[WAF] 403 Forbidden - extensión .%s bloqueada" % ext, COLOR_RED)
			_flash("WAF: EXTENSIÓN .%s BLOQUEADA" % ext.to_upper(), COLOR_RED)
		else:
			_log("[WAF] 403 Forbidden - patrón de nombre no permitido", COLOR_RED)
			_flash("WAF BLOQUEÓ EL ARCHIVO", COLOR_RED)
		_penalizar()
		return

	if not contenido.contains("<?php"):
		_log("[UPLOAD] 415 Unsupported Media Type - el archivo no contiene una web shell", COLOR_RED)
		_flash("EL ARCHIVO NO CONTIENE <?php ?>", COLOR_RED)
		_penalizar()
		return

	_desplegar_shell(nombre_limpio)


func _nombre_evade_waf(nombre: String) -> bool:
	if not _data.waf_activo:
		return true

	var nombre_exacto := nombre.strip_edges()
	if not _data.nombres_archivo_validos.is_empty():
		for valido in _data.nombres_archivo_validos:
			if nombre_exacto == valido.strip_edges():
				return true
		return false

	var ext := nombre.get_extension().to_lower()
	return not _data.extensiones_bloqueadas.has(ext)


func _desplegar_shell(nombre: String) -> void:
	_shell_deployed = true
	_nombre_shell_actual = nombre
	_data.nombre_shell_desplegada = nombre
	_log("[UPLOAD] 200 OK - %s desplegada en /var/www/html/uploads/" % nombre, COLOR_GREEN)
	_refrescar_archivos_waf()
	_actualizar_flag_sidebar()
	_habilitar_terminal_waf()
	_otorgar_puntos()
	_completar_fase(
		"[color=#39ff88]WEB SHELL DESPLEGADA[/color]\n\n" +
		"El WAF aceptó el nombre [b]%s[/b] y la shell quedó accesible en:\n" % nombre +
		"[color=#27e0c8]http://%s/uploads/%s?cmd=id[/color]\n\n" % [_data.host_objetivo, nombre] +
		"[color=#6b8199]Persistencia conseguida. La terminal remota ya está disponible.[/color]"
	)


func _habilitar_terminal_waf() -> void:
	if _tab_buttons.has(Tab.TERMINAL):
		_tab_buttons[Tab.TERMINAL].disabled = false
		_tab_buttons[Tab.TERMINAL].modulate = Color(0.7, 0.8, 0.85, 1.0)
	if is_instance_valid(_term_input):
		_term_input.editable = true
		_term_input.placeholder_text = ""
	_term_prompt = "%s@target:/var/www/html$" % _data.usuario_inicial
	if is_instance_valid(_term_prompt_label):
		_term_prompt_label.text = _term_prompt
	if is_instance_valid(_term_log):
		_term_append_raw("[color=#39ff88]Conexión establecida con la web shell.[/color]")
		_term_append_raw("[color=#6b8199]Prueba: id, whoami, ls[/color]")


func _refrescar_archivos_waf() -> void:
	if not is_instance_valid(_waf_files):
		return
	var txt := "[color=#6b8199]/var/www/html[/color]\n"
	txt += "[color=#27e0c8]index.php[/color]\n"
	txt += "[color=#27e0c8]login.php[/color]\n"
	txt += "[color=#6b8199]uploads/[/color]\n"
	if _shell_deployed:
		txt += "  [color=#39ff88]%s  <-- shell activa[/color]\n" % _nombre_shell_actual
	else:
		txt += "  [color=#6b8199](vacío)[/color]\n"
	_waf_files.text = txt


func _on_waf_transformar(tipo: String) -> void:
	if not is_instance_valid(_proxy_text):
		return
	var crudo := _proxy_text.text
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

	_proxy_text.text = _reemplazar_filename(crudo, nuevo)
	_log("[PROXY] filename modificado -> %s" % nuevo, COLOR_AMBER)


func _crear_raw_request_waf() -> String:
	return (
		"POST /upload.php HTTP/1.1\n" +
		"Host: %s\n" % _data.host_objetivo +
		"User-Agent: audit-lab/1.0\n" +
		"Content-Type: multipart/form-data; boundary=----LabBoundary\n\n" +
		"------LabBoundary\n" +
		"Content-Disposition: form-data; name=\"file\"; filename=\"shell.php\"\n" +
		"Content-Type: application/x-php\n\n" +
		"%s\n" % _data.contenido_shell +
		"------LabBoundary--"
	)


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


# ============================================================
# LÓGICA FASE 3 - LINPEAS / SUID
# ============================================================
func _emitir_linpeas() -> void:
	if _fase != NivelWebAuditData.Fase.PRIVESC_SUID:
		return
	await get_tree().create_timer(0.25, false).timeout
	if not _partida_activa or not is_instance_valid(_term_log):
		return

	_term_append_raw("[color=#6b8199]%s@target:~$ ./linpeas.sh --fast[/color]" % _data.usuario_inicial)
	await get_tree().create_timer(0.35, false).timeout

	for linea in _data.lineas_linpeas:
		if not _partida_activa or not is_instance_valid(_term_log):
			return
		_term_append_raw(linea)
		await get_tree().create_timer(0.16, false).timeout

	if not _partida_activa or not is_instance_valid(_term_log):
		return
	_term_append_raw("[color=#39ff88][+] Reporte completado. Analiza los binarios SUID.[/color]")


func _insertar_token(token: String) -> void:
	if not is_instance_valid(_term_input) or not _term_input.editable:
		return
	var actual := _term_input.text.strip_edges()
	_term_input.text = (actual + " " + token).strip_edges()
	_term_input.grab_focus()
	_term_input.caret_column = _term_input.text.length()


func _on_terminal_submit(texto: String) -> void:
	if not _partida_activa or not is_instance_valid(_term_input):
		return
	var comando := texto.strip_edges()
	_term_input.text = ""
	if comando.is_empty():
		return

	_term_append("%s %s" % [_term_prompt, comando], COLOR_TEXT)

	match _fase:
		NivelWebAuditData.Fase.TUTORIAL:
			_ejecutar_comando_tutorial(comando)
		NivelWebAuditData.Fase.BYPASS_WAF:
			_ejecutar_comando_waf(comando)
		NivelWebAuditData.Fase.PRIVESC_SUID:
			_ejecutar_comando_suid(comando)
		_:
			_term_append("Terminal no disponible en esta fase.", COLOR_MUTED)


func _ejecutar_comando_tutorial(comando: String) -> void:
	var base := comando.split(" ", false)[0].to_lower()
	match base:
		"whoami":
			_term_append(_data.usuario_inicial, COLOR_GREEN)
			_marcar_tutorial_paso(2)
		"id":
			_term_append("uid=33(www-data) gid=33(www-data) groups=33(www-data)", COLOR_TEXT)
		"ls":
			_term_append("index.php  login.php  robots.txt  uploads/", COLOR_TEXT)
		"help":
			_term_append("Comandos de orientación: whoami, id, ls, help", COLOR_ACCENT)
		_:
			_term_append("comando no reconocido. Prueba: whoami, id, ls, help", COLOR_AMBER)


func _ejecutar_comando_waf(comando: String) -> void:
	if not _shell_deployed:
		_term_append("La shell aún no está desplegada.", COLOR_RED)
		return
	var base := comando.split(" ", false)[0].to_lower()
	match base:
		"id":
			_term_append("uid=33(www-data) gid=33(www-data) groups=33(www-data)", COLOR_TEXT)
		"whoami":
			_term_append(_data.usuario_inicial, COLOR_GREEN)
		"ls":
			_term_append("index.php  login.php  uploads/  %s" % _nombre_shell_actual, COLOR_TEXT)
		"pwd":
			_term_append("/var/www/html", COLOR_TEXT)
		"help":
			_term_append("Shell remota activa. Comandos: id, whoami, ls, pwd", COLOR_ACCENT)
		_:
			_term_append("sh: %s: command not found" % base, COLOR_AMBER)


func _ejecutar_comando_suid(comando: String) -> void:
	var normalizado := _normalizar_comando(comando)
	for valido in _data.comandos_explotacion:
		if normalizado == _normalizar_comando(valido):
			_ejecutar_escalada_suid(comando)
			return

	if comando.contains(_data.binario_vulnerable) or comando.contains(_data.binario_vulnerable.get_file()):
		_term_append("El binario es SUID, pero necesitas lanzar una shell con -exec /bin/sh -p.", COLOR_AMBER)
	else:
		_term_append("Comando no válido. Lee el reporte SUID y usa las fichas de comando.", COLOR_RED)
	_penalizar()
	_flash("COMANDO INCORRECTO -%d PTS" % _data.penalizacion_error, COLOR_RED)


func _ejecutar_escalada_suid(_comando: String) -> void:
	_es_root = true
	_term_prompt = "root@target:~#"
	if is_instance_valid(_term_prompt_label):
		_term_prompt_label.text = _term_prompt

	_term_append("[color=#6b8199]# shell lanzada a través del SUID[/color]", COLOR_MUTED)
	_term_append("uid=0(root) gid=0(root) groups=0(root)", COLOR_GREEN)
	_term_append("cat /root/root.txt", COLOR_TEXT)
	_term_append(_data.flag_root, COLOR_AMBER)
	_log("[ROOT] Escalada de privilegios completada", COLOR_GREEN)

	if is_instance_valid(_lbl_user):
		_lbl_user.text = "user: root"
	_actualizar_flag_sidebar()
	_otorgar_puntos()
	_completar_fase(
		"[color=#39ff88]ROOT OBTENIDO[/color]\n\n" +
		"Has explotado el binario SUID [b]%s[/b] y capturado la flag:\n\n" % _data.binario_vulnerable +
		"[color=#ffb020][b]%s[/b][/color]" % _data.flag_root
	)


# ============================================================
# COMPLETADO / PUNTUACIÓN
# ============================================================
func _otorgar_puntos() -> void:
	_puntos = max(0, _data.puntos_por_acierto - _penalizacion)
	_emitir_puntos()
	_actualizar_status()


func _penalizar() -> void:
	_penalizacion += max(0, _data.penalizacion_error)
	_actualizar_status()


func _emitir_puntos() -> void:
	if EventBus.has_signal("puntos_actualizados"):
		EventBus.puntos_actualizados.emit(_puntos)


func _completar_fase(mensaje: String) -> void:
	if _resultado_pendiente or _completado_emitido:
		return
	_resultado_pendiente = true
	_lbl_result_body.text = mensaje
	_lbl_result_title.text = "FASE COMPLETADA"
	_result_overlay.show()
	_btn_completar_fase.grab_focus()
	_log("[OK] Fase completada. Puntos: %d" % _puntos, COLOR_GREEN)


func _flash(texto: String, color: Color) -> void:
	if not is_instance_valid(_feedback_overlay) or not is_instance_valid(_lbl_feedback):
		return
	_feedback_token += 1
	var token := _feedback_token
	_lbl_feedback.text = texto
	_lbl_feedback.add_theme_color_override("font_color", color)
	_feedback_overlay.show()
	_feedback_overlay.modulate = Color(1, 1, 1, 0)

	var tween_in := create_tween().set_parallel(true).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween_in.tween_property(_feedback_overlay, "modulate:a", 1.0, 0.2)
	tween_in.tween_property(_feedback_overlay, "scale", Vector2.ONE, 0.2)

	await get_tree().create_timer(1.4, false).timeout
	if token != _feedback_token or _resultado_pendiente:
		return

	var tween_out := create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tween_out.tween_property(_feedback_overlay, "modulate:a", 0.0, 0.2)
	tween_out.tween_property(_feedback_overlay, "scale", Vector2(0.9, 0.9), 0.2)
	tween_out.finished.connect(func():
		if token == _feedback_token and is_instance_valid(_feedback_overlay):
			_feedback_overlay.hide()
			_feedback_overlay.scale = Vector2.ONE
	)


# ============================================================
# ESTADO / UI AUXILIAR
# ============================================================
func _actualizar_sidebar() -> void:
	if _data == null:
		return
	_lbl_fase.text = "FASE %d / 3" % int(_fase)
	_lbl_fase_nombre.text = _data.nombre_fase.to_upper()
	_lbl_briefing.text = _data.briefing
	_lbl_objetivo.text = _data.objetivo
	_lbl_host.text = "target: %s" % _data.host_objetivo
	_lbl_user.text = "user: %s" % _data.usuario_inicial

	var pistas := ""
	for pista in _data.pistas:
		pistas += "• %s\n" % pista
	_lbl_pista.text = pistas
	_actualizar_flag_sidebar()


func _actualizar_flag_sidebar() -> void:
	if not is_instance_valid(_lbl_flag) or _data == null:
		return
	match _fase:
		NivelWebAuditData.Fase.TUTORIAL:
			_lbl_flag.text = "N/A"
		NivelWebAuditData.Fase.RECON_SQLI:
			_lbl_flag.text = "SESIÓN: pendiente"
		NivelWebAuditData.Fase.BYPASS_WAF:
			_lbl_flag.text = "SHELL: desplegada" if _shell_deployed else "SHELL: pendiente"
		NivelWebAuditData.Fase.PRIVESC_SUID:
			_lbl_flag.text = _data.flag_root if _es_root else "FLAG: ???"


func _actualizar_status() -> void:
	if is_instance_valid(_lbl_points):
		_lbl_points.text = "PTS: %d   |   PEN: -%d" % [_puntos, _penalizacion]
	if is_instance_valid(_lbl_status):
		var usuario := "root" if _es_root else _data.usuario_inicial
		var modo := "MARCO" if _controlado_por_frame else "STANDALONE"
		_lbl_status.text = "%s   |   FASE: %s   |   USER: %s   |   TARGET: %s" % [
			modo,
			_data.nombre_fase.to_upper() if _data else "N/A",
			usuario,
			_data.host_objetivo if _data else "N/A",
		]


func _limpiar_terminal_refs() -> void:
	_term_log = null
	_term_input = null
	_term_prompt_label = null
	_respuesta_sqli = null
	_username_input = null
	_password_input = null
	_proxy_text = null
	_waf_file_input = null
	_waf_content = null
	_waf_files = null
	_guide_rich = null


func _log(texto: String, color: Color = COLOR_TEXT) -> void:
	if not is_instance_valid(_log_text):
		print(texto)
		return
	_log_text.append_text("[color=#%s]%s[/color]\n" % [color.to_html(false), _escapar_bbcode(texto)])


func _term_append(texto: String, color: Color = COLOR_TEXT) -> void:
	if not is_instance_valid(_term_log):
		return
	_term_log.append_text("[color=#%s]%s[/color]\n" % [color.to_html(false), _escapar_bbcode(texto)])


func _term_append_raw(bbcode: String) -> void:
	if not is_instance_valid(_term_log):
		return
	_term_log.append_text(bbcode + "\n")


# ============================================================
# HELPERS DE CONSTRUCCIÓN
# ============================================================
func _add_panel(parent: VBoxContainer, pad: int = 10) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _sb(COLOR_PANEL, COLOR_BORDER, 1, 6))
	parent.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", pad)
	margin.add_theme_constant_override("margin_top", pad)
	margin.add_theme_constant_override("margin_right", pad)
	margin.add_theme_constant_override("margin_bottom", pad)
	panel.add_child(margin)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 7)
	margin.add_child(vb)
	return vb


func _label(texto: String, font: Font, tamano: int, color: Color) -> Label:
	var lbl := Label.new()
	lbl.text = texto
	lbl.add_theme_font_override("font", font)
	lbl.add_theme_font_size_override("font_size", tamano)
	lbl.add_theme_color_override("font_color", color)
	return lbl


func _rich(tamano: int = 12) -> RichTextLabel:
	var rt := RichTextLabel.new()
	rt.bbcode_enabled = true
	rt.fit_content = true
	rt.scroll_active = false
	rt.add_theme_font_override("normal_font", FONT_MAIN)
	rt.add_theme_font_size_override("normal_font_size", tamano)
	rt.add_theme_color_override("default_color", COLOR_TEXT)
	rt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return rt


func _rich_term(alto: int = 200) -> RichTextLabel:
	var rt := RichTextLabel.new()
	rt.bbcode_enabled = true
	rt.fit_content = false
	rt.scroll_active = true
	rt.scroll_following = true
	rt.custom_minimum_size.y = alto
	rt.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rt.add_theme_font_override("normal_font", FONT_TERM)
	rt.add_theme_font_size_override("normal_font_size", 18)
	rt.add_theme_color_override("default_color", COLOR_TEXT)
	rt.add_theme_stylebox_override("normal", _sb(Color("#071017"), COLOR_BORDER, 1, 4, 8))
	return rt


func _button(texto: String, color: Color = COLOR_ACCENT) -> Button:
	var btn := Button.new()
	btn.text = texto
	btn.custom_minimum_size.y = 30
	btn.add_theme_font_override("font", FONT_BOLD)
	btn.add_theme_font_size_override("font_size", 11)
	btn.add_theme_color_override("font_color", color)
	btn.add_theme_color_override("font_hover_color", color.lightened(0.18))
	btn.add_theme_color_override("font_pressed_color", color)
	btn.add_theme_stylebox_override("normal", _sb(COLOR_PANEL_ALT, COLOR_BORDER, 1, 5, 7))
	btn.add_theme_stylebox_override("hover", _sb(COLOR_BORDER.darkened(0.55), color, 1, 5, 7))
	btn.add_theme_stylebox_override("pressed", _sb(COLOR_BORDER.darkened(0.7), color, 1, 5, 7))
	btn.add_theme_stylebox_override("disabled", _sb(Color("#0a1117"), Color("#243442"), 1, 5, 7))
	return btn


func _line_edit(placeholder: String) -> LineEdit:
	var le := LineEdit.new()
	le.placeholder_text = placeholder
	le.add_theme_font_override("font", FONT_MAIN)
	le.add_theme_font_size_override("font_size", 13)
	le.add_theme_color_override("font_color", COLOR_TEXT)
	le.add_theme_color_override("font_placeholder_color", COLOR_MUTED)
	le.add_theme_color_override("caret_color", COLOR_ACCENT)
	le.add_theme_stylebox_override("normal", _sb(Color("#071017"), COLOR_BORDER, 1, 4, 7))
	le.add_theme_stylebox_override("focus", _sb(Color("#0a1c25"), COLOR_ACCENT, 1, 4, 7))
	return le


func _text_edit(alto: int) -> TextEdit:
	var te := TextEdit.new()
	te.custom_minimum_size.y = alto
	te.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	te.scroll_fit_content_height = false
	te.add_theme_font_override("font", FONT_MAIN)
	te.add_theme_font_size_override("font_size", 12)
	te.add_theme_color_override("font_color", COLOR_TEXT)
	te.add_theme_color_override("caret_color", COLOR_ACCENT)
	te.add_theme_stylebox_override("normal", _sb(Color("#071017"), COLOR_BORDER, 1, 4, 8))
	te.add_theme_stylebox_override("focus", _sb(Color("#0a1c25"), COLOR_ACCENT, 1, 4, 8))
	return te


func _separador() -> HSeparator:
	var sep := HSeparator.new()
	sep.add_theme_constant_override("separation", 8)
	return sep


func _sb(bg: Color, border: Color, width: int = 1, radius: int = 6, pad: int = 0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(width)
	sb.set_corner_radius_all(radius)
	if pad > 0:
		sb.content_margin_left = pad
		sb.content_margin_right = pad
		sb.content_margin_top = max(2, pad - 3)
		sb.content_margin_bottom = max(2, pad - 3)
	return sb


# ============================================================
# HELPERS DE TEXTO
# ============================================================
func _normalizar(texto: String) -> String:
	var t := texto.to_lower().replace("\t", " ").strip_edges()
	while t.contains("  "):
		t = t.replace("  ", " ")
	return t


func _normalizar_comando(texto: String) -> String:
	return _normalizar(texto).trim_suffix(";").strip_edges()


func _escapar_bbcode(texto: String) -> String:
	return texto.replace("[", "[lb]")
