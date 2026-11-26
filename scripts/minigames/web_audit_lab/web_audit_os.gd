extends Control

signal minijuego_completado(puntos: int)

const RUTA_NIVEL_FALLBACK := "res://scripts/data/web_audit_levels/nivel_1_recon_sqli.tres"

const FASE_TUTORIAL := 0
const FASE_SQLI := 1
const FASE_XSS := 2
const FASE_PRIVESC := 3

const PASO_SQLI_LOGIN := 0
const PASO_SQLI_DUMP := 1
const PASO_XSS_UPLOAD := 0
const PASO_XSS_COOKIE := 1
const PASO_XSS_ADMIN := 2

const FONT_MAIN := preload("res://assets/fonts/RobotoMono-Regular.ttf")
const FONT_BOLD := preload("res://assets/fonts/RobotoMono-Bold.ttf")
const FONT_TERM := preload("res://assets/fonts/VT323-Regular.ttf")

const COLOR_BG := Color("#071018")
const COLOR_BG_ALT := Color("#09141d")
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

const APP_SCENES := {
	"browser": preload("res://scenes/minigames/web_audit_lab/apps/BrowserApp.tscn"),
	"proxy": preload("res://scenes/minigames/web_audit_lab/apps/ProxyApp.tscn"),
	"terminal": preload("res://scenes/minigames/web_audit_lab/apps/TerminalApp.tscn"),
}

var _data: NivelWebAuditData
var _config: Dictionary = {}
var _controlado_por_frame: bool = false
var _partida_activa: bool = false
var _completado_emitido: bool = false
var _resultado_pendiente: bool = false
var _puntos_otorgados: bool = false
var _puntos: int = 0
var _penalizacion: int = 0
var _fase: int = FASE_TUTORIAL
var _tiempo_restante: float = 0.0
var _tiempo_standalone: float = 0.0
var _es_root: bool = false
var _nombre_shell_actual: String = ""
var _ultima_peticion: String = ""
var _tutorial_pasos: Array[bool] = [false, false, false]
var _feedback_token: int = 0

var _sesion_iniciada: bool = false
var _dump_obtenido: bool = false
var _resultado_dump: String = ""
var _svg_publicado: bool = false
var _cookie_robada: bool = false
var _cookie_capturada: String = ""
var _cookie_admin: bool = false
var _cookie_actual: String = ""
var _network_log: Array[String] = []

var _ventanas: Dictionary = {}

var _lbl_host: Label
var _lbl_fase: Label
var _lbl_objetivo: Label
var _lbl_timer: Label
var _lbl_score: Label
var _lbl_status: Label
var _lbl_clock: Label
var _lbl_ventana: Label
var _workspace: Control
var _taskbar_ventanas: HBoxContainer
var _ventana_activa: String = ""
var _toast: PanelContainer
var _lbl_toast: Label
var _result_overlay: Control
var _lbl_result_body: RichTextLabel
var _guide_overlay: Control
var _guide_body: RichTextLabel

func _ready() -> void:
	_construir_escritorio()
	_actualizar_labels()
	get_tree().create_timer(0.2).timeout.connect(_comprobar_standalone)

func _process(delta: float) -> void:
	if is_instance_valid(_lbl_clock):
		_lbl_clock.text = Time.get_time_string_from_system()

	if not _partida_activa:
		return

	_tiempo_restante = max(0.0, _tiempo_restante - delta)
	if is_instance_valid(_lbl_timer):
		_lbl_timer.text = "⏱ %02d:%02d" % [int(floor(_tiempo_restante / 60.0)), int(_tiempo_restante) % 60]

	if _tiempo_restante <= 0.0:
		_partida_activa = false
		if not _controlado_por_frame and not _completado_emitido:
			_emitir_completado()

func _comprobar_standalone() -> void:
	if _controlado_por_frame or _partida_activa:
		return
	_iniciar_con_data(_cargar_fallback())

func _cargar_fallback() -> NivelWebAuditData:
	var recurso = load(RUTA_NIVEL_FALLBACK)
	if recurso is NivelWebAuditData:
		return recurso
	return NivelWebAuditData.new()

func inicializar_minijuego(data: Resource) -> void:
	_controlado_por_frame = true
	var datos := data as NivelWebAuditData
	if datos == null:
		datos = _cargar_fallback()
	_iniciar_con_data(datos)

func detener_partida() -> void:
	_partida_activa = false
	if is_instance_valid(_result_overlay):
		_result_overlay.hide()
	if is_instance_valid(_guide_overlay):
		_guide_overlay.hide()

func get_assistant_state() -> Dictionary:
	var progreso: Array[bool] = []
	match _fase:
		FASE_SQLI:
			progreso = [_sesion_iniciada, _dump_obtenido]
		FASE_XSS:
			progreso = [_svg_publicado, _cookie_admin, _resultado_pendiente]
		FASE_PRIVESC:
			progreso = [_es_root]
		_:
			progreso = []
	var flag_actual := ""
	if _data:
		if _fase == FASE_SQLI and _dump_obtenido:
			flag_actual = _data.flag_sql
		elif _fase == FASE_XSS and _cookie_admin:
			flag_actual = _data.flag_cookie
		elif _fase == FASE_PRIVESC and _es_root:
			flag_actual = _data.flag_root
	return {
		"minijuego": "web_audit_lab",
		"fase": _fase,
		"nombre_fase": _data.nombre_fase if _data else "",
		"puntos": _puntos,
		"penalizacion": _penalizacion,
		"objetivo": _data.objetivo if _data else "",
		"estado": "completada" if _resultado_pendiente else ("en_curso" if _partida_activa else "detenida"),
		"progreso": progreso,
		"flag": flag_actual,
	}

func _iniciar_con_data(datos: NivelWebAuditData) -> void:
	_data = datos
	_fase = int(_data.fase)
	_partida_activa = true
	_completado_emitido = false
	_resultado_pendiente = false
	_puntos_otorgados = false
	_puntos = 0
	_penalizacion = 0
	_tiempo_restante = _data.tiempo_limite if _data.tiempo_limite > 0.0 else 120.0
	_tiempo_standalone = _tiempo_restante
	_es_root = false
	_nombre_shell_actual = ""
	_ultima_peticion = ""
	_tutorial_pasos = [false, false, false]
	_sesion_iniciada = false
	_dump_obtenido = false
	_resultado_dump = ""
	_svg_publicado = false
	_cookie_robada = false
	_cookie_capturada = ""
	_cookie_admin = false
	_cookie_actual = ""
	_network_log = []
	_config = _construir_config()
	_limpiar_ventanas()
	_actualizar_labels()
	if is_instance_valid(_result_overlay):
		_result_overlay.hide()
	if is_instance_valid(_guide_overlay):
		_guide_overlay.hide()
	_notificar("Laboratorio iniciado: %s" % _data.nombre_fase, COLOR_ACCENT)
	call_deferred("_abrir_app_inicial")

func _abrir_app_inicial() -> void:
	if not _partida_activa:
		return
	if _fase == FASE_PRIVESC:
		abrir_app("terminal")
	else:
		abrir_app("browser")

