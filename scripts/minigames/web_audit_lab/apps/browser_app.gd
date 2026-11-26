extends LabAppWindow

const FASE_TUTORIAL := 0
const FASE_SQLI := 1
const FASE_XSS := 2
const FASE_PRIVESC := 3

const WEB_BG := Color("#eef3f8")
const WEB_SURFACE := Color("#ffffff")
const WEB_NAVY := Color("#0b1f34")
const WEB_TEXT := Color("#152536")
const WEB_MUTED := Color("#64748b")
const WEB_BORDER := Color("#d4dfe9")
const WEB_BLUE := Color("#1667c9")
const WEB_TEAL := Color("#0f8f83")
const WEB_GREEN := Color("#15915b")
const WEB_AMBER := Color("#a76500")
const WEB_RED := Color("#b42334")

var _host: Node
var _cfg: Dictionary = {}
var _url_input: LineEdit
var _page_body: VBoxContainer
var _scroll_principal: ScrollContainer
var _response: RichTextLabel
var _respuesta_actual: String = ""

var _user_input: LineEdit
var _pass_input: LineEdit
var _search_input: LineEdit
var _resultado_busqueda: RichTextLabel
var _svg_nombre_input: LineEdit
var _svg_contenido_input: TextEdit
var _cookie_input: LineEdit
var _cookie_actual_label: Label
var _network_view: RichTextLabel
var _devtools_panel: VBoxContainer
var _dock_toggle: Button
var _dock_cuerpo: VBoxContainer
var _dock_abierto: bool = false
var _seccion_devtools: String = "RED"

var _pagina: String = "inicio"
var _sesion_iniciada: bool = false
var _dump_obtenido: bool = false
var _resultado_dump: String = ""
var _svg_publicado: bool = false
var _cookie_robada: bool = false
var _cookie_capturada: String = ""
var _cookie_admin: bool = false
var _cookie_actual: String = ""
var _network_log: Array[String] = []

func inicializar_app(config: Dictionary, host: Node) -> void:
	_host = host
	_cfg = config.duplicate(true)
	_sesion_iniciada = bool(_cfg.get("sesion_iniciada", false))
	_dump_obtenido = bool(_cfg.get("dump_obtenido", false))
	_resultado_dump = str(_cfg.get("resultado_dump", ""))
	_svg_publicado = bool(_cfg.get("svg_publicado", false))
	_cookie_robada = bool(_cfg.get("cookie_robada", false))
	_cookie_capturada = str(_cfg.get("cookie_capturada", ""))
	_cookie_admin = bool(_cfg.get("cookie_admin", false))
	_cookie_actual = str(_cfg.get("cookie_actual", ""))
	_network_log = _cfg.get("network_log", [])
	match _fase():
		FASE_SQLI:
			_pagina = "login"
		FASE_XSS:
			_pagina = "profile"
		FASE_PRIVESC:
			_pagina = "dashboard"
		_:
			_pagina = "inicio"
	var host_name := str(_cfg.get("host", "lab.target.htb"))
	configurar_ventana("NexusCorp Portal — Browser", COLOR_CYAN, Vector2(1080, 700))
	_construir_interfaz()
	_notificar("Navegador abierto en https://%s" % host_name, COLOR_CYAN)

func actualizar_estado(config: Dictionary) -> void:
	_cfg = config.duplicate(true)
	_sesion_iniciada = bool(_cfg.get("sesion_iniciada", _sesion_iniciada))
	_dump_obtenido = bool(_cfg.get("dump_obtenido", _dump_obtenido))
	_resultado_dump = str(_cfg.get("resultado_dump", _resultado_dump))
	_svg_publicado = bool(_cfg.get("svg_publicado", _svg_publicado))
	_cookie_robada = bool(_cfg.get("cookie_robada", _cookie_robada))
	_cookie_capturada = str(_cfg.get("cookie_capturada", _cookie_capturada))
	_cookie_admin = bool(_cfg.get("cookie_admin", _cookie_admin))
	_cookie_actual = str(_cfg.get("cookie_actual", _cookie_actual))
	_network_log = _cfg.get("network_log", _network_log)
	if not _sesion_iniciada and _pagina in ["dashboard", "search"]:
		_pagina = "login"
	if is_instance_valid(_page_body):
		_construir_sitio()
		_actualizar_url()
		_actualizar_devtools()
		_resetear_scroll()
	if is_instance_valid(_response):
		_response.text = _respuesta_actual if not _respuesta_actual.is_empty() else _respuesta_inicial_dock()

func _fase() -> int:
	return int(_cfg.get("fase", 0))

func _construir_interfaz() -> void:
	var content := get_content()
	content.add_child(_construir_pestanas())
	content.add_child(_construir_barra_navegador())

	_scroll_principal = ScrollContainer.new()
	_scroll_principal.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll_principal.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll_principal.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll_principal.follow_focus = false
	content.add_child(_scroll_principal)

	var fondo_web := PanelContainer.new()
	fondo_web.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fondo_web.add_theme_stylebox_override("panel", _web_sb(WEB_BG, Color.TRANSPARENT, 0, 0, 0))
	_scroll_principal.add_child(fondo_web)

	_page_body = VBoxContainer.new()
	_page_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_page_body.add_theme_constant_override("separation", 0)
	fondo_web.add_child(_page_body)

	_construir_sitio()
	_actualizar_url()
	content.add_child(_construir_devtools())
	call_deferred("_resetear_scroll")

