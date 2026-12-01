# res://scripts/minigames/phishing/minijuego_anti_phishing.gd
extends Control

signal minijuego_completado(puntos: int)

const COLOR_TEXTO := Color(0.84, 0.89, 0.93, 1.0)
const COLOR_ERROR := Color(1.0, 0.42, 0.42, 1.0)
const COLOR_OK := Color(0.42, 0.88, 0.55, 1.0)
const COLOR_ALERTA := Color(1.0, 0.78, 0.35, 1.0)
const COLOR_INFO := Color(0.42, 0.82, 1.0, 1.0)
const PENALIZACION_CLIC_PELIGRO := 10

@onready var inbox_panel: PanelContainer = $MainLayout/BodyLayout/InboxPanel
@onready var inbox_list: VBoxContainer = $MainLayout/BodyLayout/InboxPanel/InboxMargin/InboxVBox/InboxScroll/InboxList
@onready var lbl_contador: Label = $MainLayout/BodyLayout/InboxPanel/InboxMargin/InboxVBox/InboxHeader/LblContador
@onready var lbl_caso: Label = $MainLayout/TitleBar/LblCaso
@onready var btn_toggle_bandeja: Button = $MainLayout/TitleBar/BtnToggleBandeja
@onready var btn_colapsar_bandeja: Button = $MainLayout/BodyLayout/InboxPanel/InboxMargin/InboxVBox/BtnColapsarBandeja

@onready var lbl_asunto: Label = $MainLayout/BodyLayout/MailView/MailMargin/MailVBox/HeaderPanel/HeaderMargin/HeaderVBox/LblAsunto
@onready var lbl_emisor: Label = $MainLayout/BodyLayout/MailView/MailMargin/MailVBox/HeaderPanel/HeaderMargin/HeaderVBox/HeaderGrid/LblEmisor
@onready var lbl_para: Label = $MainLayout/BodyLayout/MailView/MailMargin/MailVBox/HeaderPanel/HeaderMargin/HeaderVBox/HeaderGrid/LblPara
@onready var lbl_reply_to: Label = $MainLayout/BodyLayout/MailView/MailMargin/MailVBox/HeaderPanel/HeaderMargin/HeaderVBox/HeaderGrid/LblReplyTo
@onready var lbl_fecha: Label = $MainLayout/BodyLayout/MailView/MailMargin/MailVBox/HeaderPanel/HeaderMargin/HeaderVBox/HeaderGrid/LblFecha
@onready var lbl_spf: Label = $MainLayout/BodyLayout/MailView/MailMargin/MailVBox/HeaderPanel/HeaderMargin/HeaderVBox/AuthRow/LblSPF
@onready var lbl_dkim: Label = $MainLayout/BodyLayout/MailView/MailMargin/MailVBox/HeaderPanel/HeaderMargin/HeaderVBox/AuthRow/LblDKIM
@onready var lbl_dmarc: Label = $MainLayout/BodyLayout/MailView/MailMargin/MailVBox/HeaderPanel/HeaderMargin/HeaderVBox/AuthRow/LblDMARC
@onready var icon_ssl: TextureRect = $MainLayout/BodyLayout/MailView/MailMargin/MailVBox/HeaderPanel/HeaderMargin/HeaderVBox/AuthRow/IconSSL
@onready var lbl_ssl: Label = $MainLayout/BodyLayout/MailView/MailMargin/MailVBox/HeaderPanel/HeaderMargin/HeaderVBox/AuthRow/LblSSL
@onready var txt_cuerpo: RichTextLabel = $MainLayout/BodyLayout/MailView/MailMargin/MailVBox/BodyScroll/BodyVBox/TxtCuerpo
@onready var panel_adjuntos: PanelContainer = $MainLayout/BodyLayout/MailView/MailMargin/MailVBox/BodyScroll/BodyVBox/PanelAdjuntos
@onready var hbox_adjuntos: HBoxContainer = $MainLayout/BodyLayout/MailView/MailMargin/MailVBox/BodyScroll/BodyVBox/PanelAdjuntos/AdjuntosMargin/AdjuntosVBox/HBoxAdjuntos
@onready var btn_aprobar: Button = $MainLayout/BodyLayout/MailView/MailMargin/MailVBox/HBoxDecisiones/BtnAprobar
@onready var btn_cuarentena: Button = $MainLayout/BodyLayout/MailView/MailMargin/MailVBox/HBoxDecisiones/BtnCuarentena
@onready var btn_rechazar: Button = $MainLayout/BodyLayout/MailView/MailMargin/MailVBox/HBoxDecisiones/BtnRechazar

