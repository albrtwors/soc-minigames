extends LabAppWindow

const FASE_TUTORIAL := 0
const FASE_SQLI := 1
const FASE_WAF := 2
const FASE_PRIVESC := 3

const WEB_BG := Color("#eef3f8")
const WEB_BG_ALT := Color("#e5edf5")
const WEB_SURFACE := Color("#ffffff")
const WEB_NAVY := Color("#0b1f34")
const WEB_NAVY_ALT := Color("#123554")
const WEB_TEXT := Color("#152536")
const WEB_MUTED := Color("#64748b")
const WEB_BORDER := Color("#d4dfe9")
const WEB_BLUE := Color("#1667c9")
const WEB_TEAL := Color("#0f8f83")
const WEB_GREEN := Color("#15915b")
const WEB_RED := Color("#c93b4b")
const WEB_AMBER := Color("#a76500")

var _host: Node
var _cfg: Dictionary = {}
var _url_input: LineEdit
var _page_body: VBoxContainer
var _response: RichTextLabel
var _user_input: LineEdit
var _pass_input: LineEdit
var _file_input: LineEdit
var _shell_input: TextEdit
var _scroll_principal: ScrollContainer
var _dock_cuerpo: VBoxContainer
var _dock_toggle: Button
var _dock_abierto: bool = false

func inicializar_app(config: Dictionary, host: Node) -> void:
	_cfg = config
	_host = host
	var host_name: String = str(_cfg.get("host", "portal.nexuscorp.lab"))
	configurar_ventana("NexusCorp Portal — Browser", COLOR_CYAN, Vector2(1080, 700))
	_construir_interfaz()
	_notificar("Navegador abierto en https://%s" % host_name, COLOR_CYAN)

func _fase() -> int:
	return int(_cfg.get("fase", 0))

func _construir_interfaz() -> void:
	var content := get_content()
	content.add_child(_construir_pestanas())
	content.add_child(_construir_barra_navegador())

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = false
	content.add_child(scroll)
	_scroll_principal = scroll

	var fondo_web := PanelContainer.new()
	fondo_web.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fondo_web.add_theme_stylebox_override("panel", _web_sb(WEB_BG, Color.TRANSPARENT, 0, 0, 0))
	scroll.add_child(fondo_web)

	_page_body = VBoxContainer.new()
	_page_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_page_body.add_theme_constant_override("separation", 0)
	fondo_web.add_child(_page_body)

	_construir_sitio()
	content.add_child(_construir_dock_auditor())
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
	margin.add_theme_constant_override("margin_bottom", 0)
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
	var favicon := ui_label("◈", 12, WEB_TEAL, true)
	th.add_child(favicon)
	var tab_title := ui_label("NexusCorp Portal", 10, COLOR_TEXT, true)
	tab_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tab_title.clip_text = true
	th.add_child(tab_title)
	th.add_child(ui_label("✕", 10, COLOR_MUTED))
	row.add_child(tab)

	var nueva := ui_button("+", COLOR_MUTED, 24)
	nueva.custom_minimum_size.x = 28
	nueva.tooltip_text = "Nueva pestaña"
	nueva.pressed.connect(func(): _notificar("El laboratorio usa una única pestaña.", COLOR_MUTED))
	row.add_child(nueva)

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
		b.disabled = true
		row.add_child(b)

	row.add_child(ui_label("🔒", 12, WEB_GREEN))

	_url_input = ui_line_edit("")
	_url_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_url_input.text = "https://%s%s" % [str(_cfg.get("host", "portal.nexuscorp.lab")), _ruta_actual()]
	_url_input.editable = false
	row.add_child(_url_input)

	var audit_badge := ui_label("AUDIT", 9, COLOR_AMBER, true)
	audit_badge.add_theme_stylebox_override("normal", ui_stylebox(Color("#211b0b"), COLOR_AMBER, 1, 4, 5))
	row.add_child(audit_badge)

	var go_btn := ui_button("IR", COLOR_CYAN, 26)
	go_btn.pressed.connect(func(): _notificar("Petición GET enviada al servidor simulado.", COLOR_CYAN))
	row.add_child(go_btn)
	return panel