func _construir_config() -> Dictionary:
	return {
		"fase": _fase,
		"nombre_fase": _data.nombre_fase,
		"host": _data.host_objetivo,
		"usuario_inicial": _data.usuario_inicial,
		"endpoint_login": _data.endpoint_login,
		"usuario_objetivo": _data.usuario_objetivo,
		"opciones_payload_login": _data.opciones_payload_login,
		"payloads_login_validos": _data.payloads_login_validos,
		"respuesta_login": _data.respuesta_login,
		"endpoint_busqueda": _data.endpoint_busqueda,
		"parametro_busqueda": _data.parametro_busqueda,
		"opciones_payload_dump": _data.opciones_payload_dump,
		"payloads_dump_validos": _data.payloads_dump_validos,
		"filas_dump": _data.filas_dump,
		"flag_sql": _data.flag_sql,
		"respuesta_dump": _data.respuesta_dump,
		"endpoint_perfil": _data.endpoint_perfil,
		"endpoint_admin": _data.endpoint_admin,
		"endpoint_colector": _data.endpoint_colector,
		"archivo_svg": _data.archivo_svg,
		"contenido_svg": _data.contenido_svg,
		"payloads_xss": _data.payloads_xss,
		"payloads_xss_validos": _data.payloads_xss_validos,
		"nombre_cookie": _data.nombre_cookie,
		"cookie_victima": _data.cookie_victima,
		"cookie_admin": _data.cookie_admin,
		"flag_cookie": _data.flag_cookie,
		"respuesta_admin": _data.respuesta_admin,
		"binario_vulnerable": _data.binario_vulnerable,
		"lineas_linpeas": _data.lineas_linpeas,
		"comandos_explotacion": _data.comandos_explotacion,
		"tokens_comando": _data.tokens_comando,
		"flag_root": _data.flag_root,
		"briefing": _data.briefing,
		"objetivo": _data.objetivo,
		"pistas": _data.pistas,
		"pasos_tutorial": _data.pasos_tutorial,
		"peticion_inicial": _construir_peticion_inicial(),
	}

func _config_para_app(id_app: String) -> Dictionary:
	var cfg := _config.duplicate(true)
	cfg["sesion_iniciada"] = _sesion_iniciada
	cfg["dump_obtenido"] = _dump_obtenido
	cfg["resultado_dump"] = _resultado_dump
	cfg["svg_publicado"] = _svg_publicado
	cfg["cookie_robada"] = _cookie_robada
	cfg["cookie_capturada"] = _cookie_capturada
	cfg["cookie_admin"] = _cookie_admin
	cfg["cookie_actual"] = _cookie_actual
	cfg["es_root"] = _es_root
	cfg["network_log"] = _network_log.duplicate()
	if id_app == "terminal":
		cfg["peticion_inicial"] = ""
	return cfg

func _construir_peticion_inicial() -> String:
	if not _ultima_peticion.is_empty():
		return _ultima_peticion
	match _fase:
		FASE_TUTORIAL:
			return "GET / HTTP/1.1\nHost: %s\nUser-Agent: audit-lab/1.0\n\n" % _data.host_objetivo
		FASE_SQLI:
			return (
				"POST %s HTTP/1.1\nHost: %s\nContent-Type: application/x-www-form-urlencoded\nUser-Agent: audit-lab/1.0\n\nusername=admin&password=x"
				% [_data.endpoint_login, _data.host_objetivo]
			)
		FASE_XSS:
			return _crear_raw_request_svg(_data.archivo_svg, _data.contenido_svg)
		_:
			return ""

func _crear_raw_request_svg(nombre: String, contenido: String) -> String:
	return (
		"POST %s HTTP/1.1\n" % _data.endpoint_perfil +
		"Host: %s\n" % _data.host_objetivo +
		"User-Agent: audit-lab/1.0\n" +
		"Content-Type: multipart/form-data; boundary=----LabBoundary\n\n" +
		"------LabBoundary\n" +
		"Content-Disposition: form-data; name=\"avatar\"; filename=\"%s\"\n" % nombre +
		"Content-Type: image/svg+xml\n\n" +
		"%s\n" % contenido +
		"------LabBoundary--"
	)

func get_peticion_actual() -> String:
	if not _ultima_peticion.is_empty():
		return _ultima_peticion
	return _construir_peticion_inicial()

func _actualizar_apps() -> void:
	for id in _ventanas.keys():
		var app = _ventanas[id]
		if is_instance_valid(app) and app.has_method("actualizar_estado"):
			app.actualizar_estado(_config_para_app(str(id)))

# ============================================================
# APLICACIONES / VENTANAS
# ============================================================
func abrir_app(id_app: String) -> void:
	if not _partida_activa:
		return
	if _ventanas.has(id_app) and is_instance_valid(_ventanas[id_app]):
		_focus_app(id_app)
		return
	if not APP_SCENES.has(id_app):
		return

	var escena: PackedScene = APP_SCENES[id_app]
	var app := escena.instantiate() as Control
	_workspace.add_child(app)
	app.position = Vector2(26, 18)
	app.connect("closed", Callable(self, "_on_app_closed").bind(id_app))
	app.connect("minimized", Callable(self, "_on_app_minimized").bind(id_app))
	if app.has_signal("focused"):
		app.connect("focused", Callable(self, "_on_app_focused").bind(id_app))
	if app.has_method("inicializar_app"):
		app.inicializar_app(_config_para_app(id_app), self)
	_ventanas[id_app] = app
	if app.has_method("maximizar"):
		app.maximizar()
	_marcar_ventana_activa(id_app)
	_marcar_app_abierta(id_app)
	_notificar("%s iniciado" % id_app.to_upper(), COLOR_ACCENT)

func _focus_app(id_app: String) -> void:
	if not _ventanas.has(id_app):
		return
	var app = _ventanas[id_app]
	if not is_instance_valid(app):
		return
	if app.has_method("enfocar_ventana"):
		app.enfocar_ventana()
	_marcar_ventana_activa(id_app)

func _on_app_focused(id_app: String) -> void:
	_marcar_ventana_activa(id_app)

func _on_app_minimized(id_app: String) -> void:
	if _ventana_activa == id_app:
		_ventana_activa = ""
	_actualizar_taskbar_ventanas()

func _on_app_closed(id_app: String) -> void:
	if _ventanas.has(id_app):
		var app = _ventanas[id_app]
		_ventanas.erase(id_app)
		if is_instance_valid(app):
			app.queue_free()
	if _ventana_activa == id_app:
		_ventana_activa = ""
	_actualizar_taskbar_ventanas()

func _limpiar_ventanas() -> void:
	for id in _ventanas.keys():
		var app = _ventanas[id]
		if is_instance_valid(app):
			app.queue_free()
	_ventanas.clear()
	_ventana_activa = ""
	_actualizar_taskbar_ventanas()

func _marcar_ventana_activa(id_app: String) -> void:
	_ventana_activa = id_app
	for clave in _ventanas.keys():
		var app = _ventanas[clave]
		if is_instance_valid(app) and app.has_method("marcar_activa"):
			app.marcar_activa(str(clave) == id_app)
	_actualizar_taskbar_ventanas()