@onready var btn_inspeccionar_cabeceras: Button = $MainLayout/BodyLayout/ToolsPanel/ToolsMargin/ToolsVBox/BtnInspeccionarCabeceras
@onready var btn_previsualizar_enlaces: Button = $MainLayout/BodyLayout/ToolsPanel/ToolsMargin/ToolsVBox/BtnPrevisualizarEnlaces
@onready var btn_analizar_senales: Button = $MainLayout/BodyLayout/ToolsPanel/ToolsMargin/ToolsVBox/BtnAnalizarSenales
@onready var txt_inspector: RichTextLabel = $MainLayout/BodyLayout/ToolsPanel/ToolsMargin/ToolsVBox/TxtInspector
@onready var txt_console_log: RichTextLabel = $MainLayout/BodyLayout/ToolsPanel/ToolsMargin/ToolsVBox/TxtConsoleLog
@onready var cli_interface: LineEdit = $MainLayout/BodyLayout/ToolsPanel/ToolsMargin/ToolsVBox/CliInterface

var datos_nivel: NivelPhishingArcadeData
var lista_items: Array[Dictionary] = []
var indice_item_actual: int = 0
var puntos_acumulados: int = 0
var resultados: Array[String] = []
var clic_peligro_aplicado: Array[bool] = []
var botones_bandeja: Array[Button] = []
var herramientas_usadas: Dictionary = {"cabeceras": false, "enlaces": false, "senales": false}
var completado: bool = false
var activo: bool = true

func _ready() -> void:
	if btn_inspeccionar_cabeceras and not btn_inspeccionar_cabeceras.pressed.is_connected(_on_btn_inspeccionar_cabeceras_pressed):
		btn_inspeccionar_cabeceras.pressed.connect(_on_btn_inspeccionar_cabeceras_pressed)
	if btn_previsualizar_enlaces and not btn_previsualizar_enlaces.pressed.is_connected(_on_btn_previsualizar_enlaces_pressed):
		btn_previsualizar_enlaces.pressed.connect(_on_btn_previsualizar_enlaces_pressed)
	if btn_analizar_senales and not btn_analizar_senales.pressed.is_connected(_on_btn_analizar_senales_pressed):
		btn_analizar_senales.pressed.connect(_on_btn_analizar_senales_pressed)
	if btn_aprobar and not btn_aprobar.pressed.is_connected(_on_aprobar_pressed):
		btn_aprobar.pressed.connect(_on_aprobar_pressed)
	if btn_cuarentena and not btn_cuarentena.pressed.is_connected(_on_cuarentena_pressed):
		btn_cuarentena.pressed.connect(_on_cuarentena_pressed)
	if btn_rechazar and not btn_rechazar.pressed.is_connected(_on_rechazar_pressed):
		btn_rechazar.pressed.connect(_on_rechazar_pressed)
	if btn_toggle_bandeja and not btn_toggle_bandeja.pressed.is_connected(_on_toggle_bandeja_pressed):
		btn_toggle_bandeja.pressed.connect(_on_toggle_bandeja_pressed)
	if btn_colapsar_bandeja and not btn_colapsar_bandeja.pressed.is_connected(_on_toggle_bandeja_pressed):
		btn_colapsar_bandeja.pressed.connect(_on_toggle_bandeja_pressed)
	if cli_interface and not cli_interface.text_submitted.is_connected(_on_cli_text_submitted):
		cli_interface.text_submitted.connect(_on_cli_text_submitted)
	if txt_cuerpo and not txt_cuerpo.meta_clicked.is_connected(_on_cuerpo_meta_clicked):
		txt_cuerpo.meta_clicked.connect(_on_cuerpo_meta_clicked)

	_configurar_inspeccion(lbl_emisor, _on_emisor_gui_input)
	_configurar_inspeccion(lbl_reply_to, _on_reply_to_gui_input)
	_configurar_inspeccion(icon_ssl, _on_ssl_gui_input)
	_set_inspector("[color=#8fa5b5]Selecciona una herramienta para inspeccionar el correo.[/color]")

func inicializar_minijuego(config_nivel: NivelBaseData, _numero_nivel: int = 1) -> void:
	if not config_nivel is NivelPhishingArcadeData:
		push_error("El recurso pasado a Phishing no es de tipo NivelPhishingArcadeData")
		return

	datos_nivel = config_nivel
	lista_items.clear()
	for item in datos_nivel.items_auditoria:
		lista_items.append(item.duplicate(true))

	lista_items.shuffle()
	puntos_acumulados = 0
	indice_item_actual = 0
	resultados.clear()
	clic_peligro_aplicado.clear()
	for i in range(lista_items.size()):
		resultados.append("")
		clic_peligro_aplicado.append(false)
	completado = false
	activo = true
	herramientas_usadas = {"cabeceras": false, "enlaces": false, "senales": false}

	_limpiar_consola()
	_log_console("[color=cyan]SOC MailGuard v2.4 iniciado.[/color] Bandeja corporativa conectada.")
	_log_console("[color=gray]Revisa remitente, cabeceras, enlaces y señales de ingeniería social antes de decidir.[/color]")
	_emitir_puntos()
	_construir_bandeja()
	_actualizar_contador()

	if lista_items.is_empty():
		_log_console("[color=yellow]No hay correos en este nivel.[/color]")
		return

	_seleccionar_indice(0)

func detener_partida() -> void:
	activo = false