func _resetear_scroll() -> void:
	if is_instance_valid(_scroll_principal):
		_scroll_principal.scroll_vertical = 0

func _construir_pestanas() -> Control:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", ui_stylebox(Color("#070f16"), COLOR_BORDER, 1, 6, 0))
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_top", 5)
	margin.add_theme_constant_override("margin_right", 12)
	panel.add_child(margin)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	margin.add_child(row)

	var tab := PanelContainer.new()
	tab.custom_minimum_size.x = 280
	tab.add_theme_stylebox_override("panel", ui_stylebox(COLOR_PANEL_ALT, COLOR_CYAN, 1, 6, 0))
	var tm := MarginContainer.new()
	tm.add_theme_constant_override("margin_left", 10)
	tm.add_theme_constant_override("margin_top", 5)
	tm.add_theme_constant_override("margin_right", 8)
	tm.add_theme_constant_override("margin_bottom", 5)
	tab.add_child(tm)
	var th := HBoxContainer.new()
	th.add_theme_constant_override("separation", 7)
	tm.add_child(th)
	th.add_child(ui_label("◈", 12, WEB_TEAL, true))
	var titulo := ui_label("NexusCorp Portal", 10, COLOR_TEXT, true)
	titulo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	th.add_child(titulo)
	th.add_child(ui_label("✕", 10, COLOR_MUTED))
	row.add_child(tab)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)
	row.add_child(ui_label("●  SESIÓN AISLADA", 9, COLOR_GREEN, true))
	return panel

func _construir_barra_navegador() -> Control:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", ui_stylebox(COLOR_PANEL, COLOR_BORDER, 1, 6, 0))
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_top", 6)
	margin.add_theme_constant_override("margin_right", 8)
	margin.add_theme_constant_override("margin_bottom", 6)
	panel.add_child(margin)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	margin.add_child(row)

	for icono in ["◀", "▶", "⟳"]:
		var b := ui_button(icono, COLOR_MUTED, 26)
		b.custom_minimum_size.x = 30
		b.disabled = icono != "⟳"
		if icono == "⟳":
			b.pressed.connect(func(): _navegar_a(_pagina))
		row.add_child(b)

	row.add_child(ui_label("🔒", 12, WEB_GREEN))
	_url_input = ui_line_edit("https://lab.target.htb/")
	_url_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_url_input.text_submitted.connect(func(_texto: String): _navegar_a_url())
	row.add_child(_url_input)

	var go_btn := ui_button("IR", COLOR_CYAN, 26)
	go_btn.pressed.connect(_navegar_a_url)
	row.add_child(go_btn)
	return panel

func _ruta_para_pagina() -> String:
	match _pagina:
		"login":
			return str(_cfg.get("endpoint_login", "/login.php"))
		"dashboard":
			return "/dashboard.php"
		"search":
			return str(_cfg.get("endpoint_busqueda", "/search.php"))
		"profile":
			return str(_cfg.get("endpoint_perfil", "/profile.php"))
		"preview":
			return "/uploads/%s" % str(_cfg.get("archivo_svg", "avatar.svg"))
		"admin":
			return str(_cfg.get("endpoint_admin", "/admin.php"))
		_:
			return "/"

func _actualizar_url() -> void:
	if is_instance_valid(_url_input):
		_url_input.text = "https://%s%s" % [str(_cfg.get("host", "lab.target.htb")), _ruta_para_pagina()]

func _navegar_a_url() -> void:
	if not is_instance_valid(_url_input):
		return
	var destino := _url_input.text.strip_edges()
	if destino.contains("://"):
		destino = destino.substr(destino.find("://") + 3)
		var corte := destino.find("/")
		destino = destino.substr(corte) if corte >= 0 else "/"
	elif destino.begins_with(str(_cfg.get("host", ""))):
		var corte := destino.find("/")
		destino = destino.substr(corte) if corte >= 0 else "/"
	if destino.is_empty():
		destino = "/"
	var ruta := destino.to_lower()
	var pagina := "inicio"
	if ruta.contains(str(_cfg.get("endpoint_busqueda", "/search.php")).to_lower()):
		pagina = "search"
	elif ruta.contains(str(_cfg.get("endpoint_login", "/login.php")).to_lower()):
		pagina = "login"
	elif ruta.contains(str(_cfg.get("endpoint_admin", "/admin.php")).to_lower()):
		pagina = "admin"
	elif ruta.contains(str(_cfg.get("endpoint_perfil", "/profile.php")).to_lower()):
		pagina = "profile"
	elif ruta.contains("/uploads/"):
		pagina = "preview"
	elif ruta.contains("/dashboard.php"):
		pagina = "dashboard"
	_navegar_a(pagina)

func _navegar_a(pagina: String) -> void:
	var destino := pagina
	if destino in ["dashboard", "search"] and not _sesion_iniciada:
		_notificar("Primero completa el bypass de login.", COLOR_AMBER)
		destino = "login"
	if destino == "preview" and not _svg_publicado:
		_notificar("Aún no hay un avatar publicado.", COLOR_AMBER)
		return
	if destino == _pagina:
		_actualizar_url()
		return
	_pagina = destino
	_construir_sitio()
	_actualizar_url()
	_resetear_scroll()