func _actualizar_taskbar_ventanas() -> void:
	if is_instance_valid(_lbl_ventana):
		_lbl_ventana.text = str(_info_app(_ventana_activa)["nombre"]) if _ventanas.has(_ventana_activa) else ""
	if not is_instance_valid(_taskbar_ventanas):
		return
	for child in _taskbar_ventanas.get_children():
		_taskbar_ventanas.remove_child(child)
		child.queue_free()
	for id in _ventanas.keys():
		var info := _info_app(str(id))
		var btn := _button("%s %s" % [str(info["icono"]), str(info["nombre"])], info["color"], 28)
		btn.toggle_mode = true
		btn.button_pressed = str(id) == _ventana_activa
		btn.tooltip_text = "Enfocar %s" % str(info["titulo"])
		btn.add_theme_font_size_override("font_size", 10)
		btn.pressed.connect(_focus_app.bind(str(id)))
		_taskbar_ventanas.add_child(btn)

func _info_app(id_app: String) -> Dictionary:
	match id_app:
		"browser":
			return {"icono": "🌐", "nombre": "BROWSER", "titulo": "NexusCorp Portal", "color": COLOR_CYAN}
		"proxy":
			return {"icono": "🛡", "nombre": "PROXY", "titulo": "HTTP Interceptor", "color": COLOR_AMBER}
		"terminal":
			return {"icono": ">_", "nombre": "TERMINAL", "titulo": "SSH Session", "color": COLOR_GREEN}
		_:
			return {"icono": "▣", "nombre": "APP", "titulo": "Aplicación", "color": COLOR_TEXT}

func _marcar_app_abierta(id_app: String) -> void:
	if _fase != FASE_TUTORIAL:
		return
	if id_app == "browser":
		_marcar_tutorial_paso(0)
	elif id_app == "proxy":
		_marcar_tutorial_paso(1)

func _marcar_tutorial_paso(indice: int) -> void:
	if _fase != FASE_TUTORIAL or indice < 0 or indice >= _tutorial_pasos.size():
		return
	if _tutorial_pasos[indice]:
		return
	_tutorial_pasos[indice] = true
	_notificar("Tutorial: paso %d / 3 completado" % (indice + 1), COLOR_GREEN)
	if _tutorial_pasos.all(func(v): return v):
		_otorgar_puntos()
		_completar_fase(
			"[color=#39ff88]ORIENTACIÓN COMPLETADA[/color]\n\n" +
			"Ya conoces las tres herramientas del laboratorio:\n" +
			"• BROWSER: superficie de ataque\n" +
			"• PROXY: manipulación de peticiones\n" +
			"• TERMINAL: ejecución remota\n\n" +
			"La siguiente fase comienza con un login vulnerable."
		)

# ============================================================
# API PARA LAS APLICACIONES
# ============================================================
func notificar(texto: String, color: Color = COLOR_TEXT) -> void:
	_notificar(texto, color)

func solicitar_probe_web() -> Dictionary:
	if _fase == FASE_TUTORIAL:
		_marcar_tutorial_paso(0)
	var respuesta := (
		"[color=#39ff88]HTTP/1.1 200 OK[/color]\n" +
		"[color=#c7d5e0]Server: Apache/2.4.52 (Ubuntu)[/color]\n" +
		"[color=#c7d5e0]X-Powered-By: PHP/8.1.2[/color]\n\n" +
		"[color=#27e0c8]index.php[/color]  [color=#27e0c8]login.php[/color]  [color=#6b8199]robots.txt[/color]"
	)
	return {"ok": true, "status": "HTTP/1.1 200 OK", "respuesta": respuesta}

func solicitar_login(usuario: String, clave: String) -> Dictionary:
	if not _partida_activa or _resultado_pendiente:
		return {"ok": false, "status": "HTTP/1.1 000", "respuesta": "[color=#ff4d5e]La fase ya terminó.[/color]"}
	if _fase != FASE_SQLI:
		return {"ok": false, "status": "HTTP/1.1 404", "respuesta": "[color=#ff4d5e]No hay formulario de login en esta fase.[/color]"}

	_ultima_peticion = (
		"POST %s HTTP/1.1\nHost: %s\nContent-Type: application/x-www-form-urlencoded\nUser-Agent: audit-lab/1.0\n\nusername=%s&password=%s"
		% [_data.endpoint_login, _data.host_objetivo, usuario, clave]
	)

	if _es_payload_login_valido(usuario, clave):
		_sesion_iniciada = true
		_network_log.append("POST %s → 302 Found" % _data.endpoint_login)
		_actualizar_apps()
		var respuesta := (
			"[color=#39ff88]HTTP/1.1 302 Found[/color]\n" +
			"[color=#c7d5e0]Location: /dashboard.php[/color]\n\n" +
			"[color=#39ff88]%s[/color]" % _data.respuesta_login
		)
		_notificar("SQLi 1/2 completado: sesión de %s iniciada." % _data.usuario_objetivo, COLOR_GREEN)
		return {"ok": true, "status": "HTTP/1.1 302 Found", "respuesta": respuesta}

	_penalizar()
	return {
		"ok": false,
		"status": "HTTP/1.1 401 Unauthorized",
		"respuesta": (
			"[color=#ff4d5e]HTTP/1.1 401 Unauthorized[/color]\n" +
			"[color=#c7d5e0]Credenciales inválidas.[/color]\n\n" +
			"[color=#6b8199]Paso 1: inyecta SQL en el campo usuario.[/color]"
		)
	}

func solicitar_busqueda(termino: String) -> Dictionary:
	if not _partida_activa or _resultado_pendiente:
		return {"ok": false, "status": "HTTP/1.1 000", "respuesta": "[color=#ff4d5e]La fase ya terminó.[/color]"}
	if _fase != FASE_SQLI:
		return {"ok": false, "status": "HTTP/1.1 404", "respuesta": "[color=#ff4d5e]No hay buscador en esta fase.[/color]"}
	if not _sesion_iniciada:
		return {"ok": false, "status": "HTTP/1.1 403", "respuesta": "[color=#ffb020]Inicia sesión antes de consultar el buscador.[/color]"}

	var decoded := termino.uri_decode()
	_ultima_peticion = (
		"GET %s?%s=%s HTTP/1.1\nHost: %s\nCookie: %s\nUser-Agent: audit-lab/1.0\n\n"
		% [_data.endpoint_busqueda, _data.parametro_busqueda, decoded, _data.host_objetivo, _data.cookie_admin]
	)

	if _es_payload_dump_valido(decoded):
		_dump_obtenido = true
		_resultado_dump = _formatear_filas_dump()
		_network_log.append("GET %s?%s → 200 OK (UNION)" % [_data.endpoint_busqueda, _data.parametro_busqueda])
		_actualizar_apps()
		_otorgar_puntos()
		_completar_fase(
			"[color=#39ff88]DOBLE SQLI COMPLETADO[/color]\n\n" +
			"Primero evadiste el login y después abusaste del buscador con UNION SELECT.\n\n" +
			"[color=#ffb020][b]%s[/b][/color]" % _data.flag_sql
		)
		return {
			"ok": true,
			"status": "HTTP/1.1 200 OK",
			"respuesta": "[color=#39ff88]HTTP/1.1 200 OK[/color]\n\n" + _resultado_dump,
		}

	if decoded.contains("'") or decoded.to_lower().contains("union"):
		_penalizar()
		return {
			"ok": false,
			"status": "HTTP/1.1 500",
			"respuesta": (
				"[color=#ff4d5e]HTTP/1.1 500 Internal Server Error[/color]\n" +
				"[color=#ffb020]La consulta SQL es inválida. Revisa la sintaxis UNION SELECT.[/color]"
			),
		}

	var normal := _normalizar(decoded)
	var coincidencias: Array[String] = []
	for fila in _data.filas_dump:
		if normal.is_empty() or fila.to_lower().contains(normal):
			coincidencias.append("[color=#c7d5e0]• %s[/color]" % fila)
	if coincidencias.is_empty():
		coincidencias.append("[color=#6b8199]Sin resultados para «%s». El campo también es inyectable.[/color]" % _escapar_bbcode(decoded))
	return {
		"ok": true,
		"status": "HTTP/1.1 200 OK",
		"respuesta": "[color=#39ff88]HTTP/1.1 200 OK[/color]\n\n" + "\n".join(coincidencias),
	}