func _ruta_actual() -> String:
	match _fase():
		FASE_SQLI:
			return str(_cfg.get("endpoint_login", "/login.php"))
		FASE_WAF:
			return "/admin/upload.php"
		FASE_PRIVESC:
			return "/admin/dashboard.php"
		_:
			return "/"

func _construir_sitio() -> void:
	for child in _page_body.get_children():
		_page_body.remove_child(child)
		child.queue_free()

	_construir_nav_sitio()
	match _fase():
		FASE_TUTORIAL:
			_construir_pagina_tutorial()
		FASE_SQLI:
			_construir_pagina_login()
		FASE_WAF:
			_construir_pagina_admin()
		FASE_PRIVESC:
			_construir_pagina_comprometida()
		_:
			_page_body.add_child(ui_label("Aplicación no disponible.", 12, WEB_MUTED))
	_construir_footer()

func _construir_nav_sitio() -> void:
	var nav := PanelContainer.new()
	var sb := _web_sb(WEB_NAVY, Color.TRANSPARENT, 0, 0, 0)
	nav.add_theme_stylebox_override("panel", sb)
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
	var marca := _web_label("NEXUS", 20, Color.WHITE, true)
	logo.add_child(marca)
	var corp := _web_label("CORP", 9, Color("#57d6c7"), true)
	corp.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	logo.add_child(corp)
	row.add_child(logo)

	var links := HBoxContainer.new()
	links.add_theme_constant_override("separation", 4)
	for texto in ["Plataforma", "Soluciones", "Compañía", "Soporte"]:
		var link := _web_nav_link(texto)
		links.add_child(link)
	row.add_child(links)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)

	var estado := _web_label("●  SISTEMAS OPERATIVOS", 9, Color("#69d39b"), true)
	row.add_child(estado)

	var avatar := _web_label("AR", 10, Color.WHITE, true)
	avatar.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	avatar.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	avatar.custom_minimum_size = Vector2(30, 30)
	avatar.add_theme_stylebox_override("normal", _web_sb(WEB_NAVY_ALT, Color("#2d5a7a"), 1, 15, 0))
	row.add_child(avatar)

func _web_nav_link(texto: String) -> Button:
	var btn := Button.new()
	btn.text = texto
	btn.flat = true
	btn.add_theme_font_override("font", FONT_MAIN)
	btn.add_theme_font_size_override("font_size", 11)
	btn.add_theme_color_override("font_color", Color("#b9c9d8"))
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.pressed.connect(func(): _notificar("Sección «%s» fuera del alcance del laboratorio." % texto, COLOR_MUTED))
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
	row.add_child(_web_label("© 2026 NexusCorp Systems", 10, Color("#95a9bb")))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)
	row.add_child(_web_label("Privacidad", 10, Color("#95a9bb")))
	row.add_child(_web_label("Términos", 10, Color("#95a9bb")))
	row.add_child(_web_label("Estado", 10, Color("#95a9bb")))