func _construir_sitio() -> void:
	for child in _page_body.get_children():
		_page_body.remove_child(child)
		child.queue_free()
	_construir_nav_sitio()
	match _fase():
		FASE_TUTORIAL:
			_construir_pagina_tutorial()
		FASE_SQLI:
			match _pagina:
				"login":
					_construir_pagina_login()
				"dashboard":
					_construir_pagina_panel_sql()
				"search":
					_construir_pagina_busqueda()
				_:
					_construir_pagina_inicio("Doble inyección SQL en el portal corporativo.")
		FASE_XSS:
			match _pagina:
				"profile":
					_construir_pagina_perfil()
				"preview":
					_construir_pagina_preview()
				"admin":
					_construir_pagina_admin()
				_:
					_construir_pagina_inicio("Perfiles de usuario con avatares SVG.")
		FASE_PRIVESC:
			_construir_pagina_comprometida()
		_:
			_page_body.add_child(ui_label("Aplicación no disponible.", 12, WEB_MUTED))
	_construir_footer()

func _construir_nav_sitio() -> void:
	var nav := PanelContainer.new()
	nav.add_theme_stylebox_override("panel", _web_sb(WEB_NAVY, Color.TRANSPARENT, 0, 0, 0))
	_page_body.add_child(nav)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 30)
	margin.add_theme_constant_override("margin_right", 30)
	margin.add_theme_constant_override("margin_top", 13)
	margin.add_theme_constant_override("margin_bottom", 13)
	nav.add_child(margin)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	margin.add_child(row)

	var logo := HBoxContainer.new()
	logo.add_theme_constant_override("separation", 7)
	logo.add_child(_web_label("NEXUS", 20, Color.WHITE, true))
	var corp := _web_label("CORP", 9, Color("#57d6c7"), true)
	corp.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	logo.add_child(corp)
	row.add_child(logo)

	var enlaces: Array = []
	match _fase():
		FASE_SQLI:
			enlaces = [["Inicio", "inicio"], ["Login", "login"], ["Panel", "dashboard"], ["Buscar", "search"]]
		FASE_XSS:
			enlaces = [["Inicio", "inicio"], ["Perfil", "profile"], ["Avatar", "preview"], ["Admin", "admin"]]
		FASE_PRIVESC:
			enlaces = [["Inicio", "inicio"], ["Panel", "dashboard"]]
		_:
			enlaces = [["Inicio", "inicio"], ["Login", "login"]]
	for enlace in enlaces:
		row.add_child(_web_nav_button(str(enlace[0]), str(enlace[1])))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)
	row.add_child(_web_label("●  AUDIT LAB", 9, Color("#69d39b"), true))

func _web_nav_button(texto: String, destino: String) -> Button:
	var btn := ui_button(texto, COLOR_MUTED, 25)
	btn.flat = true
	btn.pressed.connect(func(): _navegar_a(destino))
	return btn

func _construir_footer() -> void:
	var footer := PanelContainer.new()
	footer.add_theme_stylebox_override("panel", _web_sb(WEB_NAVY, Color.TRANSPARENT, 0, 0, 0))
	_page_body.add_child(footer)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 30)
	margin.add_theme_constant_override("margin_right", 30)
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_bottom", 18)
	footer.add_child(margin)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	margin.add_child(row)
	row.add_child(_web_label("© 2026 NexusCorp Systems", 10, WEB_MUTED))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)
	row.add_child(_web_label("Privacidad", 10, WEB_MUTED))
	row.add_child(_web_label("Términos", 10, WEB_MUTED))
	row.add_child(_web_label("Estado", 10, WEB_MUTED))

func _construir_pagina_inicio(subtitulo: String) -> void:
	var hero := _web_section(30, 42, 36)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 24)
	hero.add_child(columns)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 13)
	columns.add_child(left)
	left.add_child(_web_label("OPERACIONES SIN FRICCIÓN", 10, WEB_TEAL, true))
	left.add_child(_web_label("Toda tu empresa, en un solo panel.", 34, WEB_TEXT, true, true))
	left.add_child(_web_body(subtitulo, 14, WEB_MUTED))
	var acciones := HBoxContainer.new()
	acciones.add_theme_constant_override("separation", 10)
	var destino := "login" if _fase() == FASE_SQLI else ("profile" if _fase() == FASE_XSS else "login")
	var principal := _web_button("Explorar plataforma", WEB_BLUE, 40, true)
	principal.pressed.connect(func(): _navegar_a(destino))
	acciones.add_child(principal)
	left.add_child(acciones)

	var card := _web_card(20)
	var root := ui_panel_root(card)
	root.custom_minimum_size.x = 330
	columns.add_child(root)
	card.add_child(_web_label("ESTADO DEL LABORATORIO", 10, WEB_MUTED, true))
	card.add_child(_web_label(_cfg.get("nombre_fase", "AUDITORÍA"), 18, WEB_TEXT, true, true))
	card.add_child(_web_separator())
	for paso in _estado_resumen():
		card.add_child(_web_body("• %s" % paso, 12, WEB_TEXT))

func _estado_resumen() -> Array[String]:
	match _fase():
		FASE_SQLI:
			return [
				"Bypass login: %s" % ("COMPLETADO" if _sesion_iniciada else "PENDIENTE"),
				"UNION SELECT: %s" % ("COMPLETADO" if _dump_obtenido else "PENDIENTE"),
			]
		FASE_XSS:
			return [
				"SVG malicioso: %s" % ("PUBLICADO" if _svg_publicado else "PENDIENTE"),
				"Cookie admin: %s" % ("ACTIVA" if _cookie_admin else "PENDIENTE"),
			]
		_:
			return ["Superficie web en modo demostración."]