func get_assistant_state() -> Dictionary:
	var correo_visible: Dictionary = {}
	var revisados: int = 0
	for resultado in resultados:
		if resultado != "":
			revisados += 1

	if indice_item_actual >= 0 and indice_item_actual < lista_items.size():
		var item: Dictionary = lista_items[indice_item_actual]
		correo_visible = {
			"remitente_nombre": item.get("remitente_nombre", ""),
			"emisor": item.get("emisor", ""),
			"reply_to": item.get("reply_to", ""),
			"para": item.get("para", ""),
			"fecha": item.get("fecha", ""),
			"asunto": item.get("asunto", ""),
			"auth_spf": item.get("auth_spf", "NONE"),
			"auth_dkim": item.get("auth_dkim", "NONE"),
			"auth_dmarc": item.get("auth_dmarc", "NONE"),
			"ssl_valido": bool(item.get("ssl_valido", true)),
			"enlaces": item.get("enlaces", []).duplicate(true),
			"adjuntos": item.get("adjuntos", []).duplicate(true),
			"senales": _recolectar_senales(item),
			"herramientas_usadas": herramientas_usadas.duplicate(),
		}

	return {
		"minijuego": "phishing",
		"documento_actual": indice_item_actual + 1,
		"total_documentos": lista_items.size(),
		"revisados": revisados,
		"puntos": puntos_acumulados,
		"correo_visible": correo_visible,
	}

# --- Bandeja y cabecera ---

func _construir_bandeja() -> void:
	botones_bandeja.clear()
	for hijo in inbox_list.get_children():
		inbox_list.remove_child(hijo)
		hijo.queue_free()

	for i in range(lista_items.size()):
		var item: Dictionary = lista_items[i]
		var boton := Button.new()
		boton.custom_minimum_size = Vector2(0, 34)
		boton.alignment = HORIZONTAL_ALIGNMENT_LEFT
		boton.clip_text = true
		boton.tooltip_text = "%s\nDe: %s" % [str(item.get("asunto", "")), str(item.get("emisor", ""))]
		boton.add_theme_font_size_override("font_size", 10)
		boton.pressed.connect(_seleccionar_indice.bind(i))
		inbox_list.add_child(boton)
		botones_bandeja.append(boton)

	_actualizar_estilos_bandeja()

func _actualizar_estilos_bandeja() -> void:
	for i in range(botones_bandeja.size()):
		if i >= lista_items.size():
			break
		var boton: Button = botones_bandeja[i]
		if not is_instance_valid(boton):
			continue
		var prefijo := "> " if i == indice_item_actual else "   "
		var estado := ""
		var color := COLOR_TEXTO
		match resultados[i]:
			"acierto":
				estado = "[OK] "
				color = COLOR_OK
			"error":
				estado = "[!] "
				color = COLOR_ERROR
		if i == indice_item_actual and resultados[i] == "":
			color = COLOR_INFO
		boton.text = prefijo + estado + str(lista_items[i].get("asunto", "Sin asunto"))
		boton.add_theme_color_override("font_color", color)
		boton.add_theme_stylebox_override("normal", _estilo_bandeja(i == indice_item_actual))
		boton.add_theme_stylebox_override("hover", _estilo_bandeja(i == indice_item_actual))
		boton.add_theme_stylebox_override("pressed", _estilo_bandeja(true))

func _estilo_bandeja(seleccionado: bool) -> StyleBoxFlat:
	var estilo := StyleBoxFlat.new()
	estilo.content_margin_left = 5
	estilo.content_margin_right = 5
	estilo.content_margin_top = 3
	estilo.content_margin_bottom = 3
	estilo.bg_color = Color(0.09, 0.16, 0.2, 1) if seleccionado else Color(0.07, 0.085, 0.105, 1)
	estilo.border_width_left = 2
	estilo.border_color = COLOR_INFO if seleccionado else Color(0.15, 0.18, 0.21, 1)
	estilo.corner_radius_top_left = 3
	estilo.corner_radius_top_right = 3
	estilo.corner_radius_bottom_left = 3
	estilo.corner_radius_bottom_right = 3
	return estilo

func _seleccionar_indice(indice: int) -> void:
	if indice < 0 or indice >= lista_items.size():
		return
	indice_item_actual = indice
	_actualizar_estilos_bandeja()
	_cargar_item_actual()