func _construir_pagina_tutorial() -> void:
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
	var subtitulo := _web_body("Centraliza el acceso, la gestión documental y el soporte de tus equipos con la plataforma corporativa de NexusCorp.", 14, WEB_MUTED)
	left.add_child(subtitulo)
	var acciones := HBoxContainer.new()
	acciones.add_theme_constant_override("separation", 10)
	var explorar := _web_button("Explorar plataforma", WEB_BLUE, 40, true)
	explorar.pressed.connect(func(): _notificar("Área de demostración del portal corporativo.", WEB_BLUE))
	acciones.add_child(explorar)
	var demo_btn := _web_button("Ver demo", WEB_BLUE, 40, false)
	demo_btn.pressed.connect(_on_tutorial_probe)
	acciones.add_child(demo_btn)
	left.add_child(acciones)

	var status_card := _web_card(20)
	var status_root := ui_panel_root(status_card)
	status_root.custom_minimum_size.x = 300
	columns.add_child(status_root)
	status_card.add_child(_web_label("ESTADO DE LA PLATAFORMA", 10, WEB_MUTED, true))
	status_card.add_child(_web_label("Todos los servicios operativos", 18, WEB_TEXT, true, true))
	status_card.add_child(_web_separator())
	for servicio in [["Portal de clientes", "99.99%"], ["API de operaciones", "99.98%"], ["Soporte empresarial", "100%"], ["Gestión documental", "99.96%"]]:
		var fila := HBoxContainer.new()
		fila.add_theme_constant_override("separation", 8)
		fila.add_child(_web_label("●", 9, WEB_GREEN, true))
		fila.add_child(_web_label(str(servicio[0]), 11, WEB_TEXT))
		var sp := Control.new()
		sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fila.add_child(sp)
		fila.add_child(_web_label(str(servicio[1]), 11, WEB_MUTED))
		status_card.add_child(fila)

	var features := _web_section(30, 0, 30)
	var cards := HBoxContainer.new()
	cards.add_theme_constant_override("separation", 16)
	features.add_child(cards)
	for feature in [
		["Visibilidad total", "Supervisa el estado de cada servicio desde una única consola."],
		["Acceso seguro", "Autenticación centralizada y políticas de acceso por rol."],
		["Soporte 24/7", "Un equipo especializado disponible en cualquier zona horaria."],
	]:
		var card := _web_card(18)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cards.add_child(ui_panel_root(card))
		card.add_child(_web_label("◈", 18, WEB_TEAL, true))
		card.add_child(_web_label(str(feature[0]), 15, WEB_TEXT, true))
		card.add_child(_web_body(str(feature[1]), 12, WEB_MUTED))

	var acceso := _web_section(30, 20, 36)
	var demo := _web_card(22)
	var demo_root := ui_panel_root(demo)
	demo_root.custom_minimum_size.x = 480
	acceso.add_child(demo_root)
	demo.add_child(_web_label("PRUEBA DE ACCESO AL PORTAL", 10, WEB_MUTED, true))
	demo.add_child(_web_label("Valida la conectividad con el servidor de autenticación.", 16, WEB_TEXT, true, true))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	demo.add_child(row)
	row.add_child(_web_label("Usuario", 11, WEB_MUTED))
	var demo_user := _web_input("admin")
	demo_user.text = "admin"
	demo_user.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(demo_user)
	var probar := _web_button("Comprobar servidor", WEB_BLUE, 38, true)
	probar.pressed.connect(_on_tutorial_probe)
	row.add_child(probar)