func _construir_pagina_tutorial() -> void:
	_construir_pagina_inicio("Centraliza el acceso, la gestión documental y el soporte de tus equipos con la plataforma corporativa de NexusCorp.")

func _construir_pagina_login() -> void:
	var section := _web_section(32, 40, 42)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 24)
	section.add_child(columns)
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 220
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 14)
	columns.add_child(left)
	left.add_child(_web_label("PORTAL DE CLIENTES", 10, WEB_TEAL, true))
	left.add_child(_web_label("Tu operación continúa aquí.", 34, WEB_TEXT, true, true))
	left.add_child(_web_body("Formulario de acceso con consulta SQL construida por concatenación.", 14, WEB_MUTED))
	left.add_child(_web_separator())
	left.add_child(_web_body("Paso 1/2: evadir la autenticación con una carga útil SQLi.", 13, WEB_AMBER, true))

	var card := _web_card(28)
	var card_root := ui_panel_root(card)
	card_root.custom_minimum_size.x = 350
	columns.add_child(card_root)
	card.add_child(_web_label("Iniciar sesión", 25, WEB_TEXT, true))
	card.add_child(_web_body("Usa tus credenciales corporativas.", 12, WEB_MUTED))
	card.add_child(_web_separator())
	card.add_child(_web_label("Usuario o correo", 11, WEB_TEXT, true))
	_user_input = _web_input("nombre@nexuscorp.com")
	_user_input.text = str(_cfg.get("usuario_objetivo", "admin"))
	card.add_child(_user_input)
	card.add_child(_web_label("Contraseña", 11, WEB_TEXT, true))
	_pass_input = _web_input("Introduce tu contraseña")
	_pass_input.secret = true
	card.add_child(_pass_input)
	var entrar := _web_button("Entrar al portal", WEB_BLUE, 42, true)
	entrar.pressed.connect(_on_login_enviar)
	card.add_child(entrar)
	if _sesion_iniciada:
		card.add_child(_web_label("Sesión iniciada. Abre BUSCAR para completar el nivel.", 11, WEB_GREEN, true))

func _construir_pagina_panel_sql() -> void:
	var header := _web_section(34, 28, 26)
	header.add_child(_web_label("ADMINISTRACIÓN  /  PANEL  /  BÚSQUEDA", 9, WEB_MUTED, true))
	header.add_child(_web_label("Panel de operaciones", 30, WEB_TEXT, true))
	header.add_child(_web_body("Sesión de administrador activa. El buscador también construye la consulta por concatenación.", 13, WEB_MUTED))
	var section := _web_section(34, 0, 34)
	var cards := HFlowContainer.new()
	cards.add_theme_constant_override("h_separation", 14)
	cards.add_theme_constant_override("v_separation", 14)
	section.add_child(cards)
	for dato in [["Usuarios", "148 cuentas"], ["Sistema", "Ubuntu 22.04"], ["Registros", "1.284 eventos"]]:
		var card := _web_card(20)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cards.add_child(ui_panel_root(card))
		card.add_child(_web_label(str(dato[0]), 10, WEB_MUTED, true))
		card.add_child(_web_label(str(dato[1]), 19, WEB_TEXT, true))
	var action := _web_card(22)
	var action_root := ui_panel_root(action)
	action_root.custom_minimum_size.x = 460
	section.add_child(action_root)
	action.add_child(_web_label("Paso 2/2 · Inyección en el buscador", 17, WEB_TEXT, true))
	action.add_child(_web_body("Usa UNION SELECT para extraer la tabla secret_notes y capturar la flag.", 12, WEB_MUTED))
	var abrir := _web_button("Abrir buscador", WEB_TEAL, 40, true)
	abrir.pressed.connect(func(): _navegar_a("search"))
	action.add_child(abrir)
	if _dump_obtenido:
		action.add_child(_web_label(str(_cfg.get("flag_sql", "")), 13, WEB_AMBER, true))

func _construir_pagina_busqueda() -> void:
	var section := _web_section(34, 32, 36)
	section.add_child(_web_label("BUSCADOR INTERNO", 10, WEB_TEAL, true))
	section.add_child(_web_label("Consulta documentación y notas", 28, WEB_TEXT, true, true))
	var card := _web_card(24)
	ui_panel_root(card).custom_minimum_size.x = 620
	section.add_child(ui_panel_root(card))
	card.add_child(_web_label("Término de búsqueda", 11, WEB_TEXT, true))
	_search_input = _web_input("política")
	card.add_child(_search_input)
	var buscar := _web_button("Buscar", WEB_BLUE, 40, true)
	buscar.pressed.connect(_on_search_enviar)
	card.add_child(buscar)
	card.add_child(_web_separator())
	_resultado_busqueda = ui_rich(12, 150)
	_resultado_busqueda.text = _resultado_dump if not _resultado_dump.is_empty() else "[color=#6b8199]Resultados de la consulta...[/color]"
	card.add_child(_resultado_busqueda)