func _cargar_item_actual() -> void:
	var item := _item_actual()
	if item.is_empty():
		return

	var nombre := str(item.get("remitente_nombre", "Remitente desconocido"))
	var emisor := str(item.get("emisor", "desconocido@dominio.local"))
	var reply_to := str(item.get("reply_to", emisor))
	var para := str(item.get("para", "auditoria@empresa.com"))
	var fecha := str(item.get("fecha", "Fecha no disponible"))

	lbl_asunto.text = str(item.get("asunto", "Sin asunto"))
	lbl_emisor.text = "%s  <%s>" % [nombre, emisor]
	lbl_para.text = para
	lbl_reply_to.text = reply_to
	lbl_fecha.text = fecha

	_actualizar_auth(lbl_spf, "SPF", str(item.get("auth_spf", "NONE")))
	_actualizar_auth(lbl_dkim, "DKIM", str(item.get("auth_dkim", "NONE")))
	_actualizar_auth(lbl_dmarc, "DMARC", str(item.get("auth_dmarc", "NONE")))

	var tls_valido := bool(item.get("ssl_valido", true))
	if icon_ssl:
		icon_ssl.modulate = Color(0.55, 1.0, 0.65) if tls_valido else Color(1.0, 0.42, 0.42)
	if lbl_ssl:
		lbl_ssl.text = "TLS OK" if tls_valido else "TLS inválido"
		lbl_ssl.tooltip_text = (
			"TLS válido: cifra el canal, pero no demuestra que el remitente sea legítimo."
			if tls_valido
			else "TLS inválido: el canal no está cifrado."
		)
		lbl_ssl.add_theme_color_override("font_color", Color(0.62, 0.86, 0.68) if tls_valido else COLOR_ERROR)

	txt_cuerpo.text = _construir_cuerpo(item)
	_construir_adjuntos(item)
	herramientas_usadas = {"cabeceras": false, "enlaces": false, "senales": false}
	_set_inspector("[color=#8fa5b5]Selecciona una herramienta para inspeccionar el correo.[/color]")
	_actualizar_botones_decision()
	_log_console("[color=gray]Correo abierto:[/color] %s" % str(item.get("asunto", "")))

func _actualizar_auth(etiqueta: Label, nombre: String, estado: String) -> void:
	if not etiqueta:
		return
	var estado_limpio := estado.to_upper()
	etiqueta.text = "%s: %s" % [nombre, estado_limpio]
	var color := COLOR_ALERTA
	if estado_limpio == "PASS":
		color = COLOR_OK
	elif estado_limpio == "FAIL":
		color = COLOR_ERROR
	etiqueta.add_theme_color_override("font_color", color)

func _construir_cuerpo(item: Dictionary) -> String:
	var cuerpo := str(item.get("cuerpo", ""))
	var texto := "[color=#d6e2ea]%s[/color]" % cuerpo
	var enlaces: Array = item.get("enlaces", [])
	if not enlaces.is_empty():
		var enlace: Dictionary = enlaces[0]
		var href := str(enlace.get("href", "#"))
		var etiqueta := str(item.get("enlace_texto", enlace.get("texto", "Abrir enlace")))
		texto += "\n\n[color=#8fa5b5]Acción solicitada:[/color]  [url=%s][color=#7fd1ff][u]%s[/u][/color][/url]" % [href, etiqueta]
	texto += "\n\n[color=#6b7a86]Mensaje entregado a la bandeja corporativa. No introduzcas credenciales desde enlaces no verificados.[/color]"
	return texto

func _construir_adjuntos(item: Dictionary) -> void:
	for hijo in hbox_adjuntos.get_children():
		hbox_adjuntos.remove_child(hijo)
		hijo.queue_free()

	var adjuntos: Array = item.get("adjuntos", [])
	panel_adjuntos.visible = not adjuntos.is_empty()
	for adjunto_variant in adjuntos:
		var adjunto: Dictionary = adjunto_variant
		var boton := Button.new()
		boton.custom_minimum_size = Vector2(0, 25)
		boton.text = "[%s] %s" % [str(adjunto.get("tipo", "ARCHIVO")), str(adjunto.get("nombre", "adjunto"))]
		boton.tooltip_text = str(adjunto.get("detalle", "Inspeccionar adjunto"))
		boton.add_theme_font_size_override("font_size", 10)
		boton.pressed.connect(_on_adjunto_pressed.bind(adjunto))
		hbox_adjuntos.add_child(boton)

func _actualizar_botones_decision() -> void:
	var revisado := _correo_revisado(indice_item_actual)
	if btn_aprobar:
		btn_aprobar.disabled = revisado
	if btn_cuarentena:
		btn_cuarentena.disabled = revisado
	if btn_rechazar:
		btn_rechazar.disabled = revisado

func _actualizar_contador() -> void:
	var revisados := 0
	for resultado in resultados:
		if resultado != "":
			revisados += 1
	if lbl_contador:
		lbl_contador.text = "%d/%d" % [revisados, lista_items.size()]
	if lbl_caso:
		lbl_caso.text = "Bandeja: %d/%d auditados" % [revisados, lista_items.size()]

func _on_toggle_bandeja_pressed() -> void:
	if not inbox_panel:
		return
	inbox_panel.visible = not inbox_panel.visible
	btn_toggle_bandeja.text = "Ocultar bandeja" if inbox_panel.visible else "Mostrar bandeja"

func _configurar_inspeccion(nodo: Control, metodo: Callable) -> void:
	if not nodo:
		return
	nodo.mouse_filter = Control.MOUSE_FILTER_STOP
	nodo.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if not nodo.gui_input.is_connected(metodo):
		nodo.gui_input.connect(metodo)
	if not nodo.mouse_entered.is_connected(_on_elemento_mouse_entered.bind(nodo)):
		nodo.mouse_entered.connect(_on_elemento_mouse_entered.bind(nodo))
	if not nodo.mouse_exited.is_connected(_on_elemento_mouse_exited.bind(nodo)):
		nodo.mouse_exited.connect(_on_elemento_mouse_exited.bind(nodo))

