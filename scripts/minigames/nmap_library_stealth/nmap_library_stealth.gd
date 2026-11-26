extends Control

signal minijuego_completado(puntos: int)

const COLOR_FONDO := Color("#07111f")
const COLOR_PANEL := Color("#0d1b2e")
const COLOR_CYAN := Color("#00d7c2")
const COLOR_VERDE := Color("#7cffb2")
const COLOR_ROJO := Color("#ff5f6d")
const COLOR_TEXTO := Color("#d8e9f2")
const COLOR_ESTANTERIA := Color("#31435c")
const COLOR_MESA := Color("#3c2f45")
const COLOR_BORDE := Color("#1f6f78")
const FONT_MONO_PATH := "res://assets/fonts/RobotoMono-Regular.ttf"
const FONT_MONO_BOLD_PATH := "res://assets/fonts/RobotoMono-Bold.ttf"
const FONT_DISPLAY_PATH := "res://assets/fonts/Orbitron-Black.ttf"

@onready var viewport_mundo: SubViewport = $MundoViewport/SubViewport
@onready var mundo: Node2D = $MundoViewport/SubViewport/Mundo
@onready var capa_hud: Control = $HUD

var _nivel: NivelNmapLibraryStealthData
var _nivel_original: NivelNmapLibraryStealthData
var _jugador: CharacterBody2D
var _camara: Camera2D
var _flecha: Polygon2D
var _sensores: Array[Node2D] = []
var _enjambre: Array[Node2D] = []
var _cadenas: Array[Node2D] = []
var _estaciones: Array[Node2D] = []
var _ruta_visual: Line2D = null
var _overlay_alarma: ColorRect = null
var _conos_originales: Dictionary = {}
var _hosts: Dictionary = {}
var _zonas: Array[Dictionary] = []
var _objetivos: Array[Dictionary] = []
var _objetivos_hechos: Dictionary = {}
var _comandos_usados: Array[String] = []
var _hosts_descubiertos_ids: Array[String] = []

var _puntos: int = 0
var _deteccion: float = 0.0
var _visibilidad: float = 0.0
var _moviendose: bool = false
var _enjambre_activo: bool = false
var _tiempo_patrulla: float = 0.0
var _partida_activa: bool = false
var _detenido: bool = false
var _alerta_activa: bool = false
var _completado: bool = false

var _line_edit: LineEdit = null
var _log: RichTextLabel = null
var _barra_deteccion: ProgressBar = null
var _lbl_estado: Label = null
var _lbl_objetivo: Label = null
var _panel_ayuda: PanelContainer = null
var _panel_alerta: PanelContainer = null
var _botones_rapidos: HBoxContainer = null
var _panel_estado: PanelContainer = null
var _panel_terminal: PanelContainer = null
var _btn_terminal: Button = null
var _scanlines: ColorRect = null
var _terminal_visible: bool = true
var _font_mono: Font = null
var _font_mono_bold: Font = null
var _font_display: Font = null


func _ready() -> void:
	_font_mono = load(FONT_MONO_PATH) as Font
	_font_mono_bold = load(FONT_MONO_BOLD_PATH) as Font
	_font_display = load(FONT_DISPLAY_PATH) as Font
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_construir_hud()
	if _nivel == null:
		_nivel = _nivel_por_defecto()
		_nivel_original = _nivel
	_aplicar_nivel(_nivel)
	resized.connect(_ajustar_hud_al_contenedor)
	call_deferred("_ajustar_hud_al_contenedor")


func inicializar_minijuego(data_nivel: NivelArcadeData) -> void:
	var datos := data_nivel as NivelNmapLibraryStealthData
	if datos == null:
		datos = _nivel_por_defecto()

	_nivel = datos
	_nivel_original = datos
	_puntos = 0
	_deteccion = 0.0
	_visibilidad = 0.0
	_moviendose = false
	_enjambre_activo = false
	_tiempo_patrulla = 0.0
	_partida_activa = true
	_detenido = false
	_alerta_activa = false
	_completado = false
	_comandos_usados.clear()
	_hosts_descubiertos_ids.clear()

	_aplicar_nivel(datos)
	EventBus.puntos_actualizados.emit(_puntos)


func detener_partida() -> void:
	_partida_activa = false
	_detenido = true
	_moviendose = false
	if is_instance_valid(_line_edit):
		_line_edit.release_focus()


func get_assistant_state() -> Dictionary:
	var hechos := 0
	for objetivo in _objetivos:
		if bool(_objetivos_hechos.get(str(objetivo.get("id", "")), false)):
			hechos += 1

	return {
		"minijuego": "nmap_library_stealth",
		"fase": _nivel.fase if _nivel else 0,
		"nombre_fase": _nivel.nombre_fase if _nivel else "",
		"objetivo": str(_objetivos[hechos].get("titulo", "")) if hechos < _objetivos.size() else "COMPLETADO",
		"paso_actual": hechos + 1 if hechos < _objetivos.size() else _objetivos.size(),
		"objetivos_completados": hechos,
		"objetivos_totales": _objetivos.size(),
		"estaciones": _estaciones_ui(),
		"deteccion": int(_deteccion),
		"oculto": _visibilidad <= 0.0,
		"en_zona": _jugador_en_zona_actual(),
		"moviendose": _moviendose,
		"enjambre": _enjambre_activo,
		"hosts_descubiertos": _hosts_descubiertos(),
		"comandos_usados": _comandos_usados.duplicate(),
		"puntos": _puntos,
		"alerta": _alerta_activa,
	}


func procesar_comando(texto: String) -> Dictionary:
	var comando := texto.strip_edges()
	if comando.is_empty():
		return {"ok": false, "mensaje": "Escribe un comando nmap."}

	var bajo := comando.to_lower()
	if bajo in ["help", "?", "--help", "nmap --help", "ayuda"]:
		if is_instance_valid(_panel_ayuda):
			_panel_ayuda.show()
		_escribir_log("HELP · referencia rápida visible. Las estaciones se recorren solo con comandos.", COLOR_CYAN)
		return {"ok": true, "mensaje": "Referencia rápida visible."}
	if bajo in ["clear", "cls", "nmap --clear"]:
		if is_instance_valid(_log):
			_log.clear()
		_escribir_log("Consola limpia · escribe help para ver los comandos.", COLOR_CYAN)
		return {"ok": true, "mensaje": "Consola limpia."}

	if not _partida_activa or _detenido or _alerta_activa or _completado:
		return {"ok": false, "mensaje": "La consola táctica está inactiva."}
	if _moviendose:
		return {"ok": false, "mensaje": "El sprite todavía se desplaza a la estación anterior."}

	_comandos_usados.append(comando)
	_escribir_log("> " + comando, COLOR_CYAN)

	var indice_objetivo := _indice_objetivo_actual()
	if indice_objetivo < 0:
		return {"ok": true, "mensaje": "Misión completada."}
	var objetivo: Dictionary = _objetivos[indice_objetivo]

	var aceptado := false
	var normalizado := _normalizar_comando(comando)
	for candidato_v in _a(objetivo, "comandos"):
		if normalizado == _normalizar_comando(str(candidato_v)):
			aceptado = true
			break

	if _es_comando_ruidoso(comando):
		_activar_enjambre(comando)
		_actualizar_objetivo_ui()
		return {"ok": false, "mensaje": "Ruido alto: enjambre del IDS.", "deteccion": int(_deteccion)}

	if not aceptado:
		_puntos = maxi(0, _puntos - (_nivel.penalizacion_error if _nivel else 20))
		EventBus.puntos_actualizados.emit(_puntos)
		var motivo := _motivo_error(comando)
		_rebote_scan(comando, motivo)
		_actualizar_objetivo_ui()
		return {"ok": false, "mensaje": motivo, "pista": _pista_rapida(comando)}

	var condiciones := _cumple_condiciones(objetivo)
	if not bool(condiciones.get("ok", false)):
		var motivo_ruta := str(condiciones.get("mensaje", "Ruta bloqueada."))
		_rebote_scan(comando, motivo_ruta)
		return {"ok": false, "mensaje": motivo_ruta}

	var id_objetivo := str(objetivo.get("id", ""))
	_objetivos_hechos[id_objetivo] = true

	_mover_a_estacion(objetivo)
	_calmar_enjambre()

	var ids_hosts: Array = _a(objetivo, "host_ids")
	for host_id_v in ids_hosts:
		_revelar_host(str(host_id_v), objetivo)

	var puntos := _i(objetivo, "puntos", _nivel.puntos_por_acierto if _nivel else 100)
	_puntos += puntos
	EventBus.puntos_actualizados.emit(_puntos)

	var ruido := _f(objetivo, "ruido", 0.2)
	_sumar_deteccion(ruido, comando, _punto_objetivo(objetivo))
	_reaccion_objetivo(objetivo)
	_escribir_log("OK · " + _s(objetivo, "mensaje", "Objetivo completado."), COLOR_VERDE)
	_actualizar_objetivo_ui()

	if _todos_objetivos():
		_completar_nivel()

	return {
		"ok": true,
		"objetivo": id_objetivo,
		"estacion": _s(objetivo, "etiqueta", ""),
		"puntos": puntos,
		"flag": _flag_actual(),
		"deteccion": int(_deteccion),
	}