func solicitar_subida_svg(nombre: String, contenido: String) -> Dictionary:
	if not _partida_activa or _resultado_pendiente:
		return {"ok": false, "status": "HTTP/1.1 000", "respuesta": "[color=#ff4d5e]La fase ya terminó.[/color]"}
	if _fase != FASE_XSS:
		return {"ok": false, "status": "HTTP/1.1 404", "respuesta": "[color=#ff4d5e]No hay perfil con subida de avatar en esta fase.[/color]"}

	var nombre_limpio := nombre.strip_edges()
	_ultima_peticion = _crear_raw_request_svg(nombre_limpio, contenido)
	_network_log.append("POST %s → avatar=%s" % [_data.endpoint_perfil, nombre_limpio])

	if not nombre_limpio.to_lower().ends_with(".svg"):
		_penalizar()
		return {
			"ok": false,
			"status": "HTTP/1.1 415",
			"respuesta": "[color=#ff4d5e]HTTP/1.1 415[/color]\n\n[color=#ffb020]El avatar debe tener extensión .svg.[/color]",
		}

	var lower := contenido.to_lower()
	var tiene_raiz := lower.contains("<svg")
	var tiene_script := lower.contains("<script")
	var lee_cookie := lower.contains("document.cookie")
	var exfiltra := false
	for marker in _data.payloads_xss_validos:
		if lower.contains(str(marker).to_lower()):
			exfiltra = true
			break
	if not (tiene_raiz and tiene_script and lee_cookie and exfiltra):
		_penalizar()
		return {
			"ok": false,
			"status": "HTTP/1.1 400",
			"respuesta": (
				"[color=#ff4d5e]HTTP/1.1 400 Bad Request[/color]\n\n" +
				"[color=#ffb020]El SVG necesita <svg>, <script>, document.cookie y una petición a collector.php?c=.[/color]"
			),
		}

	_svg_publicado = true
	_cookie_robada = true
	_cookie_actual = _data.cookie_victima
	_cookie_capturada = _data.cookie_admin
	_network_log.append("GET /uploads/%s → 200 OK" % nombre_limpio)
	_network_log.append("GET %s?c=%s → 200 OK" % [_data.endpoint_colector, _data.cookie_admin])
	_actualizar_apps()
	_notificar("XSS ejecutado: cookie de administrador capturada. Revisa DEVTOOLS → RED.", COLOR_AMBER)
	return {
		"ok": true,
		"status": "HTTP/1.1 200 OK",
		"respuesta": (
			"[color=#39ff88]HTTP/1.1 200 OK[/color]\n\n" +
			"[color=#39ff88]%s publicado.[/color] El administrador lo ha visitado y su cookie fue capturada.\n" % nombre_limpio +
			"[color=#ffb020]DEVTOOLS → RED muestra la cookie. Cópiala en DEVTOOLS → COOKIES.[/color]"
		),
		"nombre": nombre_limpio,
	}

func aplicar_cookie_admin(valor: String) -> Dictionary:
	if not _partida_activa or _resultado_pendiente:
		return {"ok": false, "status": "HTTP/1.1 000", "respuesta": "[color=#ff4d5e]La fase ya terminó.[/color]"}
	if _fase != FASE_XSS:
		return {"ok": false, "status": "HTTP/1.1 404", "respuesta": "[color=#ff4d5e]No hay sesión que sustituir en esta fase.[/color]"}
	if not _cookie_robada:
		return {"ok": false, "status": "HTTP/1.1 403", "respuesta": "[color=#ffb020]Primero publica el SVG malicioso para capturar la cookie.[/color]"}

	var candidato := valor.strip_edges()
	var esperado := str(_data.cookie_admin)
	var valor_sesion := _valor_cookie("Cookie: " + esperado, str(_data.nombre_cookie))
	var aceptada := _normalizar(candidato) == _normalizar(esperado) or candidato.contains(esperado)
	if not valor_sesion.is_empty():
		aceptada = aceptada or _normalizar(candidato) == _normalizar(valor_sesion) or candidato.contains(valor_sesion)
	if aceptada:
		_cookie_admin = true
		_cookie_actual = _data.cookie_admin
		_network_log.append("Set-Cookie: %s" % _data.cookie_admin)
		_actualizar_apps()
		_notificar("Cookie sustituida. Abre /admin.php para reclamar la flag.", COLOR_GREEN)
		return {
			"ok": true,
			"status": "HTTP/1.1 200 OK",
			"respuesta": "[color=#39ff88]Cookie aplicada correctamente.[/color]\n\n[color=#27e0c8]Navega a %s[/color]" % _data.endpoint_admin,
		}

	_penalizar()
	return {
		"ok": false,
		"status": "HTTP/1.1 401",
		"respuesta": "[color=#ff4d5e]Cookie rechazada.[/color]\n\n[color=#6b8199]Copia exactamente el valor capturado en DEVTOOLS → RED.[/color]",
	}

func solicitar_admin() -> Dictionary:
	if not _partida_activa or _resultado_pendiente:
		return {"ok": false, "status": "HTTP/1.1 000", "respuesta": "[color=#ff4d5e]La fase ya terminó.[/color]"}
	if _fase != FASE_XSS:
		return {"ok": false, "status": "HTTP/1.1 404", "respuesta": "[color=#ff4d5e]No hay panel de administración en esta fase.[/color]"}
	if not _cookie_admin:
		return {
			"ok": false,
			"status": "HTTP/1.1 403 Forbidden",
			"respuesta": (
				"[color=#ff4d5e]HTTP/1.1 403 Forbidden[/color]\n\n" +
				"[color=#ffb020]Tu cookie sigue siendo de invitado. Usa DEVTOOLS → COOKIES.[/color]"
			),
		}

	_network_log.append("GET %s → 200 OK" % _data.endpoint_admin)
	_otorgar_puntos()
	_completar_fase(
		"[color=#39ff88]COOKIE ADMINISTRADA[/color]\n\n" +
		"El SVG exfiltró la sesión, sustituiste la cookie y accediste al panel privilegiado.\n\n" +
		"[color=#ffb020][b]%s[/b][/color]" % _data.flag_cookie
	)
	return {
		"ok": true,
		"status": "HTTP/1.1 200 OK",
		"respuesta": "[color=#39ff88]HTTP/1.1 200 OK[/color]\n\n" + _data.respuesta_admin,
	}