func _construir_pagina_login() -> void:
	var section := _web_section(32, 40, 42)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 24)
	section.add_child(columns)

	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 200
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 14)
	columns.add_child(left)
	left.add_child(_web_label("PORTAL DE CLIENTES", 10, WEB_TEAL, true))
	left.add_child(_web_label("Tu operación continúa aquí.", 34, WEB_TEXT, true, true))
	left.add_child(_web_body("Accede a los paneles de servicio, documentación y herramientas de colaboración de NexusCorp.", 14, WEB_MUTED))
	left.add_child(_web_separator())
	for item in ["Panel de operaciones en tiempo real", "Gestión de incidencias y solicitudes", "Documentación y recursos compartidos"]:
		var fila := HBoxContainer.new()
		fila.add_theme_constant_override("separation", 9)
		fila.add_child(_web_label("✓", 12, WEB_GREEN, true))
		fila.add_child(_web_body(item, 12, WEB_TEXT))
		left.add_child(fila)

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

	var opts := HBoxContainer.new()
	var remember := CheckBox.new()
	remember.text = "Recordarme"
	remember.add_theme_font_override("font", FONT_MAIN)
	remember.add_theme_font_size_override("font_size", 10)
	remember.add_theme_color_override("font_color", WEB_MUTED)
	opts.add_child(remember)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	opts.add_child(sp)
	opts.add_child(_web_label("¿Olvidaste tu contraseña?", 10, WEB_BLUE))
	card.add_child(opts)

	var entrar := _web_button("Entrar al portal", WEB_BLUE, 42, true)
	entrar.pressed.connect(_on_login_enviar)
	card.add_child(entrar)

	var divider := HBoxContainer.new()
	divider.add_theme_constant_override("separation", 9)
	var l1 := HSeparator.new()
	l1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	divider.add_child(l1)
	divider.add_child(_web_label("o", 10, WEB_MUTED))
	var l2 := HSeparator.new()
	l2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	divider.add_child(l2)
	card.add_child(divider)

	var sso := _web_button("Continuar con SSO corporativo", WEB_BLUE, 38, false)
	sso.pressed.connect(func(): _notificar("SSO corporativo no disponible en este laboratorio.", WEB_MUTED))
	card.add_child(sso)

func _construir_pagina_admin() -> void:
	var header := _web_section(34, 28, 26)
	header.add_child(_web_label("ADMINISTRACIÓN  /  CONTENIDO  /  SUBIR ARCHIVO", 9, WEB_MUTED, true))
	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 12)
	header.add_child(title_row)
	title_row.add_child(_web_label("Biblioteca de medios", 30, WEB_TEXT, true))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_row.add_child(sp)
	var waf := _web_label("WAF ACTIVO", 9, WEB_AMBER, true)
	waf.add_theme_stylebox_override("normal", _web_sb(Color("#fff4dd"), Color("#e3b35f"), 1, 4, 6))
	title_row.add_child(waf)

	var section := _web_section(34, 0, 34)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 16)
	section.add_child(columns)

	var main := _web_card(24)
	main.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(ui_panel_root(main))
	main.add_child(_web_label("Subir un archivo", 20, WEB_TEXT, true))
	main.add_child(_web_body("Selecciona un recurso para publicarlo en la biblioteca corporativa.", 12, WEB_MUTED))

	var drop := PanelContainer.new()
	drop.add_theme_stylebox_override("panel", _web_sb(Color("#f7fafc"), Color("#c6d4e2"), 1, 8, 18))
	main.add_child(drop)
	var drop_vb := VBoxContainer.new()
	drop_vb.add_theme_constant_override("separation", 5)
	drop.add_child(drop_vb)
	drop_vb.add_child(_web_label("↑", 22, WEB_BLUE, true))
	drop_vb.add_child(_web_body("Arrastra un archivo o introduce su nombre", 11, WEB_MUTED))

	main.add_child(_web_label("Nombre del archivo", 11, WEB_TEXT, true))
	_file_input = _web_input("shell.php")
	_file_input.text = "shell.php"
	main.add_child(_file_input)

	main.add_child(_web_label("Contenido del archivo", 11, WEB_TEXT, true))
	_shell_input = _web_text_edit(102)
	_shell_input.text = str(_cfg.get("contenido_shell", "<?php system($_GET['cmd']); ?>"))
	main.add_child(_shell_input)

	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 10)
	main.add_child(actions)
	var subir := _web_button("Publicar archivo", WEB_BLUE, 40, true)
	subir.pressed.connect(_on_upload_web)
	actions.add_child(subir)
	var cancelar := _web_button("Cancelar", WEB_BLUE, 40, false)
	cancelar.pressed.connect(func(): _notificar("Carga cancelada por el usuario.", WEB_MUTED))
	actions.add_child(cancelar)

	var side := _web_card(20)
	var side_root := ui_panel_root(side)
	side_root.custom_minimum_size.x = 280
	columns.add_child(side_root)
	side.add_child(_web_label("Políticas de carga", 15, WEB_TEXT, true))
	side.add_child(_web_body("El firewall inspecciona el nombre y el tipo del archivo antes de almacenarlo.", 11, WEB_MUTED))
	side.add_child(_web_separator())
	for regla in _cfg.get("reglas_waf", []):
		var fila := HBoxContainer.new()
		fila.add_theme_constant_override("separation", 7)
		fila.add_child(_web_label("•", 11, WEB_AMBER, true))
		fila.add_child(_web_body(str(regla), 10, WEB_TEXT))
		side.add_child(fila)
	side.add_child(_web_separator())
	side.add_child(_web_label("Última verificación: hace 2 minutos", 9, WEB_MUTED))