func _construir_pagina_perfil() -> void:
	var section := _web_section(34, 32, 36)
	section.add_child(_web_label("MI PERFIL  /  AVATAR", 10, WEB_TEAL, true))
	section.add_child(_web_label("Personaliza tu avatar SVG", 28, WEB_TEXT, true, true))
	section.add_child(_web_body("El equipo de administración abre automáticamente cada avatar publicado.", 13, WEB_MUTED))
	var card := _web_card(24)
	ui_panel_root(card).custom_minimum_size.x = 680
	section.add_child(ui_panel_root(card))
	card.add_child(_web_label("Nombre del archivo", 11, WEB_TEXT, true))
	_svg_nombre_input = _web_input("avatar.svg")
	_svg_nombre_input.text = str(_cfg.get("archivo_svg", "avatar.svg"))
	card.add_child(_svg_nombre_input)
	card.add_child(_web_label("Contenido SVG", 11, WEB_TEXT, true))
	_svg_contenido_input = _web_text_edit(150)
	_svg_contenido_input.text = str(_cfg.get("contenido_svg", ""))
	card.add_child(_svg_contenido_input)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 10)
	card.add_child(actions)
	var publicar := _web_button("Publicar avatar", WEB_BLUE, 40, true)
	publicar.pressed.connect(_on_upload_svg)
	actions.add_child(publicar)
	var ver := _web_button("Ver avatar", WEB_TEAL, 40, false)
	ver.pressed.connect(func(): _navegar_a("preview"))
	actions.add_child(ver)
	if _cookie_robada:
		card.add_child(_web_label("El administrador ya visitó el avatar. Revisa DEVTOOLS → RED.", 11, WEB_GREEN, true))

func _construir_pagina_preview() -> void:
	var section := _web_section(34, 32, 36)
	section.add_child(_web_label("AVATAR PUBLICADO", 10, WEB_TEAL, true))
	section.add_child(_web_label("Vista previa del recurso", 28, WEB_TEXT, true, true))
	var card := _web_card(24)
	ui_panel_root(card).custom_minimum_size.x = 560
	section.add_child(ui_panel_root(card))
	if not _svg_publicado:
		card.add_child(_web_body("Todavía no se ha publicado ningún avatar.", 13, WEB_MUTED))
		return
	card.add_child(_web_label("/uploads/%s" % str(_cfg.get("archivo_svg", "avatar.svg")), 13, WEB_BLUE, true))
	card.add_child(_web_separator())
	card.add_child(_web_body("El navegador del administrador ejecutó el <script> del SVG y envió su cookie a attacker.lab.", 13, WEB_TEXT))
	card.add_child(_web_label(_cookie_capturada if not _cookie_capturada.is_empty() else "Cookie no capturada", 12, WEB_AMBER, true))
	var dev := _web_button("Abrir DEVTOOLS → RED", WEB_TEAL, 38, true)
	dev.pressed.connect(func():
		_seccion_devtools = "RED"
		_mostrar_dock_auditor()
		_actualizar_devtools()
	)
	card.add_child(dev)

func _construir_pagina_admin() -> void:
	var section := _web_section(34, 32, 36)
	if not _cookie_admin:
		section.add_child(_web_label("HTTP/1.1 403 FORBIDDEN", 12, WEB_RED, true))
		section.add_child(_web_label("Acceso de administrador requerido", 28, WEB_TEXT, true, true))
		section.add_child(_web_body("Tu cookie actual es de invitado. Abre DEVTOOLS → COOKIES y sustituye el valor capturado.", 13, WEB_MUTED))
		var boton := _web_button("Abrir DEVTOOLS → COOKIES", WEB_AMBER, 40, true)
		boton.pressed.connect(func():
			_seccion_devtools = "COOKIES"
			_mostrar_dock_auditor()
			_actualizar_devtools()
		)
		section.add_child(boton)
		return
	section.add_child(_web_label("●  SESIÓN DE ADMINISTRADOR ACTIVA", 10, WEB_GREEN, true))
	section.add_child(_web_label("Panel de administración", 30, WEB_TEXT, true, true))
	section.add_child(_web_body("La cookie sustituida ha sido aceptada por el servidor.", 13, WEB_MUTED))
	var card := _web_card(22)
	ui_panel_root(card).custom_minimum_size.x = 480
	section.add_child(ui_panel_root(card))
	card.add_child(_web_label("FLAG DEL PANEL", 10, WEB_MUTED, true))
	card.add_child(_web_label(str(_cfg.get("flag_cookie", "")), 18, WEB_AMBER, true))
	var entrar := _web_button("Confirmar acceso", WEB_GREEN, 40, true)
	entrar.pressed.connect(_on_admin_enviar)
	card.add_child(entrar)

func _construir_pagina_comprometida() -> void:
	var header := _web_section(32, 28, 26)
	var banner := _web_label("●  SESIÓN DE ADMINISTRADOR ACTIVA", 10, WEB_GREEN, true)
	banner.add_theme_stylebox_override("normal", _web_sb(Color("#eaf8f0"), WEB_GREEN, 1, 5, 7))
	header.add_child(banner)
	header.add_child(_web_label("Panel de administración", 30, WEB_TEXT, true))
	header.add_child(_web_body("La superficie web está comprometida. Continúa desde una sesión de shell.", 13, WEB_MUTED))
	var section := _web_section(32, 0, 38)
	var action := _web_card(22)
	ui_panel_root(action).custom_minimum_size.x = 460
	section.add_child(ui_panel_root(action))
	action.add_child(_web_label("Auditoría del sistema", 17, WEB_TEXT, true))
	action.add_child(_web_body("Ejecuta LinPEAS y analiza los binarios SUID desde la terminal.", 12, WEB_MUTED))
	var abrir := _web_button("Abrir terminal SSH", WEB_TEAL, 40, true)
	abrir.pressed.connect(_abrir_terminal)
	action.add_child(abrir)