func solicitar_forward_proxy(raw: String) -> Dictionary:
	if not _partida_activa or _resultado_pendiente:
		return {"ok": false, "status": "HTTP/1.1 000", "respuesta": "[color=#ff4d5e]La fase ya terminó.[/color]"}
	var datos: Dictionary = _info_peticion(raw)
	var ruta: String = str(datos.get("ruta", ""))
	_ultima_peticion = raw
	match _fase:
		FASE_TUTORIAL:
			_marcar_tutorial_paso(1)
			return {"ok": true, "status": "HTTP/1.1 200 OK", "respuesta": "[color=#39ff88]Petición interceptada y reenviada sin modificaciones.[/color]"}
		FASE_SQLI:
			var cuerpo: String = str(datos.get("cuerpo", ""))
			if ruta.contains(_data.endpoint_busqueda):
				var termino := _valor_form(cuerpo, _data.parametro_busqueda)
				if ruta.contains("?"):
					termino = _valor_query(ruta, _data.parametro_busqueda)
				return solicitar_busqueda(termino)
			var usuario := _valor_form(cuerpo, "username")
			var clave := _valor_form(cuerpo, "password")
			if usuario.is_empty():
				return {"ok": false, "status": "HTTP/1.1 400", "respuesta": "[color=#ff4d5e]La petición no contiene username.[/color]"}
			return solicitar_login(usuario, clave)
		FASE_XSS:
			if ruta.contains(_data.endpoint_admin):
				var cookie := _valor_cookie(str(datos.get("headers", "")), _data.nombre_cookie)
				if not cookie.is_empty():
					aplicar_cookie_admin(cookie)
				return solicitar_admin()
			var nombre := _extraer_filename(raw)
			if nombre.is_empty():
				return {"ok": false, "status": "HTTP/1.1 400", "respuesta": "[color=#ff4d5e]No se encontró filename= en la petición.[/color]"}
			return solicitar_subida_svg(nombre, str(datos.get("cuerpo", "")))
		_:
			return {"ok": false, "status": "HTTP/1.1 404", "respuesta": "[color=#ffb020]Esta fase no usa HTTP.[/color]"}

# La fase SUID se resuelve con comandos de terminal, no con el proxy HTTP.
func ejecutar_comando(comando: String) -> Dictionary:
	if not _partida_activa:
		return {"lineas": [_ln("Sesión finalizada.", COLOR_RED)], "prompt": _prompt_actual()}

	var base := comando.split(" ", false)[0].to_lower()
	match _fase:
		FASE_TUTORIAL:
			return _comando_tutorial(comando, base)
		FASE_SQLI:
			return _comando_basico(comando, base)
		FASE_XSS:
			if base == "help":
				return {"lineas": [_ln("Usa el NAVEGADOR para publicar el SVG y DEVTOOLS para sustituir la cookie.", COLOR_ACCENT)], "prompt": _prompt_actual()}
			return _comando_basico(comando, base)
		FASE_PRIVESC:
			return _comando_privesc(comando, base)
		_:
			return {"lineas": [_ln("Terminal no disponible.", COLOR_MUTED)], "prompt": _prompt_actual()}

func _comando_tutorial(_comando: String, base: String) -> Dictionary:
	match base:
		"whoami":
			_marcar_tutorial_paso(2)
			return {"lineas": [_ln(_data.usuario_inicial, COLOR_GREEN)], "prompt": _prompt_actual()}
		"id":
			return {"lineas": [_ln("uid=33(www-data) gid=33(www-data) groups=33(www-data)")], "prompt": _prompt_actual()}
		"ls":
			return {"lineas": [_ln("index.php  login.php  robots.txt  uploads/")], "prompt": _prompt_actual()}
		"pwd":
			return {"lineas": [_ln("/var/www/html")], "prompt": _prompt_actual()}
		"help":
			return {"lineas": [_ln("Comandos de orientación: whoami, id, ls, pwd, help", COLOR_ACCENT)], "prompt": _prompt_actual()}
		_:
			return {"lineas": [_ln("comando no reconocido. Prueba: whoami, id, ls, help", COLOR_AMBER)], "prompt": _prompt_actual()}

func _comando_basico(_comando: String, base: String) -> Dictionary:
	var usuario := "root" if _es_root else _data.usuario_inicial
	match base:
		"whoami":
			return {"lineas": [_ln(usuario, COLOR_GREEN)], "prompt": _prompt_actual()}
		"id":
			if _es_root:
				return {"lineas": [_ln("uid=0(root) gid=0(root) groups=0(root)", COLOR_GREEN)], "prompt": _prompt_actual()}
			return {"lineas": [_ln("uid=33(www-data) gid=33(www-data) groups=33(www-data)")], "prompt": _prompt_actual()}
		"pwd":
			return {"lineas": [_ln("/var/www/html")], "prompt": _prompt_actual()}
		"ls":
			var extra := "  %s" % _nombre_shell_actual if not _nombre_shell_actual.is_empty() else ""
			return {"lineas": [_ln("index.php  login.php  uploads/%s" % extra)], "prompt": _prompt_actual()}
		"cat":
			if _comando.contains("flag") or _comando.contains("root.txt"):
				if _fase == FASE_SQLI and _dump_obtenido:
					return {"lineas": [_ln(_data.flag_sql, COLOR_AMBER)], "prompt": _prompt_actual()}
				if _fase == FASE_XSS and _cookie_admin:
					return {"lineas": [_ln(_data.flag_cookie, COLOR_AMBER)], "prompt": _prompt_actual()}
				if _es_root:
					return {"lineas": [_ln(_data.flag_root, COLOR_AMBER)], "prompt": _prompt_actual()}
				return {"lineas": [_ln("cat: /root/root.txt: Permission denied", COLOR_RED)], "prompt": _prompt_actual()}
			return {"lineas": [_ln("cat: acceso restringido en esta simulación", COLOR_MUTED)], "prompt": _prompt_actual()}
		"help":
			return {"lineas": [_ln("Comandos: whoami, id, pwd, ls, cat, help", COLOR_ACCENT)], "prompt": _prompt_actual()}
		_:
			return {"lineas": [_ln("sh: %s: command not found" % base, COLOR_AMBER)], "prompt": _prompt_actual()}

func _comando_privesc(comando: String, base: String) -> Dictionary:
	var normalizado := _normalizar_comando(comando)
	for valido in _data.comandos_explotacion:
		if normalizado == _normalizar_comando(valido):
			return _lineas_escalada()

	if base in ["linpeas", "./linpeas.sh", "linpeas.sh"] or comando.contains("linpeas"):
		var lineas: Array = [_ln("Iniciando enumeración LinPEAS...", COLOR_CYAN, false, 0.05)]
		for linea in _data.lineas_linpeas:
			lineas.append({"texto": linea, "raw": true, "delay": 0.12})
		lineas.append(_ln("[+] Reporte completado. Analiza los binarios SUID.", COLOR_GREEN, true, 0.1))
		return {"lineas": lineas, "prompt": _prompt_actual()}

	if base in ["whoami", "id", "pwd", "ls", "cat", "help"]:
		return _comando_basico(comando, base)

	if comando.contains(_data.binario_vulnerable) or comando.contains(_data.binario_vulnerable.get_file()):
		_penalizar()
		return {
			"lineas": [_ln("El binario es SUID, pero necesitas lanzar una shell con -exec /bin/sh -p.", COLOR_AMBER)],
			"prompt": _prompt_actual(),
		}

	return {"lineas": [_ln("Comando no válido. Lee el reporte SUID y usa las fichas de comando.", COLOR_RED)], "prompt": _prompt_actual()}