func _construir_pagina_comprometida() -> void:
	var header := _web_section(32, 28, 26)
	var banner := _web_label("●  SESIÓN DE ADMINISTRADOR ACTIVA", 10, WEB_GREEN, true)
	banner.add_theme_stylebox_override("normal", _web_sb(Color("#eaf8f0"), WEB_GREEN, 1, 5, 7))
	header.add_child(banner)
	header.add_child(_web_label("Panel de administración", 30, WEB_TEXT, true))
	header.add_child(_web_body("La superficie web está comprometida. El siguiente paso es enumerar el sistema operativo.", 13, WEB_MUTED))

	var section := _web_section(32, 0, 38)
	var cards := HFlowContainer.new()
	cards.add_theme_constant_override("h_separation", 14)
	cards.add_theme_constant_override("v_separation", 14)
	section.add_child(cards)
	for item in [
		["Usuarios", "148 cuentas activas", "12 nuevos esta semana"],
		["Sistema", "Ubuntu 22.04 LTS", "Kernel 5.15.0-91"],
		["Registros", "1.284 eventos", "Sin alertas críticas"],
	]:
		var card := _web_card(20)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cards.add_child(ui_panel_root(card))
		card.add_child(_web_label(str(item[0]), 10, WEB_MUTED, true))
		card.add_child(_web_label(str(item[1]), 19, WEB_TEXT, true))
		card.add_child(_web_label(str(item[2]), 10, WEB_MUTED))

	var action_card := _web_card(22)
	var action_root := ui_panel_root(action_card)
	action_root.custom_minimum_size.x = 460
	section.add_child(action_root)
	action_card.add_child(_web_label("Auditoría del sistema", 17, WEB_TEXT, true))
	action_card.add_child(_web_body("El panel web ya no ofrece nuevas rutas. Continúa desde una sesión de shell y revisa los privilegios del sistema.", 12, WEB_MUTED))
	var abrir := _web_button("Abrir terminal SSH", WEB_TEAL, 40, true)
	abrir.pressed.connect(_abrir_terminal)
	action_card.add_child(abrir)