# --- Inspección ---

func _on_emisor_gui_input(event: InputEvent) -> void:
	if _es_clic_izquierdo(event):
		_inspeccionar_cabeceras()

func _on_reply_to_gui_input(event: InputEvent) -> void:
	if _es_clic_izquierdo(event):
		_inspeccionar_cabeceras()
		_log_console("[color=yellow]REPLY-TO:[/color] Compara la dirección de respuesta con el remitente original.")

func _on_ssl_gui_input(event: InputEvent) -> void:
	if not _es_clic_izquierdo(event):
		return
	var item := _item_actual()
	if item.is_empty():
		return
	var tls_valido := bool(item.get("ssl_valido", true))
	var texto := "[b]TLS / HTTPS[/b]\n"
	if tls_valido:
		texto += "[color=#ffd166]El transporte está cifrado, pero HTTPS no demuestra que el remitente sea legítimo.[/color]\n"
		texto += "Un dominio fraudulento también puede tener certificado TLS válido."
		_log_console("[color=yellow]TLS:[/color] Conexión cifrada. El cifrado no valida la identidad del remitente.")
	else:
		texto += "[color=#ff6b6b]Certificado inválido o conexión sin cifrar. Trata el mensaje como no confiable.[/color]"
		_log_console("[color=red]TLS:[/color] Certificado inválido o conexión sin cifrar.")
	_set_inspector(texto)

func _on_cuerpo_meta_clicked(meta: Variant) -> void:
	var href := str(meta)
	var enlace := _buscar_enlace(href)
	var seguro := bool(enlace.get("seguro", false)) if not enlace.is_empty() else false
	if seguro:
		_log_console("[color=green]ENLACE:[/color] El destino coincide con el dominio declarado: %s" % href)
		_set_inspector("[color=#6fe08a]Enlace coherente con el dominio declarado.[/color]\n[color=#8fa5b5]%s[/color]\nVerifica igualmente el contexto del mensaje." % href)
	else:
		_penalizar_clic_peligro(href, enlace)

func _on_adjunto_pressed(adjunto: Dictionary) -> void:
	var seguro := bool(adjunto.get("seguro", false))
	var texto := "[b]ADJUNTO[/b]\nNombre: %s\nTipo: %s\n%s\n" % [
		str(adjunto.get("nombre", "")),
		str(adjunto.get("tipo", "")),
		str(adjunto.get("detalle", "")),
	]
	if seguro:
		texto += "[color=#6fe08a]Sin indicios inmediatos de riesgo.[/color]"
		_log_console("[color=green]ADJUNTO:[/color] %s inspeccionado." % str(adjunto.get("nombre", "")))
	else:
		texto += "[color=#ff6b6b]Adjunto potencialmente peligroso. No lo ejecutes ni habilites macros.[/color]"
		_log_console("[color=red]ADJUNTO:[/color] %s marcado como riesgoso." % str(adjunto.get("nombre", "")))
	_set_inspector(texto)

func _on_btn_inspeccionar_cabeceras_pressed() -> void:
	_inspeccionar_cabeceras()

func _on_btn_previsualizar_enlaces_pressed() -> void:
	_previsualizar_enlaces()

func _on_btn_analizar_senales_pressed() -> void:
	_analizar_senales()

func _inspeccionar_cabeceras() -> void:
	var item := _item_actual()
	if item.is_empty():
		return
	herramientas_usadas["cabeceras"] = true

	var emisor := str(item.get("emisor", ""))
	var nombre := str(item.get("remitente_nombre", ""))
	var reply_to := str(item.get("reply_to", emisor))
	var return_path := str(item.get("return_path", emisor))
	var dominio := _dominio_email(emisor)
	var dominio_oficial := str(item.get("dominio_oficial", dominio)).to_lower()
	var reply_dominio := _dominio_email(reply_to)
	var spf := str(item.get("auth_spf", "NONE")).to_upper()
	var dkim := str(item.get("auth_dkim", "NONE")).to_upper()
	var dmarc := str(item.get("auth_dmarc", "NONE")).to_upper()

	var lineas: Array[String] = []
	lineas.append("[b]CABECERAS DEL MENSAJE[/b]")
	lineas.append("Mostrado: %s" % nombre)
	lineas.append("Dirección real: %s" % emisor)
	if dominio == dominio_oficial:
		lineas.append("[color=#6fe08a]Dominio: %s (coincide con el esperado)[/color]" % dominio)
	else:
		lineas.append("[color=#ff6b6b]Dominio: %s ≠ esperado %s[/color]" % [dominio, dominio_oficial])
	if reply_dominio == dominio:
		lineas.append("Reply-To: %s" % reply_to)
	else:
		lineas.append("[color=#ff6b6b]Reply-To: %s (dominio distinto)[/color]" % reply_to)
	lineas.append("Return-Path: %s" % return_path)
	lineas.append("SPF: %s · DKIM: %s · DMARC: %s" % [spf, dkim, dmarc])
	lineas.append("[color=#8fa5b5]TLS solo cifra el transporte; no valida la identidad.[/color]")
	_set_inspector("\n".join(lineas))

	var autenticacion_falla := spf == "FAIL" or dkim == "FAIL" or dmarc == "FAIL"
	if dominio != dominio_oficial or reply_dominio != dominio or autenticacion_falla:
		_log_console("[color=red]CABECERAS:[/color] SPF %s / DKIM %s / DMARC %s · dominio %s." % [spf, dkim, dmarc, dominio])
	else:
		_log_console("[color=green]CABECERAS:[/color] Autenticación coherente (SPF/DKIM/DMARC PASS). Revisa igualmente enlaces y contexto.")