func _lineas_escalada() -> Dictionary:
	_es_root = true
	_otorgar_puntos()
	_completar_fase(
		"[color=#39ff88]ROOT OBTENIDO[/color]\n\n" +
		"Has explotado el binario SUID [b]%s[/b] y capturado la flag:\n\n" % _data.binario_vulnerable +
		"[color=#ffb020][b]%s[/b][/color]" % _data.flag_root
	)
	var lineas: Array = [
		_ln("# shell lanzada a través del SUID", COLOR_MUTED),
		_ln("uid=0(root) gid=0(root) groups=0(root)", COLOR_GREEN),
		_ln("cat /root/root.txt", COLOR_TEXT),
		_ln(_data.flag_root, COLOR_AMBER),
	]
	return {"lineas": lineas, "prompt": _prompt_actual()}

# ============================================================
# VALIDACIONES
# ============================================================
func _es_payload_login_valido(usuario: String, clave: String) -> bool:
	var entradas := [_normalizar(usuario), _normalizar(clave)]
	for payload in _data.payloads_login_validos:
		var p := _normalizar(payload)
		if p.is_empty():
			continue
		for entrada in entradas:
			if entrada == p or entrada.contains(p):
				return true
	return false

func _es_payload_dump_valido(termino: String) -> bool:
	var consulta := _normalizar(termino)
	for payload in _data.payloads_dump_validos:
		var p := _normalizar(payload)
		if not p.is_empty() and consulta.contains(p):
			return true
	var lower := consulta.to_lower()
	return lower.contains("union") and lower.contains("select") and lower.contains("secret_notes") and lower.contains("flag")

func _formatear_filas_dump() -> String:
	var lineas: Array[String] = []
	for fila in _data.filas_dump:
		if str(fila).contains("flag="):
			lineas.append("[color=#ffb020][b]%s[/b][/color]" % fila)
		else:
			lineas.append("[color=#c7d5e0]%s[/color]" % fila)
	return "\n".join(lineas)

func _info_peticion(raw: String) -> Dictionary:
	var corte := raw.find("\r\n\r\n")
	var separador := "\r\n\r\n"
	if corte < 0:
		corte = raw.find("\n\n")
		separador = "\n\n"
	var cabeceras := raw if corte < 0 else raw.substr(0, corte)
	var cuerpo := "" if corte < 0 else raw.substr(corte + separador.length())
	var lineas := cabeceras.replace("\r", "").split("\n", false)
	var inicio: Array = (lineas[0] if not lineas.is_empty() else "").split(" ", false)
	var metodo := str(inicio[0]).to_upper() if not inicio.is_empty() else "GET"
	var ruta := str(inicio[1]) if inicio.size() > 1 else "/"
	return {"metodo": metodo, "ruta": ruta, "headers": cabeceras, "cuerpo": cuerpo}

func _valor_query(ruta: String, clave: String) -> String:
	var partes := ruta.split("?", true, 1)
	if partes.size() < 2:
		return ""
	for par in str(partes[1]).split("&", false):
		var dupla := str(par).split("=", true, 1)
		if dupla.size() == 2 and dupla[0].strip_edges() == clave:
			return str(dupla[1]).uri_decode()
	return ""

func _valor_cookie(headers: String, clave: String) -> String:
	for linea_raw in headers.replace("\r", "").split("\n", false):
		var linea := str(linea_raw).strip_edges()
		if not linea.to_lower().begins_with("cookie:"):
			continue
		var pares := linea.substr(7).split(";", false)
		for par in pares:
			var dupla := str(par).split("=", true, 1)
			if dupla.size() == 2 and dupla[0].strip_edges() == clave:
				return dupla[1].strip_edges()
	return ""

func _extraer_filename(crudo: String) -> String:
	var re := RegEx.new()
	re.compile("filename\\s*=\\s*\"([^\"]+)\"")
	var coincidencia := re.search(crudo)
	if coincidencia:
		return coincidencia.get_string(1)
	return ""

func _extraer_cuerpo(raw: String) -> String:
	return str(_info_peticion(raw).get("cuerpo", ""))

func _valor_form(cuerpo: String, clave: String) -> String:
	for par in cuerpo.split("&", false):
		var partes := par.split("=", true, 1)
		if partes.size() == 2 and partes[0].strip_edges() == clave:
			return str(partes[1]).uri_decode()
	return ""

func _escapar_bbcode(texto: String) -> String:
	return texto.replace("[", "[lb]")

# ============================================================
# PUNTOS / PROGRESO
# ============================================================
func _otorgar_puntos() -> void:
	if _puntos_otorgados:
		return
	_puntos_otorgados = true
	_puntos = max(0, _data.puntos_por_acierto - _penalizacion)
	_actualizar_labels()
	if EventBus.has_signal("puntos_actualizados"):
		EventBus.puntos_actualizados.emit(_puntos)

func _penalizar() -> void:
	if _resultado_pendiente:
		return
	_penalizacion += max(0, _data.penalizacion_error)
	_actualizar_labels()
	_notificar("Penalización: -%d pts" % _data.penalizacion_error, COLOR_RED)

func _completar_fase(mensaje: String) -> void:
	if _resultado_pendiente or _completado_emitido:
		return
	_resultado_pendiente = true
	if is_instance_valid(_lbl_result_body):
		_lbl_result_body.text = mensaje
	if is_instance_valid(_result_overlay):
		_result_overlay.show()
	_notificar("FASE COMPLETADA · %d pts" % _puntos, COLOR_GREEN)

func _emitir_completado() -> void:
	if _completado_emitido:
		return
	_completado_emitido = true
	if is_instance_valid(_result_overlay):
		_result_overlay.hide()
	_partida_activa = false
	minijuego_completado.emit(_puntos)

func _prompt_actual() -> String:
	var host_corto := _data.host_objetivo.get_slice(".", 0) if _data else "target"
	if _es_root:
		return "root@%s:~#" % host_corto
	return "%s@%s:~$" % [_data.usuario_inicial if _data else "www-data", host_corto]

# ============================================================
# UI DEL ESCRITORIO
# ============================================================
func _construir_escritorio() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var gradiente := Gradient.new()
	gradiente.set_color(0, Color("#06111a"))
	gradiente.set_color(1, Color("#0b2630"))
	var textura := GradientTexture2D.new()
	textura.gradient = gradiente
	textura.fill_from = Vector2(0.0, 0.0)
	textura.fill_to = Vector2(1.0, 1.0)
	textura.width = 512
	textura.height = 512

	var fondo := TextureRect.new()
	fondo.texture = textura
	fondo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	fondo.stretch_mode = TextureRect.STRETCH_SCALE
	fondo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fondo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(fondo)

	var brillo := ColorRect.new()
	brillo.color = Color(0.05, 0.24, 0.28, 0.12)
	brillo.set_anchors_preset(Control.PRESET_TOP_WIDE)
	brillo.offset_bottom = 180
	brillo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(brillo)

	var rejilla := ColorRect.new()
	rejilla.color = Color(0.12, 0.58, 0.62, 0.025)
	rejilla.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rejilla.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(rejilla)

	_construir_topbar()
	_construir_workspace()
	_construir_taskbar()
	_construir_toast()
	_construir_result_overlay()
	_construir_guide_overlay()