func _process(delta: float) -> void:
	if not _partida_activa or _detenido or _alerta_activa or _completado:
		return
	_actualizar_sensores(delta)
	if not is_instance_valid(_jugador):
		return

	_visibilidad = _visibilidad_en_punto(_jugador.global_position)
	if _visibilidad > 0.0:
		_deteccion = clampf(_deteccion + _nivel.deteccion_por_segundo * delta, 0.0, 100.0)
	else:
		_deteccion = clampf(_deteccion - _nivel.reduccion_deteccion * delta, 0.0, 100.0)

	_actualizar_hud_deteccion()
	if _deteccion >= _nivel.alerta_umbral:
		_activar_alerta()


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var tecla := (event as InputEventKey).keycode
	if tecla == KEY_F2:
		_set_terminal_visible(not _terminal_visible)
		get_viewport().set_input_as_handled()
	elif tecla == KEY_ESCAPE:
		if is_instance_valid(_panel_ayuda) and _panel_ayuda.visible:
			_panel_ayuda.hide()
		elif _terminal_visible:
			_set_terminal_visible(false)
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var tecla := (event as InputEventKey).keycode
	if tecla == KEY_F1:
		_toggle_ayuda()
		get_viewport().set_input_as_handled()
	elif tecla == KEY_T:
		_set_terminal_visible(true)
		get_viewport().set_input_as_handled()
	elif tecla == KEY_R and _alerta_activa:
		_reintentar()
		get_viewport().set_input_as_handled()


func _nivel_por_defecto() -> NivelNmapLibraryStealthData:
	var datos := NivelNmapLibraryStealthData.new()
	datos.id_nivel = "nmap_library_fallback"
	datos.titulo_ui = "SIMULADOR NMAP"
	datos.fase = 1
	datos.nombre_fase = "RECONOCIMIENTO GUIADO"
	datos.briefing = "Simulación de reconocimiento: cada comando mueve al auditor a una estación."
	datos.objetivo = "Recorre cuatro estaciones con comandos nmap precisos."
	datos.obstaculos = [{"x": 300.0, "y": 300.0, "w": 360.0, "h": 44.0, "tipo": "estanteria"}]
	datos.zonas = [{"id": "sala_lectura", "x": 120.0, "y": 200.0, "w": 520.0, "h": 480.0, "etiqueta": "SALA DE LECTURA", "color": "#18d3a0"}]
	datos.sensores = [{"x": 800.0, "y": 240.0, "radio": 220.0, "cono": 70.0, "angulo": 90.0, "barrido": 20.0, "velocidad": 0.5, "ruta": [], "etiqueta": "IDS"}]
	datos.hosts = [{"id": "h1", "ip": "192.168.1.10", "nombre": "Terminal A", "x": 420.0, "y": 420.0, "servicio": "ssh", "version": "OpenSSH 9.3", "puerto": "22"}]
	datos.objetivos = [
		{
			"id": "descubrir", "titulo": "Paso 1 · Entrada → Estantería",
			"comandos": ["nmap -sn 192.168.1.0/24 -T1"], "host_ids": ["h1"],
			"destino_x": 300.0, "destino_y": 380.0, "etiqueta": "ESTANTERÍA", "reaccion": "pulse",
			"ruido": 0.1, "puntos": 110, "requiere_zona": "", "requiere_oculto": false,
			"mensaje": "Host 192.168.1.10 descubierto. Primera estación alcanzada.",
			"pista": "nmap -sn 192.168.1.0/24 -T1",
		},
		{
			"id": "syn", "titulo": "Paso 2 → Terminal",
			"comandos": ["nmap -sS -p 22 192.168.1.10 -T1"], "host_ids": ["h1"],
			"destino_x": 520.0, "destino_y": 450.0, "etiqueta": "TERMINAL", "reaccion": "reveal",
			"ruido": 0.14, "puntos": 130, "requiere_zona": "", "requiere_oculto": false,
			"mensaje": "22/tcp abierto. Eco de escaneo en la terminal.",
			"pista": "nmap -sS -p 22 192.168.1.10 -T1",
		},
		{
			"id": "puertos", "titulo": "Paso 3 → Estantes",
			"comandos": ["nmap -p 22,80 192.168.1.10 -T1"], "host_ids": ["h1"],
			"destino_x": 260.0, "destino_y": 520.0, "etiqueta": "COBERTURA", "reaccion": "ports",
			"ruido": 0.16, "puntos": 150, "requiere_zona": "", "requiere_oculto": false,
			"mensaje": "Puertos 22 y 80 mapeados desde cobertura.",
			"pista": "nmap -p 22,80 192.168.1.10 -T1",
		},
		{
			"id": "servicio", "titulo": "Paso 4 → Extracción",
			"comandos": ["nmap -sV -p 22 192.168.1.10 -T1"], "host_ids": ["h1"],
			"destino_x": 150.0, "destino_y": 240.0, "etiqueta": "EXTRACCIÓN", "reaccion": "complete",
			"ruido": 0.2, "puntos": 180, "requiere_zona": "", "requiere_oculto": false,
			"mensaje": "OpenSSH 9.3 identificado. Ruta completada.",
			"pista": "nmap -sV -p 22 192.168.1.10 -T1",
		},
	]
	datos.flag_final = "FLAG{nmap_basic_recon}"
	datos.tiempo_limite = 180.0
	return datos


func _aplicar_nivel(datos: NivelNmapLibraryStealthData) -> void:
	_limpiar_mundo()
	_zonas = datos.zonas.duplicate(true)
	_objetivos = datos.objetivos.duplicate(true)
	_objetivos_hechos.clear()
	_sensores.clear()
	_hosts.clear()
	_hosts_descubiertos_ids.clear()
	_deteccion = 0.0
	_visibilidad = 0.0
	_tiempo_patrulla = 0.0

	var piso := _poligono_rect(float(datos.ancho_mundo), float(datos.alto_mundo), COLOR_FONDO)
	mundo.add_child(piso)

	for zona_v in _zonas:
		_crear_zona(zona_v as Dictionary)
	for obstaculo_v in datos.obstaculos:
		_crear_obstaculo(obstaculo_v as Dictionary)
	for host_v in datos.hosts:
		_crear_host(host_v as Dictionary)
	for sensor_v in datos.sensores:
		_crear_sensor(sensor_v as Dictionary)
	_crear_jugador(datos)
	_crear_ruta_y_estaciones()

	_registrar_botones_rapidos()
	_actualizar_objetivo_ui()
	_actualizar_hud_deteccion()
	_escribir_log("FASE %d · %s" % [datos.fase, datos.nombre_fase], COLOR_CYAN)
	_escribir_log(datos.briefing, COLOR_TEXTO)
	_escribir_log("Objetivo: " + datos.objetivo, COLOR_VERDE)
	_escribir_log("Comandos mueven al sprite · T/F2 terminal · ESC ocultar · F1 ayuda · help · clear", COLOR_CYAN)
	_terminal_visible = true
	if is_instance_valid(_panel_terminal):
		_panel_terminal.visible = true
	_actualizar_boton_terminal()


func _limpiar_mundo() -> void:
	for hijo in mundo.get_children():
		mundo.remove_child(hijo)
		hijo.queue_free()
	_jugador = null
	_camara = null
	_flecha = null
	_sensores.clear()
	_enjambre.clear()
	_cadenas.clear()
	_estaciones.clear()
	_ruta_visual = null
	_conos_originales.clear()
	_moviendose = false
	_enjambre_activo = false
	mundo.position = Vector2.ZERO


func _crear_zona(cfg: Dictionary) -> void:
	var color := Color(_s(cfg, "color", "#18d3a0"))
	color.a = 0.13
	var x := _f(cfg, "x")
	var y := _f(cfg, "y")
	var ancho := _f(cfg, "w", 200.0)
	var alto := _f(cfg, "h", 160.0)
	var poligono := _poligono_rect(ancho, alto, color)
	poligono.position = Vector2(x, y)
	mundo.add_child(poligono)

	var borde := Line2D.new()
	borde.points = PackedVector2Array([
		Vector2(x, y), Vector2(x + ancho, y), Vector2(x + ancho, y + alto),
		Vector2(x, y + alto), Vector2(x, y)
	])
	borde.width = 2.0
	borde.default_color = color
	borde.default_color.a = 0.8
	mundo.add_child(borde)

	var etiqueta := Label.new()
	etiqueta.text = _s(cfg, "etiqueta", "ZONA")
	etiqueta.position = Vector2(x + 10.0, y + 8.0)
	etiqueta.add_theme_font_size_override("font_size", 14)
	etiqueta.modulate = color
	mundo.add_child(etiqueta)