func _previsualizar_enlaces() -> void:
	var item := _item_actual()
	if item.is_empty():
		return
	herramientas_usadas["enlaces"] = true
	var enlaces: Array = item.get("enlaces", [])
	if enlaces.is_empty():
		_set_inspector("[color=#8fa5b5]Este correo no contiene enlaces.[/color]")
		_log_console("[color=gray]ENLACES:[/color] El mensaje no incluye URLs.")
		return

	var lineas: Array[String] = ["[b]PREVISUALIZACIÓN SEGURA DE ENLACES[/b]"]
	var riesgos := 0
	for enlace_variant in enlaces:
		var enlace: Dictionary = enlace_variant
		var href := str(enlace.get("href", ""))
		var texto_visible := str(enlace.get("texto", href))
		var seguro := bool(enlace.get("seguro", false))
		var motivo := str(enlace.get("motivo", ""))
		var dominio := _dominio_url(href)
		if seguro:
			lineas.append("[color=#6fe08a]SEGURO[/color] %s" % texto_visible)
		else:
			riesgos += 1
			lineas.append("[color=#ff6b6b]SOSPECHOSO[/color] %s" % texto_visible)
		lineas.append("  destino: %s" % href)
		lineas.append("  dominio: %s" % dominio)
		if motivo != "":
			lineas.append("  motivo: %s" % motivo)
	_set_inspector("\n".join(lineas))

	if riesgos > 0:
		_log_console("[color=red]ENLACES:[/color] %d enlace(s) con destino sospechoso. No hagas clic directo." % riesgos)
	else:
		_log_console("[color=green]ENLACES:[/color] Todos los destinos coinciden con el dominio declarado.")

func _analizar_senales() -> void:
	var item := _item_actual()
	if item.is_empty():
		return
	herramientas_usadas["senales"] = true
	var senales := _recolectar_senales(item)
	if senales.is_empty():
		_set_inspector("[color=#8fa5b5]No se detectan señales típicas de ingeniería social.\nLa ausencia de señales no demuestra legitimidad: revisa cabeceras y enlaces.[/color]")
		_log_console("[color=gray]SEÑALES:[/color] Sin indicadores textuales evidentes.")
		return

	var lineas: Array[String] = ["[b]SEÑALES DE INGENIERÍA SOCIAL[/b]"]
	for senal in senales:
		lineas.append("[color=#ffd166]· %s[/color]" % senal)
	_set_inspector("\n".join(lineas))
	_log_console("[color=yellow]SEÑALES:[/color] %d indicador(es) detectado(s) en este correo." % senales.size())