func _construir_topbar() -> void:
	var bar := PanelContainer.new()
	bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	bar.offset_bottom = 40
	var sb := _sb(Color("#07131c"), COLOR_BORDER, 1, 0)
	sb.border_width_top = 0
	sb.border_width_left = 0
	sb.border_width_right = 0
	sb.border_width_bottom = 1
	bar.add_theme_stylebox_override("panel", sb)
	add_child(bar)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 5)
	margin.add_theme_constant_override("margin_bottom", 5)
	bar.add_child(margin)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	margin.add_child(hb)

	var marca := _label("◈ WEB AUDIT OS", FONT_BOLD, 13, COLOR_ACCENT)
	hb.add_child(marca)

	var badge := _label("SECURE LAB", FONT_BOLD, 9, COLOR_GREEN)
	badge.add_theme_stylebox_override("normal", _sb(Color("#0c241f"), COLOR_GREEN, 1, 4, 5))
	hb.add_child(badge)

	var sep := _label("│", FONT_MAIN, 12, COLOR_BORDER)
	hb.add_child(sep)

	_lbl_host = _label("root@kali", FONT_BOLD, 11, COLOR_TEXT)
	hb.add_child(_lbl_host)

	_lbl_fase = _label("FASE 0", FONT_BOLD, 10, COLOR_AMBER)
	hb.add_child(_lbl_fase)

	_lbl_objetivo = _label("", FONT_MAIN, 10, COLOR_MUTED)
	_lbl_objetivo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lbl_objetivo.clip_text = true
	hb.add_child(_lbl_objetivo)

	_lbl_ventana = _label("", FONT_BOLD, 10, COLOR_CYAN)
	_lbl_ventana.custom_minimum_size.x = 92
	_lbl_ventana.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_lbl_ventana.clip_text = true
	hb.add_child(_lbl_ventana)

	_lbl_timer = _label("⏱ 00:00", FONT_BOLD, 11, COLOR_TEXT)
	hb.add_child(_lbl_timer)

	_lbl_score = _label("⭐ 0 PTS", FONT_BOLD, 11, COLOR_AMBER)
	hb.add_child(_lbl_score)

func _construir_workspace() -> void:
	_workspace = Control.new()
	_workspace.set_anchors_preset(Control.PRESET_FULL_RECT)
	_workspace.offset_top = 40
	_workspace.offset_bottom = -52
	_workspace.clip_contents = true
	_workspace.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(_workspace)

	var marca := _label("WEB AUDIT OS", FONT_BOLD, 58, Color(0.15, 0.55, 0.65, 0.055))
	marca.set_anchors_preset(Control.PRESET_CENTER)
	marca.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	marca.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	marca.mouse_filter = Control.MOUSE_FILTER_IGNORE
	marca.position = Vector2(-260, -48)
	marca.size = Vector2(520, 96)
	_workspace.add_child(marca)

	var escritorio := VBoxContainer.new()
	escritorio.position = Vector2(18, 18)
	escritorio.add_theme_constant_override("separation", 7)
	_workspace.add_child(escritorio)

	var titulo := _label("ESCRITORIO", FONT_BOLD, 9, COLOR_MUTED)
	escritorio.add_child(titulo)

	var accesos := [
		["🌐  BROWSER", "browser", COLOR_CYAN],
		["🛡  PROXY", "proxy", COLOR_AMBER],
		[">_  TERMINAL", "terminal", COLOR_GREEN],
	]
	for acceso in accesos:
		var btn := _button(str(acceso[0]), acceso[2], 34)
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.custom_minimum_size.x = 136
		btn.tooltip_text = "Abrir %s" % str(acceso[1])
		btn.pressed.connect(abrir_app.bind(str(acceso[1])))
		escritorio.add_child(btn)

func _construir_taskbar() -> void:
	var bar := PanelContainer.new()
	bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bar.offset_top = -52
	var sb := _sb(Color("#07131c"), COLOR_BORDER, 1, 0)
	sb.border_width_top = 1
	sb.border_width_left = 0
	sb.border_width_right = 0
	sb.border_width_bottom = 0
	bar.add_theme_stylebox_override("panel", sb)
	add_child(bar)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_right", 10)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	bar.add_child(margin)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 7)
	margin.add_child(hb)

	var inicio := _button("◈", COLOR_ACCENT, 34)
	inicio.custom_minimum_size.x = 42
	inicio.tooltip_text = "Mostrar escritorio"
	inicio.pressed.connect(_mostrar_escritorio)
	hb.add_child(inicio)

	var apps := [
		["🌐", "browser", COLOR_CYAN],
		["🛡", "proxy", COLOR_AMBER],
		[">_", "terminal", COLOR_GREEN],
	]
	for app in apps:
		var btn := _button(str(app[0]), app[2], 34)
		btn.custom_minimum_size.x = 42
		btn.tooltip_text = "Abrir %s" % str(app[1])
		btn.pressed.connect(abrir_app.bind(str(app[1])))
		hb.add_child(btn)

	hb.add_child(_label("│", FONT_MAIN, 13, COLOR_BORDER))

	_taskbar_ventanas = HBoxContainer.new()
	_taskbar_ventanas.add_theme_constant_override("separation", 6)
	hb.add_child(_taskbar_ventanas)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(spacer)

	_lbl_status = _label("Sistema listo", FONT_MAIN, 10, COLOR_MUTED)
	_lbl_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lbl_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_lbl_status.clip_text = true
	hb.add_child(_lbl_status)

	var guide := _button("? BRIEFING", COLOR_ACCENT, 30)
	guide.pressed.connect(_mostrar_guia)
	hb.add_child(guide)

	_lbl_clock = _label("00:00", FONT_BOLD, 12, COLOR_TEXT)
	hb.add_child(_lbl_clock)

func _mostrar_escritorio() -> void:
	for id in _ventanas.keys():
		var app = _ventanas[id]
		if is_instance_valid(app):
			app.hide()
	_ventana_activa = ""
	_actualizar_taskbar_ventanas()
	_notificar("Escritorio visible", COLOR_MUTED)

func _construir_toast() -> void:
	_toast = PanelContainer.new()
	_toast.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_toast.offset_left = -260
	_toast.offset_top = -104
	_toast.offset_right = 260
	_toast.offset_bottom = -58
	_toast.add_theme_stylebox_override("panel", _sb(Color("#08141c"), COLOR_ACCENT, 1, 6, 10))
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast.hide()
	add_child(_toast)
	_lbl_toast = _label("", FONT_BOLD, 12, COLOR_ACCENT)
	_lbl_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl_toast.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_toast.add_child(_lbl_toast)