func _crear_obstaculo(cfg: Dictionary) -> void:
	var cuerpo := StaticBody2D.new()
	cuerpo.collision_layer = 1
	cuerpo.collision_mask = 0
	cuerpo.position = Vector2(_f(cfg, "x"), _f(cfg, "y"))

	var ancho := _f(cfg, "w", 100.0)
	var alto := _f(cfg, "h", 40.0)
	var forma := CollisionShape2D.new()
	var caja := RectangleShape2D.new()
	caja.size = Vector2(ancho, alto)
	forma.shape = caja
	cuerpo.add_child(forma)

	var color := COLOR_ESTANTERIA if _s(cfg, "tipo") == "estanteria" else COLOR_MESA
	var poligono := _poligono_rect(ancho, alto, color)
	cuerpo.add_child(poligono)

	var borde := Line2D.new()
	borde.points = PackedVector2Array([
		Vector2.ZERO, Vector2(ancho, 0.0), Vector2(ancho, alto),
		Vector2(0.0, alto), Vector2.ZERO
	])
	borde.width = 2.0
	borde.default_color = Color(0.2, 0.85, 0.85, 0.45)
	cuerpo.add_child(borde)
	mundo.add_child(cuerpo)


func _crear_host(cfg: Dictionary) -> void:
	var nodo := Node2D.new()
	nodo.position = Vector2(_f(cfg, "x"), _f(cfg, "y"))
	var visual := _poligono_rect(58.0, 38.0, Color("#23344d"))
	visual.position = Vector2(-29.0, -19.0)
	nodo.add_child(visual)

	var etiqueta := Label.new()
	etiqueta.text = _s(cfg, "ip")
	etiqueta.position = Vector2(-34.0, -42.0)
	etiqueta.add_theme_font_size_override("font_size", 13)
	etiqueta.modulate = COLOR_TEXTO
	nodo.add_child(etiqueta)

	mundo.add_child(nodo)
	_hosts[_s(cfg, "id")] = {
		"nodo": nodo,
		"visual": visual,
		"etiqueta": etiqueta,
		"datos": cfg,
	}


func _crear_sensor(cfg: Dictionary) -> void:
	var nodo := Node2D.new()
	nodo.position = Vector2(_f(cfg, "x"), _f(cfg, "y"))
	nodo.set_meta("config", cfg)
	nodo.set_meta("angulo_actual", deg_to_rad(_f(cfg, "angulo")))

	var cono := Polygon2D.new()
	cono.name = "Cono"
	cono.color = Color(1.0, 0.25, 0.28, 0.17)
	_conos_originales[str(cono.get_instance_id())] = cono.color
	nodo.add_child(cono)

	var cuerpo := Polygon2D.new()
	cuerpo.polygon = _circulo(13.0, 16)
	cuerpo.color = COLOR_ROJO
	nodo.add_child(cuerpo)

	var etiqueta := Label.new()
	etiqueta.text = _s(cfg, "etiqueta", "SENSOR")
	etiqueta.position = Vector2(16.0, -28.0)
	etiqueta.add_theme_font_size_override("font_size", 12)
	etiqueta.modulate = COLOR_ROJO
	nodo.add_child(etiqueta)

	mundo.add_child(nodo)
	_sensores.append(nodo)


func _crear_jugador(datos: NivelNmapLibraryStealthData) -> void:
	var cuerpo := CharacterBody2D.new()
	cuerpo.name = "Agente"
	cuerpo.collision_layer = 2
	cuerpo.collision_mask = 1

	var forma := CollisionShape2D.new()
	var circulo := CircleShape2D.new()
	circulo.radius = 15.0
	forma.shape = circulo
	cuerpo.add_child(forma)

	var visual := Polygon2D.new()
	visual.polygon = _circulo(15.0, 20)
	visual.color = COLOR_CYAN
	cuerpo.add_child(visual)

	var flecha := Polygon2D.new()
	flecha.polygon = PackedVector2Array([Vector2(22.0, 0.0), Vector2(7.0, -7.0), Vector2(7.0, 7.0)])
	flecha.color = Color.WHITE
	cuerpo.add_child(flecha)

	var camara := Camera2D.new()
	camara.enabled = true
	camara.position_smoothing_enabled = true
	camara.position_smoothing_speed = 8.0
	camara.limit_left = 0
	camara.limit_top = 0
	camara.limit_right = int(datos.ancho_mundo)
	camara.limit_bottom = int(datos.alto_mundo)
	cuerpo.add_child(camara)

	cuerpo.global_position = _posicion_inicial(datos)
	mundo.add_child(cuerpo)
	camara.make_current()
	_jugador = cuerpo
	_camara = camara
	_flecha = flecha


func _posicion_inicial(datos: NivelNmapLibraryStealthData) -> Vector2:
	var inicio := Vector2(datos.inicio_x, datos.inicio_y)
	if inicio != Vector2.ZERO:
		return inicio
	if datos.zonas.is_empty():
		return Vector2(160.0, 850.0)
	var zona: Dictionary = datos.zonas[0]
	return Vector2(
		_f(zona, "x") + _f(zona, "w", 200.0) * 0.5,
		_f(zona, "y") + _f(zona, "h", 160.0) * 0.5
	)


func _actualizar_sensores(delta: float) -> void:
	_tiempo_patrulla += delta
	_visibilidad = 0.0

	for sensor in _sensores:
		var cfg: Dictionary = sensor.get_meta("config")
		var ruta: Array = _a(cfg, "ruta")
		if ruta.size() > 1:
			var tramo := fposmod(_tiempo_patrulla * 0.35, float(ruta.size() - 1))
			var indice := int(tramo)
			var fraccion := tramo - float(indice)
			var desde := _vector_desde(ruta[indice])
			var hasta := _vector_desde(ruta[indice + 1])
			sensor.global_position = desde.lerp(hasta, fraccion)

		var angulo := deg_to_rad(_f(cfg, "angulo")) + sin(_tiempo_patrulla * _f(cfg, "velocidad")) * deg_to_rad(_f(cfg, "barrido"))
		sensor.set_meta("angulo_actual", angulo)

		var cono := sensor.get_node_or_null("Cono") as Polygon2D
		if is_instance_valid(cono):
			cono.polygon = _puntos_cono(_f(cfg, "radio", 200.0), deg_to_rad(_f(cfg, "cono", 70.0)), angulo)

		if _sensor_ve(sensor):
			_visibilidad = maxf(_visibilidad, 1.0)


func _sensor_ve(sensor: Node2D) -> bool:
	if not is_instance_valid(_jugador):
		return false
	var cfg: Dictionary = sensor.get_meta("config")
	var vector := _jugador.global_position - sensor.global_position
	var distancia := vector.length()
	if distancia > _f(cfg, "radio", 200.0):
		return false

	var cono := _f(cfg, "cono", 70.0)
	if cono < 359.0:
		var angulo := float(sensor.get_meta("angulo_actual"))
		var direccion := Vector2.RIGHT.rotated(angulo)
		if direccion.dot(vector.normalized()) < cos(deg_to_rad(cono * 0.5)):
			return false

	return not _hay_obstaculo(sensor.global_position, _jugador.global_position)


func _hay_obstaculo(desde: Vector2, hasta: Vector2) -> bool:
	var mundo_2d := mundo.get_world_2d()
	if mundo_2d == null:
		return false
	var consulta := PhysicsRayQueryParameters2D.create(desde, hasta)
	consulta.collision_mask = 1
	return not mundo_2d.direct_space_state.intersect_ray(consulta).is_empty()


func _cumple_condiciones(objetivo: Dictionary) -> Dictionary:
	var punto := _punto_objetivo(objetivo)
	var zona := _s(objetivo, "requiere_zona")
	if zona != "" and not _punto_en_zona(punto, zona):
		var mensaje := "La estación destino no está en " + zona + "."
		_escribir_log(mensaje, COLOR_ROJO)
		return {"ok": false, "mensaje": mensaje}
	if _b(objetivo, "requiere_oculto") and _visibilidad_en_punto(punto) > 0.0:
		var mensaje_oculto := "La estación destino está bajo un cono; usa otra ruta o espera."
		_escribir_log(mensaje_oculto, COLOR_ROJO)
		return {"ok": false, "mensaje": mensaje_oculto}
	return {"ok": true, "mensaje": ""}


func _punto_en_zona(punto: Vector2, id_zona: String) -> bool:
	for zona_v in _zonas:
		var zona: Dictionary = zona_v
		if _s(zona, "id") != id_zona:
			continue
		var rect := Rect2(_f(zona, "x"), _f(zona, "y"), _f(zona, "w"), _f(zona, "h"))
		return rect.has_point(punto)
	return false


func _jugador_en_zona(id_zona: String) -> bool:
	if not is_instance_valid(_jugador):
		return false
	return _punto_en_zona(_jugador.global_position, id_zona)


func _jugador_en_zona_actual() -> bool:
	for zona_v in _zonas:
		var zona: Dictionary = zona_v
		if _jugador_en_zona(_s(zona, "id")):
			return true
	return false