func _construir_dock_auditor() -> Control:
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

	_dock_toggle = Button.new()
	_dock_toggle.flat = true
	_dock_toggle.text = "▸  AUDITOR TOOLS"
	_dock_toggle.tooltip_text = "Mostrar herramientas de auditoría"
	_dock_toggle.add_theme_font_override("font", FONT_BOLD)
	_dock_toggle.add_theme_font_size_override("font_size", 9)
	_dock_toggle.add_theme_color_override("font_color", COLOR_AMBER)
	_dock_toggle.add_theme_color_override("font_hover_color", COLOR_TEXT)
	_dock_toggle.custom_minimum_size.y = 20
	_dock_toggle.pressed.connect(_alternar_dock_auditor)
	header.add_child(_dock_toggle)

	var hint := ui_label(_pista_dock(), 9, COLOR_MUTED)
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.clip_text = true
	header.add_child(hint)
	header.add_child(ui_label("HTTP / DEVTOOLS", 9, COLOR_MUTED, true))

	_dock_cuerpo = VBoxContainer.new()
	_dock_cuerpo.add_theme_constant_override("separation", 4)
	_dock_cuerpo.hide()
	vb.add_child(_dock_cuerpo)

	var chips := HFlowContainer.new()
	chips.add_theme_constant_override("h_separation", 6)
	chips.add_theme_constant_override("v_separation", 5)
	_dock_cuerpo.add_child(chips)
	match _fase():
		FASE_TUTORIAL:
			var probar := ui_button("PROBAR RESPUESTA DEL SERVIDOR", COLOR_GREEN, 25)
			probar.pressed.connect(_on_tutorial_probe)
			chips.add_child(probar)
		FASE_SQLI:
			for payload in _cfg.get("opciones_payload", []):
				var chip := ui_button(str(payload), COLOR_AMBER, 25)
				chip.pressed.connect(_insertar_payload.bind(str(payload)))
				chips.add_child(chip)
		FASE_WAF:
			for accion in [["DOBLE EXT.", "doble"], ["MAYÚSCULAS .pHp", "mayus"], ["URL ENCODE", "encode"], ["RESTAURAR", "restaurar"]]:
				var chip := ui_button(str(accion[0]), COLOR_AMBER, 25)
				chip.pressed.connect(_transformar_archivo.bind(str(accion[1])))
				chips.add_child(chip)
		FASE_PRIVESC:
			var abrir := ui_button("ABRIR TERMINAL SSH", COLOR_GREEN, 25)
			abrir.pressed.connect(_abrir_terminal)
			chips.add_child(abrir)

	_response = ui_rich(11, 64)
	_response.text = _respuesta_inicial_dock()
	_response.add_theme_stylebox_override("normal", ui_stylebox(Color("#04080b"), Color("#15222c"), 1, 4, 7))
	_dock_cuerpo.add_child(_response)
	return panel

func _alternar_dock_auditor() -> void:
	_dock_abierto = not _dock_abierto
	if is_instance_valid(_dock_cuerpo):
		_dock_cuerpo.visible = _dock_abierto
	if is_instance_valid(_dock_toggle):
		_dock_toggle.text = "%s  AUDITOR TOOLS" % ("▾" if _dock_abierto else "▸")
		_dock_toggle.tooltip_text = "Ocultar herramientas de auditoría" if _dock_abierto else "Mostrar herramientas de auditoría"

func _mostrar_dock_auditor() -> void:
	if not _dock_abierto:
		_alternar_dock_auditor()

func _pista_dock() -> String:
	match _fase():
		FASE_SQLI:
			return "Inserta un payload en el formulario de acceso"
		FASE_WAF:
			return "Modifica el filename antes de publicar"
		FASE_PRIVESC:
			return "La web está comprometida: usa la terminal"
		_:
			return "Comprueba la conectividad del sitio"
	return ""

func _respuesta_inicial_dock() -> String:
	match _fase():
		FASE_SQLI:
			return "[color=#6b8199]> Esperando credenciales del portal...[/color]"
		FASE_WAF:
			return "[color=#6b8199]> /var/www/html/uploads/ vacío[/color]"
		FASE_PRIVESC:
			return "[color=#6b8199]> Sesión HTTP comprometida.[/color]"
		_:
			return "[color=#6b8199]> Esperando petición al servidor...[/color]"

func _insertar_payload(payload: String) -> void:
	if is_instance_valid(_user_input):
		_user_input.text = payload
		_user_input.caret_column = payload.length()
	if is_instance_valid(_pass_input) and _pass_input.text.is_empty():
		_pass_input.text = "x"
	_notificar("Payload insertado en el formulario.", COLOR_AMBER)