func _construir_devtools() -> Control:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", ui_stylebox(Color("#081119"), COLOR_BORDER, 1, 6, 0))
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_top", 4)
	margin.add_theme_constant_override("margin_right", 8)
	margin.add_theme_constant_override("margin_bottom", 4)
	panel.add_child(margin)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	margin.add_child(vb)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	vb.add_child(header)
	_dock_toggle = ui_button("▸  DEVTOOLS", COLOR_AMBER, 22)
	_dock_toggle.flat = true
	_dock_toggle.pressed.connect(_alternar_dock_auditor)
	header.add_child(_dock_toggle)
	header.add_child(ui_label("CONSOLA · RED · COOKIES", 9, COLOR_MUTED))

	_dock_cuerpo = VBoxContainer.new()
	_dock_cuerpo.add_theme_constant_override("separation", 4)
	_dock_cuerpo.hide()
	vb.add_child(_dock_cuerpo)

	var tabs := HFlowContainer.new()
	tabs.add_theme_constant_override("h_separation", 5)
	_dock_cuerpo.add_child(tabs)
	for seccion in ["CONSOLA", "RED", "COOKIES"]:
		var b := ui_button(seccion, COLOR_CYAN if seccion == _seccion_devtools else COLOR_MUTED, 24)
		b.pressed.connect(_seleccionar_devtools.bind(seccion))
		tabs.add_child(b)

	_devtools_panel = VBoxContainer.new()
	_devtools_panel.add_theme_constant_override("separation", 5)
	_dock_cuerpo.add_child(_devtools_panel)

	_response = ui_rich(11, 64)
	_response.text = _respuesta_inicial_dock()
	_response.add_theme_stylebox_override("normal", ui_stylebox(Color("#04080b"), Color("#15222c"), 1, 4, 7))
	_dock_cuerpo.add_child(_response)
	_actualizar_devtools()
	return panel

func _seleccionar_devtools(seccion: String) -> void:
	_seccion_devtools = seccion
	_mostrar_dock_auditor()
	_actualizar_devtools()

func _actualizar_devtools() -> void:
	if not is_instance_valid(_devtools_panel):
		return
	for child in _devtools_panel.get_children():
		_devtools_panel.remove_child(child)
		child.queue_free()
	match _seccion_devtools:
		"CONSOLA":
			_construir_devtools_consola()
		"RED":
			_construir_devtools_red()
		"COOKIES":
			_construir_devtools_cookies()

func _construir_devtools_consola() -> void:
	_devtools_panel.add_child(ui_label("ACCIONES RÁPIDAS", 9, COLOR_MUTED, true))
	var chips := HFlowContainer.new()
	chips.add_theme_constant_override("h_separation", 6)
	chips.add_theme_constant_override("v_separation", 5)
	_devtools_panel.add_child(chips)
	match _fase():
		FASE_SQLI:
			if not _sesion_iniciada:
				for payload in _cfg.get("opciones_payload_login", []):
					chips.add_child(_chip_payload(str(payload)))
			elif not _dump_obtenido:
				for payload in _cfg.get("opciones_payload_dump", []):
					chips.add_child(_chip_payload(str(payload)))
			else:
				chips.add_child(ui_label("Fase completada.", 10, COLOR_GREEN))
		FASE_XSS:
			if not _svg_publicado:
				for payload in _cfg.get("payloads_xss", []):
					chips.add_child(_chip_payload(str(payload)))
				var btn_restaurar := ui_button("SVG BASE", COLOR_CYAN, 24)
				btn_restaurar.pressed.connect(func():
					if is_instance_valid(_svg_contenido_input):
						_svg_contenido_input.text = str(_cfg.get("contenido_svg", ""))
				)
				chips.add_child(btn_restaurar)
			else:
				var abrir_red := ui_button("VER COOKIE CAPTURADA", COLOR_AMBER, 24)
				abrir_red.pressed.connect(func(): _seleccionar_devtools("RED"))
				chips.add_child(abrir_red)
		_:
			chips.add_child(ui_label("Sin acciones rápidas en esta fase.", 10, COLOR_MUTED))
	if _fase() == FASE_XSS and _cookie_robada:
		var cookie_chip := ui_button("IR A COOKIES", COLOR_GREEN, 24)
		cookie_chip.pressed.connect(func(): _seleccionar_devtools("COOKIES"))
		chips.add_child(cookie_chip)

func _chip_payload(payload: String) -> Button:
	var chip := ui_button(payload, COLOR_AMBER, 24)
	chip.tooltip_text = "Insertar payload en el formulario activo"
	chip.pressed.connect(func(): _insertar_payload(payload))
	return chip