func _revelar_host(id_host: String, objetivo: Dictionary) -> void:
	if not _hosts.has(id_host):
		return
	var entrada: Dictionary = _hosts[id_host]
	var datos: Dictionary = entrada.get("datos", {})
	if not _hosts_descubiertos_ids.has(id_host):
		_hosts_descubiertos_ids.append(id_host)
	var visual := entrada.get("visual") as Polygon2D
	var etiqueta := entrada.get("etiqueta") as Label
	if is_instance_valid(visual):
		visual.color = Color("#1d6f63")
	if is_instance_valid(etiqueta):
		var detalle := _s(datos, "servicio")
		if detalle != "":
			detalle += "/" + _s(datos, "puerto") + " " + _s(datos, "version")
		etiqueta.text = _s(datos, "ip") + (" · " + detalle if detalle != "" else "")
		etiqueta.modulate = COLOR_VERDE
	_escribir_log("Host " + _s(datos, "ip") + " marcado: " + _s(objetivo, "mensaje", "descubierto"), COLOR_VERDE)


func _sumar_deteccion(ruido: float, comando: String, punto: Vector2) -> void:
	var factor := 1.0
	var visibilidad := _visibilidad_en_punto(punto)
	if visibilidad > 0.0:
		factor += visibilidad * 0.9
	elif _con_cobertura_cerca_punto(punto, 240.0):
		factor *= 0.35
	var comando_minusculas := comando.to_lower()
	if comando_minusculas.contains("-t0") or comando_minusculas.contains("-t1"):
		factor *= 0.55
	if _es_comando_ruidoso(comando):
		factor *= 2.2

	_deteccion = clampf(_deteccion + ruido * 100.0 * factor, 0.0, 100.0)
	_actualizar_hud_deteccion()
	if _deteccion >= (_nivel.alerta_umbral if _nivel else 100.0):
		_activar_alerta()


func _con_cobertura_cerca_punto(punto: Vector2, radio: float) -> bool:
	var sensores_cerca := 0
	for sensor in _sensores:
		if sensor.global_position.distance_to(punto) > radio:
			continue
		sensores_cerca += 1
		if not _hay_obstaculo(punto, sensor.global_position):
			return false
	return sensores_cerca > 0


func _visibilidad_en_punto(punto: Vector2) -> float:
	for sensor in _sensores:
		var cfg: Dictionary = sensor.get_meta("config", {})
		var centro := sensor.global_position
		if punto.distance_to(centro) > _f(cfg, "radio"):
			continue
		if _hay_obstaculo(centro, punto):
			continue
		var angulo := float(sensor.get_meta("angulo_actual", 0.0))
		var apertura := deg_to_rad(_f(cfg, "cono", 70.0))
		if absf((punto - centro).angle() - angulo) > apertura * 0.5:
			continue
		return 1.0
	return 0.0


func _pulso(centro: Vector2, color: Color, radio: float) -> void:
	var poligono := Polygon2D.new()
	poligono.polygon = _circulo(radio, 32)
	poligono.position = centro
	poligono.color = Color(color.r, color.g, color.b, 0.28)
	poligono.scale = Vector2.ONE * 0.16
	mundo.add_child(poligono)
	var tween := create_tween().set_parallel(true)
	tween.tween_property(poligono, "scale", Vector2.ONE, 0.5).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(poligono, "modulate:a", 0.0, 0.5)
	tween.tween_callback(poligono.queue_free)


func _onda_escaneo(desde: Vector2, hasta: Vector2) -> void:
	var linea := Line2D.new()
	linea.points = PackedVector2Array([desde, hasta])
	linea.width = 3.0
	linea.default_color = Color(0.0, 0.84, 0.76, 0.85)
	mundo.add_child(linea)
	var destello := Polygon2D.new()
	destello.polygon = _circulo(9.0, 12)
	destello.color = COLOR_CYAN
	destello.position = desde
	mundo.add_child(destello)
	var tween := create_tween()
	tween.tween_property(destello, "position", hasta, 0.5).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tween.parallel().tween_property(linea, "modulate:a", 0.0, 0.55)
	tween.tween_callback(func() -> void:
		destello.queue_free()
		linea.queue_free()
	)


func _sacudir_mundo(intensidad: float) -> void:
	if not is_instance_valid(mundo):
		return
	var tween := create_tween()
	for i in range(8):
		var vector := Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0))
		if vector == Vector2.ZERO:
			vector = Vector2.RIGHT
		var offset := vector.normalized() * intensidad * (1.0 - float(i) / 9.0)
		tween.tween_property(mundo, "position", offset, 0.035)
	tween.tween_property(mundo, "position", Vector2.ZERO, 0.06)


func _indice_objetivo_actual() -> int:
	for i in range(_objetivos.size()):
		var objetivo: Dictionary = _objetivos[i]
		if not bool(_objetivos_hechos.get(str(objetivo.get("id", "")), false)):
			return i
	return -1


func _punto_objetivo(objetivo: Dictionary) -> Vector2:
	if objetivo.has("destino_x") and objetivo.has("destino_y"):
		return Vector2(_f(objetivo, "destino_x"), _f(objetivo, "destino_y"))
	if is_instance_valid(_jugador):
		return _jugador.global_position
	if _nivel != null:
		return Vector2(_nivel.inicio_x, _nivel.inicio_y)
	return Vector2.ZERO


func _mover_a_estacion(objetivo: Dictionary) -> void:
	if not is_instance_valid(_jugador):
		return
	var destino := _punto_objetivo(objetivo)
	var desde := _jugador.global_position
	var distancia := desde.distance_to(destino)
	var velocidad := maxf(_nivel.velocidad_jugador if _nivel else 260.0, 1.0)
	var minima := _nivel.duracion_movimiento_min if _nivel else 0.5
	var maxima := _nivel.duracion_movimiento_max if _nivel else 1.2
	var duracion := clampf(distancia / velocidad, minima, maxima)
	_moviendose = true
	if is_instance_valid(_flecha):
		_flecha.rotation = (destino - desde).angle()
	_onda_escaneo(desde, destino)
	var tween := create_tween()
	tween.tween_property(_jugador, "global_position", destino, duracion).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tween.tween_callback(func() -> void:
		_moviendose = false
		var color := COLOR_VERDE if _s(objetivo, "reaccion") == "complete" else COLOR_CYAN
		_pulso(destino, color, _nivel.radio_onda if _nivel else 230.0)
	)


func _reaccion_objetivo(objetivo: Dictionary) -> void:
	var destino := _punto_objetivo(objetivo)
	var radio := _nivel.radio_onda if _nivel else 230.0
	match _s(objetivo, "reaccion"):
		"reveal":
			_pulso(destino, COLOR_CYAN, radio)
		"ports":
			_pulso(destino, Color("#ffc857"), radio * 0.8)
		"complete":
			_pulso(destino, COLOR_VERDE, radio * 1.15)
		_:
			_pulso(destino, COLOR_CYAN, radio)


func _es_comando_ruidoso(comando: String) -> bool:
	var texto := comando.to_lower()
	if texto.contains("-a") or texto.contains("-t3") or texto.contains("-t4") or texto.contains("-t5"):
		return true
	if texto.contains("-p") or texto.contains("-sn") or texto.contains("-t0") or texto.contains("-t1"):
		return false
	return not _destinos_comando(texto).is_empty()


func _destinos_comando(comando: String) -> Array[String]:
	var salida: Array[String] = []
	for parte in comando.replace("\t", " ").split(" ", false):
		var token := str(parte).strip_edges().to_lower()
		if token.is_empty() or token == "nmap" or token == "sudo" or token.begins_with("-"):
			continue
		salida.append(token)
	return salida


func _destinos_validos() -> Array[String]:
	var salida: Array[String] = []
	for entrada in _hosts.values():
		var datos: Dictionary = (entrada as Dictionary).get("datos", {})
		var ip := _s(datos, "ip")
		if ip != "" and not salida.has(ip):
			salida.append(ip)
	for objetivo in _objetivos:
		for comando_v in _a(objetivo, "comandos"):
			for destino in _destinos_comando(str(comando_v)):
				if not salida.has(destino):
					salida.append(destino)
	return salida


func _motivo_error(comando: String) -> String:
	var destinos := _destinos_comando(comando)
	if destinos.is_empty():
		return "Formato no reconocido. Usa nmap y pulsa F1 para la referencia rápida."
	var conocidos := _destinos_validos()
	for destino in destinos:
		if not conocidos.has(destino):
			return "Equipo o rango desconocido: " + destino + ". Rebote en estanterías."
	return "Ese equipo existe, pero no es el objetivo del paso actual."