func _construir_result_overlay() -> void:
	_result_overlay = Control.new()
	_result_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_result_overlay.hide()
	add_child(_result_overlay)

	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.68)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_result_overlay.add_child(dim)

	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -300
	panel.offset_top = -176
	panel.offset_right = 300
	panel.offset_bottom = 176
	panel.add_theme_stylebox_override("panel", _sb(Color("#08141c"), COLOR_ACCENT, 2, 10, 20))
	_result_overlay.add_child(panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	panel.add_child(vb)

	var titulo := _label("FASE COMPLETADA", FONT_BOLD, 23, COLOR_GREEN)
	titulo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(titulo)

	_lbl_result_body = _rich(13, 240)
	_lbl_result_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(_lbl_result_body)

	var btn := _button("CONTINUAR", COLOR_ACCENT, 38)
	btn.pressed.connect(_emitir_completado)
	vb.add_child(btn)

func _construir_guide_overlay() -> void:
	_guide_overlay = Control.new()
	_guide_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_guide_overlay.hide()
	add_child(_guide_overlay)

	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_guide_overlay.add_child(dim)

	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -320
	panel.offset_top = -210
	panel.offset_right = 320
	panel.offset_bottom = 210
	panel.add_theme_stylebox_override("panel", _sb(Color("#08141c"), COLOR_CYAN, 2, 10, 20))
	_guide_overlay.add_child(panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	panel.add_child(vb)

	var titulo := _label("BRIEFING DEL LABORATORIO", FONT_BOLD, 20, COLOR_CYAN)
	titulo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(titulo)

	_guide_body = _rich(12, 300)
	_guide_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(_guide_body)

	var btn := _button("CERRAR", COLOR_ACCENT, 36)
	btn.pressed.connect(func(): _guide_overlay.hide())
	vb.add_child(btn)

func _mostrar_guia() -> void:
	if _data == null:
		return
	var txt := "[b][color=#27e0c8]%s[/color][/b]\n\n" % _data.nombre_fase
	txt += _data.briefing + "\n\n"
	txt += "[b][color=#ffb020]OBJETIVO[/color][/b]\n%s\n\n" % _data.objetivo
	if not _data.pistas.is_empty():
		txt += "[b][color=#ffb020]PISTAS[/color][/b]\n"
		for pista in _data.pistas:
			txt += "• %s\n" % pista
	match _fase:
		FASE_SQLI:
			txt += "\n[b]PROGRESO[/b]\n"
			txt += "%s Bypass de login\n" % ("[color=#39ff88][x][/color]" if _sesion_iniciada else "[color=#6b8199][ ][/color]")
			txt += "%s UNION SELECT en el buscador\n" % ("[color=#39ff88][x][/color]" if _dump_obtenido else "[color=#6b8199][ ][/color]")
		FASE_XSS:
			txt += "\n[b]PROGRESO[/b]\n"
			txt += "%s Publicar SVG con XSS\n" % ("[color=#39ff88][x][/color]" if _svg_publicado else "[color=#6b8199][ ][/color]")
			txt += "%s Sustituir cookie en DEVTOOLS\n" % ("[color=#39ff88][x][/color]" if _cookie_admin else "[color=#6b8199][ ][/color]")
			txt += "%s Acceder a /admin.php\n" % ("[color=#39ff88][x][/color]" if _resultado_pendiente else "[color=#6b8199][ ][/color]")
		FASE_PRIVESC:
			txt += "\n[b]PROGRESO[/b]\n"
			txt += "%s Shell de root y flag\n" % ("[color=#39ff88][x][/color]" if _es_root else "[color=#6b8199][ ][/color]")
	if _fase == FASE_TUTORIAL:
		txt += "\n[b]PASOS[/b]\n"
		for i in range(_tutorial_pasos.size()):
			txt += "%s Abrir %s\n" % ["[color=#39ff88][x][/color]" if _tutorial_pasos[i] else "[color=#6b8199][ ][/color]", ["BROWSER", "PROXY", "TERMINAL"][i]]
	_guide_body.text = txt
	_guide_overlay.show()

func _notificar(texto: String, color: Color = COLOR_TEXT) -> void:
	if is_instance_valid(_lbl_status):
		_lbl_status.text = texto
		_lbl_status.add_theme_color_override("font_color", color)
	if not is_instance_valid(_toast) or not is_instance_valid(_lbl_toast):
		return
	_feedback_token += 1
	var token := _feedback_token
	_lbl_toast.text = texto
	_lbl_toast.add_theme_color_override("font_color", color)
	_toast.show()
	_toast.modulate.a = 0.0
	var tween := create_tween().set_parallel(true).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(_toast, "modulate:a", 1.0, 0.2)
	await get_tree().create_timer(2.2, false).timeout
	if token != _feedback_token or not is_instance_valid(_toast):
		return
	var out := create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	out.tween_property(_toast, "modulate:a", 0.0, 0.25)
	out.finished.connect(func():
		if token == _feedback_token and is_instance_valid(_toast):
			_toast.hide()
	)

func _actualizar_labels() -> void:
	if _data == null:
		return
	if is_instance_valid(_lbl_host):
		_lbl_host.text = "analyst@kali"
	if is_instance_valid(_lbl_fase):
		_lbl_fase.text = "FASE %d / 3  ·  %s" % [_fase, _data.nombre_fase.to_upper()]
	if is_instance_valid(_lbl_objetivo):
		_lbl_objetivo.text = _data.objetivo.replace("[b]", "").replace("[/b]", "")
		_lbl_objetivo.tooltip_text = _data.objetivo.replace("[b]", "").replace("[/b]", "")
	if is_instance_valid(_lbl_score):
		_lbl_score.text = "⭐ %d PTS" % _puntos
	if is_instance_valid(_lbl_timer) and not _partida_activa:
		_lbl_timer.text = "⏱ %02d:%02d" % [int(floor(_tiempo_restante / 60.0)), int(_tiempo_restante) % 60]

# ============================================================
# HELPERS UI
# ============================================================
func _label(texto: String, fuente: Font, tamano: int, color: Color) -> Label:
	var lbl := Label.new()
	lbl.text = texto
	lbl.add_theme_font_override("font", fuente)
	lbl.add_theme_font_size_override("font_size", tamano)
	lbl.add_theme_color_override("font_color", color)
	return lbl

func _button(texto: String, color: Color, alto: int = 30) -> Button:
	var btn := Button.new()
	btn.text = texto
	btn.custom_minimum_size.y = alto
	btn.add_theme_font_override("font", FONT_BOLD)
	btn.add_theme_font_size_override("font_size", 11)
	btn.add_theme_color_override("font_color", color)
	btn.add_theme_color_override("font_hover_color", color.lightened(0.18))
	btn.add_theme_color_override("font_pressed_color", color)
	btn.add_theme_stylebox_override("normal", _sb(COLOR_PANEL_ALT, COLOR_BORDER, 1, 5, 7))
	btn.add_theme_stylebox_override("hover", _sb(COLOR_BORDER.darkened(0.55), color, 1, 5, 7))
	btn.add_theme_stylebox_override("pressed", _sb(COLOR_BORDER.darkened(0.7), color, 1, 5, 7))
	return btn

func _rich(tamano: int, alto: int) -> RichTextLabel:
	var rt := RichTextLabel.new()
	rt.bbcode_enabled = true
	rt.scroll_active = true
	rt.custom_minimum_size.y = alto
	rt.add_theme_font_override("normal_font", FONT_MAIN)
	rt.add_theme_font_size_override("normal_font_size", tamano)
	rt.add_theme_color_override("default_color", COLOR_TEXT)
	rt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return rt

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

func _ln(texto: String, color: Color = COLOR_TEXT, raw: bool = false, delay: float = 0.0) -> Dictionary:
	return {"texto": texto, "color": color, "raw": raw, "delay": delay}

# ============================================================
# HELPERS TEXTO
# ============================================================
func _normalizar(texto: String) -> String:
	var t := texto.to_lower().replace("\t", " ").strip_edges()
	while t.contains("  "):
		t = t.replace("  ", " ")
	return t

func _normalizar_comando(texto: String) -> String:
	return _normalizar(texto).trim_suffix(";").strip_edges()