func _recolectar_senales(item: Dictionary) -> Array[String]:
	var senales: Array[String] = []
	for senal_variant in item.get("senales", []):
		var texto := str(senal_variant)
		if texto != "" and not senales.has(texto):
			senales.append(texto)

	var texto_analisis := (str(item.get("asunto", "")) + " " + str(item.get("cuerpo", ""))).to_lower()
	var palabras := {
		"urgente": "Urgencia artificial",
		"inmediat": "Presión para actuar de inmediato",
		"24 horas": "Plazo corto para actuar",
		"48 horas": "Plazo corto para actuar",
		"suspend": "Amenaza de suspensión del servicio",
		"bloque": "Amenaza de bloqueo",
		"premio": "Oferta o premio irreal",
		"oferta": "Oferta comercial llamativa",
		"reembolso": "Gancho financiero",
		"contraseñ": "Solicitud de credenciales",
		"credencial": "Solicitud de credenciales",
		"verificar su cuenta": "Solicitud de verificación de cuenta",
		"confirme su identidad": "Solicitud de datos de identidad",
		"estimado cliente": "Saludo genérico",
		"estimado usuario": "Saludo genérico",
		"haga clic": "Llamada a la acción inmediata",
	}
	for clave in palabras.keys():
		if texto_analisis.contains(str(clave)):
			var etiqueta := str(palabras[clave])
			if not senales.has(etiqueta):
				senales.append(etiqueta)

	var emisor := str(item.get("emisor", ""))
	var reply_to := str(item.get("reply_to", emisor))
	if _dominio_email(emisor) != _dominio_email(reply_to) and not senales.has("Reply-To apunta a un dominio distinto"):
		senales.append("Reply-To apunta a un dominio distinto")

	if (str(item.get("auth_spf", "NONE")).to_upper() == "FAIL" or str(item.get("auth_dkim", "NONE")).to_upper() == "FAIL" or str(item.get("auth_dmarc", "NONE")).to_upper() == "FAIL") and not senales.has("Fallos de autenticación SPF/DKIM/DMARC"):
		senales.append("Fallos de autenticación SPF/DKIM/DMARC")

	var dominio := _dominio_email(emisor)
	var dominio_oficial := str(item.get("dominio_oficial", dominio)).to_lower()
	if dominio != dominio_oficial and not senales.has("Dominio real distinto del dominio oficial"):
		senales.append("Dominio real distinto del dominio oficial")

	for enlace_variant in item.get("enlaces", []):
		var enlace: Dictionary = enlace_variant
		if not bool(enlace.get("seguro", false)):
			if not senales.has("Enlaces con destino distinto al mostrado"):
				senales.append("Enlaces con destino distinto al mostrado")
			break

	for adjunto_variant in item.get("adjuntos", []):
		var adjunto: Dictionary = adjunto_variant
		if not bool(adjunto.get("seguro", false)):
			if not senales.has("Adjunto ejecutable o potencialmente peligroso"):
				senales.append("Adjunto ejecutable o potencialmente peligroso")
			break

	return senales

# --- Decisiones y puntuación ---

func _on_aprobar_pressed() -> void:
	_animar_click_boton(btn_aprobar)
	_evaluar_decision(false, "aprobar")

func _on_cuarentena_pressed() -> void:
	_animar_click_boton(btn_cuarentena)
	_evaluar_decision(true, "cuarentena")

func _on_rechazar_pressed() -> void:
	_animar_click_boton(btn_rechazar)
	_evaluar_decision(true, "reportar")

func _evaluar_decision(jugador_marco_como_fraude: bool, accion: String) -> void:
	if not activo or completado:
		return
	var item := _item_actual()
	if item.is_empty():
		return
	if _correo_revisado(indice_item_actual):
		_log_console("[color=gray]Este correo ya fue auditado.[/color]")
		return

	var es_fraude_real := bool(item.get("es_fraude", false))
	var motivo := str(item.get("motivo_fraude", ""))
	var ptos_acierto := datos_nivel.puntos_por_acierto if datos_nivel else 100
	var ptos_error := datos_nivel.penalizacion_error if datos_nivel else 50
	var acierto := jugador_marco_como_fraude == es_fraude_real

	if acierto:
		resultados[indice_item_actual] = "acierto"
		puntos_acumulados += ptos_acierto
		_log_console("[color=green]DECISIÓN CORRECTA (%s):[/color] +%d puntos." % [accion, ptos_acierto])
		_animar_feedback_visual(true)
	else:
		resultados[indice_item_actual] = "error"
		puntos_acumulados = max(0, puntos_acumulados - ptos_error)
		_log_console("[color=red]DECISIÓN INCORRECTA (%s):[/color] -%d puntos." % [accion, ptos_error])
		if motivo != "":
			_log_console("[color=yellow]MOTIVO:[/color] " + motivo)
		_animar_feedback_visual(false)
		_ejecutar_screen_shake()

	_emitir_puntos()
	_actualizar_estilos_bandeja()
	_actualizar_contador()
	_actualizar_botones_decision()

	await get_tree().create_timer(0.45).timeout
	if not is_inside_tree() or not activo:
		return

	var siguiente := _siguiente_pendiente(indice_item_actual)
	if siguiente == -1:
		_finalizar_auditoria()
	else:
		_seleccionar_indice(siguiente)

func _finalizar_auditoria() -> void:
	if completado:
		return
	completado = true
	activo = false
	_log_console("[color=yellow]Auditoría finalizada.[/color] Reporte enviado al SOC con %d puntos." % puntos_acumulados)
	minijuego_completado.emit(puntos_acumulados)

func _siguiente_pendiente(actual: int) -> int:
	if lista_items.is_empty():
		return -1
	for paso in range(1, lista_items.size() + 1):
		var indice := (actual + paso) % lista_items.size()
		if resultados[indice] == "":
			return indice
	return -1

func _penalizar_clic_peligro(href: String, enlace: Dictionary) -> void:
	var motivo := str(enlace.get("motivo", "El destino no coincide con el dominio declarado."))
	if clic_peligro_aplicado[indice_item_actual]:
		_log_console("[color=#ff9f43]ENLACE PELIGROSO:[/color] Ya advertido. No vuelvas a abrir %s." % href)
		return

	clic_peligro_aplicado[indice_item_actual] = true
	puntos_acumulados = max(0, puntos_acumulados - PENALIZACION_CLIC_PELIGRO)
	_emitir_puntos()
	_log_console("[color=red]⚠ CLIC EN ENLACE PELIGROSO:[/color] %s (-%d puntos)." % [href, PENALIZACION_CLIC_PELIGRO])
	_log_console("[color=yellow]MOTIVO:[/color] " + motivo)
	_set_inspector("[color=#ff6b6b][b]ALERTA: enlace peligroso[/b][/color]\nDestino real: %s\n%s\n\n[color=#8fa5b5]Previsualiza siempre los enlaces antes de abrirlos.[/color]" % [href, motivo])
	_ejecutar_screen_shake()