func _activar_enjambre(comando: String) -> void:
	_enjambre_activo = true
	_deteccion = clampf(_deteccion + 46.0, 0.0, 100.0)
	_actualizar_hud_deteccion()
	_escribir_log("IDS ENJAMBRE · " + comando + " disparó guardias y conos en cadena.", COLOR_ROJO)
	_cadena_sensores()
	_sacudir_mundo(13.0)
	if is_instance_valid(_overlay_alarma):
		var tween_alarma := create_tween()
		tween_alarma.tween_property(_overlay_alarma, "modulate:a", 1.0, 0.08)
		tween_alarma.tween_property(_overlay_alarma, "modulate:a", 0.0, 0.65)
	if not is_instance_valid(_jugador):
		return
	var ancho := _nivel.ancho_mundo if _nivel else 1600
	var alto := _nivel.alto_mundo if _nivel else 1000
	for i in range(6):
		var guardia := Node2D.new()
		var cuerpo := Polygon2D.new()
		cuerpo.polygon = _circulo(12.0, 3)
		cuerpo.color = COLOR_ROJO
		guardia.add_child(cuerpo)
		var aviso := Label.new()
		aviso.text = "!"
		aviso.position = Vector2(-4.0, -30.0)
		aviso.add_theme_font_size_override("font_size", 22)
		aviso.modulate = COLOR_ROJO
		guardia.add_child(aviso)
		var origen := Vector2(randf_range(0.0, ancho), -50.0)
		if i % 2 == 1:
			origen = Vector2(ancho + 50.0, randf_range(0.0, alto))
		guardia.global_position = origen
		mundo.add_child(guardia)
		_enjambre.append(guardia)
		var destino_guardia := _jugador.global_position + Vector2(randf_range(-42.0, 42.0), randf_range(-42.0, 42.0))
		var tween_guardia := create_tween()
		tween_guardia.tween_property(guardia, "global_position", destino_guardia, 0.7 + float(i) * 0.05).set_trans(Tween.TRANS_CUBIC)
	if _deteccion >= (_nivel.alerta_umbral if _nivel else 100.0):
		_activar_alerta()


func _cadena_sensores() -> void:
	var centros: Array[Vector2] = []
	for sensor in _sensores:
		centros.append(sensor.global_position)
		var cono := sensor.get_node_or_null("Cono") as Polygon2D
		if is_instance_valid(cono):
			var clave := str(cono.get_instance_id())
			if not _conos_originales.has(clave):
				_conos_originales[clave] = cono.color
			cono.color = Color(1.0, 0.12, 0.18, 0.42)
		var aviso := Label.new()
		aviso.text = "!"
		aviso.position = Vector2(16.0, -46.0)
		aviso.add_theme_font_size_override("font_size", 20)
		aviso.modulate = COLOR_ROJO
		aviso.set_meta("temporal", true)
		sensor.add_child(aviso)
	for i in range(centros.size() - 1):
		var linea := Line2D.new()
		linea.points = PackedVector2Array([centros[i], centros[i + 1]])
		linea.width = 2.0
		linea.default_color = Color(1.0, 0.15, 0.2, 0.55)
		mundo.add_child(linea)
		_cadenas.append(linea)


func _calmar_enjambre() -> void:
	if not _enjambre_activo:
		return
	for guardia in _enjambre:
		if is_instance_valid(guardia):
			var tween := create_tween()
			tween.tween_property(guardia, "modulate:a", 0.0, 0.35)
			tween.tween_callback(guardia.queue_free)
	_enjambre.clear()
	for linea in _cadenas:
		if is_instance_valid(linea):
			linea.queue_free()
	_cadenas.clear()
	for sensor in _sensores:
		var cono := sensor.get_node_or_null("Cono") as Polygon2D
		if is_instance_valid(cono):
			cono.color = _conos_originales.get(str(cono.get_instance_id()), Color(1.0, 0.25, 0.28, 0.17))
		for hijo in sensor.get_children():
			if hijo.has_meta("temporal"):
				hijo.queue_free()
	if is_instance_valid(_overlay_alarma):
		var tween_alarma := create_tween()
		tween_alarma.tween_property(_overlay_alarma, "modulate:a", 0.0, 0.3)
	_deteccion = maxf(0.0, _deteccion - 12.0)
	_enjambre_activo = false
	_actualizar_hud_deteccion()


func _rebote_scan(comando: String, motivo: String) -> void:
	_escribir_log("REBOTE · " + motivo, COLOR_ROJO)
	_sacudir_mundo(7.0)
	var origen := _jugador.global_position if is_instance_valid(_jugador) else Vector2.ZERO
	var contador := 0
	for obstaculo_v in (_nivel.obstaculos if _nivel else []):
		var obstaculo: Dictionary = obstaculo_v as Dictionary
		var centro := Vector2(_f(obstaculo, "x") + _f(obstaculo, "w") * 0.5, _f(obstaculo, "y") + _f(obstaculo, "h") * 0.5)
		if centro.distance_to(origen) > 760.0:
			continue
		_pulso(centro, COLOR_ROJO, 48.0)
		var chispa := Label.new()
		chispa.text = "×"
		chispa.position = centro + Vector2(-6.0, -20.0)
		chispa.add_theme_font_size_override("font_size", 22)
		chispa.modulate = COLOR_ROJO
		mundo.add_child(chispa)
		var tween := create_tween()
		tween.tween_property(chispa, "position", chispa.position + Vector2(0.0, -26.0), 0.35)
		tween.parallel().tween_property(chispa, "modulate:a", 0.0, 0.35)
		tween.tween_callback(chispa.queue_free)
		contador += 1
		if contador >= 3:
			break
	_sumar_deteccion(0.08, comando, origen)


func _crear_ruta_y_estaciones() -> void:
	_estaciones.clear()
	if _nivel == null:
		return
	var puntos := PackedVector2Array()
	puntos.append(Vector2(_nivel.inicio_x, _nivel.inicio_y))
	for i in range(_objetivos.size()):
		var objetivo: Dictionary = _objetivos[i]
		var punto := _punto_objetivo(objetivo)
		puntos.append(punto)
		_crear_estacion(punto, _s(objetivo, "etiqueta", "P%d" % (i + 1)), i)
	var ruta := Line2D.new()
	ruta.points = puntos
	ruta.width = 2.0
	ruta.default_color = Color(0.0, 0.84, 0.76, 0.22)
	mundo.add_child(ruta)
	_ruta_visual = ruta
	_actualizar_estaciones()


func _crear_estacion(punto: Vector2, etiqueta: String, indice: int) -> void:
	var nodo := Node2D.new()
	nodo.position = punto
	nodo.set_meta("indice", indice)
	var marco := Polygon2D.new()
	marco.name = "Marco"
	marco.polygon = _circulo(22.0, 8)
	marco.color = Color(0.0, 0.84, 0.76, 0.13)
	nodo.add_child(marco)
	var circulo := _circulo(22.0, 8)
	circulo.append(circulo[0])
	var borde := Line2D.new()
	borde.name = "Borde"
	borde.points = circulo
	borde.width = 2.0
	borde.default_color = Color(0.0, 0.84, 0.76, 0.65)
	nodo.add_child(borde)
	var texto := Label.new()
	texto.name = "Etiqueta"
	texto.text = "P%d %s" % [indice + 1, etiqueta]
	texto.position = Vector2(-72.0, -44.0)
	texto.add_theme_font_size_override("font_size", 11)
	texto.modulate = COLOR_CYAN
	nodo.add_child(texto)
	mundo.add_child(nodo)
	_estaciones.append(nodo)


func _actualizar_estaciones() -> void:
	var actual := _indice_objetivo_actual()
	for nodo in _estaciones:
		var indice := int(nodo.get_meta("indice", -1))
		var borde := nodo.get_node_or_null("Borde") as Line2D
		var texto := nodo.get_node_or_null("Etiqueta") as Label
		var color := Color(0.55, 0.7, 0.8, 0.28)
		if indice < actual:
			color = Color(0.48, 1.0, 0.7, 0.55)
		elif indice == actual:
			color = Color(1.0, 0.78, 0.34, 0.9)
		if is_instance_valid(borde):
			borde.default_color = color
		if is_instance_valid(texto):
			texto.modulate = color


func _estaciones_ui() -> Array[Dictionary]:
	var salida: Array[Dictionary] = []
	for nodo in _estaciones:
		var texto := nodo.get_node_or_null("Etiqueta") as Label
		salida.append({
			"indice": int(nodo.get_meta("indice", -1)),
			"etiqueta": texto.text if is_instance_valid(texto) else "",
			"posicion": {"x": nodo.global_position.x, "y": nodo.global_position.y},
		})
	return salida


func _todos_objetivos() -> bool:
	if _objetivos.is_empty():
		return false
	for objetivo in _objetivos:
		if not bool(_objetivos_hechos.get(str(objetivo.get("id", "")), false)):
			return false
	return true


func _flag_actual() -> String:
	if _todos_objetivos() and _nivel != null:
		return _nivel.flag_final
	return ""


func _hosts_descubiertos() -> Array[String]:
	var ips: Array[String] = []
	for id_host in _hosts_descubiertos_ids:
		if not _hosts.has(id_host):
			continue
		var entrada: Dictionary = _hosts[id_host]
		var datos: Dictionary = entrada.get("datos", {})
		ips.append(_s(datos, "ip"))
	return ips


func _completar_nivel() -> void:
	if _completado:
		return
	_completado = true
	_partida_activa = false
	_escribir_log("MISIÓN COMPLETADA · " + _flag_actual() + " · PUNTOS " + str(_puntos), COLOR_VERDE)
	await get_tree().create_timer(0.8).timeout
	if is_instance_valid(self):
		minijuego_completado.emit(_puntos)