func _construir_devtools_red() -> void:
	_devtools_panel.add_child(ui_label("PETICIONES OBSERVADAS", 9, COLOR_MUTED, true))
	_network_view = ui_rich(10, 72)
	var lineas: Array[String] = []
	for entrada in _network_log:
		lineas.append("[color=#6b8199]> %s[/color]" % str(entrada))
	if _cookie_robada and _cookie_capturada.is_empty() == false:
		lineas.append("[color=#ffb020]Cookie exfiltrada → %s[/color]" % _cookie_capturada)
	_network_view.text = "\n".join(lineas) if not lineas.is_empty() else "[color=#6b8199]> Sin tráfico registrado.[/color]"
	_devtools_panel.add_child(_network_view)
	if _fase() == FASE_XSS and _cookie_robada:
		var copiar := ui_button("COPIAR COOKIE AL EDITOR", COLOR_GREEN, 25)
		copiar.pressed.connect(func():
			if is_instance_valid(_cookie_input):
				_cookie_input.text = _cookie_capturada
			_seleccionar_devtools("COOKIES")
		)
		_devtools_panel.add_child(copiar)

func _construir_devtools_cookies() -> void:
	_devtools_panel.add_child(ui_label("APPLICATION  /  COOKIES", 9, COLOR_MUTED, true))
	_cookie_actual_label = ui_label("Valor actual: %s" % (_cookie_actual if not _cookie_actual.is_empty() else str(_cfg.get("cookie_victima", ""))), 10, COLOR_MUTED)
	_devtools_panel.add_child(_cookie_actual_label)
	if _fase() != FASE_XSS:
		_devtools_panel.add_child(ui_label("Esta fase no usa cookies editables.", 10, COLOR_MUTED))
		return
	_cookie_input = ui_line_edit("session=...")
	_cookie_input.text = str(_cfg.get("cookie_victima", ""))
	_devtools_panel.add_child(_cookie_input)
	var aplicar := ui_button("APLICAR COOKIE", COLOR_GREEN, 28)
	aplicar.pressed.connect(_on_cookie_aplicar)
	_devtools_panel.add_child(aplicar)
	if _cookie_admin:
		_devtools_panel.add_child(ui_label("Cookie de administrador activa.", 10, COLOR_GREEN, true))

func _alternar_dock_auditor() -> void:
	_dock_abierto = not _dock_abierto
	if is_instance_valid(_dock_cuerpo):
		_dock_cuerpo.visible = _dock_abierto
	if is_instance_valid(_dock_toggle):
		_dock_toggle.text = "%s  DEVTOOLS" % ("▾" if _dock_abierto else "▸")

func _mostrar_dock_auditor() -> void:
	if not _dock_abierto:
		_alternar_dock_auditor()

func _respuesta_inicial_dock() -> String:
	match _fase():
		FASE_SQLI:
			return "[color=#6b8199]> Login vulnerable a SQLi; después busca con UNION.[/color]"
		FASE_XSS:
			return "[color=#6b8199]> Publica un SVG y revisa la petición al colector.[/color]"
		FASE_PRIVESC:
			return "[color=#6b8199]> Sesión HTTP comprometida. Usa la terminal.[/color]"
		_:
			return "[color=#6b8199]> Esperando petición al servidor...[/color]"

func _insertar_payload(payload: String) -> void:
	if _fase() == FASE_SQLI:
		if _sesion_iniciada and is_instance_valid(_search_input):
			_search_input.text = payload
			_search_input.caret_column = payload.length()
		elif is_instance_valid(_user_input):
			_user_input.text = payload
			_user_input.caret_column = payload.length()
			if is_instance_valid(_pass_input) and _pass_input.text.is_empty():
				_pass_input.text = "x"
	elif _fase() == FASE_XSS and is_instance_valid(_svg_contenido_input):
		var actual := _svg_contenido_input.text
		_svg_contenido_input.text = actual.replace("</svg>", "%s\n</svg>" % payload)
	_notificar("Payload insertado en el formulario activo.", COLOR_AMBER)

func _on_tutorial_probe() -> void:
	if not _host or not _host.has_method("solicitar_probe_web"):
		return
	var result: Dictionary = _host.solicitar_probe_web()
	_respuesta_actual = str(result.get("respuesta", "[color=#39ff88]HTTP/1.1 200 OK[/color]"))
	_response.text = _respuesta_actual
	_mostrar_dock_auditor()

func _on_login_enviar() -> void:
	if not _host or not _host.has_method("solicitar_login"):
		return
	var usuario := _user_input.text if is_instance_valid(_user_input) else ""
	var clave := _pass_input.text if is_instance_valid(_pass_input) else ""
	var result: Dictionary = _host.solicitar_login(usuario, clave)
	_respuesta_actual = str(result.get("respuesta", "[color=#ff4d5e]Sin respuesta del servidor.[/color]"))
	_response.text = _respuesta_actual
	_mostrar_dock_auditor()

func _on_search_enviar() -> void:
	if not _host or not _host.has_method("solicitar_busqueda"):
		return
	var termino := _search_input.text if is_instance_valid(_search_input) else ""
	var result: Dictionary = _host.solicitar_busqueda(termino)
	_respuesta_actual = str(result.get("respuesta", "[color=#ff4d5e]Sin respuesta del servidor.[/color]"))
	_response.text = _respuesta_actual
	if is_instance_valid(_resultado_busqueda):
		_resultado_busqueda.text = _respuesta_actual
	_mostrar_dock_auditor()

func _on_upload_svg() -> void:
	if not _host or not _host.has_method("solicitar_subida_svg"):
		return
	var nombre := _svg_nombre_input.text if is_instance_valid(_svg_nombre_input) else "avatar.svg"
	var contenido := _svg_contenido_input.text if is_instance_valid(_svg_contenido_input) else ""
	var result: Dictionary = _host.solicitar_subida_svg(nombre, contenido)
	_respuesta_actual = str(result.get("respuesta", "[color=#ff4d5e]Sin respuesta del servidor.[/color]"))
	_response.text = _respuesta_actual
	_mostrar_dock_auditor()