# --- Consola SOC ---

func _log_console(mensaje: String) -> void:
	if not txt_console_log:
		return
	var tiempo := Time.get_time_dict_from_system()
	var timestamp := "%02d:%02d:%02d" % [tiempo.hour, tiempo.minute, tiempo.second]
	txt_console_log.append_text("[%s] %s\n" % [timestamp, mensaje])

func _limpiar_consola() -> void:
	if txt_console_log:
		txt_console_log.text = ""

func _set_inspector(texto: String) -> void:
	if txt_inspector:
		txt_inspector.text = texto

func _on_cli_text_submitted(comando: String) -> void:
	var cmd := comando.strip_edges().to_lower()
	cli_interface.clear()
	if cmd == "":
		return
	if cmd == "clear" or cmd == "cls":
		_limpiar_consola()
		_log_console("[color=gray]Consola limpiada.[/color]")
	elif cmd == "help" or cmd == "ayuda":
		_log_console("[color=yellow]Comandos:[/color] headers, links, hints, next, clear")
	elif cmd == "headers" or cmd == "cabeceras":
		_inspeccionar_cabeceras()
	elif cmd == "links" or cmd == "enlaces":
		_previsualizar_enlaces()
	elif cmd == "hints" or cmd == "senales" or cmd == "señales":
		_analizar_senales()
	elif cmd == "next" or cmd == "siguiente":
		var siguiente := _siguiente_pendiente(indice_item_actual)
		if siguiente == -1:
			_log_console("[color=gray]No quedan correos pendientes.[/color]")
		else:
			_seleccionar_indice(siguiente)
	else:
		_log_console("[color=red]Comando no reconocido:[/color] " + cmd)

# --- Utilidades y feedback ---

func _item_actual() -> Dictionary:
	if indice_item_actual < 0 or indice_item_actual >= lista_items.size():
		return {}
	return lista_items[indice_item_actual]

func _correo_revisado(indice: int) -> bool:
	return indice >= 0 and indice < resultados.size() and resultados[indice] != ""

func _buscar_enlace(href: String) -> Dictionary:
	var item := _item_actual()
	for enlace_variant in item.get("enlaces", []):
		var enlace: Dictionary = enlace_variant
		if str(enlace.get("href", "")) == href:
			return enlace
	return {}

func _dominio_email(correo: String) -> String:
	if not correo.contains("@"):
		return correo.to_lower()
	var partes := correo.split("@")
	return str(partes[partes.size() - 1]).strip_edges().to_lower()

func _dominio_url(url: String) -> String:
	var limpio := url.strip_edges()
	if limpio.contains("://"):
		limpio = limpio.split("://")[1]
	limpio = limpio.split("/")[0]
	if limpio.begins_with("www."):
		limpio = limpio.substr(4)
	return limpio.to_lower()

func _es_clic_izquierdo(event: InputEvent) -> bool:
	return event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed

func _emitir_puntos() -> void:
	var bus := get_node_or_null("/root/EventBus")
	if bus and bus.has_signal("puntos_actualizados"):
		bus.emit_signal("puntos_actualizados", puntos_acumulados)

func _on_elemento_mouse_entered(nodo: Control) -> void:
	if not nodo:
		return
	nodo.pivot_offset = nodo.size / 2.0
	var tween := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(nodo, "scale", Vector2(1.02, 1.02), 0.08)

func _on_elemento_mouse_exited(nodo: Control) -> void:
	if not nodo:
		return
	var tween := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(nodo, "scale", Vector2.ONE, 0.08)

func _animar_click_boton(btn: Button) -> void:
	if not btn:
		return
	btn.pivot_offset = btn.size / 2.0
	var tween := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(btn, "scale", Vector2(0.95, 0.95), 0.05)
	tween.tween_property(btn, "scale", Vector2.ONE, 0.1)

func _animar_feedback_visual(es_correcto: bool) -> void:
	var tween := create_tween()
	tween.tween_property(self, "modulate", Color(0.55, 1.0, 0.65) if es_correcto else Color(1.0, 0.45, 0.45), 0.08)
	tween.tween_property(self, "modulate", Color.WHITE, 0.14)

func _ejecutar_screen_shake() -> void:
	var pos_original := position
	var tween := create_tween()
	for i in range(4):
		var offset := Vector2(randf_range(-5, 5), randf_range(-4, 4))
		tween.tween_property(self, "position", pos_original + offset, 0.03)
	tween.tween_property(self, "position", pos_original, 0.03)