func _activar_alerta() -> void:
	if _alerta_activa or _completado:
		return
	_alerta_activa = true
	_partida_activa = false
	_escribir_log("ALERTA IDS · Detección al 100%. Vuelve a intentar la fase.", COLOR_ROJO)
	if is_instance_valid(_panel_alerta):
		_panel_alerta.show()


func _reintentar() -> void:
	_alerta_activa = false
	if is_instance_valid(_panel_alerta):
		_panel_alerta.hide()
	if _nivel_original != null:
		inicializar_minijuego(_nivel_original)


func _salir_tras_alerta() -> void:
	_alerta_activa = false
	if is_instance_valid(_panel_alerta):
		_panel_alerta.hide()
	minijuego_completado.emit(_puntos)


func _normalizar_comando(texto: String) -> String:
	var limpio := texto.strip_edges().to_lower().replace("\t", " ")
	var partes: Array[String] = []
	for parte in limpio.split(" ", false):
		if parte.is_empty() or parte == "nmap":
			continue
		partes.append(parte)

	var banderas: Array[String] = []
	var destinos: Array[String] = []
	for parte in partes:
		if parte.begins_with("-"):
			banderas.append(parte)
		else:
			destinos.append(parte)
	banderas.sort()
	destinos.sort()

	var resultado: Array[String] = []
	resultado.append_array(banderas)
	resultado.append_array(destinos)
	return " ".join(resultado)


func _pista_rapida(comando: String) -> String:
	var texto := comando.to_lower()
	if texto.contains("-t4") or texto.contains("-t5") or texto.contains("-a"):
		return "El timing agresivo dispara el IDS; cambia a -T1."
	var indice := _indice_objetivo_actual()
	if indice >= 0:
		var objetivo: Dictionary = _objetivos[indice]
		var pista := _s(objetivo, "pista")
		if pista != "":
			var comandos: Array = _a(objetivo, "comandos")
			if not comandos.is_empty():
				return pista + " Comando principal: " + str(comandos[0]) + "."
			return pista
	return "Pulsa F1 para ver la referencia rápida de comandos."


func _consola_tiene_foco() -> bool:
	return is_instance_valid(_line_edit) and _line_edit.has_focus()


func _on_texto_enviado(_texto: String) -> void:
	_ejecutar_linea_consola()


func _ejecutar_linea_consola() -> void:
	if not is_instance_valid(_line_edit):
		return
	var comando := _line_edit.text
	_line_edit.text = ""
	procesar_comando(comando)
	_line_edit.grab_focus()


func _on_boton_rapido(comando: String) -> void:
	if not is_instance_valid(_line_edit):
		return
	_line_edit.text = comando
	_ejecutar_linea_consola()


func _toggle_ayuda() -> void:
	if is_instance_valid(_panel_ayuda):
		_panel_ayuda.visible = not _panel_ayuda.visible


func _ajustar_hud_al_contenedor() -> void:
	if is_instance_valid(viewport_mundo):
		viewport_mundo.size = Vector2i(maxi(1, int(size.x)), maxi(1, int(size.y)))
		viewport_mundo.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	if is_instance_valid(_scanlines):
		_scanlines.set_anchors_preset(Control.PRESET_FULL_RECT)
	if is_instance_valid(_panel_estado):
		_panel_estado.set_anchors_preset(Control.PRESET_TOP_WIDE)
		_panel_estado.offset_left = 14.0
		_panel_estado.offset_right = -14.0
		_panel_estado.offset_top = 12.0
		_panel_estado.offset_bottom = 78.0
	if is_instance_valid(_panel_terminal):
		_panel_terminal.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		_panel_terminal.offset_left = 14.0
		_panel_terminal.offset_right = -14.0
		_panel_terminal.offset_top = -268.0
		_panel_terminal.offset_bottom = -70.0
	if is_instance_valid(_btn_terminal):
		_btn_terminal.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		_btn_terminal.offset_left = -206.0
		_btn_terminal.offset_top = 92.0
		_btn_terminal.offset_right = -14.0
		_btn_terminal.offset_bottom = 126.0
	if is_instance_valid(_panel_ayuda):
		_centrar_panel(_panel_ayuda, 760.0, 500.0)
	if is_instance_valid(_panel_alerta):
		_centrar_panel(_panel_alerta, 560.0, 240.0)


func _centrar_panel(panel: PanelContainer, ancho: float, alto: float) -> void:
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -ancho * 0.5
	panel.offset_top = -alto * 0.5
	panel.offset_right = ancho * 0.5
	panel.offset_bottom = alto * 0.5


func _set_terminal_visible(visible: bool) -> void:
	if not is_instance_valid(_panel_terminal):
		return
	_terminal_visible = visible
	_panel_terminal.visible = visible
	if visible and is_instance_valid(_line_edit):
		_line_edit.grab_focus()
	elif is_instance_valid(_line_edit):
		_line_edit.release_focus()
	_actualizar_boton_terminal()


func _actualizar_boton_terminal() -> void:
	if not is_instance_valid(_btn_terminal):
		return
	_btn_terminal.text = "TERMINAL ▾  ESC" if _terminal_visible else "TERMINAL ▴  T"
	_btn_terminal.tooltip_text = "Oculta la consola; los comandos siguen guiando al sprite." if _terminal_visible else "Muestra la consola táctica."