func _transformar_archivo(tipo: String) -> void:
	if not is_instance_valid(_file_input):
		return
	var actual := _file_input.text.strip_edges()
	if actual.is_empty():
		actual = "shell.php"
	match tipo:
		"doble":
			actual = "shell.php.jpg"
		"mayus":
			actual = actual.replace(".php", ".pHp") if actual.ends_with(".php") else "shell.pHp"
		"encode":
			actual = "shell.p%68p"
		"restaurar":
			actual = "shell.php"
	_file_input.text = actual
	if is_instance_valid(_response):
		_response.text = "[color=#ffb020]filename -> %s[/color]" % actual

func _on_tutorial_probe() -> void:
	if not _host or not _host.has_method("solicitar_probe_web"):
		return
	var result: Dictionary = _host.solicitar_probe_web()
	if is_instance_valid(_response):
		_response.text = str(result.get("respuesta", "[color=#39ff88]HTTP/1.1 200 OK[/color]"))
		_mostrar_dock_auditor()

func _on_login_enviar() -> void:
	if not _host or not _host.has_method("solicitar_login"):
		return
	var usuario := _user_input.text if is_instance_valid(_user_input) else ""
	var clave := _pass_input.text if is_instance_valid(_pass_input) else ""
	var result: Dictionary = _host.solicitar_login(usuario, clave)
	if is_instance_valid(_response):
		_response.text = str(result.get("respuesta", "[color=#ff4d5e]Sin respuesta del servidor.[/color]"))
		_mostrar_dock_auditor()

func _on_upload_web() -> void:
	if not _host or not _host.has_method("solicitar_subida"):
		return
	var nombre := _file_input.text if is_instance_valid(_file_input) else "shell.php"
	var contenido := _shell_input.text if is_instance_valid(_shell_input) else ""
	var result: Dictionary = _host.solicitar_subida(nombre, contenido)
	if is_instance_valid(_response):
		_response.text = str(result.get("respuesta", "[color=#ff4d5e]Sin respuesta del servidor.[/color]"))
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

func _web_label(texto: String, tamano: int, color: Color, bold: bool = false, wrap: bool = false) -> Label:
	var lbl := ui_label(texto, tamano, color, bold)
	lbl.add_theme_color_override("font_color", color)
	if wrap:
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return lbl

func _web_body(texto: String, tamano: int, color: Color) -> Label:
	var lbl := ui_label(texto, tamano, color)
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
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
		btn.add_theme_color_override("font_pressed_color", color)
		btn.add_theme_stylebox_override("normal", _web_sb(WEB_SURFACE, WEB_BORDER, 1, 6, 10))
		btn.add_theme_stylebox_override("hover", _web_sb(Color("#f5f9fd"), color, 1, 6, 10))
		btn.add_theme_stylebox_override("pressed", _web_sb(Color("#eef5fb"), color, 1, 6, 10))
	return btn

func _web_input(placeholder: String) -> LineEdit:
	var le := LineEdit.new()
	le.placeholder_text = placeholder
	le.add_theme_font_override("font", FONT_MAIN)
	le.add_theme_font_size_override("font_size", 12)
	le.add_theme_color_override("font_color", WEB_TEXT)
	le.add_theme_color_override("font_placeholder_color", Color("#8a9aae"))
	le.add_theme_color_override("caret_color", WEB_BLUE)
	le.add_theme_stylebox_override("normal", _web_sb(Color("#f8fafc"), WEB_BORDER, 1, 5, 9))
	le.add_theme_stylebox_override("focus", _web_sb(Color.WHITE, WEB_BLUE, 1, 5, 9))
	return le

func _web_text_edit(alto: int) -> TextEdit:
	var te := TextEdit.new()
	te.custom_minimum_size.y = alto
	te.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	te.add_theme_font_override("font", FONT_MAIN)
	te.add_theme_font_size_override("font_size", 11)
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
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(width)
	sb.set_corner_radius_all(radius)
	if pad > 0:
		sb.content_margin_left = pad
		sb.content_margin_right = pad
		sb.content_margin_top = max(2, pad - 4)
		sb.content_margin_bottom = max(2, pad - 4)
	return sb