func _on_cookie_aplicar() -> void:
	if not _host or not _host.has_method("aplicar_cookie_admin"):
		return
	var valor := _cookie_input.text if is_instance_valid(_cookie_input) else ""
	var result: Dictionary = _host.aplicar_cookie_admin(valor)
	_respuesta_actual = str(result.get("respuesta", "[color=#ff4d5e]Cookie no aplicada.[/color]"))
	_response.text = _respuesta_actual
	_mostrar_dock_auditor()

func _on_admin_enviar() -> void:
	if not _host or not _host.has_method("solicitar_admin"):
		return
	var result: Dictionary = _host.solicitar_admin()
	_respuesta_actual = str(result.get("respuesta", "[color=#ff4d5e]Sin respuesta del servidor.[/color]"))
	_response.text = _respuesta_actual
	_mostrar_dock_auditor()

func _abrir_terminal() -> void:
	if _host and _host.has_method("abrir_app"):
		_host.abrir_app("terminal")

func _notificar(texto: String, color: Color) -> void:
	if _host and _host.has_method("notificar"):
		_host.notificar(texto, color)

func _web_section(pad_x: int, pad_top: int, pad_bottom: int) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", _web_sb(WEB_BG, Color.TRANSPARENT, 0, 0, 0))
	_page_body.add_child(panel)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", pad_x)
	margin.add_theme_constant_override("margin_right", pad_x)
	margin.add_theme_constant_override("margin_top", pad_top)
	margin.add_theme_constant_override("margin_bottom", pad_bottom)
	panel.add_child(margin)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	margin.add_child(vb)
	return vb

func _web_card(pad: int) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _web_sb(WEB_SURFACE, WEB_BORDER, 1, 10, 0))
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", pad)
	margin.add_theme_constant_override("margin_right", pad)
	margin.add_theme_constant_override("margin_top", pad)
	margin.add_theme_constant_override("margin_bottom", pad)
	panel.add_child(margin)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	margin.add_child(vb)
	return vb

func _web_label(texto: String, tamano: int, color: Color, bold: bool = false, multilinea: bool = false) -> Label:
	var lbl := ui_label(texto, tamano, color, bold)
	if multilinea:
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return lbl

func _web_body(texto: String, tamano: int, color: Color, bold: bool = false) -> Label:
	var lbl := _web_label(texto, tamano, color, bold, true)
	return lbl

func _web_button(texto: String, color: Color, alto: int, relleno: bool) -> Button:
	var btn := Button.new()
	btn.text = texto
	btn.custom_minimum_size.y = alto
	btn.add_theme_font_override("font", FONT_BOLD)
	btn.add_theme_font_size_override("font_size", 11)
	if relleno:
		btn.add_theme_color_override("font_color", Color.WHITE)
		btn.add_theme_color_override("font_hover_color", Color.WHITE)
		btn.add_theme_color_override("font_pressed_color", Color.WHITE)
		btn.add_theme_stylebox_override("normal", _web_sb(color, color, 1, 6, 10))
		btn.add_theme_stylebox_override("hover", _web_sb(color.lightened(0.1), color.lightened(0.1), 1, 6, 10))
		btn.add_theme_stylebox_override("pressed", _web_sb(color.darkened(0.08), color.darkened(0.08), 1, 6, 10))
	else:
		btn.add_theme_color_override("font_color", color)
		btn.add_theme_color_override("font_hover_color", color.darkened(0.12))
		btn.add_theme_stylebox_override("normal", _web_sb(WEB_SURFACE, WEB_BORDER, 1, 6, 10))
		btn.add_theme_stylebox_override("hover", _web_sb(Color("#f5f9fd"), color, 1, 6, 10))
	return btn

func _web_input(placeholder: String) -> LineEdit:
	var le := ui_line_edit(placeholder)
	le.add_theme_color_override("font_color", WEB_TEXT)
	le.add_theme_color_override("font_placeholder_color", Color("#8a9aae"))
	le.add_theme_color_override("caret_color", WEB_BLUE)
	le.add_theme_stylebox_override("normal", _web_sb(Color("#f8fafc"), WEB_BORDER, 1, 5, 9))
	le.add_theme_stylebox_override("focus", _web_sb(Color.WHITE, WEB_BLUE, 1, 5, 9))
	return le

func _web_text_edit(alto: int) -> TextEdit:
	var te := ui_text_edit(alto)
	te.add_theme_color_override("font_color", WEB_TEXT)
	te.add_theme_color_override("caret_color", WEB_BLUE)
	te.add_theme_stylebox_override("normal", _web_sb(Color("#f8fafc"), WEB_BORDER, 1, 5, 8))
	te.add_theme_stylebox_override("focus", _web_sb(Color.WHITE, WEB_BLUE, 1, 5, 8))
	return te

func _web_separator() -> HSeparator:
	var sep := HSeparator.new()
	sep.add_theme_constant_override("separation", 4)
	return sep

func _web_sb(bg: Color, border: Color, width: int, radius: int, pad: int) -> StyleBoxFlat:
	var sb := ui_stylebox(bg, border, width, radius, pad)
	if pad > 0:
		sb.content_margin_top = max(2, pad - 4)
		sb.content_margin_bottom = max(2, pad - 4)
	return sb