func _construir_hud() -> void:
	for hijo in capa_hud.get_children():
		capa_hud.remove_child(hijo)
		hijo.queue_free()
	capa_hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	capa_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE

	_scanlines = ColorRect.new()
	_scanlines.set_anchors_preset(Control.PRESET_FULL_RECT)
	_scanlines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scanlines.material = _crear_material_scanlines()
	capa_hud.add_child(_scanlines)

	_overlay_alarma = ColorRect.new()
	_overlay_alarma.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay_alarma.color = Color(1.0, 0.08, 0.12, 0.16)
	_overlay_alarma.modulate = Color(1.0, 1.0, 1.0, 0.0)
	_overlay_alarma.mouse_filter = Control.MOUSE_FILTER_IGNORE
	capa_hud.add_child(_overlay_alarma)

	var superior := PanelContainer.new()
	_panel_estado = superior
	superior.set_anchors_preset(Control.PRESET_TOP_WIDE)
	superior.offset_left = 14.0
	superior.offset_right = -14.0
	superior.offset_top = 12.0
	superior.offset_bottom = 78.0
	superior.add_theme_stylebox_override("panel", _estilo_panel(Color(0.02, 0.05, 0.11, 0.92), COLOR_CYAN))
	capa_hud.add_child(superior)

	var superior_hbox := HBoxContainer.new()
	superior_hbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	superior.add_child(superior_hbox)

	_lbl_objetivo = _crear_label("FASE 1", 18, COLOR_TEXTO)
	_lbl_objetivo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lbl_objetivo.clip_text = true
	_lbl_objetivo.text_overrun_behavior = 5
	_lbl_objetivo.vertical_alignment = VerticalAlignment.VERTICAL_ALIGNMENT_CENTER
	superior_hbox.add_child(_lbl_objetivo)

	_barra_deteccion = ProgressBar.new()
	_barra_deteccion.min_value = 0.0
	_barra_deteccion.max_value = 100.0
	_barra_deteccion.value = 0.0
	_barra_deteccion.show_percentage = false
	_barra_deteccion.custom_minimum_size = Vector2(210.0, 22.0)
	var relleno := StyleBoxFlat.new()
	relleno.bg_color = COLOR_CYAN
	_barra_deteccion.add_theme_stylebox_override("fill", relleno)
	var fondo_barra := StyleBoxFlat.new()
	fondo_barra.bg_color = Color(0.1, 0.16, 0.25, 0.9)
	_barra_deteccion.add_theme_stylebox_override("background", fondo_barra)
	superior_hbox.add_child(_barra_deteccion)

	_lbl_estado = _crear_label("OCULTO · DETECCIÓN 0%", 16, COLOR_CYAN)
	_lbl_estado.custom_minimum_size = Vector2(210.0, 0.0)
	_lbl_estado.vertical_alignment = VerticalAlignment.VERTICAL_ALIGNMENT_CENTER
	superior_hbox.add_child(_lbl_estado)

	var consola := PanelContainer.new()
	_panel_terminal = consola
	consola.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	consola.offset_left = 14.0
	consola.offset_right = -14.0
	consola.offset_top = -268.0
	consola.offset_bottom = -70.0
	consola.mouse_filter = Control.MOUSE_FILTER_STOP
	consola.add_theme_stylebox_override("panel", _estilo_panel(Color(0.02, 0.05, 0.11, 0.95), COLOR_CYAN))
	capa_hud.add_child(consola)

	var consola_vbox := VBoxContainer.new()
	consola_vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	consola.add_child(consola_vbox)

	var titulo_fila := HBoxContainer.new()
	titulo_fila.add_theme_constant_override("separation", 12)
	consola_vbox.add_child(titulo_fila)

	var titulo_consola := _crear_label("SOC-NMAP // TACTICAL SHELL", 15, COLOR_CYAN)
	titulo_consola.add_theme_font_override("font", _font_display if _font_display else _font_mono)
	titulo_consola.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	titulo_fila.add_child(titulo_consola)

	var estado_enlace := _crear_label("● ENLACE", 11, COLOR_VERDE)
	estado_enlace.add_theme_font_override("font", _font_mono_bold if _font_mono_bold else _font_mono)
	titulo_fila.add_child(estado_enlace)

	var estado_modo := _crear_label("● SIGILO", 11, COLOR_CYAN)
	estado_modo.add_theme_font_override("font", _font_mono_bold if _font_mono_bold else _font_mono)
	titulo_fila.add_child(estado_modo)

	var pista_consola := _crear_label("Comandos mueven al sprite · T/F2 terminal · ESC ocultar · F1 ayuda · help · clear", 11, Color("#7f9bb0"))
	pista_consola.add_theme_font_override("font", _font_mono)
	consola_vbox.add_child(pista_consola)

	_log = RichTextLabel.new()
	_log.bbcode_enabled = false
	_log.scroll_active = true
	_log.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_log.custom_minimum_size = Vector2(0.0, 88.0)
	_log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_log.add_theme_font_size_override("normal_font_size", 14)
	_log.add_theme_font_override("normal_font", _font_mono)
	_log.add_theme_font_override("bold_font", _font_mono_bold if _font_mono_bold else _font_mono)
	_log.add_theme_color_override("default_color", COLOR_TEXTO)
	consola_vbox.add_child(_log)

	var fila_entrada := HBoxContainer.new()
	fila_entrada.add_theme_constant_override("separation", 8)
	consola_vbox.add_child(fila_entrada)

	_line_edit = LineEdit.new()
	_line_edit.placeholder_text = "nmap -sn 192.168.1.0/24 -T1"
	_line_edit.custom_minimum_size = Vector2(340.0, 34.0)
	_line_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_line_edit.add_theme_font_size_override("font_size", 15)
	_line_edit.add_theme_font_override("font", _font_mono)
	_line_edit.add_theme_color_override("font_color", COLOR_VERDE)
	_line_edit.add_theme_color_override("font_placeholder_color", Color("#5e7d91"))
	_line_edit.add_theme_stylebox_override("normal", _estilo_input(false))
	_line_edit.add_theme_stylebox_override("focus", _estilo_input(true))
	_line_edit.text_submitted.connect(_on_texto_enviado)
	fila_entrada.add_child(_line_edit)

	var btn_ejecutar := _crear_boton_tech("EJECUTAR")
	btn_ejecutar.pressed.connect(_ejecutar_linea_consola)
	fila_entrada.add_child(btn_ejecutar)

	var btn_ayuda := _crear_boton_tech("AYUDA F1")
	btn_ayuda.pressed.connect(_toggle_ayuda)
	fila_entrada.add_child(btn_ayuda)

	var btn_limpiar := _crear_boton_tech("CLEAR")
	btn_limpiar.pressed.connect(func() -> void: procesar_comando("clear"))
	fila_entrada.add_child(btn_limpiar)

	var btn_ocultar := _crear_boton_tech("OCULTAR ESC")
	btn_ocultar.pressed.connect(func() -> void: _set_terminal_visible(false))
	fila_entrada.add_child(btn_ocultar)

	_botones_rapidos = HBoxContainer.new()
	_botones_rapidos.custom_minimum_size = Vector2(0.0, 34.0)
	consola_vbox.add_child(_botones_rapidos)

	_btn_terminal = Button.new()
	_btn_terminal.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_btn_terminal.offset_left = -206.0
	_btn_terminal.offset_top = 92.0
	_btn_terminal.offset_right = -14.0
	_btn_terminal.offset_bottom = 126.0
	_btn_terminal.mouse_filter = Control.MOUSE_FILTER_STOP
	_btn_terminal.add_theme_font_size_override("font_size", 12)
	_btn_terminal.add_theme_font_override("font", _font_mono_bold if _font_mono_bold else _font_mono)
	_btn_terminal.add_theme_stylebox_override("normal", _estilo_boton_tech(Color(0.03, 0.09, 0.14, 0.94), COLOR_BORDE))
	_btn_terminal.add_theme_stylebox_override("hover", _estilo_boton_tech(Color(0.05, 0.16, 0.2, 0.96), COLOR_CYAN))
	_btn_terminal.add_theme_stylebox_override("pressed", _estilo_boton_tech(Color(0.02, 0.24, 0.22, 0.98), COLOR_VERDE))
	_btn_terminal.pressed.connect(func() -> void: _set_terminal_visible(not _terminal_visible))
	capa_hud.add_child(_btn_terminal)
	_actualizar_boton_terminal()

	_panel_ayuda = _crear_panel_centro(760.0, 500.0)
	var ayuda_vbox := VBoxContainer.new()
	_panel_ayuda.add_child(ayuda_vbox)
	var ayuda_texto := RichTextLabel.new()
	helpsheet(ayuda_texto)
	ayuda_texto.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ayuda_vbox.add_child(ayuda_texto)
	var btn_cerrar_ayuda := Button.new()
	btn_cerrar_ayuda.text = "CERRAR"
	btn_cerrar_ayuda.pressed.connect(func() -> void: _panel_ayuda.hide())
	ayuda_vbox.add_child(btn_cerrar_ayuda)
	_panel_ayuda.hide()
	capa_hud.add_child(_panel_ayuda)

	_panel_alerta = _crear_panel_centro(560.0, 240.0)
	var alerta_vbox := VBoxContainer.new()
	_panel_alerta.add_child(alerta_vbox)
	var alerta_titulo := _crear_label("DETECTADO POR EL IDS", 26, COLOR_ROJO)
	alerta_titulo.horizontal_alignment = HorizontalAlignment.HORIZONTAL_ALIGNMENT_CENTER
	alerta_vbox.add_child(alerta_titulo)
	var alerta_texto := _crear_label("El medidor llegó al 100%. Reintentar reinicia la fase.", 16, COLOR_TEXTO)
	alerta_texto.horizontal_alignment = HorizontalAlignment.HORIZONTAL_ALIGNMENT_CENTER
	alerta_vbox.add_child(alerta_texto)
	var alerta_botones := HBoxContainer.new()
	alerta_botones.alignment = BoxContainer.ALIGNMENT_CENTER
	alerta_vbox.add_child(alerta_botones)
	var btn_reintentar := Button.new()
	btn_reintentar.text = "REINTENTAR (R)"
	btn_reintentar.pressed.connect(_reintentar)
	alerta_botones.add_child(btn_reintentar)
	var btn_salir := Button.new()
	btn_salir.text = "SALIR"
	btn_salir.pressed.connect(_salir_tras_alerta)
	alerta_botones.add_child(btn_salir)
	_panel_alerta.hide()
	capa_hud.add_child(_panel_alerta)


func helpsheet(rich: RichTextLabel) -> void:
	rich.bbcode_enabled = true
	rich.scroll_active = true
	rich.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rich.add_theme_font_size_override("normal_font_size", 15)
	rich.text = """[b]REFERENCIA RÁPIDA NMAP / LIBRERÍA SIGILOSA[/b]

[b]Movimiento[/b]
No hay WASD ni flechas. Escribe un comando válido y pulsa Enter: el sprite avanza por la ruta de estaciones con una onda de escaneo. T/F2 abre la terminal · ESC oculta · F1 ayuda · help muestra esta guía · clear limpia el log · R reintenta tras alerta.

[b]Nivel 1 · Sala de lectura[/b]
1. nmap -sn 192.168.1.0/24 -T1  → Estantería A
2. nmap -sS -p 22,80 192.168.1.10 -T1  → Mesa lateral
3. nmap -p 22,80,443 192.168.1.10 -T1  → Archivo
4. nmap -sV -p 22 192.168.1.10 -T1  → Extracción

[b]Nivel 2 · Servicios vigilados[/b]
1. nmap -sn 192.168.1.0/24 -T1  → Cobertura este
2. nmap -sS -sV -p 443 192.168.1.20 -T1  → Mesa de mapas
3. nmap -sS -sV -p 22 192.168.1.21 -T1  → Terminal SSH
4. nmap -sS -sV -p 443,22 192.168.1.20 192.168.1.21 -T1  → Cobertura central

[b]Nivel 3 · Auditoría restringida[/b]
1. nmap -sn 192.168.1.0/24 -T1  → Zona segura
2. nmap -sS -p 445 192.168.1.30 -T1  → Acceso al archivo
3. nmap -sV -p 445 192.168.1.30 -T1  → Archivo restringido
4. nmap -sC -sV -O -p 22,445 192.168.1.30 -T1  → Extracción final

[b]Ruido y reacciones[/b]
-sn y -T0/-T1 son sigilosos. -sV, -sC y -O revelan más datos pero suman detección; -p y -T1 la compensan. -A, -T4 o -T5 desatan enjambre: guardias con '!', conos rojos en cadena y sacudida. Un IP o rango incorrecto rebota con chispas. Un comando sigiloso correcto calma a los guardias y baja la detección.

[b]Reglas de la librería[/b]
Los botones de la consola son la referencia rápida. Cada estación tiene un comando principal. Si el medidor llega al 100%, el IDS te expulsa y debes reintentar.
"""


func _registrar_botones_rapidos() -> void:
	if not is_instance_valid(_botones_rapidos):
		return
	for hijo in _botones_rapidos.get_children():
		_botones_rapidos.remove_child(hijo)
		hijo.queue_free()

	var actual := _indice_objetivo_actual()
	for i in range(_objetivos.size()):
		var objetivo: Dictionary = _objetivos[i]
		var comandos: Array = _a(objetivo, "comandos")
		if comandos.is_empty():
			continue
		var comando := str(comandos[0])
		if not comando.to_lower().begins_with("nmap"):
			comando = "nmap " + comando
		var boton := _crear_boton_tech("P%d · %s" % [i + 1, comando])
		if i < actual:
			boton.disabled = true
			boton.modulate = Color(0.45, 0.75, 0.6, 0.75)
		elif i > actual:
			boton.modulate = Color(0.55, 0.7, 0.8, 0.6)
		boton.pressed.connect(_on_boton_rapido.bind(comando))
		_botones_rapidos.add_child(boton)


func _actualizar_objetivo_ui() -> void:
	if not is_instance_valid(_lbl_objetivo):
		return
	var hechos := 0
	for objetivo in _objetivos:
		if bool(_objetivos_hechos.get(str(objetivo.get("id", "")), false)):
			hechos += 1

	var titulo := "COMPLETADO"
	if hechos < _objetivos.size():
		titulo = str(_objetivos[hechos].get("titulo", ""))

	var fase := _nivel.fase if _nivel else 0
	var nombre := _nivel.nombre_fase if _nivel else ""
	_lbl_objetivo.text = "FASE %d · %s · %d/%d · %s" % [fase, nombre, hechos, _objetivos.size(), titulo]
	_actualizar_estaciones()
	_registrar_botones_rapidos()


func _actualizar_hud_deteccion() -> void:
	if not is_instance_valid(_barra_deteccion):
		return
	_barra_deteccion.value = _deteccion

	var estado := "OCULTO" if _visibilidad <= 0.0 else "EXPUESTO"
	if _alerta_activa:
		estado = "DETECTADO"
	_lbl_estado.text = "%s · DETECCIÓN %d%%" % [estado, int(_deteccion)]

	var relleno := _barra_deteccion.get_theme_stylebox("fill") as StyleBoxFlat
	if is_instance_valid(relleno):
		if _deteccion < 40.0:
			relleno.bg_color = COLOR_CYAN
		elif _deteccion < 75.0:
			relleno.bg_color = Color("#ffc857")
		else:
			relleno.bg_color = COLOR_ROJO


func _escribir_log(texto: String, color: Color) -> void:
	if not is_instance_valid(_log):
		return
	_log.push_color(color)
	_log.add_text(texto + "\n")
	_log.pop()
	_log.scroll_to_line(maxi(0, _log.get_line_count() - 1))


func _crear_panel_centro(ancho: float, alto: float) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -ancho * 0.5
	panel.offset_top = -alto * 0.5
	panel.offset_right = ancho * 0.5
	panel.offset_bottom = alto * 0.5
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.add_theme_stylebox_override("panel", _estilo_panel(Color(0.02, 0.05, 0.11, 0.98), COLOR_CYAN))
	return panel


func _crear_material_scanlines() -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = """
shader_type canvas_item;

void fragment() {
	float trama = step(0.55, fract(FRAGCOORD.y * 0.5));
	float borde = smoothstep(0.0, 0.12, UV.x) * smoothstep(1.0, 0.88, UV.x);
	COLOR = vec4(0.0, 0.84, 0.78, trama * 0.028 * borde);
}
"""
	var material := ShaderMaterial.new()
	material.shader = shader
	return material


func _crear_boton_tech(texto: String) -> Button:
	var boton := Button.new()
	boton.text = texto
	boton.add_theme_font_size_override("font_size", 12)
	boton.add_theme_font_override("font", _font_mono_bold if _font_mono_bold else _font_mono)
	boton.add_theme_color_override("font_color", COLOR_TEXTO)
	boton.add_theme_color_override("font_hover_color", COLOR_CYAN)
	boton.add_theme_color_override("font_pressed_color", COLOR_VERDE)
	boton.add_theme_stylebox_override("normal", _estilo_boton_tech(Color(0.03, 0.09, 0.14, 0.94), COLOR_BORDE))
	boton.add_theme_stylebox_override("hover", _estilo_boton_tech(Color(0.05, 0.16, 0.2, 0.96), COLOR_CYAN))
	boton.add_theme_stylebox_override("pressed", _estilo_boton_tech(Color(0.02, 0.24, 0.22, 0.98), COLOR_VERDE))
	return boton


func _estilo_boton_tech(bg: Color, borde: Color) -> StyleBoxFlat:
	var estilo := StyleBoxFlat.new()
	estilo.bg_color = bg
	estilo.border_color = borde
	estilo.set_border_width_all(1)
	estilo.set_corner_radius_all(4)
	estilo.content_margin_left = 10.0
	estilo.content_margin_right = 10.0
	estilo.content_margin_top = 5.0
	estilo.content_margin_bottom = 5.0
	estilo.anti_aliasing = true
	return estilo


func _estilo_input(enfocado: bool) -> StyleBoxFlat:
	var estilo := StyleBoxFlat.new()
	estilo.bg_color = Color(0.01, 0.04, 0.08, 0.96)
	estilo.border_color = COLOR_CYAN if enfocado else COLOR_BORDE
	estilo.set_border_width_all(1 if not enfocado else 2)
	estilo.set_corner_radius_all(4)
	estilo.content_margin_left = 10.0
	estilo.content_margin_right = 10.0
	estilo.content_margin_top = 4.0
	estilo.content_margin_bottom = 4.0
	estilo.anti_aliasing = true
	return estilo


func _estilo_panel(bg: Color, borde: Color) -> StyleBoxFlat:
	var estilo := StyleBoxFlat.new()
	estilo.bg_color = bg
	estilo.border_color = borde
	estilo.set_border_width_all(2)
	estilo.set_corner_radius_all(10)
	estilo.content_margin_left = 14.0
	estilo.content_margin_right = 14.0
	estilo.content_margin_top = 10.0
	estilo.content_margin_bottom = 10.0
	estilo.shadow_color = Color(0.0, 0.0, 0.0, 0.45)
	estilo.shadow_size = 8
	estilo.anti_aliasing = true
	return estilo


func _crear_label(texto: String, tamano: int, color: Color) -> Label:
	var etiqueta := Label.new()
	etiqueta.text = texto
	etiqueta.add_theme_font_size_override("font_size", tamano)
	etiqueta.add_theme_font_override("font", _font_mono)
	etiqueta.modulate = color
	return etiqueta


func _poligono_rect(ancho: float, alto: float, color: Color) -> Polygon2D:
	var poligono := Polygon2D.new()
	poligono.polygon = PackedVector2Array([
		Vector2.ZERO, Vector2(ancho, 0.0), Vector2(ancho, alto), Vector2(0.0, alto)
	])
	poligono.color = color
	return poligono


func _circulo(radio: float, lados: int) -> PackedVector2Array:
	var puntos := PackedVector2Array()
	for i in range(lados):
		var angulo := TAU * float(i) / float(lados)
		puntos.append(Vector2(cos(angulo), sin(angulo)) * radio)
	return puntos


func _puntos_cono(radio: float, apertura: float, angulo: float) -> PackedVector2Array:
	var puntos := PackedVector2Array()
	puntos.append(Vector2.ZERO)
	var pasos := 12
	for i in range(pasos + 1):
		var a := angulo - apertura * 0.5 + apertura * float(i) / float(pasos)
		puntos.append(Vector2.RIGHT.rotated(a) * radio)
	return puntos


func _vector_desde(valor: Variant) -> Vector2:
	if valor is Vector2:
		return valor as Vector2
	return Vector2.ZERO


func _f(diccionario: Dictionary, clave: String, predeterminado: float = 0.0) -> float:
	return float(diccionario.get(clave, predeterminado))


func _i(diccionario: Dictionary, clave: String, predeterminado: int = 0) -> int:
	return int(diccionario.get(clave, predeterminado))


func _s(diccionario: Dictionary, clave: String, predeterminado: String = "") -> String:
	return str(diccionario.get(clave, predeterminado))


func _b(diccionario: Dictionary, clave: String, predeterminado: bool = false) -> bool:
	return bool(diccionario.get(clave, predeterminado))


func _a(diccionario: Dictionary, clave: String) -> Array:
	var valor: Variant = diccionario.get(clave, [])
	if valor is Array:
		return valor as Array
	return []
